-- Close the Aerial screensaver on input, or when a different window gets the focus.
-- Ignore input during the first second. A window that opens below the cursor
-- receives a mouse-move event of its own.

local utils = require("mp.utils")

local armed = false
mp.add_timeout(1.0, function() armed = true end)

local function dismiss()
  if not armed then return end
  -- Close the screensaver on all monitors.
  mp.command_native({
    name = "subprocess",
    args = { "pkill", "-f", "--", "^mpv .*--wayland-app-id=org\\.omarchy\\.screensaver" },
    playback_only = false,
    detach = true,
  })
  mp.command("quit")
end

mp.register_script_message("aerial-dismiss", dismiss)

-- With more than one monitor, only one screensaver window has the focus.
-- Thus close the screensaver only when the focused window is not a screensaver.
local function screensaver_focused()
  local result = mp.command_native({
    name = "subprocess",
    args = { "hyprctl", "activewindow", "-j" },
    capture_stdout = true,
    playback_only = false,
  })
  if result.status ~= 0 then return true end
  local window = utils.parse_json(result.stdout or "")
  return window == nil or window.class == "org.omarchy.screensaver"
end

mp.observe_property("focused", "bool", function(_, focused)
  if focused == false and armed then
    mp.add_timeout(0.3, function()
      if not screensaver_focused() then dismiss() end
    end)
  end
end)

-- Show the video name and the place in the bottom-right corner.
-- The launcher gives the path of poi.json, which `aerial` makes from the Apple manifest.
-- Each place has the second at which it starts. Thus the text changes as the video moves.

local overlay = mp.create_osd_overlay("ass-events")
overlay.res_x = 1920
overlay.res_y = 1080

local poi_path = mp.get_opt("aerial-poi")
local poi = {}
if poi_path then
  local file = io.open(poi_path, "r")
  if file then
    poi = utils.parse_json(file:read("*a") or "") or {}
    file:close()
  end
end

local current = nil
local shown = nil

local function ass_escape(text)
  return (text:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}"))
end

local function render(name, place)
  local style = "{\\an3\\pos(1860,1030)\\fnNoto Sans\\bord0\\shad1\\4c&H000000&\\4a&H60&\\1c&HFFFFFF&}"
  local text = style .. "{\\fs34\\b1}" .. ass_escape(name)
  if place ~= "" then
    text = text .. "\\N{\\fs24\\b0\\1a&H30&}" .. ass_escape(place)
  end
  overlay.data = text
  overlay:update()
end

local function place_at(seconds)
  if not current or not current.poi then return "" end
  local place = ""
  for _, point in ipairs(current.poi) do
    if point[1] <= seconds then place = point[2] else break end
  end
  return place
end

mp.register_event("file-loaded", function()
  local filename = mp.get_property("filename") or ""
  local shot = filename:match("^([%w_]+)%-")
  current = shot and poi[shot] or nil
  shown = nil
  if not current then
    overlay:remove()
  end
end)

mp.observe_property("time-pos", "number", function(_, seconds)
  if not current or not seconds then return end
  local place = place_at(seconds)
  if place ~= shown then
    shown = place
    render(current.name or "", place)
  end
end)
