--!strict
-- GoalCard (client only): the scorer's player card (PlayerCard), sliding in on the left when they
-- score and staying up through the replay. Who scored comes from the server: LastScorerKey on
-- ReplicatedStorage.Match names their row in Match.Stats (MatchServer). Nobody credited, no card.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Levels = require(ReplicatedStorage.Levels)
local TeamSlots = require(ReplicatedStorage.TeamSlots)
local PlayerCard = require(script.Parent:WaitForChild("PlayerCard"))

local HEIGHT = 0.46 -- of the screen
local MOST_WIDTH = 0.3 -- of the screen
local SLIDE = 0.45 -- s

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")
local stats = match:WaitForChild("Stats")
local skaters = workspace:WaitForChild("Skaters")

local gui = Instance.new("ScreenGui")
gui.Name = "GoalCard"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 9 -- over the replay's bars, under the HUD's text
gui.Parent = player:WaitForChild("PlayerGui")

-- Their pictures get painted when they come on the ice, not when they score.
local function prepare(skater: Instance)
	PlayerCard.prepare(skater:GetAttribute("Card"))
end
skaters.ChildAdded:Connect(prepare)
for _, skater in skaters:GetChildren() do
	prepare(skater)
end

local function skaterOf(key: string): Model?
	for _, m in skaters:GetChildren() do
		local userId = m:GetAttribute("UserId")
		if (if typeof(userId) == "number" then "u" .. userId else "b" .. m.Name) == key then
			return m :: Model
		end
	end
	return nil
end

local card: PlayerCard.Card? = nil
local shownKey = ""

local function show(key: string, row: Instance)
	local skater = skaterOf(key)
	local new = PlayerCard.new(gui, skater and skater:GetAttribute("Card"))
	local who = Players:GetPlayerByUserId(tonumber(string.match(key, "^u(%d+)$")) or 0)
	local jersey = skater and skater:GetAttribute("JerseyName") :: any
	local xp = who and who:GetAttribute("XP") :: any
	new.set({
		name = if jersey and jersey ~= "" then jersey else string.upper((row:GetAttribute("Name") :: any) or ""),
		number = (skater and skater:GetAttribute("JerseyNumber") :: any) or "",
		team = (row:GetAttribute("Team") :: any) or "Plain",
		position = (skater and TeamSlots.Names[skater:GetAttribute("Position") :: any]) or "",
		level = if xp then (Levels.fromXp(xp)) else nil,
		goals = (row:GetAttribute("Goals") :: any) or 0,
		assists = (row:GetAttribute("Assists") :: any) or 0,
	})
	if skater then
		new.pose(skater)
	end
	card, shownKey = new, key
	new.frame.Position = UDim2.fromScale(-0.25, 0.54)
	new.frame.Rotation = -14
	TweenService:Create(new.frame, TweenInfo.new(SLIDE, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0.15, 0.54), Rotation = -3 }):Play()
end

local function hide()
	local old = card
	if not old then
		return
	end
	card, shownKey = nil, ""
	local out = TweenService:Create(old.frame, TweenInfo.new(SLIDE * 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(-0.25, 0.54) })
	out.Completed:Once(function()
		old.frame:Destroy()
	end)
	out:Play()
end

RunService.RenderStepped:Connect(function()
	local state = match:GetAttribute("State")
	local key = (match:GetAttribute("LastScorerKey") :: string?) or ""
	local row = if key ~= "" then stats:FindFirstChild(key) else nil
	local want = (state == "Goal" or state == "Replay") and row ~= nil and player:GetAttribute("OnIce") == true
	if card and (not want or key ~= shownKey) then
		hide()
	end
	if want and not card then
		show(key, row :: Instance)
	end
	local now = card
	if now then
		local screen = gui.AbsoluteSize
		now.scale.Scale = math.min(screen.Y * HEIGHT / PlayerCard.Height, screen.X * MOST_WIDTH / PlayerCard.Width)
		now.step(os.clock())
	end
end)
