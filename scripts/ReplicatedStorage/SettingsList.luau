--!strict
-- SettingsList: every setting a player has, its default and what it may be (docs/STATS_PLAN.md §6). The
-- client module Settings uses them, SettingsServer checks and saves them. Only what differs from the
-- default is saved, so a new default reaches everyone who never touched that setting.

local HttpService = game:GetService("HttpService")

local Config = require(script.Parent.Config)

local SettingsList = {}

export type Number = { id: string, default: number, min: number, max: number, step: number }
SettingsList.Numbers = {
	{ id = "Effects", default = 100, min = 0, max = 100, step = 5 }, -- volumes, in %
	{ id = "Music", default = 100, min = 0, max = 100, step = 5 },
	{ id = "StickSpeed", default = 100, min = 20, max = 300, step = 5 }, -- % of Config.Input.StickSensitivity
	{ id = "View", default = Config.Camera.FieldOfView, min = 70, max = 110, step = 1 },
} :: { Number }

-- Saved by these ids and Enum.KeyCode names. Two never share a key.
export type Key = { id: string, about: string, default: string }
SettingsList.Keys = {
	{ id = "Forward", about = "Skate forward", default = "W" },
	{ id = "Back", about = "Skate back", default = "S" },
	{ id = "Left", about = "Turn left", default = "A" },
	{ id = "Right", about = "Turn right", default = "D" },
	{ id = "Sprint", about = "Sprint", default = "LeftShift" },
	{ id = "Carve", about = "Carve", default = "LeftControl" },
	{ id = "Jump", about = "Jump", default = "Space" },
	{ id = "Stop", about = "Hard stop", default = "C" },
	{ id = "Watch", about = "Watch the puck", default = "MouseLeftButton" },
	{ id = "Look", about = "Look around", default = "MouseRightButton" },
	{ id = "Puck", about = "Bring the puck to you", default = "R" },
	{ id = "List", about = "Players and score", default = "Tab" },
	{ id = "Mouse", about = "Mouse on or off", default = "M" },
	{ id = "Lobby", about = "Back to the lobby", default = "L" },
	{ id = "Controls", about = "Show the controls", default = "H" },
	{ id = "LineUp", about = "Practice: line up pucks", default = "T" },
	{ id = "Goalies", about = "Practice: goalies", default = "G" },
	{ id = "Invite", about = "Practice: invite friends", default = "I" },
	{ id = "Skip", about = "Tutorial: skip a step", default = "N" },
} :: { Key }

-- Roblox's own keys, and the ones for testing.
local TAKEN = { Unknown = true, Escape = true, Slash = true, Print = true, LeftMeta = true, RightMeta = true, LeftSuper = true, RightSuper = true, Menu = true }
local MOUSE = { MouseLeftButton = true, MouseRightButton = true, MouseMiddleButton = true }
local known: { [string]: boolean } = {}
for _, key in Enum.KeyCode:GetEnumItems() do
	if key.Value < 1000 then -- the rest are gamepads and pointers
		known[key.Name] = true
	end
end
function SettingsList.canUse(key: any): boolean
	return typeof(key) == "string" and (MOUSE[key] or (known[key] and not TAKEN[key] and not string.match(key, "^F%d+$"))) == true
end

export type Values = { numbers: { [string]: number }, keys: { [string]: string } }

-- Everything filled in and allowed, whatever `text` holds.
function SettingsList.read(text: any): Values
	local ok, raw = false, nil :: any
	if typeof(text) == "string" and text ~= "" and #text <= 2000 then
		ok, raw = pcall(HttpService.JSONDecode, HttpService, text)
	end
	local numbers = if ok and typeof(raw) == "table" and typeof(raw.numbers) == "table" then raw.numbers else {}
	local keys = if ok and typeof(raw) == "table" and typeof(raw.keys) == "table" then raw.keys else {}
	local out: Values = { numbers = {}, keys = {} }
	for _, n in SettingsList.Numbers do
		local v = numbers[n.id]
		out.numbers[n.id] = if typeof(v) == "number" and v == v then math.clamp(math.round(v / n.step) * n.step, n.min, n.max) else n.default
	end
	-- Their own choices first, then the defaults. A default that's in use by then makes way for one
	-- that isn't.
	local used: { [string]: boolean } = {}
	for _, k in SettingsList.Keys do
		local key = keys[k.id]
		if SettingsList.canUse(key) and not used[key] then
			out.keys[k.id] = key
			used[key] = true
		end
	end
	for _, k in SettingsList.Keys do
		if not out.keys[k.id] then
			local key = k.default
			if used[key] then
				for _, other in SettingsList.Keys do
					if not used[other.default] then
						key = other.default
						break
					end
				end
			end
			out.keys[k.id] = key
			used[key] = true
		end
	end
	return out
end

function SettingsList.write(values: Values): string
	local numbers, keys, any = {}, {}, false
	for _, n in SettingsList.Numbers do
		if values.numbers[n.id] ~= n.default then
			numbers[n.id] = values.numbers[n.id]
			any = true
		end
	end
	for _, k in SettingsList.Keys do
		if values.keys[k.id] ~= k.default then
			keys[k.id] = values.keys[k.id]
			any = true
		end
	end
	return if any then HttpService:JSONEncode({ numbers = numbers, keys = keys }) else ""
end

return SettingsList
