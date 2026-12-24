--!strict
-- Simulation: the shared, fixed-step (60 Hz) gameplay simulation.
-- Runs on BOTH server (authoritative) and client (prediction + resimulation)
-- under Server Authority. Everything that affects competitive state happens here.
--
-- Rules for code called from the bound function:
--   * Only touch properties/methods with "Simulation Access".
--   * Read inputs only through InputActions.
--   * Use time(), never tick()/os.clock().
--   * Store custom state in attributes on predicted instances.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local SkaterSim = require(script.SkaterSim)
local StickSim = require(script.StickSim)
local PuckSim = require(script.PuckSim)
local StickPuckContact = require(script.StickPuckContact)
local StickStick = require(script.StickStick)
local PuckRink = require(script.PuckRink)
local PuckPuck = require(script.PuckPuck)
local SkaterInput = require(script.SkaterInput)
local InputNet = require(script.InputNet)
local BotBrain = require(script.BotBrain)
local GoalieSim = require(script.GoalieSim)
local Checking = require(script.Checking)

export type SkaterInput = {
	move: Vector2, -- X: A/D turn, Y: W/S
	sprint: boolean,
	carve: boolean,
	jump: boolean,
	hardStop: boolean,
	resetPuck: boolean,
	aim: Vector2, -- X: arc position [-1, 1], Y: reach/lift [0, 1]
	bladeSteps: number, -- integer, + = forehand closed / backhand open (wrist roll)
}

export type SkaterRecord = {
	model: Model,
	root: BasePart,
	upright: AlignOrientation,
	blade: BasePart,
	shaft: BasePart, -- its own assembly, placed from the blade each step (STICK_DESIGN.md B2)
	handle: BasePart, -- upper shaft piece (grip), telescopes over the shaft (STICK_DESIGN.md §10.4)
	drive: AlignPosition,
	aimAlign: AlignOrientation,
	actions: { [string]: InputAction }?, -- this machine's InputActions; nil = inputs come from Root attributes (SkaterInput)
	bot: boolean, -- server-driven skater (BotBrain writes its inputs on the server)
	goalie: boolean, -- AI goalie: moved by GoalieSim on every machine, no inputs (MATCH_PLAN.md §11)
	userId: number?, -- the player's UserId (players only; InputNet's buffer key)
	pieces: { StickPuckContact.Piece }?, -- this step's stick motion, filled in by StickSim
}

local Simulation = {}

local isServer = RunService:IsServer()
local skaters: { [Model]: SkaterRecord } = {}
-- The same skaters in a fixed order (by model name), so every machine steps them, and so
-- applies their stick contacts to the puck, in the same order.
local order: { SkaterRecord } = {}

local function rebuildOrder()
	table.clear(order)
	for _, rec in skaters do
		table.insert(order, rec)
	end
	table.sort(order, function(a, b)
		return a.model.Name < b.model.Name
	end)
end
local puck: BasePart? = nil -- the match puck; its attributes hold the match rules (below)
-- Every puck on the ice: the match puck first, then the practice rink's extras by name
-- (Workspace.PracticePucks, docs/LOBBY_PLAN.md §14). A match has only the first.
local pucks: { BasePart } = {}

local ACTION_NAMES = { "Move", "Sprint", "Carve", "Jump", "HardStop", "ResetPuck", "StickAim", "BladeAngle" }

-- Inputs come from the client: anything that isn't a finite value of the right type is
-- replaced by zero, and readInput clamps the rest to its legal range.
local function asVector2(v: any): Vector2
	if typeof(v) ~= "Vector2" or v.X ~= v.X or v.Y ~= v.Y then
		return Vector2.zero
	end
	return v
end

local function asNumber(v: any): number
	return if typeof(v) == "number" and v == v then v else 0
end

-- Read and sanitize one player's inputs. The server never trusts the raw values.
-- SkaterInput.clean clamps and rounds them to a fixed precision, so the value this machine
-- simulates with is exactly what goes into the skater's input attributes (stage 2 of
-- docs/MULTIPLAYER_PLAN.md: every machine simulates every skater from those attributes).
local function readInput(actions: { [string]: InputAction }): SkaterInput
	local flags = (if actions.Sprint:GetState() == true then 1 else 0)
		+ (if actions.Carve:GetState() == true then 2 else 0)
		+ (if actions.Jump:GetState() == true then 4 else 0)
		+ (if actions.HardStop:GetState() == true then 8 else 0)
		+ (if actions.ResetPuck:GetState() == true then 16 else 0)
	return SkaterInput.clean(
		asVector2(actions.Move:GetState()),
		asVector2(actions.StickAim:GetState()),
		asNumber(actions.BladeAngle:GetState()) * Config.Stick.BladeAngleSteps,
		flags
	)
