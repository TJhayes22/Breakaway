--!strict
-- PlayerSetup: gives each joining player their inputs and a physics skater + stick
-- (built by SkaterFactory). Runs outside the simulation (creates/destroys instances on
-- join/leave only).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkaterFactory = require(script.Parent.SkaterFactory)

local skaterFolder = workspace:FindFirstChild("Skaters") or Instance.new("Folder")
skaterFolder.Name = "Skaters"
skaterFolder.Parent = workspace

local function buildSkater(player: Player): Model
	local model = SkaterFactory.build("Skater_" .. player.Name, SkaterFactory.DefaultSpawn)
	model:SetAttribute("UserId", player.UserId)
	-- The stick skin is the factory default for now; later it comes from the saved loadout.
	return model
end

local skaters: { [Player]: Model } = {}

local function onPlayerAdded(player: Player)
	local inputs = ReplicatedStorage.Inputs:Clone()
	inputs.Parent = player

	local model = buildSkater(player)
	model.Parent = skaterFolder
	skaters[player] = model
	player.ReplicationFocus = model.PrimaryPart
end

local function onPlayerRemoving(player: Player)
	local model = skaters[player]
	if model then
		model:Destroy()
		skaters[player] = nil
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
