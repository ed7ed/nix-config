-- Static Hyprland Lua configuration.
-- Non-static values (theme colors, host scale, env, Nix paths) are injected
-- into the `nix` table by home/hypr.nix.
---@type table
local nix = nix

local function bind(keys, description, action, opts)
  local options = {}
  for k, v in pairs(opts or {}) do
    options[k] = v
  end
  if description then
    options.description = description
  end
  if type(action) == "string" then
    action = hl.dsp.exec_cmd(action)
  end
  hl.bind(keys, action, options)
end

local function window(match, rules)
  rules.match = rules.match or {}
  if type(match) == "string" then
    rules.match.class = match
  else
    for k, v in pairs(match) do
      rules.match[k] = v
    end
  end
  hl.window_rule(rules)
end

local function transparent_window(match, opacity)
  window(match, { opacity = opacity or "0.985 0.96", tag = "+transparent-window" })
end

local function active_window_has_tag(name)
  local active = hl.get_active_window()
  local tags = active and active.tags
  if not tags then
    return false
  end
  if type(tags) == "string" then
    return tags == name or tags == name .. "*"
  end
  for _, tag in ipairs(tags) do
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end

-- Split key press/release works around Hyprland send_shortcut leaving
-- synthetic key state stuck or repeating (Hyprland#14099).
local function send_shortcut_once(mods, key)
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

local function universal_clipboard(default_mods, default_key, terminal_mods, terminal_key)
  return function()
    if active_window_has_tag("terminal") then
      send_shortcut_once(terminal_mods, terminal_key)()
    else
      send_shortcut_once(default_mods, default_key)()
    end
  end
end

local function move_workspace_to_monitor(direction)
  return function()
    local target = hl.get_monitor(direction)
    if target then
      hl.dispatch(hl.dsp.workspace.move({ monitor = target.name }))
    end
  end
end

local function move_window_to_monitor(direction)
  return function()
    local target = hl.get_monitor(direction)
    if target then
      hl.dispatch(hl.dsp.window.move({ monitor = target.name }))
    end
  end
end

-- Environment
for key, value in pairs(nix.env) do
  hl.env(key, value)
end

-- Monitor
hl.monitor({
  output = "",
  mode = "preferred",
  position = "auto",
  scale = nix.scale,
})

-- Startup
hl.on("hyprland.start", function()
  hl.exec_cmd(nix.sync_session_env)
end)

-- Look and feel
local active_border = nix.accent
local inactive_border = "rgba(595959aa)"

hl.config({
  general = {
    gaps_in = 5,
    gaps_out = 10,
    border_size = 2,
    col = {
      active_border = active_border,
      inactive_border = inactive_border,
    },
    resize_on_border = true,
    extend_border_grab_area = 8,
    hover_icon_on_border = true,
    allow_tearing = false,
    layout = "dwindle",
  },

  decoration = {
    rounding = 0,
    shadow = {
      enabled = false,
    },
    blur = {
      enabled = false,
    },
  },

  group = {
    col = {
      border_active = active_border,
      border_inactive = inactive_border,
    },
    groupbar = {
      font_size = 12,
      font_family = "monospace",
      font_weight_active = "ultraheavy",
      font_weight_inactive = "normal",
      indicator_height = 1,
      indicator_gap = 5,
      height = 22,
      gaps_in = 5,
      gaps_out = 0,
      text_color = "rgb(ffffff)",
      text_color_inactive = "rgba(ffffff90)",
      col = {
        active = "rgba(00000040)",
        inactive = "rgba(00000020)",
      },
      gradients = true,
      gradient_rounding = 0,
      gradient_round_only_edges = false,
    },
  },

  animations = {
    enabled = true,
  },

  dwindle = {
    preserve_split = true,
    force_split = 2,
  },

  scrolling = {
    column_width = 0.49,
  },

  master = {
    new_status = "master",
  },

  misc = {
    key_press_enables_dpms = true,
    mouse_move_enables_dpms = true,
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    background_color = nix.background,
    disable_scale_notification = true,
    focus_on_activate = true,
    anr_missed_pings = 3,
    on_focus_under_fullscreen = 1,
    initial_workspace_tracking = 0,
    vrr = 0,
    allow_session_lock_restore = true,
    disable_watchdog_warning = true,
  },

  cursor = {
    hide_on_key_press = true,
    warp_on_change_workspace = 1,
    sync_gsettings_theme = false,
  },

  render = {
    cm_auto_hdr = 0,
  },

  binds = {
    hide_special_on_workspace_change = true,
  },

  xwayland = {
    force_zero_scaling = true,
  },

  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },

  input = {
    kb_layout = "us,ua",
    kb_variant = "",
    kb_model = "",
    kb_options = "caps:ctrl_modifier,grp:shifts_toggle,ctrl:menu_rctrl",
    kb_rules = "",
    follow_mouse = 1,
    sensitivity = 0,
    repeat_rate = 40,
    repeat_delay = 250,
    numlock_by_default = true,

    touchpad = {
      natural_scroll = false,
      clickfinger_behavior = true,
      scroll_factor = 0.4,
    },
  },
})

