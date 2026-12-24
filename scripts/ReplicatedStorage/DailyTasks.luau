--!strict
-- DailyTasks: the list of daily tasks, and which three a player gets (docs/PROGRESSION_PLAN.md
-- §6). Everyone gets one easy, one medium and one hard task a day, the same three all day on
-- every server. PlayerProfile keeps the progress, Rewards reports it, DailyScreen shows it.
--
-- Every task can be done in any position, and without teammates (a 1v1 has none), so there are
-- no tasks for assists alone or for passes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local P = Config.Progress

local DailyTasks = {}

-- kind: what Rewards counts. group: two tasks of one group never come on the same day.
export type Task = { id: string, tier: number, kind: string, need: number, text: string, group: string }

-- Ids are saved: don't change what an id means, and give a new task a new one. At most 10 letters
-- (see write).
local LIST: { Task } = {
	{ id = "match1", tier = 1, kind = "match", need = 1, text = "Finish a match", group = "match" },
	{ id = "play5", tier = 1, kind = "time", need = 300, text = "Play for 5 minutes", group = "match" },
	{ id = "carry30", tier = 1, kind = "carry", need = 30, text = "Skate with the puck for 30 seconds", group = "carry" },
	{ id = "shots2", tier = 1, kind = "shots", need = 2, text = "Get 2 shots on target", group = "shots" },
	{ id = "steal2", tier = 1, kind = "steals", need = 2, text = "Take the puck from an opponent 2 times", group = "steals" },

	{ id = "match2", tier = 2, kind = "match", need = 2, text = "Finish 2 matches", group = "match" },
	{ id = "point1", tier = 2, kind = "points", need = 1, text = "Get a goal or an assist", group = "points" },
	{ id = "shots4", tier = 2, kind = "shots", need = 4, text = "Get 4 shots on target", group = "shots" },
	{ id = "past3", tier = 2, kind = "past", need = 3, text = "Carry the puck past 3 opponents", group = "carry" },
	{ id = "steal5", tier = 2, kind = "steals", need = 5, text = "Take the puck from an opponent 5 times", group = "steals" },
	{ id = "hits2", tier = 2, kind = "hits", need = 2, text = "Knock down 2 opponents", group = "hits" },

	{ id = "win1", tier = 3, kind = "win", need = 1, text = "Win a match", group = "match" },
	{ id = "point3", tier = 3, kind = "points", need = 3, text = "Get 3 goals or assists", group = "points" },
	{ id = "goal2", tier = 3, kind = "goals", need = 2, text = "Score 2 goals", group = "points" },
	{ id = "shots6", tier = 3, kind = "shots", need = 6, text = "Get 6 shots on target", group = "shots" },
	{ id = "past5", tier = 3, kind = "past", need = 5, text = "Carry the puck past 5 opponents", group = "carry" },
}
DailyTasks.List = LIST

local byId: { [string]: Task } = {}
for _, t in LIST do
	byId[t.id] = t
end

function DailyTasks.get(id: string): Task?
	return byId[id]
end

export type Item = { id: string, n: number }

-- Three tasks and their progress as short text, "shots2:1,past3:0,win1:0", for the player attribute
-- Daily: Roblox allows 50 letters in one.
function DailyTasks.write(items: { Item }): string
	local parts = {}
	for i, item in items do
		parts[i] = item.id .. ":" .. item.n
	end
	return table.concat(parts, ",")
end

function DailyTasks.read(text: string): { Item }
	local items = {}
	for id, n in text:gmatch("(%w+):(%d+)") do
		table.insert(items, { id = id, n = tonumber(n) :: number })
	end
	return items
end

function DailyTasks.xp(t: Task): number
	return P.TaskXp[t.tier]
end

-- The day number at a Unix time (now if left out); a new day starts at Config.Progress.DayStartHour UTC.
-- In Studio the workspace attribute DevDayOffset moves it.
function DailyTasks.day(at: number?): number
	local day = math.floor(((at or workspace:GetServerTimeNow()) - P.DayStartHour * 3600) / 86400)
	local offset = if RunService:IsStudio() then workspace:GetAttribute("DevDayOffset") else nil
	return day + (if typeof(offset) == "number" then offset else 0)
end

-- Seconds until the next day.
function DailyTasks.left(): number
	return 86400 - (workspace:GetServerTimeNow() - P.DayStartHour * 3600) % 86400
end

-- The three task ids of a player on a day: easy, medium, hard.
function DailyTasks.pick(userId: number, day: number): { string }
	local random = Random.new((userId * 31 + day * 7919) % 2147483647)
	local ids, groups = {}, {}
	for tier = 1, 3 do
		local open = {}
		for _, t in LIST do
			if t.tier == tier and not groups[t.group] then
				table.insert(open, t)
			end
		end
		local t = open[random:NextInteger(1, #open)]
		groups[t.group] = true
		ids[tier] = t.id
	end
	return ids
end

return DailyTasks
