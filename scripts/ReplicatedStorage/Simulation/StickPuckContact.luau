--!strict
-- StickPuckContact: our own stick-vs-puck contact, one 60 Hz step (docs/STICK_DESIGN.md §11).
--
-- Roblox does not collide the puck with sticks (collision groups Puck x Sticks/Shafts are
-- off). Instead, each step this module finds where the stick pieces touch the puck along
-- their whole path during the step, and sets the puck's new velocity. Client and server
-- run the same math on the same state, so they agree, and a fast blade can't step over
-- the puck.
--
-- Model (seen from above):
--   * Each stick piece is a straight line with a thickness; the puck is a circle.
--   * A piece only counts where it overlaps the puck's height.
--   * The step is split into SubSteps; in each, the puck's path relative to the piece is
--     tested against the piece (a moving point against a capsule).
--   * On contact the puck takes the piece's speed along the contact normal plus a little
--     bounce, and friction drags it along the direction the piece is moving.
--   * The stick is not slowed by the puck (its velocity is rewritten every step anyway).
--   * Grip (stage B, Config.Contact.FaceGrip): while the puck is pressed on a blade face,
--     its sliding along the face is slowed. It acts along the face only, so it never pulls
--     the puck toward the blade. 0 = off.
--   * Lift (stage C): on a blade face, the contact normal is the face's real 3D direction.
--     An open face (leaning back) sends the puck up at its lean angle; a flat face lifts a
--     little on very hard hits; a closed face never lifts a puck off the ice. Toe, heel,
--     shaft and handle contacts stay horizontal.
--   * Pinned (STICK_DESIGN.md §14.4): a puck lying against the boards is the one thing
--     that stops a blade. StickSim asks holdOffPinned where a blade pushing into it must
--     stop (on the puck, with this module's footprint so both agree exactly). While held,
--     the puck moves along the boards only with the blade (PinDrag) plus a capped squeeze
--     past the toe or heel (PinSqueezeSpeed), and an open face lifts it less.
--   * Chip off the boards (§14.13): a blade on a pinned puck, tilted past ChipMinBladeOpen
--     (either way) and flicked faster than ChipMinFlickSpeed, pops it up and out
--     (Config.Stick.Chip*).
--   * Blade on top (§14.17): a blade lowered onto a loose puck lying flat rests on its top
--     (StickSim asks restOnPuck where it stops) and doesn't touch its side. The puck then
--     takes the blade's flat speed there, less the faster it goes (CoverDrag of it at
--     CoverDragSpeed), unless the two move apart faster than
--     CoverReleaseSpeed (a fast yank, or another stick's hit). Off the edge (CoverZone) or
--     lifted, the blade is no longer on top: it drops and its side pushes the puck out.
--   * Several pucks (the practice rink, docs/LOBBY_PLAN.md §14): each has its own pinned and
--     covered state for the step, and the functions below go through them in order. A match has
--     one puck.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Config)
local PuckRink = require(script.Parent.PuckRink)

local C = Config.Contact
local S = Config.Stick
local lastChipDebug = 0 -- os.clock of the last [chip] readout (printing only, not simulation state)
local PUCK_R = Config.Puck.Radius
local PUCK_HH = Config.Puck.HalfHeight

-- One stick piece's motion during the step, published by StickSim.
export type Piece = {
	cf: CFrame, -- pose at the start of the step
	vel: Vector3, -- velocity of the piece's center during the step
	omega: Vector3, -- angular velocity during the step
	longAxis: "X" | "Z", -- which local axis runs along the piece
	halfLen: number,
	halfUp: number, -- half size along local Y
	halfThick: number, -- half size along the remaining local axis; also the footprint's half width
	followHeight: boolean, -- blade: slide the footprint along local Y to the puck's height (tilted blade)
	grip: boolean, -- blade: FaceGrip applies on its flat faces
}

local StickPuckContact = {}

-- Results of the last footprint() call (kept in upvalues to avoid allocating per call).
local fOx, fOz, fUx, fUz, fS0, fS1 = 0, 0, 1, 0, 0, 0

