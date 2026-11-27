-- =============================================================================
-- Hyprland 0.57+ Lua Configuration (~/.config/hypr/hyprland.lua)
-- Companion to ~/.config/hypr/hyprland.conf (ported from KDE Plasma 6)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. MONITOR CONFIGURATION
-- Inspected from /sys/class/drm/card1-eDP-1 & ~/.config/kwinoutputconfig.json
-- -----------------------------------------------------------------------------
hl.monitor({
    output   = "eDP-1",
    mode     = "1920x1200@60",
    position = "0x0",
    scale    = 1.25,
})

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-- -----------------------------------------------------------------------------
-- 2. APPLICATION VARIABLES
-- -----------------------------------------------------------------------------
local mainMod     = "SUPER"
local terminal    = "kitty"
local altTerminal = "konsole"
local fileManager = "dolphin"
local menu        = "walker"
local browser     = "firefox"
local notes       = "obsidian"
-- local settings    = "systemsettings"  -- removed with Plasma

-- -----------------------------------------------------------------------------
-- 3. ENVIRONMENT VARIABLES
-- Wayland backends + KDE/Qt dark mode integration (Breeze Dark / Darkly)
-- -----------------------------------------------------------------------------
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("TERMINAL", "kitty")
-- hl.env("GTK_THEME", "Adwaita:dark")  -- disabled: HKS Themes page controls GTK

-- Qt / KDE Plasma Dark Theme Integration
hl.env("QT_QPA_PLATFORMTHEME", "kde")
-- hl.env("QT_STYLE_OVERRIDE", "Darkly")  -- disabled: conflicts with qt6ct
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")

-- Cursor Theme (from ~/.config/kcminputrc)
hl.env("XCURSOR_THEME", "Pop")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- -----------------------------------------------------------------------------
-- 4. AUTOSTART
-- -----------------------------------------------------------------------------
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP QT_QPA_PLATFORMTHEME ELECTRON_OZONE_PLATFORM_HINT")
    hl.exec_cmd("input-remapper-control --command autoload")
    hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")
    hl.exec_cmd("systemctl --user start quickshell.service")
    hl.exec_cmd("systemctl --user start elephant.service walker.service")
    hl.exec_cmd("dunst")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("/home/delata/.local/bin/wallpaper-picker.sh --restore")
    -- hl.exec_cmd("nm-applet --indicator")  -- Tray icon removed to prevent duplicate with native Waybar network module
    -- hl.exec_cmd("blueman-applet")  -- Tray icon removed to prevent duplicate with native Waybar bluetooth module
    hl.exec_cmd("/home/delata/.local/bin/bt-autoconnect.sh")
    hl.exec_cmd("/home/delata/.local/bin/system-sound startup")
    hl.exec_cmd("/home/delata/.local/bin/system-sound login-lock")
end)

-- -----------------------------------------------------------------------------
-- 5. LOOK & FEEL & INPUT
-- -----------------------------------------------------------------------------
-- Dynamic theme colors from Matugen (fallback: warm parchment #c4bca6 & sage stone #85867c)
local themeColorsFile = (os.getenv("HOME") or "/home/delata") .. "/.config/hypr/theme-colors.lua"
local activeBorderColors = { "rgba(c4bca6ee)", "rgba(85867cee)" }
local inactiveBorderColor = "rgba(2b3238aa)"

local tf = io.open(themeColorsFile, "r")
if tf then
    tf:close()
    local ok, t = pcall(dofile, themeColorsFile)
    if ok and type(t) == "table" then
        if t.active_border then activeBorderColors = t.active_border end
        if t.inactive_border then inactiveBorderColor = t.inactive_border end
    end
end

hl.config({
    general = {
        gaps_in          = 8,
        gaps_out         = 15,
        border_size      = 2,
        col = {
            active_border   = { colors = activeBorderColors, angle = 45 },
            inactive_border = inactiveBorderColor,
        },
        resize_on_border = true,
        allow_tearing    = false,
        layout           = "dwindle",
    },

    decoration = {
        rounding         = 10,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 0.96,

        shadow = {
            enabled        = true,
            range          = 18,
            render_power   = 3,
            color          = 0xee0b0e10,
            color_inactive = 0x660b0e10,
        },

        blur = {
            enabled           = true,
            size              = 6,
            passes            = 2,
            vibrancy          = 0.1696,
            new_optimizations = true,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
        force_split    = 2,
    },

    master = {
        new_status = "master",
    },

    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
    },

    xwayland = {
        force_zero_scaling = true,
    },

    input = {
        kb_layout          = "us",
        numlock_by_default = false,
        follow_mouse       = 0,
        sensitivity        = 0,

        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            clickfinger_behavior = true,
            scroll_factor        = 0.3,
        },
    },
})

hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1} } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1} } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}    } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1} } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}  } })
hl.curve("snappyPop",      { type = "bezier", points = { {0.05, 0.9},  {0.1, 1.05} } })
hl.curve("snappySlide",    { type = "bezier", points = { {0.16, 1.0},  {0.3, 1.0}  } })
hl.curve("smoothWorkspaces", { type = "bezier", points = { {0.25, 1.0}, {0.5, 1.0} } })
hl.curve("easy",           { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })

hl.animation({ leaf = "global",        enabled = true, speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true, speed = 4.2,  bezier = "snappyPop",    style = "popin 85%" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 4.0,  bezier = "snappyPop",    style = "popin 85%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 2.0,  bezier = "snappySlide",  style = "popin 85%" })
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true, speed = 4,    bezier = "easeOutQuint", style = "slide" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 8,    bezier = "easeInOutCubic", style = "slide" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.8,  bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 4.2,  bezier = "easeOutQuint", style = "slide" })

-- -----------------------------------------------------------------------------
-- 6. KEYBINDINGS (Ported from ~/.config/kglobalshortcutsrc)
-- -----------------------------------------------------------------------------

-- Helper wrapper for hl.bind and hl.bindm compatibility (Hyprland 0.57+)
hl._orig_bind = hl._orig_bind or hl.bind
local orig_bind = hl._orig_bind
hl.bind = function(...)
    local args = {...}
    -- Support 3-argument signature: hl.bind(mod, key, dispatcher, [opts])
    if #args >= 2 and type(args[1]) == "string" and type(args[2]) == "string" then
        local mod = args[1]:gsub("^%s*(.-)%s*$", "%1")
        local key = args[2]:gsub("^%s*(.-)%s*$", "%1")
        local combo = (mod ~= "" and (mod .. " + ") or "") .. key
        return orig_bind(combo, select(3, ...))
    end
    return orig_bind(...)
end

hl.bindm = function(mod, key, action)
    local m = (mod and mod ~= "") and (mod .. " + ") or ""
    local combo = m .. key
    if action == "movewindow" then
        return orig_bind(combo, hl.dsp.window.drag(), { mouse = true })
    elseif action == "resizewindow" then
        return orig_bind(combo, hl.dsp.window.resize(), { mouse = true })
    else
        return orig_bind(combo, action, { mouse = true })
    end
end

-- Application Launchers
hl.bind(mainMod .. " + grave",          hl.dsp.exec_cmd(terminal))
hl.bind("ALT + Space",                  hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + Space",          hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + Q",              hl.dsp.exec_cmd("firefox"))
hl.bind(mainMod .. " + W",              hl.dsp.exec_cmd("dolphin"))
hl.bind(mainMod .. " + SHIFT + W",      hl.dsp.exec_cmd("/home/delata/.local/bin/wallpaper-carousel"))
hl.bind(mainMod .. " + E",              hl.dsp.exec_cmd("gnome-text-editor"))
hl.bind(mainMod .. " + R",              hl.dsp.exec_cmd("antigravity"))
hl.bind(mainMod .. " + F2",             hl.dsp.exec_cmd("obsidian"))
hl.bind(mainMod .. " + F3",             hl.dsp.exec_cmd("/home/delata/.local/bin/toggle-input-remapper.sh"))
hl.bind(mainMod .. " + B",              hl.dsp.exec_cmd("blueman-manager"))
hl.bind(mainMod .. " + SHIFT + B",      hl.dsp.exec_cmd("systemctl --user restart quickshell.service"))
hl.bind(mainMod .. " + V",              hl.dsp.exec_cmd("quickshell ipc call popups toggle audio"))

