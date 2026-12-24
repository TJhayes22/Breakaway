--!strict
-- GoalieSim: the AI goalie (docs/MATCH_PLAN.md §11), one 60 Hz step.
--
-- Runs inside the shared simulation on EVERY machine, server and clients (Q47), from the
-- same inputs: the simulated puck, the goalie's own state and Config. So a client predicts
-- its goalies exactly, the same way it predicts the puck: a goalie corrects only when the
-- puck it reacts to was mispredicted, and then together with it. No goalie inputs are sent.
--
-- All state is on the Root, so it's part of the rollback snapshot (attributes on a predicted
-- instance, plus its physics): no state lives in this module, and there's no randomness.
--   Heading     facing (radians), as for skaters
--   ShotTicks   simulation steps since the current shot was seen (-1 = no shot); the
--               reaction time is counted in these ticks, not seconds
--   ShotCross   where that shot's path crosses the goal line (studs across from the middle)
-- Set by MatchServer on the model, constant while it plays: Team ("Home" defends the west
-- net, "Away" the east, as in MatchServer) and Difficulty (a Config.Goalie.Presets key).
--
-- Behavior, each step:
--   * Angle play: stand on the line from the puck to the middle of the goal line, further
--     out (up to MaxDepth) when the puck is far, deeper when it's close. Puck at or behind
--     the goal line: hug the post on its side. Never further sideways than a post hug, so
--     it always stays in its crease.
--   * Shot: when a shot is seen, the goalie is "set": it stops where it is (angle play would
--     otherwise follow the moving puck with no delay at all). After ReactionTicks steps it
--     moves to block where the puck's path crosses its own depth line: a low shot (under
--     PadHeight there) on the nearer pad, a higher one on the middle of its body. So
--     closing the five-hole takes a slide too. Speed and acceleration are capped, so a quick
--     shot beats it to the corners or through the legs.
--   * Movement: slides in any direction toward that spot (no skating), facing the puck
--     (at most FacingMaxAngle from straight out; held still during a shot). Following the
--     puck (angle play) is capped at TrackSpeed; reacting to a shot (stopping, then
--     blocking) uses MaxSpeed.
--   * Stick: fixed, blade square and low in front (StickInput).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(script.Parent.PuckGoal)
local SkaterInput = require(script.Parent.SkaterInput)

local G = Config.Goalie
local R = Config.Rink
local PADS_HALF = Config.Skater.BodySize.X * G.PadSpanScale / 2
-- Furthest sideways the goalie goes: its outer pad edge just past the inside of the post.
local POST_LATERAL = Config.Goal.Width / 2 - PADS_HALF + G.PostGap
-- Across from the goalie's middle to the middle of a pad: where it takes a low shot.
local PAD_MID = (G.FiveHoleWidth / 2 + PADS_HALF) / 2
local GRAVITY = Config.World.Gravity
local TWO_PI = 2 * math.pi

local GoalieSim = {}

-- The goalie's stick input: it never changes (Q48: blade flat in front, no poke checks).
GoalieSim.StickInput = SkaterInput.clean(Vector2.zero, G.StickAim, 0, 0)

-- The net a team's goalie defends: the middle of its goal line (on the ice) and the unit
-- vector pointing out of the net into the rink.
function GoalieSim.netFor(team: any): (Vector3, Vector3)
	local goal = PuckGoal.Goals[if team == "Home" then 2 else 1]
	return Vector3.new(goal.x, R.IceY, R.Center.Z), Vector3.new(-goal.sign, 0, 0)
end

-- Heading (as skaters use it: forward = (-sin h, 0, -cos h)) that faces `dir`.
local function headingOf(dir: Vector3): number
	return math.atan2(-dir.X, -dir.Z)
end

local function wrap(a: number): number
	return (a + math.pi) % TWO_PI - math.pi
end

local function setAttr(inst: Instance, name: string, value: any)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

-- Angle play: where to stand for a puck at (pOut, pLat) in goal terms (out = in front of
-- the goal line, lat = across from the middle). Returns (out, lat) for the goalie's center.
local function angleSpot(pOut: number, pLat: number, maxDepth: number): (number, number)
	if pOut <= 0.3 then
		-- At or behind the goal line: hug the post on the puck's side.
		return G.MinDepth, if pLat >= 0 then POST_LATERAL else -POST_LATERAL
	end
	local dist = math.sqrt(pOut * pOut + pLat * pLat)
	local t = math.clamp((dist - G.NearDistance) / (G.FarDistance - G.NearDistance), 0, 1)
	local depth = G.MinDepth + (maxDepth - G.MinDepth) * t
	return depth, pLat * depth / pOut
end

-- Where a puck's path crosses the goal line, if it's a shot (coming at the net fast enough and
-- on target), else nil. pOut, pLat: where it is, in goal terms; closing: its speed at the line.
local function shotAt(pOut: number, pLat: number, closing: number, across: number): number?
	if pOut > 0 and closing >= G.ShotMinSpeed then
		local cross = pLat + across * (pOut / closing)
		if math.abs(cross) <= Config.Goal.Width / 2 + G.ShotMargin then
			return cross
		end
	end
	return nil
end

