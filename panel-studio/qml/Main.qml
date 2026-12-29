import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick3D
import QtQuick3D.Helpers

ApplicationWindow {
    id: window
    // Fit the logical desktop geometry, not the physical pixel count. This
    // matters on high-DPI ROCK 5B sessions where 1280×720 logical pixels can
    // map to 1920×1080 physical pixels at 1.5× scaling.
    width: Math.min(1540, Math.round(Screen.width * 0.97))
    height: Math.min(940, Math.round(Screen.height * 0.96))
    minimumWidth: Math.min(1180, Math.round(Screen.width * 0.90))
    minimumHeight: Math.min(760, Math.round(Screen.height * 0.88))
    visible: true
    title: "MGA Studio 0.7.0  ·  " + studioTabTitle(studioBridge.tab)
    color: "#0a1118"

    property string activePage: (typeof startPage !== "undefined" && startPage) ? startPage : "Overview"
    property string aircraftSearch: ""
    property string sourceSearch: ""
    property string catalogSearch: ""
    property string paletteSearch: ""
    property var paletteItems: []
    property int paletteCatalogCount: -1
    onPaletteSearchChanged: refreshPaletteItems()
    function refreshPaletteItems() {
        var needle = paletteSearch.toLowerCase()
        paletteCatalogCount = appBridge.catalogItems.length
        paletteItems = appBridge.catalogItems.filter(function(item) {
            return needle === "" || (String(item.name) + " " + String(item.path)).toLowerCase().indexOf(needle) >= 0
        }).map(function(item) { return { id: item.id, name: item.name } })
    }
    function paletteThumb(itemId) {
        var items = appBridge.catalogItems
        for (var i = 0; i < items.length; ++i)
            if (items[i].id === itemId) return items[i].previewUrl || ""
        return ""
    }

    // Drag proxy for the cockpit palette's instrument list: it floats above every page while an
    // instrument is dragged and is dropped on the 2D panel's DropArea.
    Rectangle {
        id: paletteDragProxy
        objectName: "paletteDragProxy"
        property string itemId: ""
        property string itemName: ""
        property bool dragging: false
        visible: dragging
        z: 10000
        width: 170; height: 34; radius: 6
        color: "#1b3b42"; border.color: "#61b8aa"; opacity: 0.92
        Drag.active: dragging
        Drag.keys: ["panel-studio/catalog-instrument"]
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2
        Text {
            anchors.centerIn: parent; width: parent.width - 12
            text: "◉  " + paletteDragProxy.itemName; elide: Text.ElideRight
            color: "#e5edf1"; font.pixelSize: 12; font.bold: true
        }
    }
    property string catalogMode: "installed"
    readonly property var catalogRecords: catalogMode === "market" ? appBridge.marketCatalogItems : appBridge.catalogItems
    readonly property var activeCatalogSelection: catalogMode === "market" ? appBridge.marketCatalogSelection : appBridge.catalogSelection
    property bool artworkMode: true
    property bool threeDMode: false
    property int selectedCockpitModelIndex: -1
    property string selectedCockpitPartObjectName: ""
    property string pickDebug: "Pick test idle"
    property bool cockpitMoveMode: false
    property string cockpitMoveAxis: "X"
    property real cockpitDragStartX: 0
    property real cockpitDragStartY: 0
    property real cockpitDragAxisScreenX: 1
    property real cockpitDragAxisScreenY: 0
    property real cockpitDragMetresPerPixel: 0.003
    property real cockpitMoveSnap: 0.01
    property var cockpitDragStartDelta: [0, 0, 0]
    property bool cockpitDragMoved: false
    property bool cockpitDragActive: false
    readonly property var selectedCockpitModel:
        selectedCockpitModelIndex >= 0 && selectedCockpitModelIndex < appBridge.cockpit3dInventory.length
        ? appBridge.cockpit3dInventory[selectedCockpitModelIndex] : null

    function selectedCockpitTranslationDelta() {
        if (!selectedCockpitModel) return [0, 0, 0]
        var override = appBridge.cockpit3dTransformOverrides[selectedCockpitModel.id]
        return override && override.translationFg ? override.translationFg : [0, 0, 0]
    }
    function cockpitAxisSceneVector(axis) {
        // FlightGear X-forward/Y-right/Z-up mapped into the Quick 3D Y-up scene.
        if (axis === "X") return Qt.vector3d(1, 0, 0)
        if (axis === "Y") return Qt.vector3d(0, 0, -1)
        return Qt.vector3d(0, 1, 0)
    }
    function cockpitGizmoGeometry(axis) {
        if (!selectedCockpitModel) return { x: 0, y: 0, dx: 0, dy: 0, length: 0, angle: 0 }
        var p = selectedCockpitModel.position
        var pivot = selectedCockpitModel.pivotPositionFg || [Number(p.x), Number(p.y), Number(p.z)]
        var delta = selectedCockpitTranslationDelta()
        var origin3d = Qt.vector3d(Number(pivot[0]) + Number(delta[0]),
                                  Number(pivot[2]) + Number(delta[2]),
                                  -Number(pivot[1]) - Number(delta[1]))
        var end3d = origin3d.plus(cockpitAxisSceneVector(axis).times(0.45))
        var a = actual3DCockpitViewport.mapFrom3DScene(origin3d)
        var b = actual3DCockpitViewport.mapFrom3DScene(end3d)
        var dx = b.x - a.x
        var dy = b.y - a.y
        return { x: a.x, y: a.y, dx: dx, dy: dy,
                 length: Math.sqrt(dx * dx + dy * dy),
                 angle: Math.atan2(dy, dx) * 180 / Math.PI }
    }
    function syncCockpitTranslationFields() {
        var delta = selectedCockpitTranslationDelta()
        if (typeof modelOffsetX !== "undefined") modelOffsetX.text = Number(delta[0]).toFixed(3)
        if (typeof modelOffsetY !== "undefined") modelOffsetY.text = Number(delta[1]).toFixed(3)
        if (typeof modelOffsetZ !== "undefined") modelOffsetZ.text = Number(delta[2]).toFixed(3)
        var override = selectedCockpitModel ? appBridge.cockpit3dTransformOverrides[selectedCockpitModel.id] : null
        var rotation = override && override.rotationSceneDeg ? override.rotationSceneDeg : [0, 0, 0]
        var scale = override && override.scaleScene ? override.scaleScene : [1, 1, 1]
        if (typeof modelRotX !== "undefined") modelRotX.text = Number(rotation[0]).toFixed(1)
        if (typeof modelRotY !== "undefined") modelRotY.text = Number(rotation[1]).toFixed(1)
        if (typeof modelRotZ !== "undefined") modelRotZ.text = Number(rotation[2]).toFixed(1)
        if (typeof modelScaleX !== "undefined") modelScaleX.text = Number(scale[0]).toFixed(3)
        if (typeof modelScaleY !== "undefined") modelScaleY.text = Number(scale[1]).toFixed(3)
        if (typeof modelScaleZ !== "undefined") modelScaleZ.text = Number(scale[2]).toFixed(3)
    }
    onSelectedCockpitModelIndexChanged: syncCockpitTranslationFields()
    property int trainerIndex: 0
    property string trainerMode: (typeof startTrainerMode !== "undefined" && startTrainerMode) ? startTrainerMode : "lessons"
    property real demoPitch: 0
    property real demoBank: 0
    property bool trainerReveal: false
    property bool garminTrainerReveal: false
    property bool oemTrainerReveal: false
    property string modScreen: "Engine"
    function modScreenIndex() {
        switch (modScreen) {
        case "FDLAS": return 1
        case "Weather Radar": return 2
        case "Red Griffin ATC": return 3
        default: return 0
        }
    }

    function updateG1000Pfd() {
        appBridge.updateG1000PfdState(
            g1000Pitch.value, g1000Roll.value, g1000Slip.value,
            g1000Ias.value, g1000Alt.value, g1000Vsi.value,
            g1000Baro.value, g1000Heading.value, appBridge.garminG1000PfdState.selectedAltitude)
    }

    function g1000MfdPageUrl() {
        var assets = appBridge.garminTrainerAssets
        switch (String(appBridge.garminG1000State.mfd_page || "MAP")) {
        case "FLIGHT PLAN": return assets.g1000MfdFlightPlan || ""
        case "DIRECT TO": return assets.g1000MfdDirectTo || ""
        case "EIS": return assets.g1000MfdEis || ""
        case "NEAREST": return assets.g1000MfdNearest || ""
        case "CHECKLIST": return assets.g1000MfdChecklist || ""
        case "TRAFFIC": return assets.g1000MfdTraffic || ""
        default: return assets.g1000MfdMap || ""
        }
    }

    function pageIndex(name) {
        switch (name) {
        case "Aircraft Library": return 1
        case "Source Explorer": return 2
        case "Cockpit Studio": return 3
        case "Instrument Catalog": return 4
        case "Panel Trainer": return 5
        case "Systems Graph": return 6
        case "Live Preview": return 7
        case "Livery Studio": return 8
        case "Mod Integrations": return 9
        default: return 0
        }
    }

    FileDialog {
        id: saveDialog
        title: "Save Panel Studio project"
        fileMode: FileDialog.SaveFile
        nameFilters: ["Panel Studio Project (*.json)", "All files (*)"]
        onAccepted: appBridge.saveProject(selectedFile.toLocalFile())
    }
    FileDialog {
        id: openDialog
        title: "Open Panel Studio project"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Panel Studio Project (*.json)", "All files (*)"]
        onAccepted: appBridge.loadProject(selectedFile.toLocalFile())
    }
    FileDialog {
        id: liveryOpenDialog
        title: "Open FlightGear livery texture"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Texture images (*.png *.jpg *.jpeg *.webp)", "All files (*)"]
        onAccepted: appBridge.loadLivery(selectedFile.toLocalFile())
    }
    FileDialog {
        id: liverySaveDialog
        title: "Export edited livery texture"
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG texture (*.png)", "All files (*)"]
        onAccepted: appBridge.exportLivery(selectedFile.toLocalFile())
    }

    component NavButton: Rectangle {
        required property string label
        required property string glyph
        property bool active: false
        signal chosen()
        Layout.fillWidth: true
        height: 41
        radius: 7
        color: active ? "#183c43" : navMouse.containsMouse ? "#172630" : "transparent"
        border.color: active ? "#2d7772" : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 11
            Text { text: glyph; color: active ? "#81d1c4" : "#8097a6"; font.pixelSize: 16; Layout.preferredWidth: 18 }
            Text { text: label; color: active ? "#e5f3f2" : "#adbdc7"; font.pixelSize: 11; font.bold: active }
        }
        MouseArea { id: navMouse; anchors.fill: parent; hoverEnabled: true; onClicked: chosen() }
    }

    component SectionLabel: Text {
        color: "#78909e"
        font.pixelSize: 9
        font.bold: true
        font.letterSpacing: 1
    }

    component PrimaryButton: Button {
        id: primary
        property bool accent: false
        background: Rectangle {
            radius: 6
            color: primary.down ? "#245b58" : primary.accent ? "#1e7069" : "#1a2a35"
            border.color: primary.accent ? "#348e84" : "#304653"
        }
        contentItem: Text {
            text: primary.text
            color: "#e6f0f3"
            font.pixelSize: 10
            font.bold: primary.accent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }

    component LiveSnapshotImportControl: ColumnLayout {
        id: liveImportControl
        property string statusText: ""
        property bool canImport: false
        signal importRequested()
        spacing: 3
        PrimaryButton {
            Layout.fillWidth: true
            text: "IMPORT FRESH FLIGHTGEAR SNAPSHOT"
            enabled: liveImportControl.canImport
            accent: true
            onClicked: liveImportControl.importRequested()
        }
        Text {
            text: liveImportControl.statusText
            color: "#d3b06d"; font.pixelSize: 8
            wrapMode: Text.WordWrap; Layout.fillWidth: true
        }
    }

    component TelemetryMetricCard: Rectangle {
        id: telemetryCard
        required property string signalKey
        property string titleOverride: ""
        property int decimals: 1
        property string validSignalKey: ""
        property bool boolDisplay: false
        property var values: appBridge.liveAvionicsState.values || ({})
        readonly property var sample: values[signalKey] || null
        readonly property var validSample: validSignalKey !== "" ? (values[validSignalKey] || null) : null
        readonly property bool available: appBridge.liveConnected && sample !== null &&
            sample.quality === "valid" && sample.value !== null &&
            (validSignalKey === "" || (validSample !== null && validSample.quality === "valid" && Number(validSample.value) > 0.5))
        readonly property string displayValue: {
            if (!available) return "—"
            if (boolDisplay) return Number(sample.value) > 0.5 ? "ON" : "OFF"
            if (typeof sample.value === "string") return sample.value
            return Number(sample.value).toFixed(decimals)
        }
        Layout.fillWidth: true
        Layout.preferredHeight: 74
        radius: 7
        color: "#111f28"
        border.color: available ? "#35574f" : "#3b4142"
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 4
            Text {
                text: telemetryCard.titleOverride !== "" ? telemetryCard.titleOverride :
                      (telemetryCard.sample ? telemetryCard.sample.label : telemetryCard.signalKey.replace(/_/g, " "))
                color: "#8ca4ae"
                font.pixelSize: 8
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Text {
                    text: telemetryCard.displayValue
                    color: telemetryCard.available ? "#e6f1ed" : "#788892"
                    font.pixelSize: 17
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    text: telemetryCard.sample ? telemetryCard.sample.unit : ""
                    color: "#82a99f"; font.pixelSize: 8
                }
            }
            Text {
                text: telemetryCard.sample ? telemetryCard.sample.quality.toUpperCase() : "UNAVAILABLE"
                color: telemetryCard.available ? "#82b6a9" : "#c49a76"
                font.pixelSize: 6
            }
        }
    }

    // MGA Studio: one window, one tab per studio. Panel is Panel Studio itself (everything below the bar);
    // the others are their own files in qml/studios/, loaded when first opened.
    readonly property var studioTabs: [
        {id: "panel", title: "Panel", glyph: "▦"}, {id: "weather", title: "Weather", glyph: "☁"},
        {id: "model", title: "Model", glyph: "◭"}, {id: "hangar", title: "Hangar", glyph: "✈"},
        {id: "demo", title: "Demo", glyph: "▶"}, {id: "sound", title: "Sound", glyph: "♪"}, {id: "world", title: "World", glyph: "🌍"}
    ]
    function studioTabTitle(id) {
        for (var i = 0; i < studioTabs.length; ++i) if (studioTabs[i].id === id) return studioTabs[i].title + " Studio"
        return "Panel Studio"
    }
    Rectangle {
        id: studioBar
        objectName: "studioBar"
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        height: 40
        color: "#081019"
        border.color: "#1d2b36"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12; anchors.rightMargin: 12
            spacing: 6
            Text { text: "MGA STUDIO"; color: "#81d1c4"; font.bold: true; font.pixelSize: 12; font.letterSpacing: 1.5
                   Layout.rightMargin: 10 }
            Repeater {
                model: window.studioTabs
                delegate: Rectangle {
                    objectName: "studioTab_" + modelData.id
                    readonly property bool current: studioBridge.tab === modelData.id
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: tabRow.implicitWidth + 26
                    radius: 6
                    color: current ? "#183c43" : tabMouse.containsMouse ? "#14222c" : "transparent"
                    border.color: current ? "#2d7772" : "transparent"
                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 7
                        Text { text: modelData.glyph; color: current ? "#81d1c4" : "#7d93a1"; font.pixelSize: 13 }
                        Text { text: modelData.title; color: current ? "#e5f3f2" : "#adbdc7"; font.pixelSize: 11; font.bold: current }
                    }
                    MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; onClicked: studioBridge.setTab(modelData.id) }
                }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: studioBridge.offline ? "Offline: saved data only" : "Online"
                color: studioBridge.offline ? "#d5a45d" : "#6fbf9a"; font.pixelSize: 10
            }
            Switch {
                objectName: "offlineSwitch"
                checked: studioBridge.offline
                onToggled: studioBridge.setOffline(checked)
                ToolTip.visible: hovered
                ToolTip.text: "Offline: nothing is fetched; every studio shows what it saved last, with its age"
            }
        }
    }
    // Each studio is loaded the first time its tab opens and then kept, so switching tabs keeps its state.
    Repeater {
        model: window.studioTabs.slice(1)
        delegate: Loader {
            objectName: "studio_" + modelData.id
            property bool opened: false
            readonly property bool current: studioBridge.tab === modelData.id
            onCurrentChanged: if (current) opened = true
            Component.onCompleted: if (current) opened = true
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: studioBar.bottom; anchors.bottom: parent.bottom
            active: opened
            visible: current
            source: "studios/" + modelData.title + "Studio.qml"
            onStatusChanged: if (status === Loader.Error) console.warn("MGA Studio: could not load " + source)
        }
    }

    RowLayout {
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: studioBar.bottom; anchors.bottom: parent.bottom
        visible: studioBridge.tab === "panel"
        spacing: 0

        Rectangle {
            Layout.preferredWidth: 224
            Layout.fillHeight: true
            color: "#0e1821"
            border.color: "#1e2c36"
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 9
                    Rectangle {
                        width: 34; height: 34; radius: 8
                        color: "#1d726b"
                        Text { anchors.centerIn: parent; text: "PS"; color: "white"; font.bold: true; font.pixelSize: 12 }
                    }
                    Column {
                        spacing: 2
                        Text { text: "PANEL STUDIO"; color: "#e5eef2"; font.bold: true; font.pixelSize: 13 }
                        Text { text: "AIRCRAFT ENGINEERING"; color: "#6e8593"; font.pixelSize: 8; font.letterSpacing: 1 }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#243540" }
                SectionLabel { text: "WORKSPACES" }
                NavButton { label: "Overview"; glyph: "⌂"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Aircraft Library"; glyph: "✈"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Source Explorer"; glyph: "▤"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Cockpit Studio"; glyph: "▦"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Instrument Catalog"; glyph: "◉"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Panel Trainer"; glyph: "✦"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Systems Graph"; glyph: "⌘"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Live Preview"; glyph: "▶"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Mod Integrations"; glyph: "▣"; active: activePage === label; onChosen: activePage = label }
                NavButton { label: "Livery Studio"; glyph: "✎"; active: activePage === label; onChosen: activePage = label }
                Item { Layout.fillHeight: true }
                Rectangle {
                    Layout.fillWidth: true
                    radius: 8
                    color: "#14232d"
                    border.color: "#293d49"
                    implicitHeight: 90
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 5
                        SectionLabel { text: "FLIGHTGEAR SOURCE" }
                        RowLayout {
                            spacing: 7
                            Rectangle { width: 7; height: 7; radius: 4; color: "#d3a05d" }
                            Text { text: "Read-only inventory"; color: "#c2d0d8"; font.pixelSize: 10 }
                        }
                        Text { text: appBridge.selectedAircraftName; color: "#8198a6"; font.pixelSize: 9; elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                }
                Text { text: "PANEL STUDIO  •  v0.7.0"; color: "#506572"; font.pixelSize: 8 }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                height: 58
                color: "#0d161e"
                border.color: "#1d2b36"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    Text { text: activePage; color: "#e5edf2"; font.pixelSize: 18; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: appBridge.projectName + (appBridge.dirty ? "  •  UNSAVED" : "")
                        color: appBridge.dirty ? "#d5a45d" : "#8096a4"
                        font.pixelSize: 10
                        elide: Text.ElideMiddle
                        Layout.maximumWidth: 260
                    }
                    PrimaryButton { text: "New"; onClicked: appBridge.newProject() }
                    PrimaryButton { text: "Open"; onClicked: openDialog.open() }
                    PrimaryButton { text: "Save"; accent: true; onClicked: saveDialog.open() }
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: window.pageIndex(activePage)

                // 0 OVERVIEW
                Flickable {
                    clip: true
                    contentWidth: width
                    contentHeight: overviewColumn.implicitHeight + 54
                    ColumnLayout {
                        id: overviewColumn
                        x: 26; y: 25
                        width: parent.width - 52
                        spacing: 19
                        Column {
                            spacing: 7
                            Text { text: "Build, inspect, and understand any FlightGear cockpit."; color: "#edf3f6"; font.pixelSize: 25; font.bold: true }
                            Text { text: "The engineering workspace now edits persistent PSIR components and inspects aircraft source without modifying the original aircraft."; color: "#8da3b1"; font.pixelSize: 12 }
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 3
                            columnSpacing: 12
                            rowSpacing: 12
                            Repeater {
                                model: [
                                    {k:"AIRCRAFT INDEXED",v:appBridge.aircraft.length,d:"Aircraft folders discovered"},
                                    {k:"PROJECT COMPONENTS",v:appBridge.componentCount,d:"Persistent PSIR objects"},
                                    {k:"PROJECT STATE",v:appBridge.dirty ? "UNSAVED" : "SAVED",d:"Local project document"}
                                ]
                                delegate: Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 104
                                    radius: 9; color: "#13212b"; border.color: "#263945"
                                    Column {
                                        anchors.fill: parent; anchors.margins: 15; spacing: 8
                                        SectionLabel { text: modelData.k }
                                        Text { text: modelData.v; color: "#e7eff3"; font.pixelSize: 23; font.bold: true }
                                        Text { text: modelData.d; color: "#8197a4"; font.pixelSize: 9 }
                                    }
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 192
                                radius: 9; color: "#13212b"; border.color: "#263945"
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 17; spacing: 9
                                    SectionLabel { text: "01  AIRCRAFT INTELLIGENCE" }
                                    Text { text: "Browse and inspect"; color: "#e4edf2"; font.pixelSize: 17; font.bold: true }
                                    Text { text: "Inventory aircraft folders, identify cockpit-related assets, and inspect XML/Nasal/SVG source without touching the originals."; color: "#8ba1af"; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Item { Layout.fillHeight: true }
                                    PrimaryButton { text: "Open Aircraft Library"; accent: true; onClicked: activePage = "Aircraft Library" }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 192
                                radius: 9; color: "#13212b"; border.color: "#263945"
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 17; spacing: 9
                                    SectionLabel { text: "02  COCKPIT ENGINEERING" }
                                    Text { text: "Design a panel"; color: "#e4edf2"; font.pixelSize: 17; font.bold: true }
                                    Text { text: "Create components, position them on the canvas, edit their geometry and metadata, and save the layout in a PSIR project."; color: "#8ba1af"; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Item { Layout.fillHeight: true }
                                    PrimaryButton { text: "Open Cockpit Studio"; accent: true; onClicked: activePage = "Cockpit Studio" }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 192
                                radius: 9; color: "#13212b"; border.color: "#263945"
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 17; spacing: 9
                                    SectionLabel { text: "03  LEARNING" }
                                    Text { text: "Practice the cockpit"; color: "#e4edf2"; font.pixelSize: 17; font.bold: true }
                                    Text { text: "Panel Trainer includes FlightGear instrument labs, Garmin device trainers, and source-linked OEM avionics familiarization with active-recall lessons. OEM courses are conceptual, not approved aircraft procedures."; color: "#8ba1af"; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Item { Layout.fillHeight: true }
                                    PrimaryButton { text: "Open Panel Trainer"; onClicked: activePage = "Panel Trainer" }
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 90
                            radius: 9; color: "#101d26"; border.color: "#263844"
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 15; spacing: 5
                                SectionLabel { text: "CURRENT STATUS" }
                                Text { text: appBridge.status; color: "#a9bac4"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            }
                        }
                    }
                }

                // 1 AIRCRAFT LIBRARY
                ColumnLayout {
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 18
                        TextField {
                            Layout.fillWidth: true
                            placeholderText: "Filter by aircraft name..."
                            color: "#e3edf2"
                            placeholderTextColor: "#6d8492"
                            onTextChanged: aircraftSearch = text
                            background: Rectangle { color: "#13212b"; radius: 6; border.color: "#2b3f4b" }
                        }
                        PrimaryButton { text: "Rescan"; onClicked: appBridge.refreshAircraft() }
                    }
                    RowLayout {
                        Layout.leftMargin: 20; Layout.rightMargin: 20
                        Text { text: appBridge.aircraft.length + " aircraft indexed"; color: "#8298a6"; font.pixelSize: 10 }
                        Item { Layout.fillWidth: true }
                        Text { text: "Original files are never modified"; color: "#6fae9d"; font.pixelSize: 9 }
                    }
                    ListView {
                        id: aircraftView
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.bottomMargin: 18
                        clip: true; spacing: 8
                        model: appBridge.aircraft.filter(function(a) {
                            return a.name.toLowerCase().indexOf(aircraftSearch.toLowerCase()) >= 0
                        })
                        delegate: Rectangle {
                            width: aircraftView.width; height: 93; radius: 8
                            color: "#13212b"; border.color: "#2a3e4a"
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 13; spacing: 12
                                Rectangle {
                                    width: 42; height: 42; radius: 8; color: "#1b343e"
                                    Text { anchors.centerIn: parent; text: "✈"; color: "#86c9bd"; font.pixelSize: 19 }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 3
                                    Text { text: modelData.name; color: "#e3edf2"; font.bold: true; font.pixelSize: 12 }
                                    Text { text: modelData.path; color: "#718895"; font.pixelSize: 9; elide: Text.ElideMiddle; Layout.fillWidth: true }
                                    Text {
                                        text: modelData.fileCount + " files  ·  " + modelData.cockpitCount +
                                              " cockpit matches  ·  " + modelData.indexedCount + " indexed"
                                        color: "#8ea3af"; font.pixelSize: 9
                                    }
                                }
                                Column {
                                    spacing: 5
                                    PrimaryButton {
                                        text: appBridge.panelLoading ? "Loading…" : "Load cockpit"
                                        accent: true
                                        enabled: !appBridge.panelLoading
                                        onClicked: {
                                            appBridge.selectAircraft(modelData.id)
                                            activePage = "Cockpit Studio"
                                        }
                                    }
                                    Text { text: modelData.truncated ? "Inventory capped" : "Inventory complete"; color: "#718d98"; font.pixelSize: 8; anchors.horizontalCenter: parent.horizontalCenter }
                                }
                            }
                        }
                        footer: Item {
                            width: aircraftView.width; height: appBridge.aircraft.length === 0 ? 95 : 8
                            Text {
                                anchors.centerIn: parent
                                visible: appBridge.aircraft.length === 0
                                text: "No aircraft found. Check --aircraft-root or FLIGHTGEAR_AIRCRAFT_ROOT."
                                color: "#8ca1ad"; font.pixelSize: 11
                            }
                        }
                    }
                }

                // 2 SOURCE EXPLORER
                RowLayout {
                    spacing: 0
                    Rectangle {
                        Layout.preferredWidth: 350; Layout.fillHeight: true
                        color: "#101a23"; border.color: "#22333e"
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 12; spacing: 9
                            Text { text: appBridge.selectedAircraftName; color: "#e1ebf0"; font.bold: true; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            TextField {
                                Layout.fillWidth: true
                                placeholderText: "Filter source files..."
                                color: "#e1ebf0"; placeholderTextColor: "#6d8391"
                                onTextChanged: sourceSearch = text
                                background: Rectangle { color: "#0c151d"; radius: 5; border.color: "#2c404c" }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                SectionLabel { text: "FILE INVENTORY" }
                                Item { Layout.fillWidth: true }
                                Text { text: appBridge.sourceFiles.length + " files"; color: "#6e8795"; font.pixelSize: 8 }
                            }
                            ListView {
                                id: sourceList
                                Layout.fillWidth: true; Layout.fillHeight: true
                                clip: true; spacing: 2
                                model: appBridge.sourceFiles.filter(function(f) {
                                    return f.path.toLowerCase().indexOf(sourceSearch.toLowerCase()) >= 0
                                })
                                delegate: Rectangle {
                                    width: sourceList.width; height: 38; radius: 4
                                    color: modelData.cockpit ? "#172b34" : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 7
                                        Rectangle { width: 5; height: 5; radius: 3; color: modelData.cockpit ? "#77b9a9" : "#627a88" }
                                        Text { text: modelData.path; color: "#b6c6cf"; font.pixelSize: 9; elide: Text.ElideMiddle; Layout.fillWidth: true }
                                        Text { text: modelData.type; color: "#718b99"; font.pixelSize: 8 }
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: appBridge.inspectSource(modelData.path) }
                                }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        color: "#0b131a"
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 14; spacing: 8
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 3
                                Text { text: appBridge.sourcePreviewName; color: "#dfe9ee"; font.pixelSize: 13; font.bold: true; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true }
                                Text { text: appBridge.sourceSummary; color: "#77909d"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            }
                            Rectangle { Layout.fillWidth: true; height: 1; color: "#263743" }
                            ScrollView {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                clip: true
                                TextArea {
                                    text: appBridge.sourcePreview
                                    readOnly: true
                                    selectByMouse: true
                                    wrapMode: TextEdit.NoWrap
                                    color: "#b9c9d2"
                                    selectionColor: "#315e67"
                                    selectedTextColor: "white"
                                    font.family: "monospace"
                                    font.pixelSize: 10
                                    background: Rectangle { color: "transparent" }
                                }
                            }
                        }
                    }
                }

                // 3 COCKPIT STUDIO
                ColumnLayout {
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 12
                        Column {
                            spacing: 2
                            Text { text: appBridge.projectName; color: "#dfe9ee"; font.bold: true; font.pixelSize: 12 }
                            Text { text: appBridge.selectedAircraftName + "  ·  " + appBridge.componentCount + " components"; color: "#718b99"; font.pixelSize: 9 }
                        }
                        Item { Layout.fillWidth: true }
                        ComboBox {
                            id: modelProfileSelector
                            Layout.preferredWidth: 310
                            visible: appBridge.modelProfiles.length > 0
                            model: appBridge.modelProfiles
                            textRole: "name"
                            valueRole: "id"
                            currentIndex: {
                                for (var i = 0; i < appBridge.modelProfiles.length; ++i) {
                                    if (appBridge.modelProfiles[i].id === appBridge.selectedModelProfileId)
                                        return i
                                }
                                return 0
                            }
                            onActivated: {
                                threeDMode = true
                                selectedCockpitModelIndex = -1
                                appBridge.import3DCockpit(currentValue)
                            }
                            background: Rectangle { color: "#14232d"; radius: 6; border.color: "#47766e" }
                            contentItem: Text {
                                leftPadding: 8
                                text: modelProfileSelector.displayText === "" ? "3D model profile" : modelProfileSelector.displayText
                                color: "#cad8df"; font.pixelSize: 9
                                verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                            }
                        }
                        PrimaryButton {
                            visible: appBridge.modelProfiles.length > 0
                            text: appBridge.panelLoading ? "Building 3D…" : "Load 3D"
                            enabled: appBridge.modelProfiles.length > 0 && !appBridge.panelLoading
                            accent: true
                            onClicked: {
                                threeDMode = true
                                selectedCockpitModelIndex = -1
                                appBridge.import3DCockpit(appBridge.selectedModelProfileId)
                            }
                        }
                        ComboBox {
                            id: panelSelector
                            visible: !threeDMode
                            Layout.preferredWidth: 330
                            model: appBridge.panelOptions
                            textRole: "label"
                            valueRole: "path"
                            enabled: appBridge.panelOptions.length > 0 && !appBridge.panelLoading
                            displayText: appBridge.panelOptions.length > 0 ? currentText : "No 2D panel definitions"
                            onActivated: {
                                threeDMode = false
                                appBridge.importPanel(currentValue)
                            }
                            background: Rectangle { color: "#14232d"; radius: 6; border.color: "#304653" }
                            contentItem: Text { leftPadding: 8; text: panelSelector.displayText; color: "#cad8df"; font.pixelSize: 9; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
                        }
                        PrimaryButton { visible: !threeDMode; text: appBridge.panelLoading ? "Rendering…" : "Import panel"; enabled: appBridge.panelOptions.length > 0 && !appBridge.panelLoading; accent: true; onClicked: { if (appBridge.panelOptions.length > 0) { threeDMode = false; appBridge.importPanel(appBridge.panelOptions[panelSelector.currentIndex].path) } } }
                        PrimaryButton {
                            text: "3D Inspect"
                            enabled: appBridge.cockpit3dSceneUrl !== ""
                            accent: threeDMode
                            onClicked: { threeDMode = true; selectedCockpitModelIndex = -1 }
                        }
                        PrimaryButton {
                            text: "2D Layout"
                            accent: !threeDMode
                            onClicked: threeDMode = false
                        }
                        ComboBox {
                            id: canvasModeSelector
                            Layout.preferredWidth: 112
                            visible: !threeDMode
                            model: ["Artwork", "Basic"]
                            currentIndex: artworkMode ? 0 : 1
                            onActivated: artworkMode = (currentIndex === 0)
                            background: Rectangle { color: "#14232d"; radius: 6; border.color: "#304653" }
                            contentItem: Text { text: "2D style: " + canvasModeSelector.displayText; color: "#cad8df"; font.pixelSize: 9; verticalAlignment: Text.AlignVCenter; leftPadding: 7 }
                        }
                        PrimaryButton { text: "Undo"; onClicked: appBridge.undo(); enabled: appBridge.canUndo }
                        PrimaryButton { text: "Redo"; onClicked: appBridge.redo(); enabled: appBridge.canRedo }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        Layout.bottomMargin: 8
                        implicitHeight: 42
                        radius: 6
                        color: "#14252d"
                        border.color: "#2b4d4d"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 11
                            anchors.rightMargin: 11
                            Text { text: "AUTO-IMPORT"; color: "#75b5a8"; font.pixelSize: 8; font.bold: true }
                            Text { text: appBridge.importSummary + "  ·  " + appBridge.renderSummary; color: "#a9bdc5"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            BusyIndicator { running: appBridge.panelLoading; visible: appBridge.panelLoading; implicitWidth: 22; implicitHeight: 22 }
                            Text { text: appBridge.panelLoading ? "RENDERING" : appBridge.cockpitSourceSummary; color: appBridge.panelLoading ? "#85c7b8" : "#718d98"; font.pixelSize: 8 }
                        }
                    }
                    Rectangle {
                        id: oemDisplayProfileRibbon
                        objectName: "oemDisplayProfileRibbon"
                        visible: !threeDMode
                        Layout.fillWidth: true
                        Layout.preferredHeight: 66
                        color: "#101c25"
                        border.color: "#2b414d"
                        radius: 7
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 10
                            ColumnLayout {
                                Layout.preferredWidth: 126
                                spacing: 3
                                SectionLabel { text: "OEM DISPLAY PROFILE" }
                                Text { text: "Sourced layout reference"; color: "#8299a5"; font.pixelSize: 7 }
                            }
                            ComboBox {
                                id: oemDisplayProfileSelector
                                objectName: "oemDisplayProfileSelector"
                                Layout.preferredWidth: 315
                                model: appBridge.displayStyleOptions
                                textRole: "name"
                                currentIndex: {
                                    var options = appBridge.displayStyleOptions
                                    for (var i = 0; i < options.length; ++i)
                                        if (options[i].id === appBridge.selectedDisplayStyle.id) return i
                                    return 0
                                }
                                onActivated: function(index) {
                                    if (index >= 0 && index < appBridge.displayStyleOptions.length)
                                        appBridge.selectDisplayStyle(appBridge.displayStyleOptions[index].id)
                                }
                                background: Rectangle { color: "#14232d"; radius: 6; border.color: "#304653" }
                                contentItem: Text {
                                    leftPadding: 8
                                    text: oemDisplayProfileSelector.displayText
                                    color: "#dce7ec"; font.pixelSize: 8
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                Text {
                                    text: appBridge.selectedDisplayStyle.display_count > 0
                                          ? appBridge.selectedDisplayStyle.display_count + " described display / module role(s)"
                                          : (appBridge.selectedDisplayStyle.display_count_note || "No fixed screen count published")
                                    color: "#c8d8df"; font.pixelSize: 8
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    maximumLineCount: 2; elide: Text.ElideRight
                                }
                                Text {
                                    text: appBridge.selectedDisplayStyle.fit
                                          ? appBridge.selectedDisplayStyle.fit.label : "Profile information unavailable"
                                    color: appBridge.selectedDisplayStyle.fit && appBridge.selectedDisplayStyle.fit.fits === false
                                          ? "#d5aa76" : "#7fb5a8"
                                    font.pixelSize: 7; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    maximumLineCount: 1; elide: Text.ElideRight
                                }
                            }
                            PrimaryButton {
                                objectName: "oemDisplayProfileApply"
                                text: appBridge.selectedDisplayStyle.display_count > 0
                                      ? "Place " + appBridge.selectedDisplayStyle.display_count + " reference(s)"
                                      : "No fixed layout"
                                enabled: appBridge.selectedDisplayStyle.display_count > 0
                                accent: true
                                onClicked: appBridge.addSelectedDisplayStyleToCanvas()
                            }
                            PrimaryButton {
                                objectName: "oemDisplayProfileStudy"
                                text: "Study"
                                visible: appBridge.selectedDisplayStyle.has_trainer_course
                                onClicked: {
                                    if (appBridge.selectOemTrainerCourseForDisplayStyle(appBridge.selectedDisplayStyle.id)) {
                                        oemTrainerReveal = false
                                        trainerMode = "oem"
                                        activePage = "Panel Trainer"
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 0

                        // Palette
                        Rectangle {
                            visible: !threeDMode
                            Layout.preferredWidth: 230; Layout.fillHeight: true
                            color: "#111c25"; border.color: "#23343f"
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 11; spacing: 8
                                SectionLabel { text: "COMPONENT PALETTE" }
                                Text { text: "Add to canvas"; color: "#d3e0e6"; font.pixelSize: 11; font.bold: true }
                                PrimaryButton { text: "+ Instrument"; Layout.fillWidth: true; onClicked: appBridge.addComponent("instrument") }
                                PrimaryButton { text: "+ Display"; Layout.fillWidth: true; onClicked: appBridge.addComponent("display") }
                                PrimaryButton { text: "+ Control"; Layout.fillWidth: true; onClicked: appBridge.addComponent("control") }
                                PrimaryButton { text: "+ Annunciator"; Layout.fillWidth: true; onClicked: appBridge.addComponent("annunciator") }
                                PrimaryButton { text: "+ Custom"; Layout.fillWidth: true; onClicked: appBridge.addComponent("custom") }
                                Rectangle { Layout.fillWidth: true; height: 1; color: "#263943" }
                                SectionLabel { text: "SELECTION" }
                                PrimaryButton { text: "Duplicate"; Layout.fillWidth: true; enabled: appBridge.selectedComponent.id !== undefined; onClicked: appBridge.duplicateSelectedComponent() }
                                PrimaryButton { text: "Delete"; Layout.fillWidth: true; enabled: appBridge.selectedComponent.id !== undefined; onClicked: appBridge.deleteSelectedComponent() }
                                Rectangle { Layout.fillWidth: true; height: 1; color: "#263943" }
                                SectionLabel { text: "ALL INDICATORS · DRAG ONTO PANEL" }
                                TextField {
                                    Layout.fillWidth: true
                                    placeholderText: "Search " + appBridge.catalogItems.length + " instruments"
                                    text: paletteSearch
                                    onTextChanged: paletteSearch = text
                                    font.pixelSize: 11
                                }
                                ListView {
                                    id: paletteInstrumentList
                                    objectName: "paletteInstrumentList"
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    clip: true; spacing: 3
                                    model: paletteItems
                                    Component.onCompleted: refreshPaletteItems()
                                    Connections {
                                        target: appBridge
                                        function onCatalogChanged() {
                                            if (appBridge.catalogItems.length !== paletteCatalogCount) refreshPaletteItems()
                                        }
                                    }
                                    delegate: Rectangle {
                                        width: paletteInstrumentList.width; height: 40; radius: 5
                                        color: paletteMouse.containsMouse ? "#1b3b42" : "#14232d"
                                        border.color: "#263b47"
                                        Component.onCompleted: appBridge.requestCatalogThumbnail(modelData.id)
                                        Row {
                                            anchors.fill: parent; anchors.margins: 4; spacing: 6
                                            Image {
                                                width: 32; height: 32
                                                source: paletteThumb(modelData.id)
                                                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
                                            }
                                            Text {
                                                width: parent.width - 40
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: modelData.name; elide: Text.ElideRight
                                                color: "#dce7e9"; font.pixelSize: 11
                                            }
                                        }
                                        MouseArea {
                                            id: paletteMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            onDoubleClicked: appBridge.addCatalogItem(modelData.id)
                                        }
                                        // The list's own flick must not take the pointer once an instrument is being dragged out.
                                        DragHandler {
                                            target: null
                                            grabPermissions: PointerHandler.CanTakeOverFromAnything
                                            function follow() {
                                                var p = paletteDragProxy.parent.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y)
                                                paletteDragProxy.x = p.x - paletteDragProxy.width / 2
                                                paletteDragProxy.y = p.y - paletteDragProxy.height / 2
                                            }
                                            onActiveChanged: {
                                                if (active) {
                                                    paletteDragProxy.itemId = modelData.id
                                                    paletteDragProxy.itemName = modelData.name
                                                    follow()
                                                    paletteDragProxy.dragging = true
                                                } else if (paletteDragProxy.dragging) {
                                                    paletteDragProxy.Drag.drop()
                                                    paletteDragProxy.dragging = false
                                                }
                                            }
                                            onCentroidChanged: if (active) follow()
                                        }
                                    }
                                }
                                Text { text: "Drag an instrument onto the panel, or double-click to add it."; color: "#8fb3aa"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                Text { text: "Components are project objects. They do not overwrite aircraft-native files."; color: "#71978e"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            }
                        }
                        Rectangle {
                            visible: threeDMode
                            Layout.preferredWidth: 220
                            Layout.fillHeight: true
                            color: "#111c25"
                            border.color: "#23343f"
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 7
                                SectionLabel { text: "MODEL OUTLINER" }
                                Text {
                                    text: appBridge.cockpit3dInventory.length + " FlightGear model references"
                                    color: "#91a9b4"; font.pixelSize: 9
                                }
                                Text { text: window.pickDebug; color: "#d0b078"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                Text {
                                    text: "Green = geometry included · grey = reference excluded from this cockpit view"
                                    color: "#718995"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                                ListView {
                                    id: cockpitModelList
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    spacing: 4
                                    model: appBridge.cockpit3dInventory
                                    delegate: Rectangle {
                                        width: cockpitModelList.width
                                        height: 54
                                        radius: 5
                                        color: selectedCockpitModelIndex === index ? "#1b3b42" : "#14232d"
                                        border.color: selectedCockpitModelIndex === index ? "#438b80" : "#263b47"
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 7
                                            spacing: 7
                                            Rectangle {
                                                width: 5; Layout.fillHeight: true; radius: 2
                                                color: modelData.meshIncluded ? "#62b59f" : "#63727a"
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 3
                                                Text {
                                                    text: modelData.name
                                                    color: "#dbe6eb"; font.pixelSize: 9; font.bold: true
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: modelData.conditionStatus === "inactive"
                                                          ? modelData.format.toUpperCase() + " · OPTION INACTIVE"
                                                          : (modelData.meshIncluded ? modelData.format.toUpperCase() + " · IN VIEW"
                                                                                   : modelData.format.toUpperCase() + " · REFERENCE ONLY")
                                                    color: modelData.conditionStatus === "inactive" ? "#87949a" :
                                                           (modelData.meshIncluded ? "#82baaa" : "#b39a72")
                                                    font.pixelSize: 7
                                                }
                                            }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onPressed: window.pickDebug = "Outliner mouse pressed · row " + index
                                            onClicked: {
                                                selectedCockpitModelIndex = index
                                                window.pickDebug = "Outliner selected " + modelData.id + " · " + modelData.name
                                            }
                                        }
                                    }
                                }
                                Text {
                                    text: "Select a model to edit its project-only 3D translation. Original FlightGear source files stay read-only."
                                    color: "#8199a2"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        // Canvas
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            color: "#0a1219"
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 11; spacing: 7
                                RowLayout {
                                    Layout.fillWidth: true
                                    SectionLabel { text: threeDMode ? "3D MODEL EDITOR · PROJECT OVERRIDES" : "2D PANEL LAYOUT · PIXEL SPACE" }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: threeDMode ? appBridge.cockpit3dMeshSummary :
                                              (appBridge.cockpit3dSceneUrl !== "" ? "Independent 2D layout · not attached to 3D surface" : "Drag components to position · select to inspect")
                                        color: "#647d8b"; font.pixelSize: 8
                                    }
                                }
                                Flickable {
                                    id: cockpitFlick
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    clip: true
                                    contentWidth: Math.max(width, appBridge.panelWidth)
                                    contentHeight: Math.max(height, appBridge.panelHeight)
                                    boundsBehavior: Flickable.StopAtBounds
                                    Rectangle {
                                        width: cockpitFlick.contentWidth; height: cockpitFlick.contentHeight
                                        color: "#101c26"; radius: 6; border.color: "#2a3c47"
                                        Image {
                                            anchors.fill: parent
                                            source: appBridge.panelBackgroundUrl
                                            fillMode: Image.Stretch
                                            smooth: true
                                            visible: !threeDMode && status === Image.Ready
                                        }
                                        Grid {
                                            anchors.fill: parent
                                            visible: !threeDMode && (!artworkMode || appBridge.panelBackgroundUrl === "")
                                            columns: Math.floor(parent.width / 24)
                                            Repeater {
                                                model: Math.floor(parent.width / 24) * Math.floor(parent.height / 24)
                                                delegate: Rectangle { width: 1; height: 1; color: "#30424c"; opacity: 0.65 }
                                            }
                                        }
                                        View3D {
                                            id: actual3DCockpitViewport
                                            anchors.fill: parent
                                            function resetCockpitCamera() {
                                                var frame = appBridge.cockpit3dCameraFrame
                                                var eye = frame && frame.position ? frame.position : [-2.8, 0.8, 0.0]
                                                var target = frame && frame.target ? frame.target : [-0.7, 0.1, 0.0]
                                                cockpitCamera.position = Qt.vector3d(Number(eye[0]), Number(eye[1]), Number(eye[2]))
                                                cockpitCamera.lookAt(Qt.vector3d(Number(target[0]), Number(target[1]), Number(target[2])))
                                                cockpitCamera.fieldOfView = frame && frame.fieldOfView ? Number(frame.fieldOfView) : 65
                                            }
                                            Shortcut {
                                                sequence: "Ctrl+0"
                                                onActivated: actual3DCockpitViewport.resetCockpitCamera()
                                            }
                                            visible: threeDMode && appBridge.cockpit3dSceneUrl !== ""
                                            camera: cockpitCamera
                                            environment: SceneEnvironment {
                                                backgroundMode: SceneEnvironment.Color
                                                clearColor: "#25313b"
                                                antialiasingMode: SceneEnvironment.MSAA
                                                antialiasingQuality: SceneEnvironment.Medium
                                            }
                                            Node {
                                                id: cockpitSceneRoot
                                                // Balsam already converts AC3D coordinates to Qt Quick 3D's Y-up space.
                                                // An additional -90 degree rotation turns the cockpit on its side.
                                                Loader3D {
                                                    id: cockpitSceneLoader
                                                    objectName: "cockpitSceneLoader"
                                                    // Instantiate the 3D scene off the UI thread and across frames.
                                                    asynchronous: true
                                                    visible: status === Loader3D.Ready
                                                    source: appBridge.cockpit3dSceneUrl
                                                    onStatusChanged: {
                                                        if (status === Loader3D.Ready && item) {
                                                            item.transformOverrides = appBridge.cockpit3dTransformOverrides
                                                            actual3DCockpitViewport.resetCockpitCamera()
                                                        }
                                                    }
                                                    Connections {
                                                        target: appBridge
                                                        function onCockpit3dChanged() {
                                                            if (cockpitSceneLoader.item)
                                                                cockpitSceneLoader.item.transformOverrides = appBridge.cockpit3dTransformOverrides
                                                        }
                                                    }
                                                }
                                            }
                                            // Cockpit look-around camera: hold the pilot's eye point and
                                            // rotate the view direction in place. This prevents orbiting
                                            // through the panel, seats, or cabin shell.
                                            PerspectiveCamera {
                                                id: cockpitCamera
                                                position: Qt.vector3d(-0.85, 0.60, -0.24)
                                                clipNear: 0.01
                                                clipFar: 20
                                                fieldOfView: 70
                                                Component.onCompleted: actual3DCockpitViewport.resetCockpitCamera()
                                            }
                                            // Explicit viewport input. MouseArea is deliberately used
                                            // instead of the generic DragHandler so the canvas owns
                                            // pointer capture consistently on X11/KDE.
                                            MouseArea {
                                                id: cockpitLookArea
                                                anchors.fill: parent
                                                z: 2
                                                acceptedButtons: Qt.LeftButton
                                                hoverEnabled: true
                                                property real lastX: 0
                                                property real lastY: 0
                                                onPressed: function(mouse) {
                                                    lastX = mouse.x
                                                    lastY = mouse.y
                                                    window.cockpitDragMoved = false
                                                    if (window.cockpitMoveMode && window.selectedCockpitModel &&
                                                        window.selectedCockpitModel.meshIncluded) {
                                                        var dragPoint = mapToItem(actual3DCockpitViewport, mouse.x, mouse.y)
                                                        var axisProjection = window.cockpitGizmoGeometry(window.cockpitMoveAxis)
                                                        window.cockpitDragStartX = dragPoint.x
                                                        window.cockpitDragStartY = dragPoint.y
                                                        var projectedLength = Math.max(24, axisProjection.length)
                                                        window.cockpitDragAxisScreenX = axisProjection.dx / Math.max(1, axisProjection.length)
                                                        window.cockpitDragAxisScreenY = axisProjection.dy / Math.max(1, axisProjection.length)
                                                        window.cockpitDragMetresPerPixel = 0.45 / projectedLength
                                                        window.cockpitDragStartDelta = window.selectedCockpitTranslationDelta().slice(0)
                                                        appBridge.beginCockpitModelDrag(window.selectedCockpitModel.id)
                                                        window.cockpitDragActive = true
                                                        window.pickDebug = "Moving " + window.selectedCockpitModel.name +
                                                            " along FlightGear " + window.cockpitMoveAxis + " axis"
                                                    } else {
                                                        window.pickDebug = "Viewport mouse pressed · " + Math.round(mouse.x) + "," + Math.round(mouse.y)
                                                    }
                                                }
                                                onClicked: function(mouse) {
                                                    if (window.cockpitDragMoved) return
                                                    var hit = actual3DCockpitViewport.pick(mouse.x, mouse.y)
                                                    if (!hit) { window.pickDebug = "Viewport pick: no result"; return }
                                                    if (!hit.objectHit) { window.pickDebug = "Viewport pick: no object hit"; return }
                                                    window.pickDebug = "Picked " + String(hit.objectHit.objectName)
                                                    var objectName = String(hit.objectHit.objectName)
                                                    var match = objectName.match(/^PS_(model-\d+|root-shell)_(part-\d+)__/)
                                                    if (!match || match[1] === "root-shell") return
                                                    selectedCockpitPartObjectName = objectName
                                                    for (var i = 0; i < appBridge.cockpit3dInventory.length; ++i) {
                                                        if (appBridge.cockpit3dInventory[i].id === match[1]) {
                                                            selectedCockpitModelIndex = i
                                                            cockpitModelList.positionViewAtIndex(i, ListView.Contain)
                                                            return
                                                        }
                                                    }
                                                }
                                                onPositionChanged: function(mouse) {
                                                    if (!pressed) return
                                                    if (window.cockpitMoveMode && window.selectedCockpitModel &&
                                                        window.selectedCockpitModel.meshIncluded) {
                                                        var point = mapToItem(actual3DCockpitViewport, mouse.x, mouse.y)
                                                        var px = point.x - window.cockpitDragStartX
                                                        var py = point.y - window.cockpitDragStartY
                                                        var amount = px * window.cockpitDragAxisScreenX +
                                                                     py * window.cockpitDragAxisScreenY
                                                        amount *= window.cockpitDragMetresPerPixel
                                                        amount = Math.round(amount / window.cockpitMoveSnap) * window.cockpitMoveSnap
                                                        var delta = window.cockpitDragStartDelta.slice(0)
                                                        var axisIndex = window.cockpitMoveAxis === "X" ? 0 :
                                                                        (window.cockpitMoveAxis === "Y" ? 1 : 2)
                                                        delta[axisIndex] = Math.max(-5, Math.min(5, delta[axisIndex] + amount))
                                                        window.cockpitDragMoved = Math.abs(px) + Math.abs(py) > 2
                                                        appBridge.previewCockpitModelTranslation(
                                                            window.selectedCockpitModel.id, delta[0], delta[1], delta[2])
                                                        return
                                                    }
                                                    var dx = mouse.x - lastX
                                                    var dy = mouse.y - lastY
                                                    var current = cockpitCamera.eulerRotation
                                                    var pitch = Math.max(-78, Math.min(78, current.x + dy * 0.075))
                                                    var yaw = current.y - dx * 0.075
                                                    cockpitCamera.eulerRotation = Qt.vector3d(pitch, yaw, current.z)
                                                    lastX = mouse.x
                                                    lastY = mouse.y
                                                }
                                                onReleased: {
                                                    if (window.cockpitDragActive) {
                                                        appBridge.finishCockpitModelDrag()
                                                        window.cockpitDragActive = false
                                                        window.syncCockpitTranslationFields()
                                                    }
                                                }
                                                onCanceled: {
                                                    if (window.cockpitDragActive) appBridge.cancelCockpitModelDrag()
                                                    window.cockpitDragActive = false
                                                }
                                                onWheel: function(wheel) {
                                                    var nextFov = cockpitCamera.fieldOfView - wheel.angleDelta.y * 0.025
                                                    cockpitCamera.fieldOfView = Math.max(32, Math.min(70, nextFov))
                                                    wheel.accepted = true
                                                }
                                                onDoubleClicked: actual3DCockpitViewport.resetCockpitCamera()
                                            }
                                            DirectionalLight {
                                                eulerRotation: Qt.vector3d(-35, -25, 0)
                                                brightness: 2.4
                                                castsShadow: false
                                            }
                                            DirectionalLight {
                                                eulerRotation: Qt.vector3d(25, 130, 0)
                                                brightness: 1.1
                                                castsShadow: false
                                            }
                                            Rectangle {
                                                z: 3
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.margins: 10
                                                radius: 5
                                                color: "#101820cc"
                                                border.color: "#536b78"
                                                width: lookHint.implicitWidth + 18
                                                height: lookHint.implicitHeight + 12
                                                Text {
                                                    id: lookHint
                                                    anchors.centerIn: parent
                                                    text: "DRAG · LOOK AROUND     WHEEL · ZOOM"
                                                    color: "#c3d4dc"
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                }
                                            }
                                            Button {
                                                z: 4
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: 10
                                                text: "Reset view"
                                                onClicked: actual3DCockpitViewport.resetCockpitCamera()
                                            }
                                        }
                                            Item {
                                                id: cockpitGizmoOverlay
                                                anchors.fill: parent
                                                z: 5
                                                visible: window.cockpitMoveMode && window.selectedCockpitModel &&
                                                         window.selectedCockpitModel.meshIncluded
                                                Repeater {
                                                    model: ["X", "Y", "Z"]
                                                    delegate: Item {
                                                        id: gizmoAxis
                                                        property var projection: window.cockpitGizmoGeometry(modelData)
                                                        property color axisColor: modelData === "X" ? "#ef6464" :
                                                                                  (modelData === "Y" ? "#63c995" : "#65a8f2")
                                                        x: projection.x
                                                        y: projection.y - 13
                                                        width: Math.max(24, projection.length)
                                                        height: 26
                                                        rotation: projection.angle
                                                        transformOrigin: Item.Left
                                                        Rectangle {
                                                            x: 0; y: 11; width: parent.width; height: 4
                                                            radius: 2; color: gizmoAxis.axisColor
                                                            opacity: 0.92
                                                        }
                                                        Rectangle {
                                                            x: parent.width - 8; y: 6; width: 14; height: 14
                                                            radius: 7; color: gizmoAxis.axisColor
                                                            border.color: "#f4f7fa"; border.width: 1
                                                        }
                                                        Text {
                                                            x: 4; y: -5
                                                            text: modelData
                                                            color: gizmoAxis.axisColor
                                                            font.pixelSize: 10; font.bold: true
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            acceptedButtons: Qt.LeftButton
                                                            cursorShape: Qt.SizeAllCursor
                                                            onPressed: function(mouse) {
                                                                window.cockpitMoveAxis = modelData
                                                                var point = mapToItem(actual3DCockpitViewport, mouse.x, mouse.y)
                                                                window.cockpitDragStartX = point.x
                                                                window.cockpitDragStartY = point.y
                                                                var length = Math.max(24, gizmoAxis.projection.length)
                                                                window.cockpitDragAxisScreenX =
                                                                    gizmoAxis.projection.dx / Math.max(1, gizmoAxis.projection.length)
                                                                window.cockpitDragAxisScreenY =
                                                                    gizmoAxis.projection.dy / Math.max(1, gizmoAxis.projection.length)
                                                                window.cockpitDragMetresPerPixel = 0.45 / length
                                                                window.cockpitDragStartDelta = window.selectedCockpitTranslationDelta().slice(0)
                                                                window.cockpitDragMoved = false
                                                                appBridge.beginCockpitModelDrag(window.selectedCockpitModel.id)
                                                                window.cockpitDragActive = true
                                                            }
                                                            onPositionChanged: function(mouse) {
                                                                if (!pressed || !window.cockpitDragActive) return
                                                                var point = mapToItem(actual3DCockpitViewport, mouse.x, mouse.y)
                                                                var dx = point.x - window.cockpitDragStartX
                                                                var dy = point.y - window.cockpitDragStartY
                                                                var amount = (dx * window.cockpitDragAxisScreenX +
                                                                              dy * window.cockpitDragAxisScreenY) *
                                                                             window.cockpitDragMetresPerPixel
                                                                amount = Math.round(amount / window.cockpitMoveSnap) * window.cockpitMoveSnap
                                                                var delta = window.cockpitDragStartDelta.slice(0)
                                                                var axisIndex = modelData === "X" ? 0 : (modelData === "Y" ? 1 : 2)
                                                                delta[axisIndex] = Math.max(-5, Math.min(5, delta[axisIndex] + amount))
                                                                window.cockpitDragMoved = Math.abs(dx) + Math.abs(dy) > 2
                                                                appBridge.previewCockpitModelTranslation(
                                                                    window.selectedCockpitModel.id, delta[0], delta[1], delta[2])
                                                            }
                                                            onReleased: {
                                                                if (window.cockpitDragActive) appBridge.finishCockpitModelDrag()
                                                                window.cockpitDragActive = false
                                                                window.syncCockpitTranslationFields()
                                                            }
                                                            onCanceled: {
                                                                if (window.cockpitDragActive) appBridge.cancelCockpitModelDrag()
                                                                window.cockpitDragActive = false
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        Rectangle {
                                            anchors.fill: parent
                                            z: 100
                                            visible: threeDMode && appBridge.cockpit3dSceneUrl !== "" && cockpitSceneLoader.status !== Loader3D.Ready
                                            color: "#101c26"
                                            opacity: 0.94
                                            Text {
                                                anchors.centerIn: parent
                                                text: cockpitSceneLoader.status === Loader3D.Error ? "Cockpit scene failed to load" : "Loading cockpit scene…"
                                                color: "#b7c7cf"
                                                font.pixelSize: 14
                                            }
                                        }
                                        Repeater {
                                            visible: !threeDMode
                                            model: appBridge.components
                                            delegate: Rectangle {
                                                x: modelData.x; y: modelData.y
                                                width: modelData.width; height: modelData.height
                                                radius: 8
                                                color: artworkMode && (modelData.vectorPreviewImage !== "" || modelData.previewImage !== "") ? "transparent" :
                                                       (appBridge.selectedComponent.id === modelData.id ? "#1c4145" : "#1a2a35")
                                                border.width: appBridge.selectedComponent.id === modelData.id ? 2 : 1
                                                border.color: appBridge.selectedComponent.id === modelData.id ? "#61b8aa" : "#46616c"
                                                clip: true
                                                transform: Rotation {
                                                    origin.x: parent.width / 2
                                                    origin.y: parent.height / 2
                                                    angle: Number(modelData.rotation || 0)
                                                }
                                                Image {
                                                    id: actualInstrumentArtwork
                                                    anchors.fill: parent
                                                    anchors.margins: 2
                                                    source: modelData.vectorPreviewImage !== "" ? modelData.vectorPreviewImage : modelData.previewImage
                                                    fillMode: Image.PreserveAspectFit
                                                    smooth: true
                                                    visible: status === Image.Ready
                                                }
                                                Column {
                                                    visible: !actualInstrumentArtwork.visible
                                                    anchors.centerIn: parent
                                                    spacing: 5
                                                    Rectangle {
                                                        width: 42; height: 42; radius: modelData.kind === "control" ? 7 : 21
                                                        color: "#0c171f"; border.color: "#669d99"
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: modelData.kind === "display" ? "▥" :
                                                                  modelData.kind === "control" ? "⌑" :
                                                                  modelData.kind === "annunciator" ? "!" : "◉"
                                                            color: "#9bd1c8"; font.pixelSize: 21
                                                        }
                                                    }
                                                    Text { text: modelData.name; color: "#e1ebef"; font.pixelSize: 9; font.bold: true; anchors.horizontalCenter: parent.horizontalCenter }
                                                    Text { text: modelData.family; color: "#829ba7"; font.pixelSize: 8; anchors.horizontalCenter: parent.horizontalCenter }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    drag.target: parent
                                                    drag.minimumX: 0; drag.minimumY: 0
                                                    onPressed: appBridge.selectComponent(modelData.id)
                                                    onReleased: appBridge.moveComponent(modelData.id, parent.x, parent.y)
                                                }
                                            }
                                        }
                                        DropArea {
                                            objectName: "panelDropArea"
                                            anchors.fill: parent
                                            visible: !threeDMode
                                            keys: ["panel-studio/catalog-instrument"]
                                            onDropped: function(drop) {
                                                appBridge.addCatalogItemAt(drop.source.itemId, drop.x, drop.y)
                                                drop.accept()
                                            }
                                            Rectangle {
                                                anchors.fill: parent; radius: 6; color: "#1561b8aa"
                                                border.width: 2; border.color: "#61b8aa"
                                                visible: parent.containsDrag
                                            }
                                        }
                                        Column {
                                            anchors.centerIn: parent
                                            visible: !threeDMode && appBridge.components.length === 0
                                            spacing: 7
                                            Text { text: "EMPTY COCKPIT CANVAS"; color: "#8199a6"; font.pixelSize: 15; font.bold: true; anchors.horizontalCenter: parent.horizontalCenter }
                                            Text { text: "Drag instruments from the palette onto the panel. Importing an aircraft does not invent instruments."; color: "#607986"; font.pixelSize: 10; anchors.horizontalCenter: parent.horizontalCenter }
                                        }
                                    }
                                }
                            }
                        }

                        // Inspector
                        Rectangle {
                            visible: !threeDMode
                            Layout.preferredWidth: 278; Layout.fillHeight: true
                            color: "#111c25"; border.color: "#23343f"
                            Flickable {
                                anchors.fill: parent; anchors.margins: 12
                                clip: true
                                contentWidth: width
                                contentHeight: inspectorColumn.implicitHeight + 8
                                ColumnLayout {
                                    id: inspectorColumn
                                    width: parent.width
                                    spacing: 8
                                    SectionLabel { text: "COMPONENT INSPECTOR" }
                                    Text {
                                        text: appBridge.selectedComponent.id !== undefined ? "Selected component" : "Nothing selected"
                                        color: "#d7e3e9"; font.pixelSize: 12; font.bold: true
                                    }
                                    Text {
                                        text: appBridge.selectedComponent.id !== undefined ?
                                              "Edit values and press Enter or leave the field to apply." :
                                              "Select a component on the canvas to edit its properties."
                                        color: "#7e95a2"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "IDENTITY" }
                                    Text { text: "Name"; color: "#8196a2"; font.pixelSize: 9 }
                                    TextField {
                                        id: componentName
                                        Layout.fillWidth: true
                                        enabled: appBridge.selectedComponent.id !== undefined
                                        text: appBridge.selectedComponent.name || ""
                                        color: "#e0eaf0"; font.pixelSize: 10
                                        background: Rectangle { color: "#0b151d"; radius: 5; border.color: "#2a404c" }
                                        onEditingFinished: appBridge.updateSelectedComponent("name", text)
                                    }
                                    Text { text: "Family"; color: "#8196a2"; font.pixelSize: 9 }
                                    TextField {
                                        id: componentFamily
                                        Layout.fillWidth: true; enabled: appBridge.selectedComponent.id !== undefined
                                        text: appBridge.selectedComponent.family || ""
                                        color: "#e0eaf0"; font.pixelSize: 10
                                        background: Rectangle { color: "#0b151d"; radius: 5; border.color: "#2a404c" }
                                        onEditingFinished: appBridge.updateSelectedComponent("family", text)
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "GEOMETRY  ·  PIXELS" }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 2
                                        columnSpacing: 8
                                        rowSpacing: 6

                                        Text { text: "X"; color: "#8196a2"; font.pixelSize: 9 }
                                        TextField {
                                            id: compX
                                            Layout.fillWidth: true
                                            enabled: appBridge.selectedComponent.id !== undefined
                                            text: appBridge.selectedComponent.x !== undefined ? String(appBridge.selectedComponent.x) : ""
                                            color: "#e0eaf0"
                                            font.pixelSize: 9
                                            validator: DoubleValidator { bottom: 0; top: 10000 }
                                            background: Rectangle {
                                                color: "#0b151d"
                                                radius: 5
                                                border.color: "#2a404c"
                                            }
                                            onEditingFinished: appBridge.updateSelectedComponent("x", text)
                                        }

                                        Text { text: "Y"; color: "#8196a2"; font.pixelSize: 9 }
                                        TextField {
                                            id: compY
                                            Layout.fillWidth: true
                                            enabled: appBridge.selectedComponent.id !== undefined
                                            text: appBridge.selectedComponent.y !== undefined ? String(appBridge.selectedComponent.y) : ""
                                            color: "#e0eaf0"
                                            font.pixelSize: 9
                                            validator: DoubleValidator { bottom: 0; top: 10000 }
                                            background: Rectangle {
                                                color: "#0b151d"
                                                radius: 5
                                                border.color: "#2a404c"
                                            }
                                            onEditingFinished: appBridge.updateSelectedComponent("y", text)
                                        }

                                        Text { text: "Width"; color: "#8196a2"; font.pixelSize: 9 }
                                        TextField {
                                            id: compW
                                            Layout.fillWidth: true
                                            enabled: appBridge.selectedComponent.id !== undefined
                                            text: appBridge.selectedComponent.width !== undefined ? String(appBridge.selectedComponent.width) : ""
                                            color: "#e0eaf0"
                                            font.pixelSize: 9
                                            validator: DoubleValidator { bottom: 24; top: 1200 }
                                            background: Rectangle {
                                                color: "#0b151d"
                                                radius: 5
                                                border.color: "#2a404c"
                                            }
                                            onEditingFinished: appBridge.updateSelectedComponent("width", text)
                                        }

                                        Text { text: "Height"; color: "#8196a2"; font.pixelSize: 9 }
                                        TextField {
                                            id: compH
                                            Layout.fillWidth: true
                                            enabled: appBridge.selectedComponent.id !== undefined
                                            text: appBridge.selectedComponent.height !== undefined ? String(appBridge.selectedComponent.height) : ""
                                            color: "#e0eaf0"
                                            font.pixelSize: 9
                                            validator: DoubleValidator { bottom: 24; top: 1200 }
                                            background: Rectangle {
                                                color: "#0b151d"
                                                radius: 5
                                                border.color: "#2a404c"
                                            }
                                            onEditingFinished: appBridge.updateSelectedComponent("height", text)
                                        }

                                        Text { text: "Rotation °"; color: "#8196a2"; font.pixelSize: 9 }
                                        TextField {
                                            id: compRotation
                                            Layout.fillWidth: true
                                            enabled: appBridge.selectedComponent.id !== undefined
                                            text: appBridge.selectedComponent.rotation !== undefined ? String(appBridge.selectedComponent.rotation) : "0"
                                            color: "#e0eaf0"; font.pixelSize: 9
                                            validator: DoubleValidator { bottom: -180; top: 180 }
                                            background: Rectangle { color: "#0b151d"; radius: 5; border.color: "#2a404c" }
                                            onEditingFinished: appBridge.updateSelectedComponent("rotation", text)
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "DATA INTERFACE" }
                                    Text { text: "Unit"; color: "#8196a2"; font.pixelSize: 9 }
                                    TextField {
                                        id: compUnit
                                        Layout.fillWidth: true
                                        enabled: appBridge.selectedComponent.id !== undefined
                                        text: appBridge.selectedComponent.unit || ""
                                        color: "#e0eaf0"
                                        font.pixelSize: 9
                                        background: Rectangle {
                                            color: "#0b151d"
                                            radius: 5
                                            border.color: "#2a404c"
                                        }
                                        onEditingFinished: appBridge.updateSelectedComponent("unit", text)
                                    }
                                    Text { text: "FlightGear property path"; color: "#8196a2"; font.pixelSize: 9 }
                                    TextField {
                                        id: compProp
                                        Layout.fillWidth: true
                                        enabled: appBridge.selectedComponent.id !== undefined
                                        text: appBridge.selectedComponent.propertyPath || ""
                                        color: "#e0eaf0"
                                        font.pixelSize: 9
                                        placeholderText: "/instrumentation/..."
                                        background: Rectangle {
                                            color: "#0b151d"
                                            radius: 5
                                            border.color: "#2a404c"
                                        }
                                        onEditingFinished: appBridge.updateSelectedComponent("propertyPath", text)
                                    }
                                    Text { text: "Native source reference"; color: "#8196a2"; font.pixelSize: 9 }
                                    TextField {
                                        id: compSource
                                        Layout.fillWidth: true
                                        enabled: appBridge.selectedComponent.id !== undefined
                                        text: appBridge.selectedComponent.sourceFile || ""
                                        color: "#e0eaf0"
                                        font.pixelSize: 9
                                        background: Rectangle {
                                            color: "#0b151d"
                                            radius: 5
                                            border.color: "#2a404c"
                                        }
                                        onEditingFinished: appBridge.updateSelectedComponent("sourceFile", text)
                                    }
                                    Text { text: "Description"; color: "#8196a2"; font.pixelSize: 9 }
                                    TextArea {
                                        id: compDesc
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 65
                                        enabled: appBridge.selectedComponent.id !== undefined
                                        text: appBridge.selectedComponent.description || ""
                                        color: "#e0eaf0"
                                        font.pixelSize: 9
                                        wrapMode: TextEdit.Wrap
                                        background: Rectangle {
                                            color: "#0b151d"
                                            radius: 5
                                            border.color: "#2a404c"
                                        }
                                        onActiveFocusChanged: {
                                            if (!activeFocus)
                                                appBridge.updateSelectedComponent("description", text)
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "FLIGHT ASSET FOUNDRY" }
                                    Text {
                                        text: appBridge.selectedComponent.vectorPathCount > 0
                                              ? "Editable vector master · " + appBridge.selectedComponent.vectorPathCount + " paths"
                                              : "Create an editable SVG master from this instrument's XML artwork."
                                        color: "#83b9ad"; font.pixelSize: 9
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    PrimaryButton {
                                        Layout.fillWidth: true
                                        text: "Create vector master"
                                        accent: true
                                        enabled: appBridge.foundryAvailable &&
                                                 appBridge.selectedComponent.definitionFile !== undefined &&
                                                 appBridge.selectedComponent.definitionFile !== ""
                                        onClicked: appBridge.vectorizeSelectedInstrument()
                                    }
                                    Text {
                                        text: appBridge.vectorizationStatus
                                        color: "#8298a5"; font.pixelSize: 8
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    PrimaryButton {
                                        Layout.fillWidth: true
                                        text: "Open Flight Asset Foundry"
                                        onClicked: appBridge.launchAssetFoundry()
                                    }
                                }
                            }
                        }
                        Rectangle {
                            visible: threeDMode
                            Layout.preferredWidth: 278
                            Layout.fillHeight: true
                            color: "#111c25"
                            border.color: "#23343f"
                            Flickable {
                                anchors.fill: parent
                                anchors.margins: 12
                                clip: true
                                contentWidth: width
                                contentHeight: modelInspectorColumn.implicitHeight + 10
                                ColumnLayout {
                                    id: modelInspectorColumn
                                    width: parent.width
                                    spacing: 8
                                    SectionLabel { text: "3D MODEL REFERENCE" }
                                    Text {
                                        text: selectedCockpitModel ? selectedCockpitModel.name : "No model reference selected"
                                        color: "#d7e3e9"; font.pixelSize: 12; font.bold: true
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Text {
                                        text: selectedCockpitModel
                                              ? selectedCockpitModel.reference
                                              : "Select a part in the model outliner to inspect its source reference."
                                        color: "#8198a3"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "SOURCE TRANSFORM · METRES" }
                                    Text {
                                        text: selectedCockpitModel
                                              ? "Position  X " + Number(selectedCockpitModel.position.x).toFixed(3) +
                                                "   Y " + Number(selectedCockpitModel.position.y).toFixed(3) +
                                                "   Z " + Number(selectedCockpitModel.position.z).toFixed(3)
                                              : "—"
                                        color: "#d0dce2"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: selectedCockpitModel
                                              ? "Geometry pivot  X " + Number((selectedCockpitModel.pivotPositionFg || [selectedCockpitModel.position.x, selectedCockpitModel.position.y, selectedCockpitModel.position.z])[0]).toFixed(3) +
                                                "   Y " + Number((selectedCockpitModel.pivotPositionFg || [selectedCockpitModel.position.x, selectedCockpitModel.position.y, selectedCockpitModel.position.z])[1]).toFixed(3) +
                                                "   Z " + Number((selectedCockpitModel.pivotPositionFg || [selectedCockpitModel.position.x, selectedCockpitModel.position.y, selectedCockpitModel.position.z])[2]).toFixed(3)
                                              : "—"
                                        color: "#82baaa"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: selectedCockpitModel
                                              ? "Rotation  R " + Number(selectedCockpitModel.rotation.roll).toFixed(1) +
                                                "°   P " + Number(selectedCockpitModel.rotation.pitch).toFixed(1) +
                                                "°   H " + Number(selectedCockpitModel.rotation.heading).toFixed(1) + "°"
                                              : "—"
                                        color: "#d0dce2"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: selectedCockpitModel
                                              ? "Scale  " + selectedCockpitModel.scale.map(function(v) { return Number(v).toFixed(3) }).join(" × ")
                                              : "—"
                                        color: "#d0dce2"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "GEOMETRY STATUS" }
                                    Text {
                                        text: selectedCockpitModel
                                              ? (selectedCockpitModel.meshIncluded ? "Included in cockpit viewport" :
                                                 "Reference only · " + selectedCockpitModel.meshExclusionReason)
                                              : "—"
                                        color: selectedCockpitModel && selectedCockpitModel.meshIncluded ? "#82baaa" : "#9ba6aa"
                                        font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Text {
                                        text: selectedCockpitModel ? selectedCockpitModel.condition : ""
                                        color: "#8198a3"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "DIRECT VIEWPORT MOVE" }
                                    Text {
                                        text: "Enable move mode, choose an axis, then drag in the 3D viewport. Camera look is suspended while moving."
                                        color: "#8198a3"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    PrimaryButton {
                                        Layout.fillWidth: true
                                        text: cockpitMoveMode ? "MOVE MODE · ON" : "ENABLE VIEWPORT MOVE"
                                        accent: cockpitMoveMode
                                        enabled: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                        onClicked: cockpitMoveMode = !cockpitMoveMode
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Repeater {
                                            model: ["X", "Y", "Z"]
                                            delegate: PrimaryButton {
                                                Layout.fillWidth: true
                                                text: modelData
                                                accent: cockpitMoveAxis === modelData
                                                onClicked: cockpitMoveAxis = modelData
                                            }
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "SNAP"; color: "#8da4af"; font.pixelSize: 8 }
                                        Repeater {
                                            model: [{label: "1 cm", value: 0.01}, {label: "5 cm", value: 0.05}, {label: "10 cm", value: 0.10}]
                                            delegate: PrimaryButton {
                                                Layout.fillWidth: true
                                                text: modelData.label
                                                accent: Math.abs(window.cockpitMoveSnap - modelData.value) < 0.0001
                                                onClicked: window.cockpitMoveSnap = modelData.value
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#2b3d48" }
                                    SectionLabel { text: "PROJECT 3D TRANSFORM · METRES / DEGREES" }
                                    Text {
                                        text: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                              ? "Move the selected 3D assembly relative to its original FlightGear position."
                                              : "Select a mesh-owning model reference to edit its 3D position."
                                        color: "#8198a3"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Text { text: "X"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField {
                                            id: modelOffsetX
                                            Layout.fillWidth: true
                                            enabled: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                            text: "0.000"
                                            selectByMouse: true
                                            font.pixelSize: 9
                                            inputMethodHints: Qt.ImhFormattedNumbersOnly
                                        }
                                        Text { text: "Y"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField {
                                            id: modelOffsetY
                                            Layout.fillWidth: true
                                            enabled: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                            text: "0.000"
                                            selectByMouse: true
                                            font.pixelSize: 9
                                            inputMethodHints: Qt.ImhFormattedNumbersOnly
                                        }
                                        Text { text: "Z"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField {
                                            id: modelOffsetZ
                                            Layout.fillWidth: true
                                            enabled: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                            text: "0.000"
                                            selectByMouse: true
                                            font.pixelSize: 9
                                            inputMethodHints: Qt.ImhFormattedNumbersOnly
                                        }
                                    }
                                    Text { text: "ROTATION · SCENE DEGREES"; color: "#8da4af"; font.pixelSize: 8 }
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        Text { text: "X"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField { id: modelRotX; Layout.fillWidth: true; text: "0.0"; selectByMouse: true; font.pixelSize: 9; validator: DoubleValidator { bottom: -360; top: 360 } }
                                        Text { text: "Y"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField { id: modelRotY; Layout.fillWidth: true; text: "0.0"; selectByMouse: true; font.pixelSize: 9; validator: DoubleValidator { bottom: -360; top: 360 } }
                                        Text { text: "Z"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField { id: modelRotZ; Layout.fillWidth: true; text: "0.0"; selectByMouse: true; font.pixelSize: 9; validator: DoubleValidator { bottom: -360; top: 360 } }
                                    }
                                    Text { text: "SCALE · NON-UNIFORM"; color: "#8da4af"; font.pixelSize: 8 }
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        Text { text: "X"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField { id: modelScaleX; Layout.fillWidth: true; text: "1.000"; selectByMouse: true; font.pixelSize: 9; validator: DoubleValidator { bottom: 0.05; top: 20 } }
                                        Text { text: "Y"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField { id: modelScaleY; Layout.fillWidth: true; text: "1.000"; selectByMouse: true; font.pixelSize: 9; validator: DoubleValidator { bottom: 0.05; top: 20 } }
                                        Text { text: "Z"; color: "#8da4af"; font.pixelSize: 9 }
                                        TextField { id: modelScaleZ; Layout.fillWidth: true; text: "1.000"; selectByMouse: true; font.pixelSize: 9; validator: DoubleValidator { bottom: 0.05; top: 20 } }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        PrimaryButton {
                                            Layout.fillWidth: true
                                            text: "Apply 3D transform"
                                            accent: true
                                            enabled: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                            onClicked: {
                                                var values = [modelOffsetX, modelOffsetY, modelOffsetZ, modelRotX, modelRotY, modelRotZ, modelScaleX, modelScaleY, modelScaleZ].map(function(field) { return Number(field.text) })
                                                if (!values.every(function(value) { return isFinite(value) })) return
                                                appBridge.updateCockpitModelTransform(selectedCockpitModel.id, values[0], values[1], values[2], values[3], values[4], values[5], values[6], values[7], values[8])
                                            }
                                        }
                                        PrimaryButton {
                                            Layout.fillWidth: true
                                            text: "Reset"
                                            enabled: selectedCockpitModel && selectedCockpitModel.meshIncluded
                                            onClicked: {
                                                modelOffsetX.text = "0.000"
                                                modelOffsetY.text = "0.000"
                                                modelOffsetZ.text = "0.000"
                                                modelRotX.text = modelRotY.text = modelRotZ.text = "0.0"
                                                modelScaleX.text = modelScaleY.text = modelScaleZ.text = "1.000"
                                                appBridge.updateCockpitModelTransform(selectedCockpitModel.id, 0, 0, 0, 0, 0, 0, 1, 1, 1)
                                            }
                                        }
                                    }
                                    Text {
                                        text: "Saved in this cockpit project only. FlightGear source XML and AC3D files remain untouched. Rotation and non-uniform scale pivot around the model geometry centre."
                                        color: "#d0b078"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }
                }


                // 4 ACTUAL FLIGHTGEAR INSTRUMENT CATALOG
                RowLayout {
                    spacing: 0
                    Rectangle {
                        Layout.preferredWidth: 390
                        Layout.fillHeight: true
                        color: "#101a23"
                        border.color: "#23343f"
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 13
                            spacing: 9
                            TextField {
                                Layout.fillWidth: true
                                placeholderText: catalogMode === "market"
                                                 ? "Search products, manufacturers, indicator types..."
                                                 : "Search installed FlightGear XML..."
                                text: catalogSearch
                                onTextChanged: catalogSearch = text
                                color: "#e1ebf0"
                                placeholderTextColor: "#718895"
                                background: Rectangle {
                                    color: "#0b151d"
                                    radius: 6
                                    border.color: "#2b404c"
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                SectionLabel { text: "INSTRUMENT DATABASE" }
                                Item { Layout.fillWidth: true }
                                ComboBox {
                                    Layout.preferredWidth: 174
                                    model: ["Installed FlightGear XML", "Market Database"]
                                    currentIndex: catalogMode === "market" ? 1 : 0
                                    onActivated: function(index) {
                                        catalogMode = index === 1 ? "market" : "installed"
                                        catalogSearch = ""
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                SectionLabel { text: catalogMode === "market" ? "MARKET PRODUCTS + INDICATOR TYPES" : "FLIGHTGEAR XML DEFINITIONS" }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: catalogMode === "market" ? appBridge.marketCatalogItems.length + " records" :
                                          appBridge.catalogItems.length + " definitions"
                                    color: "#7f98a5"; font.pixelSize: 8
                                }
                            }
                            ListView {
                                id: catalogList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 5
                                model: catalogRecords.filter(function(item) {
                                    var needle = catalogSearch.toLowerCase()
                                    if (!needle) return true
                                    var haystack = catalogMode === "market"
                                        ? (item.search_text || (item.name + " " + item.manufacturer + " " + item.category)).toLowerCase()
                                        : (item.name + " " + item.path).toLowerCase()
                                    return haystack.indexOf(needle) >= 0
                                })
                                delegate: Rectangle {
                                    width: catalogList.width
                                    height: 76
                                    Component.onCompleted: if (catalogMode === "installed") appBridge.requestCatalogThumbnail(modelData.id)
                                    radius: 7
                                    color: activeCatalogSelection.id === modelData.id ? "#1b3b42" : "#14232d"
                                    border.color: activeCatalogSelection.id === modelData.id ? "#438b80" : "#263b47"
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 9
                                        Rectangle {
                                            width: 58
                                            height: 58
                                            radius: 5
                                            color: "#0b151c"
                                            border.color: "#263b45"
                                            Image {
                                                anchors.fill: parent
                                                anchors.margins: 2
                                                source: modelData.previewUrl
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                            }
                                            Text {
                                                anchors.centerIn: parent
                                                text: "◉"
                                                color: "#638c86"
                                                font.pixelSize: 23
                                                visible: modelData.previewUrl === ""
                                            }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4
                                            Text {
                                                text: modelData.name
                                                color: "#e1ebf0"
                                                font.pixelSize: 10
                                                font.bold: true
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: catalogMode === "market"
                                                      ? modelData.manufacturer + "  ·  " + modelData.category
                                                      : modelData.width + " × " + modelData.height +
                                                        "  ·  " + modelData.layerCount + " layers"
                                                color: "#8ca2ad"
                                                font.pixelSize: 8
                                            }
                                            Text {
                                                text: catalogMode === "market" ? modelData.market_status : modelData.scope
                                                color: "#6d9a91"
                                                font.pixelSize: 8
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            if (catalogMode === "market")
                                                appBridge.selectMarketCatalogItem(modelData.id)
                                            else
                                                appBridge.selectCatalogItem(modelData.id)
                                        }
                                    }
                                }
                                footer: Item {
                                    width: catalogList.width
                                    height: appBridge.catalogItems.length === 0 ? 100 : 8
                                    Text {
                                        anchors.centerIn: parent
                                        visible: appBridge.catalogItems.length === 0
                                        text: "No instrument XML definitions found.\nCheck FG_ROOT or aircraft Instruments folders."
                                        color: "#8299a6"
                                        font.pixelSize: 10
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "#0b131a"
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 22
                            spacing: 13
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Text {
                                        text: activeCatalogSelection.name || "Select an instrument"
                                        color: "#e5edf1"
                                        font.pixelSize: 20
                                        font.bold: true
                                    }
                                    Text {
                                        text: catalogMode === "market"
                                              ? (activeCatalogSelection.manufacturer || "Aviation instrument") + "  ·  " +
                                                (activeCatalogSelection.category || "Instrument") + "  ·  " +
                                                (activeCatalogSelection.model || activeCatalogSelection.record_kind || "")
                                              : (activeCatalogSelection.path || "The installed catalogue is built from discovered FlightGear XML.")
                                        color: "#8198a5"
                                        font.pixelSize: 9
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                                PrimaryButton {
                                    text: "Open Asset Foundry"
                                    onClicked: appBridge.launchAssetFoundry()
                                }
                                PrimaryButton {
                                    text: "Refresh catalogue"
                                    onClicked: appBridge.refreshCatalog()
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 18
                                Rectangle {
                                    Layout.preferredWidth: 300
                                    Layout.preferredHeight: 300
                                    radius: 9
                                    color: "#101e27"
                                    border.color: "#2c414d"
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        source: activeCatalogSelection.previewUrl || ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !activeCatalogSelection.previewUrl
                                        text: "INSTRUMENT ARTWORK"
                                        color: "#597481"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 9
                                    SectionLabel { text: "DEFINITION PROFILE" }
                                    Text {
                                        text: catalogMode === "market"
                                              ? (activeCatalogSelection.record_kind === "indicator_type" ? "Indicator function / instrument type"
                                                 : "Product record  ·  " + (activeCatalogSelection.market_status || "status unverified"))
                                              : (activeCatalogSelection.width !== undefined
                                                 ? activeCatalogSelection.width + " × " + activeCatalogSelection.height + " px"
                                                 : "No definition selected")
                                        color: "#dce7ec"
                                        font.pixelSize: 13
                                        font.bold: true
                                    }
                                    Text {
                                        text: catalogMode === "market"
                                              ? "Display: " + (activeCatalogSelection.display || "Varies by equipment") +
                                                "\nMounting: " + (activeCatalogSelection.mounting || "Varies by aircraft")
                                              : "Layers: " + (activeCatalogSelection.layerCount || 0) +
                                                "   Textures: " + (activeCatalogSelection.textureCount || 0) +
                                                "   Switches: " + (activeCatalogSelection.switchCount || 0)
                                        color: "#8ba1ad"
                                        font.pixelSize: 9
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: catalogMode === "market"
                                              ? "Certification / eligibility: " + (activeCatalogSelection.certification_scope || "Verify exact part number and aircraft approval")
                                              : "Actions: " + (activeCatalogSelection.actionCount || 0) +
                                                "   Text layers: " + (activeCatalogSelection.textLayerCount || 0)
                                        color: "#8ba1ad"
                                        font.pixelSize: 9
                                    }
                                    SectionLabel { text: catalogMode === "market" ? "PRODUCT / TYPE DESCRIPTION" : "RENDER STATUS" }
                                    Text {
                                        text: catalogMode === "market"
                                              ? (activeCatalogSelection.detail || "Select a market record to inspect its capabilities.")
                                              : (activeCatalogSelection.renderStatus || "Select an entry to render its XML artwork.")
                                        color: "#82bdae"
                                        font.pixelSize: 9
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    SectionLabel { text: catalogMode === "market" ? "INDICATIONS / FUNCTIONS" : "PROPERTY INPUTS" }
                                    Text {
                                        visible: catalogMode === "installed"
                                        text: activeCatalogSelection.propertyPaths ?
                                              activeCatalogSelection.propertyPaths.join("\n") :
                                              "No absolute property paths detected"
                                        color: "#98abb5"
                                        font.pixelSize: 9
                                        wrapMode: Text.WrapAnywhere
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        visible: catalogMode === "market"
                                        text: (activeCatalogSelection.functions || []).join(" · ")
                                        color: "#98abb5"; font.pixelSize: 9
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Text {
                                        visible: catalogMode === "market"
                                        text: "Input source: " + (activeCatalogSelection.input_source || "See manufacturer installation documentation") +
                                              "\nSource basis: " + (activeCatalogSelection.status_basis || "not classified") +
                                              "\nVerified on: " + (activeCatalogSelection.verified_on || "not recorded")
                                        color: "#728b98"; font.pixelSize: 8
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    SectionLabel {
                                        visible: catalogMode === "market"
                                        text: "IMPLEMENTATION STATUS"
                                    }
                                    Text {
                                        visible: catalogMode === "market"
                                        text: "FlightGear: " + (activeCatalogSelection.flightgear_status || "not-yet-audited") +
                                              "\nPanel Studio: " + (activeCatalogSelection.panel_studio_status || "market-reference-only") +
                                              "\nPanel Trainer: " + (activeCatalogSelection.panel_trainer_status || "not-implemented")
                                        color: "#c2d2d9"; font.pixelSize: 9
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Text {
                                        visible: catalogMode === "market" && activeCatalogSelection.integration_family !== ""
                                        text: "Tracked family: " + activeCatalogSelection.integration_family
                                        color: "#728b98"; font.pixelSize: 8
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Item { Layout.fillHeight: true }
                                    PrimaryButton {
                                        Layout.fillWidth: true
                                        visible: catalogMode === "installed"
                                        text: "Add actual instrument to Cockpit Studio"
                                        accent: true
                                        enabled: activeCatalogSelection.id !== undefined
                                        onClicked: {
                                            appBridge.addCatalogItem(activeCatalogSelection.id)
                                            activePage = "Cockpit Studio"
                                        }
                                    }
                                    PrimaryButton {
                                        Layout.fillWidth: true
                                        visible: catalogMode === "market"
                                        text: "Open manufacturer / source information"
                                        enabled: !!(activeCatalogSelection.source_urls && activeCatalogSelection.source_urls.length > 0)
                                        onClicked: if (enabled) Qt.openUrlExternally(activeCatalogSelection.source_urls[0])
                                    }
                                }
                            }
                            Text {
                                text: catalogMode === "market"
                                      ? "Market records are references, not installation approvals or simulator models. Verify current production status, part number, STC/AML and aircraft compatibility before purchase or installation."
                                      : "Catalogue entries are real FlightGear XML definitions. Unsupported artwork layers are reported; no generic gauge is substituted."
                                color: "#728b98"
                                font.pixelSize: 9
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                            Text {
                                text: appBridge.foundryStatus
                                color: "#82bdae"; font.pixelSize: 8
                                wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                        }
                    }
                }

                // 5 PANEL TRAINER — real FlightGear art + interactive visual labs
                ColumnLayout {
                    Layout.margins: 18
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                text: trainerMode === "garmin" ? "Garmin Avionics Trainer"
                                      : (trainerMode === "oem" ? "OEM Avionics Systems Lab" : "Panel Trainer")
                                color: "#e5edf1"; font.pixelSize: 21; font.bold: true
                            }
                            Text {
                                text: trainerMode === "garmin"
                                      ? "Study real Garmin panel artwork, controls, navigation pages and audio-panel logic from the installed PA-28 FlightGear models."
                                      : (trainerMode === "oem"
                                         ? "Source-linked familiarization for OEM avionics architectures, data paths and integration limits. Offline conceptual training; not an operational device simulator."
                                         : "Study real FlightGear instrument artwork, inspect its indications, and manipulate a visual attitude model.")
                                color: "#8198a5"; font.pixelSize: 10
                                wrapMode: Text.WordWrap
                            }
                        }
                        ComboBox {
                            Layout.preferredWidth: 190
                            objectName: "trainerModeSelector"
                            model: ["Flight instrument courses", "Garmin avionics trainers", "OEM systems lab"]
                            currentIndex: trainerMode === "garmin" ? 1 : (trainerMode === "oem" ? 2 : 0)
                            onActivated: function(index) {
                                trainerMode = index === 1 ? "garmin" : (index === 2 ? "oem" : "lessons")
                            }
                        }
                        ComboBox {
                            visible: trainerMode === "lessons"
                            Layout.preferredWidth: 285
                            model: appBridge.trainerCourses
                            textRole: "title"
                            currentIndex: {
                                for (var i = 0; i < appBridge.trainerCourses.length; ++i)
                                    if (appBridge.trainerCourses[i].id === appBridge.selectedTrainerCourseId) return i
                                return 0
                            }
                            onActivated: function(index) {
                                trainerIndex = 0
                                trainerReveal = false
                                appBridge.selectTrainerCourse(appBridge.trainerCourses[index].id)
                            }
                        }
                        Text {
                            visible: trainerMode === "lessons"
                            text: appBridge.trainerInstruments.length
                                  ? appBridge.trainerInstruments.length + " course lessons"
                                  : appBridge.trainerStatus
                            color: "#87b9ad"; font.pixelSize: 9
                        }
                        ComboBox {
                            id: oemTrainerCourseSelector
                            objectName: "oemTrainerCourseSelector"
                            visible: trainerMode === "oem"
                            Layout.preferredWidth: 310
                            model: appBridge.oemTrainerCourses
                            textRole: "title"
                            currentIndex: {
                                var courses = appBridge.oemTrainerCourses
                                for (var i = 0; i < courses.length; ++i)
                                    if (courses[i].id === appBridge.selectedOemTrainerCourse.id) return i
                                return 0
                            }
                            onActivated: function(index) {
                                if (index >= 0 && index < appBridge.oemTrainerCourses.length) {
                                    oemTrainerReveal = false
                                    appBridge.selectOemTrainerCourse(appBridge.oemTrainerCourses[index].id)
                                }
                            }
                        }
                        Text {
                            visible: trainerMode === "oem"
                            text: appBridge.selectedOemTrainerCourse.lesson_count
                                  ? appBridge.selectedOemTrainerCourse.lesson_count + " active-recall lessons"
                                  : "No lessons loaded"
                            color: "#87b9ad"; font.pixelSize: 8
                        }
                    }

                    Rectangle {
                        visible: appBridge.liveConnected
                        Layout.fillWidth: true; Layout.preferredHeight: 64
                        color: "#101f27"; border.color: "#31564f"; radius: 7
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 9; spacing: 10
                            ColumnLayout {
                                Layout.preferredWidth: 150; spacing: 3
                                Text { text: "LIVE FLIGHTGEAR REFERENCE"; color: "#8fc5b8"; font.pixelSize: 8; font.bold: true }
                                Text { text: "Read-only cross-check"; color: "#718a97"; font.pixelSize: 7 }
                            }
                            Repeater {
                                model: ["indicated_airspeed", "indicated_altitude", "vertical_speed", "indicated_heading"]
                                delegate: ColumnLayout {
                                    required property string modelData
                                    Layout.fillWidth: true; spacing: 2
                                    property var sample: appBridge.liveAvionicsState.values[modelData]
                                    Text {
                                        text: sample ? sample.label : modelData
                                        color: "#8ca4ae"; font.pixelSize: 7
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                    Text {
                                        text: sample && sample.value !== null ? Number(sample.value).toFixed(1) : "—"
                                        color: sample && sample.quality === "valid" ? "#e6f1ed" : "#c49a76"
                                        font.pixelSize: 12; font.bold: true
                                    }
                                    Text {
                                        text: sample ? sample.unit + " · " + sample.quality : "unavailable"
                                        color: "#718a97"; font.pixelSize: 6
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: trainerMode === "lessons"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 76
                        color: "#101b24"; border.color: "#2a414d"; radius: 7
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 10; spacing: 3
                            Text { text: appBridge.trainerCourseLevel; color: "#81b8ad"; font.pixelSize: 8; font.bold: true }
                            Text { text: appBridge.trainerCourseDescription; color: "#b3c4cc"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            Text { text: "OBJECTIVE · " + appBridge.trainerCourseObjective; color: "#dce7ec"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        }
                    }

                    RowLayout {
                        visible: trainerMode === "lessons"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 245
                            Layout.fillHeight: true
                            color: "#101a23"; border.color: "#263b47"; radius: 8
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 7
                                SectionLabel { text: "INSTRUMENT LIBRARY" }
                                ListView {
                                    id: trainerLessonList
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    clip: true; spacing: 5
                                    model: appBridge.trainerInstruments
                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        width: trainerLessonList.width
                                        height: 67
                                        radius: 6
                                        color: trainerIndex === index ? "#1c3c42" : "#15242d"
                                        border.color: trainerIndex === index ? "#4a8d83" : "#263b47"
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 9; spacing: 3
                                            Text { text: modelData.title; color: "#e1ecef"; font.pixelSize: 10; font.bold: true }
                                            Text { text: modelData.family; color: "#8ba4ae"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            Text { text: modelData.layerCount + " rendered XML layers"; color: "#6f988f"; font.pixelSize: 8 }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                trainerIndex = index
                                                trainerReveal = false
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 340
                                Layout.fillHeight: false
                                spacing: 12
                                Rectangle {
                                    Layout.preferredWidth: 310
                                    Layout.preferredHeight: 310
                                    color: "#101c25"; border.color: "#304753"; radius: 9
                                    Image {
                                        anchors.fill: parent; anchors.margins: 10
                                        source: appBridge.trainerInstruments.length > trainerIndex
                                                ? appBridge.trainerInstruments[trainerIndex].previewUrl : ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        cache: true
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: appBridge.trainerInstruments.length === 0
                                        text: "NO INSTRUMENT ARTWORK"
                                        color: "#718c98"; font.pixelSize: 10; font.bold: true
                                    }
                                    Rectangle {
                                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                        height: 30; color: "#0b141c"; opacity: 0.92
                                        Text {
                                            anchors.centerIn: parent
                                            text: appBridge.trainerInstruments.length > trainerIndex
                                                  ? appBridge.trainerInstruments[trainerIndex].title : "No lesson selected"
                                            color: "#c8d8df"; font.pixelSize: 9
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    color: "#111f28"; border.color: "#2b424e"; radius: 8
                                    ColumnLayout {
                                        anchors.fill: parent; anchors.margins: 14; spacing: 8
                                        SectionLabel { text: "INSTRUMENT STUDY" }
                                        Text {
                                            text: appBridge.trainerInstruments.length > trainerIndex
                                                  ? appBridge.trainerInstruments[trainerIndex].family : "Choose an instrument"
                                            color: "#81b8ad"; font.pixelSize: 9
                                        }
                                        Text {
                                            text: appBridge.trainerInstruments.length > trainerIndex
                                                  ? appBridge.trainerInstruments[trainerIndex].principle : "The lesson library loads from the installed FlightGear instrument definitions."
                                            color: "#dce7ec"; font.pixelSize: 11
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        Rectangle { Layout.fillWidth: true; height: 1; color: "#2a3d48" }
                                        SectionLabel { text: "WHAT TO INSPECT" }
                                        Text {
                                            text: appBridge.trainerInstruments.length > trainerIndex
                                                  ? appBridge.trainerInstruments[trainerIndex].look_for : ""
                                            color: "#a2b6c0"; font.pixelSize: 9
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        Item { Layout.fillHeight: true }
                                        Text {
                                            text: appBridge.trainerInstruments.length > trainerIndex
                                                  ? "Property references: " + appBridge.trainerInstruments[trainerIndex].property_hint : ""
                                            color: "#728b98"; font.pixelSize: 8
                                            wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                        }
                                        PrimaryButton {
                                            Layout.fillWidth: true
                                            text: trainerReveal ? "Hide knowledge check" : "Reveal knowledge check"
                                            accent: true
                                            onClicked: trainerReveal = !trainerReveal
                                        }
                                        Text {
                                            visible: trainerReveal
                                            text: appBridge.trainerInstruments.length > trainerIndex
                                                  ? appBridge.trainerInstruments[trainerIndex].question + "\n\n" +
                                                    appBridge.trainerInstruments[trainerIndex].answer : ""
                                            color: "#cbd9df"; font.pixelSize: 9
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                Layout.preferredHeight: 330
                                color: "#101a23"; border.color: "#2a414d"; radius: 8
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 12; spacing: 15
                                    ColumnLayout {
                                        Layout.preferredWidth: 270; Layout.fillHeight: true; spacing: 5
                                        SectionLabel { text: "ATTITUDE INDICATOR LAB" }
                                        Text {
                                            text: "Move pitch and bank to see how the attitude display responds. The reference aircraft symbol remains fixed while the horizon moves."
                                            color: "#90a6b0"; font.pixelSize: 8
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        Text { text: "Pitch  " + demoPitch.toFixed(0) + "°"; color: "#d9e5ea"; font.pixelSize: 9 }
                                        Slider {
                                            Layout.fillWidth: true
                                            from: -30; to: 30; value: demoPitch
                                            onValueChanged: { demoPitch = value; attitudeCanvas.requestPaint() }
                                        }
                                        Text { text: "Bank  " + demoBank.toFixed(0) + "°"; color: "#d9e5ea"; font.pixelSize: 9 }
                                        Slider {
                                            Layout.fillWidth: true
                                            from: -60; to: 60; value: demoBank
                                            onValueChanged: { demoBank = value; attitudeCanvas.requestPaint() }
                                        }
                                        PrimaryButton {
                                            Layout.fillWidth: true
                                            text: "Reset to wings level"
                                            onClicked: { demoPitch = 0; demoBank = 0; attitudeCanvas.requestPaint() }
                                        }
                                        Text {
                                            text: "Read the pitch ladder, bank index, and miniature aircraft together."
                                            color: "#6f8c98"; font.pixelSize: 8
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        color: "#0b151d"; border.color: "#304653"; radius: 8
                                        Canvas {
                                            id: attitudeCanvas
                                            anchors.centerIn: parent
                                            width: Math.max(0, Math.min(parent.width - 18, parent.height - 18, 310))
                                            height: width
                                            onPaint: {
                                                var ctx = getContext("2d")
                                                var w = width, h = height, cx = w/2, cy = h/2, r = Math.min(w,h)*0.46
                                                ctx.clearRect(0, 0, w, h)
                                                if (r <= 0) return
                                                ctx.save()
                                                ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI*2); ctx.clip()
                                                ctx.translate(cx, cy)
                                                ctx.rotate(-demoBank * Math.PI / 180)
                                                var hy = demoPitch * 1.45
                                                ctx.fillStyle = "#4b8eb0"; ctx.fillRect(-r, -r, 2*r, r + hy)
                                                ctx.fillStyle = "#98744f"; ctx.fillRect(-r, hy, 2*r, r - hy)
                                                ctx.strokeStyle = "#f1e8cb"; ctx.lineWidth = 2
                                                ctx.beginPath(); ctx.moveTo(-r, hy); ctx.lineTo(r, hy); ctx.stroke()
                                                ctx.strokeStyle = "#f1e8cb"; ctx.lineWidth = 1.2
                                                for (var deg=-30; deg<=30; deg+=10) {
                                                    if (deg===0) continue
                                                    var yy = hy - deg*1.45
                                                    var half = (Math.abs(deg)%20===0) ? 28 : 17
                                                    ctx.beginPath(); ctx.moveTo(-half, yy); ctx.lineTo(half, yy); ctx.stroke()
                                                }
                                                ctx.restore()
                                                // Bank index and fixed miniature airplane.
                                                ctx.strokeStyle = "#e8e8dc"; ctx.lineWidth = 2
                                                ctx.beginPath(); ctx.moveTo(cx, cy-r-4); ctx.lineTo(cx, cy-r+17); ctx.stroke()
                                                ctx.fillStyle = "#f3d873"
                                                ctx.beginPath(); ctx.moveTo(cx-48,cy); ctx.lineTo(cx-12,cy+6)
                                                ctx.lineTo(cx-8,cy+13); ctx.lineTo(cx+8,cy+13)
                                                ctx.lineTo(cx+12,cy+6); ctx.lineTo(cx+48,cy)
                                                ctx.lineTo(cx+12,cy-6); ctx.lineTo(cx+8,cy-2)
                                                ctx.lineTo(cx-8,cy-2); ctx.lineTo(cx-12,cy-6); ctx.closePath(); ctx.fill()
                                                ctx.strokeStyle = "#d8e2e4"; ctx.lineWidth = 2
                                                ctx.beginPath(); ctx.arc(cx,cy,r,0,Math.PI*2); ctx.stroke()
                                                ctx.fillStyle = "#d8e2e4"; ctx.font = "11px sans-serif"
                                                ctx.fillText("BANK " + demoBank.toFixed(0) + "°", cx-r+12, cy+r-12)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: trainerMode === "garmin"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            SectionLabel { text: "SELECT GARMIN UNIT" }
                            ComboBox {
                                id: garminUnitSelector
                                Layout.preferredWidth: 230
                                model: ["Garmin G5", "Garmin GNS 530", "Garmin G1000 PFD", "Garmin G1000 MFD", "Garmin GMA 1347"]
                                currentIndex: {
                                    var device = appBridge.garminTrainerDevice
                                    if (device === "gns530") return 1
                                    if (device === "g1000-pfd") return 2
                                    if (device === "g1000-mfd") return 3
                                    if (device === "gma1347") return 4
                                    return 0
                                }
                                onActivated: function(index) {
                                    appBridge.selectGarminTrainerDevice(["g5", "gns530", "g1000-pfd", "g1000-mfd", "gma1347"][index])
                                }
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "OFFLINE TRAINING SIMULATION"
                                color: "#d7b16c"; font.pixelSize: 8; font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 132
                            color: "#101b24"; border.color: "#2a414d"; radius: 7
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 9; spacing: 5
                                RowLayout {
                                    Layout.fillWidth: true
                                    SectionLabel { text: "GARMIN PROCEDURAL COURSE" }
                                    ComboBox {
                                        id: garminCourseSelector
                                        Layout.preferredWidth: 285
                                        model: appBridge.garminTrainerCourses
                                        textRole: "title"
                                        currentIndex: {
                                            var courses = appBridge.garminTrainerCourses
                                            for (var i = 0; i < courses.length; ++i)
                                                if (courses[i].id === appBridge.selectedGarminTrainerCourse.id) return i
                                            return 0
                                        }
                                        onActivated: function(index) {
                                            if (index >= 0 && index < appBridge.garminTrainerCourses.length) {
                                                garminTrainerReveal = false
                                                appBridge.selectGarminTrainerCourse(appBridge.garminTrainerCourses[index].id)
                                            }
                                        }
                                    }
                                    ComboBox {
                                        id: garminLessonSelector
                                        Layout.fillWidth: true
                                        model: appBridge.selectedGarminTrainerCourse.lessons || []
                                        textRole: "title"
                                        currentIndex: appBridge.garminTrainerLessonIndex
                                        onActivated: function(index) {
                                            garminTrainerReveal = false
                                            appBridge.selectGarminTrainerLesson(index)
                                        }
                                    }
                                    PrimaryButton {
                                        text: "‹"
                                        enabled: appBridge.garminTrainerLessonIndex > 0
                                        onClicked: { garminTrainerReveal = false; appBridge.stepGarminTrainerLesson(-1) }
                                    }
                                    PrimaryButton {
                                        text: "›"
                                        enabled: appBridge.garminTrainerLessonIndex + 1 < appBridge.garminTrainerLessonCount
                                        onClicked: { garminTrainerReveal = false; appBridge.stepGarminTrainerLesson(1) }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: appBridge.selectedGarminTrainerCourse.level || "Avionics familiarization"
                                        color: "#81b8ad"; font.pixelSize: 8; font.bold: true
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: appBridge.garminTrainerLessonCount > 0
                                              ? "DRILL " + (appBridge.garminTrainerLessonIndex + 1) + " / " + appBridge.garminTrainerLessonCount
                                              : "NO DRILLS AVAILABLE"
                                        color: "#8ba4ae"; font.pixelSize: 8
                                    }
                                }
                                Text {
                                    text: appBridge.selectedGarminTrainerLesson.goal || appBridge.selectedGarminTrainerCourse.objective || ""
                                    color: "#dce7ec"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                    Layout.fillWidth: true; maximumLineCount: 2; elide: Text.ElideRight
                                }
                                Text {
                                    text: appBridge.selectedGarminTrainerLesson.steps
                                          ? "PROCEDURE  ·  " + appBridge.selectedGarminTrainerLesson.steps.join("   ›   ")
                                          : (appBridge.selectedGarminTrainerCourse.description || "")
                                    color: "#a7bac3"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                    Layout.fillWidth: true; maximumLineCount: 2; elide: Text.ElideRight
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: "VERIFY  ·  " + (appBridge.selectedGarminTrainerLesson.check || "")
                                        color: "#88c2b6"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        maximumLineCount: 1; elide: Text.ElideRight
                                    }
                                    PrimaryButton {
                                        text: garminTrainerReveal ? "Hide answer" : "Reveal answer"
                                        accent: true
                                        onClicked: garminTrainerReveal = !garminTrainerReveal
                                    }
                                }
                                Text {
                                    visible: garminTrainerReveal
                                    text: appBridge.selectedGarminTrainerLesson.answer || ""
                                    color: "#e2d4a8"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                    Layout.fillWidth: true; maximumLineCount: 2; elide: Text.ElideRight
                                }
                            }
                        }

                        Rectangle {
                            id: g5Panel
                            visible: appBridge.garminTrainerDevice === "g5"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "#0c141c"
                            border.color: "#2b414c"
                            radius: 8
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 14
                                Item {
                                    Layout.preferredWidth: 440
                                    Layout.preferredHeight: 440
                                    Image {
                                        anchors.fill: parent
                                        source: appBridge.garminTrainerAssets.g5Bezel || ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                    Image {
                                        x: parent.width * 0.092
                                        y: parent.height * 0.146
                                        width: parent.width * 0.746
                                        height: parent.height * 0.557
                                        source: appBridge.g5TrainerImageUrl
                                        fillMode: Image.Stretch
                                        smooth: true
                                        cache: false
                                        visible: appBridge.g5TrainerImageUrl !== ""
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !appBridge.g5TrainerImageUrl
                                        text: "G5 OFF"
                                        color: "#8fa4ad"; font.pixelSize: 15; font.bold: true
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true
                                        SectionLabel { text: "G5 PRIMARY FLIGHT DISPLAY" }
                                        Item { Layout.fillWidth: true }
                                        PrimaryButton {
                                            text: appBridge.garminTrainerState.powered ? "Power Off" : "Power On"
                                            onClicked: appBridge.toggleG5TrainerPower()
                                        }
                                        PrimaryButton { text: "Reset"; onClicked: appBridge.resetG5Trainer() }
                                    }
                                    Text {
                                        text: "The screen uses the installed 320 × 240 PA-28 G5 SVG. Import copies a fresh FlightGear snapshot once; it does not stream data or control the aircraft."
                                    LiveSnapshotImportControl {
                                        Layout.fillWidth: true
                                        canImport: appBridge.liveConnected
                                        statusText: appBridge.garminG5LiveSyncStatus
                                        onImportRequested: appBridge.syncG5FromLive()
                                    }
                                        color: "#8ea4af"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 2
                                        columnSpacing: 16
                                        rowSpacing: 1
                                        Text { text: "PITCH  " + g5Pitch.value.toFixed(0) + "°"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Text { text: "BANK  " + g5Roll.value.toFixed(0) + "°"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Slider {
                                            id: g5Pitch; Layout.fillWidth: true; from: -30; to: 30; stepSize: 1
                                            value: appBridge.garminTrainerState.pitch
                                            onMoved: g5Panel.updateState()
                                        }
                                        Slider {
                                            id: g5Roll; Layout.fillWidth: true; from: -60; to: 60; stepSize: 1
                                            value: appBridge.garminTrainerState.roll
                                            onMoved: g5Panel.updateState()
                                        }
                                        Text { text: "AIRSPEED  " + g5Airspeed.value.toFixed(0) + " kt"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Text { text: "ALTITUDE  " + g5Altitude.value.toFixed(0) + " ft"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Slider {
                                            id: g5Airspeed; Layout.fillWidth: true; from: 0; to: 220; stepSize: 1
                                            value: appBridge.garminTrainerState.airspeed
                                            onMoved: g5Panel.updateState()
                                        }
                                        Slider {
                                            id: g5Altitude; Layout.fillWidth: true; from: 0; to: 12000; stepSize: 100
                                            value: appBridge.garminTrainerState.altitude
                                            onMoved: g5Panel.updateState()
                                        }
                                        Text { text: "HEADING  " + g5Heading.value.toFixed(0) + "°"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Text { text: "GROUND SPEED  " + g5Groundspeed.value.toFixed(0) + " kt"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Slider {
                                            id: g5Heading; Layout.fillWidth: true; from: 0; to: 359; stepSize: 1
                                            value: appBridge.garminTrainerState.heading
                                            onMoved: g5Panel.updateState()
                                        }
                                        Slider {
                                            id: g5Groundspeed; Layout.fillWidth: true; from: 0; to: 220; stepSize: 1
                                            value: appBridge.garminTrainerState.groundspeed
                                            onMoved: g5Panel.updateState()
                                        }
                                        Text { text: "BARO  " + g5Baro.value.toFixed(2) + " inHg"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Text { text: "SLIP / SKID  " + g5Slip.value.toFixed(2); color: "#d7e2e8"; font.pixelSize: 9 }
                                        Slider {
                                            id: g5Baro; Layout.fillWidth: true; from: 26; to: 33; stepSize: 0.01
                                            value: appBridge.garminTrainerState.baro
                                            onMoved: g5Panel.updateState()
                                        }
                                        Slider {
                                            id: g5Slip; Layout.fillWidth: true; from: -1; to: 1; stepSize: 0.05
                                            value: appBridge.garminTrainerState.slip
                                            onMoved: g5Panel.updateState()
                                        }
                                        Text { text: "ALTITUDE BUG  " + g5SelectedAltitude.value.toFixed(0) + " ft"; color: "#d7e2e8"; font.pixelSize: 9 }
                                        Item { Layout.fillWidth: true }
                                        Slider {
                                            id: g5SelectedAltitude; Layout.fillWidth: true; from: 0; to: 12000; stepSize: 100
                                            value: appBridge.garminTrainerState.selectedAltitude
                                            onMoved: g5Panel.updateState()
                                        }
                                        Item { Layout.fillWidth: true }
                                    }
                                    Text {
                                        text: "G5 elements: attitude horizon · pitch/bank · slip/skid · airspeed tape · altitude tape · heading · groundspeed · QNH · AP mode annunciations."
                                        color: "#708c97"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                            function updateState() {
                                appBridge.updateG5TrainerState(
                                    g5Pitch.value, g5Roll.value, g5Airspeed.value,
                                    g5Altitude.value, g5Baro.value, g5Heading.value,
                                    g5Groundspeed.value, g5Slip.value, g5SelectedAltitude.value)
                            }
                        }

                        Rectangle {
                            visible: appBridge.garminTrainerDevice === "gns530"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "#0c141c"; border.color: "#2b414c"; radius: 8
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 12; spacing: 14
                                Item {
                                    Layout.preferredWidth: 450
                                    Layout.preferredHeight: 450
                                    Image {
                                        anchors.fill: parent
                                        source: appBridge.garminTrainerAssets.gns530Bezel || ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                    Image {
                                        x: parent.width * 0.203
                                        y: parent.height * 0.075
                                        width: parent.width * 0.626
                                        height: parent.height * 0.455
                                        source: appBridge.garminGnsImageUrl
                                        fillMode: Image.Stretch
                                        smooth: false
                                        cache: false
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
                                    RowLayout {
                                        Layout.fillWidth: true
                                        SectionLabel { text: "GNS 530 · CONTROL PANEL" }
                                        Item { Layout.fillWidth: true }
                                        PrimaryButton { text: appBridge.garminGnsState.powered ? "POWER OFF" : "POWER ON"; onClicked: appBridge.toggleGns530Power() }
                                        PrimaryButton { text: "RESET"; onClicked: appBridge.resetGns530Trainer() }
                                    }
                                    Text {
                                        text: "Installed PA-28 GNS 530 bezel + native-resolution 320×240 training display. Controls change local simulation state only."
                                        color: "#879faa"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "DTO IDENT"; color: "#8da4af"; font.pixelSize: 8 }
                                        TextField {
                                            id: gnsWaypointInput
                                            Layout.fillWidth: true
                                            maximumLength: 5
                                            text: appBridge.garminGnsState.waypoint
                                            selectByMouse: true
                                            font.pixelSize: 10
                                            onAccepted: appBridge.setGns530Waypoint(text)
                                            onEditingFinished: appBridge.setGns530Waypoint(text)
                                        }
                                        PrimaryButton { text: "SET"; onClicked: appBridge.setGns530Waypoint(gnsWaypointInput.text) }
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 4; rowSpacing: 5; columnSpacing: 5
                                        Repeater {
                                            model: [
                                                {label:"DIRECT", key:"direct"},{label:"MENU",key:"menu"},
                                                {label:"CLR",key:"clr"},{label:"ENT",key:"ent"},
                                                {label:"CDI",key:"cdi"},{label:"OBS",key:"obs"},
                                                {label:"MSG",key:"msg"},{label:"FPL",key:"fpl"},
                                                {label:"VNAV",key:"vnav"},{label:"PROC",key:"proc"},
                                                {label:"COM FLIP",key:"c"},{label:"VLOC FLIP",key:"v"}
                                            ]
                                            PrimaryButton {
                                                Layout.fillWidth: true
                                                text: modelData.label
                                                onClicked: appBridge.pressGns530Button(modelData.key)
                                            }
                                        }
                                    }
                                    SectionLabel { text: "DUAL CONCENTRIC KNOBS · OUTER / INNER" }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        PrimaryButton { Layout.fillWidth: true; text: "RANGE −"; onClicked: appBridge.turnGns530Knob("range",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "RANGE +"; onClicked: appBridge.turnGns530Knob("range",1) }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        PrimaryButton { Layout.fillWidth: true; text: "COM OUTER −"; onClicked: appBridge.turnGns530Knob("com-outer",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "COM OUTER +"; onClicked: appBridge.turnGns530Knob("com-outer",1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "COM INNER −"; onClicked: appBridge.turnGns530Knob("com-inner",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "COM INNER +"; onClicked: appBridge.turnGns530Knob("com-inner",1) }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        PrimaryButton { Layout.fillWidth: true; text: "VLOC OUTER −"; onClicked: appBridge.turnGns530Knob("nav-outer",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "VLOC OUTER +"; onClicked: appBridge.turnGns530Knob("nav-outer",1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "VLOC INNER −"; onClicked: appBridge.turnGns530Knob("nav-inner",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "VLOC INNER +"; onClicked: appBridge.turnGns530Knob("nav-inner",1) }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        PrimaryButton { Layout.fillWidth: true; text: "GPS OUTER −"; onClicked: appBridge.turnGns530Knob("gps-outer",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "GPS OUTER +"; onClicked: appBridge.turnGns530Knob("gps-outer",1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "GPS INNER −"; onClicked: appBridge.turnGns530Knob("gps-inner",-1) }
                                        PrimaryButton { Layout.fillWidth: true; text: "GPS INNER +"; onClicked: appBridge.turnGns530Knob("gps-inner",1) }
                                    }
                                    Text {
                                        text: "COM " + appBridge.garminGnsState.com_active + " / " + appBridge.garminGnsState.com_standby +
                                              " · VLOC " + appBridge.garminGnsState.nav_active + " / " + appBridge.garminGnsState.nav_standby
                                        color: "#8ebaa8"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Item { Layout.fillHeight: true }
                                    Text {
                                        text: "Training state only · no COM/NAV transmissions, GPS receiver or external FlightGear properties are controlled."
                                        color: "#d3b06d"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }

                        Rectangle {
                            visible: appBridge.garminTrainerDevice === "g1000-pfd" ||
                                     appBridge.garminTrainerDevice === "g1000-mfd"
                            Layout.fillWidth: true; Layout.fillHeight: true
                            color: "#0c141c"; border.color: "#2b414c"; radius: 8
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 12; spacing: 14
                                Item {
                                    visible: appBridge.garminTrainerDevice === "g1000-pfd"
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 850
                                    Layout.fillHeight: true
                                    Layout.preferredHeight: 638
                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 4
                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 26
                                            color: "#101a22"
                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                Text { text: "PFD"; color: "#78d2c6"; font.pixelSize: 13; font.bold: true }
                                                Item { Layout.fillWidth: true }
                                                Text { text: "TRAINER COM1 124.850  ·  NAV1 110.50  ·  XPDR 1200 ALT"; color: "#dce7e9"; font.pixelSize: 10 }
                                            }
                                        }
                                        Image {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            source: appBridge.garminG1000PfdImageUrl
                                            mipmap: true
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            cache: false
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: "G1000 PFD · ORIGINAL FLIGHTGEAR PFD INSTRUMENT ART · TRAINER DATA"
                                            color: "#829aa5"; font.pixelSize: 11
                                        }
                                    }
                                }
                                Item {
                                    visible: appBridge.garminTrainerDevice === "g1000-mfd"
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 850
                                    Layout.fillHeight: true
                                    Layout.preferredHeight: 638
                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 4
                                        Rectangle {
                                            Layout.preferredWidth: 118
                                            Layout.fillHeight: true
                                            color: "#03080c"
                                            border.color: "#263b45"
                                            Image {
                                                anchors.fill: parent
                                                anchors.margins: 2
                                                source: appBridge.garminG1000EisStripUrl
                                                mipmap: true
                                                fillMode: Image.Stretch
                                                smooth: true
                                                cache: false
                                            }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 3
                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 27
                                                color: "#121c24"
                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    Text { text: "MFD  ·  " + appBridge.garminG1000State.mfd_page; color: "#78d2c6"; font.pixelSize: 13; font.bold: true }
                                                    Item { Layout.fillWidth: true }
                                                    Text { text: "TRAINER COM1 124.850  ·  NAV1 110.50"; color: "#dce7e9"; font.pixelSize: 10 }
                                                    Text { text: "SIM GPS  ·  TRK 274°"; color: "#dce7e9"; font.pixelSize: 10 }
                                                }
                                            }
                                            Canvas {
                                                id: g1000MfdCanvas
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                onPaint: {
                                                    var ctx = getContext("2d")
                                                    ctx.reset()
                                                    var w = width, h = height
                                                    var fontScale = Math.max(1.2, Math.min(w / 700, h / 520))
                                                    var page = String(appBridge.garminG1000State.mfd_page || "MAP")
                                                    var bg = "#02080c", panel = "#111d24", text = "#e6eeee"
                                                    var cyan = "#45d8d2", green = "#77d18a", magenta = "#e65acb", amber = "#e4bd55"
                                                    ctx.fillStyle = bg; ctx.fillRect(0,0,w,h)
                                                    function label(s,x,y,size,color,bold) {
                                                        size = Math.max(11, Math.round(size * fontScale))
                                                        ctx.fillStyle = color || text
                                                        ctx.font = (bold ? "bold " : "") + size + "px monospace"
                                                        ctx.textAlign = "left"; ctx.fillText(String(s),x,y)
                                                    }
                                                    function line(x1,y1,x2,y2,color,width) {
                                                        ctx.strokeStyle = color || "#52656d"; ctx.lineWidth = width || 1
                                                        ctx.beginPath(); ctx.moveTo(x1,y1); ctx.lineTo(x2,y2); ctx.stroke()
                                                    }
                                                    function box(x,y,bw,bh,color) {
                                                        ctx.strokeStyle = color || "#82969e"; ctx.lineWidth = 1
                                                        ctx.strokeRect(x,y,bw,bh)
                                                    }
                                                    function softkeys() {
                                                        var names = ["MAP","WPT","NRST","PROC","MENU","FPL","CHK","AUX","DCLTR","TRAFFIC","ENGINE","SYSTEM"]
                                                        var count = 12, gap = 2, bw=(w-gap*(count-1))/count
                                                        for (var i=0;i<count;i++) {
                                                            ctx.fillStyle = (i===0 && page==="MAP") || (i===5 && page==="FLIGHT PLAN") ? "#36534f" : "#15232b"
                                                            ctx.fillRect(i*(bw+gap),h-29,bw,26)
                                                            box(i*(bw+gap),h-29,bw,26,"#4a646b")
                                                            ctx.font = "8px monospace"; ctx.fillStyle = text; ctx.textAlign="center"
                                                            ctx.fillText(names[i],i*(bw+gap)+bw/2,h-12)
                                                        }
                                                    }
                                                    function title(s,sub) {
                                                        ctx.fillStyle=panel; ctx.fillRect(0,0,w,38)
                                                        label(s,10,15,13,cyan,true)
                                                        label(sub,10,30,8,"#9aadb4",false)
                                                        line(0,38,w,38,"#51666d",1)
                                                    }
                                                    if (page === "MAP") {
                                                        title("NAVIGATION MAP","NORTH UP  ·  TERRAIN / OBSTACLE LAYERS NOT ENABLED")
                                                        // Range rings and chart grid.
                                                        ctx.strokeStyle="#24363e"; ctx.lineWidth=1
                                                        for (var gx=30;gx<w;gx+=42) line(gx,48,gx,h-36,"#15262e",1)
                                                        for (var gy=60;gy<h-35;gy+=42) line(8,gy,w-8,gy,"#15262e",1)
                                                        var cx=w*0.48, cy=h*0.55, radius=Math.min(w,h)*0.34
                                                        ctx.strokeStyle="#73848a"; ctx.lineWidth=1
                                                        for (var ring=1;ring<=3;ring++) { ctx.beginPath();ctx.arc(cx,cy,radius*ring/3,0,Math.PI*2);ctx.stroke() }
                                                        line(cx,cy-radius,cx,cy+radius,"#344950",1)
                                                        line(cx-radius,cy,cx+radius,cy,"#344950",1)
                                                        label("N",cx-4,cy-radius-9,10,cyan,true)
                                                        // Course/flight-plan track.
                                                        var wx=cx+radius*0.66, wy=cy-radius*0.58
                                                        line(cx,cy,wx,wy,magenta,3)
                                                        ctx.fillStyle=magenta;ctx.beginPath();ctx.arc(wx,wy,5,0,Math.PI*2);ctx.fill()
                                                        ctx.fillStyle="#ffffff";ctx.beginPath();ctx.moveTo(cx,cy-10);ctx.lineTo(cx-7,cy+8);ctx.lineTo(cx,cy+4);ctx.lineTo(cx+7,cy+8);ctx.closePath();ctx.fill()
                                                        label("KSSI",cx+9,cy+18,10,cyan,true)
                                                        label("KJAX",wx+9,wy-8,10,cyan,true)
                                                        label("DTK  045°",wx+10,wy+9,8,magenta)
                                                        label("RANGE  10 NM",w-130,58,9,text)
                                                        label("TRK 274°",12,h-43,10,green,true)
                                                        label("GS 74 KT",120,h-43,10,green,true)
                                                        label("LEG 1  ·  24.6 NM",w-160,h-43,9,text)
                                                    } else if (page === "FLIGHT PLAN") {
                                                        title("ACTIVE FLIGHT PLAN","LEG SEQUENCING  ·  SIMULATED TRAINING ROUTE")
                                                        var cols=[14,w*0.48,w*0.65,w*0.82]
                                                        label("WPT",cols[0],62,10,cyan,true);label("DTK",cols[1],62,10,cyan,true)
                                                        label("DIS",cols[2],62,10,cyan,true);label("ALT",cols[3],62,10,cyan,true)
                                                        line(10,70,w-10,70,"#6d8289",1)
                                                        var rows=[["KSSI","045°","24.6","—"],["KJAX","—","—","—"]]
                                                        for(var ri=0;ri<rows.length;ri++) {
                                                            var yy=98+ri*32
                                                            label((ri+1)+". "+rows[ri][0],cols[0],yy,13,ri===0?green:text,true)
                                                            label(rows[ri][1],cols[1],yy,12,text);label(rows[ri][2],cols[2],yy,12,text);label(rows[ri][3],cols[3],yy,12,text)
                                                            line(10,yy+10,w-10,yy+10,"#23353d",1)
                                                        }
                                                        label("ACTIVE LEG 1  ·  FROM KSSI TO KJAX",14,h-52,10,green,true)
                                                    } else if (page === "DIRECT TO") {
                                                        title("DIRECT TO","WAYPOINT ENTRY / ACTIVATE NAVIGATION")
                                                        box(14,58,w-28,74,"#6c858c")
                                                        label("IDENT  /  FACILITY",24,78,9,cyan,true)
                                                        label("KJAX",24,112,22,text,true)
                                                        box(14,150,w-28,86,"#52676e")
                                                        label("DESTINATION",24,174,9,cyan,true)
                                                        label("JACKSONVILLE INTERNATIONAL",24,199,12,text,true)
                                                        label("BRG  045°        DIS  24.6 NM        DTK  045°",24,225,9,green)
                                                        box(w-170,h-83,154,38,green)
                                                        label("ACTIVATE?",w-153,h-59,12,green,true)
                                                    } else if (page === "EIS") {
                                                        title("ENGINE / SYSTEMS","PISTON ENGINE INDICATIONS  ·  TRAINER DATA SET")
                                                        var gauges=[["RPM","2200","2700"],["FUEL FLOW","10.2","20 GPH"],["OIL PRESS","62","100 PSI"],["OIL TEMP","185","240 °F"],["EGT","1320","1600 °F"],["FUEL QTY","28","48 GAL"]]
                                                        var gw=(w-52)/3, gh=(h-92)/2
                                                        for(var gi=0;gi<gauges.length;gi++) {
                                                            var col=gi%3,row=Math.floor(gi/3),xx=14+col*(gw+12),yy=54+row*(gh+18)
                                                            box(xx,yy,gw,gh,"#465c65")
                                                            label(gauges[gi][0],xx+10,yy+20,10,cyan,true)
                                                            label(gauges[gi][1],xx+10,yy+55,23,text,true)
                                                            label(gauges[gi][2],xx+10,yy+75,8,"#9aaeb5")
                                                            line(xx+10,yy+gh-22,xx+gw-10,yy+gh-22,"#536b72",6)
                                                            line(xx+10,yy+gh-22,xx+10+(gw-20)*0.68,yy+gh-22,green,6)
                                                        }
                                                        label("ELECTRICAL  ·  14.2 V  ·  24 A",14,h-42,10,green,true)
                                                    } else if (page === "NEAREST") {
                                                        title("NEAREST AIRPORTS","DATABASE / GPS POSITION NOT CONNECTED")
                                                        var arr=[["KSSI","St Simons Island","24.6 NM","045°"],["KJAX","Jacksonville Intl","52.0 NM","190°"],["KCRG","Jacksonville Exec","57.0 NM","196°"],["KBQK","Brunswick Golden Isles","8.4 NM","210°"]]
                                                        for(var ai=0;ai<arr.length;ai++) {
                                                            var ay=72+ai*45
                                                            label(arr[ai][0],14,ay,13,cyan,true);label(arr[ai][1],90,ay,11,text)
                                                            label(arr[ai][2],w-150,ay,10,green);label(arr[ai][3],w-65,ay,10,text)
                                                            line(12,ay+12,w-12,ay+12,"#283942",1)
                                                        }
                                                    } else if (page === "CHECKLIST") {
                                                        title("CHECKLIST","TRAINER MEMORY ITEMS  ·  NOT A CHECKLIST FOR A SPECIFIC AIRCRAFT")
                                                        var tasks=["Fuel selector — correct tank / position","Mixture — appropriate setting","Fuel pump — as required by POH","Engine instruments — green / normal","Flight controls — free and correct","Avionics — set and cross-checked"]
                                                        for(var ci=0;ci<tasks.length;ci++) {
                                                            var yy=72+ci*36
                                                            box(14,yy-12,15,15,green)
                                                            label(tasks[ci],42,yy,11,text)
                                                            line(14,yy+10,w-14,yy+10,"#263740",1)
                                                        }
                                                    } else if (page === "TRAFFIC") {
                                                        title("TRAFFIC MAP","SIMULATED TARGETS · NOT LIVE ADS-B")
                                                        var tx=w*0.5,ty=h*0.54,rr=Math.min(w,h)*0.37
                                                        ctx.strokeStyle="#687a82";ctx.lineWidth=1
                                                        for(var tr=1;tr<=3;tr++){ctx.beginPath();ctx.arc(tx,ty,rr*tr/3,0,Math.PI*2);ctx.stroke()}
                                                        ctx.fillStyle="#ffffff";ctx.beginPath();ctx.moveTo(tx,ty-9);ctx.lineTo(tx-7,ty+7);ctx.lineTo(tx+7,ty+7);ctx.closePath();ctx.fill()
                                                        var targets=[[-65,-30,"+500"],[75,-70,"-200"],[35,60,"+100"]]
                                                        for(var ti=0;ti<targets.length;ti++){
                                                            var px=tx+targets[ti][0],py=ty+targets[ti][1]
                                                            ctx.fillStyle=amber;ctx.beginPath();ctx.moveTo(px,py-7);ctx.lineTo(px+7,py);ctx.lineTo(px,py+7);ctx.lineTo(px-7,py);ctx.closePath();ctx.fill()
                                                            label(targets[ti][2],px+12,py+3,9,amber,true)
                                                        }
                                                        label("OPERATING  ·  UNRESTRICTED",14,h-42,10,green,true)
                                                    }
                                                    softkeys()
                                                }
                                                Connections {
                                                    target: appBridge
                                                    function onTrainerChanged() { g1000MfdCanvas.requestPaint() }
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: "TRAINER DATA  ·  NOT CONNECTED TO LIVE FLIGHTGEAR NAVIGATION, TRAFFIC OR WEATHER"
                                                color: "#9caeb4"; font.pixelSize: 7
                                            }
                                        }
                                    }
                                }
                                ColumnLayout {
                                    Layout.preferredWidth: 295; Layout.fillHeight: true; spacing: 7
                                    SectionLabel { text: appBridge.garminTrainerDevice === "g1000-pfd" ? "GDU 1040 · PFD" : "GDU 1040 · MFD" }
                                    Text {
                                        text: appBridge.garminTrainerDevice === "g1000-pfd"
                                              ? "PFD instrument stack · attitude · air data · HSI · flight director cues"
                                              : "MFD page family · map · flight plan · direct-to · EIS · nearest · checklist · traffic"
                                        color: "#8ea4af"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }

                                    SectionLabel { visible: appBridge.garminTrainerDevice === "g1000-pfd"; text: "PFD DATA / ATTITUDE TRAINER" }
                                    LiveSnapshotImportControl {
                                        visible: appBridge.garminTrainerDevice === "g1000-pfd"
                                        Layout.fillWidth: true
                                        canImport: appBridge.liveConnected
                                        statusText: appBridge.garminG1000PfdLiveSyncStatus
                                        onImportRequested: appBridge.syncG1000PfdFromLive()
                                    }
                                    GridLayout {
                                        visible: appBridge.garminTrainerDevice === "g1000-pfd"
                                        Layout.fillWidth: true
                                        columns: 2
                                        rowSpacing: 2
                                        columnSpacing: 6
                                        Text { text: "PITCH " + g1000Pitch.value.toFixed(0) + "°"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Text { text: "BANK " + g1000Roll.value.toFixed(0) + "°"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Slider { id: g1000Pitch; Layout.fillWidth: true; from: -30; to: 30; value: appBridge.garminG1000PfdState.pitch; onMoved: window.updateG1000Pfd() }
                                        Slider { id: g1000Roll; Layout.fillWidth: true; from: -60; to: 60; value: appBridge.garminG1000PfdState.roll; onMoved: window.updateG1000Pfd() }
                                        Text { text: "IAS " + g1000Ias.value.toFixed(0) + " kt"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Text { text: "ALT " + g1000Alt.value.toFixed(0) + " ft"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Slider { id: g1000Ias; Layout.fillWidth: true; from: 0; to: 220; value: appBridge.garminG1000PfdState.airspeed; onMoved: window.updateG1000Pfd() }
                                        Slider { id: g1000Alt; Layout.fillWidth: true; from: 0; to: 12000; stepSize: 100; value: appBridge.garminG1000PfdState.altitude; onMoved: window.updateG1000Pfd() }
                                        Text { text: "VSI " + g1000Vsi.value.toFixed(0) + " ft/min"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Text { text: "HDG " + g1000Heading.value.toFixed(0) + "°"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Slider { id: g1000Vsi; Layout.fillWidth: true; from: -3000; to: 3000; stepSize: 100; value: appBridge.garminG1000PfdState.vsi; onMoved: window.updateG1000Pfd() }
                                        Slider { id: g1000Heading; Layout.fillWidth: true; from: 0; to: 359; value: appBridge.garminG1000PfdState.heading; onMoved: window.updateG1000Pfd() }
                                        Text { text: "BARO " + g1000Baro.value.toFixed(2) + " inHg"; color: "#d7e2e8"; font.pixelSize: 8 }
                                        Text { text: "SLIP " + g1000Slip.value.toFixed(2); color: "#d7e2e8"; font.pixelSize: 8 }
                                        Slider { id: g1000Baro; Layout.fillWidth: true; from: 26; to: 33; stepSize: 0.01; value: appBridge.garminG1000PfdState.baro; onMoved: window.updateG1000Pfd() }
                                        Slider { id: g1000Slip; Layout.fillWidth: true; from: -1; to: 1; stepSize: 0.05; value: appBridge.garminG1000PfdState.slip; onMoved: window.updateG1000Pfd() }
                                    }
                                    Item { visible: appBridge.garminTrainerDevice === "g1000-pfd"; Layout.fillHeight: true }
                                    SectionLabel { visible: appBridge.garminTrainerDevice === "g1000-mfd"; text: "MFD PAGE SELECT" }
                                    GridLayout {
                                        visible: appBridge.garminTrainerDevice === "g1000-mfd"
                                        columns: 2; Layout.fillWidth: true; rowSpacing: 4; columnSpacing: 4
                                        Repeater {
                                            model: ["MAP","FLIGHT PLAN","DIRECT TO","EIS","NEAREST","CHECKLIST","TRAFFIC"]
                                            PrimaryButton {
                                                Layout.fillWidth: true; text: modelData
                                                onClicked: appBridge.selectG1000MfdPage(modelData)
                                            }
                                        }
                                    }
                                    SectionLabel { text: "G1000 HARD KEYS / KNOBS" }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 3; rowSpacing: 4; columnSpacing: 4
                                        Repeater {
                                            model: ["DIRECT TO","FPL","PROC","MENU","CDI","BARO+","BARO-","HDG+","HDG-"]
                                            PrimaryButton {
                                                Layout.fillWidth: true; text: modelData
                                                onClicked: appBridge.pressG1000Control(modelData)
                                            }
                                        }
                                    }
                                    SectionLabel { text: "SOFTKEYS" }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 4; rowSpacing: 4; columnSpacing: 4
                                        Repeater {
                                            model: 12
                                            PrimaryButton {
                                                Layout.fillWidth: true
                                                text: "SK" + (index + 1)
                                                onClicked: appBridge.pressG1000Control("SOFTKEY" + index)
                                            }
                                        }
                                    }
                                    Text {
                                        text: "BARO " + Number(appBridge.garminG1000State.baro_inhg).toFixed(2) +
                                              " inHg · HDG BUG " + appBridge.garminG1000State.heading_bug + "° · CDI " +
                                              appBridge.garminG1000State.cdi_source + "\\n" + appBridge.garminG1000State.message
                                        color: "#9bc6bd"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: "Original FlightGear G1000 SVG page artwork and GDU 1040 XML control map. Simulator state is local to this trainer."
                                        color: "#d3b06d"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }

                        Rectangle {
                            visible: appBridge.garminTrainerDevice === "gma1347"
                            Layout.fillWidth: true; Layout.fillHeight: true
                            color: "#0c141c"; border.color: "#2b414c"; radius: 8
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 16; spacing: 16
                                ColumnLayout {
                                    Layout.preferredWidth: 430; Layout.fillHeight: true; spacing: 6
                                    SectionLabel { text: "GMA 1347 · ORIGINAL 3D MODEL" }
                                    View3D {
                                        id: gma1347Viewport
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        environment: SceneEnvironment {
                                            backgroundMode: SceneEnvironment.Color
                                            clearColor: "#18232c"
                                            antialiasingMode: SceneEnvironment.MSAA
                                            antialiasingQuality: SceneEnvironment.High
                                        }
                                        Node {
                                            Loader3D {
                                                id: gma1347ModelLoader
                                                asynchronous: true
                                                visible: status === Loader3D.Ready
                                                source: appBridge.garminTrainerAssets.gma1347SceneUrl || ""
                                            }
                                        }
                                        PerspectiveCamera {
                                            position: Qt.vector3d(0.28, 0, 0)
                                            eulerRotation: Qt.vector3d(0, 90, 0)
                                            fieldOfView: 42
                                            clipNear: 0.001
                                            clipFar: 5
                                        }
                                        DirectionalLight {
                                            eulerRotation: Qt.vector3d(-20, 90, 0)
                                            brightness: 2.5
                                            castsShadow: false
                                        }
                                        DirectionalLight {
                                            eulerRotation: Qt.vector3d(20, -90, 0)
                                            brightness: 0.8
                                            castsShadow: false
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.LeftButton
                                            onClicked: function(mouse) {
                                                var hit = gma1347Viewport.pick(mouse.x, mouse.y)
                                                if (hit && hit.objectHit)
                                                    appBridge.activateGma1347Mesh(String(hit.objectHit.objectName))
                                            }
                                        }
                                    }
                                    Text {
                                        text: "Original GMA1347.ac geometry · " +
                                              appBridge.garminTrainerAssets.gma1347MeshObjects + " mesh objects · " +
                                              appBridge.garminTrainerAssets.gma1347FaceCount + " faces · original texture atlas"
                                        color: "#8198a5"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
                                    SectionLabel { text: "AUDIO SELECTION / INTERCOM" }
                                    Text {
                                        text: "Toggle a physical key; the LED state mirrors the trainer selection."
                                        color: "#879faa"; font.pixelSize: 9; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        columns: 4; rowSpacing: 8; columnSpacing: 8
                                    Repeater {
                                        model: [
                                            {label:"COM 1 MIC",key:"com1mic"},{label:"COM 2 MIC",key:"com2mic"},
                                            {label:"COM 3 MIC",key:"com3mic"},{label:"COM 1 MON",key:"com1"},
                                            {label:"COM 2 MON",key:"com2"},{label:"COM 3 MON",key:"com3"},
                                            {label:"COM 1/2",key:"com12"},{label:"TEL",key:"tel"},
                                            {label:"PA",key:"pa"},{label:"SPEAKER",key:"speaker"},
                                            {label:"MARKER MUTE",key:"marker_mute"},{label:"DME",key:"dme"},
                                            {label:"ADF",key:"adf"},{label:"AUX",key:"aux"},
                                            {label:"MAN SQ",key:"mansq"},{label:"PILOT",key:"pilot"},
                                            {label:"COPILOT",key:"copilot"},{label:"PLAY",key:"play"},
                                            {label:"HI SENS",key:"high_sens"}
                                        ]
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.fillHeight: true
                                            radius: 6
                                            color: appBridge.garminGmaState[modelData.key] ? "#1c4b40" : "#17232c"
                                            border.color: appBridge.garminGmaState[modelData.key] ? "#63b89a" : "#344852"
                                            ColumnLayout {
                                                anchors.centerIn: parent; spacing: 3
                                                Text { text: modelData.label; color: "#dce7ec"; font.pixelSize: 9; font.bold: true }
                                                Text {
                                                    text: appBridge.garminGmaState[modelData.key] ? "ON" : "OFF"
                                                    color: appBridge.garminGmaState[modelData.key] ? "#7be0b4" : "#8b9ca4"
                                                    font.pixelSize: 8; font.bold: true
                                                }
                                            }
                                            MouseArea { anchors.fill: parent; onClicked: appBridge.toggleGma1347Control(modelData.key) }
                                        }
                                    }
                                    }
                                    Text {
                                        text: "Training-only audio routing state. No simulator sound bus or live intercom/audio hardware is controlled."
                                        color: "#d3b06d"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }

                        Text {
                            text: "TRAINING MODEL · For learning avionics controls and interpreting instrument indications. Not a certified Garmin product or operational flight instrument."
                            color: "#d3b06d"; font.pixelSize: 8; wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                }

                // OEM AVIONICS SYSTEMS LAB — source-linked, offline familiarization
                ColumnLayout {
                    objectName: "oemTrainerWorkspace"
                    visible: trainerMode === "oem"
                    Layout.margins: 18
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 9

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "COURSE LESSON" }
                        ComboBox {
                            id: oemTrainerLessonSelector
                            objectName: "oemTrainerLessonSelector"
                            Layout.preferredWidth: 300
                            model: appBridge.selectedOemTrainerCourse.lessons || []
                            textRole: "title"
                            currentIndex: appBridge.oemTrainerLessonIndex
                            onActivated: function(index) {
                                oemTrainerReveal = false
                                appBridge.selectOemTrainerLesson(index)
                            }
                        }
                        PrimaryButton {
                            text: "‹"
                            enabled: appBridge.oemTrainerLessonIndex > 0
                            onClicked: { oemTrainerReveal = false; appBridge.stepOemTrainerLesson(-1) }
                        }
                        PrimaryButton {
                            text: "›"
                            enabled: appBridge.oemTrainerLessonIndex + 1 < appBridge.oemTrainerLessonCount
                            onClicked: { oemTrainerReveal = false; appBridge.stepOemTrainerLesson(1) }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "LESSON " + (appBridge.oemTrainerLessonIndex + 1) + " / " + appBridge.oemTrainerLessonCount
                            color: "#8ba4ae"; font.pixelSize: 8
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 78
                        color: "#101b24"; border.color: "#2a414d"; radius: 7
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 10; spacing: 4
                            Text {
                                text: appBridge.selectedOemTrainerCourse.level || "OEM familiarization"
                                color: "#81b8ad"; font.pixelSize: 8; font.bold: true
                            }
                            Text {
                                text: appBridge.selectedOemTrainerCourse.description || ""
                                color: "#dce7ec"; font.pixelSize: 9
                                wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                            Text {
                                text: appBridge.selectedOemTrainerCourse.scope_warning || ""
                                color: "#d3b06d"; font.pixelSize: 8
                                wrapMode: Text.WordWrap; Layout.fillWidth: true
                                maximumLineCount: 2; elide: Text.ElideRight
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 250
                            Layout.fillHeight: true
                            color: "#101a23"; border.color: "#263b47"; radius: 8
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 9; spacing: 6
                                SectionLabel { text: "FAMILIARIZATION LESSONS" }
                                ListView {
                                    id: oemTrainerLessonList
                                    objectName: "oemTrainerLessonList"
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    clip: true; spacing: 5
                                    model: appBridge.selectedOemTrainerCourse.lessons || []
                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        width: oemTrainerLessonList.width
                                        height: 66
                                        radius: 6
                                        color: appBridge.oemTrainerLessonIndex === index ? "#1c3c42" : "#15242d"
                                        border.color: appBridge.oemTrainerLessonIndex === index ? "#4a8d83" : "#263b47"
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 3
                                            Text {
                                                text: (index + 1) + ". " + modelData.title
                                                color: "#e1ecef"; font.pixelSize: 9; font.bold: true
                                                wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                            Text { text: "Active recall"; color: "#8ba4ae"; font.pixelSize: 7 }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                oemTrainerReveal = false
                                                appBridge.selectOemTrainerLesson(index)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        ScrollView {
                            objectName: "oemTrainerLessonContent"
                            Layout.fillWidth: true; Layout.fillHeight: true
                            clip: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 9
                                Rectangle {
                                    Layout.fillWidth: true
                                    color: "#111f28"; border.color: "#2b424e"; radius: 8
                                    ColumnLayout {
                                        anchors.fill: parent; anchors.margins: 13; spacing: 7
                                        SectionLabel { text: "LEARNING OBJECTIVE" }
                                        Text {
                                            text: appBridge.selectedOemTrainerLesson.objective || ""
                                            color: "#e1ecef"; font.pixelSize: 10
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        Rectangle { Layout.fillWidth: true; height: 1; color: "#2a3d48" }
                                        SectionLabel { text: "SYSTEM BRIEFING" }
                                        Text {
                                            text: appBridge.selectedOemTrainerLesson.briefing || ""
                                            color: "#c8d8df"; font.pixelSize: 9
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        SectionLabel { text: "WHAT TO INSPECT / MAP" }
                                        Text {
                                            text: appBridge.selectedOemTrainerLesson.inspect || ""
                                            color: "#a2b6c0"; font.pixelSize: 9
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: appBridge.selectedOemTrainerCourse.display_style
                                             && appBridge.selectedOemTrainerCourse.display_style.id
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 78
                                    color: "#101b24"; border.color: "#2a414d"; radius: 7
                                    ColumnLayout {
                                        anchors.fill: parent; anchors.margins: 9; spacing: 5
                                        Text {
                                            text: "LAYOUT REFERENCE  ·  " + (appBridge.selectedOemTrainerCourse.display_style.name || "")
                                            color: "#81b8ad"; font.pixelSize: 8; font.bold: true
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 5
                                            Repeater {
                                                model: appBridge.selectedOemTrainerCourse.display_style.displays || []
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    width: Math.max(105, Math.min(205, displayRoleText.implicitWidth + 16))
                                                    height: 27; radius: 5
                                                    color: "#172a34"; border.color: "#35515d"
                                                    Text {
                                                        id: displayRoleText
                                                        anchors.centerIn: parent
                                                        text: modelData.role + (modelData.optional ? " · optional" : "")
                                                        color: "#c7d8df"; font.pixelSize: 7
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    color: "#14242d"; border.color: "#35504f"; radius: 8
                                    ColumnLayout {
                                        anchors.fill: parent; anchors.margins: 13; spacing: 7
                                        SectionLabel { text: "ACTIVE RECALL" }
                                        Text {
                                            text: appBridge.selectedOemTrainerLesson.active_recall || ""
                                            color: "#e1ecef"; font.pixelSize: 11; font.bold: true
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        PrimaryButton {
                                            Layout.fillWidth: true
                                            text: oemTrainerReveal ? "Hide answer" : "Reveal explanation"
                                            accent: true
                                            onClicked: oemTrainerReveal = !oemTrainerReveal
                                        }
                                        Text {
                                            visible: oemTrainerReveal
                                            text: appBridge.selectedOemTrainerLesson.answer || ""
                                            color: "#e2d4a8"; font.pixelSize: 9
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                        Text {
                                            visible: oemTrainerReveal
                                            text: appBridge.selectedOemTrainerLesson.verify || ""
                                            color: "#8fc5b8"; font.pixelSize: 8
                                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: "TRAINING BOUNDARY · Offline conceptual familiarization. No OEM firmware, aircraft control, certified device behavior or approved operating procedure is simulated."
                                        color: "#d3b06d"; font.pixelSize: 8; wrapMode: Text.WordWrap
                                    }
                                    PrimaryButton {
                                        text: "Open manufacturer source"
                                        enabled: (appBridge.selectedOemTrainerCourse.source_urls || []).length > 0
                                        onClicked: {
                                            var sources = appBridge.selectedOemTrainerCourse.source_urls || []
                                            if (sources.length) Qt.openUrlExternally(sources[0])
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // 6 SYSTEMS GRAPH — extracted FlightGear property references
                ColumnLayout {
                    Layout.margins: 18
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text { text: "Visual Systems Graph"; color: "#e5edf1"; font.pixelSize: 20; font.bold: true }
                            Text {
                                text: appBridge.systemGraphLoading ? "Updating dependency graph in background…" : appBridge.systemGraphSummary
                                color: appBridge.systemGraphLoading ? "#87b9ad" : "#8299a5"
                                font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                        }
                        Text { text: appBridge.systemGraphUnresolved + " unresolved inputs"; color: appBridge.systemGraphUnresolved > 0 ? "#d3a05d" : "#79b9a8"; font.pixelSize: 9 }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Text { text: "● AIRCRAFT SYSTEM SOURCE"; color: "#9bc7c0"; font.pixelSize: 8 }
                        Text { text: "● PROPERTY"; color: "#91b8d8"; font.pixelSize: 8 }
                        Text { text: "● XML TRANSFORM"; color: "#d4b47a"; font.pixelSize: 8 }
                        Text { text: "● COCKPIT INDICATION"; color: "#c5b1e2"; font.pixelSize: 8 }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        color: "#0b151d"; border.color: "#253a46"; radius: 8
                        Flickable {
                            id: graphFlick
                            anchors.fill: parent; anchors.margins: 8
                            clip: true
                            contentWidth: Math.max(width, 1080)
                            contentHeight: Math.max(height, appBridge.systemGraphHeight)
                            boundsBehavior: Flickable.StopAtBounds
                            Item {
                                width: graphFlick.contentWidth
                                height: graphFlick.contentHeight

                                // Keep the backing Canvas viewport-sized. A Canvas covering the
                                // entire virtual graph (sometimes tens of thousands of pixels tall)
                                // created enormous intermediate textures on the ROCK 5B.
                                Canvas {
                                    id: graphCanvas
                                    x: graphFlick.contentX
                                    y: graphFlick.contentY
                                    width: graphFlick.width
                                    height: graphFlick.height
                                    onXChanged: requestPaint()
                                    onYChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.save()
                                        ctx.translate(-x, -y)
                                        var ns = appBridge.systemGraphNodes
                                        var es = appBridge.systemGraphEdges
                                        var nodeById = Object.create(null)
                                        for (var n = 0; n < ns.length; ++n)
                                            nodeById[ns[n].id] = ns[n]

                                        // Draw exact-reference connections, but skip rows outside the viewport.
                                        ctx.lineWidth = 2
                                        ctx.strokeStyle = "#557d80"
                                        ctx.beginPath()
                                        for (var i = 0; i < es.length; ++i) {
                                            var fromNode = nodeById[es[i].from]
                                            var toNode = nodeById[es[i].to]
                                            if (!fromNode || !toNode) continue
                                            if (Math.max(fromNode.y, toNode.y) + 84 < y || Math.min(fromNode.y, toNode.y) > y + height) continue
                                            ctx.moveTo(fromNode.x + fromNode.width, fromNode.y + fromNode.height / 2)
                                            ctx.lineTo(toNode.x, toNode.y + toNode.height / 2)
                                        }
                                        ctx.stroke()
                                        ctx.fillStyle = "#84bbb0"
                                        for (var k = 0; k < es.length; ++k) {
                                            var target = nodeById[es[k].to]
                                            if (!target || target.y + target.height < y || target.y > y + height) continue
                                            var ax = target.x, ay = target.y + target.height / 2
                                            ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(ax - 8, ay - 4); ctx.lineTo(ax - 8, ay + 4); ctx.closePath(); ctx.fill()
                                        }

                                        function wrapped(text, tx, ty, maxWidth, lineHeight, maxLines) {
                                            var words = String(text || "").replace(/\n/g, " · ").split(/\s+/)
                                            var line = "", lines = 0
                                            for (var w = 0; w < words.length; ++w) {
                                                var candidate = line ? line + " " + words[w] : words[w]
                                                if (line && ctx.measureText(candidate).width > maxWidth) {
                                                    ctx.fillText(line, tx, ty + lines * lineHeight)
                                                    lines++
                                                    if (lines >= maxLines) return
                                                    line = words[w]
                                                } else line = candidate
                                            }
                                            if (line && lines < maxLines) ctx.fillText(line, tx, ty + lines * lineHeight)
                                        }
                                        // Draw only visible node cards. No per-node QML delegates.
                                        for (var j = 0; j < ns.length; ++j) {
                                            var node = ns[j]
                                            if (node.y + node.height < y || node.y > y + height) continue
                                            var fill = node.kind === "system" ? "#193733" :
                                                       node.kind === "property" ? "#1b3244" :
                                                       node.kind === "transform" ? "#413421" : "#322843"
                                            var stroke = node.kind === "system" ? "#4f8a7f" :
                                                         node.kind === "property" ? "#5785a5" :
                                                         node.kind === "transform" ? "#a98b54" : "#8972a9"
                                            var label = node.kind === "system" ? "#9bc7c0" :
                                                        node.kind === "property" ? "#91b8d8" :
                                                        node.kind === "transform" ? "#d4b47a" : "#c5b1e2"
                                            ctx.fillStyle = fill
                                            ctx.fillRect(node.x, node.y, node.width, node.height)
                                            ctx.strokeStyle = stroke
                                            ctx.lineWidth = 1
                                            ctx.strokeRect(node.x + 0.5, node.y + 0.5, node.width - 1, node.height - 1)
                                            ctx.fillStyle = label
                                            ctx.font = "bold 7px sans-serif"
                                            ctx.fillText(node.kind.toUpperCase(), node.x + 8, node.y + 15)
                                            ctx.fillStyle = "#e0e9ed"
                                            ctx.font = "bold 10px sans-serif"
                                            wrapped(node.title, node.x + 8, node.y + 31, node.width - 16, 12, 1)
                                            ctx.fillStyle = "#9aafb9"
                                            ctx.font = "7px sans-serif"
                                            wrapped(node.detail, node.x + 8, node.y + 46, node.width - 16, 10, 3)
                                        }
                                        ctx.restore()
                                    }
                                    Connections {
                                        target: appBridge
                                        function onSystemGraphChanged() { graphCanvas.requestPaint() }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        preventStealing: false
                                        onClicked: function(mouse) {
                                            var px = mouse.x + graphCanvas.x
                                            var py = mouse.y + graphCanvas.y
                                            var nodes = appBridge.systemGraphNodes
                                            for (var i = nodes.length - 1; i >= 0; --i) {
                                                var node = nodes[i]
                                                if (px >= node.x && px <= node.x + node.width &&
                                                    py >= node.y && py <= node.y + node.height) {
                                                    if (node.componentId !== "") appBridge.selectComponent(node.componentId)
                                                    break
                                                }
                                            }
                                        }
                                    }
                                }
                                Text {
                                    x: graphFlick.contentX
                                    y: graphFlick.contentY
                                    width: graphFlick.width
                                    height: graphFlick.height
                                    visible: appBridge.systemGraphNodes.length === 0
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: "No cockpit property graph yet.\nLoad an aircraft and import its panel XML to extract instrument inputs."
                                    color: "#8299a5"; font.pixelSize: 11
                                }
                            }
                        }
                    }
                    Text {
                        text: "Edges represent exact XML property references and detected transformation chains. An input without a matching writer is left unresolved rather than inventing a physical connection."
                        color: "#718994"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }

                // 7 LIVE PREVIEW — read-only UDP telemetry subscription
                ColumnLayout {
                    Layout.margins: 18
                    spacing: 11
                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text { text: "Live FlightGear Preview"; color: "#e5edf1"; font.pixelSize: 20; font.bold: true }
                            Text {
                                text: "Read-only property telemetry · localhost UDP · no simulator controls are written."
                                color: "#8299a5"; font.pixelSize: 9
                            }
                        }
                        Rectangle {
                            radius: 5; color: appBridge.liveConnected ? "#183c32" : "#3a3020"
                            border.color: appBridge.liveConnected ? "#3e8b72" : "#8e7041"
                            implicitWidth: 118; implicitHeight: 28
                            Row {
                                anchors.centerIn: parent; spacing: 7
                                Rectangle { width: 7; height: 7; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: appBridge.liveConnected ? "#61d4a4" : "#d3a05d" }
                                Text { text: appBridge.liveConnected ? "CONNECTED" : "LISTENING"; color: "#e1e9e8"; font.pixelSize: 8; font.bold: true }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 76
                        color: "#121f28"; border.color: "#2c424d"; radius: 8
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 13; spacing: 12
                            Rectangle { width: 35; height: 35; radius: 8; color: "#1a343b"
                                Text { anchors.centerIn: parent; text: "↔"; color: "#9dd2c8"; font.pixelSize: 18 }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 3
                                Text { text: appBridge.liveStatus; color: "#dce7eb"; font.pixelSize: 11; font.bold: true }
                                Text {
                                    text: appBridge.livePacketCount + " packets received · " + appBridge.liveChannelCount + " channels · UDP 5621"
                                    color: "#849aa5"; font.pixelSize: 8
                                }
                            }
                            PrimaryButton {
                                text: "Prepare FlightGear protocol"
                                accent: true
                                onClicked: appBridge.prepareLiveProtocol()
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 96
                        color: "#101a23"; border.color: "#263b47"; radius: 8
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 12; spacing: 6
                            SectionLabel { text: "FLIGHTGEAR LAUNCH ARGUMENT" }
                            Text {
                                text: appBridge.liveLaunchArg
                                color: "#c8d6dd"; font.pixelSize: 10
                                font.family: "monospace"; wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }
                            Text {
                                text: appBridge.liveProtocolPath !== ""
                                      ? "Protocol installed: " + appBridge.liveProtocolPath
                                      : "Prepare the managed output protocol, then restart FlightGear with this argument."
                                color: "#82b6a9"; font.pixelSize: 8
                                wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "CANONICAL AVIONICS STATE" }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "Read-only · normalized · quality-aware"
                            color: "#718a97"; font.pixelSize: 8
                        }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3; columnSpacing: 7; rowSpacing: 7
                        Repeater {
                            model: ["airspeed", "altitude", "vertical_speed", "groundspeed",
                                    "heading", "indicated_heading", "indicated_altitude",
                                    "engine0_rpm", "engine0_mp_inhg"]
                            delegate: Rectangle {
                                required property string modelData
                                property var signalValue: appBridge.liveAvionicsState.values
                                                          ? appBridge.liveAvionicsState.values[modelData] : null
                                Layout.fillWidth: true; Layout.preferredHeight: 54
                                radius: 6
                                color: "#111f28"
                                border.color: signalValue && signalValue.quality === "valid" ? "#35574f" : "#4a3e35"
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 7; spacing: 2
                                    Text {
                                        text: signalValue ? signalValue.label : modelData.replace("_", " ")
                                        color: "#8ca4ae"; font.pixelSize: 8
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 5
                                        Text {
                                            text: signalValue && signalValue.value !== null
                                                  ? Number(signalValue.value).toFixed(1) : "—"
                                            color: signalValue && signalValue.quality === "valid" ? "#e6f1ed" : "#8f8276"
                                            font.pixelSize: 14; font.bold: true; Layout.fillWidth: true
                                        }
                                        Text {
                                            text: signalValue ? signalValue.unit : ""
                                            color: "#82a99f"; font.pixelSize: 7
                                        }
                                        Text {
                                            text: signalValue ? signalValue.quality.toUpperCase() : "UNAVAILABLE"
                                            color: signalValue && signalValue.quality === "valid" ? "#82b6a9" : "#c49a76"
                                            font.pixelSize: 6
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        text: appBridge.liveAvionicsState.age_seconds !== null
                              ? "Snapshot age: " + Number(appBridge.liveAvionicsState.age_seconds).toFixed(2) + " s · FlightGear source properties retained per signal"
                              : "Waiting for first FlightGear packet · no values are synthesized"
                        color: "#718a97"; font.pixelSize: 8; Layout.fillWidth: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "LIVE AIRCRAFT CHANNELS" }
                        Item { Layout.fillWidth: true }
                        Text { text: "Values update from FlightGear packets"; color: "#718a97"; font.pixelSize: 8 }
                    }
                    GridLayout {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        columns: 4; columnSpacing: 8; rowSpacing: 8
                        Repeater {
                            model: appBridge.liveTelemetry
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; Layout.preferredHeight: 78
                                radius: 7; color: "#13232c"; border.color: modelData.available ? "#35574f" : "#263945"
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4
                                    Text { text: modelData.name; color: "#8ca4ae"; font.pixelSize: 8; elide: Text.ElideRight; Layout.fillWidth: true }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: modelData.display; color: modelData.available ? "#e6f1ed" : "#647b87"; font.pixelSize: 17; font.bold: true; Layout.fillWidth: true }
                                        Text { text: modelData.unit; color: "#82a99f"; font.pixelSize: 8 }
                                    }
                                }
                            }
                        }
                    }
                }
                // 8 LIVERY STUDIO — vector-first MGA registration editor
                RowLayout {
                    Layout.margins: 18
                    spacing: 14

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "#0b151d"
                        border.color: "#2b414d"
                        radius: 9

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 13
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "PA-28 LIVERY TEXTURE"; color: "#dfe9ed"; font.pixelSize: 11; font.bold: true }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: appBridge.liveryWidth + " × " + appBridge.liveryHeight + " px"
                                    color: "#7e9aa5"; font.pixelSize: 8
                                }
                            }
                            ScrollView {
                                id: liveryScroll
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: Math.max(width, liveryTexturePreview.width)
                                contentHeight: Math.max(height, liveryTexturePreview.height)
                                Image {
                                    id: liveryTexturePreview
                                    width: Math.min(660, liveryScroll.width - 12)
                                    height: width
                                    source: appBridge.liveryPreviewUrl
                                    cache: false
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                    MouseArea {
                                        id: liveryDragArea
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        preventStealing: true
                                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                        property real lastX: 0
                                        property real lastY: 0
                                        onPressed: function(mouse) {
                                            lastX = mouse.x
                                            lastY = mouse.y
                                        }
                                        onPositionChanged: function(mouse) {
                                            if (!pressed || liveryTexturePreview.width <= 0)
                                                return
                                            var scaleX = appBridge.liveryWidth / liveryTexturePreview.width
                                            var scaleY = appBridge.liveryHeight / liveryTexturePreview.height
                                            var dx = Math.round((mouse.x - lastX) * scaleX)
                                            var dy = Math.round((mouse.y - lastY) * scaleY)
                                            if (dx !== 0)
                                                appBridge.updateLiveryXOffset(appBridge.liveryXOffset + dx)
                                            if (dy !== 0)
                                                appBridge.updateLiveryYOffset(appBridge.liveryYOffset + dy)
                                            lastX = mouse.x
                                            lastY = mouse.y
                                        }
                                    }
                                }
                            }
                            Text {
                                text: "Full UV texture preview · both fuselage registration decals update together"
                                color: "#6d8794"; font.pixelSize: 8
                                wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 390
                        Layout.fillHeight: true
                        color: "#111e27"
                        border.color: "#2a414d"
                        radius: 9

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 13
                            clip: true
                            contentWidth: width
                            contentHeight: liveryControls.implicitHeight + 12

                            ColumnLayout {
                                id: liveryControls
                                width: parent.width
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "Livery Editor"; color: "#e5edf1"; font.pixelSize: 19; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    PrimaryButton { text: "Open texture"; onClicked: liveryOpenDialog.open() }
                                }
                                SectionLabel { text: "SOURCE TEXTURE · READ-ONLY UNTIL APPLY" }
                                Text {
                                    text: appBridge.liverySourcePath
                                    color: "#839aa6"; font.pixelSize: 8
                                    wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                }
                                Rectangle { Layout.fillWidth: true; height: 1; color: "#2a3d48" }

                                SectionLabel { text: "REGISTRATION DECAL" }
                                Text { text: "Call sign"; color: "#8fa5b0"; font.pixelSize: 9 }
                                TextField {
                                    id: liveryCallSignField
                                    Layout.fillWidth: true
                                    text: appBridge.liveryCallSign
                                    color: "#e3edf1"; font.pixelSize: 12
                                    maximumLength: 10
                                    background: Rectangle { color: "#0b151d"; radius: 5; border.color: "#35505d" }
                                    onEditingFinished: appBridge.updateLiveryCallSign(text)
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "Vertical offset"; color: "#8fa5b0"; font.pixelSize: 9 }
                                    Item { Layout.fillWidth: true }
                                    Text { text: appBridge.liveryYOffset + " px"; color: "#d4e2e7"; font.pixelSize: 9 }
                                }
                                Slider {
                                    id: liveryYSlider
                                    Layout.fillWidth: true
                                    from: -24; to: 24; stepSize: 1
                                    value: appBridge.liveryYOffset
                                    onMoved: appBridge.updateLiveryYOffset(Math.round(value))
                                }
                                Text { text: "Negative raises the call sign toward the purple stripe."; color: "#687f8b"; font.pixelSize: 8 }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "Horizontal offset"; color: "#8fa5b0"; font.pixelSize: 9 }
                                    Item { Layout.fillWidth: true }
                                    Text { text: appBridge.liveryXOffset + " px"; color: "#d4e2e7"; font.pixelSize: 9 }
                                }
                                Slider {
                                    id: liveryXSlider
                                    Layout.fillWidth: true
                                    from: -40; to: 40; stepSize: 1
                                    value: appBridge.liveryXOffset
                                    onMoved: appBridge.updateLiveryXOffset(Math.round(value))
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "Letter size"; color: "#8fa5b0"; font.pixelSize: 9 }
                                    Item { Layout.fillWidth: true }
                                    Text { text: appBridge.liveryFontSize + " px"; color: "#d4e2e7"; font.pixelSize: 9 }
                                }
                                Slider {
                                    id: liveryFontSlider
                                    Layout.fillWidth: true
                                    from: 24; to: 44; stepSize: 1
                                    value: appBridge.liveryFontSize
                                    onMoved: appBridge.updateLiveryFontSize(Math.round(value))
                                }

                                Text { text: "Decal color"; color: "#8fa5b0"; font.pixelSize: 9 }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 7
                                    PrimaryButton { text: "MGA Purple"; accent: true; onClicked: appBridge.updateLiveryColor("#42337E") }
                                    PrimaryButton { text: "White"; onClicked: appBridge.updateLiveryColor("#FFFFFF") }
                                    PrimaryButton { text: "Black"; onClicked: appBridge.updateLiveryColor("#181818") }
                                }
                                Text { text: appBridge.liveryColor; color: "#7f98a4"; font.pixelSize: 8 }

                                Rectangle { Layout.fillWidth: true; height: 1; color: "#2a3d48" }
                                SectionLabel { text: "VECTOR DECAL MASTER" }
                                Text {
                                    text: "The two registration marks are generated as real SVG path outlines, not raster text. The Foundry stores the reusable master."
                                    color: "#9aadb7"; font.pixelSize: 8
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: appBridge.liveryFoundryPath !== "" ? appBridge.liveryFoundryPath : appBridge.liveryVectorPath
                                    color: "#819da8"; font.pixelSize: 7
                                    wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                }
                                Text {
                                    text: appBridge.foundryStatus
                                    color: "#85b5a9"; font.pixelSize: 8
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true
                                }

                                PrimaryButton {
                                    Layout.fillWidth: true
                                    text: "Reset livery adjustments"
                                    onClicked: {
                                        appBridge.resetLiveryAdjustments()
                                        liveryCallSignField.text = appBridge.liveryCallSign
                                        liveryYSlider.value = appBridge.liveryYOffset
                                        liveryXSlider.value = appBridge.liveryXOffset
                                        liveryFontSlider.value = appBridge.liveryFontSize
                                    }
                                }
                                PrimaryButton {
                                    Layout.fillWidth: true
                                    text: "Export PNG texture…"
                                    accent: true
                                    onClicked: liverySaveDialog.open()
                                }
                                PrimaryButton {
                                    Layout.fillWidth: true
                                    text: "Apply to PA-28 aircraft"
                                    onClicked: appBridge.applyLiveryToAircraft()
                                }
                                PrimaryButton {
                                    Layout.fillWidth: true
                                    text: "Open Flight Asset Foundry"
                                    onClicked: appBridge.launchAssetFoundry()
                                }
                                Text {
                                    text: appBridge.liveryStatus
                                    color: "#c4d2d9"; font.pixelSize: 8
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: "Apply creates a timestamped backup beside the original PNG before replacing it. Export PNG… never changes aircraft files."
                                    color: "#6e8793"; font.pixelSize: 8
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

            

                // 9 MOD INTEGRATIONS — shared FlightGear property feeds with one tab per add-on/system.
                Flickable {
                    clip: true
                    contentWidth: width
                    contentHeight: modIntegrationsColumn.implicitHeight + 44
                    ColumnLayout {
                        id: modIntegrationsColumn
                        x: 24; y: 20
                        width: parent.width - 48
                        spacing: 13

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "Mod Integrations"; color: "#edf3f6"; font.pixelSize: 22; font.bold: true }
                            Text {
                                text: "A shared systems dashboard for FlightGear add-ons. Data is sourced from the running simulator or local add-on configuration; unavailable fields remain blank."
                                color: "#8da3b1"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            PrimaryButton { text: "ENGINE / ELECTRICAL"; accent: modScreen === "Engine"; onClicked: modScreen = "Engine" }
                            PrimaryButton { text: "FDLAS"; accent: modScreen === "FDLAS"; onClicked: modScreen = "FDLAS" }
                            PrimaryButton { text: "WEATHER RADAR"; accent: modScreen === "Weather Radar"; onClicked: modScreen = "Weather Radar" }
                            PrimaryButton { text: "RED GRIFFIN ATC"; accent: modScreen === "Red Griffin ATC"; onClicked: { modScreen = "Red Griffin ATC"; appBridge.refreshRedGriffinStatus() } }
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                radius: 5
                                color: appBridge.liveConnected ? "#183c32" : "#3a3020"
                                border.color: appBridge.liveConnected ? "#3e8b72" : "#8e7041"
                                implicitWidth: 112; implicitHeight: 26
                                Text {
                                    anchors.centerIn: parent
                                    text: appBridge.liveConnected ? "TELEMETRY LIVE" : "NO LIVE FEED"
                                    color: "#e1e9e8"; font.pixelSize: 7; font.bold: true
                                }
                            }
                        }

                        StackLayout {
                            objectName: "modIntegrationScreens"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 560
                            currentIndex: window.modScreenIndex()

                            // ENGINE / FUEL / ELECTRICAL
                            Flickable {
                                objectName: "modScreenEngine"
                                clip: true
                                contentWidth: width
                                contentHeight: engineSystemsColumn.implicitHeight + 24
                                ColumnLayout {
                                    id: engineSystemsColumn
                                    width: parent.width
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true; spacing: 3
                                            Text { text: "Engine, fuel & electrical flow"; color: "#dfe9ed"; font.pixelSize: 17; font.bold: true }
                                            Text {
                                                text: "FlightGear engine[0] / engine[1], fuel tanks, and the common electrical property tree. The actual aircraft model decides which channels exist."
                                                color: "#8198a6"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                        }
                                        PrimaryButton { text: "PREPARE TELEMETRY"; accent: true; onClicked: appBridge.prepareLiveProtocol() }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        radius: 8
                                        color: "#101b24"
                                        border.color: "#2b414d"
                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 7
                                            SectionLabel { text: "SYSTEM FLOW · LIVE INDICATIONS" }
                                            Text {
                                                text: "Generic energy path · actual fuel, engine, propeller and electrical connections depend on the selected aircraft model."
                                                color: "#8da3b1"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                TelemetryMetricCard { signalKey: "fuel_total_gal_us"; titleOverride: "FUEL"; decimals: 1 }
                                                Text { text: "→"; color: "#83b7aa"; font.pixelSize: 16 }
                                                TelemetryMetricCard { signalKey: "engine0_fuel_flow_gph"; titleOverride: "METERED FLOW"; decimals: 1 }
                                                Text { text: "→"; color: "#83b7aa"; font.pixelSize: 16 }
                                                TelemetryMetricCard { signalKey: "engine0_rpm"; titleOverride: "ENGINE"; decimals: 0 }
                                                Text { text: "→"; color: "#83b7aa"; font.pixelSize: 16 }
                                                TelemetryMetricCard { signalKey: "engine0_prop_rpm"; titleOverride: "PROP RPM"; decimals: 0 }
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                TelemetryMetricCard { signalKey: "electrical_battery_supplier"; titleOverride: "BATTERY SUPPLIER"; decimals: 2 }
                                                Text { text: "→"; color: "#83b7aa"; font.pixelSize: 16 }
                                                TelemetryMetricCard { signalKey: "electrical_alternator_supplier"; titleOverride: "ALTERNATOR"; decimals: 2 }
                                                Text { text: "→"; color: "#83b7aa"; font.pixelSize: 16 }
                                                TelemetryMetricCard { signalKey: "electrical_bus_essential"; titleOverride: "ESSENTIAL BUS"; decimals: 2 }
                                                Text { text: "→"; color: "#83b7aa"; font.pixelSize: 16 }
                                                TelemetryMetricCard { signalKey: "electrical_bus_avionics"; titleOverride: "AVIONICS BUS"; decimals: 2 }
                                            }
                                        }
                                    }

                                    SectionLabel { text: "ENGINE 1 · PISTON / TURBINE / PROPULSION" }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 4; columnSpacing: 7; rowSpacing: 7
                                        TelemetryMetricCard { signalKey: "engine0_rpm"; titleOverride: "Engine 1 RPM"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine0_mp_inhg"; titleOverride: "Manifold pressure"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine0_fuel_flow_gph"; titleOverride: "Fuel flow"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "engine0_fuel_flow_pph"; titleOverride: "Fuel mass flow"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine0_oil_pressure_psi"; titleOverride: "Oil pressure"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine0_oil_temp_degf"; titleOverride: "Oil temperature"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine0_cht_degf"; titleOverride: "Cylinder head temp"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine0_egt_degf"; titleOverride: "Exhaust gas temp"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine0_n1"; titleOverride: "N1"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine0_n2"; titleOverride: "N2"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine0_epr"; titleOverride: "Engine pressure ratio"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "engine0_running"; titleOverride: "Engine running"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "engine0_starter"; titleOverride: "Starter"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "engine0_cranking"; titleOverride: "Cranking"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "engine0_prop_rpm"; titleOverride: "Propeller RPM"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine0_prop_torque"; titleOverride: "Propeller torque"; decimals: 1 }
                                    }

                                    SectionLabel { text: "ENGINE 2 · MULTI-ENGINE AIRCRAFT" }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 4; columnSpacing: 7; rowSpacing: 7
                                        TelemetryMetricCard { signalKey: "engine1_rpm"; titleOverride: "Engine 2 RPM"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine1_mp_inhg"; titleOverride: "Manifold pressure"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine1_fuel_flow_gph"; titleOverride: "Fuel flow"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "engine1_oil_pressure_psi"; titleOverride: "Oil pressure"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine1_oil_temp_degf"; titleOverride: "Oil temperature"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine1_cht_degf"; titleOverride: "Cylinder head temp"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine1_egt_degf"; titleOverride: "Exhaust gas temp"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine1_n1"; titleOverride: "N1"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine1_n2"; titleOverride: "N2"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "engine1_running"; titleOverride: "Engine running"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "engine1_prop_rpm"; titleOverride: "Propeller RPM"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "engine1_prop_torque"; titleOverride: "Propeller torque"; decimals: 1 }
                                    }

                                    SectionLabel { text: "FUEL QUANTITY" }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3; columnSpacing: 7
                                        TelemetryMetricCard { signalKey: "fuel_total_gal_us"; titleOverride: "Total fuel"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "fuel_tank0_gal_us"; titleOverride: "Fuel tank 1"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "fuel_tank1_gal_us"; titleOverride: "Fuel tank 2"; decimals: 2 }
                                    }

                                    SectionLabel { text: "ELECTRICAL · SUPPLIERS, BUS LOADS & SWITCH STATES" }
                                    Text {
                                        text: "FlightGear's electrical graph reports propagated bus/output state. The built-in model does not provide a universal, detailed battery-voltage or amp-hour model; this dashboard does not invent one."
                                        color: "#a89175"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 4; columnSpacing: 7; rowSpacing: 7
                                        TelemetryMetricCard { signalKey: "electrical_battery_switch"; titleOverride: "Battery master"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "electrical_generator0_switch"; titleOverride: "Generator switch"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "electrical_avionics_switch"; titleOverride: "Avionics master"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "electrical_battery_supplier"; titleOverride: "Battery supplier state"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "electrical_alternator_supplier"; titleOverride: "Alternator supplier state"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "electrical_bus_essential"; titleOverride: "Essential bus"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "electrical_bus_avionics"; titleOverride: "Avionics bus"; decimals: 2 }
                                        TelemetryMetricCard { signalKey: "electrical_starter_output"; titleOverride: "Starter output"; decimals: 2 }
                                    }
                                    Text {
                                        text: "Property provenance: /engines/engine[n], /consumables/fuel, /controls/electric, /systems/electrical. A displayed dash means the selected aircraft does not expose that channel, the protocol is not prepared, or the feed is not connected."
                                        color: "#718a97"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                }
                            }

                            // FDLAS
                            Flickable {
                                objectName: "modScreenFdlas"
                                clip: true
                                contentWidth: width
                                contentHeight: fdlasColumn.implicitHeight + 24
                                ColumnLayout {
                                    id: fdlasColumn
                                    width: parent.width
                                    spacing: 10
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true; spacing: 3
                                            Text { text: "Flight Dynamics & Loads Analysis"; color: "#dfe9ed"; font.pixelSize: 17; font.bold: true }
                                            Text {
                                                text: "Live FDLAS detector summary from the installed mga-fdlas add-on, plus the last recorded landing and takeoff."
                                                color: "#8198a6"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                        }
                                        PrimaryButton { text: "OPEN RECORDINGS"; onClicked: appBridge.openFdlasRecordings() }
                                        PrimaryButton { text: "FDLAS README"; onClicked: appBridge.openModDocumentation("fdlas") }
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 4; columnSpacing: 7; rowSpacing: 7
                                        TelemetryMetricCard { signalKey: "fdlas_phase"; titleOverride: "Flight phase" }
                                        TelemetryMetricCard { signalKey: "fdlas_recording"; titleOverride: "Recording"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "fdlas_samples"; titleOverride: "Samples written"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "fdlas_peak_normal_g"; titleOverride: "Peak normal load"; decimals: 2; validSignalKey: "fdlas_peak_normal_g_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_normal_g"; titleOverride: "Normal load"; decimals: 2; validSignalKey: "fdlas_normal_g_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_longitudinal_g"; titleOverride: "Longitudinal load"; decimals: 2; validSignalKey: "fdlas_longitudinal_g_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_lateral_g"; titleOverride: "Lateral load"; decimals: 2; validSignalKey: "fdlas_lateral_g_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_roll_rate_dps"; titleOverride: "Roll rate"; decimals: 1; validSignalKey: "fdlas_roll_rate_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_pitch_rate_dps"; titleOverride: "Pitch rate"; decimals: 1; validSignalKey: "fdlas_pitch_rate_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_yaw_rate_dps"; titleOverride: "Yaw rate"; decimals: 1; validSignalKey: "fdlas_yaw_rate_valid" }
                                    }
                                    SectionLabel { text: "LAST LANDING" }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 4; columnSpacing: 7
                                        TelemetryMetricCard { signalKey: "fdlas_landing_valid"; titleOverride: "Landing captured"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "fdlas_landing_peak_g"; titleOverride: "Peak normal G"; decimals: 2; validSignalKey: "fdlas_landing_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_landing_sink_fpm"; titleOverride: "Touchdown sink"; decimals: 0; validSignalKey: "fdlas_landing_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_landing_bounces"; titleOverride: "Bounces"; decimals: 0; validSignalKey: "fdlas_landing_valid" }
                                    }
                                    SectionLabel { text: "LAST TAKEOFF" }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 3; columnSpacing: 7
                                        TelemetryMetricCard { signalKey: "fdlas_takeoff_valid"; titleOverride: "Takeoff captured"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "fdlas_takeoff_distance_ft"; titleOverride: "Ground roll"; decimals: 0; validSignalKey: "fdlas_takeoff_valid" }
                                        TelemetryMetricCard { signalKey: "fdlas_takeoff_liftoff_kt"; titleOverride: "Lift-off IAS"; decimals: 1; validSignalKey: "fdlas_takeoff_valid" }
                                    }
                                    Text {
                                        text: "FDLAS records at its configured rate to ~/.fgfs/Export/fdlas. Panel Studio receives only the summary over the 10 Hz read-only UDP feed. A missing valid flag is shown as unavailable, never as zero."
                                        color: "#718a97"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                }
                            }

                            // WEATHER RADAR
                            Flickable {
                                objectName: "modScreenRadar"
                                clip: true
                                contentWidth: width
                                contentHeight: radarColumn.implicitHeight + 24
                                ColumnLayout {
                                    id: radarColumn
                                    width: parent.width
                                    spacing: 10
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true; spacing: 3
                                            Text { text: "MGA Weather Radar"; color: "#dfe9ed"; font.pixelSize: 17; font.bold: true }
                                            Text {
                                                text: "Mirrors the running mga-wxradar add-on state. The radar PPI and its sweep controls remain rendered inside FlightGear."
                                                color: "#8198a6"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                        }
                                        PrimaryButton { text: "RADAR README"; onClicked: appBridge.openModDocumentation("weather-radar") }
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 4; columnSpacing: 7; rowSpacing: 7
                                        TelemetryMetricCard { signalKey: "wxradar_mode"; titleOverride: "Mode" }
                                        TelemetryMetricCard { signalKey: "wxradar_source"; titleOverride: "Weather source type" }
                                        TelemetryMetricCard { signalKey: "wxradar_range_nm"; titleOverride: "Range"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "wxradar_tilt_deg"; titleOverride: "Tilt"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "wxradar_gain_db"; titleOverride: "Gain"; decimals: 1 }
                                        TelemetryMetricCard { signalKey: "wxradar_live_regions"; titleOverride: "Live weather regions"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "wxradar_sweeps"; titleOverride: "Completed sweeps"; decimals: 0 }
                                        TelemetryMetricCard { signalKey: "wxradar_visible"; titleOverride: "Radar window visible"; boolDisplay: true }
                                        TelemetryMetricCard { signalKey: "wxradar_bad_cells"; titleOverride: "Rejected instructor cells"; decimals: 0 }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; radius: 7; color: "#111f28"; border.color: "#2d424d"
                                        implicitHeight: 62
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 3
                                            SectionLabel { text: "LIVE RADAR STATUS" }
                                            Text {
                                                text: {
                                                    var v = appBridge.liveAvionicsState.values || ({})
                                                    var st = v.wxradar_status
                                                    return st && st.quality === "valid" ? String(st.value) : "No radar status property received."
                                                }
                                                color: "#d5e0e4"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                            Text {
                                                text: {
                                                    var v = appBridge.liveAvionicsState.values || ({})
                                                    var st = v.wxradar_weather_source
                                                    return st && st.quality === "valid" ? "Weather provider: " + String(st.value) : "Weather provider not reported."
                                                }
                                                color: "#879ba6"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                        }
                                    }
                                    Text {
                                        text: "A green/live FlightGear source and an amber synthetic instructor-cell source are different data classes. Panel Studio displays the add-on state; it does not claim the instructor cells are real weather."
                                        color: "#a89175"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                }
                            }

                            // RED GRIFFIN ATC
                            Flickable {
                                objectName: "modScreenRedGriffin"
                                clip: true
                                contentWidth: width
                                contentHeight: griffinColumn.implicitHeight + 24
                                ColumnLayout {
                                    id: griffinColumn
                                    width: parent.width
                                    spacing: 10
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true; spacing: 3
                                            Text { text: "Red Griffin ATC integration"; color: "#dfe9ed"; font.pixelSize: 17; font.bold: true }
                                            Text {
                                                text: "Reads the local RedGriffinATC-config.xml created/maintained by the launcher. Configuration is not proof that the external ATC plugin is running."
                                                color: "#8198a6"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                            }
                                        }
                                        PrimaryButton { text: "REFRESH"; onClicked: appBridge.refreshRedGriffinStatus() }
                                        PrimaryButton { text: "OPEN CONFIG"; enabled: appBridge.redGriffinStatus.found; onClicked: appBridge.openRedGriffinConfig() }
                                    }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: 2; columnSpacing: 8; rowSpacing: 8
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.preferredHeight: 82
                                            color: "#111f28"; border.color: appBridge.redGriffinStatus.readable ? "#35574f" : "#4a3e35"; radius: 7
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 11; spacing: 5
                                                SectionLabel { text: "CONFIGURATION" }
                                                Text {
                                                    text: appBridge.redGriffinStatus.status || "UNKNOWN"
                                                    color: appBridge.redGriffinStatus.readable ? "#82b6a9" : "#c49a76"
                                                    font.pixelSize: 17; font.bold: true
                                                }
                                                Text { text: appBridge.redGriffinStatus.message || ""; color: "#9aabb3"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.preferredHeight: 82
                                            color: "#111f28"; border.color: "#2d424d"; radius: 7
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 11; spacing: 5
                                                SectionLabel { text: "CONFIG FILE" }
                                                Text {
                                                    text: appBridge.redGriffinStatus.path || "—"
                                                    color: "#c6d3d9"; font.pixelSize: 8; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                                }
                                                Text { text: appBridge.redGriffinStatus.modified || "Not found"; color: "#8299a5"; font.pixelSize: 8 }
                                            }
                                        }
                                        TelemetryMetricCard { signalKey: "fdlas_phase"; titleOverride: "Flight phase (FlightGear feed)" }
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.preferredHeight: 74
                                            color: "#111f28"; border.color: "#2d424d"; radius: 7
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 9; spacing: 3
                                                SectionLabel { text: "CALLSIGN" }
                                                Text { text: appBridge.redGriffinStatus.callsign || "—"; color: "#e6f1ed"; font.pixelSize: 18; font.bold: true }
                                                Text { text: "Configured value"; color: "#8299a5"; font.pixelSize: 7 }
                                            }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.preferredHeight: 74
                                            color: "#111f28"; border.color: "#2d424d"; radius: 7
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 9; spacing: 3
                                                SectionLabel { text: "AIRCRAFT TYPE" }
                                                Text { text: appBridge.redGriffinStatus.aircraft_type || "—"; color: "#e6f1ed"; font.pixelSize: 14; font.bold: true; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                                Text { text: "Configured value · not runtime telemetry"; color: "#8299a5"; font.pixelSize: 7 }
                                            }
                                        }
                                    }
                                    Text {
                                        text: "Red Griffin ATC's configuration file is the only integration surface found in this repository. Live controller state, radio traffic, and voice/network status are not claimed until an API or simulator property contract is identified."
                                        color: "#a89175"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }
                }
}

            Rectangle {
                Layout.fillWidth: true; height: 29
                color: "#0d161e"; border.color: "#1d2b36"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 15; anchors.rightMargin: 15
                    Text { text: appBridge.status; color: "#8297a4"; font.pixelSize: 8; Layout.fillWidth: true; elide: Text.ElideRight }
                    Text { text: appBridge.dirty ? "UNSAVED" : "PSIR 0.2  ·  FOUNDRY · SOURCE READ-ONLY"; color: appBridge.dirty ? "#d3a05d" : "#65978d"; font.pixelSize: 8; font.bold: true }
                }
            }
        }
    }

    Dialog {
        id: trainerDialog
        modal: true
        anchors.centerIn: parent
        width: 480
        title: "Active recall · Primary instruments"
        standardButtons: Dialog.Close
        ColumnLayout {
            anchors.fill: parent; spacing: 10
            Text { text: "Which instrument primarily displays aircraft pitch and bank attitude?"; color: "#dce7ec"; wrapMode: Text.WordWrap; Layout.fillWidth: true; font.pixelSize: 13 }
            Repeater {
                model: ["Altimeter","Attitude indicator","Airspeed indicator","Vertical speed indicator"]
                delegate: PrimaryButton {
                    Layout.fillWidth: true
                    text: modelData
                    onClicked: trainerResult.text = modelData === "Attitude indicator" ?
                        "Correct. It displays pitch and bank attitude relative to the horizon." :
                        "Not quite. Recall which instrument references the aircraft's orientation to the horizon."
                }
            }
            Text { id: trainerResult; text: "Choose an answer to check your recall."; color: "#85c2b4"; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true }
        }
    }

    Connections {
        target: appBridge
        function onSelectedComponentChanged() {
            componentName.text = appBridge.selectedComponent.name || ""
            componentFamily.text = appBridge.selectedComponent.family || ""
            compX.text = appBridge.selectedComponent.x !== undefined ? String(appBridge.selectedComponent.x) : ""
            compY.text = appBridge.selectedComponent.y !== undefined ? String(appBridge.selectedComponent.y) : ""
            compW.text = appBridge.selectedComponent.width !== undefined ? String(appBridge.selectedComponent.width) : ""
            compH.text = appBridge.selectedComponent.height !== undefined ? String(appBridge.selectedComponent.height) : ""
            compUnit.text = appBridge.selectedComponent.unit || ""
            compProp.text = appBridge.selectedComponent.propertyPath || ""
            compSource.text = appBridge.selectedComponent.sourceFile || ""
            compDesc.text = appBridge.selectedComponent.description || ""
        }
        function onProjectChanged() {
            // Keep the inspector in sync with data changes caused by undo/redo or loading.
            componentName.text = appBridge.selectedComponent.name || ""
            componentFamily.text = appBridge.selectedComponent.family || ""
            compX.text = appBridge.selectedComponent.x !== undefined ? String(appBridge.selectedComponent.x) : ""
            compY.text = appBridge.selectedComponent.y !== undefined ? String(appBridge.selectedComponent.y) : ""
            compW.text = appBridge.selectedComponent.width !== undefined ? String(appBridge.selectedComponent.width) : ""
            compH.text = appBridge.selectedComponent.height !== undefined ? String(appBridge.selectedComponent.height) : ""
            compUnit.text = appBridge.selectedComponent.unit || ""
            compProp.text = appBridge.selectedComponent.propertyPath || ""
            compSource.text = appBridge.selectedComponent.sourceFile || ""
            compDesc.text = appBridge.selectedComponent.description || ""
        }
        function onLiveryChanged() {
            if (liveryCallSignField.text !== appBridge.liveryCallSign)
                liveryCallSignField.text = appBridge.liveryCallSign
            liveryYSlider.value = appBridge.liveryYOffset
            liveryXSlider.value = appBridge.liveryXOffset
            liveryFontSlider.value = appBridge.liveryFontSize
        }
    }
}