-- The piece's footprint at time t into the step, at the puck's height py: a 2D line with
-- origin (fOx, fOz), unit direction (fUx, fUz), covering s in [fS0, fS1]. Returns false if
-- no part of the piece is at the puck's height.
local function footprint(piece: Piece, t: number, py: number): boolean
	local pos = piece.cf.Position + piece.vel * t
	local rot = piece.cf.Rotation
	local w = piece.omega.Magnitude
	if w > 1e-6 then
		rot = CFrame.fromAxisAngle(piece.omega / w, w * t) * rot
	end
	local a: Vector3, third: Vector3
	if piece.longAxis == "X" then
		a, third = rot.XVector, rot.ZVector
	else
		a, third = rot.ZVector, rot.XVector
	end
	local up = rot.YVector

	-- Part of the piece (along its long axis) whose cross-section reaches the puck's height.
	local reach = PUCK_HH + piece.halfUp * math.abs(up.Y) + piece.halfThick * math.abs(third.Y)
	local r = pos.Y - py
	local lo, hi = -piece.halfLen, piece.halfLen
	if math.abs(a.Y) > 1e-4 then
		local sA, sB = (-reach - r) / a.Y, (reach - r) / a.Y
		if sA > sB then
			sA, sB = sB, sA
		end
		lo, hi = math.max(lo, sA), math.min(hi, sB)
	elseif math.abs(r) > reach then
		return false
	end
	if lo > hi then
		return false
	end

	-- A tilted blade's face is not straight below its center: slide along local Y to the
	-- puck's height.
	local ox, oz = pos.X, pos.Z
	if piece.followHeight and math.abs(up.Y) > 0.2 then
		local mid = (lo + hi) / 2
		local lambda = math.clamp((py - pos.Y - mid * a.Y) / up.Y, -piece.halfUp, piece.halfUp)
		ox += up.X * lambda
		oz += up.Z * lambda
	end

	local scale = math.sqrt(a.X * a.X + a.Z * a.Z)
	if scale < 1e-3 then
		-- Piece standing straight up: a single point.
		fOx, fOz, fUx, fUz, fS0, fS1 = ox, oz, 1, 0, 0, 0
	else
		fOx, fOz, fUx, fUz = ox, oz, a.X / scale, a.Z / scale
		fS0, fS1 = lo * scale, hi * scale
	end
	return true
end

-- ===== The pinned puck (STICK_DESIGN.md §14.4) =====
-- Set each step by setPucks, before the sticks move: the puck if it lies against the
-- boards (outward wall normal nx, nz; resting height py), and the blade pieces that
-- holdOffPinned stopped on it this step. (pin, held, cov and onTop are those of the puck being
-- worked on: see usePuck.)
local pin = { active = false, x = 0, z = 0, nx = 0, nz = 0, py = 0 }
local held: { [Piece]: boolean } = {}
-- A copy of a piece at rest at a given pose, for footprint() (reused, no allocation).
local scratch: Piece = {
	cf = CFrame.identity,
	vel = Vector3.zero,
	omega = Vector3.zero,
	longAxis = "X",
	halfLen = 0,
	halfUp = 0,
	halfThick = 0,
	followHeight = false,
	grip = false,
}

-- ===== The covered puck (STICK_DESIGN.md §14.17) =====
-- Set each step by setPucks: a loose puck lying flat on the ice (not pinned), and the
-- blade pieces restOnPuck found resting on its top this step.
local cov = { active = false, x = 0, z = 0, top = 0 }
local onTop: { [Piece]: boolean } = {}
local COVER_GAP = 0.002 -- a blade rests this far above the puck's top, so the two never overlap

-- The state above for each puck, in Simulation's order (reused every step).
local states = { { pin = pin, held = held, cov = cov, onTop = onTop } }
local puckCount = 0

local function usePuck(index: number)
	local s = states[index]
	if not s then
		s = {
			pin = { active = false, x = 0, z = 0, nx = 0, nz = 0, py = 0 },
			held = {},
			cov = { active = false, x = 0, z = 0, top = 0 },
			onTop = {},
		}
		states[index] = s
	end
	pin, held, cov, onTop = s.pin, s.held, s.cov, s.onTop
end

-- A blade piece at pose cf, over a puck center at (px, pz): the height of its lowest long
-- edge there, the center's distance (seen from above) from the nearest point of the blade's
-- bottom, and whether the center is within the blade's length.
local function edgeOver(piece: Piece, cf: CFrame, px: number, pz: number): (number, number, boolean)
	local X, Y, Z = cf.XVector, cf.YVector, cf.ZVector
	local c = cf.Position
	local hh = X.X * X.X + X.Z * X.Z
	if hh < 1e-4 then
		return math.huge, math.huge, false
	end
	local s = ((px - c.X) * X.X + (pz - c.Z) * X.Z) / hh
	local inside = math.abs(s) <= piece.halfLen
	s = math.clamp(s, -piece.halfLen, piece.halfLen)
	local dy = if Y.Y >= 0 then -piece.halfUp else piece.halfUp
	local p = c + X * s + Y * dy -- middle of the bottom
	local low = p.Y - math.abs(Z.Y) * piece.halfThick
	-- Nearest point across the bottom's thickness.
	local zh = Z.X * Z.X + Z.Z * Z.Z
	local t = if zh > 1e-6
		then math.clamp(((px - p.X) * Z.X + (pz - p.Z) * Z.Z) / zh, -piece.halfThick, piece.halfThick)
		else 0
	local gx, gz = p.X + Z.X * t - px, p.Z + Z.Z * t - pz
	return low, math.sqrt(gx * gx + gz * gz), inside
end

