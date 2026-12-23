--!strict
-- StickStick: sticks against sticks, one 60 Hz step (STICK_DESIGN.md §14.15).
--
-- Runs between StickSim.plan and StickSim.finish, on the planned end-of-step poses of every
-- stick. Where two sticks would overlap, they are pushed apart along the contact:
--   * sideways it's a block, half each;
--   * from underneath it's a lift: the stick on top takes Config.Stick.LiftPushShare of the
--     push and the one under it the rest, so the lifted player still pushes back;
--   * a lifted stick's blade never goes higher than LiftMaxHeight above the ice, and a
--     stick pushed into the ice stops there; the other stick then takes the rest;
--   * a goalie's stick gives way sideways only (GoalieStickShare) and swings back by itself;
--     it can't be lifted: the skater's stick takes all of a push from underneath.
-- A push moves the whole stick as one piece, turning it around its hands (the part along
-- the stick moves it straight), so blade and shaft never come apart. Bodies never move.
--
-- Each stick is two rounded shapes: the blade as a slab (its long edge line with its height
-- and thickness, so two upright blades side by side always push sideways, and only a blade
-- really under another pushes it up) and the shaft from heel to butt as a bar. Every pass
-- follows both sticks through the whole step in small slices, so a fast sweep can't pass
-- through another stick.
-- No state is kept between steps, and the skaters are visited in the fixed skater order,
-- so every machine gets the same result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local StickSim = require(script.Parent.StickSim)

local S = Config.Stick
local R = S.Reach

local HALF_LEN = S.BladeSize.X / 2
local BLADE_R = S.BladeSize.Z / 2 -- the blade's half thickness (rounded)
local BLADE_H = S.BladeSize.Y / 2 - BLADE_R -- half the blade's height, less the rounding
local STICK_LEN = R.StickLength
local ICE_Y = Config.Rink.IceY
-- The blade's 8 corners, for its lowest point.
local CORNERS: { Vector3 } = {}
for _, sx in { -1, 1 } do
	for _, sy in { -1, 1 } do
		for _, sz in { -1, 1 } do
			table.insert(CORNERS, Vector3.new(sx * HALF_LEN, sy * S.BladeSize.Y / 2, sz * BLADE_R))
		end
	end
end

local StickStick = {}

-- Test readout: set workspace attribute StickContactDebug to print every contact (server).
local isServer = game:GetService("RunService"):IsServer()
local function DEBUG_ON(): boolean
	return isServer and workspace:GetAttribute("StickContactDebug") == true
end

