--!strict
-- StickCosmetics: how sticks LOOK (docs/STICK_LOOK_PLAN.md). Look-only data.
--
-- A skin has no field that can change a stick's size, mass, reach or speed: StickVisuals
-- only reads colors, materials and the graphic from it, and draws them over the physical
-- stick (which never changes). Cosmetics must never give a competitive advantage.
--
-- Each skin has a stable `id` (what gets saved, owned and sent around) and a `displayName`
-- (what a shop or locker shows). The list order is the display order.
-- A skater's skin is the "StickSkin" attribute on its model (set by PlayerSetup).

export type Skin = {
	id: string,
	displayName: string,
	shaft: { color: Color3, material: Enum.Material }, -- lower shaft and upper shaft (handle)
	graphic: { text: string, color: Color3 }?, -- small mark on both sides of the lower shaft
	blade: { color: Color3, material: Enum.Material }, -- blade and the hosel (blade-shaft neck)
	bladeTape: { color: Color3, pattern: "Solid" }, -- more patterns come with the skins stage
	grip: { color: Color3 }, -- grip tape at the top of the handle
	knob: { color: Color3 }, -- taped knob at the butt end
}

local SKINS: { Skin } = {
	{
		id = "wood_classic",
		displayName = "Classic Wood",
		shaft = { color = Color3.fromRGB(205, 170, 125), material = Enum.Material.Wood },
		graphic = { text = "BREAKAWAY", color = Color3.fromRGB(70, 45, 25) },
		blade = { color = Color3.fromRGB(170, 130, 85), material = Enum.Material.Wood },
		bladeTape = { color = Color3.fromRGB(240, 240, 235), pattern = "Solid" },
		grip = { color = Color3.fromRGB(25, 25, 28) },
		knob = { color = Color3.fromRGB(25, 25, 28) },
	},
	{
		id = "black_white",
		displayName = "Black & White",
		shaft = { color = Color3.fromRGB(22, 22, 25), material = Enum.Material.SmoothPlastic },
		graphic = { text = "BREAKAWAY", color = Color3.fromRGB(225, 225, 225) },
		blade = { color = Color3.fromRGB(22, 22, 25), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(240, 240, 235), pattern = "Solid" },
		grip = { color = Color3.fromRGB(240, 240, 235) },
		knob = { color = Color3.fromRGB(240, 240, 235) },
	},
}

local byId: { [string]: Skin } = {}
for _, skin in SKINS do
	assert(byId[skin.id] == nil, "duplicate stick skin id " .. skin.id)
	byId[skin.id] = skin
end

local StickCosmetics = {}

StickCosmetics.DefaultId = "wood_classic"
StickCosmetics.List = SKINS

-- The skin with this id, or the default for an unknown or missing id.
function StickCosmetics.get(id: any): Skin
	return (if typeof(id) == "string" then byId[id] else nil) or byId[StickCosmetics.DefaultId]
end

return StickCosmetics
