--!strict
-- TopIcons (client only): our round buttons beside Roblox's own at the top left (docs/STATS_PLAN.md
-- §5). Roblox can't add buttons to its bar, but it says which space there is free
-- (GuiService.TopbarInset), so ours start where its buttons end, with or without chat and mic.
-- On touch screens they're only there in the lobby: on the ice the score needs the room.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent:WaitForChild("Kit"))
local MenuSounds = require(script.Parent:WaitForChild("MenuSounds"))
local Screens = require(script.Parent:WaitForChild("Screens"))

local SIZE, GAP = 44, 8
local DARK, LIT = Color3.fromRGB(18, 18, 21), Color3.fromRGB(62, 64, 72) -- as Roblox's
local CLEAR = 0.08

local player = Players.LocalPlayer
local gui = Kit.screenGui("TopIcons", 17) -- behind the windows
gui.Parent = player:WaitForChild("PlayerGui")
local row = Kit.group(gui, "Row", 0, 0, 10, SIZE)

local function bars(parent: Instance)
	for i, h in { 9, 18, 13 } do
		Kit.box(parent, "Bar", 13 + (i - 1) * 7, 31 - h, 4, h, Kit.White, 1)
	end
end
local function sliders(parent: Instance)
	for i, at in { 24, 14, 20 } do
		local y = 7 + i * 7
		Kit.box(parent, "Line", 11, y, 22, 2, Kit.White)
		Kit.box(parent, "Knob", at, y - 2, 6, 6, Kit.White, 3)
	end
end
local function question(parent: Instance)
	local l = Kit.text(parent, "Mark", "?", 26, 0, 0, SIZE, Kit.White, Kit.Middle)
	l.Size = UDim2.fromScale(1, 1)
end

local buttons: { [string]: TextButton } = {}
local function paint()
	for name, b in buttons do
		b.BackgroundColor3 = if Screens.current() == name or b.GuiState == Enum.GuiState.Hover then LIT else DARK
	end
end
for i, spec in { { "Settings", sliders }, { "Stats", bars }, { "Controls", question } } :: { { any } } do
	local name = spec[1]
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.fromOffset(SIZE, SIZE)
	b.Position = UDim2.fromOffset((i - 1) * (SIZE + GAP), 0)
	b.BackgroundTransparency = CLEAR
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Text = ""
	b.Parent = row
	Kit.round(b, SIZE / 2)
	spec[2](b)
	b.Activated:Connect(function()
		if Screens.current() == name then
			Screens.close(name)
		elseif not player:GetAttribute("Travel") then
			Screens.open(name)
		end
	end)
	b:GetPropertyChangedSignal("GuiState"):Connect(paint)
	MenuSounds.button(b)
	buttons[name] = b
end

local function place()
	local free = GuiService.TopbarInset
	row.Position = UDim2.fromOffset(free.Min.X + GAP, free.Min.Y + (free.Height - SIZE) / 2)
	local screen = Screens.current()
	row.Visible = (player:GetAttribute("OnIce") ~= true or UserInputService.PreferredInput ~= Enum.PreferredInput.Touch) and screen ~= "Packs" and screen ~= "Customize"
	paint()
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)
player:GetAttributeChangedSignal("OnIce"):Connect(place)
Screens.Changed:Connect(place)
place()
