import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

ShellRoot {
  id: root

  readonly property var settings: JSON.parse(settingsFile.text())
  readonly property real scale: root.settings.scale
  property bool failed: false
  property string password: ""

  function submit(text) {
    if (text === "" || Greetd.state !== GreetdState.Inactive) return;
    root.failed = false;
    root.password = text;
    Greetd.createSession(root.settings.user);
  }

  function fail() {
    root.password = "";
    root.failed = true;
  }

  FileView {
    id: settingsFile

    path: Quickshell.env("GREETER_SETTINGS")
    blockLoading: true
  }

  Connections {
    target: Greetd

    function onAuthMessage(message, error, responseRequired, echoResponse) {
      if (responseRequired) Greetd.respond(root.password);
    }

    function onAuthFailure(message) { root.fail(); }

    function onError(error) {
      console.warn("greetd:", error);
      root.fail();
    }

    function onReadyToLaunch() {
      root.password = "";
      Greetd.launch(root.settings.session);
    }
  }

  SystemClock {
    id: clock

    precision: SystemClock.Minutes
  }

  FloatingWindow {
    color: root.settings.colors.shell

    Image {
      anchors.fill: parent
      source: "file://" + root.settings.background
      fillMode: Image.PreserveAspectCrop
    }

    // Sizes and offsets follow the lock screen in
    // home/rice/hyprland/framed-lock.nix.
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      y: 56 * root.scale

      Repeater {
        model: Qt.formatTime(clock.date, "HH:mm").split("")

        Text {
          required property int index
          required property string modelData

          text: modelData
          color: root.settings.clockColors[index]
          font.family: "Lexend"
          font.weight: Font.ExtraBold
          font.pixelSize: 173 * root.scale
        }
      }
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      y: 252 * root.scale
      text: clock.date.toLocaleDateString(Qt.locale(root.settings.locale), "dddd, d MMMM")
      color: root.settings.colors.date
      font.family: "Lexend"
      font.pixelSize: 24 * root.scale
    }

    Rectangle {
      id: field

      readonly property bool busy: Greetd.state !== GreetdState.Inactive

      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 48 * root.scale
      width: 220 * root.scale
      height: 44 * root.scale
      radius: height / 2
      color: root.settings.colors.shell
      border.width: 2 * root.scale
      border.color: root.failed ? root.settings.colors.error : field.busy ? root.settings.colors.accent : root.settings.colors.shell

      TextInput {
        id: input

        anchors.fill: parent
        opacity: 0
        focus: true
        echoMode: TextInput.Password
        readOnly: field.busy
        onTextEdited: root.failed = false
        onAccepted: {
          root.submit(text);
          clear();
        }
        Keys.onEscapePressed: clear()
      }

      Row {
        anchors.centerIn: parent
        spacing: 5 * root.scale

        Repeater {
          model: Math.min(input.length, 12)

          Rectangle {
            width: 10 * root.scale
            height: width
            radius: width / 2
            color: root.settings.colors.text
          }
        }
      }

      Text {
        anchors.centerIn: parent
        visible: root.failed
        text: "nope"
        color: root.settings.colors.error
        font.family: "Lexend"
        font.pixelSize: 15 * root.scale
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.NoButton
      cursorShape: Qt.BlankCursor
    }
  }
}
