#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Backend helper for the Script Bar plasmoid.

Runs an xbar / BitBar / Argos style plugin script and turns its output into JSON
for the QML side, or runs an action (bash=...) of one of its menu items.

Commands:
  run     run the plugin, print {header, items, interval, ...}
  exec    run an action command with the plugin's environment (detached)

Output format (https://github.com/matryer/xbar-plugins/blob/main/CONTRIBUTING.md):
  lines before the first "---" are shown in the panel (several lines rotate),
  the rest is the dropdown; "---" is a separator, "--" prefixes nest submenus,
  "text | key=value key2='value 2'" adds parameters.
"""

import argparse
import base64
import html
import json
import os
import re
import shlex
import subprocess
import sys

SCHEMA_VERSION = 1
ARGOS_VERSION = "2"

UNITS = {"ms": 0.001, "s": 1, "m": 60, "h": 3600, "d": 86400}
# name.10s.sh, name.1r.10s+.sh (Argos: position and "+" = also run when the dropdown opens)
INTERVAL_RE = re.compile(r"\.(\d+)(ms|s|m|h|d)(\+?)(?=\.|$)")
PARAM_RE = re.compile(r"""([A-Za-z_][A-Za-z0-9_]*)=("(?:[^"\\]|\\.)*"|'[^']*'|(?:\\.|\S)*)""")
PARAM_START_RE = re.compile(r"\s*" + PARAM_RE.pattern)
TRUE = {"true", "1", "yes", "on"}

# Pango / HTML tags that Qt's rich text understands as they are.
SIMPLE_TAGS = {"b", "i", "u", "s", "tt", "small", "big", "sub", "sup", "strong", "em", "code", "br"}

ANSI_COLORS = ["#000000", "#cc0000", "#4e9a06", "#c4a000", "#3465a4", "#75507b", "#06989a", "#d3d7cf"]
ANSI_BRIGHT = ["#555753", "#ef2929", "#8ae234", "#fce94f", "#729fcf", "#ad7fa8", "#34e2e2", "#eeeeec"]
ANSI_RE = re.compile(r"\x1b\[([0-9;]*)m")


# ---------------------------------------------------------------------------
# Parsing (pure functions, unit tested)
# ---------------------------------------------------------------------------

def plugin_schedule(path):
    """(interval seconds or 0, run when the dropdown opens) from the file name."""
    m = None
    for m in INTERVAL_RE.finditer(os.path.basename(path)):
        pass
    if not m:
        return 0, True  # no interval: Argos runs it once and when the menu opens
    seconds = int(m.group(1)) * UNITS[m.group(2)]
    return max(1, int(round(seconds))), m.group(3) == "+"


def parse_params(text):
    params = {}
    for key, value in PARAM_RE.findall(text):
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
            value = value.replace('\\"', '"')
        else:
            value = re.sub(r"\\(.)", r"\1", value)  # param1=Script\ Bar
        params[key] = value
    return params


def split_line(line):
    """'text | a=1 b=2' -> ('text', {a: 1, b: 2}). A '|' without key=value after it stays in the text."""
    idx = line.find("|")
    while idx != -1:
        rest = line[idx + 1:]
        # Parameters start right after "|" (words without "=" between them are ignored, like in xbar).
        if PARAM_START_RE.match(rest):
            return line[:idx], parse_params(rest)
        idx = line.find("|", idx + 1)
    return line, {}


def ansi_to_html(text):
    out, opened = [], 0
    pos = 0
    for m in ANSI_RE.finditer(text):
        out.append(html.escape(text[pos:m.start()], quote=False))
        pos = m.end()
        codes = [int(c) for c in m.group(1).split(";") if c.isdigit()] or [0]
        for code in codes:
            if code == 0:
                out.append("</span>" * opened)
                opened = 0
            elif code == 1:
                out.append('<span style="font-weight:bold">')
                opened += 1
            elif 30 <= code <= 37 or 90 <= code <= 97:
                color = ANSI_COLORS[code - 30] if code < 90 else ANSI_BRIGHT[code - 90]
                out.append('<span style="color:%s">' % color)
                opened += 1
    out.append(html.escape(text[pos:], quote=False))
    out.append("</span>" * opened)
    return "".join(out)


def _span_style(attrs):
    style = []
    for key, value in re.findall(r"""([a-z_]+)\s*=\s*["']([^"']*)["']""", attrs):
        if key in ("foreground", "fgcolor", "color"):
            style.append("color:%s" % value)
        elif key in ("background", "bgcolor"):
            style.append("background-color:%s" % value)
        elif key in ("weight", "font_weight") and value in ("bold", "heavy", "ultrabold", "700", "800", "900"):
            style.append("font-weight:bold")
        elif key in ("style", "font_style") and value in ("italic", "oblique"):
            style.append("font-style:italic")
        elif key in ("font_family", "face", "font"):
            style.append("font-family:'%s'" % value.replace("'", ""))
        elif key == "underline" and value != "none":
            style.append("text-decoration:underline")
    return ";".join(re.sub(r"[<>\"]", "", s) for s in style)