-- A puck lying flat on the ice within PinGap of the boards: the boards' outward normal
-- there, or nil.
local function puckAtWall(p: Vector3, v: Vector3): (number?, number?)
	if p.Y >= Config.Puck.FlatOnIceY or math.abs(v.Y) >= Config.Puck.FlatOnIceMaxVy then
		return nil, nil
	end
	if PuckRink.wallDistance(p.X, p.Z) < -C.PinGap then
		return nil, nil
	end
	return PuckRink.wallNormal(p.X, p.Z)
end

-- How far the last footprint() line, thickened to radius r, must move back along the
-- boards' normal to clear the pinned puck (<= 0: it already clears it), and where along
-- the line that is deepest. The depth n + sqrt(r^2 - t^2) is concave along the line, so
-- its maximum has a closed form.
local function pinDepth(r: number): (number, number)
	local tx, tz = -pin.nz, pin.nx
	local ox, oz = fOx - pin.x, fOz - pin.z
	local t0, n0 = ox * tx + oz * tz, ox * pin.nx + oz * pin.nz
	local a, b = fUx * tx + fUz * tz, fUx * pin.nx + fUz * pin.nz
	local lo, hi = fS0, fS1
	if math.abs(a) < 1e-6 then
		if math.abs(t0) >= r then
			return -math.huge, 0
		end
		local s = if b > 0 then hi else lo
		return n0 + b * s + math.sqrt(r * r - t0 * t0), s
	end
	local sA, sB = (-r - t0) / a, (r - t0) / a
	if sA > sB then
		sA, sB = sB, sA
	end
	lo, hi = math.max(lo, sA), math.min(hi, sB)
	if lo >= hi then
		return -math.huge, 0
	end
	local k = b / a
	local s = math.clamp((r * k / math.sqrt(1 + k * k) - t0) / a, lo, hi)
	local t = t0 + a * s
	return n0 + b * s + math.sqrt(math.max(r * r - t * t, 0)), s
end

-- First time (0..1) a point moving from (As, Ad) to (Bs, Bd) comes within R of the segment
-- s in [s0, s1] on the s axis. nil if it never does.
local function timeOfImpact(As: number, Ad: number, Bs: number, Bd: number, s0: number, s1: number, R: number): number?
	local cs = math.clamp(As, s0, s1)
	if (As - cs) * (As - cs) + Ad * Ad <= R * R then
		return 0
	end
	local Ds, Dd = Bs - As, Bd - Ad
	local best: number? = nil
	-- The flat sides.
	if Ad > R and Dd < 0 then
		local tau = (R - Ad) / Dd
		local s = As + Ds * tau
		if tau <= 1 and s >= s0 and s <= s1 then
			best = tau
		end
	elseif Ad < -R and Dd > 0 then
		local tau = (-R - Ad) / Dd
		local s = As + Ds * tau
		if tau <= 1 and s >= s0 and s <= s1 then
			best = tau
		end
	end
	-- The round ends.
	local a = Ds * Ds + Dd * Dd
	if a > 1e-12 then
		for i = 1, 2 do
			local fx = As - (if i == 1 then s0 else s1)
			local b = fx * Ds + Ad * Dd
			if b < 0 then
				local disc = b * b - a * (fx * fx + Ad * Ad - R * R)
				if disc >= 0 then
					local tau = (-b - math.sqrt(disc)) / a
					if tau >= 0 and tau <= 1 and (best == nil or tau < best) then
						best = tau
					end
				end
			end
		end
	end
	return best
end

local function readPuck(puck: BasePart)
	table.clear(held)
	table.clear(onTop)
	pin.active = false
	cov.active = false
	if not C.Enabled then
		return
	end
	local p = puck.Position
	local v = puck.AssemblyLinearVelocity
	local nx, nz = nil, nil
	if C.PinEnabled then
		nx, nz = puckAtWall(p, v)
	end
	if nx and nz then
		pin.active, pin.x, pin.z, pin.nx, pin.nz = true, p.X, p.Z, nx, nz
		pin.py = puck.Size.X / 2 -- resting height, as in step()
	elseif S.CoverEnabled and p.Y < Config.Puck.FlatOnIceY and math.abs(v.Y) < Config.Puck.FlatOnIceMaxVy then
		-- Loose and flat on the ice: a blade can come down on it. Its top at the resting height.
		cov.active, cov.x, cov.z, cov.top = true, p.X, p.Z, puck.Size.X
	end
end

-- Called by Simulation each step, before the sticks move, with the pucks as they are then.
function StickPuckContact.setPucks(pucks: { BasePart })
	puckCount = #pucks
	for i, puck in pucks do
		usePuck(i)
		readPuck(puck)
	end
end

