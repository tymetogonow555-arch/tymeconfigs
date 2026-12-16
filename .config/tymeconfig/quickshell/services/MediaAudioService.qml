pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

Singleton {
    id: root

    // PipeWire Audio
    property list<PwNode> sinks: []
    property list<PwNode> sources: []
    property list<PwNode> streams: []

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property bool muted: !!sink?.audio?.muted
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool sourceMuted: !!source?.audio?.muted
    readonly property real sourceVolume: source?.audio?.volume ?? 0

    // MPRIS Media Players
    readonly property list<MprisPlayer> players: Mpris.players.values
    property int manualPlayerIndex: -1
    readonly property MprisPlayer activePlayer: {
        if (players.length === 0) return null;
        if (manualPlayerIndex >= 0 && manualPlayerIndex < players.length)
            return players[manualPlayerIndex];
        return players.find(p => p.playbackState === MprisPlaybackState.Playing) ?? players[0];
    }

    function setVolume(val) {
        if (sink?.ready && sink?.audio) {
            sink.audio.muted = false;
            sink.audio.volume = Math.max(0, Math.min(1.4, val));
        }
    }

    function toggleMute() {
        if (sink?.ready && sink?.audio)
            sink.audio.muted = !sink.audio.muted;
    }

    function setAudioSink(newSink) {
        if (newSink) Pipewire.preferredDefaultAudioSink = newSink;
    }

    function setAudioSource(newSource) {
        if (newSource) Pipewire.preferredDefaultAudioSource = newSource;
    }

    function setSourceVolume(val) {
        if (source?.ready && source?.audio) {
            source.audio.muted = false;
            source.audio.volume = Math.max(0, Math.min(1.4, val));
        }
    }

    function toggleSourceMute() {
        if (source?.ready && source?.audio)
            source.audio.muted = !source.audio.muted;
    }

    function setStreamVolume(stream, val) {
        if (stream?.ready && stream?.audio) {
            stream.audio.muted = false;
            stream.audio.volume = Math.max(0, Math.min(1.4, val));
        }
    }

    function toggleStreamMute(stream) {
        if (stream?.ready && stream?.audio)
            stream.audio.muted = !stream.audio.muted;
    }

    function streamLabel(stream) {
        if (!stream) return "Stream";
        return stream.properties["application.name"] || stream.properties["media.name"] || stream.description || stream.name || "App";
    }

    function refreshNodes() {
        const ns = [];
        const nsrc = [];
        const nstr = [];
        for (const node of Pipewire.nodes.values) {
            if (!node.isStream) {
                if (node.isSink) ns.push(node);
                else if (node.audio) nsrc.push(node);
            } else if (node.audio && node.isSink === false) {
                // Playback streams are sink-inputs (isStream && audio && !isSink)
                nstr.push(node);
            } else if (node.audio && node.isStream) {
                nstr.push(node);
            }
        }
        root.sinks = ns;
        root.sources = nsrc;
        root.streams = nstr;
    }

    Component.onCompleted: refreshNodes()

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() {
            root.refreshNodes();
        }
    }

    PwObjectTracker {
        objects: [root.sink, root.source, ...root.sinks, ...root.sources, ...root.streams].filter(n => n)
    }

    Timer {
        interval: 1000
        running: root.activePlayer !== null && root.activePlayer.playbackState === MprisPlaybackState.Playing
        repeat: true
        onTriggered: {
            if (root.activePlayer)
                root.activePlayer.positionChanged();
        }
    }
}