end

-- Several pucks (practice rink): who last touched each and when, in simulation frames, on the
-- puck (attributes By and Touched). R, the goalies and each screen's own puck (MyPuck) use it.
-- A carry touches the puck every step, so it's noted only a few times a second.
local TOUCH_NOTE = 15 -- frames
local function noteTouch(p: BasePart, by: string)
	local frame = InputNet.frame()
	if p:GetAttribute("By") ~= by then
		p:SetAttribute("By", by)
	elseif frame - ((p:GetAttribute("Touched") :: number?) or 0) < TOUCH_NOTE then
		return
	end
	p:SetAttribute("Touched", frame)
end

-- The puck R brings: the one untouched the longest (0 = still in the row).
local function puckToDrop(): BasePart?
	local best: BasePart?, oldest = nil, math.huge
	for _, p in pucks do
		local touched = (p:GetAttribute("Touched") :: number?) or 0
		if touched < oldest then
			best, oldest = p, touched
		end
	end
	return best
end

-- Practice: R drops a puck in front of you. Edge-triggered via an attribute so it
-- resimulates correctly. Only outside a match (the puck's "Practice" attribute, set by
-- MatchServer): during a match it would be a teleport cheat.
local function handlePuckReset(rec: SkaterRecord, input: SkaterInput, practice: boolean)
	local wasHeld = rec.root:GetAttribute("ResetHeld") == true
	if input.resetPuck ~= wasHeld then
		rec.root:SetAttribute("ResetHeld", input.resetPuck)
	end
	local drop = if practice and input.resetPuck and not wasHeld then puckToDrop() else nil
	if drop then
		local heading = rec.root:GetAttribute("Heading") :: number? or 0
		local fwd = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
		local pos = rec.root.Position + fwd * 3.5
		PuckSim.place(drop, Vector3.new(pos.X, Config.Puck.StartPosition.Y, pos.Z))
		if #pucks > 1 then
			noteTouch(drop, rec.model.Name)
		end
	end
end

local stickPieces: { StickPuckContact.Piece } = {}
local hitCandidates: { SkaterRecord } = {} -- skaters that can be checked this step
-- Whose stick each piece is, so a touch can be credited to a skater (docs/MATCH_PLAN.md §9).
local pieceOwner: { [StickPuckContact.Piece]: Model } = {}

-- Match rules the simulation itself must agree on (docs/MATCH_PLAN.md stage 1). MatchServer
-- sets them as attributes on the puck, a predicted instance, so every machine steps them the
-- same way and a client predicts them exactly:
--   FaceoffFrames: simulation steps left before the puck drops. While above 0, skaters can't
--     skate or turn (they hold still; their sticks still move), the puck is held on the dot
--     and sticks don't touch it. Counted down here, on every machine.
--   DropHeight: how high over the dot the puck is held during that wait. It falls during the
--     last Config.Match.DropTime seconds and lands as the count ends. 0 = held on the dot.
--   Practice: true or missing outside a match. The R key works only then.
--   Shooter: during a shootout attempt (docs/MATCH_PLAN.md §16), the model name of the one
--     skater who plays. Every other field skater is parked: frozen like a faceoff, and its
--     stick can't touch the puck. Empty or missing otherwise.
local function frozenInput(input: SkaterInput): SkaterInput
	return {
		move = Vector2.zero,
		sprint = false,
		carve = false,
		jump = false,
		hardStop = true, -- brakes anything left over, so a pushed skater stays put
		resetPuck = input.resetPuck,
		aim = input.aim,
		bladeSteps = input.bladeSteps,
	}
end

