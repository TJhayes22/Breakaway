--!strict
-- Items: every cosmetic a player can own, of any kind (docs/PROGRESSION_PLAN.md §15).
--
-- A cosmetic with a rarity has to be owned to be worn; one without is free for everyone. An
-- item's key, "<kind>_<id>" ("stick_galaxy"), is what gets saved: never change a kind or an id.
-- What a player owns is the attributes of the folder "Owned" in the Player (PlayerProfile).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardCosmetics = require(ReplicatedStorage.CardCosmetics)
local FaceCosmetics = require(ReplicatedStorage.FaceCosmetics)
local GoalCosmetics = require(ReplicatedStorage.GoalCosmetics)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local TapeCosmetics = require(ReplicatedStorage.TapeCosmetics)

export type Item = { key: string, kind: string, id: string, displayName: string, rarity: string }

local Items = {}

-- duplicate: the biscuits for getting it again.
Items.Rarity = {
	Uncommon = { order = 1, color = Color3.fromRGB(80, 200, 90), duplicate = 20 },
	Rare = { order = 2, color = Color3.fromRGB(60, 140, 255), duplicate = 60 },
	Epic = { order = 3, color = Color3.fromRGB(170, 85, 245), duplicate = 150 },
	Legendary = { order = 4, color = Color3.fromRGB(255, 165, 40), duplicate = 400 },
} :: { [string]: { order: number, color: Color3, duplicate: number } }

Items.List = {} :: { Item }
local byKey: { [string]: Item } = {}
for kind, cosmetics in { stick = StickCosmetics.List, tape = TapeCosmetics.List, card = CardCosmetics.List, face = FaceCosmetics.List, goal = GoalCosmetics.List } :: { [string]: { any } } do
	for _, c in cosmetics do
		assert(c.rarity == nil or Items.Rarity[c.rarity], "unknown rarity on " .. c.id)
		assert(c.rarity or not c.unreleased, c.id .. " is unreleased but would be free")
		if c.rarity then
			local item = { key = kind .. "_" .. c.id, kind = kind, id = c.id, displayName = c.displayName, rarity = c.rarity }
			byKey[item.key] = item
			table.insert(Items.List, item)
		end
	end
end
table.sort(Items.List, function(a, b)
	local x, y = Items.Rarity[a.rarity].order, Items.Rarity[b.rarity].order
	return if x ~= y then x < y else a.key < b.key
end)

function Items.find(key: string): Item?
	return byKey[key]
end

-- The item behind a cosmetic, or nil if it's free.
function Items.of(kind: string, id: string): Item?
	return byKey[kind .. "_" .. id]
end

-- May they wear it? (Server and client: only the server's answer counts.)
function Items.owns(player: Player, kind: string, id: string): boolean
	local item = Items.of(kind, id)
	local owned = player:FindFirstChild("Owned")
	return item == nil or (owned ~= nil and owned:GetAttribute(item.key) ~= nil)
end

-- A cosmetics list in the order to show it: free ones first, then by rarity.
function Items.sorted(list: { any }): { any }
	local places, new = {}, table.clone(list)
	for i, c in list do
		places[c] = (if c.rarity then Items.Rarity[c.rarity].order else 0) * 1000 + i
	end
	table.sort(new, function(a, b)
		return places[a] < places[b]
	end)
	return new
end

return Items
