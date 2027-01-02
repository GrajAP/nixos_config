import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs

// Night colour temperature. Lower is warmer and dimmer, higher is brighter and
// bluer. The shell owns the value and updates hyprsunset through night-light.
ColumnLayout {
  id: nightLightPanel

  required property var shell

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: 14

  Text {
    text: "Night temperature"
    color: shell.secondaryText
    font.family: Theme.fontSans
    font.bold: true
  }

  Rectangle {
    Layout.fillWidth: true
    implicitHeight: 44
    radius: Theme.radiusSm
    color: Theme.surface

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 12
      anchors.rightMargin: 12
      spacing: 10

      Slider {
        id: temperatureSlider
        Layout.fillWidth: true
        implicitHeight: 20
        from: 2500
        to: 6500
        stepSize: 100
        snapMode: Slider.SnapAlways
        onMoved: shell.setNightLight(value)

        Binding on value {
          when: !temperatureSlider.pressed
          value: shell.nightLightTemperature
          restoreMode: Binding.RestoreNone
        }

        background: Rectangle {
          x: temperatureSlider.leftPadding
          y: temperatureSlider.topPadding + temperatureSlider.availableHeight / 2 - height / 2
          width: temperatureSlider.availableWidth
          height: 5
          radius: 3
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.warning }
            GradientStop { position: 1; color: Theme.text }
          }
        }

        handle: Rectangle {
          x: temperatureSlider.leftPadding + temperatureSlider.visualPosition * (temperatureSlider.availableWidth - width)
          y: temperatureSlider.topPadding + temperatureSlider.availableHeight / 2 - height / 2
          implicitWidth: temperatureSlider.pressed ? 15 : 11
          implicitHeight: implicitWidth
          radius: width / 2
          color: Theme.accent
          border.color: Theme.background
          border.width: 2
        }
      }

      Text {
        Layout.preferredWidth: 56
        text: Math.round(temperatureSlider.value) + " K"
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: 13
        horizontalAlignment: Text.AlignRight
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Text {
      text: "Warmer"
      color: shell.secondaryText
      font.family: Theme.fontSans
      font.pixelSize: 12
      Layout.fillWidth: true
    }
    Text {
      text: "Brighter"
      color: shell.secondaryText
      font.family: Theme.fontSans
      font.pixelSize: 12
    }
  }

  Text {
    Layout.fillWidth: true
    text: "Applies from sunset to sunrise."
    color: shell.secondaryText
    font.family: Theme.fontSans
    font.pixelSize: 12
    wrapMode: Text.WordWrap
  }

  Rectangle {
    Layout.fillWidth: true
    implicitHeight: 44
    radius: Theme.radiusSm
    color: resetMouse.containsMouse ? Theme.accentSoft : Theme.surface

    Text {
      anchors.centerIn: parent
      text: "Back to default (" + shell.nightLightDefault + " K)"
      color: Theme.text
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    MouseArea {
      id: resetMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: shell.resetNightLight()
    }
  }

  Item { Layout.fillHeight: true }
}
