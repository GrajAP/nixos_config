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
  visible: shell.toolStatusVisible
  color: "transparent"
  implicitWidth: 330
  implicitHeight: 78
  anchors { bottom: true }
  margins.bottom: 144
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "quickshell-tool-status"
  Rectangle {
    anchors.fill: parent
    radius: 14
    color: Theme.background
    border.color: shell.toolBusy ? Theme.accent : Theme.border
    border.width: 1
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
