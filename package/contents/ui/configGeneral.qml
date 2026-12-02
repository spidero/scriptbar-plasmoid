// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_script: script.text
    property alias cfg_intervalOverride: intervalOverride.value
    property alias cfg_refreshOnOpen: refreshOnOpen.checked
    property alias cfg_timeout: timeout.value
    property alias cfg_rotateSeconds: rotateSeconds.value
    property alias cfg_maxWidth: maxWidth.value
    property alias cfg_showIcon: showIcon.checked
    property alias cfg_terminalCommand: terminalCommand.text

    readonly property string examplesDir: decodeURIComponent(Qt.resolvedUrl("../examples/").toString().replace(/^file:\/\//, ""))

    Dialogs.FileDialog {
        id: fileDialog
        title: i18n("Choose a plugin script")
        currentFolder: script.text !== "" ? "file://" + script.text.substring(0, script.text.lastIndexOf("/")) : "file://" + examplesDir
        onAccepted: script.text = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
    }

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18n("Script:")
            QQC2.TextField {
                id: script
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                placeholderText: i18n("bundled example: system.10s.sh")
            }
            QQC2.Button {
                icon.name: "document-open"
                text: i18n("Browse...")
                onClicked: fileDialog.open()
            }
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            text: i18n("Any executable that prints text: an xbar / BitBar / Argos plugin works as it is. The refresh interval comes from the file name, e.g. weather.15m.py runs every 15 minutes.")
        }
        RowLayout {
            QQC2.Button {
                icon.name: "folder-open"
                text: i18n("Example scripts")
                onClicked: Qt.openUrlExternally("file://" + examplesDir)
            }
            QQC2.Button {
                icon.name: "internet-web-browser"
                text: i18n("xbar plugin collection")
                onClicked: Qt.openUrlExternally("https://xbarapp.com/docs/plugins/")
            }
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            id: intervalOverride
            Kirigami.FormData.label: i18n("Run every (seconds):")
            from: 0
            to: 86400
            textFromValue: (value, locale) => value === 0 ? i18n("from file name") : Number(value).toLocaleString(locale, "f", 0)
            valueFromText: (text, locale) => text === i18n("from file name") ? 0 : Number.fromLocaleString(locale, text)
        }
        QQC2.CheckBox {
            id: refreshOnOpen
            text: i18n("Also run when the popup opens")
        }
        QQC2.SpinBox {
            id: timeout
            Kirigami.FormData.label: i18n("Stop the script after (seconds):")
            from: 1
            to: 600
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            id: rotateSeconds
            Kirigami.FormData.label: i18n("Switch panel lines every (seconds):")
            from: 1
            to: 600
        }
        QQC2.SpinBox {
            id: maxWidth
            Kirigami.FormData.label: i18n("Maximum panel width:")
            from: 3
            to: 60
        }
        QQC2.CheckBox {
            id: showIcon
            text: i18n("Show an icon next to the text")
        }
        QQC2.TextField {
            id: terminalCommand
            Kirigami.FormData.label: i18n("Terminal command:")
            QQC2.ToolTip.text: i18n("Used for actions with terminal=true, e.g. \"konsole -e\", \"kitty\" or \"alacritty -e\".")
            QQC2.ToolTip.visible: hovered
        }
    }
}
