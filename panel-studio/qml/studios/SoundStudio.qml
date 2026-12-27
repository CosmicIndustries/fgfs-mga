import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Sound tab: MGA Sound Studio is its own install (mga-sound-studio). This tab finds it, starts its page on this
// computer only, and shows that page here when Qt WebEngine is there; otherwise it opens in its own window.
Rectangle {
    id: root
    objectName: "soundStudio"
    color: "#0a1118"
    property string message: ""
    Component.onCompleted: if (soundBridge.command !== "" && soundBridge.webEngine) soundBridge.startHere()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: soundBridge.url !== "" && soundBridge.webEngine ? 0 : 24
        spacing: 12
        visible: !(soundBridge.url !== "" && soundBridge.webEngine)
        Text { text: "Sound Studio"; color: "#edf3f6"; font.pixelSize: 23; font.bold: true }
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap; color: "#8da3b1"; font.pixelSize: 12
            text: soundBridge.command === ""
                  ? "MGA Sound Studio isn't installed on this computer. It is a separate install (mga-sound-studio); once it is, it opens here."
                  : soundBridge.webEngine ? (soundBridge.status || "Starting MGA Sound Studio…")
                                          : "This Studio's Python has no Qt WebEngine, so MGA Sound Studio opens in its own window."
            objectName: "soundText"
        }
        RowLayout {
            spacing: 10
            Btn { text: "Open in its own window"; accent: !soundBridge.webEngine; enabled: soundBridge.command !== ""
                  onClicked: root.message = soundBridge.openWindow() }
            Btn { text: "Show it here"; visible: soundBridge.webEngine; enabled: soundBridge.command !== ""; onClicked: soundBridge.startHere() }
            Text { text: root.message; color: "#81d1c4"; font.pixelSize: 10 }
        }
        Item { Layout.fillHeight: true }
    }
    Loader {
        anchors.fill: parent
        active: soundBridge.webEngine && soundBridge.url !== ""
        source: active ? "SoundWeb.qml" : ""
    }
}