if hl.get_config("misc.bell_sound") ~= nil then
  hl.config({ misc = { bell_sound = "none" } })
end

-- Curves and animations
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1.0 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 4.31, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 3.03, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.28, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.19, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.38, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.17, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.42, bezier = "quick" })
hl.animation({ leaf = "fadeSwitch", enabled = false })
hl.animation({ leaf = "layers", enabled = true, speed = 3.05, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3.2, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.2, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.43, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.11, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = false })
hl.animation({ leaf = "monitorAdded", enabled = false })

-- Window rules
window(".*", { suppress_event = "maximize" })

-- Fix dragging issues with XWayland.
window({
  class = "^$",
  title = "^$",
  xwayland = true,
  float = true,
  fullscreen = false,
  pin = false,
}, { no_focus = true })

-- Terminals (Ghostty and wm-tools TUIs).
window("(com\\.mitchellh\\.ghostty|org\\.wm\\..*)", {
  tag = "+terminal",
  scroll_touchpad = 0.2,
})

-- Opt-in transparency (terminals and Nautilus).
transparent_window({ tag = "terminal" })
transparent_window("org\\.gnome\\.Nautilus")

-- Browsers and web apps.
window("((google-)?[cC]hrom(e|ium)|wm-browser|https?://.*)", { tag = "+chromium-based-browser" })
window("[fF]irefox", { tag = "+firefox-based-browser" })
window("https?://(www\\.)?youtube\\.com(/.*)?", { tag = "-chromium-based-browser" })
window({ tag = "chromium-based-browser" }, { tile = true })
window({ title = ".*is sharing.*" }, { workspace = "special silent" })

-- Picture-in-picture overlays.
window({ title = "(Picture.?in.?[Pp]icture)" }, { tag = "+pip" })
window({ tag = "pip" }, {
  float = true,
  pin = true,
  size = { 600, 338 },
  keep_aspect_ratio = true,
  border_size = 0,
  move = { "(monitor_w-window_w-40)", "(monitor_h*0.04)" },
})

-- Google Meet PiP uses the meeting title instead of "Picture-in-Picture".
window({ tag = "chromium-based-browser", title = "^Meet - .+" }, {
  float = true,
  pin = true,
  size = { 600, 338 },
  keep_aspect_ratio = true,
  border_size = 0,
  move = { "(monitor_w-window_w-40)", "(monitor_h-window_h-40)" },
})

-- Floating windows.
window({ tag = "floating-window" }, { float = true, center = true, size = { 875, 600 } })
window({ tag = "floating-window-unsized" }, { float = true, center = true })

window(
  "(org\\.wm\\.wm-about|org\\.wm\\.bluetui|org\\.wm\\.impala|org\\.wm\\.cliamp|org\\.wm\\.wiremix|org\\.wm\\.btop|org\\.gnome\\.Evince|org\\.localsend\\.localsend_app|com\\.gabm\\.satty|imv|mpv)",
  { tag = "+floating-window" }
)
window("xdg-desktop-portal-gtk", { tag = "+floating-window" })
window({ title = "^Select what to share$" }, { tag = "+floating-window" })
window({
  class = "org\\.gnome\\.Nautilus",
  title = "^(Open.*Files?|Open [F|f]older.*|Save.*Files?|Save.*As|Save|All Files|.*wants to [open|save].*|[C|c]hoose.*)",
}, { tag = "+floating-window" })
window({
  class = "^org\\.inkscape\\.Inkscape$",
  title = "^Select file to (import|open|save to|save a copy to)$",
}, { tag = "+floating-window" })

