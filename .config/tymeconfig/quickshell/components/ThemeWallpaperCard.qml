import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: card

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder

    property var wallpapers: []

    Process {
        id: scanProc
        running: true
        command: ["sh", "-c", `DIR="${Theme.homeDir}/.config/tymeconfig/images"; [ -d "$DIR" ] || DIR="${Theme.homeDir}/.local/share/config-profiles/tymeconfigs/.config/hypr/images"; find -L "$DIR" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) | sort`]
        stdout: StdioCollector {
            onStreamFinished: {
                card.wallpapers = text.trim().split("\n").filter(Boolean);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "󰏘  Live Theme & Wallpapers"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: Theme.primary
            }
            Item { Layout.fillWidth: true }
            Text {
                text: Theme.themeName
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.secondary
            }
        }

        // Accent Swatches (Synced across Hyprland, Quickshell, Kitty, tymevim)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: [
                    { key: "blue", label: "Dodger Blue", hex: "#1e90ff" },
                    { key: "green", label: "Cyber Emerald", hex: "#00e676" },
                    { key: "purple", label: "Neon Violet", hex: "#a855f7" },
                    { key: "red", label: "Crimson", hex: "#ff2e4c" },
                    { key: "wall", label: "Matugen", hex: "#58a6ff" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isSel: Theme.themeKey === modelData.key
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 9
                    color: isSel
                        ? Qt.rgba(Qt.color(modelData.hex).r, Qt.color(modelData.hex).g, Qt.color(modelData.hex).b, 0.25)
                        : Qt.rgba(1, 1, 1, 0.05)
                    border.width: isSel ? 1.5 : 1
                    border.color: isSel ? modelData.hex : Theme.glassMutedBorder

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5
                        Rectangle {
                            Layout.preferredWidth: 10; Layout.preferredHeight: 10; radius: 5
                            color: modelData.hex
                        }
                        Text {
                            text: modelData.label.split(" ")[0]
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: isSel
                            color: Theme.fg
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Theme.applyTheme(modelData.key)
                    }
                }
            }
        }

        // Live Wallpaper Thumbnail Grid
        GridView {
            id: wallGrid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: Math.floor(width / Math.max(3, Math.floor(width / 160)))
            cellHeight: width > 650 ? 110 : 74
            model: card.wallpapers

            delegate: Item {
                required property string modelData
                width: wallGrid.cellWidth
                height: wallGrid.cellHeight

                readonly property bool isCurrent: Theme.wallpaper === modelData

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: 10
                    clip: true
                    color: Qt.rgba(1, 1, 1, 0.04)
                    border.width: isCurrent ? 2 : (thumbHover.containsMouse ? 1.2 : 0)
                    border.color: isCurrent ? Theme.primary : Theme.secondary

                    Image {
                        anchors.fill: parent
                        anchors.margins: 2
                        source: "file://" + modelData
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(200, 120)
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 18
                        color: Qt.rgba(0, 0, 0, 0.58)
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 5
                            anchors.rightMargin: 5
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: modelData.split("/").pop()
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            color: "#e6edf3"
                        }
                    }

                    MouseArea {
                        id: thumbHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Theme.applyWallpaper(modelData)
                    }
                }
            }
        }
    }
}
