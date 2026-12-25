--!strict
-- DevTestHarness (Studio only): hooks for automated playtests driven over MCP.
--   * Adds a Scriptable binding ("TestScript") to each player's Move action so tests can
--     skate without a keyboard.
--   * ServerStorage.TestReset(rootPos, heading, puckPos?, skaterName?) puts a skater (the first
--     player's by default) and the puck in a known state.
--   * ServerStorage.TestSpawnBot(name, position, heading, team?) adds a server-driven skater
--     (Bot attribute; BotBrain "Scripted": steer it with the model attributes CmdMove, CmdAim,
--     CmdBlade, CmdFlags). docs/MULTIPLAYER_PLAN.md stage 1. team ("Home"/"Away") puts it on
--     that team instead of the smaller one (scorer/assist tests, MATCH_PLAN.md §9).
--   * ServerStorage.TestRecord(seconds) records the puck and blade every server frame for
--     that long (in this script's own thread, so it outlives the MCP call that started
--     it). ServerStorage.TestRecordGet() returns the samples:
--     { t, puckPos, puckVel, bladePos, bladeVel } per frame.
--   * ServerStorage.TestPuck(position, velocity) places the puck with a velocity.
--   * ServerStorage.TestMatchConfig(key, value) changes a Config.Match value on the server
--     (e.g. a short PeriodLength for flow tests); returns the old value.
--   * ServerStorage.TestConfig(section, key, value) the same for any Config section (e.g.
--     "Goalie", "InPractice", true). Server only: never change values the simulation reads
--     this way while measuring prediction, since clients keep their own copy.
--   * ServerStorage.TestProfile(what, player, ...): "Get" (memory), "Earn" (xp, coins), "Save",
--     "Tutorial", "Task:<kind>" (n), "Give" (item key; returns whether it was new): the save system, whose module cache MCP can't reach.
--   * F4 (DebugOverlay, remote DevToggleBotOpponent) adds or removes a standing bot that
--     MatchServer puts on the other team, so one person can start a match (Q42).
--   * F6 (DebugOverlay, remote DevOwnAll) gives you every item, for this playtest.
--   * P (DebugOverlay, remote DevGivePacks) gives you one of every pack. The workspace attribute
--     DevPackRoll (an item key like "stick_galaxy", or "biscuits") says what's in all packs.
-- Does nothing outside Studio.

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local PuckSim = require(ReplicatedStorage.Simulation.PuckSim)
local SkaterFactory = require(script.Parent.SkaterFactory)

local function onPlayerAdded(player: Player)
	local move = player:WaitForChild("Inputs"):WaitForChild("Controls"):WaitForChild("Move")
	if not move:FindFirstChild("TestScript") then
		local b = Instance.new("InputBinding")
		b.Name = "TestScript"
		b.Type = Enum.InputBindingType.Scriptable
		b.ClampMagnitudeToOne = false
		b.Parent = move
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayerAdded, p)
end

local PlayerProfile = require(script.Parent.PlayerProfile)
local Rewards = require(script.Parent.Rewards)
local profileTest = Instance.new("BindableFunction")
profileTest.Name = "TestProfile"
profileTest.OnInvoke = function(what: string, player: Player, xp: any, coins: number?): any
	if what == "Earn" then
		PlayerProfile.earn(player, xp or 0, coins or 0)
	elseif what == "Give" then
		return PlayerProfile.give(player, xp)
	elseif what == "Save" then
		return PlayerProfile.save(player)
	elseif what:sub(1, 5) == "Task:" then
		return { PlayerProfile.progress(player, what:sub(6), xp or 1) }
	elseif what == "Claim" then
		return PlayerProfile.claim(player)
	elseif what == "Tutorial" then
		Rewards.tutorial(player)
	end
	return PlayerProfile.get(player)
end
profileTest.Parent = ServerStorage

local Items = require(ReplicatedStorage.Items)
local ownAll = Instance.new("RemoteEvent")
ownAll.Name = "DevOwnAll"
ownAll.OnServerEvent:Connect(function(player: Player)
	for _, item in Items.List do
		if not Items.owns(player, item.kind, item.id) then
			PlayerProfile.give(player, item.key)
		end
	end
end)
ownAll.Parent = ReplicatedStorage

local Packs = require(ReplicatedStorage.Packs)
local givePacks = Instance.new("RemoteEvent")
givePacks.Name = "DevGivePacks"
givePacks.OnServerEvent:Connect(function(player: Player)
	for _, pack in Packs.List do
		PlayerProfile.givePack(player, pack.id)
	end
end)
givePacks.Parent = ReplicatedStorage

local reset = Instance.new("BindableFunction")
reset.Name = "TestReset"
-- Finds a skater by name, or the first player's skater (not a bot) when no name is given.
local function findSkater(name: string?): Model?
	for _, m in workspace.Skaters:GetChildren() do
		if (name and m.Name == name) or (not name and m:GetAttribute("UserId") ~= nil) then
			return m :: Model
		end
	end
	return nil
end

