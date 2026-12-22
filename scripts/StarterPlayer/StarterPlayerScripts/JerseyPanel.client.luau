--!strict
-- JerseyPanel: pick your jersey name and number (docs/CHARACTER_PLAN.md §18). Temporary,
-- until the locker room exists. J opens and closes it.
--
-- It shows a preview in your team's kit (JerseyLettering, the same drawing as on the ice),
-- checks the rules as you type (JerseyRules) and sends the change to the server
-- (ReplicatedStorage.SetJersey), which checks again, filters the name and saves it.
--
-- While it's open the mouse is free (StickInputController reads the LocalPlayer's MenuOpen
-- attribute) and your skating controls are off, so typing doesn't skate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local JerseyRules = require(ReplicatedStorage.JerseyRules)
local JerseyLettering = require(script.Parent:WaitForChild("JerseyLettering"))

local player = Players.LocalPlayer
local controls = player:WaitForChild("Inputs"):WaitForChild("Controls") :: InputContext
local remote = ReplicatedStorage:WaitForChild("SetJersey") :: RemoteFunction
local L = Config.Look

local PANEL = Vector2.new(440, 430)
local PREVIEW = Vector2.new(400, 170)
local FONT = Enum.Font.GothamBold
local DARK = Color3.fromRGB(22, 26, 34)
local MID = Color3.fromRGB(40, 46, 58)

