--!strict
-- LobbyPacks: makes the shop's packs (Workspace.Lobby.Packs, built by ServerStorage.LobbySections)
-- float and turn. Display only, and only while this player is in the lobby.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FLOAT, FLOAT_TIME = 0.25, 3 -- studs up and down, s
local TURN_TIME = 8 -- s per turn

local player = Players.LocalPlayer
local packs = workspace:WaitForChild("Lobby"):WaitForChild("Packs", 30)
if not packs then
	return
end

local homes: { [Model]: CFrame } = {}
local function add(pack: Instance)
	if pack:IsA("Model") then
		homes[pack] = pack:GetPivot()
	end
end
for _, pack in packs:GetChildren() do
	add(pack)
end
packs.ChildAdded:Connect(add)

RunService.RenderStepped:Connect(function()
	if player:GetAttribute("OnIce") == true then
		return
	end
	local t = os.clock()
	for pack, home in homes do
		local offset = home.Position.Z * 0.4 -- so they don't move together
		local up = math.sin(t * 2 * math.pi / FLOAT_TIME + offset) * FLOAT
		pack:PivotTo(home * CFrame.new(0, up, 0) * CFrame.Angles(0, t * 2 * math.pi / TURN_TIME + offset, 0))
	end
end)