-- StickSim, for the blade piece moving from cf0 to cf1 this step: if it comes down on top
-- of the loose puck, the pose where it rests there instead (raised straight up), and nil
-- otherwise. It counts only if, at the start of the step, its bottom edge was at or above
-- the puck's top (from the side, it hits the puck's side as usual), within CoverZone of the
-- puck's center and within its length; or if it ends so, coming down from above. The puck
-- moves with the blade, so the end pose is tested where the puck will be then: carried
-- along with the blade. Also notes a blade already resting on it.
local function restOnOne(piece: Piece, cf0: CFrame, cf1: CFrame): CFrame?
	onTop[piece] = nil
	if not cov.active then
		return nil
	end
	local c = cf1.Position
	if (c.X - cov.x) ^ 2 + (c.Z - cov.z) ^ 2 > (piece.halfLen + 1) ^ 2 then
		return nil
	end
	local y0, d0, in0 = edgeOver(piece, cf0, cov.x, cov.z)
	if y0 < cov.top - S.CoverTolerance then
		return nil
	end
	local q = Vector3.new(cov.x, cov.top, cov.z)
	if in0 and d0 <= S.CoverZone then
		q = cf1:PointToWorldSpace(cf0:PointToObjectSpace(q))
	end
	local y1, d1, in1 = edgeOver(piece, cf1, q.X, q.Z)
	if not in1 or d1 > S.CoverZone then
		return nil
	end
	local rest = cov.top + COVER_GAP
	if y1 > rest + 0.01 then
		return nil -- above it, not on it
	end
	onTop[piece] = true
	if y1 < rest then
		return cf1 + Vector3.new(0, rest - y1, 0)
	end
	return nil
end

function StickPuckContact.restOnPuck(piece: Piece, cf0: CFrame, cf1: CFrame): CFrame?
	local moved: CFrame? = nil
	for i = 1, puckCount do
		usePuck(i)
		moved = restOnOne(piece, cf0, moved or cf1) or moved
	end
	return moved
end

-- StickSim, for the blade piece moving from cf0 to cf1 this step: if it pushes into a
-- pinned puck, the pose where it stops on it instead (moved straight back off the boards).
-- Pushing in: the contact normal is within PinNormalMin of the boards' normal, or the
-- blade moves that way. A blade moving along the boards into the puck's side isn't
-- stopped: it pushes the puck along as usual.
local function holdOffOne(piece: Piece, cf0: CFrame, cf1: CFrame): CFrame?
	if not pin.active then
		return nil
	end
	local c = cf1.Position
	if (c.X - pin.x) ^ 2 + (c.Z - pin.z) ^ 2 > (piece.halfLen + 1) ^ 2 then
		return nil
	end
	scratch.longAxis, scratch.halfLen, scratch.halfUp = piece.longAxis, piece.halfLen, piece.halfUp
	scratch.halfThick, scratch.followHeight = piece.halfThick, piece.followHeight
	-- Just outside where the contact counts as touching, so it sees no overlap.
	local r = PUCK_R + C.Skin + piece.halfThick + 0.001
	scratch.cf = cf1
	if not footprint(scratch, 0, pin.py) then
		return nil
	end
	local depth, s = pinDepth(r)
	if depth <= 0 then
		return nil
	end
	local cx, cz = fOx + fUx * s, fOz + fUz * s
	local gx, gz = pin.x - cx, pin.z - cz
	local len = math.sqrt(gx * gx + gz * gz)
	local pressing = len > 1e-6 and (gx * pin.nx + gz * pin.nz) / len >= C.PinNormalMin
	if not pressing then
		-- On the puck's side: only if that point is moving into the boards.
		scratch.cf = cf0
		if footprint(scratch, 0, pin.py) then
			local mx, mz = cx - (fOx + fUx * s), cz - (fOz + fUz * s)
			local mn = mx * pin.nx + mz * pin.nz
			pressing = mn > 1e-3 and mn >= C.PinNormalMin * math.sqrt(mx * mx + mz * mz)
		end
	end
	if not pressing then
		return nil
	end
	held[piece] = true
	return cf1 - Vector3.new(pin.nx * depth, 0, pin.nz * depth)
end

function StickPuckContact.holdOffPinned(piece: Piece, cf0: CFrame, cf1: CFrame): CFrame?
	local moved: CFrame? = nil
	for i = 1, puckCount do
		usePuck(i)
		moved = holdOffOne(piece, cf0, moved or cf1) or moved
	end
	return moved
end