local NBARS = 2
-- One stick's shapes: center line a[i]-b[i], rounded by r[i], and spread h[i] each way
-- along e[i] (the blade's height; 0 for the shaft).
type Bars = { a: { Vector3 }, b: { Vector3 }, e: { Vector3 }, h: { number }, r: { number } }

local function newBars(): Bars
	return {
		a = table.create(NBARS, Vector3.zero),
		b = table.create(NBARS, Vector3.zero),
		e = table.create(NBARS, Vector3.yAxis),
		h = { BLADE_H, 0 },
		r = { BLADE_R, 0 },
	}
end

local function fillBars(bars: Bars, bladeCF: CFrame, heel: Vector3, dir: Vector3)
	bars.a[1] = bladeCF:PointToWorldSpace(Vector3.new(-HALF_LEN, 0, 0))
	bars.b[1] = bladeCF:PointToWorldSpace(Vector3.new(HALF_LEN, 0, 0))
	bars.e[1] = bladeCF.UpVector
	bars.a[2] = heel
	bars.b[2] = heel + dir * STICK_LEN
	bars.r[2] = S.StickContactRadius
end

-- Closest points of segments p1-q1 and p2-q2 (Ericson, Real-Time Collision Detection 5.1.9):
-- parameters s, t in [0, 1].
local function closestParams(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3): (number, number)
	local d1, d2, r = q1 - p1, q2 - p2, p1 - p2
	local a, e, f = d1:Dot(d1), d2:Dot(d2), d2:Dot(r)
	local s, t
	if a <= 1e-9 and e <= 1e-9 then
		return 0, 0
	end
	if a <= 1e-9 then
		return 0, math.clamp(f / e, 0, 1)
	end
	local c = d1:Dot(r)
	if e <= 1e-9 then
		return math.clamp(-c / a, 0, 1), 0
	end
	local b = d1:Dot(d2)
	local denom = a * e - b * b
	s = if denom > 1e-9 then math.clamp((b * f - c * e) / denom, 0, 1) else 0
	t = (b * s + f) / e
	if t < 0 then
		t = 0
		s = math.clamp(-c / a, 0, 1)
	elseif t > 1 then
		t = 1
		s = math.clamp((b - c) / a, 0, 1)
	end
	return s, t
end

-- Parameter (0..1) of the point of segment p-q nearest to x.
local function projectParam(p: Vector3, q: Vector3, x: Vector3): number
	local d = q - p
	local dd = d:Dot(d)
	return if dd > 1e-9 then math.clamp((x - p):Dot(d) / dd, 0, 1) else 0
end

-- Per-stick working data, reused every step (overwritten before it's read).
type Stick = {
	rec: any,
	movable: boolean, -- false = a goalie's: only its GoalieStickShare of a sideways push
	start: Bars, -- where the stick is now
	finish: Bars, -- its planned end pose (updated as it's pushed)
	hands: Vector3,
	center: Vector3,
	reach: number, -- bounding radius around center, covering the whole move
}
local pool: { Stick } = {}

local function lowest(cf: CFrame): number
	local y = math.huge
	for _, c in CORNERS do
		y = math.min(y, cf:PointToWorldSpace(c).Y)
	end
	return y
end

local function refresh(st: Stick)
	local heel, dir, hands = StickSim.planLine(st.rec)
	fillBars(st.finish, st.rec.plan.bladeNext, heel, dir)
	st.hands = hands
end

-- The rigid move that carries point p by d: turn around the hands for the part of d across
-- the stick, slide for the part along it.
local function moveFor(st: Stick, p: Vector3, d: Vector3): CFrame
	local r = p - st.hands
	local rr = r:Dot(r)
	if rr < 1e-6 then
		return CFrame.new(d)
	end
	local along = r * (d:Dot(r) / rr)
	local across = d - along
	local m = CFrame.new(along)
	local am = across.Magnitude
	if am > 1e-7 then
		local axis = r:Cross(across)
		if axis.Magnitude > 1e-9 then
			local angle = math.min(am / math.sqrt(rr), S.StickContactMaxTurn)
			local h = st.hands
			m = m * CFrame.new(h) * CFrame.fromAxisAngle(axis.Unit, angle) * CFrame.new(-h)
		end
	end
	return m
end

-- Push stick st so its point p moves by d. The ice and the lift cap only stop the up-down
-- part: a stick pushed sideways stays on the ice, one pushed down stops on it, one lifted
-- stops LiftMaxHeight above it. Returns the share of d that was made (0..1).
local function push(st: Stick, p: Vector3, d: Vector3): number
	local dd = d:Dot(d)
	if dd < 1e-12 then
		return 0
	end
	local plan = st.rec.plan
	local low0 = lowest(plan.bladeNext)
	local m = moveFor(st, p, d)
	local low1 = lowest(m * plan.bladeNext)
	local floor = ICE_Y + Config.StickObstacles.Margin
	-- A goalie's stick can't be lifted at all.
	local cap = if st.movable then math.max(ICE_Y + S.LiftMaxHeight, low0) else math.max(low0, floor)
	if low1 < floor then
		m = CFrame.new(0, floor - low1, 0) * m
	elseif low1 > cap then
		m = CFrame.new(0, cap - low1, 0) * m
	end
	local moved = m * p - p
	if moved:Dot(moved) > 1e-12 then
		StickSim.movePlan(st.rec, m)
		refresh(st)
	end
	return math.clamp(moved:Dot(d) / dd, 0, 1)
end

-- Move stick st sideways (flat, along dir's level part) far enough to undo amount of
-- overlap along dir: for a stick that can't move up or down any more.
local function slide(st: Stick, dir: Vector3, amount: number)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	local m = flat.Magnitude
	if m < 0.1 then
		return
	end
	StickSim.movePlan(st.rec, CFrame.new(flat / m * math.min(amount / m, 3 * amount)))
	refresh(st)
end

local function lerpBars(a: Bars, b: Bars, s: number, i: number): (Vector3, Vector3, Vector3)
	return a.a[i]:Lerp(b.a[i], s), a.b[i]:Lerp(b.b[i], s), a.e[i]:Lerp(b.e[i], s)
end

-- A point of a shape: u along its line, c along its spread axis, at slice s.
local function spotAt(from: Bars, to: Bars, s: number, i: number, u: number, c: number): Vector3
	local p, q, e = lerpBars(from, to, s, i)
	return p:Lerp(q, u) + e * c
end

-- Closest pair of shapes between sticks A and B at slice s (0 = now, 1 = planned end).
-- Returns the gap (negative = overlapping), the touching spot on each (shape, place along it,
-- place across its spread) and the normal (from B toward A).
local function closestAt(A: Stick, B: Stick, s: number): (number, number, number, number, number, number, number, Vector3)
	local best, bi, bj, bu, bv, bca, bcb, bn = math.huge, 1, 1, 0, 0, 0, 0, Vector3.yAxis
	for i = 1, NBARS do
		local pa, qa, ea = lerpBars(A.start, A.finish, s, i)
		local ha = A.start.h[i]
		for j = 1, NBARS do
			local pb, qb, eb = lerpBars(B.start, B.finish, s, j)
			local hb = B.start.h[j]
			local u, v = closestParams(pa, qa, pb, qb)
			local ma, mb = pa:Lerp(qa, u), pb:Lerp(qb, v)
			-- Each blade's surface can be anywhere across its height: move to the edge that's
			-- nearest, then find the nearest point of the other piece to that edge again (else
			-- a blade's edge against a sloped shaft gets a push that's too flat).
			local ca = -math.clamp((ma - mb):Dot(ea), -ha, ha)
			v = projectParam(pb, qb, ma + ea * ca)
			mb = pb:Lerp(qb, v)
			local cb = math.clamp((ma + ea * ca - mb):Dot(eb), -hb, hb)
			u = projectParam(pa, qa, mb + eb * cb)
			ma = pa:Lerp(qa, u)
			ca = -math.clamp((ma - mb - eb * cb):Dot(ea), -ha, ha)
			local g = ma + ea * ca - mb - eb * cb
			-- Two blades side by side (overlapping over most of their height): push only
			-- sideways. Without this, two pressed blades lean a hair, push each other a little
			-- up and one climbs over. A blade against a shaft keeps the shaft's real surface
			-- (it slopes, so a blade coming up under it pushes it up and back: a lift).
			local ya, yb = ha * math.abs(ea.Y) + A.start.r[i], hb * math.abs(eb.Y) + B.start.r[j]
			local overlap = math.min(ma.Y + ya, mb.Y + yb) - math.max(ma.Y - ya, mb.Y - yb)
			if ha > 0 and hb > 0 and overlap > S.StickContactSideOn * 2 * math.min(ya, yb) then
				local flat = Vector3.new(g.X, 0, g.Z)
				if flat:Dot(flat) < 1e-10 then
					flat = Vector3.new(ma.X - mb.X, 0, ma.Z - mb.Z)
				end
				g = flat
			end
			local dist = g.Magnitude
			local gap = dist - A.start.r[i] - B.start.r[j]
			if gap < best then
				best, bi, bj, bu, bv, bca, bcb = gap, i, j, u, v, ca, cb
				bn = if dist > 1e-6 then g / dist else Vector3.yAxis
			end
		end
	end
	return best, bi, bj, bu, bv, bca, bcb, bn
end

-- Separates one pair. Follows both sticks through the whole step (now -> planned end, with
-- any pushes so far), so a fast or turning stick can't cross another between frames, even
-- when the two were already pressed together.
-- report (sounds): told who touched, where, and how fast the two spots were closing (studs/s).
type Report = (a: Model, b: Model, at: Vector3, speed: number) -> ()
local function resolvePair(A: Stick, B: Stick, report: Report?)
	local d = A.center - B.center
	local reach = A.reach + B.reach
	if d:Dot(d) > reach * reach then
		return
	end
	-- Slices small enough that no shape can jump over another between two of them (heel,
	-- toe and butt: a turning stick moves most at its ends).
	local function moved(st: Stick): number
		return math.max(
			(st.finish.a[1] - st.start.a[1]).Magnitude,
			(st.finish.b[1] - st.start.b[1]).Magnitude,
			(st.finish.b[2] - st.start.b[2]).Magnitude
		)
	end
	local k = math.clamp(math.ceil((moved(A) + moved(B)) / S.StickContactSlice), 1, 16)
	local hit = false
	local _, i, j, u, v, ca, cb, n = closestAt(A, B, 0)
	for q = 1, k do
		local s = q / k
		local gap, i1, j1, u1, v1, ca1, cb1, n1 = closestAt(A, B, s)
		-- Overlapping, or the last pair crossed over between slices: it hit along the last
		-- normal seen before the overlap.
		local sep = (spotAt(A.start, A.finish, s, i, u, ca) - spotAt(B.start, B.finish, s, j, v, cb)):Dot(n)
		if gap < -1e-4 or sep < A.start.r[i] + B.start.r[j] - 1e-4 then
			hit = true
			break
		end
		i, j, u, v, ca, cb, n = i1, j1, u1, v1, ca1, cb1, n1
	end
	if not hit then
		return
	end
	-- How far the planned end poses overlap along that normal, at the same spots.
	local pA = spotAt(A.start, A.finish, 1, i, u, ca)
	local pB = spotAt(B.start, B.finish, 1, j, v, cb)
	local depth = A.start.r[i] + B.start.r[j] - (pA - pB):Dot(n)
	if depth <= 1e-5 then
		return
	end
	if report then
		local moveA = pA - spotAt(A.start, A.finish, 0, i, u, ca)
		local moveB = pB - spotAt(B.start, B.finish, 0, j, v, cb)
		report(A.rec.model, B.rec.model, pA, (moveB - moveA):Dot(n) * 60)
	end
	-- Who gives way: half each sideways; from underneath the stick on top takes
	-- LiftPushShare, blending in up to LiftUpAngle above flat. A goalie's stick takes
	-- GoalieStickShare sideways, fading to nothing from above or underneath.
	local up = math.clamp(math.abs(n.Y) / math.sin(math.rad(S.LiftUpAngle)), 0, 1)
	local top = 0.5 + (S.LiftPushShare - 0.5) * up
	local shareA = if n.Y >= 0 then top else 1 - top
	if not A.movable then
		shareA = S.GoalieStickShare * (1 - up)
	elseif not B.movable then
		shareA = 1 - S.GoalieStickShare * (1 - up)
	end
	if DEBUG_ON() then
		print(string.format("[stick] %s (shape %d) vs %s (shape %d): normal (%.2f, %.2f, %.2f) depth %.3f, %s takes %.2f",
			A.rec.model.Name, i, B.rec.model.Name, j, n.X, n.Y, n.Z, depth, A.rec.model.Name, shareA))
	end
	local fA = push(A, pA, n * (depth * shareA))
	local fB = push(B, pB, n * (-depth * (1 - shareA)))
	-- What one couldn't take (ice, the lift cap), the other takes.
	local rest = depth - fA * depth * shareA - fB * depth * (1 - shareA)
	if rest > 1e-4 then
		if fA < 1 and shareA > 0 and B.movable then
			rest -= rest * push(B, spotAt(B.start, B.finish, 1, j, v, cb), n * -rest)
		elseif fB < 1 and shareA < 1 and A.movable then
			rest -= rest * push(A, spotAt(A.start, A.finish, 1, i, u, ca), n * rest)
		end
	end
	-- Still stuck (wedged between the ice and a goalie's stick, or both sticks stopped):
	-- slide out sideways.
	if rest > 1e-4 then
		if A.movable and (fA < 1 or not B.movable) then
			slide(A, n, rest)
		elseif B.movable then
			slide(B, -n, rest)
		end
	end
end

-- recs: every skater in the fixed skater order, after StickSim.plan.
function StickStick.resolve(recs: { any }, report: Report?)
	if not S.StickContactEnabled then
		return
	end
	local count = 0
	for _, rec in recs do
		local plan = rec.plan
		if plan and plan.velocity then
			count += 1
			local st = pool[count]
			if not st then
				st = { rec = rec, movable = true, start = newBars(), finish = newBars(), hands = Vector3.zero, center = Vector3.zero, reach = 0 }
				pool[count] = st
			end
			st.rec = rec
			st.movable = not rec.goalie
			local shaft: BasePart = rec.shaft
			local dir = shaft.CFrame.LookVector
			fillBars(st.start, rec.blade.CFrame, shaft.Position - dir * (S.ShaftLength / 2), dir)
			refresh(st)
			-- A sphere around the whole stick through the whole step.
			local c0 = (st.start.a[1] + st.start.b[2]) / 2
			local c1 = (st.finish.a[1] + st.finish.b[2]) / 2
			st.center = (c0 + c1) / 2
			st.reach = STICK_LEN / 2 + HALF_LEN + (c1 - c0).Magnitude / 2 + 0.5
		end
	end
	for _ = 1, S.StickContactPasses do
		for a = 1, count - 1 do
			for b = a + 1, count do
				local A, B = pool[a], pool[b]
				if A.movable or B.movable then
					resolvePair(A, B, report)
				end
			end
		end
	end
end

return StickStick
