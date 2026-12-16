pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    property var history: []
    property var activePopups: []
    property bool dnd: false

    readonly property var latestNotif: history.length > 0 ? history[0] : null
    readonly property int unreadCount: history.length

    function dismissPopup(id) {
        activePopups = activePopups.filter(n => n.id !== id);
    }

    function clearAll() {
        history = [];
        activePopups = [];
    }

    NotificationServer {
        id: server
        keepOnReload: false
        actionsSupported: true
        bodyMarkupSupported: true
        imageSupported: true

        onNotification: notif => {
            notif.tracked = true;
            const entry = {
                id: notif.id,
                appName: notif.appName || "System",
                summary: notif.summary || "",
                body: notif.body || "",
                urgency: notif.urgency,
                time: new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" }),
                raw: notif
            };
            root.history = [entry, ...root.history].slice(0, 25);

            if (!root.dnd) {
                root.activePopups = [entry, ...root.activePopups].slice(0, 4);
                const timer = Qt.createQmlObject('import QtQuick; Timer { repeat: false }', root);
                timer.interval = notif.expireTimeout > 0 ? Math.min(8000, notif.expireTimeout) : 4500;
                timer.triggered.connect(() => {
                    root.dismissPopup(entry.id);
                    timer.destroy();
                });
                timer.start();
            }
        }
    }
}
