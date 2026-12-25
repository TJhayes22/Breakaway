--!strict
-- SkinTone: a skater's skin color, any color and free for everyone. It's saved and sent as six hex
-- digits ("FFD6AA"), the "Skin" attribute on the skater's model.

local Config = require(game:GetService("ReplicatedStorage").Config)

local SkinTone = {}

SkinTone.Darkest = 0.32 -- the least brightness (0..1): on black, eyes and mouths would disappear

-- A color's id, made bright enough.
function SkinTone.from(color: Color3): string
	local h, s, v = color:ToHSV()
	return string.upper(Color3.fromHSV(h, s, math.max(v, SkinTone.Darkest)):ToHex())
end

SkinTone.DefaultId = SkinTone.from(Config.Look.Skin)

-- One-click choices in Customize.
SkinTone.Quick = { "FFE4C9", SkinTone.DefaultId, "E3AC7C", "BC8254", "8A5A3A", "5C3B28", "F5CD30", "6CC552", "58B4F0", "A57BEA", "F58CBE", "C8CED6" }

-- The skin with this id, or the default if it isn't one.
function SkinTone.get(id: any): { id: string, displayName: string }
	local good = typeof(id) == "string" and #id == 6 and not id:find("[^0-9A-F]")
	if good then
		local c = Color3.fromHex(id)
		good = math.max(c.R, c.G, c.B) >= SkinTone.Darkest - 0.01 -- rounding
	end
	return { id = if good then id else SkinTone.DefaultId, displayName = "that skin color" }
end

function SkinTone.color(id: any): Color3
	return Color3.fromHex(SkinTone.get(id).id)
end

return SkinTone
