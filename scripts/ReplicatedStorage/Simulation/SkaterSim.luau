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
--   * Sprint (Shift with W, or with S backwards): more thrust and a higher top speed, drains
--     stamina.
--   * Stamina: one bar (attribute "Stamina", 0..1) that refills after a short pause.
--   * Hard stop (C): strong braking of all horizontal speed, no ramp.
--   * Carve (Ctrl): faster turning and more edge grip; the camera crouches (attribute "Carving").
-- Stage 2 adds the jump (Space): a small hop that costs stamina. In the air there's no
-- thrust or edge grip and A/D turn faster (attributes "Airborne", "JumpHeld").
-- Custom state lives in attributes on the root, which the simulation predicts and rolls back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local C = Config.Skater
local HALF_HEIGHT = C.BodySize.Y / 2
-- Take-off speed for a JumpHeight hop under the world's gravity.
local JUMP_SPEED = math.sqrt(2 * Config.World.Gravity * C.JumpHeight)

local SkaterSim = {}

-- Write an attribute only when it changes (each write replicates).
local function setAttr(inst: Instance, name: string, value: any)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

function SkaterSim.step(rec: any, input: any, dt: number)
	local root: BasePart = rec.root
	local v = root.AssemblyLinearVelocity
	-- On the ice, or in the air after a jump. The body rests on the ice through Roblox's own
	-- collision (a hair below its nominal height), so "on the ice" has a tolerance.
	local grounded = root.Position.Y - HALF_HEIGHT <= Config.Rink.IceY + C.GroundTolerance
		and v.Y <= C.GroundMaxRiseSpeed
	setAttr(root, "Airborne", not grounded)
	local carving = input.carve and grounded
	setAttr(root, "Carving", carving)

	-- Heading (yaw). A/D turn; D = turn right = negative yaw in Roblox.
	-- The yaw rate ramps toward the target instead of jumping, so turns ease in and out.
	-- In the air the skates don't bite, so the body turns faster (a hop-turn).
	local heading = (root:GetAttribute("Heading") :: number?) or 0
	local turnVel = (root:GetAttribute("TurnVel") :: number?) or 0
	local turnRate = if not grounded then C.AirTurnRate elseif carving then C.CarveTurnRate else C.TurnRate
	local targetTurn = -input.move.X * turnRate
	local maxChange = (if grounded then C.TurnAccel else C.AirTurnAccel) * dt
	turnVel += math.clamp(targetTurn - turnVel, -maxChange, maxChange)
	heading += turnVel * dt
	root:SetAttribute("Heading", heading)
	setAttr(root, "TurnVel", turnVel)
	rec.upright.CFrame = CFrame.Angles(0, heading, 0)
	-- Drive the yaw spin directly too (as with the velocity below), so the Upright constraint
	-- only has to keep the body level. Left to the constraint alone, fast air turns gave
	-- spin-speed corrections in 2-3 of 8 hop-turns (Milestone 2 stage 2).
	local w = root.AssemblyAngularVelocity
	root.AssemblyAngularVelocity = Vector3.new(w.X, turnVel, w.Z)

	local fwd = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
	local right = Vector3.new(math.cos(heading), 0, -math.sin(heading))

	local vf = v:Dot(fwd)
	local vr = v:Dot(right)
	local throttle = input.move.Y

	-- Stamina: sprinting drains it; it refills StaminaRegenDelay after the last use.
	local stamina = (root:GetAttribute("Stamina") :: number?) or 1
	local idle = (root:GetAttribute("StaminaIdle") :: number?) or C.StaminaRegenDelay
	-- Sprint skating forwards (W) or backwards (S), but not while S is braking a forward glide.
	local skatingAhead = (throttle > 0 and vf >= 0) or (throttle < 0 and vf <= 0)
	local sprinting = input.sprint and grounded and skatingAhead and stamina > 0 and not input.hardStop
	if sprinting then
		stamina = math.max(0, stamina - dt / C.SprintDuration)
		idle = 0
	else
		idle += dt
		if idle >= C.StaminaRegenDelay then
			stamina = math.min(1, stamina + dt / C.StaminaRegenTime)
		end
	end

	-- Jump: on the press (holding Space doesn't repeat), from the ice, with enough stamina.
	local vy = v.Y
	local jumpPressed = input.jump and not root:GetAttribute("JumpHeld")
	setAttr(root, "JumpHeld", input.jump)
	if jumpPressed and grounded and stamina >= C.JumpStaminaCost then
		vy = JUMP_SPEED
		stamina -= C.JumpStaminaCost
		idle = 0
		grounded = false
	end
	setAttr(root, "Stamina", stamina)
	setAttr(root, "StaminaIdle", math.min(idle, C.StaminaRegenDelay))
	setAttr(root, "Sprinting", sprinting)

	-- In the air the skates aren't on the ice: no thrust, braking or edge grip. The skater
	-- keeps sliding the way it was going while it turns; gravity is the engine's. On
	-- landing, edge grip swings the speed toward the new heading.
	if not grounded then
		setAttr(root, "BrakeTime", 0)
		root.AssemblyLinearVelocity = Vector3.new(v.X, vy, v.Z)
		return
	end

	-- Hard stop: skates turned across, all horizontal speed (forward and sideways) brakes
	-- hard, easing in over HardStopRampTime. Turning still works.
	if input.hardStop then
		local held = ((root:GetAttribute("BrakeTime") :: number?) or 0) + dt
		setAttr(root, "BrakeTime", held)
		local decel = C.HardStopDecel * math.min(1, held / C.HardStopRampTime)
		local speed = math.sqrt(vf * vf + vr * vr)
		local k = if speed > 1e-6 then math.max(speed - decel * dt, 0) / speed else 0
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
			local backTop = if sprinting then C.BackwardSprintMaxSpeed else C.BackwardMaxSpeed
			local backAccel = if sprinting then C.BackwardAccel * C.SprintAccelScale else C.BackwardAccel
			if -vf > backTop then
				-- Faster than allowed (a backward sprint just ended): ease back down.
				vf = math.min(-backTop, vf + C.OverSpeedDecel * dt)
			else
				vf -= backAccel * math.max(0, 1 + vf / backTop) * -throttle * dt
			end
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
	-- It goes the way the skater is moving; from a standstill, the way they're pushing. (It
	-- used to go forward whenever forward speed was 0, so after a turn S braked to 0, got
	-- pushed forward again, and backwards only started once the slide had died out, up to
	-- ~1 s later; 2026-11-29 playtest.)
	local backwards = vf < 0 or (vf == 0 and throttle < 0)
	vf += if backwards then -carried else carried
	local speedOut = math.sqrt(vf * vf + newVr * newVr)
	if speedOut > speedIn and speedOut > 0 then
		local k = speedIn / speedOut
		vf *= k
		newVr *= k
	end

	root.AssemblyLinearVelocity = fwd * vf + right * newVr + Vector3.new(0, v.Y, 0)
end

return SkaterSim