-- Practice rink, several pucks: the one this goalie plays. The shot that gets there first; with
-- none, the nearest puck someone touched lately, then the nearest lying around; pucks in or
-- behind the net last. frame: the simulation frame (the pucks' Touched attribute counts in them).
function GoalieSim.pickPuck(rec: any, pucks: { BasePart }, frame: number): BasePart?
	local center, out = GoalieSim.netFor(rec.model:GetAttribute("Team"))
	local best: BasePart?, bestScore = nil, math.huge
	for _, puck in pucks do
		local at, v = puck.Position - center, puck.AssemblyLinearVelocity
		local pOut, closing = at:Dot(out), -v:Dot(out)
		local score
		if shotAt(pOut, at.Z, closing, v.Z) then
			score = pOut / closing
		else
			local touched = (puck:GetAttribute("Touched") :: number?) or 0
			local recent = touched > 0 and frame - touched < Config.Practice.RecentTime * 60
			score = at.Magnitude + (if pOut <= 0 then 1e6 elseif recent then 1e3 else 1e4)
		end
		if score < bestScore then
			best, bestScore = puck, score
		end
	end
	setAttr(rec.root, "Watch", if best then best.Name else nil) -- for the drawn head (SkaterLooks)
	return best
end

function GoalieSim.step(rec: any, puck: BasePart?, dt: number)
	local root: BasePart = rec.root
	local model: Model = rec.model
	local P = G.Presets[model:GetAttribute("Difficulty") :: any] or G.Presets[G.Difficulty]
	local center, out = GoalieSim.netFor(model:GetAttribute("Team"))
	local pos = root.Position
	local v0 = root.AssemblyLinearVelocity

	-- Where to go, in goal terms. Without a puck: hold the middle at MinDepth.
	local tOut, tLat = G.MinDepth, 0
	local speedCap = P.TrackSpeed
	local face = out
	-- Facing is held during a shot: the goalie stays squared to where the shot came from.
	-- Turning after a puck that's already flying past swung the far pad back toward the goal
	-- line and steered glove-side low shots in (docs/CHARACTER_PLAN.md §21).
	local holdFacing = false
	if puck then
		local pp = puck.Position
		local pv = puck.AssemblyLinearVelocity
		local pOut = (pp - center):Dot(out)
		local pLat = pp.Z - center.Z
		local closing = -pv:Dot(out) -- puck speed toward the goal line

		-- Shot detection, and the reaction countdown in simulation ticks.
		local shotCross = shotAt(pOut, pLat, closing, pv.Z)
		local ticks = (root:GetAttribute("ShotTicks") :: number?) or -1
		if shotCross then
			local prev = (root:GetAttribute("ShotCross") :: number?) or 0
			if ticks < 0 or math.abs(shotCross - prev) > G.RetargetDistance then
				ticks = 0 -- a new shot, or a deflection: the reaction starts over
				setAttr(root, "ShotCross", shotCross)
			else
				ticks += 1
			end
		else
			ticks = -1
		end
		setAttr(root, "ShotTicks", ticks)

		if shotCross and ticks >= P.ReactionTicks then
			-- Block where the puck's path crosses the goalie's own depth line: a low puck on
			-- the nearer pad, a higher one on the middle of the body.
			local depth = math.clamp((pos - center):Dot(out), G.MinDepth, P.MaxDepth)
			local t = math.max(0, (pOut - depth) / closing)
			local crossLat = pLat + pv.Z * t
			local crossHeight = pp.Y + pv.Y * t - 0.5 * GRAVITY * t * t - R.IceY
			local aim = 0
			if crossHeight < G.PadHeight then
				aim = if crossLat >= pos.Z - center.Z then PAD_MID else -PAD_MID
			end
			tOut, tLat = depth, crossLat - aim
			speedCap = P.MaxSpeed
		elseif shotCross then
			-- Set, waiting out the reaction: hold the current spot.
			tOut, tLat = (pos - center):Dot(out), pos.Z - center.Z
			speedCap = P.MaxSpeed
		else
			tOut, tLat = angleSpot(pOut, pLat, P.MaxDepth)
		end
		face = Vector3.new(pp.X - pos.X, 0, pp.Z - pos.Z)
		holdFacing = shotCross ~= nil
	end
	tLat = math.clamp(tLat, -POST_LATERAL, POST_LATERAL)

	-- Slide toward the spot: speed capped, eased in near it, acceleration capped.
	local target = center + out * tOut + Vector3.new(0, 0, tLat)
	local toT = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	local d = toT.Magnitude
	local speed = math.min(speedCap, math.sqrt(2 * P.Accel * d), d * G.StoppingGain)
	local want = if d > 1e-4 then toT * (speed / d) else Vector3.zero
	local vh = Vector3.new(v0.X, 0, v0.Z)
	local dv = want - vh
	local maxDv = P.Accel * dt
	if dv.Magnitude > maxDv then
		dv = dv.Unit * maxDv
	end
	vh += dv
	root.AssemblyLinearVelocity = Vector3.new(vh.X, v0.Y, vh.Z)

	-- Face the puck, at most FacingMaxAngle from straight out, turning at TurnRate (not
	-- during a shot: see holdFacing).
	local hOut = headingOf(out)
	local rel = if face.Magnitude > 0.1 then wrap(headingOf(face) - hOut) else 0
	rel = math.clamp(rel, -G.FacingMaxAngle, G.FacingMaxAngle)
	local heading = (root:GetAttribute("Heading") :: number?) or hOut
	local turn = if holdFacing then 0 else math.clamp(wrap(hOut + rel - heading), -G.TurnRate * dt, G.TurnRate * dt)
	heading = hOut + wrap(heading + turn - hOut) -- stays within half a turn of straight out
	root:SetAttribute("Heading", heading)
	rec.upright.CFrame = CFrame.Angles(0, heading, 0)
	local w = root.AssemblyAngularVelocity
	root.AssemblyAngularVelocity = Vector3.new(w.X, turn / dt, w.Z)
end

return GoalieSim
