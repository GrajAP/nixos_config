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
  property real reveal: shell.osdVisible ? 1 : 0
  Behavior on reveal { enabled: Theme.framed; NumberAnimation { duration: Theme.motionMedium; easing.type: Easing.OutCubic } }
  visible: shell.osdVisible || reveal > 0
  color: "transparent"
  implicitWidth: 230; implicitHeight: 64 + Theme.frameWidth
  // Framed: as wide as the screen without the bar, so the panel is centred in
  // the frame. Clicks pass through.
  anchors { bottom: true; left: Theme.framed; right: Theme.framed }
  margins { bottom: Theme.framed ? 0 : 70; left: Theme.frameWidth; right: Theme.framed ? Theme.barWidth : 0 }
  mask: Theme.framed ? noInput : null
  Region { id: noInput }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "quickshell-osd"
  PanelSkin {
    visible: Theme.framed
    anchors.fill: osdPanel
    attachBottom: true
    transform: Translate { y: osdSlide.y }
  }
  Rectangle {
    id: osdPanel
    width: 230; height: 64
    anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
    transform: Translate { id: osdSlide; y: (1 - osdWindow.reveal) * osdWindow.height }
    radius: Theme.radiusMd; color: Theme.framed ? "transparent" : Theme.panel; border.color: Theme.border; border.width: Theme.framed ? 0 : 1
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