-- Server only: called at the end of every simulation step (MatchServer's goal check and
-- touch log). toucher = the skater whose stick last pushed on the puck this step, or nil.
local serverStepHook: ((puck: BasePart?, toucher: Model?) -> ())? = nil
type PuckHook = (puck: BasePart, bump: number, from: Vector3, afterStick: Vector3, afterRink: Vector3, toucher: Model?, goalPiece: string?, frame: number, rerun: boolean) -> ()
local puckHook: PuckHook? = nil
type StickHook = (a: Model, b: Model, at: Vector3, speed: number, frame: number, rerun: boolean) -> ()
local stickHook: StickHook? = nil
local function reportSticks(a: Model, b: Model, at: Vector3, speed: number)
	if stickHook then
		stickHook(a, b, at, speed, InputNet.frame(), RunService:IsResimulating())
	end
end

-- A skater (player or test bot): read its inputs, skate, move its stick.
local function stepSkater(rec: SkaterRecord, dt: number, frozen: boolean, practice: boolean)
	if rec.bot and isServer then
		BotBrain.step(rec.model, rec.root, dt)
	end
	local input
	if rec.actions then
		-- Inputs from this machine (the server for every player, a client for its own
		-- skater): use them and publish them, so every other machine can simulate this
		-- skater. The local client writes the same values the server will, so its
		-- prediction of these attributes matches.
		-- With our own delivery on (InputNet, root attribute OwnInput), the server takes the
		-- player's inputs from what the client sent for this frame, and the client from its
		-- own record of this frame, instead of the InputActions Roblox delivers.
		if InputNet.enabled(rec.root) then
			local frame = InputNet.frame()
			if isServer then
				input = InputNet.serverInput(rec.userId :: number, frame)
			else
				input = InputNet.clientInput(frame, readInput(rec.actions))
			end
		else
			input = readInput(rec.actions)
		end
		SkaterInput.write(rec.root, input)
	else
		-- Another player or a bot: the latest inputs the server has published. Until
		-- newer ones arrive, the last ones are kept (and corrected by rollback after).
		input = SkaterInput.read(rec.root)
	end
	-- The published inputs stay the real ones; every machine applies the freeze itself.
	if frozen then
		input = frozenInput(input)
	end
	-- Knocked down (Simulation.Checking): no skating control, and no puck reset.
	-- The stick is only planned here; it's finished after the sticks meet (step below).
	if Checking.stepDown(rec, dt) then
		StickSim.plan(rec, input, dt)
		return
	end
	SkaterSim.step(rec, input, dt)
	StickSim.plan(rec, input, dt)
	handlePuckReset(rec, input, practice)
end

-- One step of every puck: ice drag, the sticks, each other, then the rink.
local befores: { Vector3 } = {}
local v0s: { Vector3 } = {}
local v1s: { Vector3 } = {}
local touchers: { [number]: Model } = {}
local bumps: { number } = {}
local function stepPucks(dt: number)
	local several = #pucks > 1
	table.clear(touchers)
	for i, p in pucks do
		PuckSim.step(p, dt)
		-- Where the puck really is before the sticks move it: StickPuckContact rewrites the
		-- puck's start position to land where the blade pushed it, so the goal check has
		-- to sweep from here (else a blade pinning the puck on the net pushed it through).
		befores[i] = p.Position
		v0s[i] = p.AssemblyLinearVelocity
		local piece = StickPuckContact.step(p, stickPieces, dt, i)
		v1s[i] = p.AssemblyLinearVelocity
		bumps[i] = 0
		if piece then
			local toucher = pieceOwner[piece]
			touchers[i] = toucher
			if several and toucher:GetAttribute("Goalie") ~= true then
				noteTouch(p, toucher.Name)
			end
		end
	end
	if several then
		PuckPuck.step(pucks, dt, bumps)
	end
	for i, p in pucks do
		-- Last, so nothing leaves the step inside the ice or a wall, and the result is what
		-- the engine integrates this step.
		if several then
			v0s[i] += p.AssemblyLinearVelocity - v1s[i] -- leave another puck's push out of the stick's
			v1s[i] = p.AssemblyLinearVelocity
		end
		local goalPiece = PuckRink.step(p, dt, befores[i])
		if puckHook then
			puckHook(p, bumps[i], v0s[i], v1s[i], p.AssemblyLinearVelocity, touchers[i], goalPiece, InputNet.frame(), RunService:IsResimulating())
		end
	end
end

