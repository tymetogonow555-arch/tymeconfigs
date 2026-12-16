-- Layer blur and animations for Quickshell v2, palette, dashboard, and overlays
local layer_rules = {
    { ns = "^tymeconfig-bar$",       anim = "slide top" },
    { ns = "^tymeconfig-dock$",      anim = "slide left" },
    { ns = "^tymeconfig-dashboard$", anim = "slide right" },
    { ns = "^tymeconfig-palette$",   anim = "popin 90%" },
    { ns = "^tymeconfig-popups$",    anim = "slide top" },
    { ns = "^rofi$",                 anim = "slide top" },
    { ns = "^notifications$",        anim = "slide right" },
}

for _, rule in ipairs(layer_rules) do
    hl.layer_rule({
        name = "layer-" .. rule.ns:gsub("[^%w]", ""),
        match = { namespace = rule.ns },
        blur = true,
        blur_popups = true,
        ignore_alpha = 0.22,
        animation = rule.anim,
    })
end

-- Ignore maximize requests globally
hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

-- Keep Kitty glass opacity balanced
hl.window_rule({
    name = "kitty-glass",
    match = { class = "^kitty(-console)?$" },
    opacity = "0.94 0.88",
})

-- Super+Home console opens fullscreen on an empty workspace
hl.window_rule({
    name = "kitty-console-fullscreen",
    match = { class = "^kitty-console$" },
    workspace = "empty",
    fullscreen = true,
})

-- Floating utility windows
for _, cls in ipairs({
    "^org\\.pulseaudio\\.pavucontrol$",
    "^pavucontrol$",
    "^blueman-manager$",
    "^nm-connection-editor$",
    "^nwg-look$",
    "^qt6ct$",
    "^floating_cava$",
    "^tyme-tool$",
}) do
    hl.window_rule({
        name = "float-" .. cls:gsub("[^%w]", ""),
        match = { class = cls },
        float = true,
        center = true,
    })
end
