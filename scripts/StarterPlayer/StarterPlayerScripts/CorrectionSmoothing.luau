--!strict
-- CorrectionSmoothing (client only): works out where to draw the things the simulation moves
-- (your view, sticks, pucks, skaters). It does two jobs.
--
-- 1. In-between drawing, above 60 fps. The simulation takes 60 steps a second, but the physics moves
-- parts in quarters of a step, so above 60 fps a frame can fall inside a step, after an uneven
-- number of quarters. time() says exactly how far the physics is. Each frame is drawn a few
-- milliseconds behind it, in between the last few poses, on one clock (drawTime) for everything,
-- so the view, sticks and pucks move evenly and stay lined up. At 60 fps and below, the newest
-- pose is drawn as is. Things the simulation only changes once a step (where you face) need
-- stepShare() to match the parts.
--
-- 2. Hides the visual snap when a correction moves something (docs/MULTIPLAYER_PLAN.md stage 3,
-- Q33).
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

-- update() returns where to draw it; the same without the correction offset; and, for a Blend that
-- moves along with it (StickVisuals), how a correction moved it (shift) and whether it jumped too
-- far to smooth (snap).
export type Smoother = {
	update: (self: Smoother, target: CFrame, linVel: Vector3, angVel: Vector3, dt: number) -> (CFrame, CFrame, CFrame?, boolean),
	reset: (self: Smoother) -> (),
}
export type Blend = {
	step: (self: Blend, target: CFrame, linVel: Vector3, shift: CFrame?, snap: boolean) -> CFrame,
	reset: (self: Blend) -> (),
}

local CorrectionSmoothing = {}

-- ===== In-between drawing: the clock =====
local STEP = 1 / 60
local ON_ABOVE, OFF_BELOW = 75, 66 -- fps
local SWITCH_TIME = 0.25 -- s to ease between the two ways of drawing
local MAX_LAG = 1.5 * STEP -- never drawn further behind than this
local SPARE = 0.001 -- s kept between the clock and the newest physics when they're closest
local high = false
local averageDt = STEP
local share = 0 -- 0 = draw the newest pose, 1 = fully in between
local drawAt = 0 -- runs with real time, a little behind the physics
local drawTime = 0 -- the simulation time this frame shows
local closest, closestLast, closestFor = math.huge, SPARE, 0 -- how close they got, each half second

RunService:BindToRenderStep("DrawClock", Enum.RenderPriority.First.Value, function(dt: number)
	local now = time()
	averageDt += (dt - averageDt) * (1 - math.exp(-dt / 0.5))
	if averageDt < 1 / ON_ABOVE then
		high = true
	elseif averageDt > 1 / OFF_BELOW then
		high = false
	end
	local toward = if high then 1 else 0
	share += math.clamp(toward - share, -dt / SWITCH_TIME, dt / SWITCH_TIME)
	-- Real time, plus a slow pull (2% or so) to be no further behind than it has to.
	local ahead = drawAt + dt + math.max(closestLast - SPARE, 0) * dt / 0.5
	closest = math.min(closest, now - ahead)
	closestFor += dt
	if closestFor >= 0.5 then
		closest, closestLast, closestFor = math.huge, closest, 0
	end
	drawAt = math.clamp(ahead, now - MAX_LAG, now)
	drawTime = now - share * (now - drawAt)
end)

-- How much of the current step the physics has done (above 0, up to 1).
function CorrectionSmoothing.stepShare(): number
	local steps = time() / STEP
	return steps - math.ceil(steps - 0.01) + 1
end

-- Remembers the last few poses of one thing and gives its pose at drawTime.
local KEEP = 12
function CorrectionSmoothing.newBlend(): Blend
	local times: { number } = {}
	local poses: { CFrame } = {}
	local lastVel = Vector3.zero
	local self = {} :: any

	function self.step(_: any, target: CFrame, linVel: Vector3, shift: CFrame?, snap: boolean): CFrame
		local now = time()
		local n = #times
		if n > 0 then
			if shift then
				for i, pose in poses do
					poses[i] = shift * pose -- so the correction's offset covers them too
				end
			end
			local most = math.max(linVel.Magnitude, lastVel.Magnitude) * (now - times[n]) * 1.5 + 1
			-- Put somewhere else (R, a faceoff), or moved by something other than the simulation:
			-- start over, so it isn't drawn flying there.
			if snap or now < times[n] or (target.Position - poses[n].Position).Magnitude > most or (now == times[n] and not shift and target ~= poses[n]) then
				table.clear(times)
				table.clear(poses)
				n = 0
			end
		end
		lastVel = linVel
		if n > 0 and times[n] == now then
			poses[n] = target
		else
			table.insert(times, now)
			table.insert(poses, target)
			n += 1
			if n > KEEP then
				table.remove(times, 1)
				table.remove(poses, 1)
				n -= 1
			end
		end
		if drawTime >= now then
			return target
		end
		for i = n, 2, -1 do
			if times[i - 1] <= drawTime then
				return poses[i - 1]:Lerp(poses[i], (drawTime - times[i - 1]) / (times[i] - times[i - 1]))
			end
		end
		return poses[1]
	end

	function self.reset(_: any)
		table.clear(times)
		table.clear(poses)
	end

	return self :: Blend
end

-- ===== Corrections =====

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
	local blend = CorrectionSmoothing.newBlend()

	local self = {} :: any

	function self.update(_: any, target: CFrame, linVel: Vector3, angVel: Vector3, dt: number): (CFrame, CFrame, CFrame?, boolean)
		local shift: CFrame?, snap = nil, false
		local now = time() -- simulation time, exactly how far the physics is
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
			local moved, turned = Vector3.zero, CFrame.identity
			if jump.Magnitude > C.Threshold then
				posOffset -= jump
				moved = jump
			end
			-- Rotation separately: a turn can be corrected without the position moving (your own
			-- heading, docs/MATCH_PLAN.md §24).
			local rotJump = target.Rotation:Inverse() * expectedRot
			local _, angle = rotJump:ToAxisAngle()
			if math.abs(angle) > C.RotThreshold then
				-- Keep the drawn rotation where it was going.
				rotOffset = rotJump * rotOffset
				turned = target.Rotation * expectedRot:Inverse()
			end
			if moved ~= Vector3.zero or turned ~= CFrame.identity then
				-- From the pose it was heading for to the corrected one, turning about its own center.
				shift = CFrame.new(lastTarget.Position + moved) * turned * CFrame.new(-lastTarget.Position)
			end
			if posOffset.Magnitude > maxOffset then
				posOffset, rotOffset = Vector3.zero, CFrame.identity -- too big to hide: draw it as is
				snap = true
			end
		end
		seen = rollbacks
		lastTarget, lastLin, lastAng, lastTime = target, linVel, angVel, now
		local pose = blend:step(target, linVel, shift, snap)
		return CFrame.new(pose.Position + posOffset) * (pose.Rotation * rotOffset), pose, shift, snap
	end

	function self.reset(_: any)
		lastTarget = nil
		blend:reset()
		posOffset, rotOffset = Vector3.zero, CFrame.identity
		seen = rollbacks
	end

	return self :: Smoother
end

return CorrectionSmoothing
