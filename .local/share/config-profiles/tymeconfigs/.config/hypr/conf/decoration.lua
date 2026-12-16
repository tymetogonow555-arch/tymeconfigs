hl.config({
    decoration = {
        rounding = 14,
        rounding_power = 2.0,

        active_opacity = 0.96,
        inactive_opacity = 0.90,

        blur = {
            enabled = true,
            size = 6,
            passes = 3,
            vibrancy = 0.25,
            new_optimizations = true,
            ignore_opacity = true,
        },

        shadow = {
            enabled = true,
            range = 16,
            render_power = 3,
            color = "rgba(050a14cc)",
            color_inactive = "rgba(050a1466)",
        },

        dim_inactive = true,
        dim_strength = 0.06,
    },
})
