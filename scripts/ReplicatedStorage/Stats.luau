--!strict
-- Stats: what's kept about how someone plays (docs/STATS_PLAN.md): totals of every real match, a
-- rating per match, and the overall that comes from the last ones. Only for show: nothing here
-- changes how anyone skates or shoots. PlayerProfile saves it, Rewards counts it. In a player the
-- folder "Stats" holds it for everyone's screens: a number per total, and "R1" (the newest),
-- "R2"... for the ratings.

local Config = require(script.Parent.Config)
local R = Config.Rating

local Stats = {}

-- Saved by these names: don't rename them. time is in seconds, timeC and so on by position;
-- carry is seconds with the puck; past is opponents passed with it; stars is times best of the match.
Stats.Totals = {
	"matches", "wins", "stars", "goals", "assists", "shots", "passes", "past", "carry", "steals", "hits",
	"time", "timeC", "timeLD", "timeRD",
}
local known: { [string]: boolean } = {}
for _, name in Stats.Totals do
	known[name] = true
end
function Stats.isTotal(name: string): boolean
	return known[name] == true
end

export type Counts = { [string]: number }

-- One match, 1-10 with one decimal. won: nil = nobody did.
function Stats.rate(counts: Counts, position: string?, won: boolean?): number
	local rating = R.Start + (if won == nil then 0 elseif won then R.Win else R.Loss)
	local defense = position == "LD" or position == "RD"
	for kind, worth in R.Worth do
		local each = worth[1] * (if defense and R.DefenseKinds[kind] then R.DefenseTimes else 1)
		rating += math.min((counts[kind] or 0) * each, worth[2])
	end
	return math.round(math.clamp(rating, 1, 10) * 10) / 10
end

-- The overall from the last ratings, or nil before there are enough.
function Stats.overall(ratings: { number }): number?
	if #ratings < R.MinMatches then
		return nil
	end
	local sum = 0
	for _, rating in ratings do
		sum += rating
	end
	return math.clamp(math.round(sum / #ratings * 10), 40, 99)
end

export type Tier = { name: string, color: Color3 }
local TIERS: { { any } } = {
	{ 90, { name = "Ice", color = Color3.fromRGB(130, 212, 248) } },
	{ 80, { name = "Gold", color = Color3.fromRGB(245, 192, 66) } },
	{ 70, { name = "Silver", color = Color3.fromRGB(190, 200, 216) } },
	{ 0, { name = "Bronze", color = Color3.fromRGB(214, 152, 108) } },
}
local NO_TIER: Tier = { name = "", color = Color3.fromRGB(222, 230, 242) }
-- The color an overall is shown on.
function Stats.tier(overall: number?): Tier
	for _, tier in TIERS do
		if overall and overall >= tier[1] then
			return tier[2]
		end
	end
	return NO_TIER
end

export type Style = { name: string, value: number }
-- The six sides of someone's play, 0-99, by how much they do per 10 minutes.
function Stats.style(counts: Counts): { Style }
	local tens = math.max(counts.time or 0, R.StyleMinTime) / 600
	local function side(name: string, amount: number, full: number): Style
		return { name = name, value = math.floor(99 * math.clamp(amount / tens / full, 0, 1) + 0.5) }
	end
	local function n(kind: string): number
		return counts[kind] or 0
	end
	local full = R.StyleFull
	return {
		side("Scoring", n("goals"), full.Scoring),
		side("Playmaking", n("assists") * 3 + n("passes"), full.Playmaking),
		side("Puck control", n("past") * 5 + n("carry"), full.Control),
		side("Defense", n("steals") + n("hits"), full.Defense),
		{ name = "Winning", value = if n("matches") > 0 then math.floor(99 * math.min(1, n("wins") / n("matches")) + 0.5) else 0 },
		side("Shooting", n("shots"), full.Shooting),
	}
end

-- Where they play most ("C", "LD", "RD"), or nil.
function Stats.position(counts: Counts): string?
	local best, most = nil :: string?, 0
	for _, position in { "C", "LD", "RD" } do
		local t = counts["time" .. position] or 0
		if t > most then
			best, most = position, t
		end
	end
	return best
end

-- A player's, from their folder. The ratings are oldest first.
function Stats.read(player: Instance): (Counts, { number })
	local counts: Counts, ratings: { number } = {}, {}
	local folder = player:FindFirstChild("Stats")
	if folder then
		for _, name in Stats.Totals do
			local v = folder:GetAttribute(name)
			counts[name] = if typeof(v) == "number" then v else 0
		end
		for i = R.Kept, 1, -1 do
			local v = folder:GetAttribute("R" .. i)
			if typeof(v) == "number" then
				table.insert(ratings, v)
			end
		end
	end
	return counts, ratings
end

return Stats
