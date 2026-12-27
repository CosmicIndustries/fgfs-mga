import QtQuick
// FAA flight category in its usual colours.
Rectangle {
    property string cat: ""
    visible: cat !== ""
    width: t.implicitWidth + 14; height: 20; radius: 4
    color: cat === "VFR" ? "#1f6b45" : cat === "MVFR" ? "#1f4f8a" : cat === "IFR" ? "#8a2a2a" : cat === "LIFR" ? "#7a2a7a" : "#33424d"
    Text { id: t; anchors.centerIn: parent; text: parent.cat; color: "white"; font.bold: true; font.pixelSize: 10 }
}
