--!strict
-- PlayerSetup: gives each joining player their inputs and a physics skater + stick
-- (built by SkaterFactory). Runs outside the simulation (creates/destroys instances on
-- join/leave only).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local SkaterFactory = require(script.Parent.SkaterFactory)

local skaterFolder = workspace:FindFirstChild("Skaters") or Instance.new("Folder")
skaterFolder.Name = "Skaters"
skaterFolder.Parent = workspace

-- Spread players along the spawn line so two skaters never start inside each other
-- (6 slots, 6 studs apart, centered on the default spawn).
local function spawnFor(): (CFrame, number)
	local used: { [number]: boolean } = {}
	for _, m in skaterFolder:GetChildren() do
		local slot = m:GetAttribute("SpawnSlot")
		if typeof(slot) == "number" then
			used[slot] = true
		end
	end
	for slot = 0, 5 do
		if not used[slot] then
			return SkaterFactory.DefaultSpawn * CFrame.new((slot - 2.5) * 6, 0, 0), slot
		end
	end
	return SkaterFactory.DefaultSpawn, 0
end

local function buildSkater(player: Player): Model
	local spawn, slot = spawnFor()
	local model = SkaterFactory.build("Skater_" .. player.Name, spawn)
	model:SetAttribute("SpawnSlot", slot)
	model:SetAttribute("UserId", player.UserId)
	-- Our own input delivery (Simulation.InputNet, docs/MATCH_PLAN.md §24); F8 switches it.
	local root = model:FindFirstChild("Root")
	if root then
		root:SetAttribute("OwnInput", Config.Input.OwnDelivery)
	end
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
