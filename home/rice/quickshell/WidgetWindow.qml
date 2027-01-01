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
  id: widgetWindow
  required property var shell
  readonly property bool screenshotPage: shell.widgetPage === "screenshot"
  readonly property bool fullPage: shell.widgetPage === "calendar"
  readonly property bool tallPage: shell.widgetPage === "clipboard"
  // Framed look: the panel is part of the frame and slides out of it.
  readonly property bool attached: Theme.framed && !fullPage
  property real reveal: shell.widgetVisible ? 1 : 0
  readonly property real slideX: attached && !screenshotPage ? (1 - reveal) * (widgetPanel.width + Theme.frameRadius) : 0
  readonly property real slideY: attached && screenshotPage ? (reveal - 1) * (widgetPanel.height + Theme.frameRadius) : 0
  Behavior on reveal { NumberAnimation { duration: shell.widgetMotionMs; easing.type: Easing.OutCubic } }
  visible: shell.widgetWindowShown
  focusable: true
  color: "transparent"
  anchors { top: true; left: true; right: true; bottom: true }
  margins.right: Theme.barWidth
  exclusionMode: ExclusionMode.Ignore

  MouseArea {
    anchors.fill: parent
    enabled: shell.widgetVisible && !shell.screenshotCaptureActive
    onClicked: mouse => {
      const point = mapToItem(widgetPanel, mouse.x, mouse.y);
      if (point.x < 0 || point.y < 0 || point.x > widgetPanel.width || point.y > widgetPanel.height)
        shell.closeWidget();
    }
  }

  PanelSkin {
    visible: widgetWindow.attached
    anchors.fill: widgetPanel
    attachTop: widgetWindow.screenshotPage || widgetWindow.tallPage
    attachRight: !widgetWindow.screenshotPage
    attachBottom: !widgetWindow.screenshotPage
    transform: Translate { x: widgetWindow.slideX; y: widgetWindow.slideY }
  }

  Rectangle {
    id: widgetPanel
    width: Math.min(shell.widgetPreferredWidth(), shell.widgetPage === "calendar" ? parent.width : parent.width - 20)
    height: Math.min(shell.widgetPreferredHeight(), shell.widgetPage === "calendar" ? parent.height : parent.height - (Theme.framed ? 2 * Theme.frameWidth : 36))
    // Screenshot page floats top-center like the launcher; every other page
    // parks bottom-right next to the bar stack. Calendar keeps its own edges.
    anchors.top: shell.widgetPage === "screenshot" ? parent.top : undefined
    anchors.horizontalCenter: shell.widgetPage === "screenshot" ? parent.horizontalCenter : undefined
    anchors.topMargin: Theme.frameWidth
    anchors.right: shell.widgetPage === "screenshot" ? undefined : parent.right
    anchors.bottom: shell.widgetPage === "screenshot" ? undefined : parent.bottom
    anchors.rightMargin: Theme.framed || shell.widgetPage === "calendar" ? 0 : 10
    anchors.bottomMargin: shell.widgetPage === "calendar" ? 0 : (Theme.framed ? Theme.frameWidth : 18)
    // Screenshot page is flush against the screen top: square top corners,
    // rounded bottom ones (drawn below, uniform alpha), no border.
    radius: shell.widgetPage === "screenshot" || shell.widgetPage === "calendar" ? 0 : Theme.radiusLg
    // Calendar is a large reading surface: 3% see-through shows bright
    // text from the window behind as ghost letters, so it stays opaque.
    color: widgetWindow.attached || shell.widgetPage === "screenshot" ? "transparent" : (shell.widgetPage === "calendar" ? Theme.panel : shell.translucentPanel)
    border.color: Theme.framed || shell.widgetPage === "screenshot" ? "transparent" : Theme.border
    border.width: Theme.framed || shell.widgetPage === "screenshot" ? 0 : 1
    clip: true
    focus: shell.widgetVisible
    opacity: shell.widgetVisible || widgetWindow.attached ? 1 : 0
    scale: shell.widgetVisible || Theme.framed ? 1 : 0.96
    transformOrigin: Item.BottomRight
    transform: Translate {
      x: widgetWindow.slideX
      y: widgetWindow.attached ? widgetWindow.slideY : (shell.widgetVisible ? 0 : 14)
      Behavior on y { enabled: !widgetWindow.attached; NumberAnimation { duration: shell.widgetMotionMs; easing.type: Easing.OutCubic } }
    }
    HoverHandler {
      onHoveredChanged: {
        shell.hoverWidgetPanelHovered = hovered;
        if (hovered)
          hoverWidgetCloseTimer.stop();
        else
          shell.scheduleHoverWidgetClose(shell.widgetPage);
      }
    }
    Behavior on opacity { NumberAnimation { duration: shell.widgetMotionMs; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: shell.widgetMotionMs; easing.type: Easing.OutCubic } }
    Behavior on width {
      enabled: shell.widgetPage !== "clipboard"
      NumberAnimation { duration: shell.widgetMotionMs; easing.type: Easing.OutCubic }
    }
    Behavior on height {
      enabled: shell.widgetPage !== "clipboard"
      NumberAnimation { duration: shell.widgetMotionMs; easing.type: Easing.OutCubic }
    }
    // Translucent panel color can't be double-stacked to square off top
    // corners (alpha would compound), so the screenshot sheet paints its
    // flush-top, rounded-bottom shape as a single uniform fill here.
    Canvas {
      visible: shell.widgetPage === "screenshot" && !Theme.framed
      anchors.fill: parent
      onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        const r = Theme.radiusLg;
        ctx.fillStyle = shell.translucentPanel;
        ctx.beginPath();
        ctx.moveTo(0, height - r);
        ctx.lineTo(0, 0);
        ctx.lineTo(width, 0);
        ctx.lineTo(width, height - r);
        ctx.quadraticCurveTo(width, height, width - r, height);
        ctx.lineTo(r, height);
        ctx.quadraticCurveTo(0, height, 0, height - r);
        ctx.closePath();
        ctx.fill();
      }
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      onVisibleChanged: if (visible) requestPaint()
      Component.onCompleted: requestPaint()
    }
    ColumnLayout {
      anchors.fill: parent; anchors.margins: shell.widgetPage === "calendar" ? 24 : Theme.padLg; spacing: Theme.gapMd
      RowLayout {
        Layout.fillWidth: true
        // The calendar page fills the screen on dell, so it drops its title
        // bar there; Escape closes the panel instead of the x button.
        visible: shell.widgetPage !== "calendar"
        Text {
          text: ({audio: "Audio", media: "Spotify", weather: "Weather", clipboard: "Clipboard", calendar: "Calendar", battery: "Battery", nightlight: "Night light", tools: "Tools", shutdown: shell.shutdownTimerMode === "break" ? "Break timer" : (shell.shutdownTimerMode === "alarm" ? "Alarm" : "Shutdown"), screenshot: "Screenshot", codex: "Codex usage", tray: "Tray"})[shell.widgetPage]
          color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 18; Layout.fillWidth: true
        }
        Rectangle {
          implicitWidth: 32
          implicitHeight: 32
          radius: Theme.radiusSm
          color: closeMouse.containsMouse ? Theme.accentSoft : shell.hoverSurface
          Text { anchors.centerIn: parent; text: "×"; color: closeMouse.containsMouse ? Theme.text : shell.secondaryText; font.family: Theme.fontSans; font.pixelSize: 20 }
          MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: shell.closeWidget() }
        }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "audio"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { AudioWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "codex"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { CodexUsageWindow { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "battery"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { BatteryWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "nightlight"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { NightLightWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "tray"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { TrayWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "media"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { MediaWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "weather"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { WeatherWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "clipboard"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { ClipboardWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "tools"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { ToolsWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "shutdown"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component { ShutdownWidget { shell: widgetWindow.shell } }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "screenshot"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component {
          ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12
        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          radius: 12
          color: Theme.surface
          clip: true
          Image {
            id: screenshotImage
            anchors.fill: parent
            anchors.margins: 10
            source: shell.screenshotPath.length > 0 ? "file://" + shell.screenshotPath : ""
            fillMode: Image.PreserveAspectFit
            cache: false
            onStatusChanged: screenshotCanvas.requestPaint()
          }
          Canvas {
            id: screenshotCanvas
            anchors.fill: parent
            anchors.margins: 10
            visible: shell.screenshotPath.length > 0
            onPaint: {
              const context = getContext("2d");
              context.clearRect(0, 0, width, height);
              for (const annotation of shell.screenshotAnnotations)
                shell.screenshotDrawAnnotation(context, annotation, screenshotCanvas, screenshotImage);
              shell.screenshotDrawStroke(context, shell.screenshotCurrentStroke, screenshotCanvas, screenshotImage);
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: shell.screenshotEditMode === "text" ? Qt.IBeamCursor : Qt.CrossCursor
              enabled: shell.screenshotPath.length > 0
              onPressed: mouse => {
                const point = shell.screenshotPointFromCanvas(mouse, screenshotCanvas, screenshotImage);
                if (!point) return;
                if (shell.screenshotEditMode === "text") {
                  shell.addScreenshotText(point);
                  screenshotCanvas.requestPaint();
                  return;
                }
                shell.screenshotCurrentStroke = {
                  type: "stroke",
                  color: shell.screenshotInk,
                  width: shell.screenshotInkWidth,
                  points: [point]
                };
                screenshotCanvas.requestPaint();
              }
              onPositionChanged: mouse => {
                if (shell.screenshotEditMode !== "draw" || !shell.screenshotCurrentStroke) return;
                const point = shell.screenshotPointFromCanvas(mouse, screenshotCanvas, screenshotImage);
                if (!point) return;
                shell.screenshotCurrentStroke.points.push(point);
                screenshotCanvas.requestPaint();
              }
              onReleased: {
                if (!shell.screenshotCurrentStroke) return;
                shell.screenshotAnnotations = shell.screenshotAnnotations.concat([shell.screenshotCurrentStroke]);
                shell.screenshotCurrentStroke = null;
                screenshotCanvas.requestPaint();
              }
              onCanceled: {
                shell.screenshotCurrentStroke = null;
                screenshotCanvas.requestPaint();
              }
            }
          }
          Text {
            visible: shell.screenshotPath.length === 0
            anchors.centerIn: parent
            text: "No screenshot yet"
            color: Theme.muted
            font.family: Theme.fontSans
          }
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          Repeater {
            model: [
              { key: "draw", label: "Draw" },
              { key: "text", label: "Text" }
            ]
            Rectangle {
              required property var modelData
              Layout.preferredWidth: 84
              implicitHeight: 34
              radius: 8
              color: shell.screenshotEditMode === modelData.key ? Theme.accent : Theme.surface
              border.color: shell.screenshotEditMode === modelData.key ? Theme.accent : Theme.border
              border.width: 1
              Text {
                anchors.centerIn: parent
                text: modelData.label
                color: shell.screenshotEditMode === modelData.key ? Theme.background : Theme.text
                font.family: Theme.fontSans
                font.pixelSize: 12
                font.bold: true
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  shell.screenshotEditMode = parent.modelData.key;
                  shell.screenshotCurrentStroke = null;
                  screenshotCanvas.requestPaint();
                }
              }
            }
          }
          TextField {
            Layout.fillWidth: true
            implicitHeight: 34
            enabled: shell.screenshotEditMode === "text"
            text: shell.screenshotTextDraft
            placeholderText: "Text to place"
            color: Theme.text
            placeholderTextColor: Theme.muted
            font.family: Theme.font
            font.pixelSize: 12
            cursorDelegate: shell.themedCursor
            selectionColor: Theme.accent
            selectedTextColor: Theme.background
            selectByMouse: true
            background: Rectangle {
              radius: 8
              color: Theme.surface
              border.color: parent.activeFocus ? Theme.accent : Theme.border
              border.width: 1
            }
            onTextChanged: shell.screenshotTextDraft = text
          }
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          Text { text: "Ink"; color: Theme.muted; font.family: Theme.fontSans; font.bold: true }
          Repeater {
            model: shell.screenshotInkColors
            delegate: Rectangle {
              required property string modelData
              Layout.preferredWidth: 30
              Layout.preferredHeight: 30
              radius: 15
              color: modelData
              border.color: shell.screenshotInk === modelData ? Theme.text : Theme.border
              border.width: shell.screenshotInk === modelData ? 3 : 1
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: shell.screenshotInk = parent.modelData
              }
            }
          }
          Item { Layout.fillWidth: true }
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          Text { text: shell.screenshotEditMode === "text" ? "Text size" : "Brush size"; color: Theme.muted; font.family: Theme.fontSans; font.bold: true }
          Item { Layout.fillWidth: true }
          Slider {
            Layout.preferredWidth: 160
            from: 2
            to: shell.screenshotEditMode === "text" ? 96 : 24
            stepSize: 1
            value: shell.screenshotEditMode === "text" ? shell.screenshotTextSize : shell.screenshotInkWidth
            onMoved: {
              if (shell.screenshotEditMode === "text") shell.screenshotTextSize = Math.round(value);
              else shell.screenshotInkWidth = Math.round(value);
            }
          }
          Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: (shell.screenshotEditMode === "text" ? shell.screenshotTextSize : shell.screenshotInkWidth) + "px"
            color: Theme.text
            font.family: Theme.fontSans
          }
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          Rectangle {
            Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
            Text { anchors.centerIn: parent; text: "Undo"; color: Theme.text; font.family: Theme.font }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (shell.screenshotAnnotations.length > 0) {
                  shell.screenshotAnnotations = shell.screenshotAnnotations.slice(0, shell.screenshotAnnotations.length - 1);
                  screenshotCanvas.requestPaint();
                }
              }
            }
          }
          Rectangle {
            Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
            Text { anchors.centerIn: parent; text: "Save"; color: Theme.text; font.family: Theme.font }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shell.saveEditedScreenshot() }
          }
          Rectangle {
            Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
            Text { anchors.centerIn: parent; text: "Copy"; color: Theme.text; font.family: Theme.font }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shell.copyEditedScreenshot() }
          }
          Rectangle {
            Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
            Text { anchors.centerIn: parent; text: "Retake"; color: Theme.accent; font.family: Theme.font }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shell.captureScreenshot("edit", true) }
          }
            }
          }
        }
      }

      Loader {
        active: shell.widgetWindowShown && shell.widgetPage === "calendar"
        visible: active
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: Component {
          CalendarWidget { shell: widgetWindow.shell }
        }
      }
    }
    Keys.onEscapePressed: shell.closeWidget()
    Keys.onPressed: event => {
      if (shell.widgetPage !== "screenshot" || !(event.modifiers & Qt.ControlModifier)) return;
      if (event.key === Qt.Key_C) {
        shell.copyEditedScreenshot();
        event.accepted = true;
      } else if (event.key === Qt.Key_S) {
        shell.saveEditedScreenshot();
        event.accepted = true;
      }
    }
  }
}
