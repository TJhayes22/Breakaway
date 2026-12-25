--!strict
-- FaceCosmetics: the faces (docs/COSMETICS_PLAN.md §7). A skater's face is the "Face" attribute on
-- its model (PlayerSetup). FaceArt draws them from the folder ReplicatedStorage.SkaterParts.Faces,
-- same ids: one SurfaceAppearance per picture, "1", "2" ... for the ones that move.
-- The pictures come from tools/art_faces.py.

local RunService = game:GetService("RunService")

export type Face = {
	id: string, -- saved: never change it
	displayName: string,
	rarity: string?, -- an Items.Rarity; nil = free for everyone
	picture: string, -- shown in Customize
	brown: boolean?, -- drawn darker on dark skin, or it would blend in (FaceCosmetics.tint)
	moves: "Blink" | "Flicker" | nil,
	unreleased: boolean?, -- Studio only
}

local FACES: { Face } = {
	{ id = "classic", displayName = "Classic", picture = "rbxassetid://112565949104748" },
	{ id = "game_face", displayName = "Game Face", picture = "rbxassetid://73244481158534" },
	{ id = "smirk", displayName = "Smirk", picture = "rbxassetid://107912250957229" },
	{ id = "sleepy", displayName = "6 AM Practice", picture = "rbxassetid://90865863245989" },
	{ id = "lost_tooth", rarity = "Uncommon", displayName = "Lost a Tooth", picture = "rbxassetid://104549910686244" },
	{ id = "cocoa", rarity = "Uncommon", displayName = "Cocoa Mustache", picture = "rbxassetid://119868697604903", brown = true },
	{ id = "brain_freeze", rarity = "Uncommon", displayName = "Brain Freeze", picture = "rbxassetid://120346450827411" },
	{ id = "playoff_beard", rarity = "Uncommon", displayName = "Playoff Beard", picture = "rbxassetid://75006717126967", brown = true },
	{ id = "took_a_puck", rarity = "Rare", displayName = "Took a Puck", picture = "rbxassetid://129117285646227" },
	{ id = "nacho_thief", rarity = "Rare", displayName = "Nacho Thief", picture = "rbxassetid://89378523185719" },
	{ id = "scoreboard", rarity = "Epic", displayName = "Scoreboard", picture = "rbxassetid://112970980553126", moves = "Blink" },
	{ id = "cold_fire", rarity = "Legendary", displayName = "Cold Fire", picture = "rbxassetid://138450342495818", moves = "Flicker" },
}

local FaceCosmetics = {}
FaceCosmetics.DefaultId = "classic"
FaceCosmetics.List = {} :: { Face }

local byId: { [string]: Face } = {}
for _, face in FACES do
	if not face.unreleased or RunService:IsStudio() then
		byId[face.id] = face
		table.insert(FaceCosmetics.List, face)
	end
end

-- The face with this id, or the default for an unknown or missing id.
function FaceCosmetics.get(id: any): Face
	return (if typeof(id) == "string" then byId[id] else nil) or byId[FaceCosmetics.DefaultId]
end

-- What to multiply a face's picture by on this skin color.
function FaceCosmetics.tint(face: Face, skin: Color3): Color3
	local bright = 0.3 * skin.R + 0.59 * skin.G + 0.11 * skin.B
	local shade = if face.brown and bright < 0.42 then 0.4 else 1
	return Color3.new(shade, shade, shade)
end

return FaceCosmetics
