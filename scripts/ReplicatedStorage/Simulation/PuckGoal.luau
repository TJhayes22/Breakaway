--!strict
-- PuckGoal: the puck against the two goals (docs/RINK_PUCK_PLAN.md §11).
--
-- Like the boards, Roblox doesn't collide the puck with the goals: the goal parts are in
-- the Rink collision group (Puck x Rink off), so skaters and sticks still hit them.
-- Each goal is a few simple convex pieces, measured against the puck as a flat disc
-- (Config.Puck.Radius across, Config.Puck.HalfHeight up and down):
--   * frame: two posts (vertical bars) and the crossbar (a horizontal bar);
--   * net: a flat top running back from the crossbar, a back sloping down to the ice,
--     and two flat sides hanging from the posts.
-- The puck's path through the step is swept against the pieces, so speed doesn't matter:
-- it moves only as far as the nearest piece's gap allows (each piece is convex, so its
-- gap along a straight path can't shrink faster than its current rate), stops at the
-- first contact, bounces, and carries on with the rest of the step.
-- Called by PuckRink after its walls and ice pass. Client and server run the same math.
--
-- Goal space: x = distance behind the goal line (into the net), y = height above the
-- ice, z = across the goal mouth. Both goals use it; the west one is mirrored in x.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

local G = Config.Goal
local R = Config.Rink
local PUCK_R = Config.Puck.Radius
local PUCK_H = Config.Puck.HalfHeight

local BAR = G.BarRadius
local NET = G.NetThickness / 2
local W = G.Width / 2 + BAR -- post centers; the net's sides hang from them
local TOP = G.Height + BAR -- crossbar center height; the net's top runs back from it
local DT = G.TopDepth
local DB = G.BaseDepth
local SKIN = G.Skin
local MAX_LEGS = 4 -- contacts handled in one step
local MAX_ITERS = 24 -- advance steps per leg

-- Goal lines (posts stand on them); sign = which way is "into the net" along world x.
local GOALS = {
	{ x = R.Center.X + (R.HalfLength - G.LineFromEnd), sign = 1 },
	{ x = R.Center.X - (R.HalfLength - G.LineFromEnd), sign = -1 },
}

