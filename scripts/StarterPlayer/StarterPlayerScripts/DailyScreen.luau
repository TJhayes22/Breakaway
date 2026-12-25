--!strict
-- DailyScreen (client only; "Daily" in Screens): the daily reward and today's three tasks
-- (docs/PROGRESSION_PLAN.md §6, §7).
--   * The reward: this week's seven days and a CLAIM button (ReplicatedStorage.ClaimDaily); then
--     the button opens the pack (PackScreen). From the player attribute Streak (DailyReward).
--     The window opens by itself once a day while there's something to claim.
--   * The tasks pay by themselves (player attribute Daily, from PlayerProfile).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local DailyReward = require(ReplicatedStorage.DailyReward)
local DailyTasks = require(ReplicatedStorage.DailyTasks)
local PackArt = require(script.Parent:WaitForChild("PackArt"))
local PackScreen = require(script.Parent:WaitForChild("PackScreen"))
local PackSounds = require(script.Parent:WaitForChild("PackSounds"))
local Screens = require(script.Parent:WaitForChild("Screens"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local W, H = 640, 524
local CELL, CELL_H, GAP = 78, 96, 7
local TASKS, ROW = 262, 58 -- y where the tasks start, and one's height
local OPEN_AFTER = 1.5 -- s in the lobby with nothing else open
local TIERS = { "EASY", "MEDIUM", "HARD" }
local DONE = Color3.fromRGB(80, 200, 110)
local GOLD = Color3.fromRGB(255, 205, 60)

local player = Players.LocalPlayer
local claimDaily = ReplicatedStorage:WaitForChild("ClaimDaily") :: RemoteFunction
local DailyScreen = {}

-- Today's tasks and how far they are, or nil while they aren't loaded.
function DailyScreen.read(): { DailyTasks.Item }?
	local raw = player:GetAttribute("Daily")
	return if typeof(raw) == "string" then DailyTasks.read(raw) else nil
end

function DailyScreen.done(list: { DailyTasks.Item }): number
	local n = 0
	for _, item in list do
		local t = DailyTasks.get(item.id)
		if t and item.n >= t.need then
			n += 1
		end
	end
	return n
end

-- The streak as claiming now would make it, or nil if there's nothing to claim.
function DailyScreen.claimable(): DailyReward.Streak?
	local raw = player:GetAttribute("Streak")
	if typeof(raw) ~= "string" or player:GetAttribute("ProgressOff") == true then
		return nil
	end
	return DailyReward.next(DailyReward.read(raw), DailyTasks.day())
end

local function clockText(s: number): string
	return string.format("%d h %02d min", s // 3600, s % 3600 // 60)
end

local rows: { { [string]: any } } = {}
local cells: { { [string]: any } } = {}
local extra: TextLabel, extraXp: TextLabel, reset: TextLabel, streakText: TextLabel, about: TextLabel
local claim: TextButton
local asking = false
local problem: string? = nil
local got: string? = nil -- the pack claimed here, until it's opened

local function refreshReward()
	local now = DailyReward.read(player:GetAttribute("Streak"))
	local after = DailyScreen.claimable()
	local at = after or now
	local count = if at then at.count else 1
	local reward = DailyReward.reward(count)
	for day, cell in cells do
		local that = DailyReward.reward(count - reward.day + day)
		local claimed = day < reward.day or (day == reward.day and after == nil and now ~= nil)
		local today = day == reward.day and after ~= nil
		cell.frame.BackgroundColor3 = if today then Ui.Mid else Ui.Low
		cell.ring.Enabled = today
		cell.swatch.BackgroundColor3 = PackArt.Colors[that.pack]
		cell.swatch.BackgroundTransparency = if claimed then 0.65 else 0
		cell.check.Visible = claimed
		cell.coins.Text = if that.coins > 0 then "+" .. that.coins else ""
		cell.coins.TextColor3 = if claimed then Ui.Gray else Ui.White
		cell.biscuit.Visible = that.coins > 0
	end
	local days = if after then count - 1 else count
	streakText.Text = if days > 0 and now then string.format("%d day%s in a row", days, if days == 1 then "" else "s") else "Come back every day"
	about.Text = if problem then problem
		elseif after and now and after.count == 1 then "You missed too many days: a new streak starts"
		elseif after and now and after.day - now.day == 2 then "You missed a day. Your streak is safe this time"
		else string.format("Week %d of %d", reward.week, #Config.Progress.StreakWeekCoins)
	about.TextColor3 = if problem then Color3.fromRGB(255, 120, 110) else Ui.Gray
	local canOpen = got ~= nil and PackScreen.count(got) > 0
	claim.Text = if asking then "..."
		elseif after then "CLAIM DAY " .. reward.day
		elseif canOpen then "OPEN YOUR PACK"
		elseif player:GetAttribute("ProgressOff") == true then "UNAVAILABLE RIGHT NOW"
		else "NEXT ONE IN " .. string.upper(clockText(DailyTasks.left()))
	claim.BackgroundColor3 = if after then Ui.Go elseif canOpen then Color3.fromRGB(214, 140, 20) else Ui.Low
	claim.TextColor3 = if after or canOpen then Ui.White else Ui.Gray
	claim.AutoButtonColor = after ~= nil or canOpen
end

local function refresh()
	refreshReward()
	reset.Text = "New ones in " .. clockText(DailyTasks.left())
	local list = DailyScreen.read()
	if not list then
		return
	end
	for i, r in rows do
		local item = list[i]
		local t = item and DailyTasks.get(item.id)
		if t then
			local done = item.n >= t.need
			local n = math.min(item.n, t.need)
			r.text.Text = t.text
			r.xp.Text = if done then "DONE" else "+" .. DailyTasks.xp(t) .. " XP"
			r.xp.TextColor3 = if done then DONE else Ui.White
			r.fill.Size = UDim2.new(n / t.need, 0, 1, 0)
			r.fill.BackgroundColor3 = if done then DONE else Ui.Go
			r.count.Text = if t.kind == "time" then string.format("%d:%02d / %d:00", n // 60, n % 60, t.need // 60) else n .. " / " .. t.need
		end
	end
	local done = DailyScreen.done(list)
	extra.Text = string.format("Finish all three  (%d of 3)", done)
	extraXp.Text = if done >= 3 then "DONE" else "+" .. Config.Progress.AllTasksXp .. " XP"
	extraXp.TextColor3 = if done >= 3 then DONE else Ui.White
end

local _, panel = Ui.screen("Daily", "DAILY REWARD", W, H, refresh, function()
	problem = nil
end)
streakText = Ui.text(panel, "Streak", "", 16, 26, 52, 240, GOLD)
about = Ui.text(panel, "About", "", 14, W - 386, 54, 360, Ui.Gray, Ui.Right)
for day = 1, 7 do
	local f = Ui.box(panel, "Day" .. day, 26 + (day - 1) * (CELL + GAP), 80, CELL, CELL_H, Ui.Low, 8)
	local ring = Instance.new("UIStroke")
	ring.Color = GOLD
	ring.Thickness = 2.5
	ring.Parent = f
	Ui.text(f, "Name", "DAY " .. day, 11, 0, 5, CELL, Ui.Gray, Ui.Middle)
	local swatch = Ui.box(f, "Pack", CELL / 2 - 15, 26, 30, 42, Ui.Mid, 4)
	local strip = Ui.box(swatch, "Strip", 0, 5, 30, 3, Ui.White)
	strip.BackgroundTransparency = 0.4
	local check = Ui.text(f, "Check", "✓", 30, 0, 29, CELL, DONE, Ui.Middle)
	check.ZIndex = 3
	local biscuit = Ui.biscuit(f, 12, 74, 16)
	local coins = Ui.text(f, "Coins", "", 13, 32, 73, 44)
	cells[day] = { frame = f, ring = ring, swatch = swatch, check = check, biscuit = biscuit, coins = coins }
end
claim = Ui.button(panel, "Claim", "", 19, 26, 188, W - 52, 48, Ui.Go)
claim.Activated:Connect(function()
	if asking then
		return
	end
	if not DailyScreen.claimable() then
		if got and PackScreen.count(got) > 0 then
			local id = got
			got = nil
			PackScreen.show(id)
		end
		return
	end
	asking, problem = true, nil
	refresh()
	local ok, r = pcall(function()
		return claimDaily:InvokeServer()
	end)
	asking = false
	if ok and typeof(r) == "table" and r.ok then
		got = r.pack
		PackSounds.play("Chime")
	else
		problem = if ok and typeof(r) == "table" and r.message then r.message else "That didn't work. Try again."
	end
	refresh()
end)

Ui.text(panel, "TasksTitle", "DAILY TASKS", 18, 26, TASKS - 10, 240)
reset = Ui.text(panel, "Reset", "", 14, W - 290, TASKS - 7, 264, Ui.Gray, Ui.Right)
for i, tier in TIERS do
	local f = Ui.box(panel, "Task" .. i, 26, TASKS + 20 + (i - 1) * (ROW + 7), W - 52, ROW, Ui.Low, 10)
	Ui.text(f, "Tier", tier, 11, 16, 9, 70, Ui.Gray)
	local text = Ui.text(f, "Text", "", 16, 78, 6, W - 260)
	local xp = Ui.text(f, "Xp", "", 16, W - 162, 6, 94, nil, Ui.Right)
	local back = Ui.box(f, "Bar", 16, 38, W - 190, 10, Ui.Mid, 5)
	local fill = Ui.box(back, "Fill", 0, 0, 0, 10, Ui.Go, 5)
	local count = Ui.text(f, "Count", "", 13, W - 162, 33, 94, Ui.Gray, Ui.Right)
	rows[i] = { text = text, xp = xp, fill = fill, count = count }
end
extra = Ui.text(panel, "Extra", "", 16, 42, H - 40, 340)
extraXp = Ui.text(panel, "ExtraXp", "", 16, W - 196, H - 40, 154, nil, Ui.Right)
player:GetAttributeChangedSignal("Daily"):Connect(refresh)
player:GetAttributeChangedSignal("Streak"):Connect(refresh)

-- Once a day it opens by itself, after anything more urgent (a new player is asked about the
-- tutorial first).
task.spawn(function()
	local shownFor, free = nil :: number?, 0
	while true do
		local dt = task.wait(0.25)
		local busy = not player.Character or player:GetAttribute("OnIce") == true or Screens.current() ~= ""
		for _, name in { "JoinAt", "Travel", "TutorialOffer", "PickSpot" } do
			busy = busy or (player:GetAttribute(name) :: any) ~= nil and player:GetAttribute(name) ~= false
		end
		free = if busy then 0 else free + dt
		if free >= OPEN_AFTER and shownFor ~= DailyTasks.day() and DailyScreen.claimable() then
			shownFor = DailyTasks.day()
			Screens.open("Daily")
		end
	end
end)

return DailyScreen
