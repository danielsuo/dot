require("hs.ipc")

hs.loadSpoon("URLDispatcher")

spoon.URLDispatcher:start()
hs.window.animationDuration = 0

local launch_app = function(app)
	return function()
		hs.application.launchOrFocus(app)
	end
end

-- Window management
local move_window_to_next_screen = function()
	local win = hs.window.focusedWindow()
	if not win then
		return
	end
	local screen = win:screen()
	if not screen then
		return
	end
	win:move(win:frame():toUnitRect(screen:frame()), screen:next(), true, 0)
end

local move_window_to_prev_screen = function()
	local win = hs.window.focusedWindow()
	if not win then
		return
	end
	local screen = win:screen()
	if not screen then
		return
	end
	win:move(win:frame():toUnitRect(screen:frame()), screen:previous(), true, 0)
end

-- Web
local dispatch_url = function(url)
	return function()
		spoon.URLDispatcher:dispatchURL("", "", "", "https://" .. url, -1)
	end
end

local GRID_SIZE = 4
local HALF_GRID_SIZE = GRID_SIZE / 2
hs.grid.setGrid(GRID_SIZE .. "x" .. GRID_SIZE)
hs.grid.setMargins({ 0, 0 })
hs.window.animationDuration = 0

local screenPositions = {}
screenPositions.full = { x = 0, y = 0, w = GRID_SIZE, h = GRID_SIZE }
screenPositions.left = { x = 0, y = 0, w = HALF_GRID_SIZE, h = GRID_SIZE }
screenPositions.right = { x = HALF_GRID_SIZE, y = 0, w = HALF_GRID_SIZE, h = GRID_SIZE }
screenPositions.middle = { x = GRID_SIZE / 3, y = 0, w = HALF_GRID_SIZE, h = GRID_SIZE }

local moveWindowToPosition = function(cell, window)
	if window == nil then
		window = hs.window.focusedWindow()
	end
	if window then
		local screen = window:screen()
		if screen then
			hs.grid.set(window, cell, screen)
		end
	end
end

-- Multimedia
local change_volume = function(diff)
	return function()
		local dev = hs.audiodevice.defaultOutputDevice()
		if not dev then
			return
		end
		local current = dev:volume()
		local new = math.min(100, math.max(0, math.floor(current + diff)))
		if new > 0 then
			dev:setMuted(false)
		end
		hs.alert.closeAll(0.0)
		hs.alert.show("Volume " .. new .. "%", {}, 0.5)
		dev:setVolume(new)
	end
end

local toggle_mute = function()
	local dev = hs.audiodevice.defaultOutputDevice()
	if not dev then
		return
	end
	local mute = not dev:muted()
	dev:setMuted(mute)
	hs.alert.closeAll(0.0)
	if mute then
		hs.alert.show("Muted")
	else
		hs.alert.show("Unmuted")
	end
end

-- HYPER
--
-- Hyper is a hyper shortcut modal.
--
-- Feel free to modify... I use karabiner-elements.app on my laptop and QMK on
-- my mech keyboards to bind a single key to `F19`, which fires all this
-- Hammerspoon-powered OSX automation.
--
-- I chiefly use it to launch applications quickly from a single press,
-- although I also use it to create 'universal' local bindings inspired by
-- Shawn Blanc's OopsieThings.
-- https://thesweetsetup.com/oopsiethings-applescript-for-things-on-mac/

local hyper = hs.hotkey.modal.new({}, nil)

local raw_hyper_bind = hyper.bind
function hyper:bind(mods, key, pressedfn, releasedfn, repeatfn)
	local wrapped_pressed = pressedfn and function()
		self.key_pressed_in_modal = true
		pressedfn()
	end or nil
	local wrapped_released = releasedfn and function()
		self.key_pressed_in_modal = true
		releasedfn()
	end or nil
	return raw_hyper_bind(self, mods, key, wrapped_pressed, wrapped_released, repeatfn)
end

hyper.pressed = function()
	hyper.key_pressed_in_modal = false
	hyper:enter()
end

hyper.released = function()
	hyper:exit()
	if not hyper.key_pressed_in_modal then
		hs.eventtap.keyStroke({}, "escape")
	end
end

-- Set the key you want to be HYPER to F19 in karabiner or keyboard
-- Bind the Hyper key to the hammerspoon modal
hs.hotkey.bind({}, "F19", hyper.pressed, hyper.released)

