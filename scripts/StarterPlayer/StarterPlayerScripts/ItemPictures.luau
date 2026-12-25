--!strict
-- ItemPictures (client only): a small picture of a stick, tape, card or goal effect, for menus.
-- They all sit in one uploaded image, photographed in the game itself
-- (art/shop-icons/customize_sheet.png). A new item needs a place in it and in ORDER; until then
-- it shows as a plain color.

local SHEET = "rbxassetid://127976212500079"
local COLUMNS, WIDE, TALL = 5, 204, 108 -- pixels of one picture
local ORDER = { -- left to right, row by row
	"stick/wood_classic", "stick/black_white", "stick/duct_tape", "stick/birch", "stick/carbon",
	"stick/nachos", "stick/resurfacer", "stick/damascus", "stick/icicle", "stick/kintsugi",
	"stick/galaxy", "stick/northern_lights", "tape/none", "tape/black", "tape/white",
	"tape/skate_lace", "tape/knit", "tape/dragon_scale", "card/classic", "card/rookie_74",
	"card/stained_glass", "card/holo_foil", "goal/goal_horn", "goal/lost_hats", "goal/popcorn",
	"goal/roof", "goal/ice_fishing", "goal/deep_freeze", "goal/black_hole",
}

local ItemPictures = {}

function ItemPictures.set(label: ImageLabel, kind: string, id: string)
	local place = table.find(ORDER, kind .. "/" .. id)
	if not place then
		label.Image = ""
		return
	end
	label.Image = SHEET
	-- As much of the picture as fits the label's shape; a pixel off each side, so that its
	-- neighbors don't bleed in.
	local w, h = WIDE - 2, TALL - 2
	local shape = label.Size.X.Offset / label.Size.Y.Offset
	local size = if w / h > shape then Vector2.new(h * shape, h) else Vector2.new(w, w / shape)
	local corner = Vector2.new((place - 1) % COLUMNS * WIDE, (place - 1) // COLUMNS * TALL)
	label.ImageRectSize = size
	label.ImageRectOffset = corner + (Vector2.new(WIDE, TALL) - size) / 2
end

-- plain: its color while the picture loads.
function ItemPictures.new(parent: Instance, kind: string, id: string, x: number, y: number, w: number, h: number, plain: Color3): ImageLabel
	local l = Instance.new("ImageLabel")
	l.Name = "Picture"
	l.BackgroundColor3 = plain
	l.BorderSizePixel = 0
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	ItemPictures.set(l, kind, id)
	l.Parent = parent
	return l
end

return ItemPictures
