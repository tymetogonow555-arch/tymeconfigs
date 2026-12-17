import QtQuick
import QtQuick.Layouts
import "../services"

Item {
    id: gamesHub

    property int activeGame: 0 // 0=Tetris, 1=Rubik's Cube 3D

    function focusActiveGame() {
        if (activeGame === 0) tetrisGame.forceActiveFocus();
        else rubiksGame.forceActiveFocus();
    }

    onVisibleChanged: {
        if (!visible) {
            tetrisGame.paused = true;
        } else {
            focusActiveGame();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // Games Sub-Tab Strip
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: 10
            color: Qt.rgba(1, 1, 1, 0.035)
            border.width: 1
            border.color: Theme.glassMutedBorder

            RowLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 6

                Repeater {
                    model: [
                        { idx: 0, icon: "󰛨", label: "Tetris" },
                        { idx: 1, icon: "󰆧", label: "Rubik's Cube 3D (csTimer)" }
                    ]
                    delegate: Rectangle {
                        id: gTab
                        required property var modelData
                        readonly property bool active: gamesHub.activeGame === modelData.idx

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: active
                            ? Theme.primary
                            : (gHov.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: gTab.modelData.icon
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: gTab.active ? "#0d1117" : Theme.primary
                            }
                            Text {
                                text: gTab.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: gTab.active
                                color: gTab.active ? "#0d1117" : Theme.fg
                            }
                        }

                        MouseArea {
                            id: gHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                gamesHub.activeGame = gTab.modelData.idx;
                                if (gTab.modelData.idx !== 0) tetrisGame.paused = true;
                                gamesHub.focusActiveGame();
                            }
                        }
                    }
                }
            }
        }

        TetrisGameCard {
            id: tetrisGame
            visible: gamesHub.activeGame === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        RubiksCubeCard {
            id: rubiksGame
            visible: gamesHub.activeGame === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
