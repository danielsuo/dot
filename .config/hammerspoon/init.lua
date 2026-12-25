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
local AX_RESET_CMD = "tccutil reset Accessibility org.hammerspoon.Hammerspoon"

local is_valid_window = function(win)
	if not win then
		return false, nil
	end
	local id = win.id and win:id() or nil
	local role = win.role and win:role() or nil
	if id == 0 or role ~= "AXWindow" then
		return false, string.format("id=%s role=%s", tostring(id), tostring(role))
	end
	return true, nil
end

local is_valid_rect = function(frame)
	if
		not frame
		or type(frame.x) ~= "number"
		or type(frame.y) ~= "number"
		or type(frame.w) ~= "number"
		or type(frame.h) ~= "number"
	then
		return false
	end
	if not (frame.w > 0 and frame.h > 0) then
		return false
	end
	-- hs.geometry.toUnitRect rejects unitrects (all coords within [0, 1]) as "not a rect".
	if hs.geometry and hs.geometry.type and hs.geometry.new then
		return hs.geometry.type(hs.geometry.new(frame)) == "rect"
	end
	return true
end

local get_movable_window = function(candidate)
	if hs.accessibilityState and not hs.accessibilityState() then
		hs.accessibilityState(true)
		hs.printf("[wm] Accessibility permission disabled; if already toggled on, run: %s", AX_RESET_CMD)
		hs.alert.show("Hammerspoon needs Accessibility permission (Privacy & Security)")
		return nil
	end

	local win = nil
	local invalid_details = {}
	local try_candidate = function(source, w)
		if win or not w then
			return
		end
		local ok, reason = is_valid_window(w)
		if ok then
			win = w
		else
			table.insert(invalid_details, source .. "(" .. reason .. ")")
		end
	end

	local front_app = nil
	if candidate ~= nil then
		try_candidate("arg", candidate)
	else
		-- Fallback chain for macOS 27.2/27.2.1 (Hammerspoon#3914), where focusedWindow()
		-- can return nil, id() == 0, or a non-AXWindow element such as AXApplication.
		try_candidate("focusedWindow", hs.window.focusedWindow())
		if not win and hs.window.frontmostWindow then
			try_candidate("frontmostWindow", hs.window.frontmostWindow())
		end
		if not win and hs.application and hs.application.frontmostApplication then
			front_app = hs.application.frontmostApplication()
			if front_app then
				if front_app.focusedWindow then
					try_candidate("app:focusedWindow", front_app:focusedWindow())
				end
				if not win and front_app.mainWindow then
					try_candidate("app:mainWindow", front_app:mainWindow())
				end
			end
		end
	end

	if not win then
		local app_name = front_app and front_app.name and front_app:name() or "unknown"
		if #invalid_details > 0 then
			local summary = table.concat(invalid_details, ", ")
			hs.printf(
				"[wm] No valid AXWindow for app=%s: %s (possible Hammerspoon#3914 or stale TCC; try: %s)",
				tostring(app_name),
				summary,
				AX_RESET_CMD
			)
			hs.alert.show("Cannot move window: invalid AX element (" .. invalid_details[1] .. "); see Console")
		else
			hs.printf(
				"[wm] No focused window for app=%s (if a window is open, check Accessibility / System & App Protection Override or run: %s)",
				tostring(app_name),
				AX_RESET_CMD
			)
			hs.alert.show(
				"No focused window to move (check Accessibility / System & App Protection Override if open)"
			)
		end
		return nil
	end

	if win.isFullScreen and win:isFullScreen() then
		hs.printf("[wm] Refusing to move fullscreen window id=%s", tostring(win.id and win:id() or nil))
		hs.alert.show("Exit fullscreen before moving window")
		return nil
	end

	local ok_ax, ax_el = pcall(function()
		return hs.axuielement and hs.axuielement.windowElement and hs.axuielement.windowElement(win) or nil
	end)
	if ok_ax and ax_el then
		local blocked = {}
		local details = {}
		for _, attr in ipairs({ "AXPosition", "AXSize" }) do
			local ok_attr, settable, ax_err = pcall(function()
				return ax_el:isAttributeSettable(attr)
			end)
			if ok_attr then
				table.insert(
					details,
					string.format(
						"%s=%s%s",
						attr,
						tostring(settable),
						ax_err and (" (" .. tostring(ax_err) .. ")") or ""
					)
				)
				-- hs.axuielement returns false when read-only, or (nil, errString) on AXError (e.g. kAXErrorAPIDisabled).
				if settable == false or (settable == nil and ax_err ~= nil) then
					table.insert(blocked, attr)
				end
			else
				hs.printf("[wm] isAttributeSettable(%s) failed: %s", attr, tostring(settable))
			end
		end
		if #blocked > 0 then
			local app = win.application and win:application() or nil
			local app_name = app and app.name and app:name() or "unknown"
			hs.printf(
				"[wm] Window not movable/resizable (app=%s id=%s role=%s subrole=%s): %s. "
					.. "Check Accessibility / System & App Protection Override (Override System Protections, not Choose Apps), "
					.. "or run: %s",
				tostring(app_name),
				tostring(win.id and win:id() or nil),
				tostring(win.role and win:role() or nil),
				tostring(win.subrole and win:subrole() or nil),
				table.concat(details, ", "),
				AX_RESET_CMD
			)
			hs.alert.show(
				"Cannot move window ("
					.. table.concat(blocked, ", ")
					.. " blocked). Check Accessibility / System & App Protection Override "
					.. "(Override System Protections, not Choose Apps), or run: "
					.. AX_RESET_CMD,
				{},
				4
			)
			return nil
		end
	elseif not ok_ax then
		hs.printf("[wm] hs.axuielement.windowElement failed: %s", tostring(ax_el))
	end

	return win
end

local move_window_to_screen = function(direction)
	local win = get_movable_window()
	if not win then
		return
	end
	local screen = win:screen()
	if not screen then
		hs.printf(
			"[wm] Cannot move window id=%s to %s screen: win:screen() is nil",
			tostring(win.id and win:id() or nil),
			direction
		)
		hs.alert.show("Cannot move window: no screen found")
		return
	end
	local target
	if direction == "next" then
		target = screen:next()
	else
		target = screen:previous()
	end
	if not target then
		hs.printf(
			"[wm] Cannot move window id=%s: screen:%s() is nil",
			tostring(win.id and win:id() or nil),
			direction
		)
		hs.alert.show("Cannot move window: no target screen found")
		return
	end
	local win_frame = win:frame()
	local screen_frame = screen:frame()
	if not is_valid_rect(win_frame) or not is_valid_rect(screen_frame) then
		hs.printf(
			"[wm] Cannot move window id=%s to %s screen: invalid frame (win=%s, screen=%s)",
			tostring(win.id and win:id() or nil),
			direction,
			tostring(win_frame),
			tostring(screen_frame)
		)
		hs.alert.show("Cannot move window: invalid window/screen frame (see Console)")
		return
	end
	win:move(win_frame:toUnitRect(screen_frame), target, true, 0)
end

local move_window_to_next_screen = function()
	move_window_to_screen("next")
end

local move_window_to_prev_screen = function()
	move_window_to_screen("previous")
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
screenPositions.middle = { x = GRID_SIZE / 4, y = 0, w = HALF_GRID_SIZE, h = GRID_SIZE }

local moveWindowToPosition = function(cell, window)
	local win = get_movable_window(window)
	if not win then
		return
	end
	local screen = win:screen()
	if not screen then
		hs.printf(
			"[wm] Cannot move window id=%s to grid cell: win:screen() is nil",
			tostring(win.id and win:id() or nil)
		)
		hs.alert.show("Cannot move window: no screen found")
		return
	end
	hs.grid.set(win, cell, screen)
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
-- Bind the Hyper key to the hammerspoon modal (also allow Cmd-before-F19
-- for Hyper+Cmd chords without sending a stray Escape on bare release).
hs.hotkey.bind({}, "F19", hyper.pressed, hyper.released)
hs.hotkey.bind({ "cmd" }, "F19", hyper.pressed, function()
	hyper:exit()
end)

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

local ok_local, local_cfg = pcall(require, "local")
if ok_local and type(local_cfg) == "function" then
	local ok_run, err = pcall(local_cfg, hyper, launch_app, dispatch_url)
	if not ok_run then
		hs.printf("[init] local.lua failed: %s", tostring(err))
		hs.alert.show("Hammerspoon local.lua error (see Console)")
	end
elseif not ok_local and not tostring(local_cfg):find("module 'local' not found", 1, true) then
	hs.printf("[init] failed to load local.lua: %s", tostring(local_cfg))
	hs.alert.show("Hammerspoon local.lua load error (see Console)")
end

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

if hs.autoLaunch then
	local ok_al, err_al = pcall(function()
		if not hs.autoLaunch() then
			hs.autoLaunch(true)
		end
	end)
	if not ok_al then
		hs.printf("[init] hs.autoLaunch failed: %s", tostring(err_al))
	end
end

if hs.accessibilityState and not hs.accessibilityState() then
	hs.printf("[init] Accessibility permission disabled; if already toggled on, run: %s", AX_RESET_CMD)
	hs.alert.show("Hammerspoon needs Accessibility permission for window management")
end
hs.alert.show("Secure Input: " .. tostring(hs.eventtap.isSecureInputEnabled()))

