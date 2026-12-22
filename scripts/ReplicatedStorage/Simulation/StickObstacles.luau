--!strict
-- StickObstacles: keeps the blade out of the boards, glass, ice and goals, one 60 Hz step
-- (docs/STICK_DESIGN.md §14).
--
-- Roblox does not collide sticks with the rink (collision pair Sticks x Rink is off).
-- StickSim works out where the blade would be at the end of the step (bladeNext); this
-- module tests that move and moves the end pose back out of anything it would end up in.
-- It only ever moves the blade (a translation, the turn is kept), and only by what's
-- needed, so motion along a wall is kept: the blade slides along the boards and posts.
-- StickSim then sets the blade's velocity to the move it really makes, so the puck contact
-- (StickPuckContact) sees the real blade: one stopped by the boards pushes with speed 0.
-- Client and server run the same math on the same state, so they agree.
--
-- Obstacles:
--   * Boards and glass: the rink outline from PuckRink, with no top (like the puck's wall).
--     The rink is convex, so only the blade's 8 corners can reach it, and only the end
--     pose needs testing (the outside counts as wall all the way out).
--   * Ice: no corner below the ice.
--   * Goals (built from Config.Goal like PuckGoal): posts, crossbar and the net's edges as
--     round bars, and the net's top, back and sides as thin panels. A blade corner may never
--     cross a panel from one side to the other. Bars are thin, so near one the move is tested
--     in small sub-steps, with test points spread along the blade.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local PuckRink = require(script.Parent.PuckRink)

local O = Config.StickObstacles
local R = Config.Rink
local G = Config.Goal
local S = Config.Stick

local MARGIN = O.Margin
local PUCK_R = Config.Puck.Radius
local ICE_Y = R.IceY

-- Blade test points in the blade's frame.
local HX, HY, HZ = S.BladeSize.X / 2, S.BladeSize.Y / 2, S.BladeSize.Z / 2
local CORNERS: { Vector3 } = {}
for _, sx in { -1, 1 } do
	for _, sy in { -1, 1 } do
		for _, sz in { -1, 1 } do
			table.insert(CORNERS, Vector3.new(sx * HX, sy * HY, sz * HZ))
		end
	end
end
-- Goals, near a bar: rows along the blade's length on both faces, at its bottom, middle and
-- top edge, close enough together that a post or the crossbar can't pass between two of them.
local POINTS: { Vector3 } = {}
local ALONG = math.max(2, math.ceil(S.BladeSize.X / O.PointSpacing) + 1)
for i = 0, ALONG - 1 do
	local x = -HX + 2 * HX * i / (ALONG - 1)
	for _, y in { -HY, 0, HY } do
		for _, z in { -HZ, HZ } do
			table.insert(POINTS, Vector3.new(x, y, z))
		end
	end
end
local NPOINTS = #POINTS

-- ===== Goals, in goal space (as PuckGoal): x = behind the goal line (into the net),
-- y = above the ice, z = across the mouth. =====
local BAR = G.BarRadius
local NET = G.NetThickness / 2
local W = G.Width / 2 + BAR -- post centers; the net's sides hang from them
local TOP = G.Height + BAR -- crossbar center; the net's top runs back from it
local DT = G.TopDepth
local DB = G.BaseDepth

local GOALS = {
	{ x = R.Center.X + (R.HalfLength - G.LineFromEnd), sign = 1 },
	{ x = R.Center.X - (R.HalfLength - G.LineFromEnd), sign = -1 },
}

-- How far back the sloped back of the net is at height y.
local function backX(y: number): number
	return DB - (DB - DT) * math.clamp(y / TOP, 0, 1)
end

-- Panels: a plane (unit normal n, offset off: signed distance = n.p - off, positive on the
-- outside of the net) and the part of it the net covers.
type Panel = { n: Vector3, off: number, covers: (p: Vector3) -> boolean }
local BACK_N = Vector3.new(TOP, DB - DT, 0).Unit -- outward: behind and above the sloped back
local PANELS: { Panel } = {
	{ -- right side (+z)
		n = Vector3.zAxis,
		off = W,
		covers = function(p)
			return p.X >= -MARGIN and p.X <= backX(p.Y) + MARGIN and p.Y >= -MARGIN and p.Y <= TOP + MARGIN
		end,
	},
	{ -- left side (-z)
		n = -Vector3.zAxis,
		off = W,
		covers = function(p)
			return p.X >= -MARGIN and p.X <= backX(p.Y) + MARGIN and p.Y >= -MARGIN and p.Y <= TOP + MARGIN
		end,
	},
	{ -- top
		n = Vector3.yAxis,
		off = TOP,
		covers = function(p)
			return p.X >= -MARGIN and p.X <= DT + MARGIN and math.abs(p.Z) <= W + MARGIN
		end,
	},
	{ -- back (sloped)
		n = BACK_N,
		off = BACK_N.X * DB,
		covers = function(p)
			return p.Y >= -MARGIN and p.Y <= TOP + MARGIN and math.abs(p.Z) <= W + MARGIN
		end,
	},
}
local PANEL_HALF = NET + MARGIN

-- Bars (posts, crossbar, and the net's back corner edges) as segments with a radius. Every
-- edge of every panel is either a bar or on the ice, so a blade can only reach a panel's
-- middle across its face, where the blade's corners are what touches first.
type Bar = { a: Vector3, b: Vector3, r: number }
local BAR_R = BAR + MARGIN
-- The net's edges: a little thicker than the net, so they can't slip between two test points.
local EDGE_R = NET + MARGIN + 0.03
local BARS: { Bar } = {
	{ a = Vector3.new(0, 0, W), b = Vector3.new(0, TOP, W), r = BAR_R }, -- posts
	{ a = Vector3.new(0, 0, -W), b = Vector3.new(0, TOP, -W), r = BAR_R },
	{ a = Vector3.new(0, TOP, -W), b = Vector3.new(0, TOP, W), r = BAR_R }, -- crossbar
	{ a = Vector3.new(DB, 0, W), b = Vector3.new(DT, TOP, W), r = EDGE_R }, -- back corners
	{ a = Vector3.new(DB, 0, -W), b = Vector3.new(DT, TOP, -W), r = EDGE_R },
	{ a = Vector3.new(DT, TOP, -W), b = Vector3.new(DT, TOP, W), r = EDGE_R }, -- top back edge
}
-- A bar counts as near (dense points, fine sub-steps) within this of the blade's center.
local BAR_NEAR = HX + BAR + 0.3

-- A blade near a goal: its center within this of the goal's box (goal space).
local NEAR = 2.5

local function toGoal(goal: any, p: Vector3): Vector3
	return Vector3.new((p.X - goal.x) * goal.sign, p.Y - ICE_Y, p.Z - R.Center.Z)
end
-- A direction from goal space to world space.
local function dirToWorld(goal: any, v: Vector3): Vector3
	return Vector3.new(v.X * goal.sign, v.Y, v.Z)
end

local function nearGoal(goal: any, center: Vector3): boolean
	local c = toGoal(goal, center)
	return c.X > -NEAR and c.X < DB + NEAR and math.abs(c.Z) < W + NEAR and c.Y < TOP + NEAR
end

local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

-- Scratch arrays: test points in goal space at the previous sub-step and now. Corners for
-- the panels and the ice; the dense points only while a bar is near.
local NCORNERS = #CORNERS
local prevC: { Vector3 } = table.create(NCORNERS, Vector3.zero)
local nowC: { Vector3 } = table.create(NCORNERS, Vector3.zero)
local nowP: { Vector3 } = table.create(NPOINTS, Vector3.zero)
local nearBars: { Bar } = {}

local function fill(goal: any, cf: CFrame, local_: { Vector3 }, into: { Vector3 }, offset: Vector3)
	for i = 1, #local_ do
		into[i] = toGoal(goal, cf:PointToWorldSpace(local_[i])) + offset
	end
end

-- One pass of one sub-step against one goal: the push (goal space, added to `push`) that
-- takes the blade out of the goal's pieces and the ice, given where each corner was
-- before (prevC).
local function goalPass(push: Vector3): Vector3
	-- Panels: a corner may not end inside a panel's slab, nor on its other side, if it was
	-- on this side before. Each panel's largest push wins; panels add up.
	for _, panel in PANELS do
		local need = 0
		for i = 1, NCORNERS do
			local p = nowC[i] + push
			if panel.covers(p) then
				local sNow = panel.n:Dot(p) - panel.off
				local sPrev = panel.n:Dot(prevC[i]) - panel.off
				if sPrev >= 0 then
					-- Was outside the net here: stay at least PANEL_HALF outside.
					if sNow < PANEL_HALF then
						need = math.max(need, PANEL_HALF - sNow)
					end
				elseif sNow > -PANEL_HALF then
					-- Was inside: stay at least PANEL_HALF inside (need counts negative).
					need = math.min(need, -PANEL_HALF - sNow)
				end
			end
		end
		if need ~= 0 then
			push += panel.n * need
		end
	end
	-- Bars: no point inside a bar. Push along the direction from the bar to the deepest point.
	for _, bar in nearBars do
		local deepest, dir = 0, Vector3.zero
		local ab = bar.b - bar.a
		local len2 = ab:Dot(ab)
		for i = 1, NPOINTS do
			local p = nowP[i] + push
			local t = math.clamp((p - bar.a):Dot(ab) / len2, 0, 1)
			local off = p - (bar.a + ab * t)
			local d = off.Magnitude
			if d < bar.r then
				local depth = bar.r - d
				if depth > deepest then
					deepest = depth
					-- Exactly on the bar's axis: push straight out of the net's front.
					dir = if d > 1e-6 then off / d else -Vector3.xAxis
				end
			end
		end
		if deepest > 0 then
			push += dir * deepest
		end
	end
	-- Ice (goal space y = 0): the net's sloped back and the ice make a wedge, so they are
	-- solved together here, not one after the other.
	local lowest = math.huge
	for i = 1, NCORNERS do
		lowest = math.min(lowest, nowC[i].Y + push.Y)
	end
	if lowest < MARGIN then
		push += Vector3.new(0, MARGIN - lowest, 0)
	end
	return push
end

-- A piece's push can put the blade into another piece (a post next to the side net, the
-- ice under the sloped back), so repeat the passes until they agree.
local PASSES = 4
local function goalPush(): Vector3
	local push = Vector3.zero
	for _ = 1, PASSES do
		local nextPush = goalPass(push)
		local settled = (nextPush - push).Magnitude < 1e-5
		push = nextPush
		if settled then
			break
		end
	end
	return push
end

-- Against one goal: test the move from cf0 to cf1 in sub-steps (small ones while a bar is
-- near, since bars are thin; the panels' crossing test doesn't depend on step size, but a
-- curved move is followed better in a few steps). Returns the world translation to add to cf1.
local function resolveGoal(goal: any, cf0: CFrame, cf1: CFrame): Vector3
	local _, angle = (cf1.Rotation * cf0.Rotation:Inverse()):ToAxisAngle()
	if angle > math.pi then
		angle = 2 * math.pi - angle
	end
	local travel = (cf1.Position - cf0.Position).Magnitude + math.abs(angle) * HX
	local c0, c1 = toGoal(goal, cf0.Position), toGoal(goal, cf1.Position)
	table.clear(nearBars)
	for _, bar in BARS do
		if math.min(segmentDistance(c0, bar.a, bar.b), segmentDistance(c1, bar.a, bar.b)) < BAR_NEAR + travel then
			table.insert(nearBars, bar)
		end
	end
	local stepTravel = if #nearBars > 0 then O.SubstepTravel else O.PanelSubstepTravel
	local n = math.clamp(math.ceil(travel / stepTravel), 1, O.MaxSubsteps)
	local offset = Vector3.zero -- goal space
	fill(goal, cf0, CORNERS, prevC, offset)
	for k = 1, n do
		local cf = cf0:Lerp(cf1, k / n)
		fill(goal, cf, CORNERS, nowC, offset)
		if #nearBars > 0 then
			fill(goal, cf, POINTS, nowP, offset)
		end
		local push = goalPush()
		offset += push
		for i = 1, NCORNERS do
			prevC[i] = nowC[i] + push
		end
	end
	return dirToWorld(goal, offset)
end

-- Boards, glass and ice, on the end pose only. Returns the translation to add.
local function resolveRink(cf: CFrame): Vector3
	local offset = Vector3.zero
	-- Walls: up to 3 passes (in a rounded corner, corners can need different normals).
	for _ = 1, 3 do
		local worst, wx, wz = 0, 0, 0
		for _, c in CORNERS do
			local p = cf:PointToWorldSpace(c) + offset
			-- PuckRink measures to the outline moved in by the puck's radius; the boards are
			-- PUCK_R further out.
			local d = PuckRink.wallDistance(p.X, p.Z) - PUCK_R + MARGIN
			if d > worst then
				worst = d
				wx, wz = PuckRink.wallNormal(p.X, p.Z)
			end
		end
		if worst <= 0 then
			break
		end
		offset -= Vector3.new(wx, 0, wz) * worst
	end
	-- Ice.
	local lowest = math.huge
	for _, c in CORNERS do
		lowest = math.min(lowest, cf:PointToWorldSpace(c).Y)
	end
	local floor = ICE_Y + MARGIN
	if lowest < floor then
		offset += Vector3.new(0, floor - lowest, 0)
	end
	return offset
end

-- ===== Letting go of the net (§14.20) =====
-- The panels are one-way, and the stick is pulled straight at its target, so a blade in the
-- net would stay there when its player skates or sweeps past a post. When it's caught like
-- that, the goals stop blocking it until it's through.

-- How many studs of the segment p0-p1 (goal space) lie in the space inside the net.
local function lengthInNet(p0: Vector3, p1: Vector3): number
	local t0, t1 = 0, 1
	local function clip(s0: number, s1: number): boolean -- signed distances, inside = negative
		if s0 > 0 and s1 > 0 then
			return false
		end
		if s0 > 0 then
			t0 = math.max(t0, s0 / (s0 - s1))
		elseif s1 > 0 then
			t1 = math.min(t1, s0 / (s0 - s1))
		end
		return t0 < t1
	end
	if not clip(-p0.X, -p1.X) then
		return 0
	end
	for _, panel in PANELS do
		if not clip(panel.n:Dot(p0) - panel.off, panel.n:Dot(p1) - panel.off) then
			return 0
		end
	end
	return (t1 - t0) * (p1 - p0).Magnitude
end

local function inNet(p: Vector3): boolean
	if p.X <= 0 then
		return false
	end
	for _, panel in PANELS do
		if panel.n:Dot(p) >= panel.off then
			return false
		end
	end
	return true
end

-- blade = where it is now, stopped = where the goals would stop it this step.
local function caught(goal: any, blade: CFrame, stopped: CFrame, target: Vector3, body: Vector3): boolean
	local p, q, b = toGoal(goal, blade.Position), toGoal(goal, target), toGoal(goal, body)
	-- Reaching into the net from beside or behind it: never let through.
	if b.X > 0 and inNet(q) then
		return false
	end
	-- In the net: a corner is, or the blade runs through it (wrapped around a post, with the
	-- heel in front of the goal line and the toe outside).
	local heel = toGoal(goal, blade:PointToWorldSpace(Vector3.new(-HX, 0, 0)))
	local toe = toGoal(goal, blade:PointToWorldSpace(Vector3.new(HX, 0, 0)))
	local anyIn = lengthInNet(heel, toe) > 0.05
	fill(goal, blade, CORNERS, nowC, Vector3.zero)
	for i = 1, NCORNERS do
		anyIn = anyIn or inNet(nowC[i])
	end
	-- Already partly through a panel: finish going through.
	for _, panel in PANELS do
		local out, into = false, false
		for i = 1, NCORNERS do
			if panel.covers(nowC[i]) then
				if panel.n:Dot(nowC[i]) >= panel.off then
					out = true
				else
					into = true
				end
			end
		end
		if out and into then
			return true
		end
	end
	local gap = (target - blade.Position).Magnitude
	if gap <= O.LetGoGap then
		return false
	end
	if anyIn then
		if inNet(q) then
			return false
		end
		-- Straight out through the open front: the posts still count, unless the toe is hooked
		-- behind one (the blade gets no closer to its target).
		if q.X < 0 then
			local m = if p.X > 0 then p:Lerp(q, p.X / (p.X - q.X)) else p
			if math.abs(m.Z) < W and m.Y < TOP then
				return (target - stopped.Position).Magnitude > gap - O.LetGoProgress
			end
		end
		return true
	end
	-- Outside: only when the net is between the player and the blade, and the blade is wanted
	-- back on the player's own side. A blade poked at the net stays blocked, so nobody reaches
	-- through it.
	if inNet(q) then
		return false
	end
	return lengthInNet(Vector3.new(b.X, p.Y, b.Z), p) > O.LetGoDepth
		and lengthInNet(Vector3.new(b.X, q.Y, b.Z), q) < 0.1
end

local StickObstacles = {}

-- The blade moves from cf0 (now) to cf1 (end of the step) unless something is in the way.
-- Returns the end pose to use instead, or nil if the move is clear. noGoals: only the boards,
-- glass and ice (the net is letting go of the blade, see resolveOrLetGo).
function StickObstacles.resolve(cf0: CFrame, cf1: CFrame, noGoals: boolean?): CFrame?
	if not O.Enabled then
		return nil
	end
	-- Boards and ice first, so the goals test the move that is really made; then the rink
	-- once more, in case a goal's push reached into it (it can only be tiny: the goals stand
	-- well away from the boards).
	local offset = resolveRink(cf1)
	for _, goal in GOALS do
		if not noGoals and (nearGoal(goal, cf0.Position) or nearGoal(goal, cf1.Position)) then
			offset += resolveGoal(goal, cf0, cf1 + offset)
		end
	end
	offset += resolveRink(cf1 + offset)
	if offset.X == 0 and offset.Y == 0 and offset.Z == 0 then
		return nil
	end
	return cf1 + offset
end

-- resolve, for a blade pulled toward `target` by a player at `body`: if it's caught in or
-- behind a net, the net lets it through this step (second result true). Looks only at this
-- step's poses: nothing is kept between steps (rollback-safe).
function StickObstacles.resolveOrLetGo(cf0: CFrame, cf1: CFrame, target: Vector3, body: Vector3): (CFrame?, boolean)
	local fixed = StickObstacles.resolve(cf0, cf1)
	if O.Enabled and O.LetGo then
		for _, goal in GOALS do
			if nearGoal(goal, cf0.Position) and caught(goal, cf0, fixed or cf1, target, body) then
				return StickObstacles.resolve(cf0, cf1, true), true
			end
		end
	end
	return fixed, false
end

StickObstacles.POINTS = POINTS -- tests and debug tools

return StickObstacles
