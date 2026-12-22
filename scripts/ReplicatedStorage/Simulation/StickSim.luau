--!strict
-- StickSim: turns the (sanitized) stick input into a blade target, one 60 Hz step.
--
-- The stick is its own physics assembly. It is never teleported; it is pulled toward the
-- target (by constraints or by setting its velocity, see Config.Stick.DriveMode), capped
-- by MaxSweepSpeed, so shot power comes from how fast the blade is actually moving at
-- contact. Contact with the puck is computed by StickPuckContact from the motion published
-- here (STICK_DESIGN.md §11); the blade against the boards, glass, ice and goals by
-- StickObstacles, before that motion is published (§14).
--
-- Aim mapping (Config.Stick.Reach, STICK_DESIGN.md §13):
--   aim.X in [-1, 1] -> angle around the skater (left arc .. right arc)
--   aim.Y in [0, LiftStart] -> reach (Reach.Min .. Reach.Max)
--   aim.Y above LiftStart -> the blade swings up around the hands, toe first, like raising
--                            a baseball bat (up to LiftPitchMax)
--   Around LiftStart the two blend over Reach.LiftBlend studs: the reach slows to a stop
--   while the lift fades in, with no corner.
-- The stick has one fixed length (Reach.StickLength). It reaches by moving the hands: they
-- sit up the stick from the heel toward a target point (the rest hands, leaned out to the
-- side when pulled in), within an arm's length of the shoulder (§13).
-- Blade yaw (see computeBladeYaw and BLADE_YAW below), modeled on Puck reference video:
--   the toe always points AWAY from the middle, so the shaft runs back toward the body.
--   Stick on the right: toe right, the face on that side faces forward (forehand for a
--   right shot). Stick on the left: toe left, the other face forward (backhand). Crossing
--   the middle, the blade rotates through toe-forward (the forehand/backhand flip).
--   At the sides the forward face angles inward; pulled back it is square.
-- Blade frame: X = long axis toward the toe, Y = up, Z = X cross Y. Forehand is -Z for a
-- right shot, +Z for a left shot. The heel (-X end) is the end nearest the middle.
--
-- The shaft is two physics parts (lower shaft + handle), not welded (docs/STICK_DESIGN.md
-- option B2 and §10). Each step they are placed at fixed spots on one line from the blade's
-- heel toward the hands, always in the blade's own plane, so blade and shaft are one rigid
-- stick of one length. When
-- extended, the toe follows the hands line (HandsLineBlend) so that line reaches the
-- hands. All pieces hit the puck (through StickPuckContact), never skaters.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local StickObstacles = require(script.Parent.StickObstacles)
local StickPuckContact = require(script.Parent.StickPuckContact)

local C = Config.Stick
local R = C.Reach
local BODY_HALF_HEIGHT = Config.Skater.BodySize.Y / 2

-- ===== Blade yaw tuning =====================================================
-- The stick is a point in reach space: lateral (aim.X, -1 left .. +1 right) and depth
-- (0 = pulled all the way back .. 1 = full reach, before lift). Yaw 0 = face square to
-- the look direction. Mirrored exactly left/right.
local BLADE_YAW = {
	-- Face angle at far left/right with the stick extended. Also a hard clamp: the face
	-- never turns further than this from forward. Positive = face turns INWARD (toward
	-- center) at the sides; negative = outward.
	SideMax = math.rad(30),
	-- |lateral| below this keeps the blade square (puck right in front of you). The side
	-- angle then eases in (smoothstep) from here to |lateral| = 1.
	SideDeadZone = 0.15,
	-- Forehand/backhand flip: across |lateral| < FlipWidth the blade rotates 180 deg
	-- through toe-forward. Smaller = snappier flip (0.05 ~ a snap), larger = slower.
	FlipWidth = 0.15,
	-- Pull-back straightening, by depth only: fully square at or below PullBackFull,
	-- no effect at or above PullBackStart, smooth in between.
	PullBackFull = 0.15,
	PullBackStart = 0.5,
}

local HEEL_LOCAL = Vector3.new(-C.BladeSize.X / 2, 0, 0)

local StickSim = {}