hyper:bind({}, "A", launch_app("Activity Monitor"))
hyper:bind({}, "B", launch_app("Beekeeper"))
hyper:bind({}, "C", launch_app("Google Chrome"))
hyper:bind({}, "F", launch_app("Finder"))
hyper:bind({}, "G", dispatch_url("github.com/jax-ml/jax"))
hyper:bind({}, "H", launch_app("Google Chat"))
hyper:bind({ "cmd" }, "H", launch_app("Messages"))
hyper:bind({ "alt" }, "H", launch_app("Messenger"))
hyper:bind({}, "I", launch_app("Impromptu"))
hyper:bind({ "cmd" }, "L", nil, dispatch_url("calendar.google.com/calendar/u/0"))
hyper:bind({ "alt" }, "L", nil, dispatch_url("calendar.google.com/calendar/u/1"))
hyper:bind({}, "M", launch_app("Muse"))
hyper:bind({ "cmd" }, "M", nil, dispatch_url("mail.google.com"))
hyper:bind({}, "R", launch_app("Reminders"))
hyper:bind({}, "S", launch_app("Settings"))
hyper:bind({}, "T", launch_app("Rex"))
hyper:bind({}, "U", hs.reload)
hyper:bind({}, "Y", hs.toggleConsole)
hyper:bind({}, "UP", change_volume(5))
hyper:bind({}, "DOWN", change_volume(-5))
hyper:bind({}, "LEFT", toggle_mute)

local ok_local, local_cfg = pcall(require, "local")
if ok_local and type(local_cfg) == "function" then
	local_cfg(hyper, launch_app, dispatch_url)
end

hyper:bind({}, "[", function()
	moveWindowToPosition(screenPositions.left)
end)
hyper:bind({ "cmd" }, "[", function()
	move_window_to_prev_screen()
end)
hyper:bind({}, "]", function()
	moveWindowToPosition(screenPositions.right)
end)
hyper:bind({ "cmd" }, "]", function()
	move_window_to_next_screen()
end)
hyper:bind({}, "=", function()
	moveWindowToPosition(screenPositions.full)
end)
hyper:bind({}, "\\", function()
	moveWindowToPosition(screenPositions.middle)
end)

local readline_hotkeys = {}
readline_hotkeys.forward_word = hs.hotkey.new({ "alt" }, "f", function()
	hs.eventtap.keyStroke({ "alt" }, "right")
end)
readline_hotkeys.forward_select_word = hs.hotkey.new({ "alt", "shift" }, "f", function()
	hs.eventtap.keyStroke({ "alt", "shift" }, "right")
end)
readline_hotkeys.back_word = hs.hotkey.new({ "alt" }, "b", function()
	hs.eventtap.keyStroke({ "alt" }, "left")
end)
readline_hotkeys.back_select_word = hs.hotkey.new({ "alt", "shift" }, "b", function()
	hs.eventtap.keyStroke({ "alt", "shift" }, "left")
end)
-- Note: ctrl+down (keycode 125) and ctrl+up (keycode 126) conflict with macOS
-- Mission Control / Application Windows shortcuts (RegisterEventHotKey -9878)
-- unless disabled in System Settings -> Keyboard -> Keyboard Shortcuts -> Mission Control.
readline_hotkeys.down_select_line = hs.hotkey.new({ "ctrl", "shift" }, "down", function()
	hs.eventtap.keyStroke({ "ctrl", "shift" }, "n")
end)
readline_hotkeys.up_select_line = hs.hotkey.new({ "ctrl", "shift" }, "up", function()
	hs.eventtap.keyStroke({ "ctrl", "shift" }, "p")
end)

local readline_enabled = false

local function disable_readline_hotkeys()
	if not readline_enabled then
		return
	end
	for _, hotkey in pairs(readline_hotkeys) do
		hotkey:disable()
	end
	readline_enabled = false
end

local function enable_readline_hotkeys()
	if readline_enabled then
		return
	end
	for _, hotkey in pairs(readline_hotkeys) do
		hotkey:enable()
	end
	readline_enabled = true
end

enable_readline_hotkeys()

-- Keep a global reference to prevent garbage collection of the watcher
readline_app_watcher = hs.application.watcher
	.new(function(appName, eventType, appObject)
		if eventType == hs.application.watcher.activated then
			if appName == "Rex" then
				disable_readline_hotkeys()
			else
				enable_readline_hotkeys()
			end
		end
	end)
	:start()

if hs.accessibilityState and not hs.accessibilityState() then
	hs.alert.show("Hammerspoon needs Accessibility permission for window management")
end
hs.alert.show("Secure Input: " .. tostring(hs.eventtap.isSecureInputEnabled()))

