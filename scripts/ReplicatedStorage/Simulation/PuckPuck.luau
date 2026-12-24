--!strict
-- PuckPuck: pucks against each other, one 60 Hz step. Only the practice rink has more than one
-- (docs/LOBBY_PLAN.md §14); a match never gets here.
--
-- Like the sticks and the rink, Roblox does not collide pucks with each other (collision group
-- Puck x Puck is off), so they can't tip or stack. Every puck is a flat disc of the same weight:
--   * two that would meet during the step (seen from above, at overlapping heights) bounce apart
--     along the line between them, wherever in the step that happens, so speed doesn't matter;
--   * two that already overlap (one dropped onto another) slide apart, a little each step.
-- Runs after the sticks and before PuckRink, so nothing here can put a puck through a wall.
-- Client and server run the same math in the same order, so they agree.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local P = Config.Puck
local ACROSS = 2 * P.Radius
local TALL = 2 * P.HalfHeight

local PuckPuck = {}

-- Reused every step.
local pos: { Vector3 } = {}
local vel: { Vector3 } = {}
local changed: { boolean } = {}

-- bumps[i] is set to how hard puck i was hit by another this step (studs/s; 0 = not), for sounds.
function PuckPuck.step(pucks: { BasePart }, dt: number, bumps: { number })
	local n = #pucks
	for i, puck in pucks do
		pos[i], vel[i], changed[i], bumps[i] = puck.Position, puck.AssemblyLinearVelocity, false, 0
	end
	for i = 1, n - 1 do
		for j = i + 1, n do
			local d = pos[j] - pos[i]
			local v = vel[j] - vel[i]
			local reach = ACROSS + v.Magnitude * dt
			if d.X * d.X + d.Z * d.Z > reach * reach then
				continue
			end
			local gap2 = d.X * d.X + d.Z * d.Z - ACROSS * ACROSS
			local t = 0 -- when in the step they meet
			if gap2 > 0 then
				local a = v.X * v.X + v.Z * v.Z
				local b = d.X * v.X + d.Z * v.Z
				local disc = b * b - a * gap2
				if b >= 0 or a < 1e-9 or disc < 0 then
					continue
				end
				t = (-b - math.sqrt(disc)) / a
				if t > dt then
					continue
				end
			end
			if math.abs(d.Y + v.Y * t) >= TALL then
				continue -- one passes over the other
			end
			local at = Vector3.new(d.X + v.X * t, 0, d.Z + v.Z * t)
			local apart = at.Magnitude
			local normal = if apart > 1e-4 then at / apart else Vector3.xAxis
			local closing = -v:Dot(normal)
			if closing > 0 then
				-- Equal weights: each takes half. No bounce on a gentle touch.
				local e = P.PuckRestitution * math.clamp(closing / P.PuckBounceFullSpeed, 0, 1)
				local push = normal * ((1 + e) * closing / 2)
				vel[i] -= push
				vel[j] += push
				-- Start positions that land them where the bounce would, moving at the new speeds.
				pos[i] += push * t
				pos[j] -= push * t
				changed[i], changed[j] = true, true
				bumps[i], bumps[j] = math.max(bumps[i], push.Magnitude), math.max(bumps[j], push.Magnitude)
			end
			if gap2 < -1e-3 then
				local slide = normal * (math.min(ACROSS - apart, P.PuckPushApart) / 2)
				pos[i] -= slide
				pos[j] += slide
				changed[i], changed[j] = true, true
			end
		end
	end
	for i, puck in pucks do
		if changed[i] then
			puck.CFrame = CFrame.new(pos[i]) * puck.CFrame.Rotation
			puck.AssemblyLinearVelocity = vel[i]
		end
	end
end

return PuckPuck
