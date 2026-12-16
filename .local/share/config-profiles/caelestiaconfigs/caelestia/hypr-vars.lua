local function has_bin(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

return {
    -- Match installed apps
    terminal = has_bin("/usr/bin/kitty") and "kitty" or "foot",
    browser = has_bin("/usr/bin/firefox") and "firefox" or "google-chrome-stable",
    editor = has_bin("/usr/bin/codium") and "codium" or "code",
    fileExplorer = "thunar",
    cursorTheme = "Bibata-Modern-Ice",

    -- Match tymeconfigs keybinds
    kbLauncher = { "SUPER + SPACE", "SUPER + CTRL + RETURN" },
    kbTerminal = "F1",
    kbBrowser = "SUPER + B",
    kbFileExplorer = "SUPER + E",
    kbToggleWindowFloating = "SUPER + T",
    kbWindowFullscreen = "SUPER + F",
    kbCloseWindow = "SUPER + Q",
    kbLock = "SUPER + L",
    kbShowSidebar = "SUPER + D",
    kbClipboard = "SUPER + V",
    kbScreenshotFreeze = "SUPER + SHIFT + S",

    -- Workspace move: SUPER + SHIFT + 1..0
    kbMoveWinToWs = "SUPER + SHIFT",
    kbMoveWinToWsSilent = "SUPER + ALT",

    -- Free tymeconfigs keys from Caelestia defaults
    kbWindowDecreaseWidth = "SUPER + ALT + Left",
    kbMusicWs = "",
    kbCommunicationWs = "",
    kbPinWindow = "",
    kbShowPanels = "",
    kbEditor = "",
    kbWindowCycleNext = "",
}
