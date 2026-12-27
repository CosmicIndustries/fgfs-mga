import QtQuick
import QtQuick.Layouts
// A studio card: a titled panel in Panel Studio's look.
Rectangle {
    id: card
    property string title: ""
    property string note: ""
    default property alias content: body.data
    radius: 9; color: "#13212b"; border.color: "#263945"
    implicitHeight: col.implicitHeight + 30
    ColumnLayout {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 15
        spacing: 8
        Text { text: card.title; visible: text !== ""; color: "#78909e"; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1 }
        ColumnLayout { id: body; Layout.fillWidth: true; spacing: 7 }
        Text { text: card.note; visible: text !== ""; color: "#6e8593"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true }
    }
}
