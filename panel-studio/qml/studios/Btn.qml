import QtQuick
import QtQuick.Controls
Button {
    id: b
    property bool accent: false
    background: Rectangle {
        radius: 6
        color: !b.enabled ? "#121c24" : b.down ? "#245b58" : b.accent ? "#1e7069" : "#1a2a35"
        border.color: b.accent ? "#348e84" : "#304653"
    }
    contentItem: Text {
        text: b.text; color: b.enabled ? "#e6f0f3" : "#5d6f7a"; font.pixelSize: 10; font.bold: b.accent
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
    }
}
