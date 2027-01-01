import QtQuick
import QtQuick.Shapes
import Quickshell
import qs

// Thin frame that continues the bar around the screen. Three narrow surfaces
// instead of one fullscreen overlay, so nothing is blended over the windows.
// Hyprland keeps the space free through gaps_out (hyprland/framed.nix).
Scope {
  id: frame

  required property var shell
  required property var modelData
  readonly property bool shown: shell.barVisible && modelData.name === shell.primaryScreenName()
  readonly property int edge: Theme.frameWidth
  readonly property int corner: Theme.frameRadius

  component Strip: PanelWindow {
    id: strip

    property bool flipped: false

    screen: frame.modelData
    visible: frame.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Empty input region: clicks go to the window below.
    mask: Region {}
    implicitHeight: frame.edge + frame.corner
    anchors { left: true; right: true }
    margins.right: Theme.barWidth

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      transform: Scale { origin.y: strip.height / 2; yScale: strip.flipped ? -1 : 1 }

      ShapePath {
        strokeWidth: -1
        fillColor: Theme.panel
        PathSvg {
          path: {
            const e = frame.edge;
            const c = frame.corner;
            const w = strip.width;
            const arc = "A" + c + " " + c + " 0 0 0 ";
            return "M0 0H" + w + "V" + (e + c) + arc + (w - c) + " " + e
              + "H" + (e + c) + arc + e + " " + (e + c) + "H0Z";
          }
        }
      }
    }
  }

  Strip { anchors.top: true }
  Strip { anchors.bottom: true; flipped: true }

  PanelWindow {
    screen: frame.modelData
    visible: frame.shown
    color: Theme.panel
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    implicitWidth: frame.edge
    anchors { top: true; left: true; bottom: true }
    margins { top: frame.edge + frame.corner; bottom: frame.edge + frame.corner }
  }
}
