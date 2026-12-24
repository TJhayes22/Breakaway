--!strict
-- Tutorial: the tutorial's server side (docs/LOBBY_PLAN.md §16). A private server for one player
-- (Travel, PlayerSetup), who does the steps in ReplicatedStorage.TutorialSteps one at a time.
-- It only watches the simulated skater and puck, and places the puck; gameplay is untouched.
--   * ReplicatedStorage.Tutorial (attributes) is what the screens show: On; Step; Phase ("Do",
--     "Nice" = just done, "Move" = black screen while you're put at the next step's start, "End"); Progress; Hint (stuck a while); CanSkip.
--   * ReplicatedStorage.TutorialSkip: the N key, once CanSkip is set.
--   * ReplicatedStorage.TutorialNext ("JumpIn" | "Practice"): where to after the end.
--   * Tutorial.goalieNet(): the net MatchServer puts the Easy goalie in, on the last step.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(ReplicatedStorage.Simulation.PuckGoal)
local PuckSim = require(ReplicatedStorage.Simulation.PuckSim)
local Steps = require(ReplicatedStorage.TutorialSteps)
local PlayerProfile = require(script.Parent.PlayerProfile)
local SkaterFactory = require(script.Parent.SkaterFactory)
local Travel = require(script.Parent.Travel)

local STOPPED = 1.5 -- studs/s
local STOPPED_FOR = 0.25 -- s
local PUSH_SPEED = 1 -- studs/s, the puck counts as moving
local PUCK_AHEAD = 6 -- studs in front of the skater the puck is put (the blade rests at 4.9)
local PUCK_FAR = 16 -- studs away it comes back by itself...
local PUCK_BACK = 1 -- ...after this many seconds
local SHOT_BACK = 2.5 -- the same, after a pass or a shot
local PASSED_BACK = 1 -- s from a good pass to the next puck
local WITH_PUCK = 14 -- studs; further from it, a gate isn't "carried" through
local LOOSE = 8 -- studs from you: you're not handling it
local NET_NEAR = 9 -- a loose puck this near the net was a try, over after...
local NET_TIME = 3 -- ...this many seconds without a goal
local SHOT_SPOT = Vector3.new(48, 0, 0) -- the puck goes here if you're closer to the net than this
local SHOT_ROOM = 26
local TRIES = 6 -- tries on the goalie before you may move on
local PUCK_MAX = Vector3.new(66, 0, 30) -- it's never put further out than this

local puck = workspace:WaitForChild("Puck") :: BasePart

local Tutorial = {}

local state = Instance.new("Configuration")
state.Name = "Tutorial"
state:SetAttribute("On", false)
state.Parent = ReplicatedStorage

local skip = Instance.new("RemoteEvent")
skip.Name = "TutorialSkip"
skip.Parent = ReplicatedStorage

local after = Instance.new("RemoteEvent")
after.Name = "TutorialNext"
after.OnServerEvent:Connect(function(player: Player, where: any)
	if state:GetAttribute("Phase") ~= "End" then
		return
	end
	if where == "JumpIn" then
		Travel.home(player, "Finding you a game...", true)
	elseif where == "Practice" then
		Travel.toPractice(player)
	end
end)
after.Parent = ReplicatedStorage

function Tutorial.isOn(): boolean
	return state:GetAttribute("On") == true
end

function Tutorial.goalieNet(): string?
	return if state:GetAttribute("Goalie") then Steps.Net else nil
end

-- Where the player comes on, and the heading.
function Tutorial.spawn(): (CFrame, number)
	local at = Vector3.new(Steps.Start.X, SkaterFactory.StandY, Steps.Start.Z)
	return CFrame.Angles(0, Steps.StartHeading, 0) + at, Steps.StartHeading
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function putPuck(at: Vector3)
	PuckSim.place(puck, Vector3.new(at.X, Config.Puck.StartPosition.Y, at.Z))
end