def markup_to_html(text):
    """Pango markup (Argos) -> the Qt rich text subset; anything else is escaped."""
    out, pos = [], 0
    for m in re.finditer(r"<(/?)([a-zA-Z]+)([^<>]*)>", text):
        out.append(html.escape(text[pos:m.start()], quote=False))
        pos = m.end()
        closing, tag, attrs = m.group(1), m.group(2).lower(), m.group(3)
        if tag in SIMPLE_TAGS:
            out.append("<br>" if tag == "br" else "<%s%s>" % (closing, tag))
        elif tag == "span":
            out.append("</span>" if closing else '<span style="%s">' % _span_style(attrs))
        else:
            out.append(html.escape(m.group(0), quote=False))
    out.append(html.escape(text[pos:], quote=False))
    return "".join(out).replace("&amp;amp;", "&amp;")


def has_markup(text):
    return re.search(r"</?(?:%s|span)\b[^<>]*>" % "|".join(SIMPLE_TAGS), text, re.I) is not None


def make_item(raw_text, params):
    text = raw_text
    if params.get("trim", "true").lower() not in ("false", "0", "no"):
        text = text.strip()
    if params.get("unescape", "true").lower() in TRUE:
        text = text.replace("\\n", "\n").replace("\\t", "\t")
    length = params.get("length", "")
    if length.isdigit() and int(length) > 0 and len(text) > int(length):
        text = text[:int(length)].rstrip() + "…"

    if "\x1b[" in text or params.get("ansi", "").lower() in TRUE:
        rich = ansi_to_html(text)
        plain = ANSI_RE.sub("", text)
    elif params.get("usemarkup", params.get("useMarkup", "true")).lower() in TRUE and has_markup(text):
        rich = markup_to_html(text)
        plain = re.sub(r"<[^<>]+>", "", text)
        plain = html.unescape(plain)
    else:
        rich = html.escape(text, quote=False)
        plain = text
    rich = rich.replace("\n", "<br>")

    image = params.get("image") or params.get("templateImage") or params.get("templateimage") or ""
    if image and not re.fullmatch(r"[A-Za-z0-9+/=\s]+", image):
        image = ""
    if image:
        try:
            head = base64.b64decode(image[:24] + "=" * (-len(image[:24]) % 4))
        except ValueError:
            head = b""
        mime = "image/jpeg" if head.startswith(b"\xff\xd8") else "image/gif" if head.startswith(b"GIF") else "image/png"
        image = "data:%s;base64,%s" % (mime, re.sub(r"\s", "", image))

    command = params.get("bash") or params.get("shell") or ""
    args = []
    i = 0 if "param0" in params else 1
    while "param%d" % i in params:
        args.append(params["param%d" % i])
        i += 1

    size = params.get("size", "")
    return {
        "text": plain,
        "html": rich,
        "color": params.get("color", ""),
        "font": params.get("font", ""),
        "size": float(size) if re.fullmatch(r"\d+(\.\d+)?", size) else 0,
        "icon": params.get("iconName") or params.get("iconname") or "",
        "image": image,
        "href": params.get("href", ""),
        "command": command,
        "args": args,
        "terminal": params.get("terminal", "true").lower() in TRUE,
        "refresh": params.get("refresh", "").lower() in TRUE,
        "disabled": params.get("disabled", "").lower() in TRUE,
        "checked": params.get("checked", "").lower() in TRUE,
        "tooltip": params.get("tooltip", ""),
        "dropdown": params.get("dropdown", "true").lower() not in ("false", "0", "no"),
        "alternate": params.get("alternate", "").lower() in TRUE,
        "separator": False,
        "children": [],
    }


def separator():
    return {"separator": True, "children": []}


def parse_output(text):
    """xbar / Argos output -> (header items, dropdown items as a tree)."""
    lines = text.replace("\r\n", "\n").split("\n")
    while lines and lines[-1].strip() == "":
        lines.pop()
    header, body, in_body = [], [], False
    for line in lines:
        if not in_body and line.strip() == "---":
            in_body = True
            continue
        (body if in_body else header).append(line)

    header_items = []
    for line in header:
        if line.strip() == "":
            continue
        t, p = split_line(line)
        item = make_item(t, p)
        if not item["alternate"]:
            header_items.append(item)

    root = []
    last_at = {}   # level -> last real item (parent of the next level)
    for line in body:
        level, rest = 0, line
        while rest.startswith("--"):
            rest = rest[2:]
            level += 1
        if rest.strip() == "-" and level >= 1:
            target_level = level - 1          # "---" top level, "-----" inside a submenu
            parent_list = _list_for(root, last_at, target_level)
            if parent_list is not None:
                parent_list.append(separator())
            continue
        if rest.strip() == "" and level == 0:
            continue
        t, p = split_line(rest)
        item = make_item(t, p)
        if item["alternate"] or not item["dropdown"]:
            continue
        parent_list = _list_for(root, last_at, level)
        if parent_list is None:  # submenu without parent: put it where it fits best
            parent_list = root
            level = 0
        parent_list.append(item)
        last_at[level] = item
        for deeper in [k for k in last_at if k > level]:
            del last_at[deeper]
    return header_items, root


