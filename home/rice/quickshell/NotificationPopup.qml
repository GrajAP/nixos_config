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
  id: notificationPopup
  required property var shell
  readonly property bool open: shell.notificationPopupVisible && shell.latestNotification !== null
  property real reveal: open ? 1 : 0
  Behavior on reveal { enabled: Theme.framed; NumberAnimation { duration: Theme.motionPanel; easing.type: Easing.OutCubic } }
  visible: open || reveal > 0
  color: "transparent"
  implicitWidth: 460
  implicitHeight: notificationPopupCard.implicitHeight + (Theme.framed ? Theme.frameWidth + Theme.frameRadius : 8)
  anchors { top: true; right: true }
  margins { top: Theme.framed ? 0 : 18; right: Theme.framed ? Theme.barWidth : 52 }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "quickshell-notification-popup"
  PanelSkin {
    visible: Theme.framed
    anchors.fill: notificationPopupCard
    attachTop: true
    attachRight: true
    color: Theme.panel
    transform: Translate { x: notificationSlide.x }
  }
  Rectangle {
    id: notificationPopupCard
    transform: Translate { id: notificationSlide; x: (1 - notificationPopup.reveal) * notificationPopup.width }
    readonly property bool critical: shell.notificationIsCritical(shell.latestNotification)
    readonly property color accentColor: shell.notificationAccent(shell.latestNotification)
    anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.framed ? 0 : 4; topMargin: Theme.framed ? Theme.frameWidth : 4; leftMargin: Theme.framed ? Theme.frameRadius : 4 }
    implicitHeight: notificationPopupContent.implicitHeight + Theme.padLg * 2
    radius: Theme.radiusLg
    color: Theme.framed ? "transparent" : critical ? shell.notificationTintedSurface(Theme.panel, Theme.danger, 0.16) : Theme.panel
    border.color: critical ? Theme.danger : Theme.border
    border.width: Theme.framed ? 0 : (critical ? 2 : 1)
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: shell.notificationPopupVisible = false
    }
    RowLayout {
      id: notificationPopupContent
      anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.padLg }
      spacing: Theme.gapMd
      Rectangle {
        Layout.alignment: Qt.AlignTop
        implicitWidth: 54; implicitHeight: 54
        radius: Theme.radiusMd
        color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.16)
        border.color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.4)
        border.width: 1
        IconImage {
          anchors.centerIn: parent
          implicitSize: 30
          source: shell.latestNotification
            ? Quickshell.iconPath(shell.latestNotification.appIcon || "", shell.notificationFallbackIcon(shell.latestNotification))
            : ""
        }
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: 5
        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.gapSm
          Text { text: shell.latestNotification ? shell.latestNotification.appName : ""; color: notificationPopupCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
          Text { text: shell.latestNotification ? shell.notificationTimeLabel(shell.latestNotification) : ""; color: shell.secondaryText; font.family: Theme.fontMono; font.pixelSize: 11 }
        }
        Text { Layout.fillWidth: true; text: shell.latestNotification ? shell.latestNotification.summary : ""; color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 16; wrapMode: Text.Wrap }
        Text { visible: text.length > 0; Layout.fillWidth: true; text: shell.latestNotification ? shell.latestNotification.body : ""; color: Theme.text; opacity: 0.86; font.family: Theme.fontSans; font.pixelSize: 13; lineHeight: 1.15; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 4; textFormat: Text.PlainText }
        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.gapSm
          visible: shell.latestNotification && shell.latestNotification.actions.length > 0
          Repeater {
            model: shell.latestNotification ? shell.latestNotification.actions : []
            Rectangle {
              required property var modelData
              implicitWidth: popupActionLabel.implicitWidth + 24; implicitHeight: 34
              radius: Theme.radiusSm
              color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.16)
              border.color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.38)
              Text { id: popupActionLabel; anchors.centerIn: parent; text: parent.modelData.text; color: notificationPopupCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 12 }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  parent.modelData.invoke();
                  shell.notificationPopupVisible = false;
                }
              }
            }
          }
        }
      }
      Rectangle {
        Layout.alignment: Qt.AlignTop
        implicitWidth: 32; implicitHeight: 32
        radius: Theme.radiusSm
        color: shell.hoverSurface
        Text { anchors.centerIn: parent; text: "×"; color: shell.secondaryText; font.family: Theme.fontSans; font.pixelSize: 20 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shell.notificationPopupVisible = false }
      }
    }
  }
}
