import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import qs

PanelWindow {
  id: toolStatusWindow
  required property var shell
  property real reveal: shell.toolStatusVisible ? 1 : 0
  Behavior on reveal { enabled: Theme.framed; NumberAnimation { duration: Theme.motionMedium; easing.type: Easing.OutCubic } }
  visible: shell.toolStatusVisible || reveal > 0
  color: "transparent"
  implicitWidth: 330
  implicitHeight: 78 + Theme.frameWidth
  // Framed: hangs from the top edge, because the OSD grows from the bottom one.
  anchors { top: Theme.framed; bottom: !Theme.framed; left: Theme.framed; right: Theme.framed }
  margins { bottom: Theme.framed ? 0 : 144; left: Theme.frameWidth; right: Theme.framed ? Theme.barWidth : 0 }
  mask: Theme.framed ? noInput : null
  Region { id: noInput }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "quickshell-tool-status"
  PanelSkin {
    visible: Theme.framed
    anchors.fill: toolStatusPanel
    attachTop: true
    transform: Translate { y: toolStatusSlide.y }
  }
  Rectangle {
    id: toolStatusPanel
    width: 330; height: 78
    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
    transform: Translate { id: toolStatusSlide; y: (toolStatusWindow.reveal - 1) * toolStatusWindow.height }
    radius: 14
    color: Theme.framed ? "transparent" : Theme.background
    border.color: shell.toolBusy ? Theme.accent : Theme.border
    border.width: Theme.framed ? 0 : 1
    RowLayout {
      anchors.fill: parent
      anchors.margins: 14
      spacing: 12
      Text {
        text: shell.toolStatusTitle === "Voice to text" ? "󰍬" : "󰄀"
        color: Theme.accent
        font.family: Theme.fontIcon
        font.pixelSize: 24
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: 2
        Text { text: shell.toolStatusTitle; color: Theme.text; font.family: Theme.fontSans; font.bold: true }
        Text { text: shell.toolStatusDetail; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
      }
    }
  }
}
