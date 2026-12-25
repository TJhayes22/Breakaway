--!strict
-- GoalEffectDesigns (client only): what happens in each goal effect (GoalCosmetics, same ids).
-- GoalEffects runs them; its header explains goal space (-Z is out toward the skaters).
-- The big moment of each comes before 2.4 s, so it's always seen in the replay too.

local V = Vector3.new
local RGB = Color3.fromRGB
local at = CFrame.new
local WHITE = Color3.new(1, 1, 1)
local ICE = RGB(196, 230, 250)
local DEEP = RGB(96, 176, 236) -- ice that has to stand out against the rink's
local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder standing up

local function ease(t: number): number -- fast, then settling
	return 1 - (1 - math.clamp(t, 0, 1)) ^ 3
end
local function pop(t: number): number -- grows a little too far, then back
	t = math.clamp(t, 0, 1)
	return 1 + 2.7 * (t - 1) ^ 3 + 1.7 * (t - 1) ^ 2
end

-- Small bits of ice flying off a point.
local function chips(fx: any, p: Vector3, count: number, power: number, up: number)
	for _ = 1, fx:many(count) do
		local s = fx:num(0.1, 0.34)
		local cf = at(p + fx:any(0.3)) * CFrame.Angles(fx:num(0, 6), fx:num(0, 6), 0)
		local piece = fx:part(V(s, s * 0.6, s * 0.8), cf, ICE:Lerp(WHITE, fx:num(0.2, 0.9)), nil, 0.1)
		fx:throw({ piece }, cf, V(fx:num(-1, 1) * power, fx:num(0.4, 1) * up, fx:num(-1, 0.5) * power), fx:any(12), { half = s / 3 })
	end
end

local function drops(fx: any, p: Vector3, count: number, out: number, up: number, big: number)
	for _ = 1, fx:many(count) do
		local a = fx:num(0, 2 * math.pi)
		local s = fx:num(0.35, 1) * big
		local cf = at(p + V(math.cos(a), 0, math.sin(a)) * 0.6)
		local piece = fx:part(V(s, s * 1.25, s), cf, RGB(96, 172, 236):Lerp(WHITE, fx:num(0, 0.5)), "Egg", 0.2)
		local far = fx:num(0.35, 1) * out
		fx:throw({ piece }, cf, V(math.cos(a) * far, fx:num(0.45, 1) * up, math.sin(a) * far), Vector3.zero, { half = 0.02, bounce = 0, life = fx:num(0.7, 1.3) })
	end
end

local Designs = {}

-- ================================================================ Goal Horn
function Designs.goal_horn(fx: any)
	local top = V(0, 4.35, 0.1)
	fx:part(V(0.25, 1, 1), at(top) * FLAT, RGB(40, 44, 52), "Cylinder")
	fx:glow(V(0.85, 1.1, 0.85), at(top + V(0, 0.3, 0)), RGB(255, 24, 16), "Egg", 0.1)
	-- Two beams going round.
	local hub = fx:part(V(0.2, 0.2, 0.2), at(top + V(0, 0.45, 0)), WHITE, nil, 1)
	for _, way in { 1, -1 } do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		b.Position = V(way * 13, 1.5, 0) * fx.scale
		a.Parent, b.Parent = hub, hub
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a, b
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(RGB(255, 40, 24))
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Transparency = NumberSequence.new(0.35, 1)
		beam.Width0, beam.Width1 = 0.4 * fx.scale, 4.5 * fx.scale
		beam.Parent = hub
		local spot = Instance.new("SpotLight")
		spot.Face = if way == 1 then Enum.NormalId.Right else Enum.NormalId.Left
		spot.Color = RGB(255, 40, 30)
		spot.Brightness, spot.Range, spot.Angle = 3, 45 * fx.scale, 55
		spot.Parent = hub
	end
	fx:each(function(t)
		fx:move(hub, at(top + V(0, 0.45, 0)) * CFrame.Angles(0, t * 7.5, 0) * CFrame.Angles(0, 0, -0.06))
	end)
	-- Ice sprays up at the posts, three times.
	for i, t in { 0.02, 0.75, 1.5 } do
		fx:when(t, function()
			for _, x in { -3.4, 3.4 } do
				fx:puff(V(x, 0.1, -0.6), { color = RGB(232, 244, 252), count = 46, speed = 24, size = 1.7, up = 1, spread = 15, life = 1.1 })
				fx:puff(V(x, 0.1, -0.6), { color = WHITE, count = 16, speed = 27, size = 0.35, sparks = true, up = 1, spread = 18, life = 1.2 })
				chips(fx, V(x, 0.3, -0.7), 9 - i, 5, 17)
			end
			fx:sound("Pieces", 0.8 - i * 0.12, 1.1 + i * 0.05)
		end)
	end
end

