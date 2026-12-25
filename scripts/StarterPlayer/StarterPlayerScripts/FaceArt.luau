--!strict
-- FaceArt (client only): puts a face (FaceCosmetics) on a head's Face piece, and moves the ones that
-- move. The skin color shows through a picture's clear parts, so set the piece's Color first.
--
-- Moving faces swap between their SurfaceAppearances. Their pieces carry a tag, which copies keep
-- (goal replays, player cards), so those move as well.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FaceCosmetics = require(ReplicatedStorage.FaceCosmetics)

local TAG = "MovingFace"
local FLICKER = 11 -- pictures a second
local BLINK_EVERY, BLINK = 3.4, 0.16 -- s

local FaceArt = {}

local folder = ReplicatedStorage:WaitForChild("SkaterParts"):WaitForChild("Faces")

-- Loaded before it's first worn, so no picture is missing when its turn comes.
local loaded: { [string]: boolean } = {}
local function load(id: string)
	if not loaded[id] then
		loaded[id] = true
		task.spawn(function()
			ContentProvider:PreloadAsync(folder[id]:GetChildren())
		end)
	end
end

local function show(part: BasePart, id: string, picture: number)
	local want = folder:FindFirstChild(id)
	local source = want and want:FindFirstChild(tostring(picture))
	if not source then
		return
	end
	local new = source:Clone()
	local old = part:FindFirstChildOfClass("SurfaceAppearance")
	if old then
		old:Destroy()
	end
	new.Color = FaceCosmetics.tint(FaceCosmetics.get(id), part.Color)
	new.Parent = part
end

function FaceArt.wear(part: BasePart, id: any)
	local face = FaceCosmetics.get(id)
	local now = part:FindFirstChildOfClass("SurfaceAppearance")
	if now and part:GetAttribute("FaceId") == face.id then
		now.Color = FaceCosmetics.tint(face, part.Color)
		return
	end
	load(face.id)
	part:SetAttribute("FaceId", face.id)
	show(part, face.id, 1)
	if face.moves then
		part:AddTag(TAG)
	else
		part:RemoveTag(TAG)
	end
end

local offsets: { [Instance]: number } = {} -- so two of them don't blink together
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(part)
	offsets[part] = nil
end)

RunService.RenderStepped:Connect(function()
	for _, part in CollectionService:GetTagged(TAG) do
		local id = part:GetAttribute("FaceId") :: string
		local face = FaceCosmetics.get(id)
		local t = offsets[part]
		if not t then
			t = math.random() * BLINK_EVERY
			offsets[part] = t
		end
		t += os.clock()
		local picture = if face.moves == "Blink" then (if t % BLINK_EVERY < BLINK then 2 else 1) else 1 + math.floor(t * FLICKER) % #folder[id]:GetChildren()
		local now = part:FindFirstChildOfClass("SurfaceAppearance")
		if not now or now.Name ~= tostring(picture) then
			show(part :: BasePart, id, picture)
		end
	end
end)

return FaceArt
