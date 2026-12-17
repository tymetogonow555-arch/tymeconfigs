import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Services.Mpris
import "../services"

Rectangle {
    id: card

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder

    readonly property MprisPlayer player: MediaAudioService.activePlayer

    function fmtTime(sec) {
        const s = Math.max(0, Math.floor(sec || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return `${m}:${String(r).padStart(2, "0")}`;
    }

    Flickable {
        id: mixerFlick
        anchors.fill: parent
        anchors.margins: 14
        contentWidth: width
        contentHeight: mixerCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: mixerCol
            width: mixerFlick.width
            spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "󰎆  Media & PipeWire Mixer"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: Theme.primary
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: MediaAudioService.players.length > 1
                text: "Next Player ›"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.secondary
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const len = MediaAudioService.players.length;
                        if (len > 0)
                            MediaAudioService.manualPlayerIndex = (MediaAudioService.manualPlayerIndex + 1) % len;
                    }
                }
            }
        }

        // Active MPRIS Player Card + Scrubber
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.04)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 42; Layout.preferredHeight: 42; radius: 8
                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                        clip: true
                        Image {
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: card.player?.trackArtUrl ?? ""
                            visible: status === Image.Ready
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !(card.player?.trackArtUrl)
                            text: "󰝚"
                            font.family: Theme.fontFamily
                            font.pixelSize: 20
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: card.player ? (card.player.trackTitle || "Unknown Track") : "No Media Playing"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                            color: Theme.fg
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: card.player ? (card.player.trackArtist || card.player.identity || "") : "Start Spotify, browser, or tyme_player"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Theme.fgMuted
                        }
                    }

                    RowLayout {
                        spacing: 6
                        Rectangle {
                            Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13; color: Qt.rgba(1,1,1,0.08)
                            Text { anchors.centerIn: parent; text: "󰒮"; font.family: Theme.fontFamily; color: Theme.fg }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: if (card.player?.canGoPrevious) card.player.previous()
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 15; color: Theme.primary
                            Text {
                                anchors.centerIn: parent
                                text: card.player?.playbackState === MprisPlaybackState.Playing ? "󰏤" : "󰐊"
                                font.family: Theme.fontFamily
                                color: "#0d1117"
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: if (card.player?.canTogglePlaying) card.player.togglePlaying()
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13; color: Qt.rgba(1,1,1,0.08)
                            Text { anchors.centerIn: parent; text: "󰒭"; font.family: Theme.fontFamily; color: Theme.fg }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: if (card.player?.canGoNext) card.player.next()
                            }
                        }
                    }
                }

                // Track Scrubber
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: card.fmtTime(card.player?.position ?? 0)
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        color: Theme.fgMuted
                    }
                    Slider {
                        id: scrubber
                        Layout.fillWidth: true
                        from: 0
                        to: Math.max(1, card.player?.length ?? 1)
                        value: pressed ? value : (card.player?.position ?? 0)
                        enabled: !!(card.player && card.player.canSeek && card.player.length > 0)
                        onMoved: {
                            if (card.player && card.player.canSeek)
                                card.player.position = value;
                        }
                    }
                    Text {
                        text: card.fmtTime(card.player?.length ?? 0)
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        color: Theme.fgMuted
                    }
                }
            }
        }

        // Master Volume Slider
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 7
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
                Text {
                    anchors.centerIn: parent
                    text: MediaAudioService.muted ? "" : ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    color: MediaAudioService.muted ? Theme.danger : Theme.primary
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: MediaAudioService.toggleMute()
                }
            }
            Text {
                text: "Master"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.bold: true
                color: Theme.fg
            }
            Slider {
                Layout.fillWidth: true
                from: 0
                to: 1.4
                value: MediaAudioService.volume
                onMoved: MediaAudioService.setVolume(value)
            }
            Text {
                Layout.preferredWidth: 36
                horizontalAlignment: Text.AlignRight
                text: `${Math.round(MediaAudioService.volume * 100)}%`
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.secondary
            }
        }

        // Microphone Volume + Input Device Selector
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 7
                    color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.16)
                    Text {
                        anchors.centerIn: parent
                        text: MediaAudioService.sourceMuted ? "" : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: MediaAudioService.sourceMuted ? Theme.danger : Theme.tertiary
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: MediaAudioService.toggleSourceMute()
                    }
                }
                Text {
                    text: "Mic"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: Theme.fg
                }
                Slider {
                    Layout.fillWidth: true
                    from: 0
                    to: 1.4
                    value: MediaAudioService.sourceVolume
                    onMoved: MediaAudioService.setSourceVolume(value)
                }
                Text {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    text: `${Math.round(MediaAudioService.sourceVolume * 100)}%`
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.tertiary
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Choose Mic:"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: Theme.fgMuted
                }

                Text {
                    visible: MediaAudioService.sources.length === 0
                    text: "No microphones detected"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    color: Theme.fgMuted
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 5
                visible: MediaAudioService.sources.length > 0
                Repeater {
                    model: MediaAudioService.sources
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: MediaAudioService.source && MediaAudioService.source.id === modelData.id
                        visible: !(modelData.name && modelData.name.indexOf(".monitor") !== -1)
                        height: 24
                        width: Math.min(220, micLbl.implicitWidth + 16)
                        radius: 6
                        clip: true
                        color: active ? Theme.tertiary : (micHover.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: active ? Theme.tertiary : Theme.glassMutedBorder
                        Text {
                            id: micLbl
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: (active ? "● " : "") + (modelData.description || modelData.name || "Mic")
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.bold: active
                            color: active ? "#0d1117" : Theme.fg
                        }
                        MouseArea {
                            id: micHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MediaAudioService.setAudioSource(modelData)
                        }
                    }
                }
            }
        }

        // Per-Application PipeWire Stream Sliders
        ListView {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(48, contentHeight)
            interactive: false
            clip: true
            spacing: 4
            model: MediaAudioService.streams

            Text {
                visible: MediaAudioService.streams.length === 0
                anchors.centerIn: parent
                text: "No active per-app PipeWire playback streams"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.fgMuted
            }

            delegate: Rectangle {
                required property var modelData
                width: ListView.view.width
                height: 30
                radius: 8
                color: Qt.rgba(1, 1, 1, 0.035)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6

                    Text {
                        text: modelData?.audio?.muted ? "" : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: modelData?.audio?.muted ? Theme.danger : Theme.secondary
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: MediaAudioService.toggleStreamMute(modelData)
                        }
                    }

                    Text {
                        Layout.preferredWidth: 96
                        elide: Text.ElideRight
                        text: MediaAudioService.streamLabel(modelData)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.fg
                    }

                    Slider {
                        Layout.fillWidth: true
                        from: 0
                        to: 1.4
                        value: modelData?.audio?.volume ?? 1.0
                        onMoved: MediaAudioService.setStreamVolume(modelData, value)
                    }

                    Text {
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        text: `${Math.round((modelData?.audio?.volume ?? 0) * 100)}%`
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.fgMuted
                    }
                }
            }
        }
        }
    }
}
