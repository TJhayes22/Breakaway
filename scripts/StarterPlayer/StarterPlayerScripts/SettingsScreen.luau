--!strict
-- SettingsScreen (client only; "Settings" in Screens): volumes, stick speed, field of view and every key
-- (docs/STATS_PLAN.md §6). Click a key and press the new one; a key that was in use trades places. On
-- the ice it frees the mouse and stops your skating while it's open (MenuOpen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SettingsList = require(ReplicatedStorage.SettingsList)
local Kit = require(script.Parent:WaitForChild("Kit"))
local MenuSounds = require(script.Parent:WaitForChild("MenuSounds"))
local Settings = require(script.Parent:WaitForChild("Settings"))

local W, H = 1010, 588
local TOP, LEFT_W = 84, 330
local KEYS_X, COL, ROW, ROWS = 378, 294, 39, 10

local player = Players.LocalPlayer
local stopAsking: () -> ()
local _, panel = Kit.window("Settings", "SETTINGS", W, H, nil, function()
	if player:GetAttribute("OnIce") == true then
		player:SetAttribute("MenuOpen", true)
	end
end, function()
	player:SetAttribute("MenuOpen", false)
	stopAsking()
	Settings.save()
end)

---------------------------------------------------------------------------------------------
-- Sliders

local function section(name: string, title: string, y: number, h: number): Frame
	local f = Kit.plate(panel, name, 32, y, LEFT_W, h, Kit.Ice, { cut = 14 })
	Kit.title(f, "Head", title, 12, 18, 10, LEFT_W - 36, Kit.Blue)
	return f
end

local byId: { [string]: SettingsList.Number } = {}
for _, n in SettingsList.Numbers do
	byId[n.id] = n
end
local TRACK = LEFT_W - 36
local redraw: { () -> () } = {}
local dragging: { input: InputObject, move: (number) -> () }? = nil
local function slider(parent: Instance, id: string, about: string, unit: string, y: number)
	local n = byId[id]
	Kit.text(parent, id .. "About", about, 18, 18, y, 210)
	local value = Kit.title(parent, id .. "Value", "", 13, LEFT_W - 118, y + 2, 100, nil, Kit.Right)
	local track = Kit.box(parent, id .. "Track", 18, y + 38, TRACK, 6, Kit.Line, 3)
	local fill = Kit.box(track, "Fill", 0, 0, 10, 6, Kit.Blue, 3)
	local knob = Kit.plate(track, "Knob", 0, -9, 16, 24, Kit.Blue, { cut = 5 })
	local hit = Instance.new("TextButton")
	hit.Name = id
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Position = UDim2.fromOffset(8, y + 24)
	hit.Size = UDim2.fromOffset(TRACK + 20, 34)
	hit.Parent = parent
	local function move(x: number)
		local share = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local v = math.round((n.min + share * (n.max - n.min)) / n.step) * n.step
		if v ~= Settings.get(id) then
			Settings.set(id, v)
			MenuSounds.play(if id == "Effects" then "Click" else "Hover")
		end
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = { input = input, move = move }
			move(input.Position.X)
		end
	end)
	table.insert(redraw, function()
		local v = Settings.get(id)
		local at = (v - n.min) / (n.max - n.min) * TRACK
		fill.Size = UDim2.fromOffset(at, 6)
		knob.Position = UDim2.fromOffset(at - 8, -9)
		value.Text = v .. unit
	end)
end
UserInputService.InputChanged:Connect(function(input)
	local d = dragging
	if d and (input == d.input or (input.UserInputType == Enum.UserInputType.MouseMovement and d.input.UserInputType == Enum.UserInputType.MouseButton1)) then
		d.move(input.Position.X)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if dragging and input == dragging.input then
		dragging = nil
	end
end)

local sound = section("Sound", "SOUND", TOP, 172)
slider(sound, "Effects", "Effects volume", "%", 42)
slider(sound, "Music", "Goal song volume", "%", 104)
local playing = section("Playing", "PLAYING", TOP + 184, 172)
slider(playing, "StickSpeed", "Stick speed", "%", 42)
slider(playing, "View", "Field of view", "", 104)

