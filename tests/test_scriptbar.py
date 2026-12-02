# SPDX-License-Identifier: GPL-3.0-or-later
import io
import json
import os
import stat
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

ROOT = os.path.join(os.path.dirname(__file__), "..")
sys.path.insert(0, os.path.join(ROOT, "package", "contents", "code"))
import scriptbar as sb  # noqa: E402

EXAMPLES = os.path.join(ROOT, "package", "contents", "examples")


class ScheduleTests(unittest.TestCase):
    def test_intervals(self):
        self.assertEqual(sb.plugin_schedule("/p/cpu.10s.sh"), (10, False))
        self.assertEqual(sb.plugin_schedule("weather.5m.py"), (300, False))
        self.assertEqual(sb.plugin_schedule("x.2h.rb"), (7200, False))
        self.assertEqual(sb.plugin_schedule("x.1d"), (86400, False))
        self.assertEqual(sb.plugin_schedule("fast.500ms.sh"), (1, False))
        self.assertEqual(sb.plugin_schedule("argos.1r.30s+.sh"), (30, True))  # Argos position + "+"
        self.assertEqual(sb.plugin_schedule("plain.sh"), (0, True))


class ParamTests(unittest.TestCase):
    def test_split(self):
        self.assertEqual(sb.split_line("Hello | color=red size=12"), ("Hello ", {"color": "red", "size": "12"}))
        self.assertEqual(sb.split_line("no params"), ("no params", {}))
        self.assertEqual(sb.split_line("a | b | not params"), ("a | b | not params", {}))
        text, p = sb.split_line('A|B | href="https://x/?a=1&b=2" bash=\'/bin/echo\' param1=two\\ words')
        self.assertEqual(text, "A|B ")
        # Unquoted value with spaces: the extra words are ignored, as in xbar.
        self.assertEqual(sb.split_line("Long | length=5 tooltip=two words")[1], {"length": "5", "tooltip": "two"})
        self.assertEqual(p, {"href": "https://x/?a=1&b=2", "bash": "/bin/echo", "param1": "two words"})


class ItemTests(unittest.TestCase):
    def item(self, line):
        return sb.make_item(*sb.split_line(line))

    def test_plain_is_escaped(self):
        i = self.item("1 < 2 & 3 > 2")
        self.assertEqual((i["text"], i["html"]), ("1 < 2 & 3 > 2", "1 &lt; 2 &amp; 3 &gt; 2"))

    def test_pango_markup(self):
        i = self.item("<b>bold</b> <span foreground='#f00' weight='bold'>red</span> <script>x</script>")
        self.assertEqual(i["html"], '<b>bold</b> <span style="color:#f00;font-weight:bold">red</span> '
                                    "&lt;script&gt;x&lt;/script&gt;")
        self.assertEqual(i["text"], "bold red x")
        self.assertEqual(self.item("<b>x</b> | useMarkup=false")["html"], "&lt;b&gt;x&lt;/b&gt;")

    def test_ansi(self):
        i = self.item("\x1b[31mred\x1b[0m ok")
        self.assertEqual(i["html"], '<span style="color:#cc0000">red</span> ok')
        self.assertEqual(i["text"], "red ok")

    def test_actions(self):
        i = self.item("Run | bash=/bin/echo param1=a param2=b terminal=false refresh=true")
        self.assertEqual((i["command"], i["args"], i["terminal"], i["refresh"]), ("/bin/echo", ["a", "b"], False, True))
        i = self.item("Shell | shell=ls param0=-l")  # SwiftBar style param0
        self.assertEqual((i["command"], i["args"], i["terminal"]), ("ls", ["-l"], True))
        self.assertEqual(self.item("Web | href=https://kde.org")["href"], "https://kde.org")

    def test_look(self):
        i = self.item("  Long text here  | length=4 color=#123456 size=14 font=monospace iconName=cpu checked=true")
        self.assertEqual((i["text"], i["color"], i["size"], i["font"], i["icon"], i["checked"]),
                         ("Long…", "#123456", 14.0, "monospace", "cpu", True))
        self.assertEqual(self.item("  keep  | trim=false")["text"], "  keep  ")
        self.assertEqual(self.item("a\\nb")["html"], "a<br>b")

    def test_image(self):
        png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
        self.assertEqual(self.item("x | image=" + png)["image"], "data:image/png;base64," + png)
        self.assertEqual(self.item("x | image=not!base64")["image"], "")


