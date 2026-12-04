-- Minimal hyprland config for the quickshell login screen:
-- runs the quickshell greeter and exits once the greeter has handed greetd the
-- session to start, or has died, so greetd can start the session or a new
-- greeter.

local bg = os.getenv("GREETER_BG_RGB") or "000000"
local scale = tonumber(os.getenv("GREETER_SCALE")) or 1.0
local ui = os.getenv("GREETER_UI_DIR")

hl.monitor({
  output = "",
  mode = "preferred",
  position = "auto",
  scale = scale,
})

hl.config({
  input = {
    kb_layout = os.getenv("GREETER_SPLASH_XKBLAYOUT") or "us",
    kb_variant = os.getenv("GREETER_SPLASH_XKBVARIANT") or "",
    kb_options = "",
  },

  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    background_color = "rgb(" .. bg .. ")",
    force_default_wallpaper = 0,
    disable_watchdog_warning = true,
  },

  animations = {
    enabled = false,
  },

  cursor = {
    invisible = true,
    inactive_timeout = 3,
    hide_on_key_press = true,
  },

  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },
})

if hl.get_config("misc.startup_hold_layer") ~= nil then
  hl.config({ misc = { startup_hold_layer = "overlay:greetd-nixos" } })
end

hl.on("hyprland.start", function()
  hl.exec_cmd("quickshell --path " .. ui .. "/greeter.qml; hyprctl dispatch 'hl.dsp.exit()'")
end)
