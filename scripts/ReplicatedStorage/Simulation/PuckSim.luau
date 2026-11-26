--!strict
-- PuckSim: puck adjustments on top of Roblox physics, one 60 Hz step.
-- Collisions with the ice, boards and skaters are resolved by the physics engine. This module
-- only adds what the engine doesn't model the way we want:
--   * ice drag (the puck and ice are frictionless; drag is ours, so it's tunable),
--   * spin decay,
--   * a hard speed cap,
--   * out-of-bounds reset.
-- Stick contact is handled by StickPuckContact (docs/STICK_DESIGN.md §11), which runs
-- right after this each step.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local C = Config.Puck
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis is X; stand it flat

local PuckSim = {}

function PuckSim.place(puck: BasePart, position: Vector3)
	puck.CFrame = CFrame.new(position) * FLAT
	puck.AssemblyLinearVelocity = Vector3.zero
	puck.AssemblyAngularVelocity = Vector3.zero
end

function PuckSim.step(puck: BasePart, dt: number)
	if puck.Position.Y < C.KillY then
		PuckSim.place(puck, C.StartPosition)
		return
	end

	local v = puck.AssemblyLinearVelocity
	local keep = math.max(0, 1 - C.LinearDrag * dt)
	local newV = Vector3.new(v.X * keep, v.Y, v.Z * keep)
	if newV.Magnitude > C.MaxSpeed then
		newV = newV.Unit * C.MaxSpeed
	end
	local w = puck.AssemblyAngularVelocity * math.max(0, 1 - C.AngularDrag * dt)
	-- Lying flat on the ice, the engine's resting contact rocks the puck a little every
	-- step (about 1.5 rad/s and 0.14 studs/s up and down, flipping sign), and client and
	-- server can end up out of phase. That showed up as small puck corrections in about
	-- half of all glides. Clearing the rocking and the leftover vertical speed each step
	-- gives both sides the same start (measured: 0 corrections in 40 shots).
	if puck.Position.Y < C.FlatOnIceY and math.abs(v.Y) < C.FlatOnIceMaxVy then
		w = Vector3.new(0, w.Y, 0)
		-- Ice friction: a constant slowdown while sliding (real puck-on-ice friction). Slow
		-- pucks stop within a few studs; fast passes and shots barely notice it. LinearDrag
		-- alone barely slowed slow pucks, so light touches glided ~30+ studs.
		local hs = math.sqrt(newV.X * newV.X + newV.Z * newV.Z)
		local k = if hs > 1e-6 then math.max(hs - C.IceFriction * dt, 0) / hs else 0
		newV = Vector3.new(newV.X * k, 0, newV.Z * k)
	end
	puck.AssemblyLinearVelocity = newV
	puck.AssemblyAngularVelocity = w
end

return PuckSim
