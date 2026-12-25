--!strict
-- GoalCosmetics: the goal effects (docs/COSMETICS_PLAN.md §8): what happens at the net when you
-- score. A skater's effect is the "GoalEffect" attribute on its model (PlayerSetup).
-- GoalEffectDesigns builds them, same ids.

local RunService = game:GetService("RunService")

export type Goal = {
	id: string, -- saved: never change it
	displayName: string,
	rarity: string?, -- an Items.Rarity; nil = free for everyone
	colors: { Color3 }, -- its swatch in Customize
	unreleased: boolean?, -- Studio only
}

local GOALS: { Goal } = {
	{ id = "goal_horn", displayName = "Goal Horn", colors = { Color3.fromRGB(220, 40, 35), Color3.fromRGB(235, 244, 250) } },
	{ id = "lost_hats", rarity = "Uncommon", displayName = "Lost Hats", colors = { Color3.fromRGB(150, 92, 48), Color3.fromRGB(40, 90, 200) } },
	{ id = "popcorn", rarity = "Rare", displayName = "Popcorn Storm", colors = { Color3.fromRGB(255, 240, 195), Color3.fromRGB(215, 45, 45) } },
	{ id = "roof", rarity = "Rare", displayName = "The Roof Gave In", colors = { Color3.fromRGB(70, 150, 225), Color3.fromRGB(160, 110, 65) } },
	{ id = "ice_fishing", rarity = "Epic", displayName = "Ice Fishing", colors = { Color3.fromRGB(62, 120, 84), Color3.fromRGB(16, 44, 84) } },
	{ id = "deep_freeze", rarity = "Epic", displayName = "Deep Freeze", colors = { Color3.fromRGB(170, 222, 250), Color3.fromRGB(255, 255, 255) } },
	{ id = "black_hole", rarity = "Legendary", displayName = "Black Hole", colors = { Color3.fromRGB(12, 6, 24), Color3.fromRGB(255, 140, 40) } },
}

local GoalCosmetics = {}
GoalCosmetics.DefaultId = "goal_horn"
GoalCosmetics.List = {} :: { Goal }

local byId: { [string]: Goal } = {}
for _, goal in GOALS do
	if not goal.unreleased or RunService:IsStudio() then
		byId[goal.id] = goal
		table.insert(GoalCosmetics.List, goal)
	end
end

-- The effect with this id, or the default for an unknown or missing id.
function GoalCosmetics.get(id: any): Goal
	return (if typeof(id) == "string" then byId[id] else nil) or byId[GoalCosmetics.DefaultId]
end

return GoalCosmetics
