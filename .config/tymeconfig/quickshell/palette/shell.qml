//@ pragma Env QS_NO_RELOAD_POPUP=1

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: root

    property bool open: true
    property bool switchMenuOpen: false
    property string query: ""
    property int selectedIndex: 0

    // Glassmorphic #0d1117 + #1e90ff Dodger Blue defaults (updated live from state JSON)
    property color bgBase: "#0d1117"
    property color accent: "#1e90ff"
    property color accentSoft: "#58a6ff"
    property color fgMain: "#e6edf3"
    property color fgMuted: "#7d8590"
    property string activeProfile: "tymeconfig-v2"

    readonly property string homeDir: Quickshell.env("HOME") || "/home/tyme"
    readonly property string stateJsonPath: `${homeDir}/.local/state/tyme-theme-v2.json`
    readonly property string profileStatePath: `${homeDir}/.local/state/tyme-config-profile`
    readonly property string switchBin: `${homeDir}/.local/bin/tyme-config-switch`
    readonly property string themeBin: `${homeDir}/.local/bin/tyme-v2-theme`
    readonly property string scriptsDir: `${homeDir}/.config/tymeconfig/scripts`
    readonly property string fallbackScriptsDir: `${homeDir}/.local/share/config-profiles/tymeconfig-v2/.config/tymeconfig/scripts`

    property var wallpaperItems: []

    function profileLabel(code) {
        if (code === "tymeconfig-v2") return "tymeconfig v2";
        if (code === "tymeconfigs") return "tymeconfig v1";
        if (code === "caelestiaconfigs") return "Caelestia Shell";
        return "tymeconfig v2";
    }

    function openPalette() {
        switchMenuOpen = false;
        query = "";
        selectedIndex = 0;
        themeFile.reload();
        profileFile.reload();
        wallListProc.running = true;
        open = true;
        searchInput.forceActiveFocus();
    }

    function closePalette() {
        switchMenuOpen = false;
        open = false;
    }

    function togglePalette() {
        if (open) closePalette();
        else openPalette();
    }

    function execDetached(cmd) {
        closePalette();
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function switchProfile(target) {
        closePalette();
        const bin = switchBin;
        Quickshell.execDetached(["setsid", "-f", bin, target]);
    }

    function hyprDispatch(luaExpr, fallbackCmd) {
        closePalette();
        Quickshell.execDetached(["sh", "-c", `hyprctl eval '${luaExpr}' >/dev/null 2>&1 || hyprctl dispatch ${fallbackCmd}`]);
    }

    readonly property var baseActions: [
        // Window management
        {
            id: "win-float",
            category: "Window",
            icon: "󰒄",
            title: "Toggle Window Float",
            subtitle: "Float or tile active window",
            keywords: "float tile window management",
            accentColor: "",
            run: () => hyprDispatch("hl.dispatch(hl.dsp.window.float({ action = \"toggle\" }))", "togglefloating")
        },
        {
            id: "win-pin",
            category: "Window",
            icon: "󰐃",
            title: "Toggle Window Pin",
            subtitle: "Pin active floating window across workspaces",
            keywords: "pin sticky window management",
            accentColor: "",
            run: () => hyprDispatch("hl.dispatch(hl.dsp.window.pin())", "pin")
        },
        {
            id: "win-fullscreen",
            category: "Window",
            icon: "󰊓",
            title: "Toggle Fullscreen",
            subtitle: "Fullscreen active window",
            keywords: "fullscreen maximize window",
            accentColor: "",
            run: () => hyprDispatch("hl.dispatch(hl.dsp.window.fullscreen())", "fullscreen 0")
        },
        {
            id: "win-close",
            category: "Window",
            icon: "󰅖",
            title: "Close Active Window",
            subtitle: "Gracefully close focused window",
            keywords: "close kill window quit",
            accentColor: "#ff6b81",
            run: () => hyprDispatch("hl.dispatch(hl.dsp.window.close())", "killactive")
        },
        {
            id: "win-kill",
            category: "Window",
            icon: "󰚃",
            title: "Force Kill Window (hyprctl kill)",
            subtitle: "Click any window to force kill",
            keywords: "kill force hyprctl xkill",
            accentColor: "#ff4757",
            run: () => execDetached("hyprctl kill")
        },
        {
            id: "win-shot",
            category: "Window",
            icon: "󰹑",
            title: "Region Screenshot (Satty)",
            subtitle: "Capture region and annotate/save",
            keywords: "screenshot grim slurp satty capture",
            accentColor: "",
            run: () => execDetached(`sleep 0.3 && { [ -x "${scriptsDir}/satty-shot.sh" ] && "${scriptsDir}/satty-shot.sh" || "${fallbackScriptsDir}/satty-shot.sh"; }`)
        },
        {
            id: "win-picker",
            category: "Window",
            icon: "󰈊",
            title: "Color Picker (hyprpicker)",
            subtitle: "Pick pixel color and copy hex to clipboard",
            keywords: "color picker hyprpicker hex copy",
            accentColor: "",
            run: () => execDetached("sleep 0.3 && hyprpicker -a")
        },
        {
            id: "input-scroll-click",
            category: "Input",
            icon: "󰍽",
            title: "Toggle Scroll Click",
            subtitle: "Enable/disable Mouse5 + Scroll (Up=Right, Down=Left)",
            keywords: "mouse5 scroll click toggle left right button",
            accentColor: "",
            run: () => execDetached(`[ -x "${scriptsDir}/scroll-click-toggle.sh" ] && "${scriptsDir}/scroll-click-toggle.sh" || "${fallbackScriptsDir}/scroll-click-toggle.sh"`)
        },

        // Theme switching
        {
            id: "theme-blue",
            category: "Theme",
            icon: "󰏘",
            title: "Theme: Dodger Blue",
            subtitle: "#1e90ff • Hyprland, Quickshell, Kitty & tymevim",
            keywords: "theme blue dodger 1e90ff accent color",
            accentColor: "#1e90ff",
            run: () => execDetached(`"${themeBin}" blue`)
        },
        {
            id: "theme-green",
            category: "Theme",
            icon: "󰏘",
            title: "Theme: Cyber Emerald",
            subtitle: "#00e676 • Hyprland, Quickshell, Kitty & tymevim",
            keywords: "theme green cyber emerald 00e676 accent color",
            accentColor: "#00e676",
            run: () => execDetached(`"${themeBin}" green`)
        },
        {
            id: "theme-purple",
            category: "Theme",
            icon: "󰏘",
            title: "Theme: Neon Violet",
            subtitle: "#a855f7 • Hyprland, Quickshell, Kitty & tymevim",
            keywords: "theme purple neon violet a855f7 accent color",
            accentColor: "#a855f7",
            run: () => execDetached(`"${themeBin}" purple`)
        },
        {
            id: "theme-matugen",
            category: "Theme",
            icon: "󰔎",
            title: "Theme: Matugen From Wallpaper",
            subtitle: "Generate dynamic colors from current wallpaper",
            keywords: "theme matugen auto wallpaper dynamic",
            accentColor: "",
            run: () => execDetached(`"${themeBin}" wall`)
        },

        // Wallpaper swapping
        {
            id: "wall-next",
            category: "Wallpaper",
            icon: "󰸉",
            title: "Next Wallpaper (hyprpaper)",
            subtitle: "Cycle to the next wallpaper in images/",
            keywords: "wallpaper swap next hyprpaper background",
            accentColor: "",
            run: () => execDetached(`sh -c '[ -x "${scriptsDir}/wallpaper-apply.sh" ] && "${scriptsDir}/wallpaper-apply.sh" --next || "${fallbackScriptsDir}/wallpaper-apply.sh" --next'`)
        },
        {
            id: "wall-random",
            category: "Wallpaper",
            icon: "󰒝",
            title: "Random Wallpaper (hyprpaper)",
            subtitle: "Pick a random wallpaper from images/",
            keywords: "wallpaper random shuffle hyprpaper background",
            accentColor: "",
            run: () => execDetached(`sh -c '[ -x "${scriptsDir}/wallpaper-apply.sh" ] && "${scriptsDir}/wallpaper-apply.sh" --random || "${fallbackScriptsDir}/wallpaper-apply.sh" --random'`)
        },

        // Tyme CLI tools
        {
            id: "cli-tymefetch",
            category: "Tyme CLI",
            icon: "󰍹",
            title: "Launch tymefetch",
            subtitle: "System & Rice info banner in Kitty",
            keywords: "tymefetch fetch system info cli tool",
            accentColor: "",
            run: () => execDetached("kitty --class tyme-tool --hold tymefetch")
        },
        {
            id: "cli-tymer",
            category: "Tyme CLI",
            icon: "󱎫",
            title: "Launch tymer",
            subtitle: "Terminal timer / stopwatch in Kitty",
            keywords: "tymer timer clock stopwatch cli tool",
            accentColor: "",
            run: () => execDetached("kitty --class tyme-tool -e tymer")
        },
        {
            id: "cli-mathcli",
            category: "Tyme CLI",
            icon: "󰪚",
            title: "Launch tyme-mathcli",
            subtitle: "Interactive scientific math REPL in Kitty",
            keywords: "tyme-mathcli math calculator repl cli tool",
            accentColor: "",
            run: () => execDetached("kitty --class tyme-tool -e tyme-mathcli")
        },
        {
            id: "cli-shapespeak",
            category: "Tyme CLI",
            icon: "󰆈",
            title: "Launch shapespeak",
            subtitle: "Shape cipher encoder/decoder shell in Kitty",
            keywords: "shapespeak cipher encode decode cli tool",
            accentColor: "",
            run: () => execDetached("kitty --class tyme-tool -e sh -c 'shapespeak --help 2>&1 || true; echo \"Usage: shapespeak [-ac] -e|-d <text>\"; exec fish'")
        },
        {
            id: "cli-tymevim",
            category: "Tyme CLI",
            icon: "",
            title: "Launch tymevim",
            subtitle: "Neovim IDE with synced Tyme palette",
            keywords: "tymevim nvim neovim editor cli tool",
            accentColor: "",
            run: () => execDetached("kitty -e tymevim")
        }
    ]

    readonly property var allActions: baseActions.concat(wallpaperItems)

    readonly property var filteredActions: {
        const q = query.trim().toLowerCase();
        if (!q) return allActions;
        return allActions.filter(a =>
            a.title.toLowerCase().includes(q) ||
            a.subtitle.toLowerCase().includes(q) ||
            a.category.toLowerCase().includes(q) ||
            a.keywords.toLowerCase().includes(q)
        );
    }

    onFilteredActionsChanged: {
        if (selectedIndex >= filteredActions.length)
            selectedIndex = Math.max(0, filteredActions.length - 1);
    }

    FileView {
        id: themeFile
        path: root.stateJsonPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (d.primary) root.accent = d.primary;
                if (d.secondary) root.accentSoft = d.secondary;
                if (d.activeProfile) root.activeProfile = d.activeProfile;
            } catch (e) {}
        }
    }

    FileView {
        id: profileFile
        path: root.profileStatePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const p = text().trim();
            if (p) root.activeProfile = p;
        }
    }

    Process {
        id: wallListProc
        running: true
        command: ["sh", "-c", `DIR="${root.homeDir}/.config/tymeconfig/images"; [ -d "$DIR" ] || DIR="${root.homeDir}/.local/share/config-profiles/tymeconfigs/.config/hypr/images"; find -L "$DIR" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) | sort`]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(Boolean);
                const list = [];
                for (const p of lines) {
                    const name = p.split("/").pop();
                    list.push({
                        id: "wall-file-" + name,
                        category: "Wallpaper",
                        icon: "󰋩",
                        title: `Wallpaper: ${name}`,
                        subtitle: `Apply via hyprpaper (${p})`,
                        keywords: `wallpaper ${name} hyprpaper image`,
                        accentColor: "",
                        run: () => root.execDetached(`"${root.themeBin}" wallpaper "${p}"`)
                    });
                }
                root.wallpaperItems = list;
            }
        }
    }

    IpcHandler {
        target: "palette"
        function toggle(): void { root.togglePalette(); }
        function open(): void { root.openPalette(); }
        function close(): void { root.closePalette(); }
    }

    PanelWindow {
        id: win
        visible: root.open
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        WlrLayershell.namespace: "tymeconfig-palette"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Scrim click closes palette
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (root.switchMenuOpen) root.switchMenuOpen = false;
                else root.closePalette();
            }
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.02, 0.03, 0.05, 0.45)
            }
        }

        // Centered Glassmorphic Palette Card
        Rectangle {
            id: card
            width: Math.min(680, parent.width - 48)
            height: Math.min(620, parent.height - 96)
            anchors.centerIn: parent
            radius: 20
            color: Qt.rgba(13/255, 17/255, 23/255, 0.90)
            border.width: 1.5
            border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.72)

            // Block scrim click inside card
            MouseArea {
                anchors.fill: parent
                onClicked: root.switchMenuOpen = false
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                // Search Bar Header
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50
                    radius: 13
                    color: Qt.rgba(22/255, 28/255, 39/255, 0.92)
                    border.width: 1.2
                    border.color: searchInput.activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.10)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: ""
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 16
                            color: root.accent
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            color: root.fgMain
                            selectionColor: root.accent
                            selectedTextColor: root.bgBase
                            text: root.query
                            onTextChanged: {
                                root.query = text;
                                root.selectedIndex = 0;
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Search actions, themes, wallpapers, Tyme CLI..."
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                color: root.fgMuted
                                visible: !searchInput.text
                            }

                            Keys.onEscapePressed: {
                                if (root.switchMenuOpen) root.switchMenuOpen = false;
                                else root.closePalette();
                            }
                            Keys.onUpPressed: {
                                if (root.filteredActions.length > 0)
                                    root.selectedIndex = (root.selectedIndex - 1 + root.filteredActions.length) % root.filteredActions.length;
                            }
                            Keys.onDownPressed: {
                                if (root.filteredActions.length > 0)
                                    root.selectedIndex = (root.selectedIndex + 1) % root.filteredActions.length;
                            }
                            Keys.onReturnPressed: {
                                if (root.filteredActions.length > 0)
                                    root.filteredActions[root.selectedIndex].run();
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 24
                            Layout.preferredWidth: escLabel.implicitWidth + 14
                            radius: 6
                            color: Qt.rgba(1, 1, 1, 0.06)
                            border.color: Qt.rgba(1, 1, 1, 0.12)
                            Text {
                                id: escLabel
                                anchors.centerIn: parent
                                text: "ESC"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 10
                                font.bold: true
                                color: root.fgMuted
                            }
                        }
                    }
                }

                // Dedicated Switch Entry (Left-click cycles, Right-click opens 3-way dropdown)
                Rectangle {
                    id: switchTile
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    radius: 13
                    color: switchHover.containsMouse
                        ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.18)
                        : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.10)
                    border.width: 1.2
                    border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.55)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            radius: 9
                            color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22)
                            Text {
                                anchors.centerIn: parent
                                text: "󰒓"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                                color: root.accent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Switch Desktop Shell"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                                color: root.fgMain
                            }
                            Text {
                                text: "Left-click: cycle modes  •  Right-click: choose v2 / v1 / Caelestia"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 10
                                color: root.fgMuted
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 26
                            Layout.preferredWidth: badgeTxt.implicitWidth + 20
                            radius: 13
                            color: root.accent
                            Text {
                                id: badgeTxt
                                anchors.centerIn: parent
                                text: root.profileLabel(root.activeProfile)
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                font.bold: true
                                color: "#0d1117"
                            }
                        }

                        Text {
                            text: root.switchMenuOpen ? "▴" : "▾"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            color: root.accentSoft
                        }
                    }

                    MouseArea {
                        id: switchHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                root.switchMenuOpen = !root.switchMenuOpen;
                            } else {
                                root.switchProfile("cycle");
                            }
                        }
                    }
                }

                // Action List
                ListView {
                    id: actionList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    model: root.filteredActions
                    currentIndex: root.selectedIndex

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        width: actionList.width
                        height: 50
                        radius: 11
                        readonly property bool isSelected: index === root.selectedIndex
                        color: isSelected
                            ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.20)
                            : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.025))
                        border.width: isSelected ? 1 : 0
                        border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.70)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 8
                                color: modelData.accentColor
                                    ? Qt.rgba(Qt.color(modelData.accentColor).r, Qt.color(modelData.accentColor).g, Qt.color(modelData.accentColor).b, 0.22)
                                    : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.14)
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 16
                                    color: modelData.accentColor ? modelData.accentColor : root.accent
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: modelData.title
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    font.bold: isSelected
                                    color: root.fgMain
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: modelData.subtitle
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 10
                                    color: root.fgMuted
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: catLabel.implicitWidth + 14
                                radius: 11
                                color: Qt.rgba(1, 1, 1, 0.06)
                                Text {
                                    id: catLabel
                                    anchors.centerIn: parent
                                    text: modelData.category
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 10
                                    color: root.accentSoft
                                }
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedIndex = index
                            onClicked: modelData.run()
                        }
                    }
                }

                // Footer Hint
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: `${root.filteredActions.length} actions  •  Super + -`
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                        color: root.fgMuted
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "↑↓ Navigate  •  ⏎ Run  •  Right-Click Switch"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                        color: root.fgMuted
                    }
                }
            }

            // Right-Click 3-Way Switcher Dropdown Overlay
            Rectangle {
                id: switchDropdown
                visible: root.switchMenuOpen
                width: 250
                height: dropdownCol.implicitHeight + 16
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 138
                anchors.rightMargin: 20
                z: 20
                radius: 14
                color: Qt.rgba(16/255, 22/255, 31/255, 0.97)
                border.width: 1.5
                border.color: root.accent

                ColumnLayout {
                    id: dropdownCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Repeater {
                        model: [
                            { code: "tymeconfig-v2", label: "tymeconfig v2", desc: "Quickshell / QML", icon: "󰕮" },
                            { code: "tymeconfigs", label: "tymeconfig v1", desc: "Waybar + Eww", icon: "󱗼" },
                            { code: "caelestiaconfigs", label: "Caelestia Shell", desc: "Quickshell Caelestia", icon: "󰚀" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isActive: root.activeProfile === modelData.code
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            radius: 10
                            color: isActive
                                ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.24)
                                : (optHover.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                            border.width: isActive ? 1 : 0
                            border.color: root.accent

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: modelData.icon
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 16
                                    color: isActive ? root.accent : root.fgMuted
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        text: modelData.label
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                        font.bold: isActive
                                        color: root.fgMain
                                    }
                                    Text {
                                        text: modelData.desc
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 10
                                        color: root.fgMuted
                                    }
                                }

                                Text {
                                    visible: isActive
                                    text: "●"
                                    font.pixelSize: 10
                                    color: root.accent
                                }
                            }

                            MouseArea {
                                id: optHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.switchProfile(modelData.code)
                            }
                        }
                    }
                }
            }
        }
    }
}