window({ title = "^OpenSSH Authentication Passphrase request$" }, { tag = "+floating-window-unsized" })
window("org\\.gnome\\.Calculator", { float = true })

-- Screensaver (keep opaque over terminal transparency).
window("org\\.wm\\.screensaver", {
  fullscreen = true,
  float = true,
  animation = "slide",
  tag = "-transparent-window",
  opacity = "1 1",
})

-- Prevent Telegram from stealing focus on new messages.
window("org\\.telegram\\.desktop", { focus_on_activate = false })

-- Ripdrag (used by lf).
window("^(it\\.catboy\\.ripdrag|ripdrag)$", {
  float = true,
  pin = true,
  center = true,
})

-- Layer rules
hl.layer_rule({ match = { namespace = "walker" }, no_anim = true })
hl.layer_rule({ match = { namespace = "selection" }, no_anim = true, animation = "none" })

-- Touchpad gestures
hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r-1" })) end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" })) end })
hl.gesture({ fingers = 4, direction = "left", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end })
hl.gesture({ fingers = 4, direction = "right", action = function() hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end })
hl.gesture({ fingers = 4, direction = "down", action = "fullscreen" })

-- Command helpers
local walker_args = "--width 644 --maxheight 300 --minheight 300"
local app_menu = nix.bins.walker .. " " .. walker_args
local clipboard_menu = app_menu .. " -m clipboard"
local osd_client = nix.bins.swayosd_client .. ' --monitor "$(' .. nix.bins.wm_monitor_focused .. ')"'
local tmux_cmd = nix.bins.wm_terminal
  .. ' -e sh -c "'
  .. nix.bins.tmux
  .. " has-session -t default 2>/dev/null || ("
  .. nix.bins.tmux
  .. " new-session -d -s work); exec "
  .. nix.bins.tmux
  .. ' new-session -A -s default"'

-- Clipboard and universal shortcuts
bind("SUPER + A", "Select all", send_shortcut_once("CTRL", "A"))
bind("SUPER + C", "Universal copy", universal_clipboard("CTRL", "C", "CTRL SHIFT", "C"))
bind("SUPER + V", "Universal paste", universal_clipboard("CTRL", "V", "CTRL SHIFT", "V"))
bind("SUPER + X", "Universal cut", send_shortcut_once("CTRL", "X"))
bind("SUPER + CTRL + V", "Clipboard manager", "uwsm-app -- " .. clipboard_menu)

-- Window management and tiling
bind("SUPER + T", "Toggle window floating/tiling", hl.dsp.window.float({ action = "toggle" }))
bind("SUPER + SHIFT + V", "Toggle window floating/tiling", hl.dsp.window.float({ action = "toggle" }))
bind("SUPER + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
bind("SHIFT + F11", "Force full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
bind("ALT + F11", "Full width", hl.dsp.window.fullscreen({ mode = "maximized" }))
bind("SUPER + CTRL + F", "Tiled full screen", function()
  local active = hl.get_active_window()
  if not active then
    return
  end
  local client = active.fullscreen_client == 2 and 0 or 2
  hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = client }))
end)
bind("SUPER + W", "Close window", hl.dsp.window.close())
bind("SUPER + J", "Toggle window split", hl.dsp.layout("togglesplit"))
bind("SUPER + P", "Pseudo window", hl.dsp.window.pseudo())
bind("SUPER + O", "Kill other windows", "wm-kill-other-windows")
bind("SUPER + R", "Re-group all windows", "wm-regroup-all-windows")

-- Focus
bind("SUPER + LEFT", "Focus on left window", hl.dsp.focus({ direction = "l" }))
bind("SUPER + RIGHT", "Focus on right window", hl.dsp.focus({ direction = "r" }))
bind("SUPER + UP", "Focus on above window", hl.dsp.focus({ direction = "u" }))
bind("SUPER + DOWN", "Focus on below window", hl.dsp.focus({ direction = "d" }))

