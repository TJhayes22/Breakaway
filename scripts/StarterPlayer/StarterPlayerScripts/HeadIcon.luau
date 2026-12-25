--!strict
-- HeadIcon (client only): a small picture of someone's hockey player, helmet, face and jersey, drawn
-- flat from their face and skin color, so a whole list of them costs next to nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FaceCosmetics = require(ReplicatedStorage.FaceCosmetics)
local SkinTone = require(ReplicatedStorage.SkinTone)
local Kit = require(script.Parent:WaitForChild("Kit"))

local HeadIcon = {}

export type Icon = { frame: Frame, set: (face: any, skin: any, color: Color3) -> () }

function HeadIcon.new(parent: Instance, x: number, y: number, size: number): Icon
	local function at(n: number): number
		return math.round(n * size)
	end
	local frame = Kit.bar(parent, "Head", x, y, size, size, Kit.Blue)
	frame.ClipsDescendants = true
	local jersey = Kit.box(frame, "Jersey", at(0.1), at(0.8), at(0.8), at(0.5), Kit.White, at(0.16))
	local head = Kit.box(frame, "Skin", at(0.2), at(0.2), at(0.6), at(0.64), Kit.White, at(0.16))
	local picture = Instance.new("ImageLabel")
	picture.Name = "Face"
	picture.BackgroundTransparency = 1
	picture.AnchorPoint = Vector2.new(0.5, 0.5)
	picture.Position = UDim2.fromScale(0.5, 0.6)
	picture.Size = UDim2.fromScale(0.86, 0.52)
	picture.Parent = frame
	local helmet = Kit.box(frame, "Helmet", at(0.14), at(0.08), at(0.72), at(0.32), Kit.Ink, at(0.15))
	Kit.bar(helmet, "Brim", 0, at(0.17), at(0.72), at(0.15), Kit.Ink)
	return {
		frame = frame,
		set = function(faceId, skinId, color)
			local face, skin = FaceCosmetics.get(faceId), SkinTone.color(SkinTone.get(skinId).id)
			frame.BackgroundColor3 = color
			head.BackgroundColor3 = skin
			picture.Image = face.picture
			picture.ImageColor3 = FaceCosmetics.tint(face, skin)
			jersey.BackgroundColor3 = color:Lerp(Kit.White, 0.25)
			helmet.BackgroundColor3 = color:Lerp(Kit.Ink, 0.55);
			(helmet:FindFirstChild("Brim") :: Frame).BackgroundColor3 = helmet.BackgroundColor3
		end,
	}
end

return HeadIcon
