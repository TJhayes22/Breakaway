--!strict
-- Levels: XP to levels, and the biscuits each level gives (docs/PROGRESSION_PLAN.md §4). Only
-- the XP total is saved; the level always comes from it. Used by the server and the screens.

local Config = require(script.Parent.Config)
local P = Config.Progress

local Levels = {}

-- XP from `level` to the next one.
function Levels.cost(level: number): number
	return math.min(P.LevelXpFirst + P.LevelXpStep * (level - 1), P.LevelXpMost)
end

-- The level this much XP makes, the XP into it, and what the whole level takes.
function Levels.fromXp(xp: number): (number, number, number)
	local level, left = 1, math.max(0, xp)
	local cost = Levels.cost(level)
	while left >= cost do
		left -= cost
		level += 1
		cost = Levels.cost(level)
	end
	return level, left, cost
end

-- Biscuits for reaching `level`.
function Levels.coins(level: number): number
	return if level % P.BigLevelEvery == 0 then P.BigLevelCoins else P.LevelCoins
end

-- Biscuits for every level reached going from one XP total to another.
function Levels.coinsBetween(from: number, to: number): number
	local total = 0
	for level = Levels.fromXp(from) + 1, (Levels.fromXp(to)) do
		total += Levels.coins(level)
	end
	return total
end

return Levels