-- ================================================================ Lost Hats
-- Each is built round (0, 0, 0), standing on the ice, looking toward -Z.
local FELT = { RGB(150, 92, 48), RGB(92, 58, 36), RGB(196, 160, 110), RGB(60, 62, 70) }
local BRIGHT = { RGB(40, 90, 200), RGB(205, 45, 45), RGB(240, 180, 40), RGB(38, 140, 90), RGB(236, 236, 240), RGB(120, 70, 170), RGB(240, 120, 40) }
local HATS: { (fx: any) -> { BasePart } } = {
	function(fx) -- cap
		local c = BRIGHT[fx.random:NextInteger(1, #BRIGHT)]
		return {
			fx:part(V(1.25, 1.15, 1.3), at(0, 0.26, 0), c, "Egg"),
			fx:part(V(1.1, 0.12, 1.25), at(0, 0.18, -0.72), c:Lerp(Color3.new(), 0.25), "Egg"),
			fx:part(V(0.2, 0.14, 0.2), at(0, 0.84, 0), WHITE, "Egg"),
		}
	end,
	function(fx) -- beanie
		local i = fx.random:NextInteger(1, #BRIGHT)
		local c = BRIGHT[i]
		return {
			fx:part(V(1.15, 1.35, 1.15), at(0, 0.42, 0), c, "Egg"),
			fx:part(V(0.4, 1.24, 1.24), at(0, 0.2, 0) * FLAT, BRIGHT[i % #BRIGHT + 1], "Cylinder"),
			fx:part(V(0.5, 0.5, 0.5), at(0, 1.2, 0), WHITE, "Ball"),
		}
	end,
	function(fx) -- top hat
		return {
			fx:part(V(0.1, 1.9, 1.9), at(0, 0.05, 0) * FLAT, RGB(24, 24, 30), "Cylinder"),
			fx:part(V(1.25, 1.15, 1.15), at(0, 0.7, 0) * FLAT, RGB(28, 28, 34), "Cylinder"),
			fx:part(V(0.25, 1.2, 1.2), at(0, 0.24, 0) * FLAT, RGB(190, 40, 50), "Cylinder"),
		}
	end,
	function(fx) -- cowboy hat
		local c = FELT[fx.random:NextInteger(1, #FELT)]
		return {
			fx:part(V(2.3, 0.16, 1.7), at(0, 0.1, 0), c, "Egg"),
			fx:part(V(0.4, 0.14, 1.4), at(-0.98, 0.22, 0) * CFrame.Angles(0, 0, -0.6), c, "Egg"),
			fx:part(V(0.4, 0.14, 1.4), at(0.98, 0.22, 0) * CFrame.Angles(0, 0, 0.6), c, "Egg"),
			fx:part(V(1, 1.5, 1.15), at(0, 0.3, 0), c, "Egg"),
			fx:part(V(0.16, 1.12, 1.12), at(0, 0.24, 0) * FLAT, c:Lerp(Color3.new(), 0.5), "Cylinder"),
		}
	end,
}
function Designs.lost_hats(fx: any)
	local GRAVITY = 24
	local function toss(kind: number, target: Vector3, from: Vector3)
		local parts = HATS[kind](fx)
		local time = fx:num(0.95, 1.2)
		local start = at(from) * CFrame.Angles(fx:num(-0.6, 0.6), fx:num(0, 6), fx:num(-0.6, 0.6))
		local v = (target - from) / time + V(0, GRAVITY * time / 2, 0)
		-- The parts were made round the origin: move them to where the throw starts.
		for _, p in parts do
			p.CFrame = fx:world(start) * fx:world(CFrame.identity):ToObjectSpace(p.CFrame)
		end
		fx:throw(parts, start, v, V(fx:num(-4, 4), fx:num(-9, 9), fx:num(-4, 4)), { gravity = GRAVITY, bounce = 0.22, half = 0.02, upright = true })
		fx:when(fx.t + time, function()
			fx:sound("Cloth", fx:num(0.5, 1), fx:num(0.7, 1))
		end)
	end
	local count = fx:many(34)
	for i = 1, count do
		fx:when(0.02 + 1.5 * ((i - 1) / count) ^ 1.15, function()
			local a = fx:num(0, 2 * math.pi)
			local far = fx:num(2, 7)
			local target = V(math.cos(a) * far, 0, -1.2 + math.sin(a) * far * 0.75)
			if i % 7 == 3 then -- on the net
				target = V(fx:num(-2.4, 2.4), 4.2, fx:num(0.4, 1.5))
			end
			local side = if fx.random:NextNumber() < 0.5 then -1 else 1
			local from = if i % 3 == 0 then V(fx:num(-9, 9), fx:num(8, 11), 11) else V(side * fx:num(10, 14), fx:num(7, 11), fx:num(-9, 5))
			toss((i - 1) % #HATS + 1, target, from)
		end)
	end
end

-- ================================================================ Popcorn Storm
function Designs.popcorn(fx: any)
	local CREAM, BUTTER, KERNEL = RGB(255, 247, 222), RGB(255, 214, 112), RGB(214, 140, 52)
	local function piece()
		local s = fx:num(1, 1.5)
		local p = V(fx:num(-5, 5), fx:num(9, 13), fx:num(-5.5, 3))
		local cf = at(p) * CFrame.Angles(fx:num(0, 6), fx:num(0, 6), fx:num(0, 6))
		local parts = {}
		for i, o in { V(-0.13, 0, 0), V(0.13, 0.05, 0.03), V(0, 0.02, 0.15) } do
			local d = s * (0.32 + 0.05 * i)
			table.insert(parts, fx:part(V(d, d, d), cf * at(o * s), if i == 2 then BUTTER else CREAM, "Ball"))
		end
		if fx.random:NextNumber() < 0.25 then
			table.insert(parts, fx:part(V(0.14, 0.14, 0.14), cf * at(0, -0.12, -0.05), KERNEL, "Ball"))
		end
		fx:throw(parts, cf, V(fx:num(-2, 2), fx:num(-10, -4), fx:num(-1.5, 1.5)), fx:any(9), { half = 0.17 * s, bounce = 0.42, gravity = 30 })
	end
	local total, made = fx:many(150), 0
	fx:each(function(t)
		local want = math.min(total, math.floor(total * math.clamp(t / 1.9, 0, 1) ^ 0.8))
		while made < want do
			made += 1
			piece()
		end
	end)
	-- Three empty boxes come down with it.
	for i, x in { -3.6, 0.8, 4 } do
		fx:when(0.15 + i * 0.4, function()
			local cf = at(x, 12, -2.4 - i * 0.4) * CFrame.Angles(2.4, i, 0.4)
			local parts = {}
			for k = 0, 4 do -- striped
				table.insert(parts, fx:part(V(0.28, 1.7, 1.2), cf * at((k - 2) * 0.28, 0, 0), if k % 2 == 0 then RGB(212, 40, 44) else RGB(248, 246, 240)))
			end
			for _, z in { -0.61, 0.61 } do
				table.insert(parts, fx:part(V(0.05, 0.85, 0.85), cf * at(0, 0.05, z) * CFrame.Angles(0, math.pi / 2, 0), RGB(255, 206, 70), "Cylinder"))
			end
			table.insert(parts, fx:part(V(1.25, 0.5, 1.1), cf * at(0, 0.85, 0), CREAM, "Egg"))
			fx:throw(parts, cf, V(fx:num(-1, 1), -4, 0), V(3, 1, 2), { half = 0.62, bounce = 0.35 })
		end)
	end
	fx:sound("Scatter", 1, 1.25)
	fx:when(0.7, function()
		fx:sound("Scatter", 1, 1.05)
	end)
	fx:when(1.3, function()
		fx:sound("Scatter", 0.7, 0.9)
	end)
end

-- ================================================================ The Roof Gave In
function Designs.roof(fx: any)
	local WATER = RGB(70, 150, 225)
	local NET = 4.3
	-- One drip ...
	local drip = fx:part(V(0.3, 0.45, 0.3), at(0.6, 13, 0.2), WATER, "Egg", 0.1)
	fx:each(function(t)
		if drip.Parent then
			local y = 13 - 40 * t * t / 2 - 4 * t
			if y < NET then
				drip:Destroy()
				fx:sound("Drip", 1, 1)
				drops(fx, V(0.6, NET, 0.2), 7, 2.5, 4, 0.16)
			else
				fx:move(drip, at(0.6, y, 0.2))
			end
		end
	end)
	-- ... a pause ... and then the rest: water, the tub it stood in, and some of the ceiling.
	local FALL, HIT = 0.88, 1.2
	local water: { { part: Part, x: number, z: number, up: number, d: number } } = {}
	local tub: { { part: BasePart, at: CFrame } } = {}
	fx:when(FALL, function()
		for i = 1, 30 do
			local d = fx:num(0.6, 1.35)
			table.insert(water, {
				part = fx:part(V(d, d * 4, d), at(0, 30, 0), WATER:Lerp(WHITE, fx:num(0, 0.6)), "Egg", 0.25),
				x = fx:num(-1.3, 1.3), z = fx:num(-0.7, 1.5), up = (i - 1) * 0.3, d = d,
			})
		end
		local WOOD, DARK, HOOP = RGB(166, 116, 70), RGB(140, 94, 56), RGB(120, 128, 140)
		local function add(size: Vector3, cf: CFrame, color: Color3, look: string?)
			table.insert(tub, { part = fx:part(size, at(0, 40, 0), color, look), at = cf })
		end
		for i = 1, 14 do -- upside down: the bottom is on top
			local a = i / 14 * 2 * math.pi
			add(V(0.86, 2, 0.16), CFrame.Angles(0, a, 0) * at(0, 1, -1.75) * CFrame.Angles(0.09, 0, 0), if i % 2 == 0 then WOOD else DARK)
		end
		add(V(0.14, 3.2, 3.2), at(0, 1.92, 0) * FLAT, DARK, "Cylinder")
		for _, h in { 0.4, 1.55 } do
			for i = 1, 14 do
				local a = (i + 0.5) / 14 * 2 * math.pi
				add(V(0.9, 0.16, 0.06), CFrame.Angles(0, a, 0) * at(0, h, -1.88 + (h - 1) * 0.09), HOOP)
			end
		end
		for i = 1, 6 do
			local cf = at(fx:num(-3.5, 3.5), 14 + i * 0.7, fx:num(-3, 1.5)) * CFrame.Angles(fx:num(0, 6), fx:num(0, 6), 0)
			local w = fx:num(0.9, 2)
			local tile = fx:part(V(w, 0.14, w * fx:num(0.6, 1)), cf, RGB(206, 208, 204):Lerp(RGB(150, 140, 120), fx:num(0, 0.6)))
			fx:throw({ tile }, cf, V(fx:num(-2, 2), -16, fx:num(-3, 0)), fx:any(7), { half = 0.08, bounce = 0.2 })
		end
	end)
	fx:each(function(t)
		if t < FALL then
			return
		end
		-- The water pours through, one lump after the other.
		for _, w in water do
			local y = NET + 11 * (HIT + w.up * 0.035 - t) / (HIT - FALL)
			local thin = math.clamp((y + 0.5) / 3, 0, 1)
			w.part.Transparency = if y < 0 then 1 else 0.25 + 0.4 * (1 - thin)
			local wide = w.d * (1 + (1 - thin) * 1.6)
			fx:move(w.part, at(w.x * (2 - thin), math.max(y, 0.2), w.z - (1 - thin) * 1.5), V(wide, w.d * (0.3 + 3.7 * thin), wide))
		end
		-- The tub: down on the net, one bounce, and it sits there askew.
		local land = HIT + 0.16
		local y, lean, spin
		if t < land then
			y, lean, spin = NET + 13 * (land - t) / 0.4, 0.25, (land - t) * 2
		else
			local s = t - land
			local up = if s < 0.5 then 1.7 * 4 * (s / 0.5) * (1 - s / 0.5) elseif s < 0.75 then 0.3 * 4 * ((s - 0.5) / 0.25) * (1 - (s - 0.5) / 0.25) else 0
			y, lean, spin = NET + up, 0.25 - 0.4 * ease(s / 0.55), -0.5 * ease(s / 0.7)
		end
		local cf = at(0.5, y - 0.05, 0.9) * CFrame.Angles(lean * 0.6, spin, lean)
		for _, piece in tub do
			fx:move(piece.part, cf * piece.at)
		end
	end)
	fx:when(HIT, function()
		fx:sound("Splash", 1.1, 0.9)
		fx:sound("Boom", 0.5, 1.2)
		drops(fx, V(0, NET, 0), 60, 14, 15, 0.5)
		fx:puff(V(0, NET, 0), { color = RGB(200, 228, 250), count = 70, speed = 26, size = 3, life = 0.9 })
	end)
	fx:when(HIT + 0.16, function()
		fx:sound("Tub", 1, 0.9)
	end)
	fx:when(HIT + 0.12, function()
		drops(fx, V(0, 0.2, -2), 56, 15, 12, 0.45)
		fx:puff(V(0, 0.4, -2), { color = RGB(210, 234, 250), count = 60, speed = 22, size = 2.6, life = 1, up = 1, spread = 70 })
		local puddles = {}
		for i, o in { V(0, 0.03, -2.2), V(-3.4, 0.035, -1.2), V(3.1, 0.04, -3), V(-1.4, 0.045, -4.4) } do
			puddles[i] = { p = fx:part(V(0.02, 0.1, 0.1), at(o) * FLAT, WATER:Lerp(WHITE, 0.25), "Cylinder", 0.45), o = o, d = ({ 9, 5, 5.6, 4.6 })[i] }
		end
		local began = fx.t
		fx:each(function(t)
			for i, d in puddles do
				local w = math.max(0.1, d.d * ease((t - began - i * 0.05) / 0.7))
				fx:move(d.p, at(d.o) * FLAT, V(0.02, w, w))
			end
		end)
	end)
	-- It keeps dripping off the crossbar.
	for i = 1, 12 do
		fx:when(HIT + 0.35 + i * 0.13, function()
			local cf = at(fx:num(-3, 3), 4.1, -0.15)
			local p = fx:part(V(0.16, 0.3, 0.16), cf, WATER:Lerp(WHITE, 0.3), "Egg", 0.15)
			fx:throw({ p }, cf, V(0, -1, 0), Vector3.zero, { half = 0.02, bounce = 0, life = 0.6 })
		end)
	end
end

-- ================================================================ Ice Fishing
function Designs.ice_fishing(fx: any)
	local HOLE_X, HOLE_Z, HOLE_D = 5.3, -1.4, 4
	local JUMP, AIR = 0.6, 1.2 -- when it leaps, and for how long
	-- Two holes, one on each side of the net.
	local function hole(x: number, t: number, power: number)
		local middle = V(x, 0, HOLE_Z)
		fx:when(t - 0.3, function() -- first it cracks
			fx:sound("Crack", 0.9, 1)
			for i = 1, 9 do
				local a = i / 9 * 2 * math.pi + fx:num(-0.25, 0.25)
				local long = fx:num(1.4, 2.9)
				local p = middle + V(math.cos(a), 0, math.sin(a)) * long / 2
				fx:part(V(long, 0.03, fx:num(0.05, 0.13)), at(p + V(0, 0.02, 0)) * CFrame.Angles(0, -a, 0), RGB(70, 120, 170))
			end
		end)
		fx:when(t, function()
			local rim = fx:part(V(0.05, 0.1, 0.1), at(middle) * FLAT, RGB(236, 246, 252), "Cylinder")
			local water = fx:part(V(0.05, 0.1, 0.1), at(middle) * FLAT, RGB(18, 52, 96), "Cylinder")
			fx:each(function(now)
				local d = HOLE_D * math.max(0.03, pop((now - t) / 0.22))
				fx:move(rim, at(middle + V(0, 0.02, 0)) * FLAT, V(0.05, d + 0.5, d + 0.5))
				fx:move(water, at(middle + V(0, 0.035, 0)) * FLAT, V(0.05, d, d))
			end)
			for i = 1, 13 do -- broken ice stands round the edge
				local a = i / 13 * 2 * math.pi
				local s = fx:num(0.5, 1)
				local slab = V(math.cos(a), 0, math.sin(a)) * (HOLE_D / 2 + 0.25)
				fx:part(V(0.24, s, s * 1.1), at(middle + slab) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, fx:num(-0.4, 0.4), -0.7), ICE:Lerp(WHITE, fx:num(0, 0.7)), nil, 0.12)
			end
			chips(fx, middle + V(0, 0.3, 0), 14, 7, 15 * power)
			drops(fx, middle + V(0, 0.2, 0), 26, 6, 17 * power, 0.55)
			fx:puff(middle + V(0, 0.2, 0), { color = RGB(214, 236, 250), count = 44, speed = 24 * power, size = 1.9, up = 1, spread = 24, life = 0.9 })
			fx:sound("Splash", 0.8 * power, 1.1)
		end)
	end
	hole(-HOLE_X, JUMP, 1)
	hole(HOLE_X, JUMP + AIR - 0.14, 1.1)

	-- The fish, nose first: each slice follows the one in front along the same arc over the net.
	local BACK, SIDE, BELLY = RGB(46, 104, 74), RGB(92, 156, 96), RGB(240, 236, 206)
	type Slice = { back: number, parts: { { part: BasePart, at: CFrame } } }
	local slices: { Slice } = {}
	local function slice(back: number): (Vector3, CFrame, Color3, string?) -> ()
		local s: Slice = { back = back, parts = {} }
		table.insert(slices, s)
		return function(size, cf, color, look)
			local p = fx:part(size, at(0, -40, 0), color, look or "Egg")
			table.insert(s.parts, { part = p, at = cf })
		end
	end
	local WIDE = { 0.95, 1.35, 1.6, 1.7, 1.65, 1.45, 1.15, 0.8, 0.5 }
	for i, w in WIDE do
		local add = slice((i - 1) * 0.72)
		add(V(w * 0.72, w * 1.05, 2.3), at(0, 0.06, 0), BACK)
		add(V(w * 0.76, w * 0.7, 2.2), at(0, -0.04 * w, 0), SIDE)
		add(V(w * 0.62, w * 0.6, 2.15), at(0, -0.24 * w, 0), BELLY)
		if i >= 2 and i <= 8 then -- spots
			for _, x in { -1, 1 } do
				add(V(0.1, 0.24, 0.3), at(x * w * 0.36, 0.1 * w, 0.15), RGB(214, 224, 128))
			end
		end
		if i == 1 then
			add(V(0.62, 0.3, 1.7), at(0, 0.02, -0.75), BACK) -- a pike's long snout
			add(V(0.54, 0.24, 1.5), at(0, -0.3, -0.6) * CFrame.Angles(-0.22, 0, 0), BELLY)
			for _, x in { -1, 1 } do
				add(V(0.3, 0.42, 0.42), at(x * 0.33, 0.34, -0.3), WHITE)
				add(V(0.16, 0.22, 0.22), at(x * 0.45, 0.35, -0.36), RGB(16, 16, 20))
			end
		elseif i == 3 then
			for _, x in { -1, 1 } do
				add(V(0.95, 0.1, 0.6), at(x * 0.85, -0.45, 0.15) * CFrame.Angles(0, x * 0.5, x * -0.5), RGB(214, 104, 52))
			end
		elseif i == 7 then
			add(V(0.12, 1.1, 0.95), at(0, 0.8, 0.1) * CFrame.Angles(-0.5, 0, 0), RGB(214, 104, 52))
			add(V(0.12, 0.8, 0.8), at(0, -0.6, 0.1) * CFrame.Angles(0.5, 0, 0), RGB(214, 104, 52))
		elseif i == 9 then
			for _, y in { -1, 1 } do
				add(V(0.14, 0.7, 1.7), at(0, y * 0.5, 0.75) * CFrame.Angles(y * -0.75, 0, 0), RGB(214, 104, 52))
			end
		end
	end
	local HIGH, LOW = 8.6, -3
	local function path(s: number): Vector3
		return V(-HOLE_X * 1.12 * math.cos(math.pi * s), LOW + (HIGH - LOW) * math.sin(math.pi * s), HOLE_Z + 0.9 * math.sin(math.pi * s))
	end
	fx:each(function(t)
		for i, s in slices do
			local share = (t - JUMP + 0.1) / (AIR + 0.2) - s.back / 27
			local p = path(math.clamp(share, -0.2, 1.2))
			local hidden = p.Y < 0.1 or share < 0 or share > 1
			local ahead = (path(share + 0.01) - path(share - 0.01)).Unit
			local side = V(0, 0, 1)
			side = (side - ahead * side:Dot(ahead)).Unit
			local cf = CFrame.fromMatrix(p, side, (-ahead):Cross(side), -ahead)
			cf *= at(math.sin(t * 17 - i * 0.75) * 0.05 * i, 0, 0)
			for _, piece in s.parts do
				piece.part.Transparency = if hidden then 1 else 0
				fx:move(piece.part, cf * piece.at)
			end
		end
	end)
	-- Water runs off it all the way.
	for i = 1, 16 do
		fx:when(JUMP + 0.12 + i * 0.055, function()
			local p = path(math.clamp((fx.t - JUMP + 0.1) / (AIR + 0.2) - 0.08, 0, 1))
			if p.Y > 1 then
				drops(fx, p, 3, 2, 1, 0.34)
			end
		end)
	end
	fx:when(JUMP + 0.45, function()
		fx:sound("Flop", 0.8, 1.1)
	end)
	-- And the float it got away from bobs up.
	fx:when(JUMP + AIR + 0.35, function()
		local red = fx:part(V(0.8, 0.8, 0.8), at(HOLE_X, -5, HOLE_Z), RGB(224, 48, 44), "Ball")
		local white = fx:part(V(0.84, 0.5, 0.84), at(HOLE_X, -5, HOLE_Z), WHITE, "Egg")
		local stick = fx:part(V(0.7, 0.12, 0.12), at(HOLE_X, -5, HOLE_Z), RGB(40, 40, 46), "Cylinder")
		local began = fx.t
		fx:each(function(t)
			local s = t - began
			local cf = at(HOLE_X, 0.35 * pop(s / 0.3) + 0.35 * math.sin(s * 9) * math.exp(-s * 2), HOLE_Z) * CFrame.Angles(0.25 * math.sin(s * 7), 0, 0.2 * math.cos(s * 6))
			fx:move(red, cf)
			fx:move(white, cf * at(0, -0.18, 0))
			fx:move(stick, cf * at(0, 0.6, 0) * FLAT)
		end)
	end)
end

-- ================================================================ Deep Freeze
function Designs.deep_freeze(fx: any)
	local BREAK = 1.75
	local frozen: { BasePart } = {}
	type Grow = { part: BasePart, cf: CFrame, size: Vector3, from: number, time: number }
	local growing: { Grow } = {}
	local function grow(size: Vector3, cf: CFrame, color: Color3, look: string?, clear: number?, from: number, time: number)
		local p = fx:part(V(0.02, 0.02, 0.02), cf, color, look, 1)
		p.Reflectance = 0.08
		p:SetAttribute("Clear", clear or 0)
		table.insert(frozen, p)
		table.insert(growing, { part = p, cf = cf, size = size, from = from, time = time })
	end
	local function lump(p: Vector3, from: number)
		local s = fx:num(0.42, 0.78)
		grow(V(s, s * fx:num(0.8, 1.5), s), at(p + fx:any(0.1)) * CFrame.Angles(fx:num(0, 6), fx:num(0, 6), 0), DEEP:Lerp(WHITE, fx:num(0.1, 0.8)), nil, fx:num(0.02, 0.25), from, 0.16)
	end
	-- Up the posts, then along the crossbar to the middle, and back over the net.
	for i = 0, 15 do
		for _, x in { -3.1, 3.1 } do
			lump(V(x, i * 0.27 + 0.1, 0), 0.02 + i * 0.034)
		end
	end
	for i = 0, 11 do
		for _, x in { -1, 1 } do
			lump(V(x * (3.1 - i * 0.27), 4.15, 0), 0.56 + i * 0.032)
			if i % 2 == 0 then
				lump(V(x * 3.1, 4.15, i * 0.17), 0.58 + i * 0.03)
				lump(V(x * 3.1, 4.1 - i * 0.36, 2.05 + i * 0.13), 0.75 + i * 0.02)
			end
		end
	end
	-- Icicles.
	for i = 0, 10 do
		local x = -2.75 + i * 0.55
		local long = fx:num(0.7, 1.9)
		grow(V(0.34, long * 1.25, 0.34), at(x, 4.1 - long * 0.55, -0.05), DEEP:Lerp(WHITE, 0.35), "Egg", 0.12, 0.78 + math.abs(i - 5) * 0.02, 0.4)
	end
	-- The net fills with solid ice.
	local block = RGB(84, 168, 232)
	grow(V(5.9, 3.9, 2), at(0, 2, 1.05), block, nil, 0.35, 0.72, 0.5)
	grow(V(5.9, 3.9, 1.4), at(0, 2, 2.75) * CFrame.Angles(0, math.pi, 0), block, "Wedge", 0.35, 0.72, 0.5)
	-- Frost over the crease.
	for i, o in { V(0, 0.02, -1.5), V(-3, 0.025, -0.6), V(3, 0.03, -0.6), V(0.8, 0.035, -3.6) } do
		local d = ({ 8.5, 5, 5, 4.4 })[i]
		grow(V(0.02, d, d), at(o) * FLAT, RGB(176, 220, 248), "Cylinder", 0.3, 0.1 + i * 0.1, 0.8)
	end
	fx:each(function(t)
		for i = #growing, 1, -1 do
			local g = growing[i]
			local share = (t - g.from) / g.time
			if share > 0 and g.part.Parent then
				g.part.Transparency = g.part:GetAttribute("Clear") :: number
				fx:move(g.part, g.cf, g.size * math.max(0.02, if g.time < 0.3 then pop(share) else ease(share)))
				if share >= 1 then
					table.remove(growing, i)
				end
			end
		end
	end)
	fx:sound("Freeze", 0.9, 1.15)
	fx:when(0.55, function()
		fx:sound("Freeze", 1, 0.95)
	end)
	fx:when(0.8, function()
		fx:sound("Shimmer", 0.7, 1.2)
	end)
	for i = 0, 7 do -- cold air
		fx:when(i * 0.13, function()
			for _, x in { -3.1, 3.1 } do
				fx:puff(V(x, math.min(4, i * 0.6), -0.3), { color = RGB(226, 242, 252), count = 7, speed = 3, size = 1.7, life = 1 })
			end
		end)
	end
	-- It holds, cracks, and goes.
	fx:when(BREAK - 0.28, function()
		fx:sound("Crack", 1, 0.9)
		for i = 1, 9 do
			local a = i / 9 * 2 * math.pi + fx:num(-0.3, 0.3)
			local long = fx:num(1.2, 2.6)
			local cf = at(math.cos(a) * long / 2, 2 + math.sin(a) * long * 0.38, 0) * CFrame.Angles(0, 0, a)
			table.insert(frozen, fx:glow(V(long, 0.07, 0.05), cf, WHITE))
		end
	end)
	fx:when(BREAK, function()
		for _, p in frozen do
			p:Destroy()
		end
		table.clear(growing)
		fx:sound("Shatter", 1.1, 0.95)
		fx:sound("Boom", 0.5, 1.4)
		local flash = fx:light(V(0, 2.5, -1.5), RGB(150, 205, 255), 24, 2.5)
		fx:each(function(_, dt)
			flash.Brightness *= math.exp(-dt / 0.16)
		end)
		for _ = 1, fx:many(105) do
			local s = fx:num(0.25, 1.15)
			local p = V(fx:num(-3.1, 3.1), fx:num(0.2, 4.2), fx:num(-0.2, 2.6))
			local cf = at(p) * CFrame.Angles(fx:num(0, 6), fx:num(0, 6), fx:num(0, 6))
			local piece = fx:part(V(0.16 + s * 0.2, s, s * fx:num(0.5, 1)), cf, DEEP:Lerp(WHITE, fx:num(0, 0.75)), if fx.random:NextNumber() < 0.6 then "Wedge" else nil, fx:num(0.05, 0.35))
			piece.Reflectance = 0.1
			local out = V(p.X * 2.4, 0, -fx:num(3, 15))
			fx:throw({ piece }, cf, out + V(fx:num(-3, 3), fx:num(3, 15), 0), fx:any(13), { half = 0.1 + s * 0.12, bounce = 0.32 })
		end
		fx:puff(V(0, 2.2, -0.4), { color = RGB(228, 243, 253), count = 80, speed = 26, size = 3, life = 1.1, area = V(5, 3, 1) })
		fx:puff(V(0, 2.2, -0.6), { color = RGB(170, 220, 255), count = 70, speed = 30, size = 0.55, sparks = true, life = 1.3, area = V(5, 3, 1) })
	end)
	fx:when(BREAK + 0.25, function()
		fx:sound("Pieces", 1, 1)
		fx:puff(V(0, 7, -2), { color = WHITE, count = 60, speed = 2, size = 0.22, sparks = true, life = 1.6, area = V(12, 3, 7) })
	end)
end

-- ================================================================ Black Hole
function Designs.black_hole(fx: any)
	local CENTER = V(0, 2.3, -0.7)
	local OPEN, FALL, BURST = 0.45, 1.62, 1.8
	local core = fx:part(V(0.1, 0.1, 0.1), at(CENTER), RGB(2, 0, 6), "Ball")
	core.Material = Enum.Material.Neon -- lit by nothing, so it stays pure black
	local GLOWS = { RGB(255, 120, 20), RGB(255, 190, 90), RGB(255, 70, 40), RGB(190, 60, 255), RGB(110, 50, 255) }
	-- Two rings of light: one lying round it, one standing behind its edge.
	type Bead = { part: BasePart, a: number, r: number, speed: number, ring: CFrame, w: number }
	local beads: { Bead } = {}
	for k, ring in { { turn = CFrame.Angles(-0.36, 0, 0.16), from = 1.8, to = 4, n = 84 }, { turn = CFrame.Angles(math.pi / 2 - 0.05, 0, 0), from = 1.42, to = 1.62, n = 34 } } do
		for i = 1, ring.n do
			local share = if k == 1 then (i % 3) / 2 else 0
			local r = ring.from + (ring.to - ring.from) * share + fx:num(-0.08, 0.08)
			local color = if k == 1 then GLOWS[1 + (i % 3) * 2 % 5] else RGB(255, 214, 150)
			local p = fx:glow(V(0.05, 0.05, 0.05), at(CENTER), color, nil, if k == 1 then 0.1 + share * 0.35 else 0)
			table.insert(beads, { part = p, a = i / ring.n * 2 * math.pi + share, r = r, speed = 9 / r, ring = ring.turn, w = if k == 1 then 0.42 else 0.18 })
		end
	end
	-- Ice off the crease, on its way in.
	type Bit = { part: BasePart, a: number, r: number, y: number, from: number, time: number, s: number, spin: Vector3 }
	local bits: { Bit } = {}
	for _ = 1, fx:many(80) do
		local s = fx:num(0.14, 0.5)
		local p = fx:part(V(s, s * 0.7, s), at(0, -20, 0), DEEP:Lerp(if fx.random:NextNumber() < 0.5 then WHITE else RGB(120, 60, 220), fx:num(0, 0.8)), if fx.random:NextNumber() < 0.5 then "Wedge" else nil, 1)
		table.insert(bits, { part = p, a = fx:num(0, 2 * math.pi), r = fx:num(4.5, 10), y = fx:num(-0.1, 0.5), from = fx:num(0.05, 0.95), time = fx:num(0.6, 0.95), s = s, spin = fx:any(9) })
	end
	-- It takes the light off the ice under it.
	local shade: { Part } = {}
	for i = 1, 11 do
		shade[i] = fx:part(V(0.02, 0.1, 0.1), at(0, 0.02 + i * 0.003, CENTER.Z) * FLAT, RGB(26, 8, 60), "Cylinder", 0.86)
	end
	local glow = fx:light(CENTER + V(0, 0, -1.5), RGB(190, 90, 255), 20, 0)
	local screen = fx:screen()
	fx:sound("Suck", 0.9, 0.92)
	fx:sound("Boom", 0.35, 0.6)
	fx:each(function(t, dt)
		if t > BURST then
			if screen then
				screen.Brightness *= math.exp(-dt / 0.12)
				screen.Contrast *= math.exp(-dt / 0.12)
			end
			return
		end
		local size = pop(t / OPEN) * (1 + 0.04 * math.sin(t * 40))
		if t > FALL then
			size = math.max(0.02, 1 - (t - FALL) / (BURST - FALL)) ^ 2
		end
		local heat = 1 + t * 0.9 -- it spins up
		fx:move(core, at(CENTER), V(2.7, 2.7, 2.7) * math.max(size, 0.03))
		for _, b in beads do
			b.a += b.speed * heat * dt
			local long = 2 * math.pi * b.r / 22
			local cf = at(CENTER) * b.ring * CFrame.Angles(0, b.a, 0) * at(0, 0, -b.r * size)
			fx:move(b.part, cf, V(long, b.w * 0.35, b.w) * math.max(size, 0.02))
		end
		for _, b in bits do
			local s = (t - b.from) / b.time
			if s > 0 and s < 1 then
				local near = 1 - s * s -- slow at first, then it falls in
				local a = b.a + 5.5 * s * s
				local p = V(CENTER.X + math.cos(a) * b.r * near, b.y + (CENTER.Y - b.y) * s ^ 1.4, CENTER.Z + math.min(1.2, math.sin(a) * b.r * near))
				b.part.Transparency = 0.05
				fx:move(b.part, at(p) * CFrame.Angles(b.spin.X * s, b.spin.Y * s, b.spin.Z * s), V(1, 0.7, 1 + 2 * s) * b.s * math.max(0.08, near ^ 0.6))
			else
				b.part.Transparency = 1
			end
		end
		glow.Brightness = 1.1 * size * (0.8 + 0.2 * math.sin(t * 31))
		for i, p in shade do
			local d = math.max(0.1, (3 + i * 1.6) * size)
			fx:move(p, at(0, 0.02 + i * 0.003, CENTER.Z) * FLAT, V(0.02, d, d))
		end
		if screen then
			local s = ease(t / 0.9)
			screen.Brightness, screen.Contrast = -0.16 * s, 0.2 * s
		end
	end)
	for i = 0, 6 do
		fx:when(0.15 + i * 0.2, function()
			fx:puff(CENTER, { color = GLOWS[i % 5 + 1], count = 22, speed = 9, size = 0.4, sparks = true, life = 0.6, area = V(9, 7, 7), inward = true })
		end)
	end
	fx:when(BURST, function()
		core:Destroy()
		for _, p in shade do
			p:Destroy()
		end
		for _, b in beads do
			b.part:Destroy()
		end
		for _, b in bits do
			b.part:Destroy()
		end
		fx:sound("Boom", 1.3, 0.9)
		fx:sound("Shimmer", 1, 0.9)
		glow.Color = RGB(255, 180, 110)
		glow.Brightness = 4
		if screen then
			screen.Brightness = 0.35
		end
		for i, c in { RGB(255, 170, 70), RGB(190, 80, 255), RGB(255, 236, 200), RGB(110, 80, 255) } do
			fx:puff(CENTER, { color = c, count = 45, speed = 24 + i * 7, size = 0.95, sparks = true, life = 1.5 })
		end
		fx:puff(CENTER, { color = RGB(150, 90, 220), count = 40, speed = 18, size = 3.4, life = 1.1 })
		-- Two rings of light run outward: one standing, one along the ice.
		local began = fx.t
		local waves = {}
		for k = 1, 2 do
			for i = 1, 44 do
				table.insert(waves, { p = fx:glow(V(0.1, 0.1, 0.1), at(CENTER), if k == 1 then RGB(255, 190, 110) else RGB(176, 96, 255)), a = i / 44 * 2 * math.pi, k = k })
			end
		end
		fx:each(function(t, dt)
			local s = (t - began) / 0.85
			glow.Brightness *= math.exp(-dt / 0.22)
			for _, w in waves do
				if s < 1 then
					local r = 0.8 + ease(s) * (if w.k == 1 then 8 else 13)
					local long = 2 * math.pi * r / 44 * 1.15
					local cf = if w.k == 1 then at(CENTER) * CFrame.Angles(0, 0, w.a) * at(0, r, 0) else at(CENTER.X, 0.15, CENTER.Z) * CFrame.Angles(0, w.a, 0) * at(0, 0, -r)
					fx:move(w.p, cf, V(long, 0.3 * (1 - s), 0.3 * (1 - s)))
					w.p.Transparency = s * s
				else
					w.p.Transparency = 1
				end
			end
		end)
		for _ = 1, fx:many(46) do -- what it swallowed comes back, glowing
			local s = fx:num(0.12, 0.36)
			local cf = at(CENTER + fx:any(0.4))
			local p = fx:glow(V(s, s, s), cf, GLOWS[fx.random:NextInteger(1, #GLOWS)], "Ball")
			fx:throw({ p }, cf, V(fx:num(-13, 13), fx:num(2, 17), fx:num(-15, 1)), fx:any(5), { half = s / 2, bounce = 0.55, gravity = 24 })
		end
	end)
end

return Designs
