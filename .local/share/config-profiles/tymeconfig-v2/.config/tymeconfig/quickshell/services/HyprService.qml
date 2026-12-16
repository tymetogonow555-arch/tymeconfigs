pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property var workspaces: Hyprland.workspaces
    readonly property var toplevels: Hyprland.toplevels
    readonly property var monitors: Hyprland.monitors
    readonly property HyprlandWorkspace focusedWorkspace: Hyprland.focusedWorkspace
    readonly property HyprlandToplevel activeToplevel: Hyprland.activeToplevel

    readonly property int activeWsId: focusedWorkspace?.id ?? 1

    function isOccupied(wsId) {
        for (const ws of workspaces.values) {
            if (ws.id === wsId) {
                return (ws.toplevels?.values?.length ?? 0) > 0;
            }
        }
        return false;
    }

    function focusWorkspace(wsId) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${wsId} })`);
    }

    function cycleWorkspace(delta) {
        const next = Math.max(1, activeWsId + delta);
        focusWorkspace(next);
    }

    function focusWindow(toplevel) {
        if (!toplevel) return;
        const addr = toplevel.lastIpcObject?.address || ("0x" + toplevel.address);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr}" })`);
    }

    function closeWindow(toplevel) {
        if (!toplevel) return;
        const addr = toplevel.lastIpcObject?.address || ("0x" + toplevel.address);
        Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${addr}" })`);
    }

    function appGlyph(cls) {
        const c = (cls || "").toLowerCase();
        if (c.includes("kitty") || c.includes("alacritty") || c.includes("foot")) return "";
        if (c.includes("chrome") || c.includes("chromium")) return "";
        if (c.includes("firefox")) return "󰈹";
        if (c.includes("thunar") || c.includes("dolphin") || c.includes("nautilus")) return "";
        if (c.includes("nvim") || c.includes("vim") || c.includes("code")) return "";
        if (c.includes("discord") || c.includes("vesktop")) return "";
        if (c.includes("spotify")) return "";
        if (c.includes("steam") || c.includes("cs2")) return "";
        return "";
    }

    Component.onCompleted: {
        Hyprland.refreshWorkspaces();
        Hyprland.refreshMonitors();
        Hyprland.refreshToplevels();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name;
            if (n.endsWith("v2")) return;
            if (n.includes("workspace") || n === "focusedmon") {
                Hyprland.refreshWorkspaces();
                Hyprland.refreshMonitors();
            }
            if (n.includes("window") || n === "activewindow" || n === "changefloatingmode" || n === "fullscreen") {
                Hyprland.refreshToplevels();
                Hyprland.refreshWorkspaces();
            }
        }
    }
}