-- The scroll tilt's effect on the pose (STICK_DESIGN.md §12), from computeTilt.
export type TiltPose = {
	roll: number, -- the stick's roll around its shaft (radians); + tips the blade's +Z face down
	alpha: number, -- resulting lean of the blade's face around its long axis (same sign)
	swing: number, -- added to the toe yaw: the blade swings toward the closing face's side
	drop: number, -- 0..1: fraction of the hands' height above the heel the shaft's top end drops
	lie: number, -- the shaft's angle to the ice after the drop (readout only)
}

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Reach (0 = Reach.Min .. 1 = Reach.Max) and lift (0 .. 1) for aim.Y (STICK_DESIGN.md §13).
-- Without the blend, reach is a straight ramp to LiftStart and the lift a straight ramp
-- after it: a hard corner. With it, over aim.Y = LiftStart +- b both ramps are rounded off
-- with matching slopes (the reach eases to a stop, the lift eases in), so the blade never
-- stops dead. Outside that window both are exactly as before, and aim.Y = 1 is still full lift.
local function reachLift(u: number): (number, number)
	local start = R.LiftStart
	local k = 1 / start -- reach per unit of aim.Y
	local m = 1 / (1 - start) -- lift per unit of aim.Y
	-- Half the window, in aim.Y: LiftBlend studs of reach at the reach ramp's slope.
	local b = math.clamp(R.LiftBlend / (R.Max - R.Min) * start, 0, math.min(start, 1 - start))
	if b < 1e-6 then
		return math.min(u * k, 1), math.max((u - start) * m, 0)
	end
	local u0 = start - b
	if u <= u0 then
		return u * k, 0
	elseif u >= start + b then
		return 1, (u - start) * m
	end
	local s = u - u0
	return k * (u0 + s - s * s / (4 * b)), m * s * s / (4 * b)
end
StickSim.reachLift = reachLift

-- Blade target position in the skater's frame (X right, -Z forward), before lift: arc
-- angle from aim.X, reach from aim.Y, never closer than MinBladeForward in front.
local function bladeLocalXZ(aim: Vector2): (number, number)
	local theta = if aim.X < 0 then aim.X * C.ArcLeft else aim.X * C.ArcRight
	local reachT = reachLift(aim.Y)
	local reach = R.Min + (R.Max - R.Min) * reachT
	return math.sin(theta) * reach, math.min(-math.cos(theta) * reach, -R.MinBladeForward)
end

-- Where the hands hold the stick, in the skater's frame (X right, -Z forward): HandAnchor
-- (mirrored for a left shot), drifting sideways opposite the blade like the Puck reference
-- video. A pure function of the aim, so client and server always agree.
local function handsLocalXZ(aim: Vector2): (number, number)
	local bladeX = bladeLocalXZ(aim)
	local h = C.HandAnchor
	local baseX = if C.Handedness == "Left" then -h.X else h.X
	local swing = math.clamp(-C.HandSwing * bladeX, -C.HandSwingMax, C.HandSwingMax)
	return baseX + swing, h.Z
end

-- 1 = right shot, -1 = left shot: multiplies the skater-frame X of the hands and shoulder.
local SIDE = if C.Handedness == "Left" then -1 else 1

-- How close in the blade is: 1 at or below Reach.CloseFull, 0 at or above CloseStart.
local function closeness(reachT: number): number
	return 1 - smoothstep((reachT - R.CloseFull) / (R.CloseStart - R.CloseFull))
end

-- The point the stick aims at, in the skater's frame (Y from the body center), before the
-- scroll tilt's drop: the rest hands, leaned out toward the blade's HEEL side and back
-- toward the body when pulled in (§13.8, from the Puck recording of 2026-12-20): left on
-- the forehand of a right shot, right on its backhand, swinging across smoothly as the
-- blade flips through the middle. Also returns the closeness. Pure function of the aim.
local function handsTargetLocal(aim: Vector2): (Vector3, number)
	local hx, hz = handsLocalXZ(aim)
	local close = closeness((reachLift(aim.Y)))
	-- flip: +1 = toe to the right, -1 = toe to the left (smooth through the middle). The heel
	-- side is the opposite of the toe, for either handedness.
	local flip = StickSim.computeBladeYaw(aim).flip
	return Vector3.new(hx - flip * R.CloseLean * close, C.HandAnchor.Y, hz + R.CloseBack * close), close
end

