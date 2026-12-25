--!strict
-- Packs: which pack each level gives and what can be inside (docs/PROGRESSION_PLAN.md §14;
-- DailyReward gives the daily ones).
-- One card per pack. The server rolls (PlayerProfile.open); screens read the odds from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Items)

-- biscuits: how often it's biscuits instead of an item, and how many (least, most).
-- xp: the same for XP. odds: an item's rarity, in percent.
export type Pack = {
	id: string, -- saved: never change it
	displayName: string,
	biscuits: { chance: number, least: number, most: number }?,
	xp: { chance: number, least: number, most: number }?,
	odds: { [string]: number },
}

-- What's inside: an item (an Items key), biscuits or XP.
export type Roll = { item: string?, biscuits: number?, xp: number? }

local Packs = {}

Packs.List = {
	{ id = "First", displayName = "First Pack", odds = { Uncommon = 70, Rare = 23, Epic = 6, Legendary = 1 } },
	{ id = "Rookie", displayName = "Rookie Pack", biscuits = { chance = 75, least = 25, most = 75 }, odds = { Uncommon = 82, Rare = 15, Epic = 2.5, Legendary = 0.5 } },
	{ id = "Pro", displayName = "Pro Pack", biscuits = { chance = 60, least = 50, most = 125 }, odds = { Uncommon = 55, Rare = 32, Epic = 11, Legendary = 2 } },
	{ id = "Regular", displayName = "Puddle Creek Pack", odds = { Uncommon = 70, Rare = 23, Epic = 6, Legendary = 1 } },
	{ id = "Gold", displayName = "Gold Pack", odds = { Rare = 78, Epic = 18, Legendary = 4 } },
	{ id = "Daily", displayName = "Daily Pack", biscuits = { chance = 55, least = 25, most = 75 }, xp = { chance = 33, least = 50, most = 150 }, odds = { Uncommon = 70, Rare = 23, Epic = 6, Legendary = 1 } },
	{ id = "Gold4", displayName = "Epic Gold Pack", odds = { Epic = 85, Legendary = 15 } }, -- a four-week streak
} :: { Pack }

local RARITIES = { "Uncommon", "Rare", "Epic", "Legendary" }
local FALLBACK = { least = 50, most = 100 } -- biscuits, if there's no item to give

local byId: { [string]: Pack } = {}
for _, pack in Packs.List do
	local total = 0
	for rarity, percent in pack.odds do
		assert(Items.Rarity[rarity], "unknown rarity in pack " .. pack.id)
		total += percent
	end
	assert(math.abs(total - 100) < 1e-6, "odds of pack " .. pack.id .. " don't add up to 100")
	byId[pack.id] = pack
end

function Packs.find(id: any): Pack?
	return if typeof(id) == "string" then byId[id] else nil
end

-- The pack for reaching this level (2 and up).
function Packs.forLevel(level: number): string
	return if level == 2 then "First"
		elseif level % 10 == 0 then "Gold"
		elseif level % 5 == 0 then "Regular"
		elseif level < 20 then "Rookie"
		else "Pro"
end

function Packs.roll(id: string, random: Random): Roll
	local pack = byId[id]
	local b, x = pack.biscuits, pack.xp
	local kind = random:NextNumber() * 100
	if b and kind < b.chance then
		return { biscuits = random:NextInteger(b.least, b.most) }
	elseif x and kind < x.chance + (if b then b.chance else 0) then
		return { xp = random:NextInteger(x.least, x.most) }
	end
	local at, chosen = random:NextNumber() * 100, #RARITIES
	for i, rarity in RARITIES do
		at -= pack.odds[rarity] or 0
		if at < 0 then
			chosen = i
			break
		end
	end
	-- The nearest rarity this pack can hold that has any items, going down first.
	local tries = {}
	for i = chosen, 1, -1 do
		table.insert(tries, i)
	end
	for i = chosen + 1, #RARITIES do
		table.insert(tries, i)
	end
	for _, i in tries do
		local pool = {}
		for _, item in Items.List do
			if item.rarity == RARITIES[i] and pack.odds[item.rarity] then
				table.insert(pool, item.key)
			end
		end
		if #pool > 0 then
			return { item = pool[random:NextInteger(1, #pool)] }
		end
	end
	return { biscuits = random:NextInteger(FALLBACK.least, FALLBACK.most) }
end

return Packs
