import QtQuick
import QtQuick.Layouts
// A label and its value, one line.
RowLayout {
    property alias label: l.text
    property alias value: v.text
    property color valueColor: "#e5edf2"
    spacing: 8
    Text { id: l; color: "#8197a4"; font.pixelSize: 10; Layout.preferredWidth: 150 }
    Text { id: v; color: parent.valueColor; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
}
