--!strict
-- PlayerSetup: gives each joining player their inputs and a lobby character (their own Roblox
-- avatar), and swaps that for a physics skater + stick (built by SkaterFactory) when they go on
-- the ice, and back (docs/LOBBY_PLAN.md stage 1). Runs outside the simulation (creates/destroys
-- instances only).
--   * Player attribute OnIce: true while they have a skater. The client scripts follow it.
--   * On the ice: ReplicatedStorage.JoinIce(team, position), from the lobby's spot picker. The
--     server checks the spot is open (TeamSlots) and holds it: player attributes JoinTeam and
--     JoinPosition. Off: ReplicatedStorage.LeaveIce.
--   * The practice rink: ReplicatedStorage.JoinPractice() sends you to a private server of your
--     own (Travel). There's no lobby there: everyone who arrives goes straight on the ice, with
--     no countdown, and LeaveIce takes them back to a public server.
--   * The tutorial: JoinPractice("Tutorial") does the same with a server that runs the tutorial
--     (Tutorial, §16) for that one player.
--   * Otherwise going on takes Config.Lobby.JoinCountdown seconds: the player attribute JoinAt holds the
--     server time it ends (nil = not counting). LeaveIce meanwhile calls it off.
--   * To MatchServer, going on the ice is a skater appearing and leaving it is one removed, just
--     as joining and leaving the game were.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local TeamSlots = require(ReplicatedStorage.TeamSlots)
local SkaterFactory = require(script.Parent.SkaterFactory)
local PlayerProfile = require(script.Parent.PlayerProfile)
local PracticeRink = require(script.Parent.PracticeRink)
local ServerList = require(script.Parent.ServerList)
local Travel = require(script.Parent.Travel)
local Tutorial = require(script.Parent.Tutorial)

local OFFER_AFTER = 1.5 -- s in the lobby before a new player is asked about the tutorial
local LOOK_WAIT = 5 -- s an arriving player's saved stick look may take before they go on without it

local skaterFolder = workspace:FindFirstChild("Skaters") or Instance.new("Folder")
skaterFolder.Name = "Skaters"
skaterFolder.Parent = workspace

-- A free spot on the ice near center, along the line of the default spawn or further back.
-- During a match MatchServer moves the skater to its team's half right after.
-- On the practice rink: behind the row of pucks, facing it. Also returns the heading.
local function spawnFor(): (CFrame, number)
	if Tutorial.isOn() then
		return Tutorial.spawn()
	end
	local default = SkaterFactory.DefaultSpawn
	if PracticeRink.isOn() then
		local back = {}
		for _, dx in { 0, 12 } do
			for _, z in { 0, -12, 12, -24, 24 } do
				table.insert(back, Vector3.new(-Config.Practice.SpawnBack - dx, SkaterFactory.StandY, z))
			end
		end
		local heading = -math.pi / 2 -- toward +X
		return CFrame.Angles(0, heading, 0) + SkaterFactory.clearSpot(back), heading
	end
	local spots = {}
	for _, dz in { 0, 12 } do
		for _, dx in { 0, -12, 12, -24, 24, -36, 36 } do
			table.insert(spots, default.Position + Vector3.new(dx, 0, dz))
		end
	end
	return default.Rotation + SkaterFactory.clearSpot(spots), 0
end

local function buildSkater(player: Player): Model
	local at, heading = spawnFor()
	local model = SkaterFactory.build("Skater_" .. player.Name, at)
	model:SetAttribute("UserId", player.UserId)
	-- Our own input delivery (Simulation.InputNet, docs/MATCH_PLAN.md §24); F8 switches it.
	local root = model:FindFirstChild("Root")
	if root then
		root:SetAttribute("OwnInput", Config.Input.OwnDelivery)
		root:SetAttribute("Heading", heading)
	end
	-- The look picked in Customize (JerseyService loads it; nil = the default).
	for _, attribute in { "StickSkin", "HandleTape", "BladeTape", "Card", "Face", "Skin", "GoalEffect" } do
		local value = player:GetAttribute(attribute)
		if value then
			model:SetAttribute(attribute, value)
		end
	end
	return model
end

local skaters: { [Player]: Model } = {}
local switching: { [Player]: boolean } = {} -- a character is loading or a swap is under way
local lastSwitch: { [Player]: number } = {}

