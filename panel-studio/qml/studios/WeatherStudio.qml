import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Weather Studio: live METAR and TAF, NOAA winds aloft as FlightGear will get them, a METAR builder, the latest
// GOES satellite picture, and the weather fgfs-mga flies next. Works offline from what it saved last.
Rectangle {
    id: root
    objectName: "weatherStudio"
    color: "#0a1118"
    property var planDraft: ({})
    property var aloftRows: [{ft: 3000, dir: 0, kt: 0}, {ft: 6000, dir: 0, kt: 0}, {ft: 9000, dir: 0, kt: 0},
                             {ft: 12000, dir: 0, kt: 0}, {ft: 18000, dir: 0, kt: 0}]
    property string flyMessage: ""

    function currentPlan() {
        var w = useMetar.checked ? "metar" : "live"
        var winds = windsNoaa.checked ? "noaa" : windsFg.checked ? "flightgear" : "custom"
        var aloft = []
        for (var i = 0; i < aloftRepeater.count; ++i) {
            var it = aloftRepeater.itemAt(i)
            if (it.ftText !== "") aloft.push({ft: parseInt(it.ftText), dir: parseInt(it.dirText || "0"), kt: parseInt(it.ktText || "0")})
        }
        return {apply: applyBox.currentValue, weather: w, metar: weatherBridge.builtMetar, winds: winds, aloft: aloft,
                taf_turbulence: tafTurb.checked, taf_station: tafStation.text.toUpperCase()}
    }
    function buildFromFields() {
        weatherBridge.build({station: weatherBridge.station, wind_dir: windDir.text === "VRB" ? "VRB" : Number(windDir.text || 0),
                             wind_kt: Number(windKt.text || 0), gust_kt: Number(gustKt.text || 0),
                             vis_sm: Number(visBox.currentText), weather_text: wxText.text, clouds_text: cloudText.text,
                             temp_c: Number(tempC.text || 15), dew_c: Number(dewC.text || 5), altim_inhg: Number(altim.text || 29.92)})
    }
    function fillFromPreset(p) {
        windDir.text = String(p.wind_dir); windKt.text = String(p.wind_kt); gustKt.text = p.gust_kt ? String(p.gust_kt) : ""
        var vi = visBox.model.indexOf(String(p.vis_sm)); visBox.currentIndex = vi >= 0 ? vi : visBox.model.length - 1
        wxText.text = (p.weather || []).join(" ")
        var c = []
        for (var i = 0; i < (p.clouds || []).length; ++i) {
            var l = p.clouds[i]; var h = String(Math.round(l.ft / 100)); while (h.length < 3) h = "0" + h
            c.push(l.cover + h + (l.type || ""))
        }
        cloudText.text = c.join(" "); tempC.text = String(p.temp_c); dewC.text = String(p.dew_c); altim.text = Number(p.altim_inhg).toFixed(2)
        buildFromFields()
    }
    function fillFromDecoded(d) {
        fillFromPreset({wind_dir: d.variable ? "VRB" : (d.wind_dir || 0), wind_kt: d.wind_kt || 0, gust_kt: d.gust_kt || 0,
                        vis_sm: d.vis_sm >= 10 ? 10 : d.vis_sm, weather: d.weather || [], clouds: d.clouds || [],
                        temp_c: d.temp_c === null || d.temp_c === undefined ? 15 : d.temp_c,
                        dew_c: d.dew_c === null || d.dew_c === undefined ? 5 : d.dew_c, altim_inhg: d.altim_inhg || 29.92})
    }
    Component.onCompleted: {
        weatherBridge.refresh()
        var p = weatherBridge.plan
        if (p.weather === "metar" && p.metar) fillFromDecoded(weatherBridge.decode(p.metar))   // the saved METAR
        else fillFromPreset(weatherBridge.presets[0])
    }

    Flickable {
        objectName: "weatherFlick"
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

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Column {
                    spacing: 4
                    Text { text: "Weather Studio"; color: "#edf3f6"; font.pixelSize: 23; font.bold: true }
                    Text { text: "Real weather from the National Weather Service, the winds aloft FlightGear will fly, and your own METARs."
                           color: "#8da3b1"; font.pixelSize: 11 }
                }
                Item { Layout.fillWidth: true }
                Field { id: stationField; label: "STATION"; text: weatherBridge.station; fieldWidth: 80; onAccepted: weatherBridge.setStation(text) }
                Field { id: altField; label: "WINDS FOR ALTITUDE (FT)"; text: "3000"; fieldWidth: 90; onAccepted: weatherBridge.setAltitude(parseInt(text || "0")) }
                Btn { text: studioBridge.offline ? "Show saved" : "Fetch"; accent: true; Layout.alignment: Qt.AlignBottom
                      onClicked: { weatherBridge.setStation(stationField.text); weatherBridge.setAltitude(parseInt(altField.text || "0")) } }
                BusyIndicator { running: weatherBridge.busy; visible: running; Layout.preferredWidth: 26; Layout.preferredHeight: 26 }
            }
            Text { text: weatherBridge.status; color: "#8ba1af"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true
                   objectName: "weatherStatus" }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Card {
                    title: "LIVE METAR  ·  " + weatherBridge.station + (weatherBridge.info.name ? "  ·  " + weatherBridge.info.name : "")
                    Layout.fillWidth: true; Layout.preferredWidth: 3; Layout.alignment: Qt.AlignTop
                    note: weatherBridge.metar.raw ? (weatherBridge.metar.live ? "Live from " + weatherBridge.metar.source
                                                    : "Saved report, " + weatherBridge.metar.ageText + ". " + (weatherBridge.metar.note || ""))
                                                  : (weatherBridge.metar.note || "Press Fetch.")
                    RowLayout {
                        spacing: 10
                        CatBadge { cat: weatherBridge.metar.decoded ? (weatherBridge.metar.decoded.category || "") : "" }
                        Text { text: weatherBridge.metar.raw || "No report yet"; color: "#e5edf2"; font.family: "monospace"; font.pixelSize: 12
                               wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; objectName: "metarRaw" }
                    }
                    Text { text: weatherBridge.metar.decoded ? (weatherBridge.metar.decoded.summary || "") : ""; color: "#adc0cb"
                           font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    Text { readonly property var unknownGroups: (weatherBridge.metar.decoded && weatherBridge.metar.decoded.unknown) || []
                           visible: unknownGroups.length > 0
                           text: visible ? "Not decoded: " + unknownGroups.join(" ") : ""; color: "#d5a45d"; font.pixelSize: 10 }
                }
                Card {
                    title: "TAF"
                    Layout.fillWidth: true; Layout.preferredWidth: 2; Layout.alignment: Qt.AlignTop
                    note: weatherBridge.taf.lines && weatherBridge.taf.lines.length ? (weatherBridge.taf.live ? "Live from " + weatherBridge.taf.source
                                                    : "Saved forecast, " + weatherBridge.taf.ageText) : "No forecast for this station (small fields often have none)."
                    Repeater {
                        model: weatherBridge.taf.lines || []
                        delegate: ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            readonly property var extras: (weatherBridge.taf.extras || [])[index] || []
                            Text { text: modelData; color: index === 0 ? "#e5edf2" : "#adc0cb"; font.family: "monospace"; font.pixelSize: 11
                                   wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; leftPadding: index === 0 ? 0 : 14 }
                            Repeater {
                                model: parent.extras
                                delegate: Text { text: "· " + modelData; color: "#81d1c4"; font.pixelSize: 10; wrapMode: Text.WordWrap
                                                 Layout.fillWidth: true; leftPadding: 28 }
                            }
                        }
                    }
                    Text { visible: (weatherBridge.taf.summary || []).length > 0; text: "WHAT THE MILITARY GROUPS ADD"
                           color: "#78909e"; font.pixelSize: 9; font.bold: true; topPadding: 4 }
                    Repeater {
                        model: weatherBridge.taf.summary || []
                        delegate: Text { text: modelData; color: "#e5edf2"; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Text { readonly property var p: weatherBridge.taf.problems || []
                           visible: p.length > 0; objectName: "tafProblems"
                           text: visible ? "Written against the code manual: " + p.join("; ") : ""
                           color: "#d5a45d"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    Text { readonly property var u: weatherBridge.taf.unknown || []
                           visible: u.length > 0
                           text: visible ? "Not decoded (not in the code manual): " + u.join(" ") : ""
                           color: "#d5a45d"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                }
            }

            Card {
                id: milCard
                title: "MILITARY TAFS WITHIN 150 NM  ·  " + weatherBridge.station
                Layout.fillWidth: true
                objectName: "militaryTafs"
                readonly property var mil: (weatherBridge.tafsNear.tafs || []).filter(function(t) { return t.military })
                note: (weatherBridge.tafsNear.note ? weatherBridge.tafsNear.note + ". " : "") + "Military TAFs add the lowest altimeter (QNH ... INS), the day's " +
                      "warmest and coldest (TX/TN), turbulence (5-groups) and icing (6-groups) not tied to thunderstorms, " +
                      "decoded with the Air Force code manual (AFMAN 15-124). Heights are above each field. Limited-duty " +
                      "bases stop their TAFs when the field closes; the remark says when the next one comes."
                Text { visible: milCard.mil.length === 0
                       text: "None current within 150 nm" + ((weatherBridge.tafsNear.tafs || []).length ? " (" + weatherBridge.tafsNear.tafs.length + " civilian TAFs)." : ".")
                       color: "#adc0cb"; font.pixelSize: 11 }
                Repeater {
                    model: milCard.mil
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            spacing: 10
                            Text { text: modelData.id; color: "#e5edf2"; font.bold: true; font.pixelSize: 12 }
                            Text { text: modelData.nm + " nm  ·  " + modelData.name; color: "#8197a4"; font.pixelSize: 10 }
                            Btn { text: "Show it above"; onClicked: weatherBridge.setStation(modelData.id) }
                        }
                        Repeater {
                            model: modelData.summary
                            delegate: Text { text: "· " + modelData; color: "#adc0cb"; font.pixelSize: 10; wrapMode: Text.WordWrap
                                             Layout.fillWidth: true; leftPadding: 10 }
                        }
                        Text { visible: modelData.problems.length > 0; text: "Written against the code manual: " + modelData.problems.join("; ")
                               color: "#d5a45d"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true; leftPadding: 10 }
                    }
                }
            }

            Card {
                title: "NOAA WINDS ALOFT  ·  WHAT FLIGHTGEAR GETS WITH LIVE WEATHER"
                Layout.fillWidth: true
                note: "The same forecast, stations and blend fgfs-mga's mga-winds uses in flight: the nearest three stations within 250 nm, " +
                      "inverse distance squared on the wind vector, and the five levels around your altitude. " +
                      (weatherBridge.winds.unplaced && weatherBridge.winds.unplaced.length ? weatherBridge.winds.unplaced.length + " stations had no position in FlightGear's navaid data." : "")
                Text { text: weatherBridge.winds.status || "Fetch a station first."; color: "#adc0cb"; font.pixelSize: 11; wrapMode: Text.WordWrap
                       Layout.fillWidth: true; objectName: "windsStatus" }
                Column {
                    visible: (weatherBridge.winds.rows || []).length > 0
                    spacing: 3
                    Row {
                        spacing: 22
                        Text { width: 60; text: "FEET"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        Repeater { model: weatherBridge.winds.stations || []
                                   delegate: Text { width: 120; text: modelData; color: "#78909e"; font.pixelSize: 9; font.bold: true } }
                        Text { text: "BLEND (FLOWN)"; color: "#81d1c4"; font.pixelSize: 9; font.bold: true }
                    }
                    Repeater {
                        model: weatherBridge.winds.rows || []
                        delegate: Row {
                            spacing: 22
                            Text { width: 60; text: Number(modelData.ft).toLocaleString(Qt.locale("en_US"), "f", 0); color: "#e5edf2"; font.pixelSize: 11 }
                            Repeater { model: modelData.cells
                                       delegate: Text { width: 120; text: modelData || "—"; color: "#adc0cb"; font.pixelSize: 11 } }
                            Text { text: modelData.blend || "—"; color: "#81d1c4"; font.pixelSize: 11; font.bold: true }
                        }
                    }
                }
                Text {
                    visible: (weatherBridge.winds.aloft || []).length > 0
                    text: {
                        var a = weatherBridge.winds.aloft || []; var s = []
                        for (var i = 0; i < a.length; ++i) s.push(a[i].ft + " ft " + ("00" + a[i].dir).slice(-3) + "° " + a[i].kt + " kt")
                        return "FlightGear's five aloft entries at " + altField.text + " ft: " + s.join("  ·  ")
                    }
                    color: "#8ba1af"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Card {
                    title: "METAR BUILDER"
                    Layout.fillWidth: true; Layout.preferredWidth: 3; Layout.alignment: Qt.AlignTop
                    note: "Builds a standard METAR at " + weatherBridge.station + " for now. FlightGear flies it with live weather off. " +
                          "Copy it into the launcher window's Environment page (Custom METAR), or save it below."
                    RowLayout {
                        spacing: 8
                        Text { text: "Start from"; color: "#8197a4"; font.pixelSize: 10 }
                        ComboBox {
                            id: presetBox
                            Layout.preferredWidth: 260
                            model: weatherBridge.presets
                            textRole: "title"
                            onActivated: root.fillFromPreset(weatherBridge.presets[currentIndex])
                        }
                        Btn { text: "Use the live report"; enabled: !!weatherBridge.metar.raw
                              onClicked: root.fillFromDecoded(weatherBridge.metar.decoded) }
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 10
                        Field { id: windDir; label: "WIND FROM (° or VRB)"; fieldWidth: 80; onAccepted: root.buildFromFields() }
                        Field { id: windKt; label: "WIND KT"; fieldWidth: 60; onAccepted: root.buildFromFields() }
                        Field { id: gustKt; label: "GUSTS KT"; fieldWidth: 60; onAccepted: root.buildFromFields() }
                        ColumnLayout {
                            spacing: 3
                            Text { text: "VISIBILITY SM"; color: "#78909e"; font.pixelSize: 9 }
                            ComboBox { id: visBox; Layout.preferredWidth: 80
                                       model: ["0.25", "0.5", "0.75", "1", "1.5", "2", "2.5", "3", "4", "5", "6", "7", "8", "9", "10"]
                                       currentIndex: 14; onActivated: root.buildFromFields() }
                        }
                        Field { id: wxText; label: "WEATHER (e.g. -RA BR)"; fieldWidth: 120; onAccepted: root.buildFromFields() }
                        Field { id: cloudText; label: "CLOUDS (e.g. BKN030 OVC050)"; fieldWidth: 170; onAccepted: root.buildFromFields() }
                        Field { id: tempC; label: "TEMP °C"; fieldWidth: 60; onAccepted: root.buildFromFields() }
                        Field { id: dewC; label: "DEW °C"; fieldWidth: 60; onAccepted: root.buildFromFields() }
                        Field { id: altim; label: "ALTIMETER inHg"; fieldWidth: 70; onAccepted: root.buildFromFields() }
                    }
                    RowLayout {
                        spacing: 10
                        Btn { text: "Build"; accent: true; onClicked: root.buildFromFields() }
                        Btn { text: "Copy for the launcher"; enabled: weatherBridge.builtMetar !== ""
                              onClicked: { studioBridge.copyText(weatherBridge.builtMetar); root.flyMessage = "METAR copied" } }
                        CatBadge { cat: weatherBridge.builtDecoded.category || "" }
                    }
                    Text { text: weatherBridge.builtError ? "Not built: " + weatherBridge.builtError : weatherBridge.builtMetar
                           color: weatherBridge.builtError ? "#e07b6f" : "#e5edf2"; font.family: "monospace"; font.pixelSize: 12
                           wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; objectName: "builtMetar" }
                    Text { text: weatherBridge.builtDecoded.summary || ""; color: "#adc0cb"; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                }
                Card {
                    title: "SATELLITE  ·  GOES GEOCOLOR"
                    Layout.fillWidth: true; Layout.preferredWidth: 2; Layout.alignment: Qt.AlignTop
                    note: (weatherBridge.satellite.note || "") + "  Imagery: NOAA/NESDIS STAR."
                    RowLayout {
                        spacing: 8
                        ComboBox { id: sectorBox; Layout.fillWidth: true; model: weatherBridge.sectors; textRole: "title"; valueRole: "id"
                                   onActivated: weatherBridge.refreshSatellite(currentValue) }
                        Btn { text: "Open SKYNET WX"; onClicked: studioBridge.openUrl(weatherBridge.skynetUrl) }
                    }
                    Image {
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? width : 0
                        fillMode: Image.PreserveAspectFit
                        source: weatherBridge.satellite.url || ""
                        visible: source !== ""
                        cache: false
                        asynchronous: true
                    }
                    Text { visible: !weatherBridge.satellite.url; text: "No picture saved yet."; color: "#6e8593"; font.pixelSize: 10 }
                }
            }

            Card {
                title: "YOUR NEXT FLIGHTS"
                Layout.fillWidth: true
                note: "Saved for fgfs-mga, which adds it when a flight starts without the launcher window (fgfs-mga warrior, demos, " +
                      "career, \"Fly now\" here). The launcher window sets its own weather on its Environment page, so there fgfs-mga " +
                      "leaves this out and says so. --no-studio-weather skips it for one flight."
                RowLayout {
                    spacing: 18
                    ColumnLayout {
                        spacing: 4
                        Text { text: "WEATHER"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        RadioButton { id: useLive; text: "Live (as fgfs-mga does now)"; checked: weatherBridge.plan.weather !== "metar" }
                        RadioButton { id: useMetar; text: "The METAR built above"; checked: weatherBridge.plan.weather === "metar"
                                      enabled: weatherBridge.builtMetar !== "" }
                    }
                    ColumnLayout {
                        spacing: 4
                        Text { text: "WINDS ALOFT"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        RadioButton { id: windsNoaa; text: "NOAA forecast (with live weather)"; checked: weatherBridge.plan.winds === "noaa" }
                        RadioButton { id: windsFg; text: "FlightGear's own guess"; checked: weatherBridge.plan.winds === "flightgear" }
                        RadioButton { id: windsOwn; text: "My own, below"; checked: weatherBridge.plan.winds === "custom" }
                    }
                    ColumnLayout {
                        spacing: 3
                        visible: windsOwn.checked
                        Text { text: "FEET   ·   FROM °   ·   KT"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        Repeater {
                            id: aloftRepeater
                            model: (weatherBridge.plan.aloft && weatherBridge.plan.aloft.length) ? weatherBridge.plan.aloft : root.aloftRows
                            delegate: RowLayout {
                                property alias ftText: f1.text
                                property alias dirText: f2.text
                                property alias ktText: f3.text
                                spacing: 6
                                TextField { id: f1; text: String(modelData.ft); Layout.preferredWidth: 70; color: "#e5edf2" }
                                TextField { id: f2; text: String(modelData.dir); Layout.preferredWidth: 50; color: "#e5edf2" }
                                TextField { id: f3; text: String(modelData.kt); Layout.preferredWidth: 50; color: "#e5edf2" }
                            }
                        }
                    }
                    ColumnLayout {
                        spacing: 4
                        Text { text: "TURBULENCE"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        CheckBox { id: tafTurb; text: "Fly a TAF's turbulence layers"; checked: weatherBridge.plan.taf_turbulence === true }
                        RowLayout {
                            enabled: tafTurb.checked
                            spacing: 6
                            Text { text: "TAF of"; color: "#8197a4"; font.pixelSize: 10 }
                            TextField { id: tafStation; Layout.preferredWidth: 70; color: "#e5edf2"
                                        text: weatherBridge.plan.taf_station || weatherBridge.station }
                        }
                        Text { text: "Its 5-groups in force at launch, near that field\n(FlightGear's light, moderate, severe)"
                               color: "#6e8593"; font.pixelSize: 9 }
                    }
                    ColumnLayout {
                        spacing: 4
                        Text { text: "USE IT FOR"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                        ComboBox {
                            id: applyBox
                            Layout.preferredWidth: 200
                            textRole: "text"; valueRole: "value"
                            model: [{text: "Not used (live as now)", value: "off"}, {text: "My next flight only", value: "next"},
                                    {text: "Every flight", value: "always"}]
                            currentIndex: weatherBridge.plan.apply === "next" ? 1 : weatherBridge.plan.apply === "always" ? 2 : 0
                        }
                        Btn { text: "Save"; accent: true; onClicked: root.flyMessage = weatherBridge.savePlan(root.currentPlan()) }
                    }
                }
                Text { text: "Adds: " + weatherBridge.planArgs(root.currentPlan()).join(" "); color: "#6e8593"; font.family: "monospace"
                       font.pixelSize: 10; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true }
                RowLayout {
                    spacing: 10
                    Text { text: "Fly now in"; color: "#8197a4"; font.pixelSize: 10 }
                    TextField { id: flyWord; text: "warrior"; Layout.preferredWidth: 120; color: "#e5edf2" }
                    Btn { text: "Fly now with this weather"; onClicked: root.flyMessage = weatherBridge.flyNow(flyWord.text, root.currentPlan()) }
                    Text { text: root.flyMessage; color: "#81d1c4"; font.pixelSize: 10; objectName: "weatherMessage" }
                }
            }
        }
    }
}
