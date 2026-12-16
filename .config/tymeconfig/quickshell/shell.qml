//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded

import QtQuick
import Quickshell
import Quickshell.Io
import "services"
import "components"

ShellRoot {
    id: root

    Component.onCompleted: {
        Theme;
        HyprService;
        MediaAudioService;
        SystemService;
        NotifService;
    }

    TopBar {
        activePopoutName: popouts.currentName
        onToggleDashboard: dashboard.open = !dashboard.open
        onTogglePopout: (name, centerX) => popouts.toggle(name, centerX)
        onHoverPopout: (name, centerX) => {
            if (popouts.hasOpen && popouts.currentName !== name)
                popouts.open(name, centerX);
        }
    }

    LeftDock {
        onTogglePowerMenu: powerPopup.open = !powerPopup.open
        onToggleDashboard: dashboard.open = !dashboard.open
        onTogglePopout: (name, centerX) => popouts.toggle(name, centerX)
    }

    BarPopouts {
        id: popouts
        onOpenDashboard: dashboard.open = !dashboard.open
    }

    DashboardDrawer {
        id: dashboard
    }

    PowerPopup {
        id: powerPopup
    }

    NotificationPopups {}

    IpcHandler {
        target: "dashboard"
        function toggle(): void { dashboard.open = !dashboard.open; }
        function open(): void { dashboard.open = true; }
        function close(): void { dashboard.open = false; }
    }
}
