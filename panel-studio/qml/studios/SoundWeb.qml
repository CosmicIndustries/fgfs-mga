import QtQuick
import QtWebEngine
// Loaded only when Qt WebEngine is there (SoundStudio.qml checks), so its import never stops the window.
WebEngineView {
    url: soundBridge.url
    settings.playbackRequiresUserGesture: false
}