-- Direction of the shaft from the heel toward `toward` (§10.4, §12, §13), and the normal of
-- the blade's upright plane. The line stays in the upright plane through the blade's long
-- axis (with the scroll tilt's swing taken back out, §12), so blade and shaft are one rigid
-- stick. `free` = 1 skips that (aim straight at `toward`): only used once the blade is
-- lifted, where `toward` is the hands it pivots around. It never leans out past the heel
-- toward the toe (it would cross over the blade).
local function shaftDirection(bladeCF: CFrame, heel: Vector3, toward: Vector3, swing: number, free: number): (Vector3, Vector3)
	local xAxis = bladeCF.XVector
	if swing ~= 0 then
		xAxis = CFrame.Angles(0, swing, 0):VectorToWorldSpace(xAxis)
	end
	local flat = xAxis:Cross(Vector3.yAxis)
	local normal = if flat.Magnitude > 1e-3 then flat.Unit else bladeCF.ZVector
	local v = toward - heel
	v -= normal * (v:Dot(normal) * (1 - free))
	local xh = Vector3.new(xAxis.X, 0, xAxis.Z)
	if xh.Magnitude > 1e-3 then
		xh = xh.Unit
		local along = v:Dot(xh)
		local limit = -R.NoCrossover * v.Magnitude
		if along > limit then
			v -= xh * (along - limit)
		end
	end
	if v.Magnitude < 1e-3 then
		-- No direction left (shouldn't happen in play): fall back to the default lie.
		return (-xAxis * math.cos(C.LieAngle) + bladeCF.YVector * math.sin(C.LieAngle)).Unit, normal
	end
	return v.Unit, normal
end

-- The shoulder arc inside the blade's upright plane (§13.8), so the arm limit never bends
-- the stick: the hands move to the point in that plane that is both D from the heel and
-- ArmLength from the shoulder, the one nearest where they were. If the arm can't reach
-- the plane's circle, the stick points as close to the shoulder as the plane allows.
local function clampToArmInPlane(heel: Vector3, D: number, shoulder: Vector3, hands: Vector3, normal: Vector3): Vector3
	local A = R.ArmLength
	if (hands - shoulder).Magnitude <= A then
		return hands
	end
	-- The arm's reach meets the plane in a circle around `center` with radius r.
	local off = (shoulder - heel):Dot(normal)
	local center = shoulder - normal * off
	local toCenter = center - heel
	local d = toCenter.Magnitude
	if d < 1e-6 then
		return hands
	end
	local u = toCenter / d
	local r2 = A * A - off * off
	if r2 <= 0 then
		return heel + u * D
	end
	local r = math.sqrt(r2)
	if d >= D + r or d <= math.abs(D - r) then
		return heel + u * D
	end
	-- Two in-plane circles (radius D around the heel, r around `center`) meet at two points.
	local a = (d * d + D * D - r * r) / (2 * d)
	local h = math.sqrt(math.max(D * D - a * a, 0))
	local w = normal:Cross(u)
	local base = heel + u * a
	local p1, p2 = base + w * h, base - w * h
	return if (p1 - hands).Magnitude <= (p2 - hands).Magnitude then p1 else p2
end

-- The hands for a blade pose: StickLength - ButtOverhang up the shaft from the heel, with
-- the shaft aimed at `toward` (shaftDirection), kept within the arm's reach in the blade's
-- plane (clampToArmInPlane). Once lifted (free = 1) `toward` is already the checked hands
-- the blade pivots around, so the arm isn't applied again.
local function handsFor(bladeCF: CFrame, heel: Vector3, toward: Vector3, swing: number, free: number, shoulder: Vector3?): Vector3
	local D = R.StickLength - C.ButtOverhang
	local dir, normal = shaftDirection(bladeCF, heel, toward, swing, free)
	local hands = heel + dir * D
	if shoulder and free < 1 then
		hands = clampToArmInPlane(heel, D, shoulder, hands, normal)
	end
	return hands
end

-- Shaft poses for a blade pose (STICK_DESIGN.md §13: fixed length). Both pieces lie at
-- fixed spots on one line from the heel through the hands: the lower shaft runs
-- ShaftLength up from the heel, the handle ends at the butt, StickLength from the heel.
-- `toward`, `free` and `shoulder` come from computePose (toward already includes the
-- scroll tilt's drop). The hands are found from THIS blade the same way computePose finds
-- them from the target, so on the target the two agree exactly, and a blade that lags its
-- target still gets a straight, fixed-length stick in its own plane. free defaults to 0,
-- and without a shoulder there is no arm limit.
-- Returns the two center CFrames (LookVector running from the heel toward the butt) and
-- the hands.
function StickSim.shaftTargets(bladeCF: CFrame, toward: Vector3, tilt: TiltPose?, free: number?, shoulder: Vector3?): (CFrame, CFrame, Vector3)
	local heel = bladeCF:PointToWorldSpace(HEEL_LOCAL)
	local hands = handsFor(bladeCF, heel, toward, if tilt then tilt.swing else 0, free or 0, shoulder)
	local dir = (hands - heel).Unit
	-- Roll: both pieces turn around their own long axis with the blade's scroll tilt (the
	-- wrist roll, §10.8), like a real stick turning in the hands. Their line doesn't move.
	local up = bladeCF.ZVector - dir * bladeCF.ZVector:Dot(dir)
	if up.Magnitude > 1e-3 then
		up = up.Unit
	else
		local flat = bladeCF.XVector:Cross(Vector3.yAxis)
		up = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.yAxis
	end
	local L = C.ShaftLength
	local shaftCF = CFrame.lookAt(heel + dir * (L / 2), heel + dir * L, up)
	local gripCenter = heel + dir * (R.StickLength - C.GripLength / 2)
	local gripCF = CFrame.lookAt(gripCenter, gripCenter + dir, up)
	return shaftCF, gripCF, hands
end

StickSim.BLADE_YAW = BLADE_YAW

export type BladeYaw = {
	toeYaw: number, -- radians from forward, + = toe to the player's right
	faceYaw: number, -- forward face's angle from forward, + = turned right
	flip: number, -- -1 = toe left (left-side face forward) .. +1 = toe right
	lateral: number,
	depth: number,
	sideWeight: number, -- 0..1, how far into the side angle
	pullBack: number, -- 0..1, how much pull-back straightening applies
	modelToeYaw: number, -- the approved yaw model alone (§2), before the hands-line blend
	lineYaw: number, -- direction from the hands to the blade target (§10.3)
}

-- Blade yaw for an aim point. Pure function of (lateral, depth); mirrored left/right.
function StickSim.computeBladeYaw(aim: Vector2): BladeYaw
	local lateral = aim.X
	-- The yaw shape keeps reading the plain aim depth (not the blended reach) so it is
	-- unchanged by §13; it saturates at 0.5, long before the blend.
	local depth = math.min(aim.Y / R.LiftStart, 1)
	local Y = BLADE_YAW
	local sideWeight = smoothstep((math.abs(lateral) - Y.SideDeadZone) / (1 - Y.SideDeadZone))
	local pullBack = 1 - smoothstep((depth - Y.PullBackFull) / (Y.PullBackStart - Y.PullBackFull))
	-- Inward: stick on the right -> forward face turns left (negative), mirrored on the left.
	local limit = math.abs(Y.SideMax)
	local faceYaw = math.clamp(-math.sign(lateral) * Y.SideMax * sideWeight * (1 - pullBack), -limit, limit)
	-- Smooth sign of lateral: the forehand/backhand flip.
	local flip = 2 * smoothstep((lateral + Y.FlipWidth) / (2 * Y.FlipWidth)) - 1
	-- Toe is perpendicular to the forward face, pointing to the stick's side.
	local modelToeYaw = flip * (math.pi / 2 - math.abs(faceYaw))
	-- Hands-line blend (STICK_DESIGN.md §10.3): extended, the toe turns toward the line from
	-- the hands to the blade, so the shaft (in line with the blade) runs back to the hands.
	-- Pulled back it fades out, keeping the square blade.
	local bx, bz = bladeLocalXZ(aim)
	local hx, hz = handsLocalXZ(aim)
	local lineYaw = math.atan2(bx - hx, -(bz - hz))
	local diff = (lineYaw - modelToeYaw + math.pi) % (2 * math.pi) - math.pi
	local lineWeight = C.HandsLineBlend * (1 - pullBack)
	local toeYaw = modelToeYaw + lineWeight * diff
	-- Forward face from the actual toe: forehand (toe right) faces toe - 90, backhand toe + 90.
	faceYaw = toeYaw - (if toeYaw >= 0 then math.pi / 2 else -math.pi / 2)
	return {
		toeYaw = toeYaw,
		faceYaw = faceYaw,
		flip = flip,
		lateral = lateral,
		depth = depth,
		sideWeight = sideWeight,
		pullBack = pullBack,
		modelToeYaw = modelToeYaw,
		lineYaw = lineYaw,
	}
end

-- Scroll tilt (STICK_DESIGN.md §12): the scroll rolls the whole stick around its shaft, like
-- Puck's rigid stick, instead of rolling the blade around its own long axis. Because the
-- blade is angled to the shaft, one roll does three things: the face leans (alpha), the
-- blade swings sideways off the shaft's line (swing), and the shaft lies lower so the
-- blade's bottom edge stays flat on the ice (drop). The steeper the shaft, the more of the
-- roll goes into swing and the less into lean. Pure function of the input; all zero at 0.
function StickSim.computeTilt(aim: Vector2, bladeSteps: number): TiltPose
	-- Sign as before (§10.8): bladeSteps > 0 (scroll up) closes the forehand's -Z face.
	local roll = -bladeSteps * C.BladeAngleStep
	-- The untilted shaft's lie: from the heel up to the point the stick aims at (§13), in the
	-- skater's frame.
	local blade = StickSim.computeBladeYaw(aim)
	local bx, bz = bladeLocalXZ(aim)
	local target = handsTargetLocal(aim)
	local halfLen = C.BladeSize.X / 2
	local heelX = bx - math.sin(blade.toeYaw) * halfLen
	local heelZ = bz + math.cos(blade.toeYaw) * halfLen
	local rise = BODY_HALF_HEIGHT + target.Y - (C.BladeSize.Y / 2 + C.IceClearance)
	local lie0 = math.atan2(rise, math.sqrt((target.X - heelX) ^ 2 + (target.Z - heelZ) ^ 2))
	-- Rigid roll by phi about a shaft at lie0, then lower the shaft until the blade is level.
	local phi = math.abs(roll)
	local sign = math.sign(roll)
	local lie = math.atan(math.tan(lie0) * math.cos(phi))
	local lean = math.asin(math.sin(phi) * math.cos(lie))
	local swing = math.atan2(
		math.sin(lie0) * math.sin(phi),
		math.cos(lie0) * math.cos(lie) + math.sin(lie0) * math.cos(phi) * math.sin(lie)
	)
	local drop = C.TiltShaftDrop * (1 - math.cos(phi))
	return {
		roll = roll,
		alpha = sign * lean,
		swing = sign * swing * C.TiltSwingScale,
		drop = drop,
		lie = math.atan(math.tan(lie0) * (1 - drop)),
	}
end

-- The whole stick pose for an input (STICK_DESIGN.md §13). Pure function of the input and
-- the root, so client and server always agree. Exposed for tests and debug tools.
export type StickPose = {
	blade: CFrame, -- blade target (lifted)
	hands: Vector3, -- the hands on the stick, StickLength - ButtOverhang up from the heel (lift pivot)
	toward: Vector3, -- what the shaft aims at (pass to shaftTargets): the leaned target on the ice, the hands once lifted
	free: number, -- pass to shaftTargets: 0 on the ice (shaft in the blade's plane), 1 once lifted (aim straight at the hands)
	tilt: TiltPose,
	reach: number, -- 0..1 (Reach.Min .. Max), blended
	lift: number, -- 0..1, blended
	close: number, -- 0..1: how much of the close-in lean applies
	restHands: Vector3, -- the rest hands point (readout only)
	shoulder: Vector3, -- the shoulder (readout only)
}

function StickSim.computePose(rootPosition: Vector3, heading: number, aim: Vector2, bladeSteps: number): StickPose
	local reachT, liftT = reachLift(aim.Y)

	local blade = StickSim.computeBladeYaw(aim)

	-- Face tilt (scroll) is a wrist roll (STICK_DESIGN.md §10.8) that stays with the stick as
	-- it swings between forehand and backhand, like real hockey. With this frame, +X rotation
	-- tips the +Z face down. Forehand (toe right): -Z faces forward, so bladeSteps > 0 (scroll
	-- up) closes it; on the backhand the blade has turned around, +Z faces forward, and the
	-- same roll opens it. Scroll down is the reverse: forehand open, backhand closed. The roll
	-- is about the shaft (§12), so it also swings the toe toward the closing face's side.
	local tilt = StickSim.computeTilt(aim, bladeSteps)
	local alpha = tilt.alpha
	local toeYaw = blade.toeYaw + tilt.swing

	-- Keep the lowest edge of the (possibly tilted) blade just above the ice.
	local halfExtent = 0.5 * (C.BladeSize.Y * math.cos(alpha) + C.BladeSize.Z * math.abs(math.sin(alpha)))
	local iceY = rootPosition.Y - BODY_HALF_HEIGHT
	local y = iceY + halfExtent + C.IceClearance

	local yaw = CFrame.Angles(0, heading, 0)
	local localX, localZ = bladeLocalXZ(aim)
	local flat = rootPosition + yaw:VectorToWorldSpace(Vector3.new(localX, 0, localZ))
	local position = Vector3.new(flat.X, y, flat.Z)

	local toe = yaw:VectorToWorldSpace(Vector3.new(math.sin(toeYaw), 0, -math.cos(toeYaw)))
	local flatPose = CFrame.fromMatrix(position, toe, Vector3.yAxis)
	local target = flatPose * CFrame.Angles(alpha, 0, 0)

	-- Hands (§13): the stick aims from the heel at the target point (dropped by the scroll
	-- tilt, §12), and the hands sit StickLength - ButtOverhang up it, within the arm's reach.
	local heel = target:PointToWorldSpace(HEEL_LOCAL)
	local targetLocal, close = handsTargetLocal(aim)
	local toward = rootPosition + yaw:VectorToWorldSpace(targetLocal)
	if tilt.drop ~= 0 then
		toward -= Vector3.new(0, tilt.drop * (toward.Y - heel.Y), 0)
	end
	local free = 0 -- one rigid stick: the shaft stays in the blade's plane (§13.8)
	local s = R.Shoulder
	local shoulder = rootPosition + yaw:VectorToWorldSpace(Vector3.new(SIDE * s.X, s.Y, s.Z))
	local hands = handsFor(target, heel, toward, tilt.swing, free, shoulder)

	-- Lift: swing the blade up around the hands, like raising a baseball bat. The axis is
	-- horizontal and perpendicular to the hands-to-blade line, so the blade rises along
	-- that line and its toe tips up with it. The stick stays rigid: from here on the shaft
	-- aims straight at the hands (free = 1: no re-projection into the lifted blade's plane,
	-- which would pull it off the hands it pivots around). The lift only starts past
	-- CloseStart, where the line to the hands is already in the blade's plane, so the
	-- switch causes no jump.
	-- Raising (§13.9, like Puck in reference_images/stick_raised.mp4): while it swings, the
	-- whole stick also moves with the hands, which travel from their on-ice spot up and
	-- back toward the top hand's shoulder (rest hands + LiftHandsOffset) as the lift grows.
	-- So the top of the stick comes up close to you and the blade rises high in front.
	local rx, rz = handsLocalXZ(aim)
	local restHands = rootPosition + yaw:VectorToWorldSpace(Vector3.new(rx, C.HandAnchor.Y, rz))
	if liftT > 0 then
		local o = C.LiftHandsOffset
		local raised = restHands + yaw:VectorToWorldSpace(Vector3.new(SIDE * o.X, o.Y, o.Z))
		local pivot = hands:Lerp(raised, liftT)
		local out = Vector3.new(position.X - hands.X, 0, position.Z - hands.Z)
		local pitch = if out.Magnitude > 1e-3
			then CFrame.fromAxisAngle(out.Unit:Cross(Vector3.yAxis), liftT * C.LiftPitchMax)
			else CFrame.identity
		-- Rotate about the on-ice hands, then carry the stick so they land on the pivot.
		target = CFrame.new(pivot) * pitch * CFrame.new(-hands) * target
		hands = pivot
		toward = hands
		free = 1
	end

	return {
		blade = target,
		hands = hands,
		toward = toward,
		free = free,
		tilt = tilt,
		reach = reachT,
		lift = liftT,
		close = close,
		restHands = restHands,
		shoulder = shoulder,
	}
end

-- The blade target alone (tests and debug tools).
function StickSim.computeTarget(rootPosition: Vector3, heading: number, aim: Vector2, bladeSteps: number): CFrame
	return StickSim.computePose(rootPosition, heading, aim, bladeSteps).blade
end

-- The hands on the stick in world space (§13).
function StickSim.handAnchor(rootPosition: Vector3, heading: number, aim: Vector2, bladeSteps: number?): Vector3
	return StickSim.computePose(rootPosition, heading, aim, bladeSteps or 0).hands
end

local function clampMagnitude(v: Vector3, max: number): Vector3
	local m = v.Magnitude
	return if m > max then v * (max / m) else v
end

-- Velocity drive: a P-controller on position and orientation, written straight into the
-- assembly's velocities. No constraint solver state, so client and server stay in step.
local function driveByVelocity(blade: BasePart, target: CFrame, dt: number): (Vector3, Vector3)
	-- Orientation error as a world-space rotation vector.
	local axis, angle = (target.Rotation * blade.CFrame.Rotation:Inverse()):ToAxisAngle()
	if angle > math.pi then
		angle -= 2 * math.pi
	end
	local omega = clampMagnitude(axis * (angle * C.RotationGain), C.MaxAngularSpeed)

	-- We want the BLADE CENTER to move at bladeVel; the assembly velocity is defined at the
	-- center of mass, so subtract the rotational contribution (zero for a lone blade).
	local bladeVel = clampMagnitude((target.Position - blade.Position) * C.PositionGain, C.MaxSweepSpeed)
	local com = blade.AssemblyCenterOfMass
	local comVel = bladeVel - omega:Cross(blade.Position - com)
	-- Cancel the gravity the step is about to add, so the stick doesn't sag.
	comVel += Vector3.new(0, Config.World.Gravity * dt, 0)

	blade.AssemblyLinearVelocity = comVel
	blade.AssemblyAngularVelocity = omega
	return bladeVel, omega
end

-- Where the blade will be at the end of this step, given the velocities just written
-- (gravity is cancelled, so it moves exactly at bladeVel / omega).
local function predictBlade(blade: BasePart, bladeVel: Vector3, omega: Vector3, dt: number): CFrame
	local rot = blade.CFrame.Rotation
	local w = omega.Magnitude
	if w > 1e-6 then
		rot = CFrame.fromAxisAngle(omega / w, w * dt) * rot
	end
	return CFrame.new(blade.Position + bladeVel * dt) * rot
end

-- Shaft drive: deadbeat (closes the whole error in one step), so the shaft stays attached
-- to the blade instead of trailing it. Same velocity-writing approach as the blade.
local function driveShaft(shaft: BasePart, target: CFrame, dt: number): (Vector3, Vector3)
	local axis, angle = (target.Rotation * shaft.CFrame.Rotation:Inverse()):ToAxisAngle()
	if angle > math.pi then
		angle -= 2 * math.pi
	end
	local omega = clampMagnitude(axis * (angle / dt), C.ShaftMaxAngularSpeed)
	local vel = clampMagnitude((target.Position - shaft.Position) / dt, C.ShaftMaxSpeed)
	local comVel = vel - omega:Cross(shaft.Position - shaft.AssemblyCenterOfMass)
	comVel += Vector3.new(0, Config.World.Gravity * dt, 0)
	shaft.AssemblyLinearVelocity = comVel
	shaft.AssemblyAngularVelocity = omega
	return vel, omega
end

-- Each piece's motion for this step, read by StickPuckContact (STICK_DESIGN.md §11). The
-- tables are created once per skater and refreshed every step.
local function contactPieces(rec: any): { any }
	local pieces = rec.pieces
	if not pieces then
		-- isBlade: the footprint follows the puck's height, and FaceGrip applies.
		local function piece(longAxis: string, halfLen: number, halfUp: number, halfThick: number, isBlade: boolean)
			return {
				cf = CFrame.identity,
				vel = Vector3.zero,
				omega = Vector3.zero,
				longAxis = longAxis,
				halfLen = halfLen,
				halfUp = halfUp,
				halfThick = halfThick,
				followHeight = isBlade,
				grip = isBlade,
			}
		end
		pieces = {
			piece("X", C.BladeSize.X / 2, C.BladeSize.Y / 2, C.BladeSize.Z / 2, true),
			piece("Z", C.ShaftLength / 2, C.ShaftThickness / 2, C.ShaftThickness / 2, false),
			piece("Z", C.GripLength / 2, C.GripThickness / 2, C.GripThickness / 2, false),
		}
		rec.pieces = pieces
	end
	return pieces
end

local function setPiece(piece: any, part: BasePart, vel: Vector3, omega: Vector3)
	piece.cf = part.CFrame
	piece.vel = vel
	piece.omega = omega
end

-- One step is split in two so sticks can meet (STICK_DESIGN.md §14.15):
--   plan: where the blade goes this step (target, boards, goals, a pinned puck), kept in
--         rec.plan. Written fresh every step and only read within it, so nothing carries
--         over between steps (rollback-safe).
--   StickStick.resolve may then move the planned stick (another stick in the way).
--   finish: write the real velocities, place the shaft, publish the pieces to the puck.
function StickSim.plan(rec: any, input: any, dt: number)
	local root: BasePart = rec.root
	local heading = (root:GetAttribute("Heading") :: number?) or 0
	local pose = StickSim.computePose(root.Position, heading, input.aim, input.bladeSteps)
	local target = pose.blade
	local pieces = contactPieces(rec)
	local plan = rec.plan
	if not plan then
		plan = {}
		rec.plan = plan
	end
	plan.pose = pose
	plan.bladeSteps = input.bladeSteps
	plan.pushed = false
	plan.letGo = false
	if C.DriveMode == "Velocity" then
		local blade: BasePart = rec.blade
		local bladeVel, omega = driveByVelocity(blade, target, dt)
		local bladeNext = predictBlade(blade, bladeVel, omega, dt)
		-- Boards, glass, ice and goals (STICK_DESIGN.md §14): if the move runs into one, end
		-- where it stops instead, and move the blade there. The velocity the puck contact
		-- sees is then the real one (a blade held against the boards pushes with speed 0).
		-- A blade caught in a net is let through it, and can't touch the puck meanwhile
		-- (§14.20; Simulation leaves its pieces out of the puck contact).
		local fixed, letGo = StickObstacles.resolveOrLetGo(blade.CFrame, bladeNext, target.Position, root.Position)
		plan.letGo = letGo
		if not letGo then
			-- A puck pinned on the boards stops the blade too (§14.4).
			local onPuck = StickPuckContact.holdOffPinned(pieces[1], blade.CFrame, fixed or bladeNext)
			if onPuck then
				fixed = onPuck
			end
			-- A blade coming down on top of a loose puck rests on it (§14.17).
			local onTop = StickPuckContact.restOnPuck(pieces[1], blade.CFrame, fixed or bladeNext)
			if onTop then
				fixed = onTop
			end
		end
		if fixed then
			bladeNext = fixed
			bladeVel = (fixed.Position - blade.Position) / dt
		end
		plan.velocity = true
		plan.bladeNext, plan.bladeVel, plan.omega = bladeNext, bladeVel, omega
	else
		rec.drive.Position = target.Position
		rec.aimAlign.CFrame = target.Rotation
		plan.velocity = false
		plan.bladeNext = rec.blade.CFrame
	end
	-- Shaft: from where the blade will be at the end of this step toward where the hands
	-- will be (the body moves during the step too), so it doesn't trail during sweeps.
	-- One rigid stick (§13.10): the shaft follows the blade's actual, smoothly driven motion.
	-- Its aim point keeps the place it has relative to the target blade, carried onto where
	-- the blade will be, so a fast mouse move can't throw the top of the stick ahead of the
	-- blade (it used to aim at the target hands directly and lurched).
	plan.towardNext = plan.bladeNext:PointToWorldSpace(target:PointToObjectSpace(pose.toward))
	plan.shoulder = pose.shoulder + root.AssemblyLinearVelocity * dt
end

-- The planned stick's shaft line at the end of the step: heel, unit direction to the butt,
-- and the hands (StickStick tests and moves the stick with these).
function StickSim.planLine(rec: any): (Vector3, Vector3, Vector3)
	local plan = rec.plan
	local shaftCF, _, hands =
		StickSim.shaftTargets(plan.bladeNext, plan.towardNext, plan.pose.tilt, plan.pose.free, plan.shoulder)
	local dir = shaftCF.LookVector
	return shaftCF.Position - dir * (C.ShaftLength / 2), dir, hands
end

-- Moves the planned stick rigidly by the world transform m (StickStick: another stick
-- pushed it).
function StickSim.movePlan(rec: any, m: CFrame)
	local plan = rec.plan
	plan.bladeNext = m * plan.bladeNext
	plan.towardNext = m * plan.towardNext
	plan.pushed = true
end

function StickSim.finish(rec: any, dt: number)
	local plan = rec.plan
	local pose = plan.pose
	local pieces = rec.pieces
	if plan.velocity then
		local blade: BasePart = rec.blade
		local bladeVel, omega = plan.bladeVel, plan.omega
		if plan.pushed then
			-- Pushed by another stick: keep it out of the boards and ice, then move at
			-- exactly the speed (and turn) that lands it there.
			local fixed = StickObstacles.resolve(blade.CFrame, plan.bladeNext, plan.letGo)
			if not plan.letGo then
				fixed = StickPuckContact.restOnPuck(pieces[1], blade.CFrame, fixed or plan.bladeNext) or fixed
			end
			if fixed then
				plan.towardNext += fixed.Position - plan.bladeNext.Position
				plan.bladeNext = fixed
			end
			bladeVel = (plan.bladeNext.Position - blade.Position) / dt
			local axis, angle = (plan.bladeNext.Rotation * blade.CFrame.Rotation:Inverse()):ToAxisAngle()
			if angle > math.pi then
				angle -= 2 * math.pi
			end
			omega = axis * (angle / dt)
		end
		-- The assembly velocity is at the center of mass; cancel the gravity the step adds.
		local comVel = bladeVel - omega:Cross(blade.Position - blade.AssemblyCenterOfMass)
		blade.AssemblyLinearVelocity = comVel + Vector3.new(0, Config.World.Gravity * dt, 0)
		blade.AssemblyAngularVelocity = omega
		setPiece(pieces[1], blade, bladeVel, omega)
	else
		setPiece(pieces[1], rec.blade, rec.blade.AssemblyLinearVelocity, rec.blade.AssemblyAngularVelocity)
	end
	local shaftCF, gripCF = StickSim.shaftTargets(plan.bladeNext, plan.towardNext, pose.tilt, pose.free, plan.shoulder)
	setPiece(pieces[2], rec.shaft, driveShaft(rec.shaft, shaftCF, dt))
	setPiece(pieces[3], rec.handle, driveShaft(rec.handle, gripCF, dt))
	-- Published for rendering (viewmodel, HUD). Only written on change.
	local root: BasePart = rec.root
	if root:GetAttribute("BladeSteps") ~= plan.bladeSteps then
		root:SetAttribute("BladeSteps", plan.bladeSteps)
	end
end

-- Both halves at once, for a stick that meets no other (tests and tools).
function StickSim.step(rec: any, input: any, dt: number)
	StickSim.plan(rec, input, dt)
	StickSim.finish(rec, dt)
end

return StickSim