reset.OnInvoke = function(rootPos: Vector3, heading: number, puckPos: Vector3?, skaterName: string?)
	local model = findSkater(skaterName)
	if not model then
		return false
	end
	SkaterFactory.place(model, rootPos, heading)
	if puckPos then
		PuckSim.place(workspace:FindFirstChild("Puck") :: BasePart, puckPos)
	end
	return true
end
reset.Parent = ServerStorage

local samples: { { any } } = {}
local recordId = 0

local record = Instance.new("BindableFunction")
record.Name = "TestRecord"
record.OnInvoke = function(seconds: number)
	recordId += 1
	local id = recordId
	samples = {}
	local mine = samples
	local puck = workspace:FindFirstChild("Puck") :: BasePart
	local model = workspace.Skaters:GetChildren()[1] :: Model?
	local blade = model and (model:FindFirstChild("Stick") :: Model):FindFirstChild("Blade") :: BasePart?
	task.spawn(function()
		local t0 = time()
		while recordId == id and time() - t0 < seconds do
			table.insert(mine, {
				time() - t0,
				puck.Position,
				puck.AssemblyLinearVelocity,
				if blade then blade.Position else Vector3.zero,
				if blade then blade.AssemblyLinearVelocity else Vector3.zero,
			})
			RunService.Heartbeat:Wait()
		end
	end)
	return true
end
record.Parent = ServerStorage

local recordGet = Instance.new("BindableFunction")
recordGet.Name = "TestRecordGet"
recordGet.OnInvoke = function()
	return samples
end
recordGet.Parent = ServerStorage

local placePuck = Instance.new("BindableFunction")
placePuck.Name = "TestPuck"
placePuck.OnInvoke = function(position: Vector3, velocity: Vector3)
	local puck = workspace:FindFirstChild("Puck") :: BasePart
	PuckSim.place(puck, position)
	puck.AssemblyLinearVelocity = velocity
	return true
end
placePuck.Parent = ServerStorage

-- F3 (DebugOverlay) cycles the player's stick skin through StickCosmetics.List. The server
-- sets the skater's "StickSkin" attribute, so every client draws the new look.
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local cycleSkin = Instance.new("RemoteEvent")
cycleSkin.Name = "DevCycleStickSkin"
cycleSkin.OnServerEvent:Connect(function(player: Player)
	for _, model in workspace.Skaters:GetChildren() do
		if model:GetAttribute("UserId") == player.UserId then
			local list = StickCosmetics.List
			local current = StickCosmetics.get(model:GetAttribute("StickSkin")).id
			local index = 1
			for i, skin in list do
				if skin.id == current then
					index = i % #list + 1
				end
			end
			model:SetAttribute("StickSkin", list[index].id)
		end
	end
end)
cycleSkin.Parent = ReplicatedStorage

-- Bots: server-driven skaters, built exactly like players (SkaterFactory).
local spawnBot = Instance.new("BindableFunction")
spawnBot.Name = "TestSpawnBot"
spawnBot.OnInvoke = function(name: string, position: Vector3, heading: number, team: string?): Model
	local old = workspace.Skaters:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local model = SkaterFactory.build(name, CFrame.new(position) * CFrame.Angles(0, heading, 0))
	model:SetAttribute("Bot", true)
	model:SetAttribute("Brain", "Scripted")
	if team == "Home" or team == "Away" then
		model:SetAttribute("Team", team) -- MatchServer keeps a team that's already set
	end
	local root = model:FindFirstChild("Root") :: BasePart
	root:SetAttribute("Heading", heading)
	model.Parent = workspace.Skaters
	return model
end
spawnBot.Parent = ServerStorage

-- Match tests: change Config.Match on the server. MatchServer reads it at use time, and both
-- scripts share the server's require cache, so this reaches it.
local Config = require(ReplicatedStorage.Config)
local matchConfig = Instance.new("BindableFunction")
matchConfig.Name = "TestMatchConfig"
matchConfig.OnInvoke = function(key: string, value: any)
	local old = (Config.Match :: any)[key]
	;(Config.Match :: any)[key] = value
	return old
end
matchConfig.Parent = ServerStorage

local anyConfig = Instance.new("BindableFunction")
anyConfig.Name = "TestConfig"
anyConfig.OnInvoke = function(section: string, key: string, value: any)
	local t = (Config :: any)[section]
	local old = t[key]
	t[key] = value
	return old
end
anyConfig.Parent = ServerStorage

-- F4: a bot opponent for testing alone. It stands still (BotBrain "Scripted" with no
-- commands); MatchServer gives it a team like anyone else, so a match starts.
local BOT_NAME = "Bot_Opponent"
local toggleBot = Instance.new("RemoteEvent")
toggleBot.Name = "DevToggleBotOpponent"
toggleBot.OnServerEvent:Connect(function()
	local old = workspace.Skaters:FindFirstChild(BOT_NAME)
	if old then
		old:Destroy()
		return
	end
	spawnBot:Invoke(BOT_NAME, Vector3.new(30, SkaterFactory.StandY, 0), math.pi / 2)
end)
toggleBot.Parent = ReplicatedStorage
