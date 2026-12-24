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

local RunService = game:GetService("RunService")

-- at, length: where on the shaft (studs from the heel) and how long; lift: studs off the surface;
-- wide: on the wide sides instead of the narrow ones.
export type Graphic = { text: string, color: Color3, wide: boolean?, at: number?, length: number?, height: number?, lift: number?, font: Enum.Font? }
export type Skin = {
	id: string,
	displayName: string,
	rarity: string?, -- an Items.Rarity; nil = free for everyone
	shaft: { color: Color3, material: Enum.Material }, -- lower shaft and upper shaft (handle)
	graphic: Graphic?, -- small mark on both sides of the lower shaft
	blade: { color: Color3, material: Enum.Material }, -- blade and the hosel (blade-shaft neck)
	bladeTape: { color: Color3, pattern: "Solid" }, -- more patterns come with the skins stage
	grip: { color: Color3 }, -- grip tape at the top of the handle
	knob: { color: Color3 }, -- taped knob at the butt end
	bareBlade: boolean?, -- its own look has no blade tape
	live: ("aurora" | "galaxy")?, -- a moving look drawn over the colors above (StickAurora, StickGalaxy)
	art: boolean?, -- a designed look (StickDesigns, same id); the colors above show until it's ready
	unreleased: boolean?, -- only exists in Studio until it can be earned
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
	{
		id = "northern_lights",
		rarity = "Legendary",
		displayName = "Northern Lights",
		-- What shows while the aurora loads, or where it can't be drawn.
		shaft = { color = Color3.fromRGB(35, 190, 160), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(35, 190, 160), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(25, 25, 28), pattern = "Solid" },
		grip = { color = Color3.fromRGB(16, 18, 26) },
		knob = { color = Color3.fromRGB(130, 110, 245) },
		bareBlade = true,
		live = "aurora",
		unreleased = true,
	},
	-- The designed sticks (StickDesigns).
	{
		id = "galaxy",
		rarity = "Legendary",
		displayName = "Galaxy",
		shaft = { color = Color3.fromRGB(110, 60, 220), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(110, 60, 220), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(25, 25, 28), pattern = "Solid" },
		grip = { color = Color3.fromRGB(26, 20, 50) },
		knob = { color = Color3.fromRGB(255, 170, 60) },
		bareBlade = true,
		live = "galaxy",
		art = true,
		unreleased = true,
	},
	{
		id = "duct_tape",
		rarity = "Uncommon",
		displayName = "Duct Tape Special",
		shaft = { color = Color3.fromRGB(165, 118, 74), material = Enum.Material.SmoothPlastic },
		graphic = { text = "MINE", color = Color3.fromRGB(24, 24, 30), wide = true, at = 3.22, length = 0.6, height = 0.15, lift = 0.016, font = Enum.Font.PermanentMarker },
		blade = { color = Color3.fromRGB(165, 118, 74), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(176, 180, 186), pattern = "Solid" },
		grip = { color = Color3.fromRGB(176, 180, 186) },
		knob = { color = Color3.fromRGB(176, 180, 186) },
		art = true,
		unreleased = true,
	},
	{
		id = "birch",
		rarity = "Uncommon",
		displayName = "Backyard Birch",
		shaft = { color = Color3.fromRGB(232, 226, 214), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(214, 174, 120), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(186, 144, 88), pattern = "Solid" },
		grip = { color = Color3.fromRGB(186, 144, 88) },
		knob = { color = Color3.fromRGB(232, 226, 214) },
		art = true,
		unreleased = true,
	},
	{
		id = "carbon",
		rarity = "Uncommon",
		displayName = "Carbon Pro",
		shaft = { color = Color3.fromRGB(48, 50, 56), material = Enum.Material.SmoothPlastic },
		graphic = { text = "BREAKAWAY", color = Color3.fromRGB(205, 210, 218), wide = true, at = 2.45, length = 0.8, height = 0.085, lift = 0.009, font = Enum.Font.Michroma },
		blade = { color = Color3.fromRGB(48, 50, 56), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(34, 34, 38), pattern = "Solid" },
		grip = { color = Color3.fromRGB(34, 34, 38) },
		knob = { color = Color3.fromRGB(40, 40, 45) },
		art = true,
		unreleased = true,
	},
	{
		id = "nachos",
		rarity = "Rare",
		displayName = "Third Period Nachos",
		shaft = { color = Color3.fromRGB(245, 190, 90), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(245, 190, 90), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(214, 52, 48), pattern = "Solid" },
		grip = { color = Color3.fromRGB(214, 52, 48) },
		knob = { color = Color3.fromRGB(222, 48, 42) },
		bareBlade = true,
		art = true,
		unreleased = true,
	},
	{
		id = "resurfacer",
		rarity = "Rare",
		displayName = "Ice Resurfacer",
		shaft = { color = Color3.fromRGB(236, 239, 242), material = Enum.Material.SmoothPlastic },
		graphic = { text = "PUDDLE CREEK", color = Color3.fromRGB(38, 104, 200), wide = true, at = 2.36, length = 0.76, height = 0.1, lift = 0.003, font = Enum.Font.GothamBlack },
		blade = { color = Color3.fromRGB(180, 186, 194), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(255, 190, 20), pattern = "Solid" },
		grip = { color = Color3.fromRGB(255, 190, 20) },
		knob = { color = Color3.fromRGB(196, 202, 210) },
		art = true,
		unreleased = true,
	},
	{
		id = "damascus",
		rarity = "Rare",
		displayName = "Damascus",
		shaft = { color = Color3.fromRGB(150, 156, 166), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(150, 156, 166), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(120, 68, 40), pattern = "Solid" },
		grip = { color = Color3.fromRGB(120, 68, 40) },
		knob = { color = Color3.fromRGB(226, 174, 92) },
		art = true,
		unreleased = true,
	},
	{
		id = "icicle",
		rarity = "Epic",
		displayName = "Icicle",
		shaft = { color = Color3.fromRGB(140, 206, 248), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(140, 206, 248), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(240, 246, 255), pattern = "Solid" },
		grip = { color = Color3.fromRGB(240, 246, 255) },
		knob = { color = Color3.fromRGB(178, 226, 255) },
		bareBlade = true,
		art = true,
		unreleased = true,
	},
	{
		id = "kintsugi",
		rarity = "Epic",
		displayName = "Kintsugi",
		shaft = { color = Color3.fromRGB(22, 24, 30), material = Enum.Material.SmoothPlastic },
		blade = { color = Color3.fromRGB(22, 24, 30), material = Enum.Material.SmoothPlastic },
		bladeTape = { color = Color3.fromRGB(40, 44, 66), pattern = "Solid" },
		grip = { color = Color3.fromRGB(255, 196, 92) },
		knob = { color = Color3.fromRGB(255, 196, 92) },
		bareBlade = true,
		art = true,
		unreleased = true,
	},
}

local byId: { [string]: Skin } = {}
local list: { Skin } = {}
for _, skin in SKINS do
	assert(byId[skin.id] == nil, "duplicate stick skin id " .. skin.id)
	-- Left out completely in the live game, so the server refuses it too (JerseyService).
	if not skin.unreleased or RunService:IsStudio() then
		byId[skin.id] = skin
		table.insert(list, skin)
	end
end

local StickCosmetics = {}

StickCosmetics.DefaultId = "wood_classic"
StickCosmetics.List = list

-- The skin with this id, or the default for an unknown or missing id.
function StickCosmetics.get(id: any): Skin
	return (if typeof(id) == "string" then byId[id] else nil) or byId[StickCosmetics.DefaultId]
end

return StickCosmetics
