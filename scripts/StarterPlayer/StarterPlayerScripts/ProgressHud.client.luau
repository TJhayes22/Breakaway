--!strict
-- ProgressHud (client only): your level, XP and biscuits (docs/PROGRESSION_PLAN.md §8).
--   * In the lobby, top left: your name, level, XP bar and biscuits (player attributes XP and
--     Coins), and the DAILY (DailyScreen), PACKS (PackScreen) and SHOP (ShopScreen) buttons. Not on the right:
--     Roblox's own player list is there.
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
local Kit = require(script.Parent:WaitForChild("Kit"))

local TOAST_TIME = 2.2 -- s
local SUMMARY_TIME = 7.6 -- s; the final score stays 8
local LINE_EVERY = 0.3 -- s between the lines
local FILL_TIME = 1.8 -- s the bar takes
local GOLD = Color3.fromRGB(255, 214, 90)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Rewards") :: RemoteEvent

local gui = Kit.screenGui("ProgressHud", 19) -- over the menu screens, for the tutorial's toast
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
	local chip = Kit.plate(parent, "Level", x, y, 52, 36, Kit.Blue, { cut = 8 })
	local level = Kit.title(chip, "Number", "1", 17, 0, 6, 52, Kit.White, Kit.Middle)
	local back = Kit.bar(parent, "Bar", x + 64, y + 2, w - 64, 11, Kit.Line)
	local fill = Kit.bar(back, "Fill", 0, 0, 0, 11, Kit.Blue)
	local amount = Kit.text(parent, "Amount", "", 16, x + 64, y + 15, w - 64, Kit.Gray)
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

local top = Kit.group(gui, "Lobby", 20, 68, 372, 246)
top.Visible = false
Kit.fit(top, 0.55, 1.3)
local tag = Kit.plate(top, "Tag", 0, 0, 372, 92, Kit.White, { cut = 16, edge = Kit.Line })
local chip = Kit.plate(tag, "Level", 0, 0, 86, 92, Kit.Blue, { cut = 16 })
Kit.text(chip, "Head", "LEVEL", 14, 0, 12, 86, Kit.White, Kit.Middle)
local level = Kit.title(chip, "Number", "1", 30, 0, 36, 86, Kit.White, Kit.Middle)
Kit.title(tag, "Name", string.upper(player.DisplayName), 16, 104, 11, 250)
local progress = Kit.group(tag, "Progress", 104, 42, 252, 42)
local track = Kit.bar(progress, "Bar", 0, 0, 252, 11, Kit.Line)
local filled = Kit.bar(track, "Fill", 0, 0, 0, 11, Kit.Blue)
local amount = Kit.text(progress, "Amount", "", 16, 0, 15, 150, Kit.Gray)
Kit.biscuit(progress, 158, 15, 25)
local coins = Kit.title(progress, "Coins", "", 14, 188, 16, 70)
local off = Kit.text(tag, "Off", "Progress unavailable right now", 16, 104, 46, 250, Kit.Gray)

-- DAILY and PACKS: a name, a line under it, and a red mark when something is waiting.
local function tile(name: string, title: string, x: number): (TextButton, TextLabel, Frame, TextLabel)
	local b = Kit.button(top, name, "", 10, x, 102, 181, 66, Kit.White, { cut = 13, edge = Kit.Line })
	Kit.title(b, "Name", title, 16, 18, 9, 110)
	local line = Kit.text(b, "Line", "", 16, 18, 34, 150, Kit.Gray)
	local mark = Kit.plate(b, "Badge", 134, 17, 36, 32, Kit.Red, { slant = 8 })
	return b, line, mark, Kit.title(mark, "Count", "!", 15, 0, 5, 36, Kit.White, Kit.Middle)
end
local daily, dailyLine, dot = tile("Daily", "DAILY", 0)
daily.Activated:Connect(function()
	if Screens.current() == "Daily" then
		Screens.close("Daily")
	elseif not player:GetAttribute("JoinAt") then
		Screens.open("Daily")
	end
end)
local packs, packsLine, badge, badgeCount = tile("Packs", "PACKS", 191)
packs.Activated:Connect(function()
	if not player:GetAttribute("JoinAt") then
		Screens.open("Packs")
	end
end)

