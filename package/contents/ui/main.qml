// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // Last document from the helper (contents/code/scriptbar.py), null before the first run.
    property var doc: null
    property string lastError: ""
    property bool busy: false
    // A run asked for while another one runs is queued, not dropped.
    property bool refreshPending: false
    property bool pendingMenuOpen: false
    property date lastUpdate
    property var callbacks: ({})
    property int runCounter: 0
    property int headerIndex: 0

    readonly property string codeDir: decodeURIComponent(Qt.resolvedUrl("../code/").toString().replace(/^file:\/\//, ""))
    readonly property string examplesDir: decodeURIComponent(Qt.resolvedUrl("../examples/").toString().replace(/^file:\/\//, ""))
    readonly property string helperPath: codeDir + "scriptbar.py"
    readonly property var cfg: Plasmoid.configuration
    readonly property string scriptPath: cfg.script !== "" ? cfg.script : examplesDir + "system.10s.sh"
    readonly property var header: doc && doc.header ? doc.header : []
    readonly property var items: doc && doc.items ? doc.items : []
    readonly property var currentHeader: header.length > 0 ? header[headerIndex % header.length] : null
    readonly property string errorText: lastError !== "" ? lastError : (doc && doc.error ? doc.error : "")
    readonly property int interval: cfg.intervalOverride > 0 ? cfg.intervalOverride : (doc ? doc.interval : 0)
    readonly property bool dark: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    readonly property string pluginTitle: {
        // "cpu.10s.sh" -> "cpu"
        const base = scriptPath.split("/").pop();
        return base.replace(/\.\d+(ms|s|m|h|d)\+?(?=\.|$)/, "").replace(/\.\d+[lcr](?=\.)/, "").replace(/\.[^.]+$/, "") || base;
    }

    Plasmoid.icon: currentHeader && currentHeader.icon ? currentHeader.icon : "utilities-terminal"
    Plasmoid.status: errorText !== "" ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.ActiveStatus

    toolTipMainText: currentHeader ? currentHeader.text : pluginTitle
    toolTipSubText: errorText !== "" ? errorText : (header.length > 1 ? header.map(h => h.text).join("\n") : "")

    compactRepresentation: CompactRepresentation {}
    fullRepresentation: FullRepresentation {}

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Run now")
            icon.name: "view-refresh"
            onTriggered: root.refresh()
        },
        PlasmaCore.Action {
            text: i18n("Edit script")
            icon.name: "document-edit"
            onTriggered: root.editScript()
        }
    ]

    function formatInterval(seconds) {
        if (seconds % 86400 === 0) return i18np("1 day", "%1 days", seconds / 86400);
        if (seconds % 3600 === 0) return i18np("1 hour", "%1 hours", seconds / 3600);
        if (seconds % 60 === 0) return i18np("1 minute", "%1 minutes", seconds / 60);
        return i18np("1 second", "%1 seconds", seconds);
    }

    // Single-quote a string for /bin/sh.
    function shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function run(cmd, callback) {
        // The executable engine keys sources by command line; a counter keeps them unique.
        const source = cmd + " #" + (++runCounter);
        callbacks[source] = callback;
        executable.connectSource(source);
    }

    function refresh(menuOpen) {
        if (busy) {
            refreshPending = true;
            pendingMenuOpen = pendingMenuOpen || !!menuOpen;
            return;
        }
        busy = true;
        refreshPending = false;
        pendingMenuOpen = false;
        let cmd = "python3 " + shq(helperPath) + " run " + shq(scriptPath) + " --timeout " + Math.max(1, cfg.timeout);
        if (dark) cmd += " --dark";
        if (menuOpen) cmd += " --menu-open";
        run(cmd, (code, stdout, stderr) => {
            busy = false;
            lastUpdate = new Date();
            if (refreshPending) {
                const open = pendingMenuOpen;
                Qt.callLater(() => refresh(open));
            }
            try {
                doc = JSON.parse(stdout);
                lastError = "";
            } catch (e) {
                lastError = stderr.trim() !== "" ? stderr.trim().split("\n").pop() : i18n("Helper failed (exit code %1)", code);
            }
        });
    }

    // Click on a dropdown item: open its link and/or run its command.
    function activate(item) {
        if (item.href) {
            Qt.openUrlExternally(item.href);
        }
        if (item.command) {
            let cmd = "python3 " + shq(helperPath) + " exec --script " + shq(scriptPath);
            if (item.terminal) cmd += " --terminal " + shq(cfg.terminalCommand || "konsole -e");
            if (dark) cmd += " --dark";
            cmd += " -- " + [item.command].concat(item.args).map(shq).join(" ");
            run(cmd, () => {
                if (item.refresh) refresh();
            });
        } else if (item.refresh) {
            refresh();
        }
        if (item.href || item.command) {
            root.expanded = false;
        }
    }

    function editScript() {
        Qt.openUrlExternally("file://" + scriptPath);
    }

    function openExamples() {
        Qt.openUrlExternally("file://" + examplesDir);
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const cb = root.callbacks[source];
            delete root.callbacks[source];
            if (cb) {
                cb(data["exit code"], data["stdout"] || "", data["stderr"] || "");
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: Math.max(1, root.interval) * 1000
        running: root.interval > 0
        repeat: true
        onTriggered: root.refresh(false)
    }

    // Several panel lines take turns, like in xbar.
    Timer {
        interval: Math.max(1, root.cfg.rotateSeconds) * 1000
        running: root.header.length > 1
        repeat: true
        onTriggered: root.headerIndex = (root.headerIndex + 1) % Math.max(1, root.header.length)
    }

    Component.onCompleted: refresh(false)

    onExpandedChanged: {
        if (root.expanded && (root.cfg.refreshOnOpen || (root.doc && root.doc.refreshOnOpen))) {
            refresh(true);
        }
    }

    onScriptPathChanged: {
        doc = null;
        headerIndex = 0;
        refresh(false);
    }

    Connections {
        target: Plasmoid.configuration
        function onValueChanged() {
            refreshTimer.restart();
        }
    }
}
