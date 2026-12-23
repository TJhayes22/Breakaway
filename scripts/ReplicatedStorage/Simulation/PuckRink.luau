--!strict
-- PuckRink: our own puck-vs-rink contact, one 60 Hz step (docs/RINK_PUCK_PLAN.md).
--
-- Roblox does not collide the puck with the ice, boards or glass (collision groups
-- Puck x Rink are off). Each step this module works out where the puck will be at the end
-- of the step and keeps it inside the rink:
--   * Ice: the puck can't go below its resting height. A hard enough landing bounces; a
--     soft one settles. On the ice the puck is held up against gravity by this module.
--   * Walls: one wall along the rink's outline (Config.Rink: straight sides, rounded
--     corners), with no top, so the puck can never leave the rink. The puck's whole path
--     during the step is tested, so speed doesn't matter.
--   * Goals: posts, crossbar and net, swept by Simulation.PuckGoal after the walls and ice.
--   * The puck is always a flat disc: it stays level and only spins around the vertical.
-- Client and server run the same math on the same state, so they agree.
--
-- Runs last in the step. The engine then moves the puck by its velocity (after adding
-- gravity), so we write a start position and velocity that land on the end state we want.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(script.Parent.PuckGoal)

local R = Config.Rink
local PUCK_R = Config.Puck.Radius
local REST_Y = R.IceY + Config.Puck.HalfHeight

-- The puck's center must stay inside this rounded rectangle (the rink's outline moved in
-- by the puck's radius).
local HALF_X = R.HalfLength - PUCK_R
local HALF_Z = R.HalfWidth - PUCK_R
local CORNER = math.max(R.CornerRadius - PUCK_R, 0)
-- Speed into the wall (studs/s) below which a contact counts as sliding along it, not a hit.
local SLIDE_EPS = 1e-6

local PuckRink = {}

-- Distance from (x, z) to the wall: negative inside, positive outside.
local function wallDistance(x: number, z: number): number
	local qx = math.abs(x - R.Center.X) - (HALF_X - CORNER)
	local qz = math.abs(z - R.Center.Z) - (HALF_Z - CORNER)
	local ox, oz = math.max(qx, 0), math.max(qz, 0)
	return math.sqrt(ox * ox + oz * oz) + math.min(math.max(qx, qz), 0) - CORNER
end

-- Unit direction pointing out of the rink at (x, z), for a point on or near the wall.
local function wallNormal(x: number, z: number): (number, number)
	local dx, dz = x - R.Center.X, z - R.Center.Z
	local sx, sz = if dx < 0 then -1 else 1, if dz < 0 then -1 else 1
	local qx = math.abs(dx) - (HALF_X - CORNER)
	local qz = math.abs(dz) - (HALF_Z - CORNER)
	if qx > 0 and qz > 0 then
		local len = math.sqrt(qx * qx + qz * qz)
		return sx * qx / len, sz * qz / len -- in a corner
	elseif qx > qz then
		return sx, 0
	else
		return 0, sz
	end
end

-- The ice under the puck's end-of-step height and vertical speed. The height we read can be
-- off by a few thousandths (the engine rounds it, by a different amount in different
-- places), so "on the ice" has a small tolerance. Returns the new height, vertical speed,
-- and whether the puck is lying on the ice (or landed too softly to bounce).
local function iceRule(yEnd: number, vyEnd: number): (number, number, boolean)
	if yEnd <= REST_Y + R.RestTolerance and vyEnd <= 0 then
		local impact = -vyEnd
		if impact > R.IceBounceMinSpeed then
			return REST_Y, impact * R.IceRestitution, false
		end
		return REST_Y, 0, true
	end
	return yEnd, vyEnd, false
end

-- Exposed for tests and debug tools.
PuckRink.wallDistance = wallDistance
PuckRink.wallNormal = wallNormal
PuckRink.RestY = REST_Y

