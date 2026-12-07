import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick3D
import QtQuick3D.Helpers

ApplicationWindow {
    id: window
    width: 1540
    height: 940
    minimumWidth: 1180
    minimumHeight: 760
    visible: true
    title: "Panel Studio 0.5.5"
    color: "#0a1118"

    property string activePage: "Overview"
    property string aircraftSearch: ""
    property string sourceSearch: ""
    property string catalogSearch: ""
    property bool artworkMode: true
    property int trainerIndex: 0
    property real demoPitch: 0
    property real demoBank: 0
    property bool trainerReveal: false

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

    RowLayout {
        anchors.fill: parent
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
                Text { text: "PANEL STUDIO  •  v0.5.5"; color: "#506572"; font.pixelSize: 8 }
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
                                    Text { text: "Panel Trainer is a separate learning workspace. This build includes a starter knowledge check; aircraft-specific curricula come later."; color: "#8ba1af"; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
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
                            onActivated: appBridge.import3DCockpit(currentValue)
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
                            onClicked: appBridge.import3DCockpit(appBridge.selectedModelProfileId)
                        }
                        ComboBox {
                            id: panelSelector
                            Layout.preferredWidth: 330
                            model: appBridge.panelOptions
                            textRole: "label"
                            valueRole: "path"
                            enabled: appBridge.panelOptions.length > 0 && !appBridge.panelLoading
                            displayText: appBridge.panelOptions.length > 0 ? currentText : "No 2D panel definitions"
                            onActivated: appBridge.importPanel(currentValue)
                            background: Rectangle { color: "#14232d"; radius: 6; border.color: "#304653" }
                            contentItem: Text { leftPadding: 8; text: panelSelector.displayText; color: "#cad8df"; font.pixelSize: 9; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
                        }
                        PrimaryButton { text: appBridge.panelLoading ? "Rendering…" : "Import panel"; enabled: appBridge.panelOptions.length > 0 && !appBridge.panelLoading; accent: true; onClicked: { if (appBridge.panelOptions.length > 0) appBridge.importPanel(appBridge.panelOptions[panelSelector.currentIndex].path) } }
                        ComboBox {
                            id: canvasModeSelector
                            Layout.preferredWidth: 105
                            model: ["Artwork", "Basic"]
                            currentIndex: artworkMode ? 0 : 1
                            onActivated: artworkMode = (currentIndex === 0)
                            background: Rectangle { color: "#14232d"; radius: 6; border.color: "#304653" }
                            contentItem: Text { text: "View: " + canvasModeSelector.displayText; color: "#cad8df"; font.pixelSize: 9; verticalAlignment: Text.AlignVCenter; leftPadding: 7 }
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
                    RowLayout {
                        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 0

                        // Palette
                        Rectangle {
                            Layout.preferredWidth: 176; Layout.fillHeight: true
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
                                Item { Layout.fillHeight: true }
                                Text { text: "Components are project objects. They do not overwrite aircraft-native files."; color: "#71978e"; font.pixelSize: 8; wrapMode: Text.WordWrap; Layout.fillWidth: true }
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
                                    SectionLabel { text: appBridge.cockpit3dSceneUrl !== "" ? "3D COCKPIT VIEW" : "COCKPIT CANVAS" }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: appBridge.cockpit3dSceneUrl !== "" ? appBridge.cockpit3dMeshSummary : "Drag components to position · select to inspect"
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
                                            visible: status === Image.Ready
                                        }
                                        Grid {
                                            anchors.fill: parent
                                            visible: !artworkMode || (appBridge.panelBackgroundUrl === "" && appBridge.cockpit3dSceneUrl === "")
                                            columns: Math.floor(parent.width / 24)
                                            Repeater {
                                                model: Math.floor(parent.width / 24) * Math.floor(parent.height / 24)
                                                delegate: Rectangle { width: 1; height: 1; color: "#30424c"; opacity: 0.65 }
                                            }
                                        }
                                        View3D {
                                            id: actual3DCockpitViewport
                                            anchors.fill: parent
                                            visible: artworkMode && appBridge.cockpit3dSceneUrl !== "" && appBridge.panelBackgroundUrl === ""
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
                                                    source: appBridge.cockpit3dSceneUrl
                                                }
                                            }
                                            PerspectiveCamera {
                                                id: cockpitCamera
                                                position: Qt.vector3d(-1.02, 0.54, 0.18)
                                                clipNear: 0.01
                                                clipFar: 100
                                                fieldOfView: 50
                                                Component.onCompleted: lookAt(Qt.vector3d(-1.735, 0.20, 0.0))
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
                                            OrbitCameraController {
                                                anchors.fill: parent
                                                origin: cockpitSceneRoot
                                                camera: cockpitCamera
                                                xSpeed: 0.12
                                                ySpeed: 0.12
                                            }
                                        }
                                        Repeater {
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
                                        Column {
                                            anchors.centerIn: parent
                                            visible: appBridge.components.length === 0 && appBridge.cockpit3dSceneUrl === ""
                                            spacing: 7
                                            Text { text: "EMPTY COCKPIT CANVAS"; color: "#8199a6"; font.pixelSize: 15; font.bold: true; anchors.horizontalCenter: parent.horizontalCenter }
                                            Text { text: "Add components from the palette. Importing an aircraft does not invent instruments."; color: "#607986"; font.pixelSize: 10; anchors.horizontalCenter: parent.horizontalCenter }
                                        }
                                    }
                                }
                            }
                        }

                        // Inspector
                        Rectangle {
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
                                placeholderText: "Search actual instrument XML..."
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
                                SectionLabel { text: "FLIGHTGEAR XML CATALOGUE" }
                                Item { Layout.fillWidth: true }
                                Text { text: appBridge.catalogItems.length + " definitions"; color: "#7f98a5"; font.pixelSize: 8 }
                            }
                            ListView {
                                id: catalogList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 5
                                model: appBridge.catalogItems.filter(function(item) {
                                    var needle = catalogSearch.toLowerCase()
                                    return item.name.toLowerCase().indexOf(needle) >= 0 ||
                                           item.path.toLowerCase().indexOf(needle) >= 0
                                })
                                delegate: Rectangle {
                                    width: catalogList.width
                                    height: 76
                                    radius: 7
                                    color: appBridge.catalogSelection.id === modelData.id ? "#1b3b42" : "#14232d"
                                    border.color: appBridge.catalogSelection.id === modelData.id ? "#438b80" : "#263b47"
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
                                                text: modelData.width + " × " + modelData.height +
                                                      "  ·  " + modelData.layerCount + " layers"
                                                color: "#8ca2ad"
                                                font.pixelSize: 8
                                            }
                                            Text {
                                                text: modelData.scope
                                                color: "#6d9a91"
                                                font.pixelSize: 8
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: appBridge.selectCatalogItem(modelData.id)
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
                                        text: appBridge.catalogSelection.name || "Select an instrument"
                                        color: "#e5edf1"
                                        font.pixelSize: 20
                                        font.bold: true
                                    }
                                    Text {
                                        text: appBridge.catalogSelection.path || "The catalogue is built from discovered FlightGear instrument XML definitions."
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
                                        source: appBridge.catalogSelection.previewUrl || ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !appBridge.catalogSelection.previewUrl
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
                                        text: appBridge.catalogSelection.width !== undefined ?
                                              appBridge.catalogSelection.width + " × " + appBridge.catalogSelection.height + " px" :
                                              "No definition selected"
                                        color: "#dce7ec"
                                        font.pixelSize: 13
                                        font.bold: true
                                    }
                                    Text {
                                        text: "Layers: " + (appBridge.catalogSelection.layerCount || 0) +
                                              "   Textures: " + (appBridge.catalogSelection.textureCount || 0) +
                                              "   Switches: " + (appBridge.catalogSelection.switchCount || 0)
                                        color: "#8ba1ad"
                                        font.pixelSize: 9
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: "Actions: " + (appBridge.catalogSelection.actionCount || 0) +
                                              "   Text layers: " + (appBridge.catalogSelection.textLayerCount || 0)
                                        color: "#8ba1ad"
                                        font.pixelSize: 9
                                    }
                                    SectionLabel { text: "RENDER STATUS" }
                                    Text {
                                        text: appBridge.catalogSelection.renderStatus || "Select an entry to render its XML artwork."
                                        color: "#82bdae"
                                        font.pixelSize: 9
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                    SectionLabel { text: "PROPERTY INPUTS" }
                                    Text {
                                        text: appBridge.catalogSelection.propertyPaths ?
                                              appBridge.catalogSelection.propertyPaths.join("\n") :
                                              "No absolute property paths detected"
                                        color: "#98abb5"
                                        font.pixelSize: 9
                                        wrapMode: Text.WrapAnywhere
                                        Layout.fillWidth: true
                                    }
                                    Item { Layout.fillHeight: true }
                                    PrimaryButton {
                                        Layout.fillWidth: true
                                        text: "Add actual instrument to Cockpit Studio"
                                        accent: true
                                        enabled: appBridge.catalogSelection.id !== undefined
                                        onClicked: {
                                            appBridge.addCatalogItem(appBridge.catalogSelection.id)
                                            activePage = "Cockpit Studio"
                                        }
                                    }
                                }
                            }
                            Text {
                                text: "Catalogue entries are real XML instrument definitions. Unresolved or unsupported artwork layers are reported; no generic gauge is substituted."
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
                            Text { text: "Panel Trainer"; color: "#e5edf1"; font.pixelSize: 21; font.bold: true }
                            Text {
                                text: "Study real FlightGear instrument artwork, inspect its indications, and manipulate a visual attitude model."
                                color: "#8198a5"; font.pixelSize: 10
                            }
                        }
                        Text {
                            text: appBridge.trainerInstruments.length + " visual lessons"
                            color: "#87b9ad"; font.pixelSize: 9
                        }
                    }

                    RowLayout {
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
                                            width: Math.min(parent.width - 18, parent.height - 18, 310)
                                            height: width
                                            onPaint: {
                                                var ctx = getContext("2d")
                                                var w = width, h = height, cx = w/2, cy = h/2, r = Math.min(w,h)*0.46
                                                ctx.clearRect(0, 0, w, h)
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
                                text: appBridge.systemGraphSummary
                                color: "#8299a5"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true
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
                            contentHeight: Math.max(height, appBridge.systemGraphNodes.length * 116 + 28)
                            boundsBehavior: Flickable.StopAtBounds
                            Item {
                                width: graphFlick.contentWidth
                                height: graphFlick.contentHeight
                                Canvas {
                                    id: graphCanvas
                                    anchors.fill: parent
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0,0,width,height)
                                        var ns = appBridge.systemGraphNodes
                                        var es = appBridge.systemGraphEdges
                                        ctx.lineWidth = 2
                                        for (var i=0; i<es.length; i++) {
                                            var fromNode = null, toNode = null
                                            for (var j=0; j<ns.length; j++) {
                                                if (ns[j].id === es[i].from) fromNode = ns[j]
                                                if (ns[j].id === es[i].to) toNode = ns[j]
                                            }
                                            if (!fromNode || !toNode) continue
                                            ctx.strokeStyle = "#557d80"
                                            ctx.beginPath()
                                            ctx.moveTo(fromNode.x + fromNode.width, fromNode.y + fromNode.height/2)
                                            ctx.lineTo(toNode.x, toNode.y + toNode.height/2)
                                            ctx.stroke()
                                            var ax = toNode.x, ay = toNode.y + toNode.height/2
                                            ctx.fillStyle = "#84bbb0"
                                            ctx.beginPath(); ctx.moveTo(ax,ay); ctx.lineTo(ax-8,ay-4); ctx.lineTo(ax-8,ay+4); ctx.closePath(); ctx.fill()
                                        }
                                    }
                                    Connections {
                                        target: appBridge
                                        function onSystemGraphChanged() { graphCanvas.requestPaint() }
                                    }
                                }
                                Repeater {
                                    model: appBridge.systemGraphNodes
                                    delegate: Rectangle {
                                        required property var modelData
                                        x: modelData.x; y: modelData.y
                                        width: modelData.width; height: modelData.height
                                        radius: 7
                                        color: modelData.kind === "system" ? "#193733" :
                                               modelData.kind === "property" ? "#1b3244" :
                                               modelData.kind === "transform" ? "#413421" : "#322843"
                                        border.width: 1
                                        border.color: modelData.kind === "system" ? "#4f8a7f" :
                                                       modelData.kind === "property" ? "#5785a5" :
                                                       modelData.kind === "transform" ? "#a98b54" : "#8972a9"
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 3
                                            Text {
                                                text: modelData.kind.toUpperCase()
                                                color: modelData.kind === "system" ? "#9bc7c0" :
                                                       modelData.kind === "property" ? "#91b8d8" :
                                                       modelData.kind === "transform" ? "#d4b47a" : "#c5b1e2"
                                                font.pixelSize: 7; font.bold: true
                                            }
                                            Text {
                                                text: modelData.title
                                                color: "#e0e9ed"; font.pixelSize: 9; font.bold: true
                                                elide: Text.ElideRight; Layout.fillWidth: true
                                            }
                                            Text {
                                                text: modelData.detail
                                                color: "#9aafb9"; font.pixelSize: 7
                                                wrapMode: Text.WordWrap; maximumLineCount: 3
                                                elide: Text.ElideRight; Layout.fillWidth: true
                                            }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                if (modelData.componentId !== "")
                                                    appBridge.selectComponent(modelData.componentId)
                                            }
                                        }
                                    }
                                }
                                Text {
                                    visible: appBridge.systemGraphNodes.length === 0
                                    anchors.centerIn: parent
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
                                    text: appBridge.livePacketCount + " packets received · 17 core channels · UDP 5621"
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
