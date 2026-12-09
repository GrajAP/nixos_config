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
  id: osdWindow
  required property var shell
  visible: shell.osdVisible
  color: "transparent"
  implicitWidth: 230; implicitHeight: 64
  anchors { bottom: true }
  margins.bottom: 70
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "quickshell-osd"
  Rectangle {
    anchors.fill: parent; radius: Theme.radiusMd; color: Theme.panel; border.color: Theme.border; border.width: 1
    RowLayout {
      anchors.fill: parent; anchors.margins: 14; spacing: 12
      Text {
        text: shell.osdKind === "brightness" ? "󰃠" : (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted ? "󰝟" : "")
        color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 22
      }
      Rectangle {
        Layout.fillWidth: true; Layout.preferredHeight: 8; radius: 4; color: Theme.surface
        Rectangle {
          height: parent.height; radius: parent.radius; color: Theme.accent
          width: parent.width * shell.osdValue
        }
      }
    }
  }
}
