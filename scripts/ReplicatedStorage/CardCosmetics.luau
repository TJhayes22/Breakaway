--!strict
-- CardCosmetics: the player cards (docs/COSMETICS_PLAN.md §4). A skater's card is the "Card"
-- attribute on its model (PlayerSetup); PlayerCard draws them, same ids.

local RunService = game:GetService("RunService")

export type Card = {
	id: string,
	displayName: string,
	rarity: string?, -- an Items.Rarity; nil = free for everyone
	colors: { Color3 }, -- its swatch in Customize
	unreleased: boolean?, -- Studio only
}

local CARDS: { Card } = {
	{ id = "classic", displayName = "Team Card", colors = { Color3.fromRGB(0, 72, 190), Color3.fromRGB(245, 245, 245) } },
	{ id = "rookie_74", rarity = "Uncommon", displayName = "'74 Rookie", colors = { Color3.fromRGB(232, 214, 176), Color3.fromRGB(212, 112, 44) }, unreleased = true },
	{ id = "stained_glass", rarity = "Rare", displayName = "Stained Glass", colors = { Color3.fromRGB(36, 104, 190), Color3.fromRGB(214, 146, 32) }, unreleased = true },
	{ id = "holo_foil", rarity = "Epic", displayName = "Holo Foil", colors = { Color3.fromRGB(150, 230, 255), Color3.fromRGB(255, 150, 230) }, unreleased = true },
}

local CardCosmetics = {}
CardCosmetics.DefaultId = "classic"
CardCosmetics.List = {} :: { Card }

local byId: { [string]: Card } = {}
for _, card in CARDS do
	if not card.unreleased or RunService:IsStudio() then
		byId[card.id] = card
		table.insert(CardCosmetics.List, card)
	end
end

-- The card with this id, or the default for an unknown or missing id.
function CardCosmetics.get(id: any): Card
	return (if typeof(id) == "string" then byId[id] else nil) or byId[CardCosmetics.DefaultId]
end

return CardCosmetics
