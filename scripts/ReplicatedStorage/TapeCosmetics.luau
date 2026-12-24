--!strict
-- TapeCosmetics: the tapes a stick's handle and blade can wear, on any stick, each picked on its
-- own (docs/COSMETICS_PLAN.md §4). Looks only. A skater's choices are the attributes "HandleTape"
-- and "BladeTape" on its model (PlayerSetup); StickVisuals draws them.

local RunService = game:GetService("RunService")

export type Tape = {
	id: string,
	displayName: string,
	rarity: string?, -- an Items.Rarity; nil = free for everyone
	color: Color3?, -- nil = no tape of its own ("own", "none")
	art: boolean?, -- a designed one (StickDesigns.Tapes, same id); the color shows until it's ready
	unreleased: boolean?, -- Studio only
}

local TAPES: { Tape } = {
	{ id = "own", displayName = "Stick's own" },
	{ id = "none", displayName = "None" },
	{ id = "black", displayName = "Black", color = Color3.fromRGB(25, 25, 28) },
	{ id = "white", displayName = "White", color = Color3.fromRGB(240, 240, 235) },
	{ id = "skate_lace", rarity = "Uncommon", displayName = "Skate Lace", color = Color3.fromRGB(46, 40, 42), art = true, unreleased = true },
	{ id = "knit", rarity = "Uncommon", displayName = "Grandma's Knit", color = Color3.fromRGB(186, 44, 48), art = true, unreleased = true },
	{ id = "dragon_scale", rarity = "Rare", displayName = "Dragon Scale", color = Color3.fromRGB(24, 72, 58), art = true, unreleased = true },
}

local TapeCosmetics = {}
TapeCosmetics.DefaultId = "own"
TapeCosmetics.List = {} :: { Tape }

local byId: { [string]: Tape } = {}
for _, tape in TAPES do
	if not tape.unreleased or RunService:IsStudio() then
		byId[tape.id] = tape
		table.insert(TapeCosmetics.List, tape)
	end
end

-- The tape with this id, or the stick's own for an unknown or missing id.
function TapeCosmetics.get(id: any): Tape
	return (if typeof(id) == "string" then byId[id] else nil) or byId[TapeCosmetics.DefaultId]
end

return TapeCosmetics
