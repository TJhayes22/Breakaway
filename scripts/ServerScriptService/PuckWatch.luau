--!strict
-- PuckWatch: works out what players do with the puck, for the daily tasks (docs/PROGRESSION_PLAN.md
-- §6) and the saved stats (docs/STATS_PLAN.md). MatchServer's simulation hook feeds it every server step of live play; it only reads there
-- and keeps what it saw. Rewards collects that outside the simulation with take().
--   * "carry"   one second of skating with the puck
--   * "past"    carried the puck past an opponent, toward their net
--   * "steals"  got hold of the puck an opponent had
--   * "shots"   a shot on target: the goalie stopped a puck that was going in. (Goals are shots
--               too: Rewards adds those.)
--   * "passes"  a teammate got hold of the puck you had
-- Having the puck means touching it again and again with nobody else in between.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(ReplicatedStorage.Simulation.PuckGoal)

local GAP = 45 -- steps between two touches that still count as having the puck
local HOLD = 24 -- steps of having it before it's really yours
local LOST = 180 -- steps after an opponent had it that getting it is still a steal
local CARRY_SPEED = 5 -- studs/s
local CARRY_REACH = 10 -- studs from the body to the puck
local PAST_NEAR = 14 -- studs to an opponent being passed
local PAST_BY = 1.5 -- studs in front of them, then behind
local PAST_AGAIN = 180 -- steps before the same opponent counts again
local LOOK_EVERY = 6 -- steps between looks at the opponents
local SHOT_SPEED = 12 -- studs/s toward the net
local SHOT_FROM = 70 -- studs from the goal line at most
local SHOT_AGAIN = 60 -- steps between two shots of one player

local skaterFolder = workspace:WaitForChild("Skaters")

local PuckWatch = {}

export type Event = { model: Model, kind: string }
local events: { Event } = {}

local step = 0
local holder: Model? = nil -- the last skater to touch it
local heldFor, sinceTouch = 0, 0
local owner: Model? = nil -- the last skater who really had it
local ownerSeen = 0
local carried = 0
local ahead: { [Model]: boolean } = {} -- opponents in front of the carrier
local passedAt: { [Model]: number } = {}
local shotAt: { [Model]: number } = {}
local onTarget = false -- it was going in, a step ago
local shotCounted = false -- since the last touch
local lastVel: Vector3? = nil

function PuckWatch.reset()
	holder, owner = nil, nil
	heldFor, sinceTouch, carried = 0, 0, 0
	onTarget, shotCounted, lastVel = false, false, nil
	table.clear(ahead)
end

-- What happened since the last call.
function PuckWatch.take(): { Event }
	local list = events
	if #list > 0 then
		events = {}
	end
	return list
end

local function flat(v: Vector3): Vector2
	return Vector2.new(v.X, v.Z)
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("Root")
	return if root and root:IsA("BasePart") then root else nil
end

-- Goal 1 is the east net (+X), which Home shoots at.
local function targetOf(model: Model): any
	return PuckGoal.Goals[if model:GetAttribute("Team") == "Home" then 1 else 2]
end

-- Would the puck go in, flying on like this?
local function goingIn(pos: Vector3, vel: Vector3, goal: any): boolean
	local speed, dist = vel.X * goal.sign, (goal.x - pos.X) * goal.sign
	if speed < SHOT_SPEED or dist < 0 or dist > SHOT_FROM then
		return false
	end
	local t = dist / speed
	local z = pos.Z + vel.Z * t - Config.Rink.Center.Z
	local y = pos.Y + vel.Y * t - Config.World.Gravity * t * t / 2 -- below 0: it lands first
	return math.abs(z) < Config.Goal.Width / 2 and y < Config.Goal.Height
end

local function lookAtOpponents(carrier: Model, root: BasePart)
	local sign, team = targetOf(carrier).sign, carrier:GetAttribute("Team")
	for _, m in skaterFolder:GetChildren() do
		if m:IsA("Model") and m ~= carrier and m:GetAttribute("Goalie") ~= true and m:GetAttribute("Team") ~= team then
			local other = rootOf(m)
			local off = if other then flat(other.Position - root.Position) else nil
			if not off or off.Magnitude > PAST_NEAR then
				ahead[m] = nil
			elseif off.X * sign > PAST_BY then
				ahead[m] = true
			elseif off.X * sign < -PAST_BY and ahead[m] then
				ahead[m] = nil
				if step - (passedAt[m] or -PAST_AGAIN) >= PAST_AGAIN then
					passedAt[m] = step
					table.insert(events, { model = carrier, kind = "past" })
				end
			end
		end
	end
end

-- Once per server step of live play. toucher: whose stick pushed the puck (Simulation's hook).
function PuckWatch.step(puck: BasePart, toucher: Model?)
	step += 1
	local pos, vel = puck.Position, puck.AssemblyLinearVelocity
	local byGoalie = toucher ~= nil and toucher:GetAttribute("Goalie") == true

	-- The goalie's stick, pads or body, on a puck that was going in.
	if holder and onTarget and not shotCounted then
		local stopped = byGoalie
		if not stopped and not toucher and lastVel then
			local goalie = skaterFolder:FindFirstChild("Goalie_" .. (if holder:GetAttribute("Team") == "Home" then "Away" else "Home"))
			local root = if goalie and goalie:IsA("Model") then rootOf(goalie) else nil
			stopped = root ~= nil
				and flat(vel - lastVel).Magnitude > Config.Shootout.GoalieTouchSpeedChange
				and flat(pos - root.Position).Magnitude < Config.Shootout.GoalieReach
		end
		if stopped then
			shotCounted = true
			if step - (shotAt[holder] or -SHOT_AGAIN) >= SHOT_AGAIN then
				shotAt[holder] = step
				table.insert(events, { model = holder, kind = "shots" })
			end
		end
	end

	-- Who has it.
	if toucher and not byGoalie then
		if toucher ~= holder then
			holder, heldFor, carried = toucher, 0, 0
			table.clear(ahead)
		end
		sinceTouch = 0
		shotCounted = false
	else
		sinceTouch += 1
	end
	local has = holder ~= nil and sinceTouch <= GAP and not byGoalie
	if not has then
		heldFor, carried = 0, 0
		table.clear(ahead)
	elseif holder then
		heldFor += 1
		if heldFor >= HOLD then
			if owner ~= holder then
				if owner and step - ownerSeen <= LOST then
					if owner:GetAttribute("Team") ~= holder:GetAttribute("Team") then
						table.insert(events, { model = holder, kind = "steals" })
					else
						table.insert(events, { model = owner, kind = "passes" })
					end
				end
				owner = holder
			end
			ownerSeen = step
			local root = rootOf(holder)
			if root and flat(pos - root.Position).Magnitude < CARRY_REACH then
				if flat(root.AssemblyLinearVelocity).Magnitude > CARRY_SPEED then
					carried += 1
					if carried >= 60 then
						carried = 0
						table.insert(events, { model = holder, kind = "carry" })
					end
				end
				if step % LOOK_EVERY == 0 then
					lookAtOpponents(holder, root)
				end
			end
		end
	end

	onTarget = holder ~= nil and goingIn(pos, vel, targetOf(holder))
	lastVel = vel
end

-- A new match: forget the old one's skaters.
function PuckWatch.clear()
	PuckWatch.reset()
	table.clear(passedAt)
	table.clear(shotAt)
	events = {}
end

return PuckWatch
