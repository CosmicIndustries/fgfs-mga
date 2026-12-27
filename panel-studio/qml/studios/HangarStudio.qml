import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Hangar Studio: the garage. Pick a plane, paint it, put it beside another real build, and see the numbers
// change before you fly. Only real configurations and published numbers, each with its source.
Rectangle {
    id: root
    objectName: "hangarStudio"
    color: "#0a1118"
    property string keyA: hangarBridge.types.length ? hangarBridge.types[0].key : ""
    property string keyB: hangarBridge.types.length > 1 ? hangarBridge.types[1].key : ""
    property var sheetA: keyA ? hangarBridge.sheetFor(keyA) : ({})
    property var sheetB: keyB ? hangarBridge.sheetFor(keyB) : ({})
    property var rows: (keyA && keyB) ? hangarBridge.compare(keyA, keyB) : []
    property string message: ""

    function fmt(v, unit) { return (v === null || v === undefined) ? "not published" : (Number(v).toLocaleString(Qt.locale("en_US"), "f", v % 1 ? 1 : 0) + " " + unit) }

    component BuildCard: Card {
        id: bc
        property var sheet: ({})
        property string which: "A"
        property alias liveryBox: lb
        signal picked(string key)
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        title: which === "A" ? "YOUR BUILD" : "COMPARE WITH"
        ComboBox {
            Layout.fillWidth: true
            model: hangarBridge.types
            textRole: "title"
            currentIndex: { for (var i = 0; i < hangarBridge.types.length; ++i) if (hangarBridge.types[i].key === bc.sheet.key) return i; return -1 }
            onActivated: bc.picked(hangarBridge.types[currentIndex].key)
        }
        Text { text: bc.sheet.installed ? "Installed: " + bc.sheet.set_file : "Not installed on this computer: book numbers only"
               color: bc.sheet.installed ? "#6e8593" : "#d5a45d"; font.pixelSize: 9; elide: Text.ElideMiddle; Layout.fillWidth: true }
        Value { label: "Engine (flight model)"; value: {
                    var e = (bc.sheet.fdm && bc.sheet.fdm.engines) || []; var s = []
                    for (var i = 0; i < e.length; ++i) s.push((e[i].name || e[i].kind) + (e[i].hp ? ", " + e[i].hp + " hp" : ""))
                    return s.length ? s.join("; ") : "not read" } }
        Value { label: "Propeller (flight model)"; value: {
                    var p = (bc.sheet.fdm && bc.sheet.fdm.props) || []; var s = []
                    for (var i = 0; i < p.length; ++i) s.push(p[i].kind + (p[i].diameter_in ? ", " + p[i].diameter_in + " in" : "") + (p[i].blades ? ", " + p[i].blades + " blades" : ""))
                    return s.length ? s.join("; ") : "not read" } }
        Value { label: "Flight model file"; value: bc.sheet.fdm && bc.sheet.fdm.source ? bc.sheet.fdm.fdm + ": " + bc.sheet.fdm.source : "—" }
        RowLayout {
            visible: bc.which === "A"
            spacing: 8
            Text { text: "Paint"; color: "#8197a4"; font.pixelSize: 10; Layout.preferredWidth: 150 }
            ComboBox {
                id: lb
                Layout.fillWidth: true
                model: [{name: "Its default paint", file: ""}].concat(bc.sheet.liveries || [])
                textRole: "name"
            }
        }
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
                Text { text: "Hangar Studio"; color: "#edf3f6"; font.pixelSize: 23; font.bold: true }
                Text { text: "Pick your plane, paint it, line it up against another real build, and see the numbers before you fly. " +
                             "Real configurations and published figures only."; color: "#8da3b1"; font.pixelSize: 11; wrapMode: Text.WordWrap
                       width: page.width }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                BuildCard { id: cardA; sheet: root.sheetA; which: "A"; onPicked: (k) => root.keyA = k }
                BuildCard { id: cardB; sheet: root.sheetB; which: "B"; onPicked: (k) => root.keyB = k }
            }
            Card {
                title: "THE NUMBERS"
                Layout.fillWidth: true
                note: "Book figures come from fgfs-mga's fleet specs (launcher/fleet-specs/fleet-specs.json), each with its source; hover a figure " +
                      "to see it. Engine power is what the installed flight model flies. Power and wing loading are worked out at maximum weight."
                Column {
                    spacing: 4
                    Row {
                        spacing: 14
                        Text { width: 230; text: ""; }
                        Text { width: 170; text: root.sheetA.title || ""; color: "#81d1c4"; font.pixelSize: 10; font.bold: true; elide: Text.ElideRight }
                        Text { width: 170; text: root.sheetB.title || ""; color: "#adbdc7"; font.pixelSize: 10; font.bold: true; elide: Text.ElideRight }
                        Text { text: "CHANGE"; color: "#78909e"; font.pixelSize: 9; font.bold: true }
                    }
                    Repeater {
                        model: root.rows
                        delegate: Row {
                            spacing: 14
                            Text { width: 230; text: modelData.label; color: "#8197a4"; font.pixelSize: 11 }
                            Text { width: 170; text: root.fmt(modelData.a, modelData.unit); color: "#e5edf2"; font.pixelSize: 11
                                   ToolTip.visible: ma1.containsMouse && modelData.source_a !== ""; ToolTip.text: modelData.source_a
                                   MouseArea { id: ma1; anchors.fill: parent; hoverEnabled: true } }
                            Text { width: 170; text: root.fmt(modelData.b, modelData.unit); color: "#e5edf2"; font.pixelSize: 11
                                   ToolTip.visible: ma2.containsMouse && modelData.source_b !== ""; ToolTip.text: modelData.source_b
                                   MouseArea { id: ma2; anchors.fill: parent; hoverEnabled: true } }
                            Text {
                                text: modelData.delta == null ? "" : (modelData.delta > 0 ? "+" : "") + modelData.delta + " " + modelData.unit
                                color: modelData.delta == null || modelData.delta === 0 || modelData.better === "none" ? "#adc0cb"
                                     : ((modelData.delta > 0) === (modelData.better === "higher")) ? "#6fbf9a" : "#e07b6f"
                                font.pixelSize: 11; font.bold: true
                            }
                        }
                    }
                }
            }
            Card {
                title: "FLY THIS BUILD"
                Layout.fillWidth: true
                note: "Starts fgfs-mga with your build and paint, without the launcher window."
                RowLayout {
                    spacing: 10
                    Btn { text: "Fly " + (root.sheetA.title || ""); accent: true; enabled: !!root.sheetA.installed && !!root.sheetA.word
                          onClicked: root.message = hangarBridge.fly(root.keyA, cardA.liveryBox.currentIndex > 0 ? cardA.liveryBox.model[cardA.liveryBox.currentIndex].file : "") }
                    Text { text: root.message; color: "#81d1c4"; font.pixelSize: 10; objectName: "hangarMessage" }
                }
            }
        }
    }
}
