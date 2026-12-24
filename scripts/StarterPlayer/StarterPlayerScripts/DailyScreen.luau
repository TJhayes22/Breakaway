--!strict
-- DailyScreen (client only; "Daily" in Screens): today's three tasks (docs/PROGRESSION_PLAN.md §6),
-- from the player attribute Daily (PlayerProfile). They pay by themselves, so there's nothing to
-- claim. The daily reward joins them here later.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local DailyTasks = require(ReplicatedStorage.DailyTasks)
local Ui = require(script.Parent:WaitForChild("Ui"))

local W, H, ROW = 560, 392, 78
local TIERS = { "EASY", "MEDIUM", "HARD" }
local DONE = Color3.fromRGB(80, 200, 110)

local player = Players.LocalPlayer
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

local rows: { { [string]: any } } = {}
local extra: TextLabel, extraXp: TextLabel, reset: TextLabel

local function refresh()
	local left = DailyTasks.left()
	reset.Text = string.format("New tasks in %d h %02d min", left // 3600, left % 3600 // 60)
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

local _, panel = Ui.screen("Daily", "DAILY TASKS", W, H, refresh)
reset = Ui.text(panel, "Reset", "", 14, W - 330, 24, 264, Ui.Gray, Ui.Right)
for i, tier in TIERS do
	local f = Ui.box(panel, "Task" .. i, 20, 62 + (i - 1) * (ROW + 8), W - 40, ROW, Ui.Low, 10)
	Ui.text(f, "Tier", tier, 12, 16, 8, 100, Ui.Gray)
	local text = Ui.text(f, "Text", "", 17, 16, 24, W - 170)
	local xp = Ui.text(f, "Xp", "", 17, W - 150, 24, 94, nil, Ui.Right)
	local back = Ui.box(f, "Bar", 16, 54, W - 176, 12, Ui.Mid, 6)
	local fill = Ui.box(back, "Fill", 0, 0, 0, 12, Ui.Go, 6)
	local count = Ui.text(f, "Count", "", 14, W - 150, 50, 94, Ui.Gray, Ui.Right)
	rows[i] = { text = text, xp = xp, fill = fill, count = count }
end
extra = Ui.text(panel, "Extra", "", 17, 36, H - 56, 340)
extraXp = Ui.text(panel, "ExtraXp", "", 17, W - 190, H - 56, 154, nil, Ui.Right)
player:GetAttributeChangedSignal("Daily"):Connect(refresh)

return DailyScreen
