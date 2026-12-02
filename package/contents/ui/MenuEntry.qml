// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

// One dropdown line of the script: a separator, an action or a submenu (children nest via Loader).
ColumnLayout {
    id: entry

    property var item
    property int depth: 0
    property bool expanded: false
    readonly property bool hasChildren: !item.separator && item.children.length > 0
    readonly property bool actionable: !item.separator && !item.disabled && (item.href !== "" || item.command !== "" || item.refresh)

    spacing: 0

    Kirigami.Separator {
        visible: entry.item.separator
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Layout.leftMargin: entry.depth * Kirigami.Units.gridUnit
    }

    PlasmaComponents3.ItemDelegate {
        id: delegate
        visible: !entry.item.separator
        Layout.fillWidth: true
        Layout.leftMargin: entry.depth * Kirigami.Units.gridUnit
        enabled: !entry.item.disabled
        hoverEnabled: entry.actionable || entry.hasChildren
        onClicked: {
            if (entry.hasChildren) {
                entry.expanded = !entry.expanded;
            } else if (entry.actionable) {
                root.activate(entry.item);
            }
        }

        PlasmaComponents3.ToolTip.text: entry.item.tooltip || ""
        PlasmaComponents3.ToolTip.visible: hovered && (entry.item.tooltip || "") !== ""

        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                visible: !!entry.item.checked
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                source: "checkmark"
            }
            Kirigami.Icon {
                visible: !entry.item.separator && entry.item.icon !== "" && entry.item.image === ""
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                source: entry.item.icon || ""
            }
            Image {
                visible: !entry.item.separator && entry.item.image !== ""
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                Layout.preferredWidth: implicitHeight > 0 ? implicitWidth * Layout.preferredHeight / implicitHeight : Layout.preferredHeight
                source: entry.item.image || ""
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                textFormat: Text.RichText
                wrapMode: Text.Wrap
                text: entry.item.html || ""
                color: entry.item.color ? entry.item.color : Kirigami.Theme.textColor
                opacity: entry.item.disabled ? 0.6 : 1
                font.family: entry.item.font ? entry.item.font : Kirigami.Theme.defaultFont.family
                font.pointSize: entry.item.size > 0 ? entry.item.size : Kirigami.Theme.defaultFont.pointSize
            }
            Kirigami.Icon {
                visible: entry.actionable && !entry.hasChildren && (entry.item.href !== "" || entry.item.command !== "")
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                opacity: delegate.hovered ? 0.8 : 0.35
                source: entry.item.href !== "" && entry.item.command === "" ? "link"
                    : (entry.item.terminal ? "utilities-terminal" : "system-run")
            }
            Kirigami.Icon {
                visible: entry.hasChildren
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                source: entry.expanded ? "arrow-down" : "arrow-right"
            }
        }
    }

    Repeater {
        model: entry.expanded ? entry.item.children : []
        delegate: Loader {
            required property var modelData
            Layout.fillWidth: true
            source: "MenuEntry.qml"
            onLoaded: {
                item.item = modelData;
                item.depth = entry.depth + 1;
            }
        }
    }
}
