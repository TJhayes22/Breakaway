--!strict
-- TutorialHud (client only): the tutorial's text, along the top where the score is in a match
-- (docs/LOBBY_PLAN.md §16): the step, what to do, its keys and how far along you are. Once
-- you're stuck for a while, a hint, and then N to skip (on touch screens a SKIP button, and the
-- steps' own words for thumbs). All of it comes from
-- ReplicatedStorage.Tutorial and TutorialSteps. A soft ping for each bit of progress, a higher
-- one when a step is done.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Steps = require(ReplicatedStorage.TutorialSteps)
local Kit = require(script.Parent:WaitForChild("Kit"))
local Settings = require(script.Parent:WaitForChild("Settings"))
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))
local TopRow = require(script.Parent:WaitForChild("TopRow"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local player = Players.LocalPlayer
local state = ReplicatedStorage:WaitForChild("Tutorial")
local skip = ReplicatedStorage:WaitForChild("TutorialSkip") :: RemoteEvent

local W, H = 640, 106

local gui = Kit.screenGui("TutorialHud", 10)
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

local box = Kit.plate(gui, "Box", 0, 0, W, H, Kit.White, { cut = 16, edge = Kit.Line })
Kit.fit(box, 0.62, 1.15)
TopRow.seat(box, 12)
local count = Kit.text(box, "Count", "", 15, 22, 7, 360, Kit.Gray)
local progress = Kit.title(box, "Progress", "", 18, W - 152, 10, 130, Kit.Blue, Kit.Right)
local title = Kit.text(box, "Title", "", 24, 22, 28, W - 44)
local keys = Kit.group(box, "Keys", 22, 67, W - 44, 30)

local more = Kit.plate(box, "More", 40, H + 8, W - 80, 32, Kit.Ink, { slant = 9 })
local hint = Kit.text(more, "Hint", "", 17, 16, 3, W - 112, Kit.White, Kit.Middle)

local skipButton = Kit.button(box, "Skip", "SKIP STEP", 15, W / 2 - 95, H + 48, 190, 50, Kit.Blue, { cut = 12 })
skipButton.Visible = false
skipButton.Activated:Connect(function()
	if state:GetAttribute("CanSkip") then
		skip:FireServer()
	end
end)

local PING_VOLUME = 0.35
local ping = Instance.new("AudioPlayer")
ping.Name = "TutorialPing"
ping.Asset = "rbxasset://sounds/electronicpingshort.wav" -- comes with Roblox
ping.Volume = PING_VOLUME
do
	local out = SoundLevels.fader("Effects")
	local wire = Instance.new("Wire")
	wire.SourceInstance = ping
	wire.TargetInstance = out
	wire.Parent = out
	ping.Parent = SoundService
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
	local touch = TouchControls.usingTouch()
	local pairsOf = if step
		then (if touch then step.touchKeys else step.keys)
		elseif touch then { { "LOBBY", "Back to the lobby" } }
		else { { "{Lobby}", "Back to the lobby" }, { "{Controls}", "All the controls" } }
	for _, pair in pairsOf do
		local key = Settings.fill(pair[1])
		local w = if #key > 4 then 84 else 46
		Kit.key(keys, key, x, 0, w)
		Kit.text(keys, "About", pair[2], 18, x + w + 10, 0, 190)
		x += w + 200
	end
end

local function refresh()
	gui.Enabled = state:GetAttribute("On") == true and player:GetAttribute("OnIce") == true and player:GetAttribute("MenuOpen") ~= true
	local i = (state:GetAttribute("Step") :: number?) or 1
	local phase = state:GetAttribute("Phase")
	local step = Steps.List[i]
	fade(phase == "Move")
	local touch = TouchControls.usingTouch()
	skipButton.Visible = touch and phase ~= "End" and phase ~= "Nice" and state:GetAttribute("CanSkip") == true
	if phase == "End" then
		count.Text = "TUTORIAL"
		title.Text = "You're ready!"
		title.TextColor3 = Kit.Green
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
	title.TextColor3 = if done then Kit.Green else Kit.Ink
	progress.Text = if step.need > 1 then string.format("%d / %d", state:GetAttribute("Progress") or 0, step.need) else ""
	more.Visible = not done and state:GetAttribute("Hint") == true
	hint.Text = if touch
		then step.touchHint
		else Settings.fill(if state:GetAttribute("CanSkip") then step.hint .. "   {Skip}: skip" else step.hint)
	showKeys(i)
end
state.AttributeChanged:Connect(refresh)
player:GetAttributeChangedSignal("OnIce"):Connect(refresh)
Settings.Changed:Connect(function()
	shown = -1
	refresh()
end)
player:GetAttributeChangedSignal("MenuOpen"):Connect(refresh)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	shown = -1
	refresh()
end)
refresh()

UserInputService.InputBegan:Connect(function(input, processed)
	if Settings.matches(input, "Skip") and not processed and gui.Enabled and state:GetAttribute("CanSkip") then
		skip:FireServer()
	end
end)