-- Workspaces
for ws = 1, 10 do
  local key = "code:" .. tostring(ws + 9)
  bind("SUPER + " .. key, "Switch to workspace " .. ws, hl.dsp.focus({ workspace = tostring(ws) }))
  bind("SUPER + SHIFT + " .. key, "Move window to workspace " .. ws, hl.dsp.window.move({ workspace = tostring(ws), follow = true }))
  bind("SUPER + SHIFT + ALT + " .. key, "Move window silently to workspace " .. ws, hl.dsp.window.move({ workspace = tostring(ws), follow = false }))
end

bind("SUPER + S", "Toggle scratchpad", hl.dsp.workspace.toggle_special("scratchpad"))
bind("SUPER + SHIFT + S", "Move window to scratchpad", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))
bind("SUPER + TAB", "Next workspace", hl.dsp.focus({ workspace = "m+1" }))
bind("SUPER + SHIFT + TAB", "Previous workspace", hl.dsp.focus({ workspace = "m-1" }))
bind("SUPER + CTRL + TAB", "Former workspace", hl.dsp.focus({ workspace = "previous_per_monitor" }))
bind("SUPER + mouse_down", "Scroll active workspace forward", hl.dsp.focus({ workspace = "m+1" }))
bind("SUPER + mouse_up", "Scroll active workspace backward", hl.dsp.focus({ workspace = "m-1" }))

-- Monitors and swapping
bind("SUPER + SHIFT + ALT + LEFT", "Move workspace to left monitor", move_workspace_to_monitor("l"))
bind("SUPER + SHIFT + ALT + RIGHT", "Move workspace to right monitor", move_workspace_to_monitor("r"))
bind("SUPER + SHIFT + ALT + UP", "Move workspace to up monitor", move_workspace_to_monitor("u"))
bind("SUPER + SHIFT + ALT + DOWN", "Move workspace to down monitor", move_workspace_to_monitor("d"))

bind("SUPER + SHIFT + CTRL + LEFT", "Move window to left monitor", move_window_to_monitor("l"))
bind("SUPER + SHIFT + CTRL + RIGHT", "Move window to right monitor", move_window_to_monitor("r"))
bind("SUPER + SHIFT + CTRL + UP", "Move window to up monitor", move_window_to_monitor("u"))
bind("SUPER + SHIFT + CTRL + DOWN", "Move window to down monitor", move_window_to_monitor("d"))

bind("SUPER + SHIFT + LEFT", "Swap window to the left", hl.dsp.window.swap({ direction = "l" }))
bind("SUPER + SHIFT + RIGHT", "Swap window to the right", hl.dsp.window.swap({ direction = "r" }))
bind("SUPER + SHIFT + UP", "Swap window up", hl.dsp.window.swap({ direction = "u" }))
bind("SUPER + SHIFT + DOWN", "Swap window down", hl.dsp.window.swap({ direction = "d" }))

bind("ALT + TAB", "Focus on next window", "wm-cycle-windows")
bind("ALT + SHIFT + TAB", "Focus on previous window", "wm-cycle-windows previous")
bind("CTRL + ALT + TAB", "Focus on next monitor", hl.dsp.focus({ monitor = "+1" }))
bind("CTRL + ALT + SHIFT + TAB", "Focus on previous monitor", hl.dsp.focus({ monitor = "-1" }))

-- Window resizing (normal, fine, coarse)
bind("SUPER + code:20", "Expand window left", hl.dsp.window.resize({ x = -100, y = 0, relative = true }))
bind("SUPER + code:21", "Shrink window left", hl.dsp.window.resize({ x = 100, y = 0, relative = true }))
bind("SUPER + SHIFT + code:20", "Shrink window up", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))
bind("SUPER + SHIFT + code:21", "Expand window down", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))

bind("SUPER + ALT + code:20", "Expand window left a little", hl.dsp.window.resize({ x = -25, y = 0, relative = true }))
bind("SUPER + ALT + code:21", "Shrink window left a little", hl.dsp.window.resize({ x = 25, y = 0, relative = true }))
bind("SUPER + SHIFT + ALT + code:20", "Shrink window up a little", hl.dsp.window.resize({ x = 0, y = -25, relative = true }))
bind("SUPER + SHIFT + ALT + code:21", "Expand window down a little", hl.dsp.window.resize({ x = 0, y = 25, relative = true }))