def _list_for(root, last_at, level):
    if level == 0:
        return root
    parent = last_at.get(level - 1)
    return parent["children"] if parent else None


# ---------------------------------------------------------------------------
# Running
# ---------------------------------------------------------------------------

def plugin_env(script, dark=False, menu_open=False):
    env = dict(os.environ)
    env.update({
        "XBARDarkMode": "true" if dark else "false",
        "BitBarDarkMode": "1" if dark else "",
        "BitBar": "1",
        "ARGOS_VERSION": ARGOS_VERSION,
        "ARGOS_MENU_OPEN": "true" if menu_open else "false",
        "SCRIPTBAR": "1",
    })
    # xbar keeps plugin variables in <plugin>.vars.json next to the plugin.
    try:
        with open(script + ".vars.json") as f:
            for key, value in json.load(f).items():
                env[str(key)] = value if isinstance(value, str) else json.dumps(value)
    except (OSError, ValueError, AttributeError):
        pass
    return env


def command_for(script):
    """argv to run the plugin: directly when executable, else through its shebang or sh."""
    if os.access(script, os.X_OK):
        return [script]
    try:
        with open(script, "rb") as f:
            first = f.readline(200).decode("utf-8", "replace").strip()
    except OSError:
        first = ""
    if first.startswith("#!"):
        return shlex.split(first[2:]) + [script]
    return ["/bin/sh", script]


def cmd_run(opts):
    script = os.path.expanduser(opts.script)
    interval, on_open = plugin_schedule(script)
    out = {"version": SCHEMA_VERSION, "script": script, "name": os.path.basename(script),
           "interval": interval, "refreshOnOpen": on_open, "header": [], "items": [], "error": "", "stderr": ""}
    if not os.path.isfile(script):
        out["error"] = "not found: %s" % script
        return out
    try:
        proc = subprocess.run(command_for(script), capture_output=True, timeout=opts.timeout,
                              cwd=os.path.dirname(script) or None, stdin=subprocess.DEVNULL,
                              env=plugin_env(script, opts.dark, opts.menu_open))
    except subprocess.TimeoutExpired:
        out["error"] = "timed out after %ds" % opts.timeout
        return out
    except OSError as e:
        out["error"] = str(e)
        return out
    stdout = proc.stdout.decode("utf-8", "replace")
    out["stderr"] = proc.stderr.decode("utf-8", "replace")[-2000:]
    if proc.returncode != 0:
        lines = [l for l in out["stderr"].splitlines() if l.strip()]
        out["error"] = lines[-1][:300] if lines else "exited with code %d" % proc.returncode
    out["header"], out["items"] = parse_output(stdout)
    return out


def cmd_exec(opts):
    """Run an item's action, detached; in a terminal when asked (kept open until Enter)."""
    script = os.path.expanduser(opts.script) if opts.script else ""
    env = plugin_env(script, opts.dark) if script else dict(os.environ)
    argv = [os.path.expanduser(opts.command)] + list(opts.args)
    cwd = os.path.dirname(script) if script else None
    if opts.terminal:
        inner = " ".join(shlex.quote(a) for a in argv) + '; echo; read -r -p "Press Enter to close" _'
        argv = shlex.split(opts.terminal) + ["bash", "-c", inner]
    try:
        subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError as e:
        return {"ok": False, "error": str(e)}
    return {"ok": True, "error": ""}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="command_name", required=True)
    r = sub.add_parser("run")
    r.add_argument("script")
    r.add_argument("--timeout", type=int, default=30)
    r.add_argument("--dark", action="store_true", help="tell the plugin the theme is dark")
    r.add_argument("--menu-open", action="store_true", help="the dropdown is open (ARGOS_MENU_OPEN)")
    e = sub.add_parser("exec")
    e.add_argument("--script", default="", help="plugin the action belongs to (environment, working dir)")
    e.add_argument("--terminal", default="", help="terminal command, e.g. 'konsole -e'; empty = background")
    e.add_argument("--dark", action="store_true")
    e.add_argument("command")
    e.add_argument("args", nargs=argparse.REMAINDER)
    opts = p.parse_args(argv)
    out = cmd_run(opts) if opts.command_name == "run" else cmd_exec(opts)
    json.dump(out, sys.stdout, separators=(",", ":"))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