-- sweepFrom: where the puck really was at the start of the step, before stick contact
-- rewrote its position (Simulation passes it); the goals are swept from there.
-- Returns the name of the goal piece it touched, if any (for sounds).
function PuckRink.step(puck: BasePart, dt: number, sweepFrom: Vector3?): string?
	if not R.Enabled then
		return nil
	end
	local cf = puck.CFrame
	local p = cf.Position
	local v = puck.AssemblyLinearVelocity
	local g = Config.World.Gravity

	-- ===== Walls (seen from above) =====
	local x, z = p.X, p.Z
	local vx, vz = v.X, v.Z
	-- Already outside (something shoved it there): bring it back to the wall first.
	local d0 = wallDistance(x, z)
	if d0 > 0 then
		local nx, nz = wallNormal(x, z)
		x -= nx * d0
		z -= nz * d0
	end
	local remaining = dt
	for _ = 1, 4 do
		local ex, ez = x + vx * remaining, z + vz * remaining
		if wallDistance(ex, ez) <= 0 then
			x, z = ex, ez
			remaining = 0
			break
		end
		-- The path crosses the wall once (the rink is convex): find where, by halving.
		local lo, hi = 0, 1
		for _ = 1, 24 do
			local mid = (lo + hi) / 2
			if wallDistance(x + vx * remaining * mid, z + vz * remaining * mid) <= 0 then
				lo = mid
			else
				hi = mid
			end
		end
		x, z = x + vx * remaining * lo, z + vz * remaining * lo
		remaining *= 1 - lo
		local nx, nz = wallNormal(x, z)
		local vn = vx * nx + vz * nz
		if vn > SLIDE_EPS then
			-- Bounce: no bounce on a gentle touch (so a puck lying against the boards is
			-- still), full bounce on a hit.
			local e = R.BoardRestitution
				* math.clamp((vn - R.BounceMinSpeed) / (R.BounceFullSpeed - R.BounceMinSpeed), 0, 1)
			local jn = (1 + e) * vn
			vx -= jn * nx
			vz -= jn * nz
			-- Friction along the wall, limited by how hard the hit was.
			local tx, tz = -nz, nx
			local vt = vx * tx + vz * tz
			local f = math.min(R.BoardFriction * jn, math.abs(vt))
			if vt > 0 then
				f = -f
			end
			vx += tx * f
			vz += tz * f
		else
			-- The puck isn't moving into the wall here, yet a straight path ahead leaves the
			-- rink: it is sliding along a rounded corner. Follow the wall: take the straight
			-- move, put the end point back on the wall, and turn the velocity to run along
			-- the wall there. Speed is kept, less friction from how hard the turn presses
			-- the puck into the boards.
			ex, ez = x + vx * remaining, z + vz * remaining
			local d = wallDistance(ex, ez)
			local mx, mz = wallNormal(ex, ez)
			x, z = ex - mx * d, ez - mz * d
			local press = vx * mx + vz * mz
			if press > 0 then
				local speed = math.sqrt(vx * vx + vz * vz)
				local tx, tz = vx - press * mx, vz - press * mz
				local tl = math.sqrt(tx * tx + tz * tz)
				if tl > 1e-9 then
					local s = math.max(speed - R.BoardFriction * press, 0) / tl
					vx, vz = tx * s, tz * s
				else
					vx, vz = 0, 0
				end
			end
			remaining = 0
			break
		end
	end
	if remaining > 0 then
		-- Still heading out after four bounces in one step (wedged in a corner): stop on the wall.
		local nx, nz = wallNormal(x, z)
		local vn = vx * nx + vz * nz
		if vn > 0 then
			vx -= vn * nx
			vz -= vn * nz
		end
	end

	-- ===== Ice =====
	-- Where the engine would put the puck: gravity is added to the velocity, then the
	-- puck moves (GravityStepFactor covers how the engine splits the step).
	local vyEnd = v.Y - g * dt
	local yEnd = p.Y + v.Y * dt - R.GravityStepFactor * g * dt * dt
	local hold
	yEnd, vyEnd, hold = iceRule(yEnd, vyEnd)

	-- ===== Goals (posts, crossbar, net) =====
	-- The goals sit well away from the boards, so a puck can't touch both in one step.
	-- Swept from where the puck really was: when a stick pushed it this step, p is only the
	-- start that lands on the stick's result, and a blade pressing the puck on the net could
	-- put both p and the end past the thin net (it came out the other side; 2026-11-29 playtest).
	local gPos, gVel, gHit, gName = PuckGoal.sweep(sweepFrom or p, Vector3.new(x, yEnd, z), Vector3.new(vx, vyEnd, vz), dt)
	if gHit then
		x, z, vx, vz = gPos.X, gPos.Z, gVel.X, gVel.Z
		yEnd, vyEnd, hold = iceRule(gPos.Y, gVel.Y)
	end

	-- ===== Write the start state that lands on (x, yEnd, z) with (vx, vyEnd, vz) =====
	local vySet = vyEnd + g * dt
	local ySet = yEnd - vySet * dt + R.GravityStepFactor * g * dt * dt
	if hold then
		-- This upward speed is exactly used up by the engine's gravity step, so the puck
		-- stays at its height without its position being rewritten every step.
		vySet = R.GravityStepFactor * g * dt
		ySet = if math.abs(p.Y - REST_Y) > R.RestTolerance then REST_Y else p.Y
	end
	local xSet, zSet = x - vx * dt, z - vz * dt
	if math.abs(vx - v.X) > 1e-9 or math.abs(vz - v.Z) > 1e-9 or math.abs(vySet - v.Y) > 1e-9 then
		puck.AssemblyLinearVelocity = Vector3.new(vx, vySet, vz)
	end

	-- Always a flat disc: level, spinning only around the vertical.
	local w = puck.AssemblyAngularVelocity
	if w.X ~= 0 or w.Z ~= 0 then
		puck.AssemblyAngularVelocity = Vector3.new(0, w.Y, 0)
	end
	local axis = cf.XVector -- the cylinder's axis
	local tilted = axis.Y < 0.99999
	local moved = math.abs(xSet - p.X) > 1e-6 or math.abs(zSet - p.Z) > 1e-6 or math.abs(ySet - p.Y) > 1e-6
	if tilted or moved then
		local rot = cf.Rotation
		if tilted then
			local yv = cf.YVector
			local h = Vector3.new(yv.X, 0, yv.Z)
			h = if h.Magnitude > 1e-3 then h.Unit else -Vector3.xAxis
			rot = CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, h)
		end
		puck.CFrame = CFrame.new(xSet, ySet, zSet) * rot
	end
	return gName
end

return PuckRink
