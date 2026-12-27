import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
// A labelled text field.
ColumnLayout {
    property alias label: lab.text
    property alias text: input.text
    property alias placeholder: input.placeholderText
    property alias input: input
    property int fieldWidth: 90
    signal accepted()
    spacing: 3
    Text { id: lab; color: "#78909e"; font.pixelSize: 9 }
    TextField {
        id: input
        Layout.preferredWidth: fieldWidth
        color: "#e5edf2"; font.pixelSize: 11
        background: Rectangle { radius: 5; color: "#0e1821"; border.color: input.activeFocus ? "#348e84" : "#2a3c48" }
        onAccepted: parent.accepted()
    }
}