local reset = Kit.button(panel, "Reset", "RESET EVERYTHING", 13, 32, TOP + 368, LEFT_W, 68, Kit.Ice, { cut = 12 }, Kit.Ink)
local sure = false
reset.Activated:Connect(function()
	if sure then
		sure = false
		reset.Text = "RESET EVERYTHING"
		stopAsking()
		Settings.reset()
	else
		sure = true
		reset.Text = "SURE? CLICK AGAIN"
		task.delay(3, function()
			sure = false
			reset.Text = "RESET EVERYTHING"
		end)
	end
end)

---------------------------------------------------------------------------------------------
-- Keys

local keyBox = Kit.plate(panel, "Keys", KEYS_X, TOP, W - KEYS_X - 32, 46 + ROWS * ROW, Kit.Ice, { cut = 14 })
Kit.title(keyBox, "Head", "KEYS", 12, 18, 10, 200, Kit.Blue)
local note = Kit.text(panel, "Note", "", 17, KEYS_X, TOP + 52 + ROWS * ROW, W - KEYS_X - 32, Kit.Gray)
note.Size = UDim2.fromOffset(W - KEYS_X - 32, 26)

local buttons: { [string]: TextButton } = {}
local about: { [string]: string } = {}
local asking: string? = nil -- the action waiting for its new key
local pressed: string? = nil -- the button of an action that just took this very click as its key
local function help()
	note.Text = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then "Click a key to change it." else "Connect a keyboard to change the keys."
end

local function draw()
	for _, f in redraw do
		f()
	end
	for id, b in buttons do
		local mine = asking == id
		b.Text = if mine then "PRESS A KEY" else Settings.label(id)
		b.BackgroundColor3 = if mine then Kit.Red else Kit.Blue
	end
end
stopAsking = function()
	if asking then
		asking = nil
		draw()
	end
	help()
end

for i, k in SettingsList.Keys do
	about[k.id] = k.about
	local x, y = 14 + (i - 1) // ROWS * (COL - 2), 40 + (i - 1) % ROWS * ROW
	local row = Kit.bar(keyBox, k.id .. "Row", x, y, COL - 14, ROW - 5, Kit.White)
	Kit.text(row, "About", k.about, 17, 10, 4, 172)
	local b = Kit.button(row, "Key", "", 12, COL - 14 - 100, 3, 97, ROW - 11, Kit.Blue, { cut = 6 })
	Kit.shrink(b:FindFirstChild("Label") :: TextLabel, 12, 97)
	buttons[k.id] = b
	b.Activated:Connect(function()
		if pressed == k.id or UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
			return
		end
		asking = k.id
		note.Text = "Press the new key for: " .. k.about .. ". A left click counts on the red button; anywhere else it cancels."
		draw()
	end)
end

UserInputService.InputBegan:Connect(function(input)
	local id = asking
	local key = Settings.named(input)
	if not id or not key then
		return
	end
	if key == "MouseLeftButton" then
		local b = buttons[id]
		local from, to, at = b.AbsolutePosition, b.AbsolutePosition + b.AbsoluteSize, input.Position
		if at.X < from.X or at.X > to.X or at.Y < from.Y or at.Y > to.Y then
			stopAsking()
			return
		end
		pressed = id
	end
	if not SettingsList.canUse(key) then
		note.Text = "That key can't be used. Try another one."
		return
	end
	local other = Settings.bind(id, key)
	asking = nil
	draw()
	note.Text = about[id] .. " is now " .. Settings.label(id) .. "." .. (if other then " " .. about[other] .. " got " .. Settings.label(other) .. " instead." else "")
end)
UserInputService.InputEnded:Connect(function(input)
	if pressed and input.UserInputType == Enum.UserInputType.MouseButton1 then
		task.delay(0.1, function()
			pressed = nil
		end)
	end
end)

Settings.Changed:Connect(draw)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(stopAsking)
help()
draw()

return nil