-- Runs after every stick has been driven for this step and after the puck's drag, for one puck
-- (index: its place in setPucks' list).
-- Returns the piece that last pushed on the puck this step, or nil (MatchServer uses its
-- owner for scorer and assist credit; docs/MATCH_PLAN.md §9).
function StickPuckContact.step(puck: BasePart, pieces: { Piece }, dt: number, index: number): Piece?
	if not C.Enabled or #pieces == 0 then
		return nil
	end
	usePuck(index)
	local p0 = puck.Position
	local v0 = puck.AssemblyLinearVelocity
	local px, pz = p0.X, p0.Z
	local vx, vy, vz = v0.X, v0.Y, v0.Z
	local touched = false
	local lastPiece: Piece? = nil -- the last piece that pushed on the puck (not just grazed it)
	-- Last contact this step where the puck was pressed on a blade's flat face (for grip):
	-- the piece, time into the step, contact point, face direction and puck height.
	local gPiece: Piece? = nil
	local gT, gCx, gCz, gUx, gUz, gPy = 0, 0, 0, 1, 0, 0
	-- Lying flat on the ice (the same test PuckSim uses), the puck's measured height differs
	-- by a few thousandths of a stud between client and server (it sinks and rocks a little,
	-- STICK_DESIGN.md §11.11). A leaning blade's footprint depends on that height, so tilted
	-- shots came out a hair different on each side (§12.9). Use the resting height instead:
	-- half the puck's thickness (the cylinder's axis is its X) above the ice at y = 0.
	-- An airborne puck keeps its real height.
	local flatY: number? = nil
	if p0.Y < Config.Puck.FlatOnIceY and math.abs(v0.Y) < Config.Puck.FlatOnIceMaxVy then
		flatY = puck.Size.X / 2
	end
	-- Against the boards at the start of the step (the wall's outward normal), or nil.
	local wnx: number?, wnz: number? = nil, nil
	if pin.active then
		wnx, wnz = pin.nx, pin.nz
	end

	-- Chip off the boards (STICK_DESIGN.md §14.13). It needs a puck pinned on the boards and a
	-- blade on it that moves faster than ChipMinFlickSpeed with its face tilted past
	-- ChipMinBladeOpen, either way (your Q95 answer: either open face works, any flick direction). A chipped puck still low in the air near the boards counts again
	-- when the same kind of hit catches it (a flick still speeding up): that sets its chip
	-- again instead of the usual open-face lift, so the height never passes ChipHeightMax.
	local chipNx: number?, chipNz: number? = nil, nil
	local chipAir = false
	if S.ChipEnabled then
		if wnx then
			chipNx, chipNz = wnx, wnz
		elseif
			not flatY
			and PuckRink.wallDistance(p0.X, p0.Z) >= -S.ChipZone
			and p0.Y - puck.Size.X / 2 <= S.ChipHeightMax + 0.25
		then
			chipNx, chipNz = PuckRink.wallNormal(p0.X, p0.Z)
			chipAir = true
		end
	end
	local chipPiece: Piece? = nil
	local chipVp, chipSpeed, chipTilt = Vector3.zero, 0, 0
	-- A blade resting on top of the puck (restOnPuck), if any.
	local coverPiece: Piece? = nil
	local chipOpenSin = math.sin(math.rad(S.ChipMinBladeOpen))
	-- How far the blade's face is tilted off upright, either way (sine).
	local function faceTilt(face: Vector3): number
		return math.abs(face.Y)
	end

	-- Chip readout for playtests (Config.Stick.ChipDebug): on the server only, says why a blade
	-- on a pinned puck did or didn't chip. Prints only; changes nothing in the simulation.
	local function chipDebug(hs: number, tilt: number, toward: boolean, rise: number?)
		if not S.ChipDebug or not RunService:IsServer() or (not rise and hs < 5) then
			return
		end
		local nowClock = os.clock()
		if not rise and nowClock - lastChipDebug < 0.25 then
			return
		end
		lastChipDebug = nowClock
		local deg = math.deg(math.asin(math.min(tilt, 1)))
		if rise then
			print(string.format("[chip] CHIP: flick %.0f studs/s, tilt %.0f deg, rises %.2f studs", hs, deg, rise))
		else
			local why = {}
			if hs < S.ChipMinFlickSpeed then
				table.insert(why, string.format("flick %.0f studs/s < %d", hs, S.ChipMinFlickSpeed))
			end
			if tilt < chipOpenSin then
				table.insert(why, string.format("tilt %.0f deg < %d", deg, S.ChipMinBladeOpen))
			end
			if not toward then
				table.insert(why, "blade moving away from the puck")
			end
			print("[chip] no chip: " .. table.concat(why, ", "))
		end
	end

	-- Velocity response at a contact: piece, time into the step, normal (piece -> puck),
	-- contact point on the piece, puck height, whether the contact is on a flat side (not
	-- an end), and the piece's direction there.
	local function resolve(
		piece: Piece,
		t: number,
		nx: number,
		nz: number,
		cx: number,
		cz: number,
		py: number,
		onFlat: boolean,
		ux: number,
		uz: number
	)
		touched = true
		local center = piece.cf.Position + piece.vel * t
		local vp = piece.vel + piece.omega:Cross(Vector3.new(cx - center.X, py - center.Y, cz - center.Z))
		local rvx, rvy, rvz = vx - vp.X, vy - vp.Y, vz - vp.Z
		local vnh = rvx * nx + rvz * nz -- closing speed seen from above (negative = closing)
		-- A chipped puck caught again near the boards (see chipAir above): chip, don't lift.
		local rechip = false
		local hs = math.sqrt(vp.X * vp.X + vp.Z * vp.Z)
		-- A slow touch never lifts a pinned puck (only a chip or a hard hit does), and doesn't
		-- lift or knock down a chipped one still in the air near the boards (it keeps its chip).
		local pinnedSlow = (wnx ~= nil or chipAir) and hs < S.ChipMinFlickSpeed
		if chipAir and piece.grip then
			if hs >= S.ChipMinFlickSpeed then
				local rot = piece.cf.Rotation
				local w = piece.omega.Magnitude
				if w > 1e-6 then
					rot = CFrame.fromAxisAngle(piece.omega / w, w * t) * rot
				end
				local tilt = faceTilt(rot.ZVector)
				if tilt >= chipOpenSin then
					rechip = true
					if hs > chipSpeed then
						chipPiece, chipVp, chipSpeed, chipTilt = piece, vp, hs, tilt
					end
				end
			end
		end
		-- Lift: how far the contact normal points up or down (the sine of its angle). Only on
		-- a blade face; everything else stays horizontal.
		local sinL = 0
		if onFlat and piece.grip and not rechip and not pinnedSlow then
			local rot = piece.cf.Rotation
			local w = piece.omega.Magnitude
			if w > 1e-6 then
				rot = CFrame.fromAxisAngle(piece.omega / w, w * t) * rot
			end
			local face = rot.ZVector
			local ny = if face.X * nx + face.Z * nz >= 0 then face.Y else -face.Y
			if ny < -0.01 then
				-- Closed face: knocks a puck in the air down, never lifts or digs in a puck
				-- lying on the ice (that contact stays horizontal).
				if not flatY then
					sinL = ny
				end
			else
				sinL = math.max(ny, 0)
				-- A flat (or barely open) face still lifts a little on very hard hits.
				if -vnh > C.FlatLiftMinSpeed then
					local span = math.max(Config.Stick.MaxSweepSpeed - C.FlatLiftMinSpeed, 1e-3)
					local a = C.FlatLiftMaxAngle * math.min(1, (-vnh - C.FlatLiftMinSpeed) / span)
					sinL = math.max(sinL, math.sin(a))
				end
				-- Pinned on the boards: a smaller chip off them (Q89).
				if held[piece] then
					sinL *= C.PinLiftScale
				end
			end
		end
		local cosL = math.sqrt(1 - sinL * sinL)
		local vn = vnh * cosL + rvy * sinL
		if vn >= 0 then
			return -- already separating
		end
		lastPiece = piece
		if onFlat and piece.grip then
			gPiece, gT, gCx, gCz, gUx, gUz, gPy = piece, t, cx, cz, ux, uz, py
		end
		-- No bounce on gentle contact (so a carried puck doesn't chatter), full bounce on hits.
		local e = C.Restitution
			* math.clamp((-vn - C.RestitutionMinSpeed) / (C.RestitutionFullSpeed - C.RestitutionMinSpeed), 0, 1)
		local jn = -(1 + e) * vn
		vx += jn * nx * cosL
		vz += jn * nz * cosL
		vy += jn * sinL * C.LiftScale
		-- Friction along the surface (seen from above), limited by how hard the hit was.
		local tx, tz = rvx - vnh * nx, rvz - vnh * nz
		local tm = math.sqrt(tx * tx + tz * tz)
		if tm > 1e-6 then
			local f = math.min(C.FaceFriction * jn, tm)
			vx -= tx / tm * f
			vz -= tz / tm * f
		end
	end

	-- Skip pieces that can't reach the puck this step.
	local near: { Piece } = {}
	for _, piece in pieces do
		if onTop[piece] then
			-- On the puck's top, not its side: no side contact (else it would shove it out).
			coverPiece = coverPiece or piece
			continue
		end
		local d = piece.cf.Position - p0
		local range = piece.halfLen
			+ PUCK_R
			+ 0.5
			+ (piece.vel.Magnitude + Config.Puck.MaxSpeed + piece.omega.Magnitude * piece.halfLen) * dt
		if d.X * d.X + d.Z * d.Z <= range * range then
			table.insert(near, piece)
		end
	end
	-- Covered: the puck moves with the blade on it (CoverDrag of the blade's flat speed at the
	-- spot over its center), unless the two are moving apart faster than CoverReleaseSpeed: a
	-- yank too fast to follow, or another stick's hit last step that's carrying it out.
	if coverPiece and flatY then
		local center = coverPiece.cf.Position
		local vp = coverPiece.vel + coverPiece.omega:Cross(Vector3.new(p0.X - center.X, flatY - center.Y, p0.Z - center.Z))
		local rx, rz = vx - vp.X, vz - vp.Z
		if rx * rx + rz * rz <= S.CoverReleaseSpeed * S.CoverReleaseSpeed then
			-- It lags the blade more the faster the blade moves: CoverDrag of its speed at
			-- CoverDragSpeed, nearly all of it on a slow drag, less on a quick one.
			local hs = math.sqrt(vp.X * vp.X + vp.Z * vp.Z)
			local share = math.max(0, 1 - (1 - S.CoverDrag) * hs / S.CoverDragSpeed)
			vx, vz = vp.X * share, vp.Z * share
			touched = true
			lastPiece = coverPiece
		end
	end
	if #near == 0 then
		if not touched then
			return nil
		end
		puck.AssemblyLinearVelocity = Vector3.new(vx, vy, vz)
		if C.WritePosition then
			puck.CFrame = CFrame.new(px, p0.Y, pz) * puck.CFrame.Rotation
		end
		return lastPiece
	end

	local n = C.SubSteps
	local h = dt / n
	local R0 = PUCK_R + C.Skin
	-- The puck's height through the step: the resting height while it lies flat, until a
	-- contact in this step lifts it.
	local pyNow = flatY or p0.Y

	-- Chip, start of the step: the puck is pinned on the boards and a blade is already on it,
	-- moving fast enough (and not away from it) with its face tilted far enough.
	if wnx and chipNx then
		for _, piece in near do
			if piece.grip and footprint(piece, 0, pyNow) then
				local ks = math.clamp((p0.X - fOx) * fUx + (p0.Z - fOz) * fUz, fS0, fS1)
				local cx, cz = fOx + fUx * ks, fOz + fUz * ks
				local gx, gz = p0.X - cx, p0.Z - cz
				local len = math.sqrt(gx * gx + gz * gz)
				if len > 1e-6 and len <= R0 + piece.halfThick + C.PinTouch then
					local center = piece.cf.Position
					local vp = piece.vel + piece.omega:Cross(Vector3.new(cx - center.X, pyNow - center.Y, cz - center.Z))
					local hs = math.sqrt(vp.X * vp.X + vp.Z * vp.Z)
					local tilt = faceTilt(piece.cf.ZVector)
					local toward = hs > 1e-6 and (vp.X * gx + vp.Z * gz) / (hs * len) > -0.5
					if hs >= S.ChipMinFlickSpeed and toward and tilt >= chipOpenSin then
						chipPiece, chipVp, chipSpeed, chipTilt = piece, vp, hs, tilt
						break
					end
					chipDebug(hs, tilt, toward, nil)
				end
			end
		end
	end

	for k = 0, n - 1 do
		local ta, tb = k * h, (k + 1) * h
		local py = pyNow
		-- Where the puck ends this sub-step; pieces may change it.
		local ex, ez = px + vx * h, pz + vz * h
		for _, piece in near do
			local R = R0 + piece.halfThick
			if footprint(piece, ta, py) then
				local oax, oaz, uax, uaz, s0, s1 = fOx, fOz, fUx, fUz, fS0, fS1
				local As = (px - oax) * uax + (pz - oaz) * uaz
				local Ad = (px - oax) * -uaz + (pz - oaz) * uax
				local Bs, Bd = As, Ad
				if footprint(piece, tb, py) then
					Bs = (ex - fOx) * fUx + (ez - fOz) * fUz
					Bd = (ex - fOx) * -fUz + (ez - fOz) * fUx
				else
					Bs = (ex - oax) * uax + (ez - oaz) * uaz
					Bd = (ex - oax) * -uaz + (ez - oaz) * uax
				end
				local tau = timeOfImpact(As, Ad, Bs, Bd, s0, s1, R)
				if tau then
					local qs, qd = As + (Bs - As) * tau, Ad + (Bd - Ad) * tau
					local ks = math.clamp(qs, s0, s1)
					local nls, nld = qs - ks, qd
					local len = math.sqrt(nls * nls + nld * nld)
					if len < 1e-6 then
						nls, nld = 0, if Ad >= 0 then 1 else -1
					else
						nls, nld = nls / len, nld / len
					end
					local tc = ta + tau * h
					local ocx, ocz, ucx, ucz = oax, oaz, uax, uaz
					if footprint(piece, tc, py) then
						ocx, ocz, ucx, ucz = fOx, fOz, fUx, fUz
					end
					-- Local (s, d) -> world: s along u, d along (-u.z, u.x).
					local nx, nz = nls * ucx - nld * ucz, nls * ucz + nld * ucx
					local cx, cz = ocx + ucx * ks, ocz + ucz * ks
					resolve(piece, tc, nx, nz, cx, cz, py, ks == qs, ucx, ucz)
					local rest = (1 - tau) * h
					ex, ez = cx + nx * R + vx * rest, cz + nz * R + vz * rest
				end
			end
			-- Never leave the puck inside the piece at the end of the sub-step.
			if footprint(piece, tb, py) then
				local s = (ex - fOx) * fUx + (ez - fOz) * fUz
				local d = (ex - fOx) * -fUz + (ez - fOz) * fUx
				local ks = math.clamp(s, fS0, fS1)
				local nls, nld = s - ks, d
				local len = math.sqrt(nls * nls + nld * nld)
				if len < R - 1e-4 then
					if len < 1e-6 then
						nls, nld = 0, 1
					else
						nls, nld = nls / len, nld / len
					end
					local nx, nz = nls * fUx - nld * fUz, nls * fUz + nld * fUx
					local cx, cz = fOx + fUx * ks, fOz + fUz * ks
					resolve(piece, tb, nx, nz, cx, cz, py, ks == s, fUx, fUz)
					ex, ez = cx + nx * R, cz + nz * R
				end
			end
		end
		px, pz = ex, ez
		if not flatY or vy ~= 0 then
			pyNow += vy * h
		end
	end

	-- Pinned: a blade held on the puck this step (holdOffPinned) and still touching it.
	-- The puck then moves along the boards at PinDrag x the blade's speed along them, plus a
	-- squeeze out past the toe or heel (from the sideways part of the contact normal, up to
	-- PinSqueezeSpeed), and never into them.
	if chipPiece and chipNx and chipNz then
		-- Chip: goes up like an open-face shot does (the face's tilt times the flick's speed, so
		-- more tilt or a harder flick goes higher), at least ChipHeightMin and at most
		-- ChipHeightMax above the ice, with the flick's speed along the boards and at least
		-- ChipAwaySpeed off them.
		local tx, tz = -chipNz, chipNx
		local g = Config.World.Gravity
		local up = (1 + C.Restitution) * chipSpeed * chipTilt * S.ChipLiftScale
		local rise = math.clamp(up * up / (2 * g), S.ChipHeightMin, S.ChipHeightMax)
		chipDebug(chipSpeed, chipTilt, true, rise)
		local now = math.max(p0.Y - puck.Size.X / 2, 0)
		local want = math.sqrt(2 * g * math.max(rise - now, 0))
		local cap = math.sqrt(2 * g * math.max(S.ChipHeightMax - now, 0))
		vy = math.min(math.max(want, v0.Y), cap)
		local along = (chipVp.X * tx + chipVp.Z * tz) * S.ChipCarry
		local away = math.max(S.ChipAwaySpeed, -(chipVp.X * chipNx + chipVp.Z * chipNz) * S.ChipCarry)
		vx, vz = tx * along - chipNx * away, tz * along - chipNz * away
		if not chipAir then
			-- From the boards: it leaves from where it lay (in the air, the contact already
			-- moved it clear of the blade).
			px, pz = p0.X + vx * dt, p0.Z + vz * dt
		end
		touched = true
		lastPiece = chipPiece
	elseif wnx and wnz then
		local tx, tz = -wnz, wnx
		for _, piece in near do
			if held[piece] and footprint(piece, dt, pyNow) then
				local ks = math.clamp((p0.X - fOx) * fUx + (p0.Z - fOz) * fUz, fS0, fS1)
				local cx, cz = fOx + fUx * ks, fOz + fUz * ks
				local gx, gz = p0.X - cx, p0.Z - cz
				local len = math.sqrt(gx * gx + gz * gz)
				if len > 1e-6 and len <= R0 + piece.halfThick + C.PinTouch then
					local center = piece.cf.Position + piece.vel * dt
					local vp = piece.vel + piece.omega:Cross(Vector3.new(cx - center.X, pyNow - center.Y, cz - center.Z))
					-- Squeeze: only once the press is far enough off square to beat friction.
					local side = (gx * tx + gz * tz) / len
					local squeeze = math.clamp((math.abs(side) - C.PinFriction) / (1 - C.PinFriction), 0, 1)
					local vt = C.PinDrag * (vp.X * tx + vp.Z * tz)
						+ C.PinSqueezeSpeed * squeeze * math.sign(side)
					local vn = math.min(vx * wnx + vz * wnz, 0)
					vx, vz = tx * vt + wnx * vn, tz * vt + wnz * vn
					-- It stays where it was (on the boards) and moves on from there.
					px, pz = p0.X + vx * dt, p0.Z + vz * dt
					touched = true
					lastPiece = lastPiece or piece
					break
				end
			end
		end
	end

	if not touched then
		return nil
	end
	-- Grip: the puck was pressed on a blade face this step. Slow its sliding along the face
	-- (relative to the blade at the contact point) at FaceGrip per second. Only the along-face
	-- part changes, so the puck is never pulled toward the blade.
	if gPiece and C.FaceGrip > 0 then
		local center = gPiece.cf.Position + gPiece.vel * gT
		local vp = gPiece.vel + gPiece.omega:Cross(Vector3.new(gCx - center.X, gPy - center.Y, gCz - center.Z))
		local slide = (vx - vp.X) * gUx + (vz - vp.Z) * gUz
		local cut = slide * (1 - math.exp(-C.FaceGrip * dt))
		vx -= gUx * cut
		vz -= gUz * cut
	end
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed > Config.Puck.MaxSpeed then
		vx, vz = vx * Config.Puck.MaxSpeed / speed, vz * Config.Puck.MaxSpeed / speed
	end
	puck.AssemblyLinearVelocity = Vector3.new(vx, vy, vz)
	if C.WritePosition then
		-- The engine moves the puck by velocity x dt after this. Start it where that lands on
		-- the end position we computed.
		puck.CFrame = CFrame.new(px - vx * dt, p0.Y, pz - vz * dt) * puck.CFrame.Rotation
	end
	return lastPiece
end

return StickPuckContact