bind("SUPER + CTRL + code:20", "Expand window left a lot", hl.dsp.window.resize({ x = -300, y = 0, relative = true }))
bind("SUPER + CTRL + code:21", "Shrink window left a lot", hl.dsp.window.resize({ x = 300, y = 0, relative = true }))
bind("SUPER + CTRL + SHIFT + code:20", "Shrink window up a lot", hl.dsp.window.resize({ x = 0, y = -300, relative = true }))
bind("SUPER + CTRL + SHIFT + code:21", "Expand window down a lot", hl.dsp.window.resize({ x = 0, y = 300, relative = true }))

bind("SUPER + mouse:272", "Move window", hl.dsp.window.drag(), { mouse = true })
bind("SUPER + mouse:273", "Resize window", hl.dsp.window.resize(), { mouse = true })

-- Groups
bind("SUPER + G", "Toggle window grouping", hl.dsp.group.toggle())
bind("SUPER + ALT + G", "Move active window out of group", hl.dsp.window.move({ out_of_group = true }))
bind("SUPER + ALT + LEFT", "Move window to group on left", hl.dsp.window.move({ into_group = "l" }))
bind("SUPER + ALT + RIGHT", "Move window to group on right", hl.dsp.window.move({ into_group = "r" }))
bind("SUPER + ALT + UP", "Move window to group on top", hl.dsp.window.move({ into_group = "u" }))
bind("SUPER + ALT + DOWN", "Move window to group on bottom", hl.dsp.window.move({ into_group = "d" }))
bind("SUPER + ALT + TAB", "Next window in group", hl.dsp.group.next())
bind("SUPER + ALT + SHIFT + TAB", "Previous window in group", hl.dsp.group.prev())
bind("SUPER + CTRL + LEFT", "Move grouped window focus left", hl.dsp.group.prev())
bind("SUPER + CTRL + RIGHT", "Move grouped window focus right", hl.dsp.group.next())
bind("SUPER + ALT + mouse_down", "Next window in group", hl.dsp.group.next())
bind("SUPER + ALT + mouse_up", "Previous window in group", hl.dsp.group.prev())

for index = 1, 5 do
  bind("SUPER + ALT + code:" .. tostring(index + 9), "Switch to group window " .. index, hl.dsp.group.active({ index = index }))
end

-- Launcher, utilities, and notifications
bind("SUPER + SPACE", "Launch apps", app_menu)
bind("SUPER + K", "Show key bindings", "wm-menu-keybindings")
bind("XF86Calculator", "Calculator", "gnome-calculator")
bind("SUPER + SHIFT + SPACE", "Toggle top bar", "wm-toggle-bar")

-- xkbcommon requires lowercase "comma".
bind("SUPER + comma", "Dismiss last notification", "makoctl dismiss")
bind("SUPER + SHIFT + comma", "Dismiss all notifications", nix.bins.wm_toggle_notifications)
bind("SUPER + ALT + comma", "Invoke last notification", "makoctl invoke")
bind("SUPER + SHIFT + ALT + comma", "Restore last notification", "makoctl restore")

bind("PRINT", "Screenshot", nix.bins.screenshot)
bind("SUPER + PRINT", "Color picker", "pkill hyprpicker || hyprpicker -a")
bind("ALT + SHIFT + SPACE", "Toggle recording", nix.bins.recorder .. " toggle")
bind("ALT + SPACE", "Toggle dictation", "voxtype record toggle")
bind("SUPER + ALT + SPACE", "Speak text", nix.bins.linguist .. " --speech")
bind("SUPER + CTRL + SPACE", "Check spelling", nix.bins.linguist)
bind("SUPER + CTRL + ALT + SPACE", "Translate text", nix.bins.linguist .. " --translate")

bind("SUPER + CTRL + ALT + T", "Show time", 'notify-send -u low "    $(date +"%A %H:%M  ·  %d %B %Y  ·  Week %V")"')
bind("SUPER + CTRL + ALT + B", "Show battery remaining", 'notify-send -u low "$(wm-battery-status)"')
bind("SUPER + CTRL + A", "Audio controls", "wm-launch-audio")
bind("SUPER + CTRL + B", "Bluetooth controls", "wm-launch-bluetooth")
bind("SUPER + CTRL + W", "Wifi controls", "wm-launch-wifi")
bind("SUPER + CTRL + S", "Share (LocalSend)", "wm-share")
bind("SUPER + CTRL + ALT + S", "Share clipboard (LocalSend)", "wm-share clipboard")
bind("SUPER + CTRL + T", "Activity", "wm-launch-or-focus-tui btop")
bind("SUPER + CTRL + M", "System Monitor", nix.bins.wm_about)

