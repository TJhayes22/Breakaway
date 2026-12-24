--!strict
-- TutorialHud (client only): the tutorial's text, along the top where the score is in a match
-- (docs/LOBBY_PLAN.md §16): the step, what to do, its keys and how far along you are. Once
-- you're stuck for a while, a hint, and then N to skip. All of it comes from
-- ReplicatedStorage.Tutorial and TutorialSteps. A soft ping for each bit of progress, a higher
-- one when a step is done.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Steps = require(ReplicatedStorage.TutorialSteps)
local Ui = require(script.Parent:WaitForChild("Ui"))

local player = Players.LocalPlayer
local state = ReplicatedStorage:WaitForChild("Tutorial")
local skip = ReplicatedStorage:WaitForChild("TutorialSkip") :: RemoteEvent

local W, H = 600, 94
local GREEN = Color3.fromRGB(110, 235, 150)

local gui = Instance.new("ScreenGui")
gui.Name = "TutorialHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 10
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

-- Black while you're put at the next step's start.
local black = Instance.new("Frame")
black.Name = "Black"
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BackgroundTransparency = 1
black.BorderSizePixel = 0
black.ZIndex = 0
black.Parent = gui
local dark = false
local function fade(to: boolean)
	if dark ~= to then
		dark = to
		TweenService:Create(black, TweenInfo.new(Steps.FadeTime), { BackgroundTransparency = if to then 0 else 1 }):Play()
	end
end

local box = Ui.box(gui, "Box", 0, 0, W, H, Ui.Dark, 12)
box.AnchorPoint = Vector2.new(0.5, 0)
box.Position = UDim2.new(0.5, 0, 0, 12)
box.BackgroundTransparency = 0.15
local count = Ui.text(box, "Count", "", 12, 16, 8, 300, Ui.Gray)
local progress = Ui.text(box, "Progress", "", 20, W - 136, 8, 120, GREEN, Ui.Right)
local title = Ui.text(box, "Title", "", 21, 16, 24, W - 32)
local keys = Ui.box(box, "Keys", 16, 56, W - 32, 30, Ui.Dark)
keys.BackgroundTransparency = 1

local more = Ui.box(gui, "More", 0, 0, W, 28, Ui.Dark, 8)
more.AnchorPoint = Vector2.new(0.5, 0)
more.Position = UDim2.new(0.5, 0, 0, 12 + H + 4)
more.BackgroundTransparency = 0.25
local hint = Ui.text(more, "Hint", "", 14, 12, 4, W - 24, Color3.fromRGB(255, 220, 120), Ui.Middle)

local PING_VOLUME = 0.35
local ping = Instance.new("AudioPlayer")
ping.Name = "TutorialPing"
ping.Asset = "rbxasset://sounds/electronicpingshort.wav" -- comes with Roblox
ping.Volume = PING_VOLUME
do
	local out = Instance.new("AudioDeviceOutput")
	out.Name = "TutorialOutput"
	out.Parent = SoundService
	local wire = Instance.new("Wire")
	wire.SourceInstance = ping
	wire.TargetInstance = out
	wire.Parent = out
	ping.Parent = out
end
local heard = 0 -- steps done and progress so far, in one number
local function sound(i: number, progressed: number, done: boolean)
	local now = i * 100 + (if done then 99 else progressed)
	if now > heard and Config.Sound.Enabled and (progressed > 0 or done) then
		ping:Stop()
		ping.PlaybackSpeed = if done then 1.5 else 1
		ping.TimePosition = 0
		ping:Play()
	end
	heard = math.max(heard, now)
end

local shown = 0 -- the step whose keys are there
local function showKeys(i: number)
	if shown == i then
		return
	end
	shown = i
	keys:ClearAllChildren()
	local x = 0
	local step = Steps.List[i]
	for _, pair in if step then step.keys else { { "L", "Back to the lobby" }, { "H", "All the controls" } } do
		local w = if #pair[1] > 4 then 70 else 46
		local cap = Ui.box(keys, "Key", x, 0, w, 28, Ui.Mid, 6)
		Ui.text(cap, "Label", pair[1], 15, 0, 3, w, nil, Ui.Middle)
		Ui.text(keys, "About", pair[2], 15, x + w + 10, 3, 170)
		x += w + 190
	end
end

local function refresh()
	gui.Enabled = state:GetAttribute("On") == true and player:GetAttribute("OnIce") == true and player:GetAttribute("MenuOpen") ~= true
	local i = (state:GetAttribute("Step") :: number?) or 1
	local phase = state:GetAttribute("Phase")
	local step = Steps.List[i]
	fade(phase == "Move")
	if phase == "End" then
		count.Text = "TUTORIAL"
		title.Text = "You're ready!"
		title.TextColor3 = GREEN
		progress.Text = ""
		more.Visible = false
		showKeys(0)
		return
	end
	local done = phase == "Nice"
	if gui.Enabled then
		sound(i, (state:GetAttribute("Progress") :: number?) or 0, done)
	end
	count.Text = string.format("STEP %d OF %d   %s", i, #Steps.List, step.title)
	title.Text = if done then step.done or "Nice!" else step.text
	title.TextColor3 = if done then GREEN else Ui.White
	progress.Text = if step.need > 1 then string.format("%d / %d", state:GetAttribute("Progress") or 0, step.need) else ""
	more.Visible = not done and state:GetAttribute("Hint") == true
	hint.Text = if state:GetAttribute("CanSkip") then step.hint .. "   N: skip" else step.hint
	showKeys(i)
end
state.AttributeChanged:Connect(refresh)
player:GetAttributeChangedSignal("OnIce"):Connect(refresh)
player:GetAttributeChangedSignal("MenuOpen"):Connect(refresh)
refresh()

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.N and not processed and gui.Enabled and state:GetAttribute("CanSkip") then
		skip:FireServer()
	end
end)
