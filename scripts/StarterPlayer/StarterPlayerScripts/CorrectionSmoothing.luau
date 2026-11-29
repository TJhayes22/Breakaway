--!strict
-- CorrectionSmoothing (client only): hides the visual snap when a correction moves something
-- we draw (docs/MULTIPLAYER_PLAN.md stage 3, Q33).
--
-- Only acts when the engine actually rolled back (RunService.Rollback). On such a frame, each
-- smoother compares where the object would be without the correction (its last drawn state
-- moved on by its velocity over the elapsed simulation time) with where the corrected
-- simulation puts it now. The difference becomes an offset added to the drawn object and
-- eased to zero (Config.Smoothing.Time for ~95%). Normal motion (stick swings, bounces) is
-- never touched, because without a rollback there is nothing to smooth.
-- Collisions always use the real (simulated) parts; this only changes what is drawn.
-- A correction bigger than `maxOffset` (a reset, a faceoff teleport) is drawn as is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)

local C = Config.Smoothing
local rollbacks = 0
RunService.Rollback:Connect(function()
	rollbacks += 1
end)

export type Smoother = {
	update: (self: Smoother, target: CFrame, linVel: Vector3, angVel: Vector3, dt: number) -> CFrame,
	reset: (self: Smoother) -> (),
}

local CorrectionSmoothing = {}

-- Studio-only test switch: workspace attribute DevSmoothingOff = true disables smoothing.
local function disabled(): boolean
	return not C.Enabled or (RunService:IsStudio() and workspace:GetAttribute("DevSmoothingOff") == true)
end

function CorrectionSmoothing.new(maxOffset: number): Smoother
	local lastTarget: CFrame? = nil
	local lastLin, lastAng = Vector3.zero, Vector3.zero
	local lastTime = 0
	local seen = rollbacks
	local posOffset = Vector3.zero -- world-space position offset
	local rotOffset = CFrame.identity -- rotation offset, applied in the target's frame

	local self = {} :: any

	function self.update(_: any, target: CFrame, linVel: Vector3, angVel: Vector3, dt: number): CFrame
		local now = time() -- simulation time (fixed step, synchronized under server authority)
		-- Ease the existing offset away first (~95% gone after C.Time), so a new correction
		-- below is drawn fully continuous in its own frame and starts easing next frame.
		local keep = math.exp(-3 * dt / C.Time)
		posOffset *= keep
		rotOffset = CFrame.identity:Lerp(rotOffset, keep)
		if posOffset.Magnitude < 1e-4 then
			posOffset = Vector3.zero
		end
		if disabled() then
			posOffset, rotOffset = Vector3.zero, CFrame.identity
		elseif lastTarget and seen ~= rollbacks then
			-- A rollback happened since the last frame: measure this object's jump.
			local elapsed = math.max(now - lastTime, 0)
			local expectedPos = lastTarget.Position + lastLin * elapsed
			local w = lastAng.Magnitude
			local expectedRot = if w > 1e-6
				then CFrame.fromAxisAngle(lastAng / w, w * elapsed) * lastTarget.Rotation
				else lastTarget.Rotation
			local jump = target.Position - expectedPos
			if jump.Magnitude > C.Threshold then
				posOffset -= jump
			end
			-- Rotation separately: a turn can be corrected without the position moving (your own
			-- heading, docs/MATCH_PLAN.md §24).
			local rotJump = target.Rotation:Inverse() * expectedRot
			local _, angle = rotJump:ToAxisAngle()
			if math.abs(angle) > C.RotThreshold then
				-- Keep the drawn rotation where it was going.
				rotOffset = rotJump * rotOffset
			end
			if posOffset.Magnitude > maxOffset then
				posOffset, rotOffset = Vector3.zero, CFrame.identity -- too big to hide: draw it as is
			end
		end
		seen = rollbacks
		lastTarget, lastLin, lastAng, lastTime = target, linVel, angVel, now
		return CFrame.new(target.Position + posOffset) * (target.Rotation * rotOffset)
	end

	function self.reset(_: any)
		lastTarget = nil
		posOffset, rotOffset = Vector3.zero, CFrame.identity
		seen = rollbacks
	end

	return self :: Smoother
end

return CorrectionSmoothing
