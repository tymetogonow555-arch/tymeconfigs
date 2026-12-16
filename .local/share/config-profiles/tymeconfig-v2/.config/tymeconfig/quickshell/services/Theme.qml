pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || "/home/tyme"
    readonly property string stateJsonPath: `${homeDir}/.local/state/tyme-theme-v2.json`
    readonly property string themeBin: `${homeDir}/.local/bin/tyme-v2-theme`
    readonly property string switchBin: `${homeDir}/.local/bin/tyme-config-switch`
    readonly property string paletteBin: `${homeDir}/.local/bin/tyme-palette`
    readonly property string scriptsDir: `${homeDir}/.config/tymeconfig/scripts`
    readonly property string fallbackScriptsDir: `${homeDir}/.local/share/config-profiles/tymeconfig-v2/.config/tymeconfig/scripts`

    property string themeKey: "blue"
    property string themeName: "Dodger Blue"
    property color primary: "#1e90ff"
    property color secondary: "#58a6ff"
    property color tertiary: "#00d2ff"
    property color bgDeep: "#0d1117"
    property color bgCard: "#141b2a"
    property color fg: "#e6edf3"
    property color fgMuted: "#7d8590"
    property color danger: "#ff4757"
    property color warning: "#ffa502"
    property color success: "#00e676"
    property string wallpaper: ""
    property string activeProfile: "tymeconfig-v2"

    readonly property color glassBg: Qt.rgba(bgDeep.r, bgDeep.g, bgDeep.b, 0.84)
    readonly property color glassCard: Qt.rgba(bgCard.r, bgCard.g, bgCard.b, 0.78)
    readonly property color glassBorder: Qt.rgba(primary.r, primary.g, primary.b, 0.45)
    readonly property color glassMutedBorder: Qt.rgba(1, 1, 1, 0.10)

    readonly property int radiusPill: 16
    readonly property int radiusCard: 16
    readonly property string fontFamily: "JetBrainsMono Nerd Font"

    FileView {
        id: stateFile
        path: root.stateJsonPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (d.themeKey) root.themeKey = d.themeKey;
                if (d.name) root.themeName = d.name;
                if (d.primary) root.primary = d.primary;
                if (d.secondary) root.secondary = d.secondary;
                if (d.tertiary) root.tertiary = d.tertiary;
                if (d.bgDeep) root.bgDeep = d.bgDeep;
                if (d.bgCard) root.bgCard = d.bgCard;
                if (d.fg) root.fg = d.fg;
                if (d.fgMuted) root.fgMuted = d.fgMuted;
                if (d.wallpaper) root.wallpaper = d.wallpaper;
                if (d.activeProfile) root.activeProfile = d.activeProfile;
            } catch (e) {}
        }
    }

    function applyTheme(key) {
        Quickshell.execDetached([themeBin, key]);
    }

    function applyWallpaper(path) {
        Quickshell.execDetached([themeBin, "wallpaper", path]);
    }

    function openPalette() {
        Quickshell.execDetached([paletteBin]);
    }

    function switchProfile(target) {
        Quickshell.execDetached(["setsid", "-f", switchBin, target]);
    }
}