bind("SUPER + CTRL + Z", "Zoom in", function()
  local zoom = hl.get_config("cursor.zoom_factor") or 1
  hl.config({ cursor = { zoom_factor = zoom + 1 } })
end)
bind("SUPER + CTRL + ALT + Z", "Reset zoom", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end)
bind("SUPER + CTRL + L", "Lock system", "wm-system-lock")

-- Applications
bind("SUPER + RETURN", "Terminal", nix.bins.wm_terminal)
bind("SUPER + ALT + RETURN", "Tmux", tmux_cmd)
bind("SUPER + SHIFT + RETURN", "Browser", "wm-browser")
bind("SUPER + SHIFT + B", "Browser", "wm-browser")
bind("SUPER + SHIFT + ALT + B", "Browser (private)", "wm-browser --incognito")
bind("SUPER + SHIFT + F", "File manager", "wm-launch-tui lf")
bind("SUPER + SHIFT + ALT + F", "File manager (Nautilus)", "nautilus --new-window")
bind("SUPER + SHIFT + M", "Music", nix.bins.gtk_launch .. " youtubemusic-web")
bind("SUPER + SHIFT + ALT + M", "Music TUI", "wm-launch-or-focus-tui cliamp")
bind("SUPER + SHIFT + G", "WhatsApp", nix.bins.gtk_launch .. " whatsapp-web")
bind("SUPER + SHIFT + A", "Gemini", nix.bins.gtk_launch .. " gemini-web")
bind("SUPER + SHIFT + Y", "YouTube", nix.bins.gtk_launch .. " youtube-web")
bind("SUPER + SHIFT + D", "Docker", "wm-launch-tui lazydocker")
bind("SUPER + SHIFT + L", "SQL", "wm-launch-tui lazysql")
bind("SUPER + SHIFT + SLASH", "Passwords", nix.bins.walker_creds .. " '" .. walker_args .. "' " .. nix.paths.creds)
bind("SUPER + SHIFT + U", "Bookmarks", nix.bins.walker_bookmarks .. " '" .. walker_args .. "' " .. nix.paths.bookmarks)
bind("SUPER + SHIFT + CTRL + Q", "Logout", "uwsm stop")

if nix.keyd_f24_switch then
  -- BUG: used in conjunction with keyd daemon to bypass the copilot key issue.
  bind("F24", "Switch Keyboard Layout", "hyprctl switchxkblayout keyd-virtual-keyboard next")
end

-- Media and brightness controls
local locked_repeat = { locked = true, repeating = true }
local locked = { locked = true }

bind("XF86AudioRaiseVolume", "Volume up", osd_client .. " --output-volume raise", locked_repeat)
bind("XF86AudioLowerVolume", "Volume down", osd_client .. " --output-volume lower", locked_repeat)
bind("XF86AudioMute", "Mute", osd_client .. " --output-volume mute-toggle", locked_repeat)
bind("XF86AudioMicMute", "Mute microphone", osd_client .. " --input-volume mute-toggle", locked_repeat)
bind("XF86MonBrightnessUp", "Brightness up", osd_client .. " --brightness raise", locked_repeat)
bind("XF86MonBrightnessDown", "Brightness down", osd_client .. " --brightness lower", locked_repeat)
bind("XF86KbdBrightnessUp", "Keyboard brightness up", osd_client .. ' --brightness raise --device "*kbd_backlight"', locked_repeat)
bind("XF86KbdBrightnessDown", "Keyboard brightness down", osd_client .. ' --brightness lower --device "*kbd_backlight"', locked_repeat)

bind("XF86AudioNext", "Next track", osd_client .. " --playerctl next", locked)
bind("XF86AudioPause", "Pause", osd_client .. " --playerctl play-pause", locked)
bind("XF86AudioPlay", "Play", osd_client .. " --playerctl play-pause", locked)
bind("XF86AudioPrev", "Previous track", osd_client .. " --playerctl previous", locked)
