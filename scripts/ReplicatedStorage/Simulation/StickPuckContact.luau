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

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local C = Config.Contact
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

-- Runs after every stick has been driven for this step and after the puck's drag.
-- Returns the piece that last pushed on the puck this step, or nil (MatchServer uses its
-- owner for scorer and assist credit; docs/MATCH_PLAN.md §9).
function StickPuckContact.step(puck: BasePart, pieces: { Piece }, dt: number): Piece?
	if not C.Enabled or #pieces == 0 then
		return nil
	end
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
		-- Lift: how far the contact normal points up or down (the sine of its angle). Only on
		-- a blade face; everything else stays horizontal.
		local sinL = 0
		if onFlat and piece.grip then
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
		local d = piece.cf.Position - p0
		local range = piece.halfLen
			+ PUCK_R
			+ 0.5
			+ (piece.vel.Magnitude + Config.Puck.MaxSpeed + piece.omega.Magnitude * piece.halfLen) * dt
		if d.X * d.X + d.Z * d.Z <= range * range then
			table.insert(near, piece)
		end
	end
	if #near == 0 then
		return nil
	end

	local n = C.SubSteps
	local h = dt / n
	local R0 = PUCK_R + C.Skin
	-- The puck's height through the step: the resting height while it lies flat, until a
	-- contact in this step lifts it.
	local pyNow = flatY or p0.Y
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
