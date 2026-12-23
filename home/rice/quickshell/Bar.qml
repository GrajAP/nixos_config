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
  id: bar
  required property var shell
  required property var modelData
  screen: modelData
  visible: shell.barVisible && modelData.name === shell.primaryScreenName()
  color: Theme.background
  implicitWidth: 44
  anchors { top: true; right: true; bottom: true }
  exclusiveZone: visible ? 44 : 0

  MouseArea {
    anchors.fill: parent
    onClicked: if (!shell.screenshotCaptureActive) shell.closeTransientPanels()
  }

  Item {
    anchors.fill: parent
    anchors.margins: 3

    BarWorkspaceList {
      id: workspaceStack
      shell: bar.shell
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
    }

    Item {
      id: calendarBarRegion
      anchors.top: workspaceStack.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: barActionStack.top
      anchors.topMargin: 8
      anchors.bottomMargin: 8
      clip: true

    ColumnLayout {
      id: calendarBarStack
      anchors.centerIn: parent
      width: 38
      spacing: 7
      visible: calendarBarRegion.height >= 56

      Item {
        id: agendaEventCard
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: 36
        Layout.preferredHeight: 48
        readonly property var nextEvent: shell.nextAgendaEvent()
        readonly property bool urgent: {
          const minutes = nextEvent ? shell.calendarEventMinutesUntil(nextEvent) : null;
          return minutes !== null && nextEvent.date === shell.dateKey(clock.date) && minutes < 60;
        }
        readonly property int todayCount: shell.agendaTodayTaskCount()

        ColumnLayout {
          anchors.fill: parent
          spacing: 0
          Text {
            Layout.fillWidth: true
            text: agendaEventCard.urgent ? "󰀦" : "󰃭"
            color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.nextEvent ? Theme.accent : Theme.muted)
            font.family: Theme.fontIcon
            font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
          }
          Text {
            Layout.fillWidth: true
            text: shell.agendaEventPrimaryLabel(agendaEventCard.nextEvent)
            color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.nextEvent ? Theme.text : Theme.muted)
            font.family: Theme.fontMono
            font.pixelSize: 9
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
          }
          Row {
            Layout.alignment: Qt.AlignHCenter
            spacing: 2
            Text {
              text: "󰄬"
              color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.todayCount > 0 ? Theme.accent : Theme.muted)
              font.family: Theme.fontIcon
              font.pixelSize: 9
            }
            Text {
              text: String(agendaEventCard.todayCount)
              color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.todayCount > 0 ? Theme.text : Theme.muted)
              font.family: Theme.fontMono
              font.pixelSize: 9
              font.bold: true
            }
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (agendaEventCard.nextEvent && agendaEventCard.nextEvent.date)
              shell.selectCalendarDate(agendaEventCard.nextEvent.date, true);
            shell.toggleWidget("calendar");
          }
        }
      }
    }
    }

    ColumnLayout {
      id: barActionStack
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      spacing: 7

    Rectangle {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      id: trayToggle
      radius: 8
      color: shell.barWidgetBackground("tray")
      border.color: shell.barWidgetBorder("tray")
      border.width: 1
      Text {
        anchors.centerIn: parent
        text: "󰅁"
        color: shell.barWidgetText("tray", Theme.text)
        font.family: Theme.fontIcon
        font.pixelSize: 16
      }
      MouseArea {
        id: trayToggleMouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: shell.toggleWidget("tray")
      }
    }

    Rectangle {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      id: kanataIcon
      visible: !shell.lean
      radius: 8
      color: {
        if (!shell.kanataKnown) return Theme.surface;
        return shell.kanataActive ? Theme.accent : "transparent";
      }
      border.color: !shell.kanataKnown ? Theme.danger : (shell.kanataActive ? Theme.accent : Theme.border)
      border.width: 1
      Text {
        anchors.centerIn: parent
        text: ""
        color: shell.kanataActive ? Theme.background : (shell.kanataKnown ? Theme.text : Theme.danger)
        font.family: Theme.fontIcon
        font.pixelSize: 18
        font.bold: true
      }
      MouseArea {
        anchors.fill: parent
        id: kanataMouse
        cursorShape: Qt.PointingHandCursor
        propagateComposedEvents: true
        onClicked: {
          if (kanataToggleAction.running) return;
          kanataToggleAction.running = true;
        }
      }
    }

    Rectangle {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      id: dndIcon
      radius: 8
      color: {
        if (shell.dndEnabled) return Theme.accent;
        return shell.cs2Running ? Theme.warning : "transparent";
      }
      border.color: {
        if (shell.dndEnabled) return Theme.accent;
        return shell.cs2Running ? Theme.warning : "transparent";
      }
      border.width: 1
      Text {
        anchors.centerIn: parent
        text: shell.notificationsSilenced ? "󰂛" : "󰂚"
        color: shell.notificationsSilenced ? Theme.background : Theme.text
        font.family: Theme.fontIcon
        font.pixelSize: 18
      }
      MouseArea {
        anchors.fill: parent
        id: dndMouse
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (dndToggleAction.running) return;
          dndToggleAction.running = true;
        }
      }
    }

    Item {
      Layout.alignment: Qt.AlignHCenter
      id: batteryButton
      // Only on machines that actually have a pack: grajpap is a desktop and
      // a permanent "no battery" glyph there would just be noise.
      visible: shell.batteryHasPack
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      ToolTip.visible: false
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.barWidgetBackground("battery")
        border.color: shell.barWidgetBorder("battery")
        border.width: 1
      }
      // Cell outline plus a fill bar whose width tracks the charge, so the
      // level is readable at a glance without opening the panel.
      Item {
        anchors.centerIn: parent
        width: 18
        height: 12
        Rectangle {
          id: batteryGlyphCell
          anchors.verticalCenter: parent.verticalCenter
          width: 16
          height: 10
          radius: 2.5
          color: "transparent"
          border.color: Theme.border
          border.width: 1.2
          Rectangle {
            x: 1.5
            y: 1.5
            height: parent.height - 3
            radius: 1.5
            color: shell.batteryBarColor
            width: shell.batteryCapacity < 0
              ? 0
              : Math.max(0, (parent.width - 3) * Math.min(1, shell.batteryCapacity / 100))
            Behavior on width { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
          }
        }
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: batteryGlyphCell.right
          anchors.leftMargin: 1
          width: 1.5
          height: 5
          radius: 0.75
          color: Theme.border
        }
      }
      MouseArea {
        id: batteryMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: shell.showHoverWidget("battery")
        onExited: shell.leaveHoverWidgetButton("battery")
        onClicked: shell.showHoverWidget("battery", false)
      }
    }

    Item {
      Layout.alignment: Qt.AlignHCenter
      id: mediaButton
      visible: !shell.lean
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      ToolTip.visible: false
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.barWidgetBackground("media")
        border.color: shell.barWidgetBorder("media")
        border.width: 1
      }
      Text { anchors.centerIn: parent; text: ""; color: shell.barWidgetText("media", shell.mediaPlayer ? Theme.text : Theme.muted); font.family: Theme.fontIcon; font.pixelSize: 17 }
      MouseArea {
        id: mediaMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: shell.showHoverWidget("media")
        onExited: shell.leaveHoverWidgetButton("media")
        onClicked: shell.showHoverWidget("media", false)
      }
    }

    Item {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      id: audioButton
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.barWidgetBackground("audio")
        border.color: shell.barWidgetBorder("audio")
        border.width: 1
      }
      Text {
        id: audioGlyph
        anchors.centerIn: parent
        text: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio
          ? (Pipewire.defaultAudioSink.audio.muted ? "󰝟" : "") : ""
        color: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted
          ? Theme.danger
          : shell.barWidgetText("audio", Theme.text)
        font.family: Theme.fontIcon
        font.pixelSize: 16
      }
      MouseArea {
        id: audioMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: shell.showHoverWidget("audio")
        onExited: shell.leaveHoverWidgetButton("audio")
        onClicked: shell.showHoverWidget("audio", false)
        onWheel: wheel => {
          if (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio)
            Pipewire.defaultAudioSink.audio.volume = Math.max(0, Math.min(1.5, Pipewire.defaultAudioSink.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)));
        }
      }
    }

    Item {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      id: nightLightButton
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.barWidgetBackground("nightlight")
        border.color: shell.barWidgetBorder("nightlight")
        border.width: 1
      }
      Text {
        anchors.centerIn: parent
        text: "\udb81\udd94"
        color: shell.barWidgetText("nightlight", Theme.text)
        font.family: Theme.fontIcon
        font.pixelSize: 17
      }
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: shell.showHoverWidget("nightlight")
        onExited: shell.leaveHoverWidgetButton("nightlight")
        onClicked: shell.showHoverWidget("nightlight", false)
      }
    }

    Item {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      id: weatherButton
      clip: true
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.barWidgetBackground("weather")
        border.color: shell.barWidgetBorder("weather")
        border.width: 1
      }
      Column {
        anchors.centerIn: parent
        width: 30
        height: 28
        spacing: 0

        Canvas {
          id: barWeatherGlyph
          anchors.horizontalCenter: parent.horizontalCenter
          width: 18
          height: 15
          readonly property color iconColor: shell.barWidgetText("weather", Theme.text)
          readonly property string iconKind: shell.weatherIconKind()
          onIconColorChanged: requestPaint()
          onIconKindChanged: requestPaint()
          onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.strokeStyle = iconColor;
            ctx.fillStyle = iconColor;
            ctx.lineWidth = 1.35;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            const kind = iconKind;
            if (kind === "sun" || kind === "partly") {
              ctx.beginPath();
              ctx.arc(kind === "partly" ? 6 : 9, kind === "partly" ? 5 : 6, kind === "partly" ? 2.8 : 3.4, 0, Math.PI * 2);
              ctx.stroke();
              for (let i = 0; i < 8; i++) {
                const angle = (Math.PI * 2 * i) / 8;
                const cx = kind === "partly" ? 6 : 9;
                const cy = kind === "partly" ? 5 : 6;
                const inner = kind === "partly" ? 4.2 : 5;
                const outer = kind === "partly" ? 5.6 : 6.5;
                ctx.beginPath();
                ctx.moveTo(cx + Math.cos(angle) * inner, cy + Math.sin(angle) * inner);
                ctx.lineTo(cx + Math.cos(angle) * outer, cy + Math.sin(angle) * outer);
                ctx.stroke();
              }
            }
            if (kind !== "sun") {
              ctx.beginPath();
              ctx.moveTo(4.2, 11.8);
              ctx.lineTo(13.4, 11.8);
              ctx.bezierCurveTo(15.4, 11.8, 16.6, 10.5, 16.6, 8.9);
              ctx.bezierCurveTo(16.6, 7.2, 15.2, 5.9, 13.3, 6.1);
              ctx.bezierCurveTo(12.4, 3.7, 10.3, 2.5, 8.1, 2.9);
              ctx.bezierCurveTo(6.1, 3.2, 4.8, 4.5, 4.2, 6.4);
              ctx.bezierCurveTo(2.4, 6.6, 1.3, 7.8, 1.3, 9.3);
              ctx.bezierCurveTo(1.3, 10.8, 2.5, 11.8, 4.2, 11.8);
              ctx.stroke();
              if (kind === "rain" || kind === "storm") {
                for (const x of [5.5, 9, 12.5]) {
                  ctx.beginPath();
                  ctx.moveTo(x, 13.2);
                  ctx.lineTo(x - 0.9, 14.4);
                  ctx.stroke();
                }
              } else if (kind === "snow") {
                for (const x of [6.2, 11.8]) {
                  ctx.beginPath();
                  ctx.moveTo(x - 0.9, 13.7);
                  ctx.lineTo(x + 0.9, 13.7);
                  ctx.moveTo(x, 12.8);
                  ctx.lineTo(x, 14.6);
                  ctx.stroke();
                }
              }
            }
          }
        }
        Text {
          width: parent.width
          height: 13
          text: shell.weatherData && shell.weatherData.temperature !== null && shell.weatherData.temperature !== undefined ? Math.round(shell.weatherData.temperature) + "°" : "-"
          color: shell.barWidgetText("weather", Theme.text)
          font.family: Theme.fontSans
          font.pixelSize: 10
          font.bold: true
          lineHeightMode: Text.FixedHeight
          lineHeight: 13
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          minimumPixelSize: 9
          fontSizeMode: Text.Fit
        }
      }
      MouseArea {
        id: weatherMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: shell.showHoverWidget("weather")
        onExited: shell.leaveHoverWidgetButton("weather")
        onClicked: shell.showHoverWidget("weather", false)
      }
    }
    Item {
      Layout.alignment: Qt.AlignHCenter
      id: shutdownButton
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.alarmRinging ? Theme.warning : (shell.breakPhase === "break" ? Theme.success : shell.barWidgetBackground("shutdown"))
        border.color: shell.alarmRinging ? Theme.warning : (shell.breakPhase === "break" ? Theme.success : shell.barWidgetBorder("shutdown"))
        border.width: 1
      }
      Text {
        id: shutdownIcon
        anchors.centerIn: parent
        text: shell.breakActive ? "\udb80\udd76" : (shell.alarmPendingTarget.length > 0 || shell.alarmRinging ? "\udb80\udc20" : "\udb81\udc25")
        color: shell.alarmRinging || shell.breakPhase === "break" ? Theme.background : shell.barWidgetText("shutdown", Theme.text)
        font.family: Theme.fontIcon
        font.pixelSize: 17

        SequentialAnimation on opacity {
          running: shell.alarmRinging || shell.breakPhase === "break"
          loops: Animation.Infinite
          NumberAnimation { from: 1; to: 0.35; duration: 420; easing.type: Easing.InOutSine }
          NumberAnimation { from: 0.35; to: 1; duration: 420; easing.type: Easing.InOutSine }
          onRunningChanged: if (!running) shutdownIcon.opacity = 1
        }
      }
      MouseArea {
        id: shutdownMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (!shell.lean) shell.showHoverWidget("shutdown")
        onExited: if (!shell.lean) shell.leaveHoverWidgetButton("shutdown")
        onClicked: shell.lean ? shell.togglePowerMenu() : shell.showHoverWidget("shutdown", false)
      }
    }

    Item {
      Layout.alignment: Qt.AlignHCenter
      id: clockButton
      Layout.preferredWidth: 34
      Layout.preferredHeight: 34
      implicitWidth: 34
      implicitHeight: 34
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: shell.barWidgetBackground("calendar")
        border.color: shell.barWidgetBorder("calendar")
        border.width: 1
      }
      Text {
        anchors.fill: parent
        text: Qt.formatDateTime(clock.date, "HH\nmm")
        color: shell.barWidgetText("calendar", Theme.text)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        lineHeight: 0.82
        font.family: Theme.fontSans
        font.pixelSize: 12
        font.bold: true
      }
      MouseArea {
        id: clockMouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: shell.toggleWidget("calendar")
      }
    }
    }

  }
}
