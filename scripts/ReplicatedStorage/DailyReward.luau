--!strict
-- DailyReward: the pack for coming back each day, and the streak (docs/PROGRESSION_PLAN.md §7).
-- Seven days a week, day 7 the best, and four weeks that make day 7 better; then it starts over.
-- PlayerProfile claims and saves it; screens read the player attribute Streak (write / read).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local Packs = require(ReplicatedStorage.Packs)

local P = Config.Progress
local WEEKS = #P.StreakWeekCoins

local DailyReward = {}

-- day: the last day claimed (DailyTasks.day). count: days claimed in a row, that one included.
-- missed: this week's forgiven day is used up.
export type Streak = { day: number, count: number, missed: boolean }
export type Reward = { pack: string, coins: number, week: number, day: number }

-- What claiming on `day` makes of a streak, or nil if that day is claimed already. One missed
-- day a week is forgiven: you go on where you were.
function DailyReward.next(streak: Streak?, day: number): Streak?
	if not streak then
		return { day = day, count = 1, missed = false }
	elseif day <= streak.day then
		return nil
	end
	local gap = day - streak.day
	local missed = streak.missed and streak.count % 7 ~= 0 -- a new week, a new chance
	if gap == 1 or (gap == 2 and not missed) then
		return { day = day, count = streak.count + 1, missed = missed or gap == 2 }
	end
	return { day = day, count = 1, missed = false }
end

-- What the count-th day in a row gives; week 1-4 and day 1-7 say where that is.
function DailyReward.reward(count: number): Reward
	local step = (count - 1) % (7 * WEEKS)
	local week, day = step // 7 + 1, step % 7 + 1
	return {
		pack = if day < 7 then "Daily" elseif week < WEEKS then "Gold" else "Gold4",
		coins = if day < 7 then P.StreakDayCoins[day] else P.StreakWeekCoins[week],
		week = week,
		day = day,
	}
end
for count = 1, 7 * WEEKS do
	local reward = DailyReward.reward(count)
	assert(Packs.find(reward.pack) and reward.coins, "no daily reward for day " .. count)
end

-- For the attribute; "" = never claimed.
function DailyReward.write(streak: Streak?): string
	return if streak then string.format("%d:%d:%d", streak.day, streak.count, if streak.missed then 1 else 0) else ""
end

function DailyReward.read(text: any): Streak?
	if typeof(text) ~= "string" then
		return nil
	end
	local day, count, missed = text:match("^(%-?%d+):(%d+):(%d)$")
	return if day then { day = tonumber(day) :: number, count = tonumber(count) :: number, missed = missed == "1" } else nil
end

return DailyReward
