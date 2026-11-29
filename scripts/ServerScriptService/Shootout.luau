--!strict
-- Shootout (server): the penalty shootout's rules (docs/MATCH_PLAN.md §2.6, §16).
-- MatchServer runs the flow (states, teleports, timers, HUD attributes). This module holds the
-- parts that don't need the match state: who shoots next, when it's decided, where everyone
-- lines up, and how an attempt ends.
--
-- Marks: each team's attempts so far as a string, one character per attempt: "G" for a goal,
-- "X" for anything else. Home shoots first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(ReplicatedStorage.Simulation.PuckGoal)
local SkaterFactory = require(script.Parent.SkaterFactory)

local SO = Config.Shootout
local R = Config.Rink

local Shootout = {}

export type Result = "Goal" | "Save" | "Miss" | "Time"

local function goals(marks: string): number
	local _, n = marks:gsub("G", "")
	return n
end

-- The team that shoots next: Home first, then alternating.
function Shootout.nextTeam(home: string, away: string): string
	return if #home <= #away then "Home" else "Away"
end

-- The winner once it's decided, else nil.
-- First Config.Shootout.Rounds rounds: decided as soon as one team can't catch up, even with
-- goals on all its remaining shots. Then sudden death: decided after a full round where one
-- team scored and the other didn't.
function Shootout.winner(home: string, away: string): string?
	local hg, ag = goals(home), goals(away)
	local hn, an = #home, #away
	if hn <= SO.Rounds and an <= SO.Rounds then
		if hg + (SO.Rounds - hn) < ag then
			return "Away"
		elseif ag + (SO.Rounds - an) < hg then
			return "Home"
		end
		return nil
	end
	if hn == an and hg ~= ag then
		return if hg > ag then "Home" else "Away"
	end
	return nil
end

-- Where the shooter starts: behind the center dot, facing the net it shoots at. Home attacks
-- +X (heading -pi/2), Away -X, as in regulation.
function Shootout.shooterSpot(team: string): (Vector3, number)
	local dir = if team == "Home" then 1 else -1
	local dot = Config.Puck.StartPosition
	return Vector3.new(dot.X - dir * SO.ShooterBehind, SkaterFactory.StandY, dot.Z), -dir * math.pi / 2
end

-- Spot `i` of `n` in a team's waiting row: along its own side boards (Home -Z, Away +Z),
-- centered on the red line, facing the ice.
function Shootout.rowSpot(team: string, i: number, n: number): (Vector3, number)
	local side = if team == "Home" then -1 else 1
	local x = R.Center.X + (i - (n + 1) / 2) * SO.RowSpacing
	local z = R.Center.Z + side * (R.HalfWidth - SO.RowFromBoards)
	-- Heading 0 faces -Z, pi faces +Z.
	return Vector3.new(x, SkaterFactory.StandY, z), if team == "Home" then math.pi else 0
end

---------------------------------------------------------------------------------------------
-- One attempt. Fed every server simulation step from the drop; returns a result when it ends
-- (the 8 s limit is MatchServer's).

export type Attempt = {
	goalIndex: number, -- PuckGoal.Goals index of the net being shot at
	shooter: Model,
	goalie: Model?, -- the goalie defending that net
	goalieTouched: boolean,
	stepsSinceTouch: number,
	prevVel: Vector3?,
}

function Shootout.newAttempt(team: string, shooter: Model, goalie: Model?): Attempt
	return {
		-- Goal 1 is the east net (+X), which Home shoots at.
		goalIndex = if team == "Home" then 1 else 2,
		shooter = shooter,
		goalie = goalie,
		goalieTouched = false,
		stepsSinceTouch = 0,
		prevVel = nil,
	}
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- toucher: the skater whose stick pushed the puck this step, or nil (Simulation's hook).
function Shootout.step(a: Attempt, puck: BasePart, toucher: Model?): Result?
	local pos, vel = puck.Position, puck.AssemblyLinearVelocity

	local inNet = PuckGoal.goalAt(pos)
	if inNet == a.goalIndex then
		return "Goal" -- also when it's the goalie's own deflection going in (Q59)
	elseif inNet then
		return "Miss" -- the far net
	end

	if a.goalieTouched then
		a.stepsSinceTouch += 1
		if toucher == a.shooter then
			return "Save" -- no rebounds (Q59)
		end
	elseif toucher and toucher == a.goalie then
		a.goalieTouched = true -- the goalie's stick
	elseif toucher == nil and a.prevVel and a.goalie then
		-- Pads and body: a sudden change in the puck's path right at the goalie.
		local root = a.goalie:FindFirstChild("Root") :: BasePart?
		if root then
			local change = flat(vel - a.prevVel).Magnitude
			local dist = flat(pos - root.Position).Magnitude
			if change > SO.GoalieTouchSpeedChange and dist < SO.GoalieReach then
				a.goalieTouched = true
			end
		end
	end
	a.prevVel = vel

	-- Past the goal line extended without going in: wide, over or behind the net.
	local goal = PuckGoal.Goals[a.goalIndex]
	if (pos.X - goal.x) * goal.sign > SO.MissPastLine then
		return if a.goalieTouched then "Save" else "Miss"
	end

	if a.goalieTouched then
		if a.stepsSinceTouch >= math.round(SO.AfterTouchTime * 60) or flat(vel).Magnitude < SO.AfterTouchStopSpeed then
			return "Save"
		end
	end
	return nil
end

return Shootout
