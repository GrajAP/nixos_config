import QtQuick
import QtQuick.Shapes
import qs

// Background of a panel. An attached edge is flush with the bar or the screen
// frame: its corners stay square, and where the edge ends the outline flares
// out in a concave curve, so the panel looks grown from the frame.
Shape {
  id: skin

  property bool attachTop: false
  property bool attachRight: false
  property bool attachBottom: false
  property real radius: Theme.frameRadius
  property real flare: Theme.frameRadius
  property color color: Theme.panel

  preferredRendererType: Shape.CurveRenderer

  function outline(w, h) {
    const r = Math.min(skin.radius, w / 2, h / 2);
    const f = skin.flare;
    const t = skin.attachTop;
    const e = skin.attachRight;
    const b = skin.attachBottom;
    const arc = (radius, sweep, x, y) => "A" + radius + " " + radius + " 0 0 " + sweep + " " + x + " " + y;
    let path = t ? "M" + -f + " 0" : "M" + r + " 0";
    // Top right.
    if (t && e) path += "H" + w;
    else if (t) path += "H" + (w + f) + arc(f, 0, w, f);
    else if (e) path += "H" + (w - f) + arc(f, 0, w, -f);
    else path += "H" + (w - r) + arc(r, 1, w, r);
    // Bottom right.
    if (b && e) path += "V" + h;
    else if (b) path += "V" + (h - f) + arc(f, 0, w + f, h);
    else if (e) path += "V" + (h + f) + arc(f, 0, w - f, h);
    else path += "V" + (h - r) + arc(r, 1, w - r, h);
    // Bottom left.
    path += b ? "H" + -f + arc(f, 0, 0, h - f) : "H" + r + arc(r, 1, 0, h - r);
    // Top left.
    path += t ? "V" + f + arc(f, 0, -f, 0) : "V" + r + arc(r, 1, r, 0);
    return path + "Z";
  }

  ShapePath {
    strokeWidth: -1
    fillColor: skin.color
    PathSvg { path: skin.outline(skin.width, skin.height) }
  }
}
