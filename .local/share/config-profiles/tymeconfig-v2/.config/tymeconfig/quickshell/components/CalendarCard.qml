import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: card

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder

    property date viewDate: new Date()
    property string selectedDateStr: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property var monthMarked: ({})
    property var dayItems: []

    readonly property int viewYear: viewDate.getFullYear()
    readonly property int viewMonth: viewDate.getMonth() // 0-indexed
    readonly property string ymStr: `${viewYear}-${String(viewMonth + 1).padStart(2, "0")}`
    readonly property string todayStr: Qt.formatDate(new Date(), "yyyy-MM-dd")

    readonly property string calScript: `${Theme.homeDir}/.config/tymeconfig/scripts/calendar-notes.py`
    readonly property string calFallback: `${Theme.fallbackScriptsDir}/calendar-notes.py`

    function runCal(args, targetProc) {
        const quoted = args.map(a => `'${String(a).replace(/'/g, "'\\''")}'`).join(" ");
        targetProc.command = ["sh", "-c", `[ -x "${calScript}" ] && python3 "${calScript}" ${quoted} || python3 "${calFallback}" ${quoted}`];
        targetProc.running = true;
    }

    function refreshMonth() {
        runCal(["month", ymStr], monthProc);
    }

    function loadDay(dateStr) {
        selectedDateStr = dateStr;
        runCal(["get", dateStr], dayProc);
    }

    function addNote() {
        const txt = noteInput.text.trim();
        if (!txt) return;
        noteInput.text = "";
        runCal(["add", selectedDateStr, txt], dayProc);
        refreshMonth();
    }

    function toggleNote(idx) {
        runCal(["toggle", selectedDateStr, String(idx)], dayProc);
    }

    function deleteNote(idx) {
        runCal(["delete", selectedDateStr, String(idx)], dayProc);
        refreshMonth();
    }

    function buildCells() {
        const first = new Date(viewYear, viewMonth, 1);
        const startOffset = (first.getDay() + 6) % 7; // Monday = 0
        const daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate();
        const cells = [];
        for (let i = 0; i < startOffset; i++)
            cells.push({ day: 0, dateStr: "" });
        for (let d = 1; d <= daysInMonth; d++) {
            const ds = `${ymStr}-${String(d).padStart(2, "0")}`;
            cells.push({ day: d, dateStr: ds });
        }
        return cells;
    }

    readonly property var cells: buildCells()

    Component.onCompleted: {
        refreshMonth();
        loadDay(selectedDateStr);
    }

    Process {
        id: monthProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    card.monthMarked = d.dates || {};
                } catch (e) {}
            }
        }
    }

    Process {
        id: dayProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    card.dayItems = d.items || [];
                } catch (e) {}
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        // Header
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "  Calendar & Notes"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: Theme.primary
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: 6
                color: prevH.containsMouse ? Qt.rgba(1,1,1,0.12) : Qt.rgba(1,1,1,0.05)
                Text { anchors.centerIn: parent; text: "‹"; color: Theme.fg; font.pixelSize: 14 }
                MouseArea {
                    id: prevH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        card.viewDate = new Date(card.viewYear, card.viewMonth - 1, 1);
                        card.refreshMonth();
                    }
                }
            }
            Text {
                text: Qt.formatDate(card.viewDate, "MMM yyyy")
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.bold: true
                color: Theme.fg
            }
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: 6
                color: nextH.containsMouse ? Qt.rgba(1,1,1,0.12) : Qt.rgba(1,1,1,0.05)
                Text { anchors.centerIn: parent; text: "›"; color: Theme.fg; font.pixelSize: 14 }
                MouseArea {
                    id: nextH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        card.viewDate = new Date(card.viewYear, card.viewMonth + 1, 1);
                        card.refreshMonth();
                    }
                }
            }
            Rectangle {
                Layout.preferredHeight: 24; Layout.preferredWidth: todayLbl.implicitWidth + 12; radius: 6
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                Text { id: todayLbl; anchors.centerIn: parent; text: "Today"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.primary }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const now = new Date();
                        card.viewDate = now;
                        card.refreshMonth();
                        card.loadDay(card.todayStr);
                    }
                }
            }
        }

        // Weekday headers + Calendar Grid
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.preferredWidth: 218
                spacing: 4

                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    columnSpacing: 2
                    Repeater {
                        model: ["M", "T", "W", "T", "F", "S", "S"]
                        delegate: Text {
                            required property string modelData
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Theme.fgMuted
                        }
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    columnSpacing: 3
                    rowSpacing: 3

                    Repeater {
                        model: card.cells
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isBlank: modelData.day === 0
                            readonly property bool isSel: !isBlank && modelData.dateStr === card.selectedDateStr
                            readonly property bool isToday: !isBlank && modelData.dateStr === card.todayStr
                            readonly property bool hasNote: !isBlank && (card.monthMarked[modelData.dateStr] ?? 0) > 0

                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            radius: 7
                            visible: true
                            color: isBlank ? "transparent"
                                : (isSel ? Theme.primary
                                : (isToday ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                                : (cellH.containsMouse ? Qt.rgba(1,1,1,0.10) : Qt.rgba(1,1,1,0.03))))

                            Text {
                                visible: !isBlank
                                anchors.centerIn: parent
                                text: String(modelData.day)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: isSel || isToday
                                color: isSel ? "#0d1117" : Theme.fg
                            }

                            Rectangle {
                                visible: hasNote
                                width: 4; height: 4; radius: 2
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 2
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: isSel ? "#0d1117" : Theme.tertiary
                            }

                            MouseArea {
                                id: cellH
                                enabled: !isBlank
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: card.loadDay(modelData.dateStr)
                            }
                        }
                    }
                }
            }

            // Markdown Notes Pane for Selected Date
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                Text {
                    text: `Notes • ${card.selectedDateStr}`
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: Theme.secondary
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: card.dayItems

                    Text {
                        visible: card.dayItems.length === 0
                        anchors.centerIn: parent
                        text: "No events. Add one below ↓"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.fgMuted
                    }

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        height: 28
                        radius: 7
                        color: Qt.rgba(1, 1, 1, 0.04)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                text: modelData.done ? "☑" : "☐"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: modelData.done ? Theme.success : Theme.primary
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: card.toggleNote(index)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.strikeout: modelData.done
                                color: modelData.done ? Theme.fgMuted : Theme.fg
                            }

                            Text {
                                text: "×"
                                font.pixelSize: 14
                                color: Theme.danger
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: card.deleteNote(index)
                                }
                            }
                        }
                    }
                }

                // Add Note Input
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 8
                        clip: true
                        color: Qt.rgba(0, 0, 0, 0.30)
                        border.width: 1
                        border.color: noteInput.activeFocus ? Theme.primary : Theme.glassMutedBorder

                        TextInput {
                            id: noteInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: Theme.fg
                            onAccepted: card.addNote()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                text: "Quick note / event..."
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.fgMuted
                                visible: !noteInput.text
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 46; Layout.preferredHeight: 30; radius: 8
                        color: Theme.primary
                        Text {
                            anchors.centerIn: parent
                            text: "+ Add"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: "#0d1117"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.addNote()
                        }
                    }
                }
            }
        }
    }
}