-- Screenshots & Recording
hl.bind("Print",                        hl.dsp.exec_cmd('grim -t png /tmp/spectacle-clipboard.png && wl-copy -t image/png < /tmp/spectacle-clipboard.png && notify-send -a Spectacle -i /tmp/spectacle-clipboard.png "Screenshot Copied" "Fullscreen screenshot copied to clipboard."'))
-- previous: hl.bind("Print",                        hl.dsp.exec_cmd("grim - | wl-copy"))
hl.bind("SHIFT + Print",                hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr -m"))
hl.bind("ALT + Print",                  hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr -a"))
hl.bind("CTRL + ALT + Print",           hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr -u"))
hl.bind(mainMod .. ' + SHIFT + S',      hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr -r"))
-- previous: hl.bind(mainMod .. ' + SHIFT + S',      hl.dsp.exec_cmd('grim -g "$(slurp)" - | wl-copy'))
hl.bind(mainMod .. " + SHIFT + R",      hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr -R r"))
hl.bind(mainMod .. " + CTRL + R",       hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr -R s"))
hl.bind(mainMod .. " + ALT + R",        hl.dsp.exec_cmd("/home/delata/.local/bin/spectacle-hypr --stop-recording"))

-- Session Management
hl.bind(mainMod .. " + SHIFT + L",      hl.dsp.exec_cmd("hyprlock"))
hl.bind("XF86ScreenSaver",              hl.dsp.exec_cmd("hyprlock"))
hl.bind(mainMod .. " + SHIFT + P",      hl.dsp.exec_cmd("pkill -x wlogout || wlogout -b 5"))
hl.bind("CTRL + ALT + Delete",          hl.dsp.exec_cmd("pkill -x wlogout || wlogout -b 5"))

-- Window Management
hl.bind(mainMod .. " + X",              hl.dsp.window.close())
hl.bind("ALT + F4",                     hl.dsp.window.close())
hl.bind(mainMod .. " + A",              hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(mainMod .. " + F11",            hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind(mainMod .. " + F",              hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + SHIFT + F",      hl.dsp.window.pseudo())
hl.bind(mainMod .. " + Z",              hl.dsp.layout("togglesplit"))
hl.bind("ALT + Escape",                 hl.dsp.window.move({ workspace = "special:minimized", silent = true }))
hl.bind(mainMod .. " + Escape",         hl.dsp.workspace.toggle_special("minimized"))
hl.bind("ALT + Tab",                    hl.dsp.window.cycle_next())
-- HKS-disabled: hl.bind("ALT + Tab",                    hl.dsp.window.bring_to_top())
hl.bind("ALT + SHIFT + Tab",            hl.dsp.window.cycle_next({ prev = true }))
-- HKS-disabled: hl.bind("ALT + SHIFT + Tab",            hl.dsp.window.bring_to_top())

-- Directional Focus (KDE Krohnkite Alt+Arrows, Meta+Alt+Arrows, & Vim H/J/K/L)
for _, mod in ipairs({ "ALT", mainMod .. " + ALT" }) do
    hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
    hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
    hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
    hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))
end

-- Directional Window Move (KDE Krohnkite Meta+Arrows & Meta+Shift+Arrows/HJKL)
for _, mod in ipairs({ mainMod, mainMod .. " + SHIFT" }) do
    hl.bind(mod .. " + left",  hl.dsp.window.move({ direction = "left" }))
    hl.bind(mod .. " + right", hl.dsp.window.move({ direction = "right" }))
    hl.bind(mod .. " + up",    hl.dsp.window.move({ direction = "up" }))
    hl.bind(mod .. " + down",  hl.dsp.window.move({ direction = "down" }))
end
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.move({ direction = "down" }))
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.move({ direction = "up" }))
-- HKS-disabled: hl.bind(mainMod .. " + SHIFT + L", hl.dsp.window.move({ direction = "right" }))

-- Workspaces (1-10) & Numpad Move to Workspace
local numpadKeys = {
    [1] = "KP_End",  [2] = "KP_Down",  [3] = "KP_Next",
    [4] = "KP_Left", [5] = "KP_Begin", [6] = "KP_Right",
    [7] = "KP_Home", [8] = "KP_Up",    [9] = "KP_Prior",
    [10] = "KP_Insert",
}
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
    hl.bind(mainMod .. " + " .. numpadKeys[i], hl.dsp.window.move({ workspace = i }))
end

-- Relative Workspace Switching
hl.bind(mainMod .. " + CTRL + left",         hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + right",        hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + CTRL + up",           hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + down",         hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + CTRL + Next",         hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + CTRL + Prior",        hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + SHIFT + left", hl.dsp.window.move({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + SHIFT + right",hl.dsp.window.move({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_down",          hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",            hl.dsp.focus({ workspace = "e-1" }))

-- Mouse Drag & Resize (KDE Window Management Actions)
hl.bindm(mainMod, 'mouse:272', 'movewindow')
hl.bindm(mainMod, 'mouse:273', 'resizewindow')

-- Extra Mouse Buttons (Side/Thumb Buttons)
-- Handled by input-remapper preset "Archlinux MB 4 and 5" (mouse:275 -> Alt+F4, mouse:276 -> Enter).
-- Do not bind mouse:276 to toggle-input-remapper.sh here, or waking/clicking the side button will toggle the service.
-- Use SUPER + F3 to toggle input-remapper on/off when needed.

-- Audio, Mic, Brightness & Media Hardware Keys (with Native Quickshell OSD)
hl.bind("XF86AudioRaiseVolume",          hl.dsp.exec_cmd("quickshell ipc call osd volumeUp 5"),     { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",          hl.dsp.exec_cmd("quickshell ipc call osd volumeDown 5"),   { locked = true, repeating = true })
hl.bind("SHIFT + XF86AudioRaiseVolume",  hl.dsp.exec_cmd("quickshell ipc call osd volumeUp 1"),     { locked = true, repeating = true })
hl.bind("SHIFT + XF86AudioLowerVolume",  hl.dsp.exec_cmd("quickshell ipc call osd volumeDown 1"),   { locked = true, repeating = true })
hl.bind("XF86AudioMute",                 hl.dsp.exec_cmd("quickshell ipc call osd toggleMute"),     { locked = true })
hl.bind("XF86AudioMicMute",              hl.dsp.exec_cmd("quickshell ipc call osd micMute"),        { locked = true })
hl.bind(mainMod .. " + XF86AudioMute",   hl.dsp.exec_cmd("quickshell ipc call osd micMute"),        { locked = true })
hl.bind(mainMod .. " + F4",              hl.dsp.exec_cmd("quickshell ipc call osd micMute"),        { locked = true })

-- Hardware Toggles: Touchpad, Airplane Mode, Screen Off
hl.bind("XF86TouchpadToggle",            hl.dsp.exec_cmd("quickshell ipc call osd toggle touchpad"), { locked = true })
hl.bind("XF86TouchpadOff",               hl.dsp.exec_cmd("quickshell ipc call osd toggle touchpad"), { locked = true })
hl.bind("XF86TouchpadOn",                hl.dsp.exec_cmd("quickshell ipc call osd toggle touchpad"), { locked = true })
hl.bind("XF86RFKill",                    hl.dsp.exec_cmd("quickshell ipc call osd toggle airplane"), { locked = true })
hl.bind("XF86WLAN",                      hl.dsp.exec_cmd("quickshell ipc call osd toggle airplane"), { locked = true })
hl.bind("XF86Display",                   hl.dsp.exec_cmd("quickshell ipc call osd toggle screen"),   { locked = true })

hl.bind("XF86MonBrightnessUp",           hl.dsp.exec_cmd("quickshell ipc call osd brightnessUp 5"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",         hl.dsp.exec_cmd("quickshell ipc call osd brightnessDown 5"), { locked = true, repeating = true })
hl.bind("SHIFT + XF86MonBrightnessUp",   hl.dsp.exec_cmd("quickshell ipc call osd brightnessUp 1"),   { locked = true, repeating = true })
hl.bind("SHIFT + XF86MonBrightnessDown", hl.dsp.exec_cmd("quickshell ipc call osd brightnessDown 1"), { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessUp",           hl.dsp.exec_cmd("brightnessctl -d *::kbd_backlight set +10%"), { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessDown",         hl.dsp.exec_cmd("brightnessctl -d *::kbd_backlight set 10%-"), { locked = true, repeating = true })

hl.bind("XF86AudioPlay",                hl.dsp.exec_cmd("playerctl play-pause"),               { locked = true })
hl.bind("XF86AudioPause",               hl.dsp.exec_cmd("playerctl play-pause"),               { locked = true })
hl.bind("XF86AudioNext",                hl.dsp.exec_cmd("playerctl next"),                     { locked = true })
hl.bind("XF86AudioPrev",                hl.dsp.exec_cmd("playerctl previous"),                 { locked = true })
hl.bind("XF86AudioStop",                hl.dsp.exec_cmd("playerctl stop"),                     { locked = true })

-- HKS: custom binds
hl.bind(mainMod .. " + S", hl.dsp.exec_cmd("/home/delata/Shared/Projects/hyprdeck/scripts/hyprdeck-settings --open"))

-- -----------------------------------------------------------------------------
-- 7. WINDOW & WORKSPACE RULES
-- Floating desktop rules for Workspace 2 and Workspace 3, plus popup rules
-- -----------------------------------------------------------------------------
local rule_counter = 0
do
    local function normalize_regex(pat)
        local neg_inner, neg_rest = pat:match("^%^%(%?!([^%)]+)%)(.*)$")
        if neg_inner then
            return "negative:^" .. neg_inner .. neg_rest
        end
        return pat
    end

    local function normalize_expr(expr, axis_var)
        local res = expr:gsub("100%%", axis_var)
        res = res:gsub("(%d+)%%", "(" .. axis_var .. "*%1/100)")
        return res
    end

    hl.windowrulev2 = function(effect, ...)
        rule_counter = rule_counter + 1
        local match = {}
        local cond_tokens = {}
        for _, arg in ipairs({...}) do
            for token in tostring(arg):gmatch("[^,]+") do
                local trimmed = token:match("^%s*(.-)%s*$")
                if trimmed ~= "" then
                    table.insert(cond_tokens, trimmed)
                end
            end
        end

        for _, cond in ipairs(cond_tokens) do
            local ws = cond:match("^workspace:(%d+)$") or cond:match("^onworkspace:(%d+)$")
            if ws then
                match.workspace = tonumber(ws)
            elseif cond:match("^workspace:(.+)$") then
                match.workspace = cond:match("^workspace:(.+)$")
            elseif cond:match("^class:(.+)$") then
                match.class = normalize_regex(cond:match("^class:(.+)$"))
            elseif cond:match("^initialClass:(.+)$") then
                match.initial_class = normalize_regex(cond:match("^initialClass:(.+)$"))
            elseif cond:match("^title:(.+)$") then
                match.title = normalize_regex(cond:match("^title:(.+)$"))
            elseif cond:match("^initialTitle:(.+)$") then
                match.initial_title = normalize_regex(cond:match("^initialTitle:(.+)$"))
            elseif cond:match("^modal:(.+)$") then
                local v = cond:match("^modal:(.+)$")
                match.modal = (v == "1" or v == "true")
            elseif cond:match("^floating:(.+)$") then
                local v = cond:match("^floating:(.+)$")
                match.float = (v == "1" or v == "true")
            elseif cond:match("^xwayland:(.+)$") then
                local v = cond:match("^xwayland:(.+)$")
                match.xwayland = (v == "1" or v == "true")
            end
        end

        local cond_slug = table.concat(cond_tokens, "-"):gsub("[^%w_-]", "-")
        local rule = {
            name  = "windowrulev2-" .. tostring(rule_counter) .. "-" .. effect:gsub("[^%w_-]", "-") .. "-" .. cond_slug,
            match = match,
        }
        if effect == "float" then
            rule.float = true
        elseif effect == "tile" then
            rule.float = false
        elseif effect == "center" or effect == "center 1" then
            rule.center = true
        elseif effect == "fullscreen" then
            rule.fullscreen = true
        elseif effect == "maximize" or effect == "fullscreen, 1" then
            rule.maximize = true
        elseif effect:match("^suppressevent%s+(.+)$") then
            rule.suppress_event = effect:match("^suppressevent%s+(.+)$")
        elseif effect:match("^size%s+(.+)$") then
            local args = effect:match("^size%s+(.+)$"):gsub("^exact%s+", "")
            local w_expr, h_expr = args:match("^(%S+)%s+(%S+)$")
            if w_expr and h_expr then
                rule.size = normalize_expr(w_expr, "monitor_w") .. " " .. normalize_expr(h_expr, "monitor_h")
            else
                rule.size = args
            end
        elseif effect:match("^move%s+(.+)$") then
            local args = effect:match("^move%s+(.+)$"):gsub("^exact%s+", "")
            local x_expr, y_expr = args:match("^(%S+)%s+(%S+)$")
            if x_expr and y_expr then
                rule.move = normalize_expr(x_expr, "monitor_w") .. " " .. normalize_expr(y_expr, "monitor_h")
            else
                rule.move = args
            end
        else
            rule[effect] = true
        end
        return hl.window_rule(rule)
    end
end

-- -----------------------------------------------------------------------------
-- 8. WINDOW & WORKSPACE RULES
-- Application, popup & utility dialog rules (Workspaces 1-10 in tiling mode)
-- -----------------------------------------------------------------------------

-- ECEngine PrintView / Test Paper View popup rules (preserve 900x800 centered dimensions)
hl.windowrulev2('float',        'initialTitle:^Test Paper View.*')
hl.windowrulev2('size 900 800', 'initialTitle:^Test Paper View.*')
hl.windowrulev2('center',       'initialTitle:^Test Paper View.*')
hl.windowrulev2('float',        'title:^Test Paper View.*')
hl.windowrulev2('size 900 800', 'title:^Test Paper View.*')
hl.windowrulev2('center',       'title:^Test Paper View.*')

-- Utility apps & common dialogs: keep reasonable centered floating size on ALL workspaces
-- (declared after the Workspace 2/3 full-frame rules so they override size/move)
local util_class = '^(blueman-manager|.*[Pp]avucontrol|nm-connection-editor|.*polkit.*|xdg-desktop-portal-gtk|org.kde.polkit-kde-authentication-agent-1)$'
local util_title = '^(Open File|Open Files|Save As|Save File|Preferences|Settings|Properties|Choose.*|Select.*|Confirm.*).*'
hl.windowrulev2('float',        'class:' .. util_class)
hl.windowrulev2('size 900 650', 'class:' .. util_class)
hl.windowrulev2('center',       'class:' .. util_class)
hl.windowrulev2('float',        'title:' .. util_title)
hl.windowrulev2('size 900 650', 'title:' .. util_title)
hl.windowrulev2('center',       'title:' .. util_title)

-- Waybar Calendar Popup: float centered directly below the top Waybar clock on all workspaces
hl.windowrulev2('float',           'class:^(waybar-calendar-popup|calendar-popup\\.py)$')
hl.windowrulev2('move 50%-174 56', 'class:^(waybar-calendar-popup|calendar-popup\\.py)$')
hl.windowrulev2('float',           'title:^Waybar Calendar$')
hl.windowrulev2('move 50%-174 56', 'title:^Waybar Calendar$')

-- Waybar MPRIS Media Player Popup: float below Waybar mpris capsule on the right
hl.windowrulev2('float',        'class:^(waybar-mpris-popup|mpris-popup\\.py)$')
hl.windowrulev2('size 465 225', 'class:^(waybar-mpris-popup|mpris-popup\\.py)$')
hl.windowrulev2('move 100%-520 56', 'class:^(waybar-mpris-popup|mpris-popup\\.py)$')
hl.windowrulev2('float',        'title:^Waybar Media Player$')
hl.windowrulev2('size 465 225', 'title:^Waybar Media Player$')
hl.windowrulev2('move 100%-520 56', 'title:^Waybar Media Player$')

-- Waybar Wi-Fi Popup: float below Waybar network pill on the right
hl.windowrulev2('float',           'class:^(waybar-wifi-popup|wifi-popup\\.py)$')
hl.windowrulev2('size 340 380',    'class:^(waybar-wifi-popup|wifi-popup\\.py)$')
hl.windowrulev2('move 100%-354 56', 'class:^(waybar-wifi-popup|wifi-popup\\.py)$')
hl.windowrulev2('float',           'title:^Waybar Wi-Fi$')
hl.windowrulev2('size 340 380',    'title:^Waybar Wi-Fi$')
hl.windowrulev2('move 100%-354 56', 'title:^Waybar Wi-Fi$')

-- Waybar Bluetooth Popup: float below Waybar hardware pill on the right
hl.windowrulev2('float',           'class:^(waybar-bluetooth-popup|bluetooth-popup\\.py)$')
hl.windowrulev2('size 340 400',    'class:^(waybar-bluetooth-popup|bluetooth-popup\\.py)$')
hl.windowrulev2('move 100%-354 56', 'class:^(waybar-bluetooth-popup|bluetooth-popup\\.py)$')
hl.windowrulev2('float',           'title:^Waybar Bluetooth$')
hl.windowrulev2('size 340 400',    'title:^Waybar Bluetooth$')
hl.windowrulev2('move 100%-354 56', 'title:^Waybar Bluetooth$')

-- Waybar Volume Mixer Popup: float below Waybar hardware pill on the right
hl.windowrulev2('float',           'class:^(waybar-volume-mixer|volume-mixer-popup\\.py)$')
hl.windowrulev2('size 360 460',    'class:^(waybar-volume-mixer|volume-mixer-popup\\.py)$')
hl.windowrulev2('move 100%-374 56', 'class:^(waybar-volume-mixer|volume-mixer-popup\\.py)$')
hl.windowrulev2('float',           'title:^Waybar Volume Mixer$')
hl.windowrulev2('size 360 460',    'title:^Waybar Volume Mixer$')
hl.windowrulev2('move 100%-374 56', 'title:^Waybar Volume Mixer$')

-- Pavucontrol: ample height & width so stream labels and bottom dropdown are never truncated
hl.windowrulev2('float',        'class:^(org\\.pulseaudio\\.pavucontrol|pavucontrol)$')
hl.windowrulev2('size 960 740', 'class:^(org\\.pulseaudio\\.pavucontrol|pavucontrol)$')
hl.windowrulev2('center',       'class:^(org\\.pulseaudio\\.pavucontrol|pavucontrol)$')

-- Spectacle: disable window animations so region capture overlay aligns 1:1 without popin/shrink
hl.windowrulev2('no_anim',      'class:^org\\.kde\\.spectacle$')
hl.layer_rule({ animation = "fade", match = { namespace = "^spectacle-region$" } })

-- Wallpaper Carousel & Backdrop layer rules:
-- The black transparent backdrop fades in and out smoothly in place (no drop/slide animation)
hl.layer_rule({ animation = "fade", match = { namespace = "^wallpaper-backdrop$" } })
-- The wallpaper selection cards use the drop/slide animation
hl.layer_rule({ animation = "slide top", match = { namespace = "^wallpaper-carousel$" } })

-- Walker launcher: smooth fade in/out + frosted blur behind the card
hl.layer_rule({ animation = "fade", blur = true, ignore_alpha = 0.2, match = { namespace = "^walker$" } })

-- Power Menu (wlogout) & Backdrop layer rules:
-- Both backdrop and power buttons fade in and out smoothly in place
hl.layer_rule({ animation = "fade", match = { namespace = "^wlogout-backdrop$" } })
hl.layer_rule({ animation = "fade", match = { namespace = "^logout_dialog$" } })

-- Quickshell Bar & Popup layer rules:
hl.layer_rule({ blur = true, ignore_alpha = 0.3, match = { namespace = "^qs-bar$" } })
-- Any new PopupPanel is covered automatically via the qs-popup- namespace prefix
hl.layer_rule({ blur = true, ignore_alpha = 0.3, no_anim = true, match = { namespace = "^qs-popup-.*$" } })
hl.layer_rule({ blur = true, ignore_alpha = 0.3, match = { namespace = "^qs-osd$" } })




-- HKS-OVERRIDES-BEGIN
do
    local _hks_home = os.getenv("HOME") or ""
    if _hks_home ~= "" then
        local _hks_overrides = _hks_home .. "/.config/hypr/hks-overrides.lua"
        local _hks_f = io.open(_hks_overrides, "r")
        if _hks_f then
            _hks_f:close()
            pcall(dofile, _hks_overrides)
        end
    end
end
-- HKS-OVERRIDES-END