local shop = Kit.button(top, "Shop", "", 10, 0, 178, 372, 52, Kit.Blue, { cut = 13 })
Kit.title(shop, "Name", "SHOP", 16, 18, 14, 110, Kit.White)
Kit.text(shop, "Line", "Packs, featured items, codes", 16, 112, 14, 244, Kit.Pale, Kit.Right)
shop.Activated:Connect(function()
	if not player:GetAttribute("JoinAt") then
		Screens.open("Shop")
	end
end)

local function refresh()
	local xp, have = player:GetAttribute("XP"), player:GetAttribute("Coins")
	local ready = typeof(xp) == "number" and typeof(have) == "number"
	local screen = Screens.current() -- the other windows need the room
	top.Visible = ready and player:GetAttribute("OnIce") ~= true and (screen == "" or (screen == "Daily" and gui.AbsoluteSize.X >= 1300)) -- beside Daily only with room for both
	local isOff = player:GetAttribute("ProgressOff") == true
	off.Visible = isOff
	progress.Visible, chip.Visible, daily.Visible = not isOff, not isOff, not isOff
	packs.Visible = not isOff and #Items.List > 0 -- else nothing to win yet
	shop.Visible = packs.Visible
	dot.Visible = DailyScreen.claimable() ~= nil
	local waitingPacks = PackScreen.count()
	badge.Visible = waitingPacks > 0
	badgeCount.Text = if waitingPacks > 99 then "99+" else tostring(waitingPacks)
	packsLine.Text = if waitingPacks > 0 then "Ready to open" else "None right now"
	if ready then
		local n, into, cost = Levels.fromXp(xp :: number)
		level.Text = tostring(n)
		filled.Size = UDim2.new(into / cost, 0, 1, 0)
		amount.Text = string.format("%s / %s XP", commas(into), commas(cost))
		coins.Text = commas(have :: number)
		local tasks = DailyScreen.read()
		dailyLine.Text = if dot.Visible then "Reward ready"
			elseif tasks then string.format("%d of %d done", DailyScreen.done(tasks), #tasks)
			else ""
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

local toast = Kit.text(gui, "Toast", "", 22, 0, 0, 600, GOLD, Kit.Middle)
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, 176) -- under the goal text, clear of the net
toast.TextStrokeTransparency = 0.4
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

local W, ROW = 440, 30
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
	local panel = Kit.plate(gui, "Summary", 0, 0, W, 62 + rows * ROW + 102, Kit.White, { cut = 20, edge = Kit.Blue, edgeSize = 3 })
	shown = panel
	panel.AnchorPoint = Vector2.new(0.5, 0)
	local short = gui.AbsoluteSize.Y < 600 -- phones: right under the winner, over the final score
	local gap = if short then 52 else 100
	panel.Position = UDim2.new(0.5, 0, 0.3, gap)
	local fit = Instance.new("UIScale")
	fit.Scale = math.clamp((gui.AbsoluteSize.Y * 0.7 - gap - 10) / panel.Size.Y.Offset, 0.5, 1)
	fit.Parent = panel
	Kit.title(panel, "Title", string.upper(info.title), 18, 28, 20, W - 56)

	local y = 58
	local lines: { { TextLabel } } = {}
	for _, line in info.lines do
		local l = Kit.text(panel, "Line", line.text, 19, 28, y, 260)
		local r = Kit.text(panel, "Xp", "+" .. line.xp .. " XP", 19, W - 148, y, 120, Kit.Blue, Kit.Right)
		l.Visible, r.Visible = false, false
		table.insert(lines, { l, r })
		y += ROW
	end
	if info.note then
		Kit.text(panel, "Note", info.note, 17, 28, y, W - 56, Kit.Gray)
		y += ROW
	end
	local bar = levelBar(panel, 28, y + 8, W - 56)
	local level = bar.set(info.from)
	Kit.biscuit(panel, 28, y + 56, 30)
	local earned = Kit.title(panel, "Earned", "+" .. info.coins, 16, 68, y + 59, 90)
	local up = Kit.title(panel, "LevelUp", "", 15, 160, y + 59, W - 188, Kit.Blue, Kit.Right)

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