-- From the skater toward `target`, or in front of them without one (or right on it). On the side
-- of the middle if that's too close to the boards.
local function puckAhead(root: BasePart, target: Vector3?)
	local heading = (root:GetAttribute("Heading") :: number?) or 0
	local here = flat(root.Position)
	local dir = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
	if target and (target - here).Magnitude > PUCK_AHEAD * 2 then
		dir = (target - here).Unit
	end
	local at = here + dir * PUCK_AHEAD
	if math.abs(at.X) > PUCK_MAX.X or math.abs(at.Z) > PUCK_MAX.Z then
		at = here - here.Unit * PUCK_AHEAD
	end
	putPuck(at)
end

-- Brings the puck back once it's been far from the skater for `wait` seconds. Returns whether it did.
local function puckMinder(wait: number): (root: BasePart, dt: number, target: Vector3?) -> boolean
	local away = 0
	return function(root, dt, target)
		away = if (flat(puck.Position) - flat(root.Position)).Magnitude > PUCK_FAR then away + dt else 0
		if away <= wait then
			return false
		end
		away = 0
		puckAhead(root, target)
		return true
	end
end

-- Each kind of step: called every frame, returns the progress so far.
type Watch = (root: BasePart, dt: number) -> number
local kinds: { [string]: (step: Steps.Step, root: BasePart) -> Watch } = {}

function kinds.Rings(step)
	local passed = 0
	return function(root)
		local spot = step.spots[passed + 1]
		if spot and (flat(root.Position) - spot).Magnitude < Steps.RingRadius then
			passed += 1
		end
		return passed
	end
end

function kinds.Box(step)
	local still = 0
	return function(root, dt)
		local off = flat(root.Position) - step.spots[1]
		local half = step.size :: number
		local inside = math.abs(off.X) < half and math.abs(off.Z) < half
		still = if inside and flat(root.AssemblyLinearVelocity).Magnitude < STOPPED then still + dt else 0
		return if still >= STOPPED_FOR then 1 else 0
	end
end

function kinds.Push(step, start)
	puckAhead(start)
	local mind = puckMinder(PUCK_BACK)
	local pushes, slid, counted = 0, 0, false
	return function(root, dt)
		local speed = flat(puck.AssemblyLinearVelocity).Magnitude
		if speed > PUSH_SPEED then
			slid += speed * dt
			if slid >= (step.distance :: number) and not counted then
				counted = true
				pushes += 1
			end
		else
			slid, counted = 0, false
		end
		if pushes < step.need and mind(root, dt) then
			slid, counted = 0, false
		end
		return pushes
	end
end

function kinds.Carry(step, start)
	local mind = puckMinder(PUCK_BACK)
	local gate, meIn, puckIn = 1, false, false
	puckAhead(start, step.spots[1])
	local function inside(at: Vector3, spot: Vector3, slack: number): boolean
		return math.abs(at.X - spot.X) < 1.5 and math.abs(at.Z - spot.Z) < (step.size :: number) + slack
	end
	return function(root, dt)
		local spot = step.spots[gate]
		if not spot then
			return gate - 1
		end
		mind(root, dt, spot)
		if (flat(puck.Position) - flat(root.Position)).Magnitude > WITH_PUCK then
			meIn, puckIn = false, false
		else
			meIn = meIn or inside(root.Position, spot, 1)
			puckIn = puckIn or inside(puck.Position, spot, 0)
		end
		if meIn and puckIn then
			gate, meIn, puckIn = gate + 1, false, false
		end
		return gate - 1
	end
end

function kinds.Pass(step, start)
	local mind = puckMinder(SHOT_BACK)
	local passes, again = 0, 0
	puckAhead(start, step.spots[1])
	return function(root, dt)
		if again > 0 then -- the last one was good; the next puck is on its way
			again -= dt
			if again <= 0 then
				puckAhead(root, step.spots[passes + 1])
			end
			return passes
		end
		local spot = step.spots[passes + 1]
		if spot then
			mind(root, dt, spot)
			if (flat(puck.Position) - spot).Magnitude < (step.size :: number) and (flat(root.Position) - spot).Magnitude > (step.distance :: number) then
				passes += 1
				again = if step.spots[passes + 1] then PASSED_BACK else 0
			end
		end
		return passes
	end
end

