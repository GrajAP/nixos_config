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
  id: notificationHistoryWindow
  required property var shell
  property real reveal: shell.notificationHistoryVisible ? 1 : 0
  Behavior on reveal { enabled: Theme.framed; NumberAnimation { duration: Theme.motionPanel; easing.type: Easing.OutCubic } }
  visible: shell.notificationHistoryVisible || reveal > 0
  focusable: shell.notificationHistoryVisible || !visible
  color: "transparent"
  anchors { top: true; left: true; right: true; bottom: true }
  exclusionMode: ExclusionMode.Ignore
  // Framed: the surface ends at the bar, so the panel slides out from behind it.
  margins.right: Theme.framed ? Theme.barWidth : 0
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "quickshell-notification-history"

  MouseArea {
    anchors.fill: parent
    onClicked: mouse => {
      const point = mapToItem(notificationPanel, mouse.x, mouse.y);
      if (point.x < 0 || point.y < 0 || point.x > notificationPanel.width || point.y > notificationPanel.height)
        shell.notificationHistoryVisible = false;
    }
  }

  PanelSkin {
    visible: Theme.framed
    anchors.fill: notificationPanel
    attachTop: true
    attachRight: true
    attachBottom: true
    transform: Translate { x: historySlide.x }
  }

  Rectangle {
    id: notificationPanel
    width: Math.min(Theme.framed ? 440 : 560, parent.width - 20)
    transform: Translate { id: historySlide; x: (1 - notificationHistoryWindow.reveal) * (notificationPanel.width + Theme.frameRadius) }
    anchors {
      top: parent.top
      right: parent.right
      bottom: parent.bottom
      topMargin: Theme.framed ? Theme.frameWidth : 18
      rightMargin: Theme.framed ? 0 : 54
      bottomMargin: Theme.framed ? Theme.frameWidth : 18
    }
    radius: Theme.radiusXl; color: Theme.framed ? "transparent" : Theme.panel; border.color: Theme.border; border.width: Theme.framed ? 0 : 1
    ColumnLayout {
      anchors.fill: parent; anchors.margins: Theme.padLg; spacing: Theme.gapMd
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapSm
        Text { text: "Notifications"; color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 22 }
        Rectangle {
          implicitWidth: notificationCount.implicitWidth + 16; implicitHeight: 26
          radius: Theme.radiusSm
          color: Theme.accentSoft
          Text { id: notificationCount; anchors.centerIn: parent; text: String(notificationCenter.trackedNotifications.values.length); color: Theme.accent; font.family: Theme.fontMono; font.bold: true; font.pixelSize: 11 }
        }
        Item { Layout.fillWidth: true }
        Rectangle {
          implicitWidth: clearNotificationsLabel.implicitWidth + 24; implicitHeight: 34
          radius: Theme.radiusSm
          color: shell.hoverSurface
          Text { id: clearNotificationsLabel; anchors.centerIn: parent; text: "Clear all"; color: Theme.accent; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 12 }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: notificationCenter.clear() }
        }
      }
      ListView {
        id: notificationHistoryList
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: Theme.gapSm; clip: true
        model: notificationCenter.trackedNotifications
        Text {
          anchors.centerIn: parent
          visible: notificationCenter.trackedNotifications.values.length === 0
          text: "󰂚\nYou’re all caught up"
          color: shell.faintText
          font.family: Theme.fontIcon
          font.pixelSize: 17
          lineHeight: 1.5
          horizontalAlignment: Text.AlignHCenter
        }
        delegate: Rectangle {
          id: notificationHistoryCard
          required property var modelData
          readonly property bool critical: shell.notificationIsCritical(modelData)
          readonly property color accentColor: shell.notificationAccent(modelData)
          width: ListView.view.width; height: historyCardContent.implicitHeight + 28
          radius: Theme.radiusMd
          color: critical ? shell.notificationTintedSurface(Theme.surface, Theme.danger, 0.14) : Theme.surface
          border.color: critical ? Theme.danger : "transparent"
          border.width: critical ? 1 : 0
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: notificationHistoryCard.modelData.dismiss()
          }
          RowLayout {
            id: historyCardContent
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: Theme.gapMd
            Rectangle {
              Layout.alignment: Qt.AlignTop
              implicitWidth: 48; implicitHeight: 48
              radius: Theme.radiusMd
              color: Qt.rgba(notificationHistoryCard.accentColor.r, notificationHistoryCard.accentColor.g, notificationHistoryCard.accentColor.b, 0.15)
              IconImage {
                anchors.centerIn: parent
                implicitSize: 27
                source: Quickshell.iconPath(notificationHistoryCard.modelData.appIcon || "", shell.notificationFallbackIcon(notificationHistoryCard.modelData))
              }
            }
            ColumnLayout {
              Layout.fillWidth: true
              spacing: 5
              RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapSm
                Text { text: notificationHistoryCard.modelData.appName; color: notificationHistoryCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                Text { text: shell.notificationTimeLabel(notificationHistoryCard.modelData); color: shell.secondaryText; font.family: Theme.fontMono; font.pixelSize: 10 }
                Rectangle {
                  implicitWidth: 28; implicitHeight: 28; radius: Theme.radiusXs; color: shell.hoverSurface
                  Text { anchors.centerIn: parent; text: "×"; color: shell.secondaryText; font.family: Theme.fontSans; font.pixelSize: 18 }
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: notificationHistoryCard.modelData.dismiss() }
                }
              }
              Text { Layout.fillWidth: true; text: notificationHistoryCard.modelData.summary; color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 15; wrapMode: Text.Wrap }
              Text { visible: text.length > 0; Layout.fillWidth: true; text: notificationHistoryCard.modelData.body; color: Theme.text; opacity: 0.82; font.family: Theme.fontSans; font.pixelSize: 13; lineHeight: 1.15; wrapMode: Text.Wrap; textFormat: Text.PlainText }
              RowLayout {
                Layout.fillWidth: true; visible: notificationHistoryCard.modelData.actions.length > 0; spacing: Theme.gapSm
                Repeater {
                  model: notificationHistoryCard.modelData.actions
                  Rectangle {
                    required property var modelData
                    implicitWidth: historyActionLabel.implicitWidth + 22; implicitHeight: 32; radius: Theme.radiusSm
                    color: Qt.rgba(notificationHistoryCard.accentColor.r, notificationHistoryCard.accentColor.g, notificationHistoryCard.accentColor.b, 0.14)
                    Text { id: historyActionLabel; anchors.centerIn: parent; text: parent.modelData.text; color: notificationHistoryCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData.invoke() }
                  }
                }
              }
            }
          }
        }
      }
    }
    Keys.onEscapePressed: shell.notificationHistoryVisible = false
  }
}