-- The workspace's gravity is set for the hockey (weak), so lobby characters get an extra pull,
-- or they'd jump like on the moon.
local function addPull(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	humanoid.UseJumpPower = true -- a jump height would be worked out from the weak gravity
	humanoid.JumpPower = 50
	local at = Instance.new("Attachment")
	at.Name = "PullAt"
	at.Parent = root
	local pull = Instance.new("VectorForce")
	pull.Name = "Pull"
	pull.Attachment0 = at
	pull.ApplyAtCenterOfMass = true
	pull.RelativeTo = Enum.ActuatorRelativeTo.World
	pull.Force = Vector3.new(0, -root.AssemblyMass * (Config.Lobby.Gravity - workspace.Gravity), 0)
	pull.Parent = root
end

local function toLobby(player: Player)
	switching[player] = true
	local model = skaters[player]
	if model then
		skaters[player] = nil
		model:Destroy()
	end
	player.ReplicationFocus = nil
	player:SetAttribute("OnIce", false)
	local ok, why = pcall(function()
		player:LoadCharacterAsync()
	end)
	switching[player] = nil
	if not ok then
		if player.Parent then
			warn("[PlayerSetup] no lobby character for", player.Name, why)
		end
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	addPull(character)
	humanoid.Died:Once(function()
		task.wait(Config.Lobby.RespawnTime)
		if player.Parent and player.Character == character and not switching[player] then
			toLobby(player)
		end
	end)
end

local function toIce(player: Player)
	if skaters[player] or switching[player] or not player.Parent then
		return
	end
	local count = 0
	for _ in skaters do
		count += 1
	end
	if count >= Config.Match.MaxPerTeam * 2 then
		return
	end
	local character = player.Character
	player.Character = nil
	if character then
		character:Destroy()
	end
	local model = buildSkater(player)
	model:SetAttribute("Team", player:GetAttribute("JoinTeam"))
	model:SetAttribute("Position", player:GetAttribute("JoinPosition"))
	skaters[player] = model
	player:SetAttribute("OnIce", true) -- before the skater appears, so its client is ready
	model.Parent = skaterFolder
	player.ReplicationFocus = model.PrimaryPart
end

local countdowns: { [Player]: number } = {} -- goes up with every start and cancel

local function clearJoin(player: Player)
	player:SetAttribute("JoinAt", nil)
	player:SetAttribute("JoinTeam", nil)
	player:SetAttribute("JoinPosition", nil)
	lastSwitch[player] = os.clock()
end

local function countDown(player: Player)
	local this = (countdowns[player] or 0) + 1
	countdowns[player] = this
	player:SetAttribute("JoinAt", workspace:GetServerTimeNow() + Config.Lobby.JoinCountdown)
	task.wait(Config.Lobby.JoinCountdown)
	while switching[player] and countdowns[player] == this do
		task.wait() -- a lobby character is just loading (they fell or reset)
	end
	if countdowns[player] ~= this or not player.Parent then
		return -- called off, or they left
	end
	toIce(player)
	clearJoin(player)
end

local function busy(player: Player): boolean
	return switching[player] or os.clock() - (lastSwitch[player] or -math.huge) < Config.Lobby.SwitchCooldown
end

local joinIce = Instance.new("RemoteFunction")
joinIce.Name = "JoinIce"
joinIce.OnServerInvoke = function(player: Player, team: any, position: any): { [string]: any }
	if (team ~= "Home" and team ~= "Away") or not table.find(TeamSlots.Order, position) then
		return { ok = false, message = "Pick a spot first." }
	end
	if skaters[player] or player:GetAttribute("JoinAt") then
		return { ok = false, message = "You're already going in." }
	end
	if busy(player) then
		return { ok = false, message = "One moment, try again." }
	end
	local open, why = TeamSlots.check(TeamSlots.read(player), team, position)
	if not open then
		return { ok = false, message = why }
	end
	lastSwitch[player] = os.clock()
	player:SetAttribute("JoinTeam", team)
	player:SetAttribute("JoinPosition", position)
	task.spawn(countDown, player)
	return { ok = true }
end
joinIce.Parent = ReplicatedStorage

local joinPractice = Instance.new("RemoteFunction")
joinPractice.Name = "JoinPractice"
joinPractice.OnServerInvoke = function(player: Player, kind: any): { [string]: any }
	if skaters[player] or player:GetAttribute("JoinAt") or player:GetAttribute("Travel") then
		return { ok = false, message = "You're already going in." }
	end
	if kind == "Tutorial" then
		player:SetAttribute("TutorialOffer", nil)
		task.spawn(PlayerProfile.setTutorial, player, "started")
		Travel.toTutorial(player)
	else
		Travel.toPractice(player)
	end
	return { ok = true }
end
joinPractice.Parent = ReplicatedStorage

-- New players are asked once whether they want the tutorial (docs/LOBBY_PLAN.md §16): the
-- player attribute TutorialOffer opens the question (TutorialScreens). Playing goes through
-- JoinPractice; this is "skip". Nobody is asked if their save didn't load (it would come back
-- every time), or on their way to a friend. In Studio, the workspace attribute DevTutorialOffer
-- asks anyway.
local skipOffer = Instance.new("RemoteEvent")
skipOffer.Name = "TutorialSkipOffer"
skipOffer.OnServerEvent:Connect(function(player: Player)
	if player:GetAttribute("TutorialOffer") then
		player:SetAttribute("TutorialOffer", nil)
		PlayerProfile.setTutorial(player, "skipped")
	end
end)
skipOffer.Parent = ReplicatedStorage