-- The net's side, seen side-on (goal x/y), grown by the puck's half-size (PUCK_R in x,
-- PUCK_H in y). Counter-clockwise. The side starts PUCK_R behind the goal line so the
-- grown outline stops at the line, leaving the corner to the post (the gap between them
-- is far too narrow for the puck).
local SIDE_X0 = PUCK_R
local SIDE_POLY = {
	{ SIDE_X0 - PUCK_R, -PUCK_H },
	{ DB + PUCK_R, -PUCK_H },
	{ DB + PUCK_R, PUCK_H },
	{ DT + PUCK_R, TOP + PUCK_H },
	{ SIDE_X0 - PUCK_R, TOP + PUCK_H },
}
-- Edge outward normals and offsets, precomputed.
local SIDE_EDGES = {}
for i, a in SIDE_POLY do
	local b = SIDE_POLY[i % #SIDE_POLY + 1]
	local ex, ey = b[1] - a[1], b[2] - a[2]
	local len = math.sqrt(ex * ex + ey * ey)
	local nx, ny = ey / len, -ex / len -- outward for a counter-clockwise outline
	table.insert(SIDE_EDGES, { ax = a[1], ay = a[2], bx = b[1], by = b[2], nx = nx, ny = ny, off = nx * a[1] + ny * a[2] })
end

-- Gap between the puck (flat disc centred at c) and the point p, and the unit direction
-- in which moving the puck widens the gap fastest. Negative gap = the point is inside the
-- puck, by the smaller of the sideways and up/down depths.
local function discToPoint(cx: number, cy: number, cz: number, px: number, py: number, pz: number): (number, number, number, number)
	local hx, hz = cx - px, cz - pz
	local radial = math.sqrt(hx * hx + hz * hz)
	local oy = cy - py
	local sy = if oy < 0 then -1 else 1
	local dh = math.max(radial - PUCK_R, 0)
	local dy = math.max(math.abs(oy) - PUCK_H, 0)
	local d = math.sqrt(dh * dh + dy * dy)
	if d > 1e-9 then
		local k = if radial > 1e-9 then dh / radial / d else 0
		return d, hx * k, sy * dy / d, hz * k
	end
	local penH, penY = PUCK_R - radial, PUCK_H - math.abs(oy)
	if penY < penH or radial < 1e-9 then
		return -penY, 0, sy, 0
	end
	return -penH, hx / radial, 0, hz / radial
end

-- A vertical bar at (x, z) from the ice to TOP.
local function postGap(px: number, pz: number, cx: number, cy: number, cz: number)
	local d, nx, ny, nz = discToPoint(cx, cy, cz, px, math.clamp(cy, 0, TOP), pz)
	return d - BAR, nx, ny, nz
end

-- A straight piece from (ax, ay) to (bx, by) in goal x/y, spanning z from -W to W.
local function sheetGap(ax: number, ay: number, bx: number, by: number, radius: number, cx: number, cy: number, cz: number)
	local pz = math.clamp(cz, -W, W)
	local px, py
	if ay == by then
		-- Level (or a single point): the closest x is directly above/below the puck.
		px, py = math.clamp(cx, math.min(ax, bx), math.max(ax, bx)), ay
	else
		-- Sloped: the gap is convex along the piece; golden-section search for its minimum.
		local lo, hi = 0, 1
		local GR = 0.6180339887
		local s1, s2 = hi - GR * (hi - lo), lo + GR * (hi - lo)
		local f1 = discToPoint(cx, cy, cz, ax + (bx - ax) * s1, ay + (by - ay) * s1, pz)
		local f2 = discToPoint(cx, cy, cz, ax + (bx - ax) * s2, ay + (by - ay) * s2, pz)
		for _ = 1, 26 do
			if f1 < f2 then
				hi, s2, f2 = s2, s1, f1
				s1 = hi - GR * (hi - lo)
				f1 = discToPoint(cx, cy, cz, ax + (bx - ax) * s1, ay + (by - ay) * s1, pz)
			else
				lo, s1, f1 = s1, s2, f2
				s2 = lo + GR * (hi - lo)
				f2 = discToPoint(cx, cy, cz, ax + (bx - ax) * s2, ay + (by - ay) * s2, pz)
			end
		end
		local s = (lo + hi) / 2
		px, py = ax + (bx - ax) * s, ay + (by - ay) * s
	end
	local d, nx, ny, nz = discToPoint(cx, cy, cz, px, py, pz)
	return d - radius, nx, ny, nz
end

-- A flat net side at z = zs. The puck is treated as its bounding box here (exact while the
-- puck is beside the side, slightly early only right at the side's edges).
local function sideGap(zs: number, cx: number, cy: number, cz: number)
	local oz = cz - zs
	local sz = if oz < 0 then -1 else 1
	local gz = math.abs(oz) - PUCK_R - NET
	-- Signed distance from (cx, cy) to the grown side outline.
	local inside, best, bnx, bny = true, -math.huge, 0, 0
	for _, e in SIDE_EDGES do
		local s = e.nx * cx + e.ny * cy - e.off
		if s > 0 then
			inside = false
		end
		if s > best then
			best, bnx, bny = s, e.nx, e.ny
		end
	end
	if inside then
		if gz >= best then
			return gz, 0, 0, sz -- beside the side (or pushed into it from the side)
		end
		return best, bnx, bny, 0 -- inside it, nearest way out is over an edge
	end
	-- Outside the outline: nearest point on its edges.
	local g2, qx, qy = math.huge, 0, 0
	for _, e in SIDE_EDGES do
		local ex, ey = e.bx - e.ax, e.by - e.ay
		local t = math.clamp(((cx - e.ax) * ex + (cy - e.ay) * ey) / (ex * ex + ey * ey), 0, 1)
		local x, y = e.ax + ex * t, e.ay + ey * t
		local dd = (cx - x) * (cx - x) + (cy - y) * (cy - y)
		if dd < g2 then
			g2, qx, qy = dd, x, y
		end
	end
	g2 = math.sqrt(g2)
	local gzp = math.max(gz, 0)
	local d = math.sqrt(g2 * g2 + gzp * gzp)
	return d, (cx - qx) / d, (cy - qy) / d, sz * gzp / d
end

type Piece = {
	name: string,
	gap: (cx: number, cy: number, cz: number) -> (number, number, number, number),
	restitution: number, -- soft hits
	restitutionHard: number, -- hard hits (Config.Goal.FrameHardSpeedFull and up)
	friction: number,
}

local PIECES: { Piece } = {
	{
		name = "PostLeft",
		gap = function(cx, cy, cz)
			return postGap(0, -W, cx, cy, cz)
		end,
		restitution = G.FrameRestitution,
		restitutionHard = G.FrameRestitutionHard,
		friction = G.FrameFriction,
	},
	{
		name = "PostRight",
		gap = function(cx, cy, cz)
			return postGap(0, W, cx, cy, cz)
		end,
		restitution = G.FrameRestitution,
		restitutionHard = G.FrameRestitutionHard,
		friction = G.FrameFriction,
	},
	{
		name = "Crossbar",
		gap = function(cx, cy, cz)
			return sheetGap(0, TOP, 0, TOP, BAR, cx, cy, cz)
		end,
		restitution = G.FrameRestitution,
		restitutionHard = G.FrameRestitutionHard,
		friction = G.FrameFriction,
	},
	{
		name = "NetTop",
		gap = function(cx, cy, cz)
			return sheetGap(BAR, TOP, DT, TOP, NET, cx, cy, cz)
		end,
		restitution = G.NetRestitution,
		restitutionHard = G.NetRestitution,
		friction = G.NetFriction,
	},
	{
		name = "NetBack",
		gap = function(cx, cy, cz)
			return sheetGap(DT, TOP, DB, 0, NET, cx, cy, cz)
		end,
		restitution = G.NetRestitution,
		restitutionHard = G.NetRestitution,
		friction = G.NetFriction,
	},
	{
		name = "NetSideLeft",
		gap = function(cx, cy, cz)
			return sideGap(-W, cx, cy, cz)
		end,
		restitution = G.NetRestitution,
		restitutionHard = G.NetRestitution,
		friction = G.NetFriction,
	},
	{
		name = "NetSideRight",
		gap = function(cx, cy, cz)
			return sideGap(W, cx, cy, cz)
		end,
		restitution = G.NetRestitution,
		restitutionHard = G.NetRestitution,
		friction = G.NetFriction,
	},
}

-- Goal-space box the puck's center must be in to touch anything.
local BOX_MIN = Vector3.new(-BAR - PUCK_R - SKIN, -math.huge, -W - BAR - PUCK_R - SKIN)
local BOX_MAX = Vector3.new(DB + NET + PUCK_R + SKIN, TOP + BAR + PUCK_H + SKIN, W + BAR + PUCK_R + SKIN)

local live = table.create(#PIECES, true)

-- The name to report when the puck touches several pieces in one step: a post or the
-- crossbar wins over the net behind it (for the post sound).
local function hitNameOf(old: string?, new: string): string
	return if old and string.sub(old, 1, 3) ~= "Net" then old else new
end

-- Sweep the puck from s to e (goal space) this step, ending with velocity vel.
local function sweepLocal(s: Vector3, e: Vector3, vel: Vector3, dt: number): (Vector3, Vector3, boolean, string?)
	local hit, hitName = false, nil
	local pos = s
	local disp = e - s
	-- Started inside a piece (a skater shoved it there): move out first.
	for _, piece in PIECES do
		local g, nx, ny, nz = piece.gap(pos.X, pos.Y, pos.Z)
		if g < 0 then
			local n = Vector3.new(nx, ny, nz)
			pos += n * (SKIN - g)
			local vn = vel:Dot(n)
			if vn < 0 then
				vel -= n * vn
			end
			disp = vel * dt
			hit, hitName = true, hitNameOf(hitName, piece.name)
		end
	end
	local rem = 1 -- share of the step still to move
	for _ = 1, MAX_LEGS do
		local len = disp.Magnitude
		if len < 1e-6 then
			break
		end
		local u = disp / len
		for k = 1, #PIECES do
			live[k] = true
		end
		local t = 0
		local contact: Piece? = nil
		local cn = Vector3.zero
		for _ = 1, MAX_ITERS do
			local p = pos + u * t
			local step = math.huge
			for k, piece in PIECES do
				if live[k] then
					local g, nx, ny, nz = piece.gap(p.X, p.Y, p.Z)
					local rate = u.X * nx + u.Y * ny + u.Z * nz -- gap change per stud moved
					if rate >= 0 then
						live[k] = false -- moving away: along this straight path its gap only grows
					elseif g < SKIN then
						contact, cn = piece, Vector3.new(nx, ny, nz)
						break
					else
						step = math.min(step, (g - SKIN / 2) / -rate)
					end
				end
			end
			if contact or t + step >= len then
				if not contact then
					t = len
				end
				break
			end
			t += step
		end
		pos += u * t
		if not contact then
			rem = 0
			break
		end
		hit, hitName = true, hitNameOf(hitName, contact.name)
		rem *= 1 - t / len
		local vn = vel:Dot(cn)
		if vn < 0 then
			-- Bounce (none on a gentle touch, as on the boards), then friction along the surface.
			local fade = math.clamp((-vn - R.BounceMinSpeed) / (R.BounceFullSpeed - R.BounceMinSpeed), 0, 1)
			-- Harder hits bounce back a smaller share (a real puck loses more on a hard hit).
			local hard = math.clamp((-vn - G.FrameHardSpeedStart) / (G.FrameHardSpeedFull - G.FrameHardSpeedStart), 0, 1)
			local e = contact.restitution + (contact.restitutionHard - contact.restitution) * hard
			local jn = -(1 + e * fade) * vn
			vel += cn * jn
			local vt = vel - cn * vel:Dot(cn)
			local vtm = vt.Magnitude
			if vtm > 1e-9 then
				vel -= vt * (math.min(contact.friction * jn, vtm) / vtm)
			end
		end
		disp = vel * (dt * rem)
		local dn = disp:Dot(cn)
		if dn < 0 then
			disp -= cn * dn -- the path still leaned into the piece (gravity): slide instead
		end
	end
	return pos, vel, hit, hitName
end

local PuckGoal = {}

-- Exposed for tests and debug tools: the pieces and their gaps, in goal space.
PuckGoal.Pieces = PIECES
PuckGoal.Goals = GOALS

-- Goal check (docs/MATCH_PLAN.md §2.2): is the whole puck past the goal line, between the
-- posts, under the crossbar and inside the net? Returns the index into PuckGoal.Goals
-- (1 = east goal at +X, 2 = west goal at -X), or nil. The posts' far edge (BAR past the
-- line) counts as the line's far edge. "Inside" uses the same outline as the net pieces,
-- so a puck lying on the outside of the sloped back never counts.
function PuckGoal.goalAt(pos: Vector3): number?
	for i, goal in GOALS do
		local x = (pos.X - goal.x) * goal.sign
		local y = pos.Y - R.IceY
		if x > BAR + PUCK_R and x < DB and math.abs(pos.Z - R.Center.Z) < G.Width / 2 and y < G.Height then
			-- Under the back slope (it runs from the top's end at DT down to the ice at DB).
			if x <= DT or y < TOP * (DB - x) / (DB - DT) then
				return i
			end
		end
	end
	return nil
end

-- The puck moves from startPos to endPos this step (world space) and ends with velocity
-- endVel. If that path touches a goal, returns the corrected end position and velocity and
-- true (plus the name of the piece hit, see hitNameOf); otherwise returns the inputs and false.
function PuckGoal.sweep(startPos: Vector3, endPos: Vector3, endVel: Vector3, dt: number): (Vector3, Vector3, boolean, string?)
	if not G.Enabled then
		return endPos, endVel, false, nil
	end
	for _, goal in GOALS do
		local gx, sg = goal.x, goal.sign
		local s = Vector3.new((startPos.X - gx) * sg, startPos.Y - R.IceY, startPos.Z - R.Center.Z)
		local e = Vector3.new((endPos.X - gx) * sg, endPos.Y - R.IceY, endPos.Z - R.Center.Z)
		local lo, hi = s:Min(e), s:Max(e)
		if hi.X >= BOX_MIN.X and lo.X <= BOX_MAX.X and hi.Z >= BOX_MIN.Z and lo.Z <= BOX_MAX.Z and lo.Y <= BOX_MAX.Y then
			local v = Vector3.new(endVel.X * sg, endVel.Y, endVel.Z)
			local p, nv, hit, name = sweepLocal(s, e, v, dt)
			if hit then
				return Vector3.new(gx + p.X * sg, p.Y + R.IceY, p.Z + R.Center.Z), Vector3.new(nv.X * sg, nv.Y, nv.Z), true, name
			end
		end
	end
	return endPos, endVel, false, nil
end

return PuckGoal
