import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One equalizer band: its name, a slider from -10 to +10 dB, and the level.
// `committed` fires when the slider is let go, so the headset gets one write per drag.
Item {
  id: root

  property QtObject bar: null
  property string label: ""
  property int db: 0
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property int labelWidth: Style.space(70)
  property int valueWidth: Style.space(32)

  signal committed(int value)

  implicitHeight: slider.implicitHeight

  readonly property int shownDb: Math.round(slider.dragging ? slider.liveValue : root.db)

  Text {
    id: name
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    width: root.labelWidth
    textFormat: Text.PlainText
    elide: Text.ElideRight
    text: root.label
    color: Qt.darker(root.foreground, 1.4)
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  PanelSlider {
    id: slider
    bar: root.bar
    anchors.left: name.right
    anchors.leftMargin: Style.space(6)
    anchors.right: level.left
    anchors.rightMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    minimum: -10
    maximum: 10
    step: 1
    integer: true
    value: root.db
    onReleased: function(v) { root.committed(Math.round(v)) }
  }

  Text {
    id: level
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: root.valueWidth
    horizontalAlignment: Text.AlignRight
    textFormat: Text.PlainText
    text: (root.shownDb > 0 ? "+" : "") + Commons.I18n.formatNumber(root.shownDb)
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    font.bold: root.shownDb !== 0
  }
}
