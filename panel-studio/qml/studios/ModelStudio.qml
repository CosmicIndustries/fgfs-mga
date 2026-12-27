import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Model Studio: an aircraft's exterior model as FlightGear places it, its checks, and the ground-attitude test
// ("this is how we test planes"): pitch nose-up about the main wheels in steps, every part's clearance, side views.
Rectangle {
    id: root
    objectName: "modelStudio"
    color: "#0a1118"
    property var variants: []
    property string setFile: ""

    function loadVariants() {
        var out = []
        var ps = appBridge.modelProfiles || []
        for (var i = 0; i < ps.length; ++i) out.push({name: ps[i].name, setFile: ps[i].setFile})
        variants = out
        if (out.length && setFile === "") setFile = out[0].setFile
    }
    Component.onCompleted: loadVariants()
    Connections { target: appBridge; function onModelProfilesChanged() { root.setFile = ""; root.loadVariants() } }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: page.implicitHeight + 50
        clip: true
        ScrollBar.vertical: ScrollBar {}
        ColumnLayout {
            id: page
            x: 24; y: 20
            width: parent.width - 48
            spacing: 14
            Column {
                spacing: 4
                Text { text: "Model Studio"; color: "#edf3f6"; font.pixelSize: 23; font.bold: true }
                Text { text: "The plane's outside model as FlightGear places it, checked, and pitched nose-up on its main wheels."
                       color: "#8da3b1"; font.pixelSize: 11 }
            }
            Card {
                title: "PLANE"
                Layout.fillWidth: true
                note: "The plane is the one picked in Panel Studio's Aircraft Library (" + appBridge.selectedAircraftName + "). " +
                      "Pick it there; its variants come here."
                RowLayout {
                    spacing: 10
                    ComboBox {
                        id: variantBox
                        Layout.preferredWidth: 420
                        model: root.variants
                        textRole: "name"
                        onActivated: root.setFile = root.variants[currentIndex].setFile
                    }
                    Btn { text: "Aircraft Library"; onClicked: { studioBridge.setTab("panel") } }
                }
                Text { text: root.setFile || "No variant with a 3D model in this aircraft folder."; color: "#6e8593"; font.pixelSize: 9
                       elide: Text.ElideMiddle; Layout.fillWidth: true }
            }
            Card {
                title: "GROUND-ATTITUDE TEST"
                Layout.fillWidth: true
                note: "Pivot: found from the model (the lowest points; mains behind the nose wheel, or ahead of a tail wheel) unless you " +
                      "give one. Clearance is from the ground line through the main wheels, in metres. Wheel and gear parts at the pivot stay near 0."
                RowLayout {
                    spacing: 10
                    Field { id: angles; label: "ANGLES (°)"; text: "0 2 4 6 8 10 12 14 16"; fieldWidth: 220 }
                    Field { id: pivot; label: "PIVOT X (M, MODEL AXES)"; placeholder: "auto"; fieldWidth: 120 }
                    Field { id: ground; label: "GROUND Z (M)"; placeholder: "auto"; fieldWidth: 100 }
                    Btn { text: "Run the test"; accent: true; Layout.alignment: Qt.AlignBottom
                          onClicked: modelBridge.runTest(root.setFile, angles.text, pivot.text, ground.text) }
                    BusyIndicator { running: modelBridge.busy; visible: running; Layout.preferredWidth: 26; Layout.preferredHeight: 26 }
                }
                Text { text: modelBridge.status; color: modelBridge.result.strike_deg !== undefined && modelBridge.result.strike_deg !== null ? "#e0a35d" : "#81d1c4"
                       font.pixelSize: 12; font.bold: true; objectName: "modelStatus" }
                Flow {
                    visible: !!modelBridge.result.stats
                    Layout.fillWidth: true
                    spacing: 18
                    Repeater {
                        model: modelBridge.result.stats ? [
                            "pivot x " + modelBridge.result.pivot_x + " m, ground z " + modelBridge.result.ground_z + " m",
                            modelBridge.result.gear,
                            modelBridge.result.stats.parts + " parts, " + modelBridge.result.stats.vertices + " vertices in " + modelBridge.result.stats.files + " files",
                            modelBridge.result.stats.length_m + " m long, " + modelBridge.result.stats.span_m + " m span, " + modelBridge.result.stats.height_m + " m high",
                            modelBridge.result.stats.missing_textures.length ? modelBridge.result.stats.missing_textures.length + " textures missing: " + modelBridge.result.stats.missing_textures.slice(0, 3).join(", ")
                                                                             : modelBridge.result.stats.textures + " textures, none missing",
                            modelBridge.result.stats.skipped_interior + " interior sub-models and " + modelBridge.result.stats.skipped_effects + " light or effect shapes left out"] : []
                        delegate: Text { text: modelData; color: index === 4 && modelBridge.result.stats.missing_textures.length ? "#d5a45d" : "#adc0cb"; font.pixelSize: 10 }
                    }
                }
                // clearance table: one row per angle, the lowest parts as columns
                ScrollView {
                    visible: (modelBridge.result.table || []).length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(360, 26 + 20 * (modelBridge.result.table || []).length)
                    clip: true
                    Column {
                        spacing: 2
                        Row {
                            spacing: 10
                            Text { width: 50; text: "PITCH"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                            Repeater { model: modelBridge.result.names || []
                                       delegate: Text { width: 92; text: modelData; elide: Text.ElideMiddle; color: "#78909e"; font.pixelSize: 9; font.bold: true } }
                            Text { text: "STRIKES"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        }
                        Repeater {
                            model: modelBridge.result.table || []
                            delegate: Row {
                                spacing: 10
                                Text { width: 50; text: modelData.deg + "°"; color: "#e5edf2"; font.pixelSize: 11 }
                                Repeater { model: modelData.cells
                                           delegate: Text { width: 92; text: modelData == null ? "—" : Number(modelData).toFixed(2)
                                                            color: modelData != null && modelData < -0.01 ? "#e07b6f" : "#adc0cb"; font.pixelSize: 11 } }
                                Text { text: modelData.below || "clear"; color: modelData.below ? "#e07b6f" : "#6fbf9a"; font.pixelSize: 11 }
                            }
                        }
                    }
                }
                Image {
                    visible: source !== ""
                    source: modelBridge.result.image || ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight > 0 ? width * implicitHeight / Math.max(1, implicitWidth) : 0
                    fillMode: Image.PreserveAspectFit
                    cache: false
                }
            }
        }
    }
}
