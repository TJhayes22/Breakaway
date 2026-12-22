--!strict
-- PuckFlight: where a puck in the air will first come down, if nobody touches it. Pure math on
-- the same rules and numbers as PuckSim and PuckRink (gravity, drag, board bounces, goals), so
-- the answer matches the real flight. Only predicts; it never changes the puck.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(script.Parent.PuckGoal)
local PuckRink = require(script.Parent.PuckRink)

local R = Config.Rink
local STEP = 1 / 60
local MAX_STEPS = 60 * 8 -- longest flight looked at

local PuckFlight = {}

-- How high above its resting height the puck will get (or is now, when falling).
function PuckFlight.peak(position: Vector3, velocity: Vector3): number
	local up = math.max(velocity.Y, 0)
	return position.Y - PuckRink.RestY + up * up / (2 * Config.World.Gravity)
end

-- Returns the landing spot and the seconds until then, or nil if it doesn't land in time.
function PuckFlight.landing(position: Vector3, velocity: Vector3): (Vector3?, number)
	local g = Config.World.Gravity
	local keep = math.max(0, 1 - Config.Puck.LinearDrag * STEP)
	local x, y, z = position.X, position.Y, position.Z
	local vx, vy, vz = velocity.X, velocity.Y, velocity.Z
	for i = 1, MAX_STEPS do
		vx *= keep
		vz *= keep
		local nx, nz = x + vx * STEP, z + vz * STEP
		local ny = y + vy * STEP - R.GravityStepFactor * g * STEP * STEP
		vy -= g * STEP
		-- Boards: back onto the wall, then PuckRink's bounce and friction.
		local outside = PuckRink.wallDistance(nx, nz)
		if outside > 0 then
			local ux, uz = PuckRink.wallNormal(nx, nz)
			nx -= ux * outside
			nz -= uz * outside
			local vn = vx * ux + vz * uz
			if vn > 0 then
				local e = R.BoardRestitution
					* math.clamp((vn - R.BounceMinSpeed) / (R.BounceFullSpeed - R.BounceMinSpeed), 0, 1)
				local jn = (1 + e) * vn
				vx -= jn * ux
				vz -= jn * uz
				local tx, tz = -uz, ux
				local vt = vx * tx + vz * tz
				local f = -math.sign(vt) * math.min(R.BoardFriction * jn, math.abs(vt))
				vx += tx * f
				vz += tz * f
			end
		end
		-- Goals: posts, crossbar and net.
		local gPos, gVel, hit = PuckGoal.sweep(Vector3.new(x, y, z), Vector3.new(nx, ny, nz), Vector3.new(vx, vy, vz), STEP)
		if hit then
			nx, ny, nz = gPos.X, gPos.Y, gPos.Z
			vx, vy, vz = gVel.X, gVel.Y, gVel.Z
		end
		if ny <= PuckRink.RestY and vy <= 0 then
			return Vector3.new(nx, R.IceY, nz), i * STEP
		end
		x, y, z = nx, ny, nz
	end
	return nil, 0
end

return PuckFlight