function kinds.Shoot(step, start)
	local net = step.spots[1]
	local goal = if Steps.Net == "Away" then 1 else 2 -- PuckGoal's number for it
	local function newPuck(root: BasePart)
		if (flat(root.Position) - net).Magnitude < SHOT_ROOM then
			putPuck(SHOT_SPOT)
		else
			puckAhead(root, net)
		end
	end
	local away, near, tries = 0, 0, 0
	newPuck(start)
	return function(root, dt)
		if PuckGoal.goalAt(puck.Position) == goal then
			return 1
		end
		local at = flat(puck.Position)
		local far = (at - flat(root.Position)).Magnitude
		near = if (at - net).Magnitude < NET_NEAR and far > LOOSE then near + dt else 0
		-- Left lying at SHOT_SPOT it isn't lost: the arrow leads back to it.
		local lost = far > PUCK_FAR and (at - SHOT_SPOT).Magnitude > 4
		away = if lost then away + dt else 0
		if near > NET_TIME or away > SHOT_BACK then
			tries += 1
			near, away = 0, 0
			newPuck(root)
			if tries >= TRIES then
				state:SetAttribute("Tried", true)
			end
		end
		return 0
	end
end

-- Puts the skater at the step's start, facing its first spot, while the screen is black.
local STICK_SETTLES = 0.35 -- s; moved this far, the stick would knock the new puck away
local function moveTo(step: Steps.Step, root: BasePart)
	task.wait(Steps.FadeTime + 0.05)
	putPuck(Steps.PuckWaits)
	local dir = if step.spots[1] then step.spots[1] - step.start else Vector3.xAxis
	local at = Vector3.new(step.start.X, SkaterFactory.StandY, step.start.Z)
	SkaterFactory.place(root.Parent :: Model, at, math.atan2(-dir.X, -dir.Z))
	task.wait(STICK_SETTLES)
end

local function rootOf(player: Player): BasePart?
	for _, m in workspace.Skaters:GetChildren() do
		if m:GetAttribute("UserId") == player.UserId then
			return m:FindFirstChild("Root") :: BasePart?
		end
	end
	return nil
end

local function run(player: Player)
	local root = rootOf(player)
	while not root do
		if not player.Parent then
			return
		end
		task.wait()
		root = rootOf(player)
	end
	putPuck(Steps.PuckWaits)
	local skipped = false
	skip.OnServerEvent:Connect(function(who)
		if who == player and state:GetAttribute("CanSkip") then
			skipped = true
		end
	end)
	for i, step in Steps.List do
		skipped = false
		state:SetAttribute("Step", i)
		state:SetAttribute("Progress", 0)
		state:SetAttribute("Tried", false)
		state:SetAttribute("Goalie", step.goalie == true)
		if i > 1 then
			state:SetAttribute("Phase", "Move")
			moveTo(step, root)
			if not root.Parent then
				return -- they left
			end
		end
		state:SetAttribute("Phase", "Do")
		local watch = kinds[step.kind](step, root)
		local progress, since = 0, 0
		while progress < step.need and not skipped do
			local dt = RunService.Heartbeat:Wait()
			if not root.Parent then
				return -- they left
			end
			since += dt
			local now = watch(root, dt)
			if now ~= progress then
				progress, since = now, 0
				state:SetAttribute("Progress", progress)
			end
			local canSkip = since > Steps.SkipAfter or state:GetAttribute("Tried") == true
			state:SetAttribute("Hint", since > Steps.HintAfter or canSkip)
			state:SetAttribute("CanSkip", canSkip)
		end
		state:SetAttribute("Hint", false)
		state:SetAttribute("CanSkip", false)
		if not skipped then
			state:SetAttribute("Phase", "Nice")
			task.wait(Steps.NiceTime)
		end
	end
	state:SetAttribute("Phase", "End")
	PlayerProfile.setTutorial(player, "done")
end

-- Makes this server the player's tutorial, for good. It begins once they're on the ice.
function Tutorial.start(player: Player)
	if Tutorial.isOn() then
		return
	end
	state:SetAttribute("Step", 1)
	state:SetAttribute("Progress", 0)
	state:SetAttribute("Phase", "Do")
	state:SetAttribute("Hint", false)
	state:SetAttribute("CanSkip", false)
	state:SetAttribute("On", true)
	task.spawn(run, player)
end

return Tutorial
