import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs

PanelWindow {
    id: powerMenu
    required property var shell
    property real reveal: shell.powerVisible ? 1 : 0
    Behavior on reveal { enabled: Theme.framed; NumberAnimation { duration: Theme.motionPanel; easing.type: Easing.OutCubic } }
    visible: shell.powerVisible || reveal > 0
    focusable: shell.powerVisible || !visible
    color: "transparent"
    implicitWidth: 480; implicitHeight: 170
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    MouseArea {
      anchors.fill: parent
      enabled: shell.powerVisible
      onClicked: mouse => {
        const point = mapToItem(powerPanel, mouse.x, mouse.y);
        if (point.x < 0 || point.y < 0 || point.x > powerPanel.width || point.y > powerPanel.height)
          shell.powerVisible = false;
      }
    }
    PanelSkin {
      visible: Theme.framed
      anchors.fill: powerPanel
      attachTop: true
      transform: Translate { y: powerSlide.y }
    }
    Rectangle {
      id: powerPanel
      width: 450; height: 140
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.horizontalCenterOffset: Theme.framed ? (Theme.frameWidth - Theme.barWidth) / 2 : 0
      anchors.topMargin: Theme.frameWidth
      transform: Translate { id: powerSlide; y: (powerMenu.reveal - 1) * (powerPanel.height + Theme.frameRadius) }
      focus: shell.powerVisible
      radius: Theme.radiusLg; color: Theme.framed ? "transparent" : Theme.panel; border.width: 0
      // Flush against the top edge: square off the top corners so the panel
      // reads as hanging from it; only the bottom corners stay rounded.
      Rectangle {
        visible: !Theme.framed
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: parent.radius
        color: parent.color
      }
      RowLayout {
        anchors.fill: parent; anchors.margins: Theme.padLg; spacing: Theme.gapMd
        Repeater {
          model: [
            { icon: "󰌾", label: "Lock", command: ["secure-session-lock"] },
            { icon: "󰤄", label: "Suspend", command: ["sh", "-c", "secure-session-lock & sleep 0.5 && systemctl suspend"] },
            { icon: "󰜉", label: "Reboot", command: ["systemctl", "reboot"] },
            { icon: "󰐥", label: "Power", command: ["systemctl", "poweroff"] }
          ]
          Rectangle {
            required property var modelData
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 12
            color: Theme.framed && powerMouse.containsMouse ? Theme.accent : Theme.surface
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            ColumnLayout {
              anchors.centerIn: parent
              Text { text: parent.parent.modelData.icon; color: Theme.framed && powerMouse.containsMouse ? Theme.panel : Theme.text; font.family: Theme.font; font.pixelSize: 28; Layout.alignment: Qt.AlignHCenter }
              Text { text: parent.parent.modelData.label; color: Theme.framed && powerMouse.containsMouse ? Theme.panel : Theme.text; font.family: Theme.framed ? Theme.fontSans : Theme.font; font.pixelSize: 11; Layout.alignment: Qt.AlignHCenter }
            }
            MouseArea {
              id: powerMouse
              anchors.fill: parent
              hoverEnabled: Theme.framed
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                shell.powerVisible = false;
                if (parent.modelData.command.length > 0) Quickshell.execDetached(parent.modelData.command);
              }
            }
          }
        }
      }
      Keys.onEscapePressed: shell.powerVisible = false
    }
  }
