import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// World Studio composes existing FlightGear/MGA scenery systems; it does not install a second renderer.
Rectangle {
    id: root
    objectName: "worldStudio"
    color: "#0a1118"

    Component.onCompleted: worldBridge.refresh()

    ScrollView {
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: parent.width
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "World & Scenery"
                    color: "#edf3f6"
                    font.pixelSize: 23
                    font.bold: true
                    Layout.fillWidth: true
                }
                Btn {
                    text: "Refresh inventory"
                    enabled: !worldBridge.busy
                    onClicked: worldBridge.refresh()
                }
            }

            Text {
                text: "One control surface for the world pipeline already in fgfs-mga: OSM2City, orthophotos, forest LOD, wildlife and ambient audio."
                color: "#8da3b1"
                font.pixelSize: 11
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Text {
                objectName: "worldStatus"
                text: worldBridge.busy ? "Working…" : worldBridge.status
                color: worldBridge.busy ? "#d5a45d" : "#81d1c4"
                font.pixelSize: 10
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            GridLayout {
                Layout.fillWidth: true
                columns: width > 1050 ? 2 : 1
                columnSpacing: 12
                rowSpacing: 12

                Card {
                    title: "OSM2CITY · FLIGHTGEAR NATIVE"
                    Layout.fillWidth: true
                    note: worldBridge.snapshot.osm2city ? worldBridge.snapshot.osm2city.note : "Uses FlightGear's existing OSM2City/TerraSync integration."
                    Text { text: "Existing launch options"; color: "#a9bbc5"; font.pixelSize: 10 }
                    Repeater {
                        model: (worldBridge.snapshot.osm2city && worldBridge.snapshot.osm2city.commands) || []
                        delegate: Text {
                            text: "•  " + modelData
                            color: "#dce7ec"
                            font.family: "monospace"
                            font.pixelSize: 11
                            wrapMode: Text.WrapAnywhere
                            Layout.fillWidth: true
                        }
                    }
                    RowLayout {
                        Btn { text: "OSM2City docs"; onClicked: worldBridge.openReference("osm2city") }
                        Btn { text: "Scenery portal"; onClicked: worldBridge.openReference("custom-scenery") }
                    }
                }

                Card {
                    title: "ORTHOPHOTO PIPELINE"
                    Layout.fillWidth: true
                    note: "Export imagery into this existing directory. The local DDS, snow-analysis and seasonal-shader tools below operate on that directory."
                    Text {
                        text: worldBridge.snapshot.orthophotos || "Orthophotos directory not detected"
                        color: "#dce7ec"
                        font.family: "monospace"
                        font.pixelSize: 10
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                    }
                    RowLayout {
                        Text { text: "PNG tiles"; color: "#8da3b1"; font.pixelSize: 10 }
                        Text { text: String((worldBridge.snapshot.tiles || {}).png || 0); color: "#e6f0f3"; font.pixelSize: 13; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text { text: "DDS tiles"; color: "#8da3b1"; font.pixelSize: 10 }
                        Text { text: String((worldBridge.snapshot.tiles || {}).dds || 0); color: "#e6f0f3"; font.pixelSize: 13; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text { text: worldBridge.snapshot.tiles && worldBridge.snapshot.tiles.exists ? "Detected" : "Not present"; color: "#8da3b1"; font.pixelSize: 10 }
                    }
                    RowLayout {
                        Btn {
                            text: "Open photoscenery generator"
                            enabled: !worldBridge.busy && !studioBridge.offline
                                     && worldBridge.snapshot.photoscenery_generator
                                     && worldBridge.snapshot.photoscenery_generator.launchable
                            onClicked: worldBridge.launchPhotoscenery()
                        }
                        Btn { text: "Photoscenery wiki"; onClicked: worldBridge.openReference("photoscenery") }
                    }
                    Text {
                        text: worldBridge.snapshot.photoscenery_generator
                              ? worldBridge.snapshot.photoscenery_generator.note
                              : "External generator status unavailable."
                        color: "#d5a45d"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 7
                        Btn { text: "Stage DDS"; enabled: !worldBridge.busy && !!(worldBridge.snapshot.tools && worldBridge.snapshot.tools["dds-stage"]); onClicked: worldBridge.runTool("dds-stage") }
                        Btn { text: "Enable DDS"; enabled: !worldBridge.busy && !!(worldBridge.snapshot.tools && worldBridge.snapshot.tools["dds-enable"]); onClicked: worldBridge.runTool("dds-enable") }
                        Btn { text: "Disable DDS"; enabled: !worldBridge.busy && !!(worldBridge.snapshot.tools && worldBridge.snapshot.tools["dds-disable"]); onClicked: worldBridge.runTool("dds-disable") }
                        Btn { text: "Analyze snow"; enabled: !worldBridge.busy && !!(worldBridge.snapshot.tools && worldBridge.snapshot.tools["photo-snow"]); onClicked: worldBridge.runTool("photo-snow") }
                        Btn { text: "Season fix"; enabled: !worldBridge.busy && !!(worldBridge.snapshot.tools && worldBridge.snapshot.tools["season-fix"]); onClicked: worldBridge.runTool("season-fix") }
                        Btn { text: "Undo season fix"; enabled: !worldBridge.busy && !!(worldBridge.snapshot.tools && worldBridge.snapshot.tools["season-undo"]); onClicked: worldBridge.runTool("season-undo") }
                    }
                }

                Card {
                    title: "GLOBAL WORLD · FOREST LOD"
                    Layout.fillWidth: true
                    note: "Existing world/scenery modules are the home for visibility, streaming, elevation fusion and area-preserving canopy representations."
                    Repeater {
                        model: worldBridge.snapshot.world_components || []
                        delegate: Text {
                            text: "✓  " + modelData
                            color: "#dce7ec"
                            font.family: "monospace"
                            font.pixelSize: 10
                            wrapMode: Text.WrapAnywhere
                            Layout.fillWidth: true
                        }
                    }
                    Text {
                        text: "OSM is semantic geometry, not a measured canopy-height or tree-species database. The existing adapter labels defaults as estimates rather than measurements."
                        color: "#8da3b1"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }

                Card {
                    title: "WILDLIFE & ENVIRONMENTAL AUDIO"
                    Layout.fillWidth: true
                    RowLayout {
                        Text { text: "Wildlife"; color: "#a9bbc5"; font.pixelSize: 10 }
                        Text { text: worldBridge.snapshot.wildlife ? worldBridge.snapshot.wildlife.status : "unknown"; color: "#81d1c4"; font.pixelSize: 11; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text { text: "Ambient audio"; color: "#a9bbc5"; font.pixelSize: 10 }
                        Text { text: worldBridge.snapshot.ambient ? worldBridge.snapshot.ambient.status : "unknown"; color: "#81d1c4"; font.pixelSize: 11; font.bold: true }
                    }
                    Text {
                        text: "Wildlife controls populations, habitat and actor behaviour. Ambient sound owns continuous beds, animal/voice events, clip processing and licence checks. Keep those systems separate until geographic emitter positioning is validated."
                        color: "#dce7ec"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Sound candidates are discovery records only. The existing cutter must recheck each source-page licence before an item enters the active sound manifest."
                        color: "#d5a45d"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            Card {
                title: "WORLD ACOUSTIC CATALOGUE"
                Layout.fillWidth: true
                note: "Machine-readable catalogue: world/audio/world-acoustic-catalog.json. Existing MGA ambient player and cutter remain the runtime/acquisition authority."
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Domains"; color: "#8da3b1"; font.pixelSize: 10 }
                    Text { text: String((worldBridge.snapshot.audio_catalog || {}).domains || 0); color: "#e6f0f3"; font.pixelSize: 15; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Text { text: "Live layers"; color: "#8da3b1"; font.pixelSize: 10 }
                    Text { text: String((worldBridge.snapshot.audio_catalog || {}).layers || 0); color: "#e6f0f3"; font.pixelSize: 15; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Text { text: "Existing IDs"; color: "#8da3b1"; font.pixelSize: 10 }
                    Text { text: String((worldBridge.snapshot.audio_catalog || {}).unique_ids || 0); color: "#e6f0f3"; font.pixelSize: 15; font.bold: true }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Discovery queue"; color: "#8da3b1"; font.pixelSize: 10 }
                    Text { text: String((worldBridge.snapshot.audio_catalog || {}).candidate_total || 0); color: "#e6f0f3"; font.pixelSize: 15; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Text { text: "Beds / chorus / events"; color: "#8da3b1"; font.pixelSize: 10 }
                    Text {
                        text: String((worldBridge.snapshot.audio_catalog || {}).candidate_bed || 0) + " / "
                              + String((worldBridge.snapshot.audio_catalog || {}).candidate_chorus || 0) + " / "
                              + String((worldBridge.snapshot.audio_catalog || {}).candidate_event || 0)
                        color: "#e6f0f3"
                        font.pixelSize: 12
                        font.bold: true
                    }
                }
                Text {
                    text: (worldBridge.snapshot.audio_catalog || {}).rights_status
                          || "Candidate queue is not loaded or no source register was found."
                    color: "#d5a45d"
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                Text {
                    text: "Priority: " + (((worldBridge.snapshot.audio_catalog || {}).priorities || [])[0] || "Complete low-altitude GA world coverage.")
                    color: "#c4d3da"
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            Card {
                title: "LOCAL TOOL OUTPUT"
                note: "Actions run only when selected. The inventory scan is local and read-only; no automatic downloads or installs occur."
                Text {
                    text: worldBridge.output || "No tool output yet."
                    color: "#c2d0d8"
                    font.family: "monospace"
                    font.pixelSize: 10
                    wrapMode: Text.WrapAnywhere
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                }
            }

            Card {
                title: "COMMUNITY REUSE REFERENCES"
                note: "Upstream projects and implementation discussions; code, imagery, models and recordings retain their own licences."
                Flow {
                    Layout.fillWidth: true
                    spacing: 7
                    Btn { text: "Útil Paisagem"; onClicked: worldBridge.openReference("util-paisagem") }
                    Btn { text: "Scenery database"; onClicked: worldBridge.openReference("scenery-database") }
                    Btn { text: "AI aircraft sound"; onClicked: worldBridge.openReference("ai-aircraft-sounds") }
                }
            }

            Item { Layout.preferredHeight: 14 }
        }
    }
}
