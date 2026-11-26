--!strict
-- SkaterSim: momentum skating for one skater, one 60 Hz step.
--
-- Velocity is split into a forward part (along the skates) and a sideways part.
--   * Forward: thrust with a tapering accel curve, braking, backwards skating, slow glide loss.
--   * Sideways: bled off quickly ("edge grip"); part of what's lost is redirected forward.
-- That split is what makes turning feel like carving on ice: velocity swings toward
-- your heading over time, and turn radius naturally grows with speed.
--
-- Milestone 2 stage 1 (docs/SKATER_CAMERA_PLAN.md) adds:
--   * Sprint (Shift with W): more thrust and a higher top speed, drains stamina.
--   * Stamina: one bar (attribute "Stamina", 0..1) that refills after a short pause.
--   * Hard stop (C): strong braking of all horizontal speed, no ramp.
--   * Carve (Ctrl): faster turning and more edge grip; the camera crouches (attribute "Carving").
-- Custom state lives in attributes on the root, which the simulation predicts and rolls back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local C = Config.Skater

local SkaterSim = {}

-- Write an attribute only when it changes (each write replicates).
local function setAttr(inst: Instance, name: string, value: any)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

function SkaterSim.step(rec: any, input: any, dt: number)
	local root: BasePart = rec.root
	local carving = input.carve
	setAttr(root, "Carving", carving)

	-- Heading (yaw). A/D turn; D = turn right = negative yaw in Roblox.
	-- The yaw rate ramps toward the target instead of jumping, so turns ease in and out.
	local heading = (root:GetAttribute("Heading") :: number?) or 0
	local turnVel = (root:GetAttribute("TurnVel") :: number?) or 0
	local targetTurn = -input.move.X * (if carving then C.CarveTurnRate else C.TurnRate)
	local maxChange = C.TurnAccel * dt
	turnVel += math.clamp(targetTurn - turnVel, -maxChange, maxChange)
	heading += turnVel * dt
	root:SetAttribute("Heading", heading)
	setAttr(root, "TurnVel", turnVel)
	rec.upright.CFrame = CFrame.Angles(0, heading, 0)

	local fwd = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
	local right = Vector3.new(math.cos(heading), 0, -math.sin(heading))

	local v = root.AssemblyLinearVelocity
	local vf = v:Dot(fwd)
	local vr = v:Dot(right)
	local throttle = input.move.Y

	-- Stamina: sprinting drains it; it refills StaminaRegenDelay after the last use.
	local stamina = (root:GetAttribute("Stamina") :: number?) or 1
	local idle = (root:GetAttribute("StaminaIdle") :: number?) or C.StaminaRegenDelay
	local sprinting = input.sprint and throttle > 0 and vf >= 0 and stamina > 0 and not input.hardStop
	if sprinting then
		stamina = math.max(0, stamina - dt / C.SprintDuration)
		idle = 0
	else
		idle += dt
		if idle >= C.StaminaRegenDelay then
			stamina = math.min(1, stamina + dt / C.StaminaRegenTime)
		end
	end
	setAttr(root, "Stamina", stamina)
	setAttr(root, "StaminaIdle", math.min(idle, C.StaminaRegenDelay))
	setAttr(root, "Sprinting", sprinting)

	-- Hard stop: skates turned across, all horizontal speed (forward and sideways) brakes
	-- hard, with no ramp. Turning still works.
	if input.hardStop then
		setAttr(root, "BrakeTime", 0)
		local speed = math.sqrt(vf * vf + vr * vr)
		local k = if speed > 1e-6 then math.max(speed - C.HardStopDecel * dt, 0) / speed else 0
		root.AssemblyLinearVelocity = (fwd * vf + right * vr) * k + Vector3.new(0, v.Y, 0)
		return
	end

	local topSpeed = if sprinting then C.SprintMaxSpeed else C.MaxSpeed
	local accel = if sprinting then C.ForwardAccel * C.SprintAccelScale else C.ForwardAccel

	-- Brake ramp: braking force eases in over BrakeRampTime instead of hitting at once.
	local braking = throttle < 0 and vf > 0
	local brakeTime = if braking then ((root:GetAttribute("BrakeTime") :: number?) or 0) + dt else 0
	setAttr(root, "BrakeTime", brakeTime)
	local brakeStrength = math.min(1, brakeTime / C.BrakeRampTime)

	if throttle > 0 then
		if vf > topSpeed then
			-- Faster than allowed (a sprint just ended): ease back down to the top speed.
			vf = math.max(topSpeed, vf - C.OverSpeedDecel * dt)
		elseif vf >= 0 then
			vf += accel * math.max(0, 1 - vf / topSpeed) * throttle * dt
		else
			vf = math.min(0, vf + C.BrakeDecel * throttle * dt) -- W while drifting backwards: brake
		end
	elseif throttle < 0 then
		if vf > 0 then
			vf = math.max(0, vf + C.BrakeDecel * brakeStrength * throttle * dt) -- S while moving forward: slow down
		else
			vf -= C.BackwardAccel * math.max(0, 1 + vf / C.BackwardMaxSpeed) * -throttle * dt
		end
	else
		local speed = math.max(0, math.abs(vf) - C.GlideDecel * dt)
		vf = if vf >= 0 then speed else -speed
	end

	-- Edge grip: sideways speed bleeds off, some of it carried into forward speed.
	-- Carving redirects speed but must never create it, so the result is capped at the
	-- horizontal speed going in. (Without the cap, turning or leaning on the boards
	-- accelerated skaters past 50 studs/s; found in the Milestone 0 spike.)
	local speedIn = math.sqrt(vf * vf + vr * vr)
	local newVr = vr * math.exp(-(if carving then C.CarveEdgeGrip else C.EdgeGrip) * dt)
	local carried = (math.abs(vr) - math.abs(newVr)) * C.CarveEfficiency
	vf += if vf >= 0 then carried else -carried
	local speedOut = math.sqrt(vf * vf + newVr * newVr)
	if speedOut > speedIn and speedOut > 0 then
		local k = speedIn / speedOut
		vf *= k
		newVr *= k
	end

	root.AssemblyLinearVelocity = fwd * vf + right * newVr + Vector3.new(0, v.Y, 0)
end

return SkaterSim