local function offerTutorial(player: Player)
	local profile = PlayerProfile.load(player)
	task.wait(OFFER_AFTER)
	local forced = RunService:IsStudio() and workspace:GetAttribute("DevTutorialOffer") == true
	local new = not RunService:IsStudio() and PlayerProfile.isLoaded(player) and profile.tutorial == nil
	if player.Parent and (new or forced) and not Travel.isInvited(player) and not Travel.wantsSpot(player) then
		player:SetAttribute("TutorialOffer", true)
	end
end

-- Arrived on a private rink: straight onto the ice.
local function toPracticeIce(player: Player)
	player:SetAttribute("Travel", "Getting the rink ready...")
	local start = os.clock()
	while player.Parent and not player:GetAttribute("StickSkin") and os.clock() - start < LOOK_WAIT do
		task.wait()
	end
	local slots = TeamSlots.read(player)
	local team = if slots.Home.count <= slots.Away.count then "Home" else "Away"
	local position = TeamSlots.firstFree(slots, team)
	if not position then
		Travel.home(player, "That rink is full. Taking you to a lobby...")
		return
	end
	player:SetAttribute("JoinTeam", team)
	player:SetAttribute("JoinPosition", position)
	toIce(player)
	clearJoin(player)
	player:SetAttribute("Travel", nil)
end

local leaveIce = Instance.new("RemoteEvent")
leaveIce.Name = "LeaveIce"
leaveIce.OnServerEvent:Connect(function(player: Player)
	if PracticeRink.isOn() or Tutorial.isOn() then
		Travel.home(player)
	elseif player:GetAttribute("JoinAt") then
		countdowns[player] = (countdowns[player] or 0) + 1
		clearJoin(player)
	elseif skaters[player] and not busy(player) then
		lastSwitch[player] = os.clock()
		toLobby(player)
	end
end)
leaveIce.Parent = ReplicatedStorage

local function onPlayerAdded(player: Player)
	player:SetAttribute("OnIce", false)
	local inputs = ReplicatedStorage.Inputs:Clone()
	inputs.Parent = player
	local practiceId = Travel.practiceId(player)
	if Tutorial.isOn() then
		Travel.home(player) -- someone else's tutorial
	elseif practiceId and Travel.isTutorial(player) and not PracticeRink.isOn() then
		if workspace:GetAttribute("DevTutorial") then
			toLobby(player) -- Studio draws nothing until a new playtest has had a character
		end
		Tutorial.start(player)
		toPracticeIce(player)
	elseif practiceId then
		PracticeRink.start(practiceId)
		toPracticeIce(player)
	else
		ServerList.start()
		task.spawn(Travel.followInvite, player)
		toLobby(player)
		if Travel.wantsSpot(player) then
			player:SetAttribute("PickSpot", true) -- TutorialScreens opens the picker
		end
		offerTutorial(player)
	end
end

local function onPlayerRemoving(player: Player)
	switching[player] = nil
	lastSwitch[player] = nil
	countdowns[player] = nil
	local model = skaters[player]
	if model then
		model:Destroy()
		skaters[player] = nil
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