local gui = Instance.new("ScreenGui")
gui.Name = "JerseyPanel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.DisplayOrder = 20
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function text(parent: Instance, t: string, size: number, pos: UDim2, dims: UDim2, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextSize = size
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Text = t
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.Position = pos
	l.Size = dims
	l.Parent = parent
	return l
end

local function box(parent: Instance, placeholder: string, pos: UDim2, dims: UDim2): TextBox
	local b = Instance.new("TextBox")
	b.BackgroundColor3 = MID
	b.BorderSizePixel = 0
	b.Font = FONT
	b.TextSize = 20
	b.TextColor3 = Color3.new(1, 1, 1)
	b.PlaceholderText = placeholder
	b.PlaceholderColor3 = Color3.fromRGB(140, 150, 165)
	b.ClearTextOnFocus = false
	b.Text = ""
	b.Position = pos
	b.Size = dims
	b.Parent = parent
	corner(b, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.Parent = b
	b.TextXAlignment = Enum.TextXAlignment.Left
	return b
end

local function button(parent: Instance, t: string, color: Color3, pos: UDim2, dims: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = FONT
	b.TextSize = 18
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = t
	b.AutoButtonColor = true
	b.Position = pos
	b.Size = dims
	b.Parent = parent
	corner(b, 6)
	return b
end

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BackgroundColor3 = DARK
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Parent = gui
corner(panel, 10)

text(panel, "JERSEY", 24, UDim2.fromOffset(20, 14), UDim2.fromOffset(200, 30))
text(panel, "J to close", 14, UDim2.fromOffset(PANEL.X - 220, 20), UDim2.fromOffset(200, 20), Enum.TextXAlignment.Right).TextColor3 =
	Color3.fromRGB(150, 160, 175)

-- Preview: the back of your jersey in your team's kit.
local preview = Instance.new("Frame")
preview.Position = UDim2.fromOffset(20, 54)
preview.Size = UDim2.fromOffset(PREVIEW.X, PREVIEW.Y)
preview.BorderSizePixel = 0
preview.ClipsDescendants = true
preview.Parent = panel
corner(preview, 8)
local nameArea = Instance.new("Frame")
nameArea.BackgroundTransparency = 1
nameArea.Position = UDim2.fromOffset(0, 8)
nameArea.Size = UDim2.fromOffset(PREVIEW.X, 46)
nameArea.Parent = preview
local numberArea = Instance.new("Frame")
numberArea.BackgroundTransparency = 1
numberArea.Position = UDim2.fromOffset(0, 54)
numberArea.Size = UDim2.fromOffset(PREVIEW.X, 110)
numberArea.Parent = preview

text(panel, "Name", 16, UDim2.fromOffset(20, 236), UDim2.fromOffset(200, 20))
local counter = text(panel, "", 14, UDim2.fromOffset(PANEL.X - 120, 236), UDim2.fromOffset(100, 20), Enum.TextXAlignment.Right)
counter.TextColor3 = Color3.fromRGB(150, 160, 175)
local nameBox = box(panel, "Your name (or leave empty)", UDim2.fromOffset(20, 260), UDim2.fromOffset(PANEL.X - 40, 38))
text(panel, "Number", 16, UDim2.fromOffset(20, 308), UDim2.fromOffset(200, 20))
local numberBox = box(panel, "0-99", UDim2.fromOffset(20, 332), UDim2.fromOffset(90, 38))
local status = text(panel, "", 14, UDim2.fromOffset(124, 332), UDim2.fromOffset(PANEL.X - 144, 38))
status.TextWrapped = true
status.TextColor3 = Color3.fromRGB(190, 200, 215)
local save = button(panel, "Save", Color3.fromRGB(40, 140, 80), UDim2.fromOffset(PANEL.X - 220, 380), UDim2.fromOffset(95, 36))
local close = button(panel, "Close", MID, UDim2.fromOffset(PANEL.X - 115, 380), UDim2.fromOffset(95, 36))

local function mySkater(): Model?
	for _, m in workspace:WaitForChild("Skaters"):GetChildren() do
		if m:IsA("Model") and m:GetAttribute("UserId") == player.UserId then
			return m
		end
	end
	return nil
end

local function kit(): { [string]: any }
	local skater = mySkater()
	local team = skater and skater:GetAttribute("Team")
	return L.Kits[if typeof(team) == "string" and L.Kits[team] then team else L.DefaultKit]
end

-- Redraws the preview and the live checks from what's typed.
local function refresh()
	local k = kit()
	preview.BackgroundColor3 = k.Jersey
	local name = JerseyRules.normalizeName(nameBox.Text)
	local okName, why = JerseyRules.checkName(name)
	local okNumber, number = JerseyRules.checkNumber(numberBox.Text)
	counter.Text = #name .. "/" .. JerseyRules.MaxNameLength
	counter.TextColor3 = if #name > JerseyRules.MaxNameLength then Color3.fromRGB(255, 120, 110) else Color3.fromRGB(150, 160, 175)
	-- Same proportions as the jersey: the name is NameMaxWidth wide at NameHeight cap height.
	local scale = 280 / L.Jersey.NameMaxWidth -- preview pixels per stud
	local style = {
		capHeight = L.Jersey.NameHeight * scale,
		maxWidth = L.Jersey.NameMaxWidth * scale,
		squeezeMin = L.Jersey.NameSqueezeMin,
		fill = k.Text,
		outline = k.Outline,
	}
	JerseyLettering.draw(nameArea, Vector2.new(PREVIEW.X, 46), if okName then name else "", style)
	style.capHeight = 88
	style.maxWidth = PREVIEW.X - 40
	JerseyLettering.draw(numberArea, Vector2.new(PREVIEW.X, 110), if okNumber then number else "", style)
	if not okName then
		status.Text = why or ""
	elseif not okNumber and numberBox.Text ~= "" then
		status.Text = "Numbers 0-99 or 00."
	else
		status.Text = ""
	end
	save.Active = okName and okNumber
	save.AutoButtonColor = save.Active
	save.BackgroundTransparency = if save.Active then 0 else 0.5
end

nameBox:GetPropertyChangedSignal("Text"):Connect(refresh)
numberBox:GetPropertyChangedSignal("Text"):Connect(refresh)

local busy = false
save.Activated:Connect(function()
	if busy or not save.Active then
		return
	end
	busy = true
	status.Text = "Saving..."
	local ok, result = pcall(function()
		return remote:InvokeServer(nameBox.Text, numberBox.Text)
	end)
	busy = false
	if not ok or typeof(result) ~= "table" then
		status.Text = "That didn't work. Try again."
		return
	end
	status.Text = tostring(result.message or "")
	if result.ok then
		nameBox.Text = result.name or ""
		numberBox.Text = result.number or ""
	end
end)

local function setOpen(open: boolean)
	gui.Enabled = open
	player:SetAttribute("MenuOpen", open)
	controls.Enabled = not open -- no skating while typing
	if open then
		local skater = mySkater()
		local name = skater and skater:GetAttribute("JerseyName")
		local number = skater and skater:GetAttribute("JerseyNumber")
		nameBox.Text = if typeof(name) == "string" then name else ""
		numberBox.Text = if typeof(number) == "string" then number else ""
		refresh()
		status.Text = "Names change once a minute."
	else
		nameBox:ReleaseFocus()
		numberBox:ReleaseFocus()
	end
end

close.Activated:Connect(function()
	setOpen(false)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.J and not processed and not UserInputService:GetFocusedTextBox() then
		setOpen(not gui.Enabled)
	end
end)
