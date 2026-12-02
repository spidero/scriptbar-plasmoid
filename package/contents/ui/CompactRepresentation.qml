// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

// Panel: the current header line of the script (icon + text). In the system tray (square)
// or on a vertical panel only the icon is shown.
MouseArea {
    id: compact

    readonly property bool horizontal: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
    readonly property bool inTray: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentForcesSquarePlasmoids) !== 0
    readonly property var line: root.currentHeader
    readonly property bool showText: horizontal && !inTray && line !== null && line.text !== ""
    readonly property bool hasOwnIcon: line !== null && (line.icon !== "" || line.image !== "")
    readonly property bool showIcon: !showText || hasOwnIcon || root.cfg.showIcon || root.errorText !== ""

    Layout.minimumWidth: showText ? row.implicitWidth : Kirigami.Units.iconSizes.small
    Layout.preferredWidth: Layout.minimumWidth
    Layout.maximumWidth: showText ? Kirigami.Units.gridUnit * Math.max(3, root.cfg.maxWidth) : -1

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onClicked: mouse => {
        if (mouse.button === Qt.MiddleButton) {
            root.refresh(false);
        } else {
            root.expanded = !root.expanded;
        }
    }

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Item {
            visible: compact.showIcon
            Layout.fillHeight: true
            Layout.preferredWidth: compact.showText ? Math.min(height, Kirigami.Units.iconSizes.medium) : compact.width

            Kirigami.Icon {
                anchors.centerIn: parent
                width: compact.showText ? Math.min(parent.width, Kirigami.Units.iconSizes.smallMedium) : parent.width
                height: compact.showText ? width : parent.height
                visible: !(compact.line && compact.line.image)
                source: root.errorText !== "" && !(compact.line && compact.line.icon) ? "dialog-warning" : Plasmoid.icon
                active: compact.containsMouse
            }
            Image {
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height)
                height: width
                visible: !!(compact.line && compact.line.image)
                source: compact.line && compact.line.image ? compact.line.image : ""
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }

        PlasmaComponents3.Label {
            id: label
            visible: compact.showText
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            textFormat: Text.RichText
            text: compact.line ? compact.line.html : ""
            color: compact.line && compact.line.color ? compact.line.color : Kirigami.Theme.textColor
            font.family: compact.line && compact.line.font ? compact.line.font : Kirigami.Theme.defaultFont.family
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }
}