class OutputTests(unittest.TestCase):
    OUT = "\n".join([
        "Line one | color=red",
        "Line two",
        "---",
        "Top",
        "--Child",
        "----Grandchild",
        "-----",
        "--Child 2",
        "---",
        "Alt | alternate=true",
        "Hidden | dropdown=false",
        "Second top",
        "----Orphan grandchild",
        "",
    ])

    def test_tree(self):
        header, items = sb.parse_output(self.OUT)
        self.assertEqual([h["text"] for h in header], ["Line one", "Line two"])
        self.assertEqual(header[0]["color"], "red")

        def shape(nodes):
            return [("---" if n["separator"] else n["text"], shape(n["children"])) for n in nodes]

        self.assertEqual(shape(items), [
            ("Top", [("Child", [("Grandchild", [])]), ("---", []), ("Child 2", [])]),
            ("---", []),
            ("Second top", []),
            ("Orphan grandchild", []),  # submenu without a parent stays visible at the top
        ])

    def test_no_separator_means_header_only(self):
        header, items = sb.parse_output("just a title\n")
        self.assertEqual(([h["text"] for h in header], items), (["just a title"], []))


class RunTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.tmp.cleanup()

    def script(self, name, body, executable=True):
        path = os.path.join(self.tmp.name, name)
        with open(path, "w") as f:
            f.write(body)
        if executable:
            os.chmod(path, stat.S_IRWXU)
        return path

    def run_main(self, *args):
        buf = io.StringIO()
        with redirect_stdout(buf):
            self.assertEqual(sb.main(list(args)), 0)
        return json.loads(buf.getvalue())

    def test_run_with_environment_and_vars(self):
        path = self.script("env.5s.sh", "#!/bin/sh\necho \"$XBARDarkMode $ARGOS_MENU_OPEN $GREETING\"\necho ---\necho item\n")
        with open(path + ".vars.json", "w") as f:
            json.dump({"GREETING": "hi"}, f)
        d = self.run_main("run", path, "--dark", "--menu-open")
        self.assertEqual(d["header"][0]["text"], "true true hi")
        self.assertEqual((d["interval"], d["refreshOnOpen"], d["error"]), (5, False, ""))
        self.assertEqual(d["items"][0]["text"], "item")

    def test_not_executable_uses_shebang(self):
        path = self.script("plain.py", "#!/usr/bin/env python3\nprint('from python')\n", executable=False)
        self.assertEqual(self.run_main("run", path)["header"][0]["text"], "from python")

    def test_errors(self):
        path = self.script("fail.sh", "#!/bin/sh\necho partial\necho 'boom' >&2\nexit 3\n")
        d = self.run_main("run", path)
        self.assertEqual((d["error"], d["header"][0]["text"]), ("boom", "partial"))
        self.assertIn("not found", self.run_main("run", os.path.join(self.tmp.name, "missing.sh"))["error"])
        slow = self.script("slow.sh", "#!/bin/sh\nsleep 5\n")
        self.assertIn("timed out", self.run_main("run", slow, "--timeout", "1")["error"])

    def test_exec_detached(self):
        marker = os.path.join(self.tmp.name, "done")
        d = self.run_main("exec", "/bin/sh", "-c", "echo ok > '%s'" % marker)
        self.assertTrue(d["ok"])
        for _ in range(50):
            if os.path.exists(marker):
                break
            import time
            time.sleep(0.05)
        self.assertTrue(os.path.exists(marker))

    def test_bundled_examples(self):
        for name in sorted(os.listdir(EXAMPLES)):
            d = self.run_main("run", os.path.join(EXAMPLES, name))
            self.assertEqual(d["error"], "", name)
            self.assertTrue(d["header"], name)


if __name__ == "__main__":
    unittest.main()
