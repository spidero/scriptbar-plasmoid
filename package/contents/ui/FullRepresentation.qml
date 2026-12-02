// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

PlasmaExtras.Representation {
    id: full

    Layout.minimumWidth: Kirigami.Units.gridUnit * 16
    Layout.minimumHeight: Kirigami.Units.gridUnit * 8
    Layout.preferredWidth: Kirigami.Units.gridUnit * 22
    Layout.preferredHeight: Math.min(Kirigami.Units.gridUnit * 30, Math.max(Kirigami.Units.gridUnit * 10, column.implicitHeight + Kirigami.Units.gridUnit * 4))

    collapseMarginsHint: true

    // Several header lines are also listed at the top of the dropdown (unless dropdown=false).
    readonly property var entries: {
        const top = root.header.length > 1 ? root.header.filter(h => h.dropdown) : [];
        if (top.length > 0 && root.items.length > 0) {
            return top.concat([{ separator: true, children: [] }]).concat(root.items);
        }
        return top.concat(root.items);
    }

    header: PlasmaExtras.PlasmoidHeading {
        contentItem: RowLayout {
            Kirigami.Heading {
                Layout.fillWidth: true
                level: 3
                text: root.pluginTitle
                elide: Text.ElideRight
            }
            PlasmaComponents3.BusyIndicator {
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
                running: root.busy
                visible: root.busy
            }
            PlasmaComponents3.ToolButton {
                icon.name: "view-refresh"
                enabled: !root.busy
                onClicked: root.refresh(true)
                PlasmaComponents3.ToolTip.text: i18n("Run now")
                PlasmaComponents3.ToolTip.visible: hovered
                Accessible.name: i18n("Run now")
            }
            PlasmaComponents3.ToolButton {
                icon.name: "document-edit"
                onClicked: root.editScript()
                PlasmaComponents3.ToolTip.text: i18n("Edit script")
                PlasmaComponents3.ToolTip.visible: hovered
                Accessible.name: i18n("Edit script")
            }
            PlasmaComponents3.ToolButton {
                icon.name: "configure"
                onClicked: Plasmoid.internalAction("configure").trigger()
                PlasmaComponents3.ToolTip.text: i18n("Configure...")
                PlasmaComponents3.ToolTip.visible: hovered
                Accessible.name: i18n("Configure...")
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: root.errorText !== ""
            text: root.errorText
            actions: [
                Kirigami.Action {
                    text: i18n("Edit script")
                    icon.name: "document-edit"
                    onTriggered: root.editScript()
                }
            ]
        }

        PlasmaComponents3.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true

            contentItem: Flickable {
                contentWidth: width
                contentHeight: column.implicitHeight
                clip: true

                ColumnLayout {
                    id: column
                    width: parent.width
                    spacing: 0

                    Repeater {
                        model: full.entries
                        delegate: MenuEntry {
                            required property var modelData
                            Layout.fillWidth: true
                            item: modelData
                        }
                    }
                }
            }
        }

        PlasmaExtras.PlaceholderMessage {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignCenter
            visible: full.entries.length === 0 && root.errorText === ""
            iconName: "utilities-terminal"
            text: root.doc ? i18n("The script has no menu items") : i18n("Running the script...")
            explanation: root.doc ? i18n("Lines after \"---\" in the script output appear here.") : ""
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            visible: root.doc !== null
            text: root.interval > 0
                ? i18n("Updated %1, every %2", Qt.formatTime(root.lastUpdate, Qt.locale().timeFormat(Locale.ShortFormat)), root.formatInterval(root.interval))
                : i18n("Updated %1", Qt.formatTime(root.lastUpdate, Qt.locale().timeFormat(Locale.ShortFormat)))
        }
    }
}
