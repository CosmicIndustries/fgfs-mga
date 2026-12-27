import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Demo Studio: fgfs-mga's built-in demos and your own. A demo is a saved start (plane, where, time, weather,
// view) that runs with `fgfs-mga demo NAME`.
Rectangle {
    id: root
    objectName: "demoStudio"
    color: "#0a1118"
    property string message: ""

    function draft() {
        return {name: dName.text, title: dTitle.text, aircraft: dPlane.text, airport: dAirport.text,
                start: startBox.currentValue, runway: dRunway.text, parking: dPark.text,
                altitude_ft: parseInt(dAlt.text || "3000"), airspeed_kt: parseInt(dKt.text || "100"),
                offset_nm: parseFloat(dOff.text || "0"), heading_deg: dHdg.text,
                time: timeBox.currentText, view: viewBox.currentText,
                weather: wxBox.currentIndex === 1 ? "metar" : "live", metar: weatherBridge.builtMetar, notes: dNotes.text}
    }
    function edit(d) {
        dName.text = d.name || ""; dTitle.text = d.title || ""; dPlane.text = d.aircraft || "warrior"; dAirport.text = d.airport || "KEZM"
        startBox.currentIndex = ["runway", "parking", "air"].indexOf(d.start || "runway")
        dRunway.text = d.runway || ""; dPark.text = d.parking || ""
        dAlt.text = String(d.altitude_ft || 3000); dKt.text = String(d.airspeed_kt || 100); dOff.text = String(d.offset_nm || 0)
        dHdg.text = d.heading_deg === undefined ? "" : String(d.heading_deg)
        timeBox.currentIndex = Math.max(0, demoBridge.times.indexOf(d.time || "noon"))
        viewBox.currentIndex = Math.max(0, demoBridge.views.indexOf(d.view || "cockpit"))
        wxBox.currentIndex = d.weather === "metar" ? 1 : 0
        dNotes.text = d.notes || ""
    }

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
                Text { text: "Demo Studio"; color: "#edf3f6"; font.pixelSize: 23; font.bold: true }
                Text { text: "Save a start you want to show or practise, and run it with one click or fgfs-mga demo NAME."
                       color: "#8da3b1"; font.pixelSize: 11 }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Card {
                    title: "DEMOS"
                    Layout.fillWidth: true; Layout.preferredWidth: 2; Layout.alignment: Qt.AlignTop
                    note: "Built-in demos are fgfs-mga's own and are the same as the launcher window's Demos page."
                    Repeater {
                        model: demoBridge.builtin.concat(demoBridge.own)
                        delegate: RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Column {
                                Layout.fillWidth: true
                                Text { text: (modelData.title || modelData.name) + (modelData.builtin ? "  ·  built in" : ""); color: "#e5edf2"; font.pixelSize: 12; font.bold: true }
                                Text { text: modelData.broken ? "Can't be used: " + modelData.broken
                                                              : (modelData.about || ("fgfs-mga demo " + modelData.name + (modelData.notes ? " · " + modelData.notes : "")))
                                       color: modelData.broken ? "#e07b6f" : "#8ba1af"; font.pixelSize: 10; wrapMode: Text.WordWrap; width: parent.width }
                            }
                            Btn { text: "Fly"; accent: true; enabled: !modelData.broken; onClicked: root.message = demoBridge.fly(modelData.name) }
                            Btn { text: "Edit"; visible: !modelData.builtin && !modelData.broken; onClicked: root.edit(modelData) }
                            Btn { text: "Delete"; visible: !modelData.builtin; onClicked: demoBridge.remove(modelData.name) }
                        }
                    }
                    Text { text: root.message || demoBridge.status; color: "#81d1c4"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true
                           objectName: "demoMessage" }
                }
                Card {
                    title: "NEW OR EDIT"
                    Layout.fillWidth: true; Layout.preferredWidth: 3; Layout.alignment: Qt.AlignTop
                    Flow {
                        Layout.fillWidth: true
                        spacing: 10
                        Field { id: dName; label: "NAME (FOR fgfs-mga demo NAME)"; placeholder: "short-final-kezm"; fieldWidth: 200 }
                        Field { id: dTitle; label: "TITLE"; placeholder: "Short final at Eastman"; fieldWidth: 220 }
                        Field { id: dPlane; label: "PLANE (fgfs-mga WORD)"; text: "warrior"; fieldWidth: 120 }
                        Field { id: dAirport; label: "AIRPORT"; text: "KEZM"; fieldWidth: 70 }
                        ColumnLayout {
                            spacing: 3
                            Text { text: "START"; color: "#78909e"; font.pixelSize: 9 }
                            ComboBox { id: startBox; Layout.preferredWidth: 150; textRole: "text"; valueRole: "value"
                                       model: [{text: "On a runway", value: "runway"}, {text: "At a parking spot", value: "parking"},
                                               {text: "In the air", value: "air"}] }
                        }
                        Field { id: dRunway; label: "RUNWAY"; placeholder: "02"; fieldWidth: 60; visible: startBox.currentValue === "runway" }
                        Field { id: dPark; label: "PARKING SPOT"; fieldWidth: 140; visible: startBox.currentValue === "parking" }
                        Field { id: dAlt; label: "ALTITUDE FT"; text: "3000"; fieldWidth: 80; visible: startBox.currentValue === "air" }
                        Field { id: dKt; label: "AIRSPEED KT"; text: "100"; fieldWidth: 70; visible: startBox.currentValue === "air" }
                        Field { id: dOff; label: "NM OUT ON FINAL"; text: "0"; fieldWidth: 80; visible: startBox.currentValue === "air" }
                        Field { id: dHdg; label: "HEADING"; placeholder: "runway's"; fieldWidth: 70; visible: startBox.currentValue === "air" }
                        ColumnLayout {
                            spacing: 3
                            Text { text: "TIME OF DAY"; color: "#78909e"; font.pixelSize: 9 }
                            ComboBox { id: timeBox; Layout.preferredWidth: 120; model: demoBridge.times; currentIndex: 2 }
                        }
                        ColumnLayout {
                            spacing: 3
                            Text { text: "VIEW"; color: "#78909e"; font.pixelSize: 9 }
                            ComboBox { id: viewBox; Layout.preferredWidth: 120; model: demoBridge.views }
                        }
                        ColumnLayout {
                            spacing: 3
                            Text { text: "WEATHER"; color: "#78909e"; font.pixelSize: 9 }
                            ComboBox { id: wxBox; Layout.preferredWidth: 240
                                       model: ["Live", "The Weather Studio's built METAR"] }
                        }
                        Field { id: dNotes; label: "NOTES"; fieldWidth: 300 }
                    }
                    Text { text: wxBox.currentIndex === 1 ? (weatherBridge.builtMetar || "Build a METAR in the Weather tab first.") : ""
                           visible: text !== ""; color: "#adc0cb"; font.family: "monospace"; font.pixelSize: 10; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true }
                    Text { text: demoBridge.preview(root.draft()); color: "#6e8593"; font.family: "monospace"; font.pixelSize: 10
                           wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; objectName: "demoPreview" }
                    Btn { text: "Save demo"; accent: true; onClicked: root.message = demoBridge.save(root.draft()) }
                }
            }
        }
    }
}
