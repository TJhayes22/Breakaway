--!strict
-- ProgressHud (client only): your level, XP and biscuits (docs/PROGRESSION_PLAN.md §8).
--   * In the lobby, along the top: level, XP bar and biscuits (player attributes XP and Coins),
--     and the DAILY (DailyScreen) and PACKS (PackScreen) buttons.
--   * During a match only a short "+20 XP" for a goal, an assist or a finished daily task.
--   * After the final score: what the match paid, line by line, with the bar filling up.
-- The last two come from the server (RemoteEvent Rewards, ServerScriptService.Rewards).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Levels = require(ReplicatedStorage.Levels)
local Items = require(ReplicatedStorage.Items)
local DailyScreen = require(script.Parent:WaitForChild("DailyScreen"))
local PackScreen = require(script.Parent:WaitForChild("PackScreen"))
local Screens = require(script.Parent:WaitForChild("Screens"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local TOAST_TIME = 2.2 -- s
local SUMMARY_TIME = 7.6 -- s; the final score stays 8
local LINE_EVERY = 0.3 -- s between the lines
local FILL_TIME = 1.8 -- s the bar takes
local GOLD = Color3.fromRGB(255, 214, 90)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Rewards") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "ProgressHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 19 -- over the menu screens, for the tutorial's toast
gui.Parent = player:WaitForChild("PlayerGui")

local function commas(n: number): string
	local s = tostring(math.floor(n))
	local count
	repeat
		s, count = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
	until count == 0
	return s
end

type Bar = { set: (xp: number) -> number }
-- A level chip and an XP bar.
local function levelBar(parent: Frame, x: number, y: number, w: number): Bar
	local chip = Ui.box(parent, "Level", x, y, 46, 30, Ui.Go, 7)
	local level = Ui.text(chip, "Number", "1", 18, 0, 3, 46, nil, Ui.Middle)
	local back = Ui.box(parent, "Bar", x + 56, y + 5, w - 56, 20, Ui.Mid, 7)
	local fill = Ui.box(back, "Fill", 0, 0, 0, 20, Ui.Go, 7)
	local amount = Ui.text(back, "Amount", "", 13, 0, 0, w - 56, nil, Ui.Middle)
	amount.ZIndex = 2
	return {
		set = function(xp: number): number
			local n, into, cost = Levels.fromXp(xp)
			level.Text = tostring(n)
			fill.Size = UDim2.new(into / cost, 0, 1, 0)
			amount.Text = string.format("%s / %s XP", commas(into), commas(cost))
			return n
		end,
	}
end

---------------------------------------------------------------------------------------------
-- The lobby

local top = Ui.box(gui, "Lobby", 0, 0, 430, 46, Ui.Dark, 10)
top.AnchorPoint = Vector2.new(0.5, 0)
top.Position = UDim2.new(0.5, -132, 0, 12)
top.BackgroundTransparency = 0.15
top.Visible = false
local topBar = levelBar(top, 8, 8, 290)
Ui.biscuit(top, 312, 8, 30)
local coins = Ui.text(top, "Coins", "", 18, 350, 11, 76)
local daily = Ui.button(top, "Daily", "DAILY", 16, 438, 0, 124, 46, Ui.Go)
daily.Activated:Connect(function()
	if Screens.current() == "Daily" then
		Screens.close("Daily")
	elseif not player:GetAttribute("JoinAt") then
		Screens.open("Daily")
	end
end)
local packs = Ui.button(top, "Packs", "PACKS", 16, 570, 0, 124, 46, Ui.Mid)
packs.Activated:Connect(function()
	if not player:GetAttribute("JoinAt") then
		Screens.open("Packs")
	end
end)
local dot = Ui.box(daily, "Badge", 106, -8, 28, 24, Color3.fromRGB(225, 50, 60), 12) -- a reward to claim
Ui.text(dot, "Mark", "!", 15, 0, 1, 28, nil, Ui.Middle)
local badge = Ui.box(packs, "Badge", 106, -8, 28, 24, Color3.fromRGB(225, 50, 60), 12)
local badgeCount = Ui.text(badge, "Count", "", 14, 0, 2, 28, nil, Ui.Middle)
local off = Ui.text(top, "Off", "Progress unavailable right now", 15, 0, 12, 430, Ui.Gray, Ui.Middle)

local function refresh()
	local xp, have = player:GetAttribute("XP"), player:GetAttribute("Coins")
	local ready = typeof(xp) == "number" and typeof(have) == "number"
	local screen = Screens.current() -- on Packs it would give away what's inside, on Customize it's in the way
	top.Visible = ready and player:GetAttribute("OnIce") ~= true and screen ~= "Packs" and screen ~= "Customize"
	local isOff = player:GetAttribute("ProgressOff") == true
	for _, child in top:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = (child == off) == isOff
		end
	end
	if #Items.List == 0 then
		packs.Visible = false -- nothing to win yet
	end
	dot.Visible = DailyScreen.claimable() ~= nil
	local waitingPacks = PackScreen.count()
	badge.Visible = waitingPacks > 0
	badgeCount.Text = if waitingPacks > 99 then "99+" else tostring(waitingPacks)
	packs.BackgroundColor3 = if waitingPacks > 0 then Color3.fromRGB(214, 140, 20) else Ui.Mid
	if ready then
		topBar.set(xp :: number)
		coins.Text = commas(have :: number)
		local tasks = DailyScreen.read()
		if tasks then
			daily.Text = string.format("DAILY  %d/%d", DailyScreen.done(tasks), #tasks)
		end
	end
end
for _, name in { "XP", "Coins", "ProgressOff", "OnIce", "Daily", "Streak" } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
Screens.Changed:Connect(refresh);
(player:WaitForChild("Packs", math.huge) :: Instance).AttributeChanged:Connect(refresh)
refresh()

---------------------------------------------------------------------------------------------
-- "+20 XP  Goal", one after the other

local toast = Ui.text(gui, "Toast", "", 22, 0, 0, 600, GOLD, Ui.Middle)
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0.3, 122)
toast.TextStrokeTransparency = 0.5
toast.Visible = false
local waiting: { string } = {}
local function showToast(text: string)
	table.insert(waiting, text)
	if toast.Visible then
		return
	end
	toast.Visible = true
	task.spawn(function()
		while #waiting > 0 do
			toast.Text = table.remove(waiting, 1) :: string
			task.wait(TOAST_TIME)
		end
		toast.Visible = false
	end)
end

---------------------------------------------------------------------------------------------
-- After the match

local W, ROW = 380, 28
local summaries = 0
local shown: Frame? = nil

local function showSummary(info: any)
	summaries += 1
	local this = summaries
	if shown then
		shown:Destroy()
	end
	table.clear(waiting) -- the summary says it all
	toast.Text = ""
	local rows = #info.lines + (if info.note then 1 else 0)
	local panel = Ui.box(gui, "Summary", 0, 0, W, 50 + rows * ROW + 88, Ui.Dark, 12)
	shown = panel
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0.3, 100) -- under the final score
	panel.BackgroundTransparency = 0.1
	local fit = Instance.new("UIScale")
	fit.Scale = math.clamp((gui.AbsoluteSize.Y * 0.7 - 110) / panel.Size.Y.Offset, 0.5, 1)
	fit.Parent = panel
	Ui.text(panel, "Title", info.title, 20, 20, 14, W - 40)

	local y = 48
	local lines: { { TextLabel } } = {}
	for _, line in info.lines do
		local l = Ui.text(panel, "Line", line.text, 16, 20, y, 230)
		local r = Ui.text(panel, "Xp", "+" .. line.xp .. " XP", 16, W - 140, y, 120, nil, Ui.Right)
		l.Visible, r.Visible = false, false
		table.insert(lines, { l, r })
		y += ROW
	end
	if info.note then
		Ui.text(panel, "Note", info.note, 14, 20, y, W - 40, Ui.Gray)
		y += ROW
	end
	local bar = levelBar(panel, 20, y + 6, W - 40)
	local level = bar.set(info.from)
	Ui.biscuit(panel, 20, y + 48, 28)
	local earned = Ui.text(panel, "Earned", "+" .. info.coins, 18, 56, y + 50, 90)
	local up = Ui.text(panel, "LevelUp", "", 18, 140, y + 50, W - 160, GOLD, Ui.Right)

	task.spawn(function()
		for _, pair in lines do
			task.wait(LINE_EVERY)
			for _, l in pair do
				l.Visible = true
			end
		end
		task.wait(LINE_EVERY)
		local start = os.clock()
		local share = 0
		while share < 1 and this == summaries do
			share = math.min(1, (os.clock() - start) / FILL_TIME)
			local eased = TweenService:GetValue(share, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			local now = bar.set(math.floor(info.from + (info.to - info.from) * eased + 0.5))
			if now > level then
				level = now
				up.Text = "LEVEL " .. now .. "!" .. (if #Items.List > 0 then "  +PACK" else "")
				earned.Text = "+" .. info.coins + Levels.coinsBetween(info.from, info.from + (info.to - info.from) * eased + 0.5)
			end
			RunService.RenderStepped:Wait()
		end
		earned.Text = "+" .. info.coins + info.levelCoins
	end)
	task.delay(SUMMARY_TIME, function()
		if this == summaries then
			panel:Destroy()
			shown = nil
		end
	end)
end

remote.OnClientEvent:Connect(function(info: any)
	if info.kind == "Toast" then
		showToast("+" .. info.xp .. " XP   " .. info.text)
	elseif info.kind == "Match" then
		showSummary(info)
	end
end)