local function step(dt: number)
	table.clear(stickPieces)
	table.clear(pieceOwner)
	local faceoffFrames = if puck then (puck:GetAttribute("FaceoffFrames") :: number?) or 0 else 0
	local frozen = faceoffFrames > 0
	local practice = puck == nil or puck:GetAttribute("Practice") ~= false
	local shooter = if puck then puck:GetAttribute("Shooter") else nil
	local shootout = typeof(shooter) == "string" and shooter ~= ""
	-- Body checks (docs/MATCH_PLAN.md §18), before anyone moves. Not during a faceoff
	-- countdown, and not for goalies or parked shootout skaters.
	if Config.Checking.Enabled and not frozen then
		table.clear(hitCandidates)
		for _, rec in order do
			if not rec.goalie and not (shootout and rec.model.Name ~= shooter) then
				table.insert(hitCandidates, rec)
			end
		end
		Checking.detect(hitCandidates, dt)
	end
	-- The pucks as the sticks find them this step (a puck on the boards stops a blade pressing
	-- it, STICK_DESIGN.md §14.4).
	StickPuckContact.setPucks(pucks)
	for _, rec in order do
		if rec.goalie then
			-- AI goalie: every machine runs the same goalie step from the simulated puck, so
			-- it's predicted exactly; its stick holds one fixed pose.
			GoalieSim.step(rec, if #pucks > 1 then GoalieSim.pickPuck(rec, pucks, InputNet.frame()) else puck, dt)
			StickSim.plan(rec, GoalieSim.StickInput, dt)
		else
			stepSkater(rec, dt, frozen or (shootout and rec.model.Name ~= shooter), practice)
		end
	end
	-- Sticks against sticks, on every planned move at once (STICK_DESIGN.md §14.15), then each
	-- stick finishes its step where it really ends up.
	StickStick.resolve(order, if stickHook then reportSticks else nil)
	for _, rec in order do
		StickSim.finish(rec, dt)
		-- A parked or knocked-down skater's stick can't touch the puck, nor one slipping out
		-- through a net (STICK_DESIGN.md §14.20).
		local parked = not rec.goalie and shootout and rec.model.Name ~= shooter
		if rec.pieces and not parked and not rec.plan.letGo and not Checking.isDown(rec.root) then
			for _, piece in rec.pieces do
				table.insert(stickPieces, piece)
				pieceOwner[piece] = rec.model
			end
		end
	end
	local toucher: Model? = nil
	if puck then
		if frozen then
			-- Faceoff: the puck hangs over the dot, then falls and lands as the count ends.
			local height = (puck:GetAttribute("DropHeight") :: number?) or 0
			local fallTime = Config.Match.DropTime
			local fell = math.clamp(1 - (faceoffFrames - 1) / 60 / fallTime, 0, 1) -- share of the fall
			local up = height * (1 - fell * fell)
			PuckSim.place(puck, Config.Puck.StartPosition + Vector3.new(0, up, 0))
			if height > 0 and fell > 0 then
				-- Falling for real, but never into the ice within this step.
				local speed = math.min(2 * height * fell / fallTime, (up + Config.Puck.StartPosition.Y - 0.09) * 60)
				puck.AssemblyLinearVelocity = Vector3.new(0, -speed, 0)
			end
			puck:SetAttribute("FaceoffFrames", faceoffFrames - 1)
		else
			stepPucks(dt)
			toucher = touchers[1]
		end
	end
	if serverStepHook then
		serverStepHook(puck, toucher)
	end
end

-- Server only. The hook runs inside the simulation, so it must only read state (MatchServer
-- uses it to check for goals and log stick touches) and leave any changes to code outside the
-- simulation.
function Simulation.SetServerStepHook(fn: ((puck: BasePart?, toucher: Model?) -> ())?)
	assert(isServer, "SetServerStepHook is server only")
	serverStepHook = fn
end

-- Client only, for sounds (PuckSounds): called once per step for each puck, with how hard another
-- puck hit it (0 = none), its velocity before the sticks, after them, and after the boards, ice and goals, whose stick touched it, which
-- goal piece it hit (PuckGoal's names), the step's frame number, and whether it's a re-run after a correction (the same frames again).
-- Runs inside the simulation: it must only read, and keep what it needs for later.
function Simulation.SetPuckHook(fn: PuckHook?)
	assert(not isServer, "SetPuckHook is client only")
	puckHook = fn
end

-- Client only, for sounds (HitSounds): called whenever two sticks touch in a step (possibly
-- more than once), with how fast the touching spots were closing. The same rules apply.
function Simulation.SetStickHook(fn: StickHook?)
	assert(not isServer, "SetStickHook is client only")
	stickHook = fn
end

-- Registration happens OUTSIDE the simulation (events + WaitForChild are not simulation-safe).
local function setPredicted(inst: Instance)
	if not isServer then
		RunService:SetPredictionMode(inst, Enum.PredictionMode.On)
	end
end

local function registerSkater(model: Model)
	-- Every machine simulates every skater (docs/MULTIPLAYER_PLAN.md stage 2). Inputs:
	--   * on the server: each player's InputActions; bots via BotBrain;
	--   * on a client: its own skater's InputActions; everyone else (players and bots) from
	--     the input attributes the server publishes on their Root.
	local isBot = model:GetAttribute("Bot") == true
	local userId = model:GetAttribute("UserId")
	local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not isBot and not player then
		return
	end
	local localInputs = player ~= nil and (isServer or player == Players.LocalPlayer)

	local root = model:WaitForChild("Root", 10) :: BasePart?
	local stick = model:WaitForChild("Stick", 10)
	local blade = stick and stick:WaitForChild("Blade", 10) :: BasePart?
	local shaft = stick and stick:WaitForChild("Shaft", 10) :: BasePart?
	local handle = stick and stick:WaitForChild("Handle", 10) :: BasePart?
	if not (root and blade and shaft and handle) then
		warn("[Simulation] skater incomplete, not registered:", model:GetFullName())
		return
	end

	local actions: { [string]: InputAction }? = nil
	if player and localInputs then
		local controls = player:WaitForChild("Inputs", 10)
		controls = controls and controls:WaitForChild("Controls", 10)
		if not controls then
			warn("[Simulation] player inputs missing, not registered:", model:GetFullName())
			return
		end
		local a: { [string]: InputAction } = {}
		for _, name in ACTION_NAMES do
			a[name] = controls:WaitForChild(name, 10) :: InputAction
		end
		actions = a
	end

	setPredicted(root)
	setPredicted(blade)
	setPredicted(shaft)
	setPredicted(handle)

	skaters[model] = {
		model = model,
		root = root,
		upright = root:WaitForChild("Upright") :: AlignOrientation,
		blade = blade,
		shaft = shaft,
		handle = handle,
		drive = blade:WaitForChild("Drive") :: AlignPosition,
		aimAlign = blade:WaitForChild("Aim") :: AlignOrientation,
		actions = actions,
		bot = isBot,
		goalie = model:GetAttribute("Goalie") == true,
		userId = if player then player.UserId else nil,
	}
	rebuildOrder()

	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			skaters[model] = nil
			rebuildOrder()
		end
	end)
end

function Simulation.Initialize()
	local skaterFolder = workspace:WaitForChild("Skaters")
	skaterFolder.ChildAdded:Connect(function(child)
		if child:IsA("Model") then
			task.spawn(registerSkater, child)
		end
	end)
	for _, child in skaterFolder:GetChildren() do
		if child:IsA("Model") then
			task.spawn(registerSkater, child)
		end
	end

	task.spawn(function()
		local p = workspace:WaitForChild("Puck") :: BasePart
		setPredicted(p)
		puck = p
		pucks = { p }
		-- The practice rink's extras: there only while it's on (ServerScriptService.PracticeRink).
		local extras = workspace:WaitForChild("PracticePucks")
		local function relist()
			local list: { BasePart } = {}
			for _, e in extras:GetChildren() do
				if e:IsA("BasePart") then
					table.insert(list, e)
				end
			end
			table.sort(list, function(a, b)
				return a.Name < b.Name
			end)
			table.insert(list, 1, p)
			pucks = list
		end
		extras.ChildAdded:Connect(function(e)
			setPredicted(e)
			relist()
		end)
		extras.ChildRemoved:Connect(relist)
		for _, e in extras:GetChildren() do
			setPredicted(e)
		end
		relist()
	end)

	task.spawn(InputNet.start) -- remotes (the client waits for the server's)
	RunService:BindToSimulation(step, Enum.StepFrequency.Hz60)
end

return Simulation
