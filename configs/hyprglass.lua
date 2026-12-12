if hl.plugin.hyprglass then
    local hg = hl.plugin.hyprglass

    hg.preset("liquid", {
        glass_opacity        = 1.0,
        blur_strength        = 1.0,
        blur_iterations      = 1.0,

        refraction_strength  = 1.0,
        chromatic_aberration = 1.0,
        fresnel_strength     = 1.0,
        specular_strength    = 1.0,
        edge_thickness       = 0.01,

        tint_color           = 0x11112222,
        lens_distortion      = 0.01,

        dark = {
            brightness        = 1.3,
            contrast          = 1.0,
            saturation        = 1.0,
            vibrancy          = 1.0,
            vibrancy_darkness = 0.0,
            adaptive_dim      = 0.0,
            adaptive_boost    = 0.0,
        },

        light = {
            brightness        = 1.0,
            contrast          = 1.0,
            saturation        = 1.0,
            vibrancy          = 0.1,
            vibrancy_darkness = 0.0,
            adaptive_dim      = 0.0,
            adaptive_boost    = 0.0,
        },
    })

    hg.config({
        default_theme  = "dark",
        default_preset = "liquid",
        layers         = { enabled = true },
    })

    local liquid_layers = {
        "qs-brightness-osd",
        "qs-volume-osd",
        "qs-bar",
        "qs-dock",
        "qs-desktop-dashboard",
        "qs-desktop-clock",
        "qs-notifications",
        "notification-center",
        "qs-notification-center",
        "qs-spotlight",
        "spotlight",
        "qs-keybinds",
        "keybinds",
        "qs-drawer",
        "qs-overview",
        "qs-network-center",
        "qs-control-center",
        "qs-bluetooth-center",
        "qs-calendar",
        "qs-sysmon",
        "qs-weather",
        "qs-config",
        "qs-wallselect",
        "qs-calculator",
        "qs-filemanager",
        "qs-clipboard",
        "qs-analog-clock",
        "qs-rgbcontrol",
        "qs-wellbeing",
        "qs-daily-planner",
        "qs-rgbcontrol-modal",
        "qs-power-menu",
        "qs-depth-clock",
        "qs-circle-search",
        "qs-context-menu",
        "qs-desktop-catcher",
        "qs-context-backdrop",
    }

    for _, layer in ipairs(liquid_layers) do
        hg.layer(layer, { preset = "liquid", mask_threshold = 0.01 })
    end

    hg.layer("quickshell", { preset = "liquid", mask_threshold = 0.3 })
    hg.layer("debug-panel", { exclude = true })
end