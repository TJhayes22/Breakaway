--!strict
-- Checking: body checks (docs/MATCH_PLAN.md §18). Part of the shared simulation, so it runs on
-- every machine and a knockdown is predicted and rolled back like everything else.
--
-- Bodies already bump through Roblox physics. A hard hit (closing speed at least
-- Config.Checking.HitSpeed) also knocks the hit player down; on a head-on, both (Q62).
-- While down (root attribute DownFrames > 0):
--   * the body falls over in the direction it was hit and, the harder the hit, rolls over
--     along the ice. The Upright constraint drives this (it aims at a lying orientation
--     instead of standing). A plain physics tip-over doesn't work: the skaters' ice is
--     frictionless, so the feet never catch and the box just rocks back up;
--   * no control (the caller skips SkaterSim), ice drag slows the slide;
--   * the stick can't touch the puck (the caller leaves its pieces out).
-- For the last GetUpTime the constraint aims back at standing, facing the heading the skater
-- had when hit. All state is in root attributes (DownFrames, DownTotal, DownPush,
-- DownStrength), which the simulation predicts and rolls back; nothing is kept in Lua.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local K = Config.Checking
local GET_UP_FRAMES = math.round(K.GetUpTime * 60)
local STAND_RESPONSIVENESS = Config.Skater.UprightResponsiveness
local STAND_Y = Config.Rink.IceY + Config.Skater.BodySize.Y / 2 -- body center when standing

local Checking = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Checking.isDown(root: BasePart): boolean
	return ((root:GetAttribute("DownFrames") :: number?) or 0) > 0
end

-- Knock one skater down. push: unit direction it's hit toward; closing: hit speed.
local function knockDown(root: BasePart, push: Vector3, closing: number)
	local strength = math.clamp((closing - K.HitSpeed) / (K.FullSpeed - K.HitSpeed), 0, 1)
	local frames = math.round((K.DownTimeMin + (K.DownTimeMax - K.DownTimeMin) * strength) * 60)
	root:SetAttribute("DownFrames", frames)
	root:SetAttribute("DownTotal", frames)
	root:SetAttribute("DownPush", push)
	root:SetAttribute("DownStrength", strength)
	root.AssemblyLinearVelocity += push * closing * K.HitPush
end

-- Looks for hard hits among `recs` (field skaters that can be hit this step: no goalies, no
-- parked shootout skaters) before they move. A pair hits when they'll touch within this step
-- while closing at HitSpeed or more. One knockdown at a time: a skater already down isn't
-- knocked down again, and right after a hit the bounce has stopped them closing.
function Checking.detect(recs: { any }, dt: number)
	local reach = 2 * K.BodyRadius
	for i = 1, #recs do
		local a: BasePart = recs[i].root
		for j = i + 1, #recs do
			local b: BasePart = recs[j].root
			local d = flat(b.Position - a.Position)
			local dist = d.Magnitude
			if dist > 1e-3 and dist < reach + 2 then
				local n = d / dist
				local aToward = flat(a.AssemblyLinearVelocity):Dot(n)
				local bToward = -flat(b.AssemblyLinearVelocity):Dot(n)
				local closing = aToward + bToward
				if closing >= K.HitSpeed and dist - closing * dt <= reach then
					-- The one moving less toward the other is the one hit; both on a head-on.
					local slower, faster = math.min(aToward, bToward), math.max(aToward, bToward)
					local headOn = slower > 0 and slower >= faster * K.HeadOnShare
					if (headOn or aToward < bToward) and not Checking.isDown(a) then
						knockDown(a, -n, closing)
					end
					if (headOn or bToward < aToward) and not Checking.isDown(b) then
						knockDown(b, n, closing)
					end
				end
			end
		end
	end
end

-- Back to the normal standing setup of the Upright constraint.
local function stand(rec: any)
	local upright: AlignOrientation = rec.upright
	if not upright.Enabled then
		upright.Enabled = true
	end
	if upright.Responsiveness ~= STAND_RESPONSIVENESS then
		upright.Responsiveness = STAND_RESPONSIVENESS
	end
end

-- One step for a skater that's down, instead of SkaterSim. Returns false (and only makes sure
-- Upright is in its standing setup) when the skater isn't down.
function Checking.stepDown(rec: any, dt: number): boolean
	local root: BasePart = rec.root
	local upright: AlignOrientation = rec.upright
	local frames = (root:GetAttribute("DownFrames") :: number?) or 0
	if frames <= 0 then
		stand(rec)
		return false
	end
	frames -= 1
	root:SetAttribute("DownFrames", frames)
	root:SetAttribute("TurnVel", 0)
	local heading = (root:GetAttribute("Heading") :: number?) or 0
	local standing = CFrame.Angles(0, heading, 0)

	if frames > GET_UP_FRAMES then
		-- Lying: fall over toward the push, then roll along it (more for harder hits), easing
		-- out over RollTime.
		local push = root:GetAttribute("DownPush")
		local pushDir = if typeof(push) == "Vector3" and push.Magnitude > 1e-3 then push.Unit else standing.LookVector
		local strength = (root:GetAttribute("DownStrength") :: number?) or 0
		local total = (root:GetAttribute("DownTotal") :: number?) or frames
		local elapsed = (total - frames) / 60
		local p = math.min(elapsed / K.RollTime, 1)
		local roll = K.RollTurns * 2 * math.pi * strength * (1 - (1 - p) * (1 - p))
		local tipAxis = Vector3.yAxis:Cross(pushDir) -- the top of the body falls along the push
		upright.Enabled = true
		if upright.Responsiveness ~= K.FallResponsiveness then
			upright.Responsiveness = K.FallResponsiveness
		end
		upright.CFrame = CFrame.fromAxisAngle(pushDir, roll) * CFrame.fromAxisAngle(tipAxis, math.rad(90)) * standing
	else
		-- Getting up: turn back to standing (slowly, over the whole get-up) facing the old
		-- heading. Turning about the body's center at the usual speed swings the lower half
		-- into the ice and the engine fires the body into the air.
		upright.Enabled = true
		if upright.Responsiveness ~= K.GetUpResponsiveness then
			upright.Responsiveness = K.GetUpResponsiveness
		end
		upright.CFrame = standing
	end

	-- The slide dies down on the ice. Upward speed is capped while lying (the fall and the
	-- roll knock the box against the ice) and, while getting up, set to raise the body
	-- steadily to standing height by the end.
	local v = root.AssemblyLinearVelocity
	local speed = flat(v).Magnitude
	local k = if speed > 1e-6 then math.max(speed - K.DownDrag * dt, 0) / speed else 0
	local vy = if frames > GET_UP_FRAMES
		then math.min(v.Y, K.DownMaxRise)
		else math.clamp((STAND_Y - root.Position.Y) / (math.max(frames, 1) / 60), -K.GetUpMaxRise, K.GetUpMaxRise)
	root.AssemblyLinearVelocity = Vector3.new(v.X * k, vy, v.Z * k)
	return true
end

return Checking
