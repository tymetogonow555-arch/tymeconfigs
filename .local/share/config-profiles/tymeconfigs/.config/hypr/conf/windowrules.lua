-- Layer blur and slide-out animations for bars, dashboard, launcher, and notifications
local layer_rules = {
    { ns = "^waybar$",          anim = "slide top" },
    { ns = "^sidebar$",         anim = "slide left" },
    { ns = "^rofi$",            anim = "slide top" },
    { ns = "^notifications$",   anim = "slide right" },
    { ns = "^gtk-layer-shell$", anim = "slide right" },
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

-- Keep Kitty opacity balanced so blur shines through
hl.window_rule({
    name = "kitty-glass",
    match = { class = "^kitty(-console)?$" },
    opacity = "0.94 0.88",
})

-- Super+Home console opens fullscreen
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
}) do
    hl.window_rule({
        name = "float-" .. cls:gsub("[^%w]", ""),
        match = { class = cls },
        float = true,
        center = true,
    })
end
