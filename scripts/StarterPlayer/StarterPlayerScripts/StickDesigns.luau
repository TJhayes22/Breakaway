--!native
-- StickDesigns (client only): what each designed stick is made of (docs/COSMETICS_PLAN.md §4),
-- built by StickArt, which explains stick space and (q, v, side). One entry per StickCosmetics id:
--   main(spot), wrap(spot): painters for the stick itself and for its own tape
--   look, wrapLook: how those surfaces look (StickArt's Look)
--   live(): a moving picture instead of `main`
--   shapes(design): pieces that replace the normal ones or are added
-- Looks only: nothing here changes how a stick plays.

local StickArt = require(script.Parent:WaitForChild("StickArt"))
local StickGalaxy = require(script.Parent:WaitForChild("StickGalaxy"))

local surface, onBlade, smooth = StickArt.surface, StickArt.onBlade, StickArt.smooth
local mainUV, wrapUV = StickArt.mainUV, StickArt.wrapUV
local V, RGB = Vector3.new, Color3.fromRGB
local sin, cos, abs, floor, max, min, clamp, noise, sqrt = math.sin, math.cos, math.abs, math.floor, math.max, math.min, math.clamp, math.noise, math.sqrt
local TURN = 2 * math.pi
local BUTT, GRIP = 5.2, 3.8

-- ---------------------------------------------------------------- painting helpers
local function fbm(x: number, y: number, z: number, octaves: number): number -- about 0 .. 1
	local sum, size = 0, 0.6
	for _ = 1, octaves do
		sum += size * noise(x + 0.37, y + 0.71, z + 0.13)
		x, y, z, size = x * 2.03, y * 2.03, z * 2.03, size * 0.5
	end
	return 0.5 + sum
end
local function step(a: number, b: number, x: number): number
	local t = clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
local function hash(x: number, y: number): number
	local h = sin(x * 127.1 + y * 311.7) * 43758.5453
	return h - floor(h)
end
-- Cells scattered over a plane: distance to the nearest cell's middle, to its border, its number.
local function cells(x: number, y: number): (number, number, number)
	local ix, iy = floor(x), floor(y)
	local near, second = 9, 9
	local nx, ny, sx, sy, id = 0, 0, 0, 0, 0
	for i = ix - 1, ix + 1 do
		for j = iy - 1, iy + 1 do
			local px, py = i + 0.1 + 0.8 * hash(i, j) - x, j + 0.1 + 0.8 * hash(i + 57, j + 13) - y
			local d = px * px + py * py
			if d < near then
				second, sx, sy = near, nx, ny
				near, nx, ny, id = d, px, py, hash(i + 5, j + 91)
			elseif d < second then
				second, sx, sy = d, px, py
			end
		end
	end
	local dx, dy = sx - nx, sy - ny
	local border = ((nx + sx) * dx + (ny + sy) * dy) / 2 / max(1e-4, sqrt(dx * dx + dy * dy))
	return sqrt(near), border, id
end
local function wood(s, light: Vector3, dark: Vector3): (Vector3, number)
	local grain = fbm(s.q * 3, s.s * 34, s.n * 34 + 5, 4)
	return dark:Lerp(light, step(0.28, 0.68, grain)), grain * 0.0025
end
-- Tape or leather wound round: each turn overlaps the last. Returns 0 .. 1 over one turn.
local function turns(s, pitch: number): number
	local t = s.q / pitch + (if s.blade then 0 else s.v * 0.5)
	return t - floor(t)
end
local function cloth(s, color: Vector3, pitch: number): (Vector3, number)
	local t = turns(s, pitch)
	local thread = 0.5 + 0.25 * sin(s.q * 420) + 0.25 * sin(s.d * 420)
	return color * (0.72 + 0.28 * step(0, 0.16, t)) * (0.88 + 0.12 * thread), 0.006 * t + 0.0007 * thread
end

local rng = Random.new(7)
local function some(a: number, b: number): number
	return rng:NextNumber(a, b)
end
local BLADE_DOWN = V(-0.7071, 0, 0.7071) -- straight down, for things that hang from the shaft

local StickDesigns: { [string]: any } = {}

-- ---------------------------------------------------------------- Duct Tape Special
do
	local function duct(s): (Vector3, number, number, number)
		local wrinkle = fbm(s.q * 9, s.d * 9, 3, 2)
		local lines = 0.5 + 0.5 * sin(s.q * 330)
		local t = if s.q > 1.5 then turns(s, 0.17) else turns(s, 0.21)
		local shade = 0.80 + 0.20 * step(0, 0.10, t)
		return V(196, 200, 206) * (shade * (0.86 + 0.18 * wrinkle + 0.05 * lines)), 0.007 * t + 0.0006 * lines + 0.012 * wrinkle, 0.40, 0.35
	end
	StickDesigns.duct_tape = {
		main = function(s)
			local c, up = wood(s, V(190, 142, 92), V(112, 74, 42))
			local dirt = fbm(s.q * 4, s.d * 9, 8, 3)
			return c * (0.72 + 0.4 * dirt), up, 0.8, 0
		end,
		wrap = duct,
		shapes = function(design)
			local shaft = design:shape("Shaft", { picture = "main" })
			local function torn(way: number)
				return function(q: number, v: number, side: number): number
					local close = 1 - clamp(abs(q - 2.40) / 0.12, 0, 1)
					return way * close * (0.05 * abs(sin(v * 23 + side)) + 0.035 * abs(sin(v * 61 + side * 2)))
				end
			end
			shaft:sleeve(0.42, 2.35, 24, 0, mainUV, torn(1))
			shaft:sleeve(2.45, BUTT, 24, 0, mainUV, torn(-1))
			local bits = design:shape("Splinters", { material = Enum.Material.Wood })
			for i = 1, 34 do
				local way = if i % 2 == 0 then 1 else -1
				local y, z = some(-0.045, 0.045), some(-0.062, 0.062)
				local x = 2.40 - way * 0.07
				bits:cone(V(x, y, z), V(x + way * some(0.07, 0.17), y * 1.1, z * some(0.9, 1.15)), some(0.007, 0.014), 0, if i % 3 == 0 then RGB(222, 180, 120) else RGB(196, 148, 92), 4)
			end
			local tape = design:shape("Bands", { picture = "wrap" })
			local function ductUV(q0: number)
				return function(q: number, v: number): Vector2
					return wrapUV(GRIP + 0.1 + (q - q0), v)
				end
			end
			local function band(at: number, width: number, pad: number)
				tape:sleeve(at - width / 2, at + width / 2, 8, function(q, v, side)
					return pad + 0.003 * sin(q * 60 + v * 9 + side)
				end, ductUV(at - width / 2))
			end
			band(2.14, 0.30, 0.012)
			band(2.66, 0.28, 0.012)
			band(2.24, 0.10, 0.020)
			band(3.22, 0.66, 0.011)
			band(0.72, 0.30, 0.014)
			local function flap(at: number, size: number, up: number, side: number) -- a loose end peeling off
				local rows = {}
				for i = 0, 7 do
					local t = i / 7
					local out = 0.070 + 0.018 + 0.075 * step(0.2, 1, t)
					rows[i + 1] = { V(at - size / 2 + 0.03 * t * t, out * side, up * (-0.03 + 0.20 * t)), V(at + size / 2 + 0.05 * t * t, out * side, up * (-0.03 + 0.18 * t)) }
				end
				tape:sheet(rows, function(i, k)
					return wrapUV(GRIP + 0.3 + (k - 1) * size, 0.3 + i * 0.05)
				end)
			end
			flap(2.70, 0.13, 1, -1)
			flap(2.10, 0.11, -1, 1)
			flap(0.80, 0.11, 1, 1)
			flap(3.46, 0.12, 1, 1)
			local knob = design:shape("Knob", { picture = "wrap" })
			knob:sleeve(5.00, 5.22, 8, function(q, v)
				return 0.034 - 0.02 * step(5.15, 5.22, q) + 0.004 * sin(q * 70 + v * 5)
			end, ductUV(5.0))
		end,
	}
end

-- ---------------------------------------------------------------- Backyard Birch
do
	local KNOTS = { { 1.7, 0.45, -1 }, { 2.65, 0.6, 1 }, { 3.35, 0.4, -1 } }
	local function lumpy(q: number, v: number, side: number): number
		local out = 0.006 * sin(q * 5.1 + v * 3 * side) + 0.005 * sin(q * 11 + v * 6) + 0.003 * sin(q * 31)
		for _, k in KNOTS do
			local a, b = (q - k[1]) / 0.07, (v - k[2]) / 0.2
			out += (if side == k[3] then 0.028 else 0.006) * math.exp(-(a * a + b * b))
		end
		return (out + 0.004) * step(3.86, 3.74, q) -- smooth under the grip
	end
	StickDesigns.birch = {
		main = function(s)
			local bark = step(-0.16, -0.06, s.q + 0.10 * noise(s.d * 14, s.q * 6, 2))
			local pale, up = wood(s, V(226, 190, 136), V(186, 142, 92))
			if bark <= 0 then
				return pale, up, 0.65, 0
			end
			local wx, wy = s.q + 0.05 * noise(s.q * 6, s.d * 6, 1), s.d + 0.04 * noise(s.q * 6, s.d * 6, 9)
			local white = V(206, 200, 188):Lerp(V(240, 236, 226), fbm(s.q * 28, s.d * 28, 0, 2))
			local dash = fbm(wx * 34, wy * 6, 4, 3)
			local peel = fbm(wx * 3.4, wy * 5, 14, 4)
			local c = white:Lerp(V(44, 38, 36), step(0.62, 0.68, dash))
			local bare = step(0.655, 0.675, peel)
			c = c:Lerp(V(196, 142, 94), bare)
			c = c:Lerp(V(120, 90, 66), step(0.635, 0.655, peel) * (1 - bare)) -- the curled edge
			for _, k in KNOTS do
				local a, b = (s.q - k[1]) / 0.05, (s.v - k[2]) / 0.13
				local r = sqrt(a * a + b * b)
				if r < 1.3 then
					c = c:Lerp(V(52, 40, 34):Lerp(V(120, 88, 62), 0.5 + 0.5 * sin(r * 14)), step(1.3, 0.9, r))
				end
			end
			return pale:Lerp(c, bark), up * (1 - bark) + bark * (0.006 * dash - 0.007 * bare), 0.85, 0
		end,
		wrap = function(s)
			local t = s.q / 0.032 + (if s.blade then 0 else s.v * 0.5)
			local f = t - floor(t)
			local up = sqrt(max(0, 1 - (2 * f - 1) ^ 2))
			local strand = 0.5 + 0.5 * sin(s.d * 230 + s.q * 260)
			return V(96, 66, 34):Lerp(V(206, 164, 104), up * (0.55 + 0.45 * strand)), 0.011 * up + 0.002 * strand, 0.95, 0
		end,
		shapes = function(design)
			local shaft = design:shape("Shaft", { picture = "main" })
			shaft:sleeve(0.42, 5.12, 90, lumpy, mainUV)
			local knob = design:shape("Knob", { picture = "main" })
			knob:sleeve(5.03, 5.22, 6, function(q, v, side)
				return 0.022 + 0.004 * sin(v * 20 + q * 30) + lumpy(q, v, side)
			end, function(q, v)
				return mainUV(q - 0.5, v)
			end)
			local extra = design:shape("Leaf", {})
			extra:cone(V(5.214, 0, 0), V(5.224, 0, 0), 0.082, 0.080, RGB(214, 172, 118), 16)
			for i, r in { 0.062, 0.044, 0.026 } do
				extra:ring(CFrame.new(5.224, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), r, 0.004, RGB(150, 104, 62), 16, 4)
			end
			-- A twig and the one leaf that won't let go, on the upper side.
			extra:tube({ V(2.62, -0.02, -0.07), V(2.66, -0.03, -0.13), V(2.72, -0.04, -0.17), V(2.80, -0.05, -0.19) }, function(t)
				return 0.014 * (1 - 0.6 * t)
			end, RGB(92, 70, 52), 6)
			local rows = {}
			for i = 0, 10 do
				local t = i / 10
				local half = 0.070 * sin(math.pi * t ^ 0.75) * (1 + 0.12 * (i % 2))
				local row = {}
				for k = -1, 1 do
					row[k + 2] = V(2.79 + 0.24 * t, -0.055 - 0.020 * abs(k), -0.19 - 0.05 * sin(t * 2.6) + half * k)
				end
				rows[i + 1] = row
			end
			extra:sheet(rows, RGB(112, 164, 52))
			local vein = {}
			for i = 0, 8 do
				vein[i + 1] = V(2.79 + 0.24 * i / 8, -0.056, -0.19 - 0.05 * sin(i / 8 * 2.6))
			end
			extra:tube(vein, 0.0045, RGB(186, 204, 110), 4)
		end,
	}
end

-- ---------------------------------------------------------------- Carbon Pro
do
	local CELL = 0.030
	StickDesigns.carbon = {
		cut = 5.04,
		look = { reflect = 0 },
		main = function(s)
			local a, b = s.q / CELL, s.d / CELL
			local ix, iy = floor(a), floor(b)
			local over = (ix + iy) % 4 < 2
			local f = if over then b - iy else a - ix
			local round = 1 - (2 * f - 1) ^ 2
			local tow = 0.5 + 0.5 * sin((if over then s.d else s.q) * 900)
			local c = (if over then V(74, 78, 86) else V(30, 31, 35)) * (0.72 + 0.28 * round) * (0.94 + 0.06 * tow)
			-- Raised ribs along the middle of the shaft.
			local inside = step(1.0, 1.5, s.q) * step(3.75, 3.4, s.q)
			local rib = max(0, cos(s.v * TURN * 4)) ^ 3
			return c * (1 + 0.35 * inside * rib), 0.0016 * round + 0.010 * inside * rib, 0.30, 0.55
		end,
		wrap = function(s)
			local x, y = s.q / 0.026, s.d / 0.026
			local fx, fy = x - floor(x) - 0.5, y - floor(y) - 0.5
			local bump = step(0.42, 0.2, sqrt(fx * fx + fy * fy))
			local t = turns(s, 0.20)
			return V(34, 34, 38) * (0.75 + 0.5 * bump) * (0.75 + 0.25 * step(0, 0.08, t)), 0.004 * bump + 0.005 * t, 0.75, 0
		end,
		shapes = function(design)
			local copper = design:shape("Copper", { material = Enum.Material.Metal, reflect = 0.12 })
			local orange = RGB(226, 124, 62)
			for _, q in { 1.86, 1.90, 1.94, 2.98, 3.02, 3.06 } do
				copper:sleeve(q, q + 0.014, 2, 0.008, orange)
			end
			copper:sleeve(0.62, 0.65, 2, 0.006, orange)
			copper:sleeve(3.755, 3.785, 2, 0.012, orange)
			local plate = design:shape("Plate", {})
			for side = -1, 1, 2 do
				plate:box(CFrame.new(2.45, side * 0.0605, 0), V(0.94, 0.012, 0.100), RGB(26, 26, 30))
			end
			local knob = design:shape("Knob", {})
			local dark, darker = RGB(40, 40, 45), RGB(24, 24, 27)
			local profile, colors = { { 0, 0 } }, {}
			for i = 0, 4 do
				local x, r = i * 0.040, if i == 2 then 0.098 else 0.112
				local c = if i == 2 then orange else dark
				for _, p in { { x, r - 0.012 }, { x + 0.006, r }, { x + 0.026, r }, { x + 0.032, r - 0.012 } } do
					table.insert(profile, p)
					table.insert(colors, if #colors % 4 == 0 then darker else c)
				end
			end
			table.insert(profile, { 0.192, 0.060 })
			table.insert(colors, darker)
			table.insert(profile, { 0.196, 0 })
			table.insert(colors, orange)
			knob:lathe(CFrame.new(5.01, 0, 0), profile, colors, 18, true)
		end,
	}
end

-- ---------------------------------------------------------------- Third Period Nachos
do
	local CHEESE, SKIN, FLESH, SEED, OLIVE, CUP = RGB(255, 176, 32), RGB(48, 112, 36), RGB(168, 200, 92), RGB(244, 238, 206), RGB(38, 33, 40), RGB(222, 48, 42)
	local DRIPS = { { 1.15, 0.12, 0.05 }, { 1.42, 0.05, 0.04 }, { 1.66, 0.17, 0.055 }, { 1.95, 0.07, 0.04 }, { 2.26, 0.18, 0.055 }, { 2.55, 0.06, 0.04 }, { 2.92, 0.16, 0.055 }, { 3.16, 0.07, 0.04 }, { 3.48, 0.12, 0.05 } }
	StickDesigns.nachos = {
		cut = 5.04,
		main = function(s)
			local blister, spots = fbm(s.q * 9, s.d * 9, s.n * 9, 4), fbm(s.q * 30, s.d * 30, 6, 2)
			local c = V(250, 208, 112):Lerp(V(232, 170, 74), step(0.35, 0.62, blister)):Lerp(V(176, 108, 44), step(0.66, 0.82, blister))
			c = c:Lerp(V(150, 88, 38), step(0.72, 0.78, spots))
			return c, 0.012 * blister + 0.005 * spots, 0.75, 0
		end,
		wrap = function(s) -- the paper from the tray
			local red = (floor(s.q / 0.055) + floor(s.d / 0.047)) % 2 == 0
			local crease = fbm(s.q * 8, s.d * 12, 2, 3)
			local t = turns(s, 0.22)
			return (if red then V(214, 52, 48) else V(244, 240, 230)) * (0.80 + 0.20 * step(0, 0.08, t)) * (0.86 + 0.24 * crease), 0.004 * t + 0.008 * crease, 0.7, 0
		end,
		shapes = function(design)
			local chips = design:shape("Chips", { picture = "main" })
			local function chip(x: number, z: number, size: number, turn: number, side: number, lean: number)
				local rows = {}
				for i = 0, 4 do
					local row = {}
					for k = 0, 4 do -- a triangle, rounded a little and cupped
						local along, across = i / 4, (k / 4 - 0.5) * 2
						local a = 1.5 * along - 0.5
						local b = across * (1 - along) * 0.866 * 0.96
						local px, pz = (a * cos(turn) - b * sin(turn)) * size, (a * sin(turn) + b * cos(turn)) * size
						row[k + 1] = V(x + px, side * (0.074 + lean * px + 1.1 * (px * px - pz * pz)), z + pz)
					end
					rows[i + 1] = row
				end
				local at = some(0.5, 3)
				chips:sheet(rows, function(i, k)
					return mainUV(at + i * 0.05, 0.25 + k * 0.09)
				end)
			end
			local x = 1.10
			while x < 3.66 do
				chip(x, some(-0.01, 0.03), some(0.14, 0.17), some(0, TURN), -1, 0.10)
				chip(x + 0.09, some(-0.01, 0.03), some(0.14, 0.17), some(0, TURN), 1, 0.10)
				x += 0.19
			end
			local cheese = design:shape("Cheese", { reflect = 0.06 })
			local function cover(q: number, side: number): number
				local down = 0.150 + 0.025 * sin(q * 5.3 + side) + 0.018 * sin(q * 12.7 + side * 2)
				for _, d in DRIPS do
					local a = (q - d[1] - side * 0.06) / d[3]
					down += d[2] * math.exp(-a * a)
				end
				return min(down, 0.275)
			end
			cheese:drape(0.95, 3.72, 110, cover, function(q, part)
				return 0.056 + 0.008 * sin(q * 17 + part * 4)
			end, CHEESE)
			for _, d in DRIPS do -- the long ones hang off the bottom
				if d[2] > 0.15 then
					local top = V(d[1], -0.045, 0.075)
					local tip = top + BLADE_DOWN * 0.10
					cheese:cone(top - BLADE_DOWN * 0.03, tip, 0.030, 0.017, CHEESE, 10)
					cheese:ball(tip, 0.024, CHEESE)
				end
			end
			local bits = design:shape("Toppings", { reflect = 0.04 })
			for i, j in { { 1.36, -0.01, 0.2 }, { 2.04, 0.02, -0.3 }, { 2.62, -0.02, 0.25 }, { 3.28, 0.0, -0.2 } } do
				local side = if i % 2 == 1 then -1 else 1
				for _, way in { side, -side } do
					local q = j[1] + (if way == side then 0 else 0.33)
					local cf = CFrame.new(q, way * 0.122, j[2]) * CFrame.Angles(j[3], j[3], 0) * CFrame.Angles(math.pi / 2, 0, 0)
					bits:ring(cf, 0.052, 0.014, SKIN, 14, 6)
					bits:ring(cf, 0.041, 0.011, FLESH, 12, 5)
					for k = 0, 2 do
						local a = k * TURN / 3 + j[1]
						bits:tube({ cf.Position, cf * V(0.038 * cos(a), 0.038 * sin(a), 0) }, 0.007, FLESH, 4)
						bits:ball(cf * V(0.023 * cos(a + 1), 0.023 * sin(a + 1), -way * 0.006), 0.009, SEED, nil, nil, 3)
					end
				end
			end
			for i, o in { { 1.72, -0.04 }, { 2.34, -0.03 }, { 2.98, -0.04 } } do
				bits:ring(CFrame.new(o[1], -0.122, o[2]) * CFrame.Angles(math.pi / 2 - 0.35, 0.2, 0), 0.028, 0.014, OLIVE, 10, 6)
				bits:ring(CFrame.new(o[1] + 0.12, 0.122, o[2]) * CFrame.Angles(math.pi / 2 + 0.35, 0.2, 0), 0.028, 0.014, OLIVE, 10, 6)
			end
			-- The toe was dipped in the cup.
			local dip = design:shape("Dip", { reflect = 0.06, cover = true }, true)
			dip:sleeve(-1.415, -0.70, 26, function(q, v, side)
				return 0.013 + 0.004 * sin(q * 13 + v * 5 + side) - 0.060 * step(-1.28, -1.42, q) ^ 2 * (2 * v - 1) ^ 2 - 0.010 * step(-0.78, -0.70, q)
			end, CHEESE, function(q, v, side)
				return step(-1.0, -0.70, q) * (0.09 * sin(v * 9 + side) + 0.05 * sin(v * 17 + side * 2))
			end)
			local cup = design:shape("Knob", {})
			local white = RGB(246, 240, 230)
			cup:lathe(CFrame.new(4.98, 0, 0), { { 0, 0 }, { 0, 0.092 }, { 0.09, 0.108 }, { 0.15, 0.119 }, { 0.21, 0.132 }, { 0.225, 0.142 }, { 0.24, 0.132 }, { 0.225, 0 } }, { CUP, CUP, white, CUP, CUP, CUP, CUP }, 20, true)
			cheese:ball(V(5.20, 0, 0), 0.118, CHEESE, V(0.55, 1, 1))
			cheese:tube({ V(5.225, -0.06, 0.10), V(5.215, -0.10, 0.12), V(5.15, -0.105, 0.11), V(5.09, -0.098, 0.11) }, function(t)
				return 0.026 - 0.006 * t
			end, CHEESE, 8)
			cheese:ball(V(5.09, -0.098, 0.11), 0.024, CHEESE)
		end,
	}
end

-- ---------------------------------------------------------------- Ice Resurfacer
do
	local PANELS = { { 0.45, 0.87, "dark" }, { 0.87, 1.57, "white" }, { 1.57, 1.93, "blue" }, { 1.93, 2.79, "white" }, { 2.79, 3.15, "blue" }, { 3.15, 3.80, "white" } }
	local COLORS = { dark = V(48, 52, 58), white = V(236, 239, 242), blue = V(38, 104, 200) }
	StickDesigns.resurfacer = {
		cut = 5.04,
		main = function(s)
			if s.q < -0.12 then -- brushed steel
				local brush = fbm(s.q * 5, s.d * 90, 3, 3)
				return V(150, 156, 164):Lerp(V(206, 211, 218), brush), 0.0012 * brush, 0.32, 0.9
			end
			local color, groove = COLORS.dark, 0
			for _, p in PANELS do
				if s.q >= p[1] and s.q < p[2] then
					color = COLORS[p[3]]
					groove = step(0.014, 0.006, min(s.q - p[1], p[2] - s.q))
				end
			end
			local dirt = step(0.58, 0.85, fbm(s.q * 6, s.d * 8, 5, 4)) * 0.45
			local c = color:Lerp(V(96, 86, 74), dirt):Lerp(V(16, 17, 20), groove)
			return c, -0.008 * groove, 0.36 + 0.3 * dirt, 0
		end,
		wrap = function(s) -- hazard stripes
			local t = (s.q + s.d) * 7
			local f = t - floor(t)
			local worn = step(0.70, 0.78, fbm(s.q * 14, s.d * 14, 9, 3))
			local c = V(26, 26, 28):Lerp(V(255, 190, 20), step(0.48, 0.52, f) * step(1.0, 0.96, f))
			return c:Lerp(V(120, 116, 108), worn * 0.7), -0.002 * worn, 0.5, 0
		end,
		shapes = function(design)
			local metal = design:shape("Metal", { material = Enum.Material.Metal, reflect = 0.1 })
			local steel, dark = RGB(196, 202, 210), RGB(44, 47, 53)
			for _, p in PANELS do
				if p[3] ~= "dark" then
					for _, q in { p[1] + 0.045, p[2] - 0.045 } do
						for _, z in { -0.045, 0.045 } do
							for side = -1, 1, 2 do
								metal:cone(V(q, side * 0.055, z), V(q, side * 0.070, z), 0.012, 0.010, steel, 6)
							end
						end
					end
				end
			end
			-- The water pipe on its upper side.
			metal:tube({ V(1.02, 0, -0.06), V(1.06, 0, -0.105), V(1.12, 0, -0.118), V(1.8, 0, -0.120), V(2.36, 0, -0.120), V(2.42, 0, -0.105), V(2.46, 0, -0.06) }, 0.014, steel, 8)
			local solid = design:shape("Parts", {})
			for _, q in { 1.3, 1.75, 2.2 } do
				solid:box(CFrame.new(q, 0, -0.105), V(0.035, 0.042, 0.055), dark)
			end
			for i = 0, 5 do -- vents
				for side = -1, 1, 2 do
					solid:box(CFrame.new(2.88 + 0.036 * i, side * 0.062, 0) * CFrame.Angles(0, 0.35, 0), V(0.015, 0.010, 0.09), dark)
				end
			end
			for side = -1, 1, 2 do -- a gauge
				metal:ring(CFrame.new(3.47, side * 0.066, 0) * CFrame.Angles(math.pi / 2, 0, 0), 0.046, 0.009, steel, 18, 6)
				solid:cone(V(3.47, side * 0.055, 0), V(3.47, side * 0.068, 0), 0.044, 0.044, RGB(246, 244, 236), 18)
				solid:tube({ V(3.47, side * 0.071, 0), V(3.497, side * 0.071, -0.024) }, 0.004, RGB(220, 40, 36), 4)
			end
			for _, q in { 0.56, 0.76 } do -- little wheels under it
				for side = -1, 1, 2 do
					solid:ring(CFrame.new(q, side * 0.058, 0.082) * CFrame.Angles(math.pi / 2, 0, 0), 0.034, 0.018, RGB(30, 30, 33), 14, 6)
					metal:cone(V(q, side * 0.045, 0.082), V(q, side * 0.068, 0.082), 0.020, 0.016, steel, 10)
				end
			end
			-- The headlight.
			local knob = design:shape("Knob", { material = Enum.Material.Metal, reflect = 0.1 })
			knob:lathe(CFrame.new(4.98, 0, 0), { { 0, 0 }, { 0, 0.108 }, { 0.09, 0.108 }, { 0.10, 0.088 }, { 0.20, 0.116 }, { 0.225, 0.122 }, { 0.235, 0.104 }, { 0.215, 0.098 } }, { dark, dark, dark, steel, steel, steel, steel }, 20, true)
			solid:cone(V(4.95, 0, -0.09), V(4.95, 0, -0.125), 0.036, 0.034, dark, 12)
			local lamp = design:shape("Lamp", { material = Enum.Material.Neon })
			lamp:ball(V(5.19, 0, 0), 0.100, RGB(255, 238, 200), V(0.42, 1, 1), nil, 8)
			lamp:ball(V(4.95, 0, -0.132), 0.033, RGB(255, 140, 20))
		end,
	}
end

-- ---------------------------------------------------------------- Damascus
do
	local BRASS = V(222, 172, 92)
	local function steel(q: number, d: number, n: number): (Vector3, number, number, number)
		local wx, wy = q + 0.16 * noise(q * 3.2, d * 5, 1), d + 0.10 * noise(q * 3.2, d * 5, 8)
		local f = fbm(wx * 2.6, wy * 6, n * 4 + 3, 3) * 13
		f -= floor(f)
		local light = step(0, 0.28, f) * step(1, 0.62, f)
		return V(78, 82, 92):Lerp(V(214, 219, 228), light), 0.0025 * light, 0.44 - 0.2 * light, 0.85
	end
	StickDesigns.damascus = {
		cut = 5.04,
		main = function(s)
			local c, up, r, m = steel(s.q, s.d, s.n)
			if s.q > 1.25 and s.q < 3.65 then -- a vine laid in brass, with curls
				local at = (s.q - 1.35) / 2.2 * 5
				local cut = abs(s.s - 0.034 * sin(at * TURN)) / sqrt(1 + (0.034 * TURN * 5 / 2.2 * cos(at * TURN)) ^ 2)
				local k = floor(at * 2)
				local cx, cz = 1.35 + 2.2 * (k + 0.5) / 10, (if k % 2 == 0 then -1 else 1) * 0.014
				local dx, dz = s.q - cx, s.s - cz
				local far = sqrt(dx * dx + dz * dz)
				local spiral = (far / 0.017 - math.atan2(dz, dx) / TURN) % 1
				local curl = if far < 0.044 then abs(spiral - 0.5) * 0.017 else 1
				local line = min(cut, curl, max(0, far - 0.006))
				if s.n < 0.045 then
					line = 1
				end
				local inlay = step(0.0072, 0.0045, line)
				local groove = step(0.0125, 0.0075, line)
				c = (c * (1 - 0.65 * groove)):Lerp(BRASS, inlay)
				up += 0.004 * inlay - 0.003 * groove
				r, m = r + (0.3 - r) * inlay, m + (0.95 - m) * inlay
			elseif s.blade and s.q > -1.2 and s.q < -0.2 then -- a line along the blade
				local line = min(abs(s.s + 0.075), abs(s.s - 0.075))
				local inlay = step(0.0085, 0.005, line)
				c = c:Lerp(BRASS, inlay)
				up += 0.003 * inlay
			end
			return c, up, r, m
		end,
		wrap = function(s) -- leather, stitched along the middle
			local hide = fbm(s.q * 6, s.d * 6, 4, 4)
			local pore = cells(s.q * 60, s.d * 60)
			local t = turns(s, 0.15)
			local c = V(92, 50, 30):Lerp(V(156, 92, 54), hide) * (0.62 + 0.38 * step(0, 0.14, t))
			local up = 0.012 * t + 0.003 * pore
			local x = (s.q / 0.034) % 1
			local stitch = step(0.0075, 0.0045, abs(s.s - (x - 0.5) * 0.02)) * step(0.12, 0.2, x) * step(0.88, 0.8, x)
			if s.n < 0.012 then
				stitch = 0
			end
			return c:Lerp(V(228, 200, 146), stitch), up + 0.004 * stitch, 0.6, 0
		end,
		shapes = function(design)
			local brass = design:shape("Brass", { material = Enum.Material.Metal, reflect = 0.12 })
			local gold = RGB(226, 174, 92)
			for _, c in { { 0.60, 0.05 }, { 1.03, 0.10 }, { 3.72, 0.12 } } do
				brass:sleeve(c[1], c[1] + c[2], 10, function(q)
					return 0.010 + 0.006 * abs(sin((q - c[1]) / c[2] * math.pi * 2.5))
				end, gold)
			end
			brass:lathe(CFrame.new(5.0, 0, 0), { { 0, 0 }, { 0, 0.105 }, { 0.02, 0.114 }, { 0.05, 0.114 }, { 0.07, 0.095 }, { 0.07, 0 } }, gold, 18, true)
			brass:ring(CFrame.new(5.15, 0, 0) * CFrame.Angles(math.pi / 2, 0, 0), 0.102, 0.011, gold, 24, 6)
			brass:ball(V(5.262, 0, 0), 0.026, gold)
			local trim = design:shape("BladeBrass", { material = Enum.Material.Metal, reflect = 0.12, cover = true }, true)
			for _, q in { -0.18, -1.25 } do
				trim:sleeve(q - 0.012, q + 0.012, 3, function(at)
					return 0.004 + 0.009 * (1 - ((at - q) / 0.012) ^ 2)
				end, gold)
			end
			local knob = design:shape("Knob", { picture = "main" })
			local profile = {}
			for i = 0, 10 do
				local a = math.pi * i / 10
				profile[i + 1] = { -cos(a) * 0.104, sin(a) * 0.104 }
			end
			knob:lathe(CFrame.new(5.15, 0, 0), profile, RGB(200, 200, 200), 18, false)
			for i, p in knob.points do -- the steel's pattern instead of the flat color
				knob.uvs[i] = mainUV(0.7 + (p.X - 5.15) + 0.4 * abs(p.Y), clamp(0.5 + p.Z * 3.6, 0.02, 0.98))
			end
		end,
	}
end

-- ---------------------------------------------------------------- Icicle
do
	local function carved(q: number, v: number, side: number): number
		return (0.010 + 0.009 * sin(q * 4 + v * 3 * side) + 0.007 * sin(q * 9.5 + v * 6) + 0.005 * sin(v * 9 + q * 17 * side)) * step(3.86, 3.74, q)
	end
	local SNOW, ICE = RGB(246, 250, 255), RGB(112, 184, 236)
	StickDesigns.icicle = {
		main = function(s)
			local wx, wy = s.q + 0.12 * noise(s.q * 5, s.d * 5, 2), s.d + 0.08 * noise(s.q * 5, s.d * 5, 7)
			local _, border = cells(wx * 5, wy * 5)
			local crack = step(0.045, 0.01, border)
			local clearer = step(1.7, 2.0, s.q) * step(2.95, 2.65, s.q)
			local frost = step(0.56 + 0.3 * clearer, 0.82 + 0.3 * clearer, fbm(s.q * 8, s.d * 10, 3, 5))
			local deep = fbm(s.q * 2.4, s.d * 5, 12, 3)
			-- Blue enough to stand out on the white rink.
			local c = V(14, 76, 150):Lerp(V(52, 140, 212), deep)
			local white = max(frost * 0.5, crack * 0.7)
			return c:Lerp(V(240, 249, 255), white), 0.012 * fbm(s.q * 7, s.d * 12, 21, 3) - 0.004 * crack, 0.06 + 0.5 * white, 0
		end,
		wrap = function(s) -- packed snow
			local lump = fbm(s.q * 22, s.d * 22, 5, 4)
			local t = turns(s, 0.16)
			return V(214, 228, 244):Lerp(V(250, 252, 255), lump) * (0.88 + 0.12 * step(0, 0.2, t)), 0.010 * lump + 0.007 * t, 0.9, 0
		end,
		shapes = function(design)
			-- Solid ice, so the rink never shows through. The fish lies in a shallow pocket in both
			-- faces, under a thin clear layer; the edges stay full, or the stick looks pinched there.
			local function pocket(q: number, v: number): boolean
				return q > 1.80 and q < 2.58 and abs(v - 0.5) < 0.21
			end
			local shaft = design:shape("Shaft", { picture = "main" })
			shaft:sleeve(0.42, 5.10, 90, function(q, v, side)
				local pad = carved(q, v, side)
				return if pocket(q, v) then min(pad, -0.012) else pad
			end, mainUV)
			design:shape("Window", { picture = "main", clear = 0.6 }):sleeve(1.76, 2.62, 16, function(q, v, side)
				local pad = carved(q, v, side)
				return if pocket(q, v) then max(pad, 0.004) else pad - 0.008
			end, mainUV)
			-- A small fish, frozen on its way to the heel.
			local fish = design:shape("Fish", { material = Enum.Material.Neon })
			local orange, light, at = RGB(255, 112, 24), RGB(255, 176, 70), 2.32
			fish:ball(V(at, 0, 0), 0.050, orange, V(2.0, 1.42, 1.0), nil, 8)
			for side = -1, 1, 2 do
				local n = side * 0.052
				fish:sheet({ { V(at + 0.08, n, -0.006), V(at + 0.08, n, 0.006) }, { V(at + 0.17, n, -0.056), V(at + 0.17, n, 0.056) } }, light)
				fish:sheet({ { V(at - 0.04, n, -0.040), V(at + 0.06, n, -0.034) }, { V(at + 0.01, n, -0.066), V(at + 0.05, n, -0.056) } }, light)
				fish:ball(V(at - 0.064, side * 0.054, -0.010), 0.014, RGB(255, 255, 255), nil, nil, 4)
				fish:ball(V(at - 0.069, side * 0.064, -0.010), 0.008, RGB(10, 10, 14), nil, nil, 4)
			end
			for _ = 1, 9 do
				fish:ball(V(at - 0.13 - some(0, 0.34), (if some(0, 1) > 0.5 then 1 else -1) * 0.052, some(-0.05, 0.04)), some(0.004, 0.009), RGB(235, 250, 255), nil, nil, 3)
			end
			local ice = design:shape("Icicles", { clear = 0.06, reflect = 0.1 })
			for i = 0, 25 do -- hanging straight down
				local q = 0.72 + 0.118 * i + some(-0.04, 0.04)
				local top = V(q, some(-0.025, 0.025), 0.062)
				ice:cone(top, top + BLADE_DOWN * some(0.09, 0.26), some(0.018, 0.032), 0.001, ICE, 7)
			end
			local snow = design:shape("Snow", {})
			local function cover(q: number, side: number): number
				return 0.085 + 0.035 * sin(q * 13 + side) + 0.03 * noise(q * 9, side, 3)
			end
			local function thick(q: number, part: number): number
				return 0.034 + 0.016 * sin(q * 21 + part) + 0.03 * noise(q * 8, part * 2, 5)
			end
			snow:drape(0.55, 1.05, 20, cover, thick, SNOW)
			snow:drape(3.30, 3.74, 18, cover, thick, SNOW)
			local pack = design:shape("BladeSnow", { cover = true }, true)
			pack:drape(-0.52, -0.12, 16, function(q, side)
				return 0.105 + 0.03 * sin(q * 11 + side) + 0.05 * noise(q * 7, side, 9)
			end, function(q, part)
				return 0.022 + 0.008 * sin(q * 19 + part * 2)
			end, SNOW)
			local knob = design:shape("Knob", { clear = 0.04, reflect = 0.1 })
			knob:lathe(CFrame.new(5.14, 0, 0), { { -0.11, 0 }, { -0.09, 0.070 }, { -0.01, 0.125 }, { 0.06, 0.095 }, { 0.10, 0 } }, { ICE, RGB(170, 218, 248), ICE, RGB(170, 218, 248) }, 7, true)
			for i = 0, 4 do
				local a = i * TURN / 5
				knob:cone(V(5.16, 0.05 * cos(a), 0.05 * sin(a)), V(5.29, 0.105 * cos(a), 0.105 * sin(a)), 0.030, 0.002, RGB(226, 246, 255), 5)
			end
		end,
	}
end

-- ---------------------------------------------------------------- Kintsugi
do
	local GOLD = V(255, 196, 92)
	StickDesigns.kintsugi = {
		cut = 5.04,
		look = { glow = RGB(255, 170, 60), glowPower = 0.6 },
		wrapLook = { glow = RGB(255, 170, 60), glowPower = 0.25 },
		main = function(s)
			local wx, wy = s.q + 0.16 * noise(s.q * 2.6, s.d * 4, 4), s.d + 0.10 * noise(s.q * 2.6, s.d * 4, 15)
			local _, border, id = cells(wx * 3.2, wy * 4.2)
			local seam = step(0.050, 0.030, border)
			if noise(s.q * 1.4, 3, 6) > 0.02 then -- finer breaks here and there
				local _, fine = cells(wx * 7.4 + 20, wy * 8.4)
				seam = max(seam, step(0.062, 0.036, fine))
			end
			local c = V(20, 22, 28)
			if id > 0.76 then -- a shard from another pot
				local far = cells(s.q * 13, s.d * 13)
				local petal = step(0.07, 0.04, abs(far - 0.36)) + step(0.13, 0.09, far)
				c = V(240, 241, 236):Lerp(V(42, 84, 176), min(1, petal))
			end
			return c:Lerp(GOLD, seam), 0.006 * seam, 0.08 + 0.22 * seam, seam
		end,
		wrap = function(s) -- dark silk, crossed with gold cord like a sword's grip
			local weave = 0.5 + 0.25 * sin((s.q + s.d) * 260) + 0.25 * sin((s.q - s.d) * 260)
			local c = V(30, 33, 50):Lerp(V(58, 64, 94), weave)
			if s.blade then
				return c, 0.001 * weave, 0.55, 0
			end
			local x = ((s.q - GRIP) / 0.235) % 1
			local a, b = abs(x - s.v), abs(x - (1 - s.v))
			local line = min(a, 1 - a, b, 1 - b) * 0.18
			local cord = step(0.017, 0.012, line)
			local twist = 0.82 + 0.18 * sin(s.q * 330)
			return c:Lerp(GOLD * twist, cord), 0.001 * weave + 0.012 * cord, 0.55 - 0.25 * cord, cord
		end,
		shapes = function(design)
			local gold = design:shape("Gold", { material = Enum.Material.Metal, reflect = 0.14 })
			local color = RGB(255, 200, 100)
			gold:sleeve(3.73, 3.80, 6, function(q)
				return 0.010 + 0.006 * sin((q - 3.73) / 0.07 * math.pi)
			end, color)
			gold:sleeve(0.585, 0.625, 4, function(q)
				return 0.004 + 0.006 * sin((q - 0.585) / 0.04 * math.pi)
			end, color)
			gold:lathe(CFrame.new(4.99, 0, 0), { { 0, 0 }, { 0, 0.100 }, { 0.015, 0.112 }, { 0.045, 0.112 }, { 0.06, 0.09 }, { 0.06, 0 } }, color, 18, true)
			gold:ring(CFrame.new(5.225, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), 0.046, 0.013, color, 18, 6)
			local knob = design:shape("Knob", { picture = "main", glow = RGB(255, 170, 60), glowPower = 0.6 })
			local profile = {}
			for i = 0, 10 do
				local a = math.pi * i / 10
				profile[i + 1] = { -cos(a) * 0.100, sin(a) * 0.112 }
			end
			knob:lathe(CFrame.new(5.14, 0, 0), profile, RGB(20, 20, 20), 18, false)
			for i, p in knob.points do
				knob.uvs[i] = mainUV(1.6 + (p.X - 5.14) * 1.4 + 0.5 * abs(p.Y), clamp(0.5 + p.Z * 3.6, 0.02, 0.98))
			end
		end,
	}
end

-- ---------------------------------------------------------------- Galaxy
StickDesigns.galaxy = {
	cut = 5.04,
	live = StickGalaxy.content,
	wrap = function(s) -- deep space with a few still stars
		local t = turns(s, 0.17)
		local far, _, id = cells(s.q * 17, s.d * 17)
		local star = if id > 0.55 then step(0.13, 0.05, far) else 0
		local haze = step(0.45, 0.8, fbm(s.q * 5, s.d * 7, 3, 3))
		return (V(22, 18, 44):Lerp(V(62, 34, 104), haze) * (0.7 + 0.3 * step(0, 0.12, t))):Lerp(V(255, 255, 255), star), 0.007 * t, 0.6, star
	end,
	wrapLook = { glow = RGB(225, 230, 255), glowPower = 1.5 },
	shapes = function(design)
		local trim = design:shape("Trim", { material = Enum.Material.Metal, reflect = 0.12 })
		local silver = RGB(196, 184, 228)
		trim:sleeve(3.765, 3.795, 2, 0.012, silver)
		trim:sleeve(4.985, 5.02, 2, 0.020, silver)
		local sun = design:shape("Knob", { material = Enum.Material.Neon })
		local c = V(5.12, 0, 0)
		local hot = { RGB(255, 112, 24), RGB(255, 158, 44), RGB(255, 206, 92), RGB(255, 178, 60), RGB(255, 226, 130), RGB(255, 150, 40), RGB(255, 196, 80), RGB(255, 120, 28) }
		local profile = {}
		for i = 0, 8 do
			local a = math.pi * i / 8
			profile[i + 1] = { -cos(a) * 0.105, sin(a) * 0.105 }
		end
		sun:lathe(CFrame.new(c) * CFrame.Angles(0, 0.5, 0.4), profile, hot, 16, false)
		-- Two planets on their rings, close to the sun.
		local tilt = CFrame.new(c) * CFrame.Angles(0.35, 0, math.pi / 2 - 0.35)
		local function orbit(name: string, r: number, spin: number, where: number, fill: any)
			local o = design:shape(name, { material = Enum.Material.SmoothPlastic, spin = spin, axis = tilt })
			o:ring(tilt * CFrame.Angles(math.pi / 2, 0, 0), r, 0.0028, silver, 32, 4)
			fill(o, tilt * V(r * cos(where), 0, r * sin(where)))
		end
		orbit("InnerOrbit", 0.150, 0.32, 0.6, function(o, p)
			o:ball(p, 0.022, RGB(70, 140, 240), nil, nil, 6)
		end)
		orbit("OuterOrbit", 0.198, 0.17, 2.6, function(o, p)
			o:ball(p, 0.028, RGB(238, 192, 122), nil, nil, 6)
			o:ring(CFrame.new(p) * tilt.Rotation * CFrame.Angles(math.pi / 2 + 0.4, 0, 0), 0.046, 0.006, RGB(214, 176, 128), 18, 4)
		end)
	end,
}

-- ---------------------------------------------------------------- Tapes
-- For any stick (TapeCosmetics ids): wrap paints the handle's and the blade's, shapes adds pieces
-- to the handle.
local Tapes: { [string]: any } = {}
StickDesigns.Tapes = Tapes

Tapes.skate_lace = {
	wrap = function(s) -- a skate's leather, laced crosswise all the way
		local round = s.d / max(0.05, s.v) -- the way round this face
		local pitch = if s.blade then 0.36 else 0.21
		local t = s.q / pitch - floor(s.q / pitch)
		local lean = pitch / sqrt(pitch * pitch + round * round) * round
		local one, two = abs(s.v - t) * lean, abs(s.v - 1 + t) * lean
		local over = if floor(s.q / pitch) % 2 == 0 then one else two
		local far = min(one, two)
		local leather = fbm(s.q * 22, s.d * 22, 4, 3)
		if far > 0.022 then
			local dark = 0.55 + 0.45 * step(0.022, 0.05, far)
			return V(58, 48, 48) * ((0.7 + 0.5 * leather) * dark), 0.003 * leather, 0.55, 0
		end
		local top = over <= 0.022
		local edge = if top then over else far
		local weave = 0.5 + 0.5 * sin((s.q + s.d) * 260) * sin((s.q - s.d) * 260)
		return V(238, 236, 226) * ((0.78 + 0.22 * weave) * (1 - 0.45 * step(0.012, 0.022, edge))), (if top then 0.018 else 0.012) - 14 * edge * edge, 0.85, 0
	end,
	shapes = function(design)
		local bow = design:shape("Bow", { material = Enum.Material.Fabric })
		local lace, tip = RGB(238, 236, 226), RGB(196, 160, 90)
		local knot = V(4.80, 0, -0.106)
		bow:ball(knot, 0.030, lace, V(1.1, 1, 0.8))
		for side = -1, 1, 2 do
			local loop = {}
			for i = 0, 11 do
				local a = TURN * i / 12
				loop[i + 1] = knot + V(0.052 * sin(a) + 0.02 * (1 - cos(a)), side * 0.082 * (1 - cos(a)), -0.022 * (1 - cos(a)))
			end
			bow:tube(loop, 0.0115, lace, 6, true)
			local out = knot + V(-0.15, side * 0.115, 0.055)
			bow:tube({ knot, knot + V(-0.05, side * 0.055, -0.03), knot + V(-0.11, side * 0.10, -0.004), out }, 0.0105, lace, 6)
			bow:cone(out, out + V(-0.035, side * 0.006, 0.025), 0.0115, 0.009, tip, 6)
		end
	end,
}

Tapes.knit = {
	wrap = function(s) -- rows of little Vs, in Grandma's stripes
		local wide, tall = 0.050, 0.043
		local across = s.d / wide
		local col, u = floor(across), across - floor(across) - 0.5
		local along = s.q / tall + abs(u) * 1.3
		local row, t = floor(along), along - floor(along)
		local strand = 1 - (2 * t - 1) ^ 2
		local plump = strand * (0.35 + 0.65 * abs(sin(u * TURN))) -- two legs to a stitch
		local r = row % 16
		local red, cream, green = V(190, 40, 46), V(242, 230, 204), V(34, 108, 92)
		local c = red
		if r == 5 or r == 11 then
			c = cream
		elseif r >= 6 and r <= 10 then
			local x = abs(col % 6 - 3) -- a row of diamonds
			c = if x == abs(r - 8) or (r == 8 and x == 0) then cream else green
		elseif r == 13 or r == 0 then
			c = if (col + row) % 2 == 0 then cream else red
		end
		local fuzz = noise(s.q * 90, s.d * 90, 2)
		return c * (0.50 + 0.52 * plump + 0.10 * fuzz), 0.016 * plump, 0.95, 0
	end,
	shapes = function(design)
		local sock = design:shape("Cuff", { picture = "wrap" })
		sock:sleeve(3.77, 3.89, 8, function(q)
			return 0.020 + 0.018 * sqrt(max(0, 1 - ((q - 3.83) / 0.061) ^ 2))
		end, function(q, v)
			return wrapUV(q + 0.09, v)
		end)
		local thread = design:shape("Thread", { material = Enum.Material.Fabric })
		local at = V(3.79, 0.03, 0.10)
		local points = {}
		for i = 0, 14 do
			local t = i / 14
			points[i + 1] = at + BLADE_DOWN * (0.34 * t) + V(0.018 * sin(t * 16) * t, 0.03 * sin(t * 13) * t, 0.012 * sin(t * 16) * t)
		end
		thread:tube(points, 0.0085, RGB(190, 40, 46), 5)
	end,
}

Tapes.dragon_scale = {
	wrap = function(s) -- each row of scales lies over the one below it
		local size = if s.blade then 0.115 else 0.082
		local x, y = s.d / size, s.q / size * 1.6
		for k = floor(y) + 2, floor(y) - 1, -1 do
			local shift = if k % 2 == 0 then 0 else 0.5
			local col = floor(x + shift)
			local dx, dy = x + shift - col - 0.5, (y - k) / 1.6
			local far = sqrt(dx * dx * 1.25 + dy * dy)
			if far < 0.68 and dy < 0.42 then
				local id = hash(col, k)
				local rim = step(0.54, 0.66, far)
				local ridge = step(0.07, 0.0, abs(dx))
				local c = V(14, 58, 50):Lerp(V(48, 138, 100), step(0.1, -0.6, dy)):Lerp(V(78, 44, 120), 0.55 * step(0.62, 0.95, id))
				c = c * (0.7 + 0.4 * id) + V(40, 46, 36) * ridge
				return c:Lerp(V(206, 178, 96), rim * 0.85), 0.020 - 0.022 * (dy + 0.5) + 0.003 * ridge - 0.006 * rim, 0.30, 0.55 + 0.3 * rim
			end
		end
		return V(8, 20, 20), 0, 0.6, 0.3
	end,
	shapes = function(design)
		local spikes = design:shape("Spikes", { reflect = 0.08 })
		for i = 0, 6 do -- a ridge along the top
			local q = 3.96 + i * 0.15
			spikes:cone(V(q, 0, -0.080), V(q + 0.055, 0, -0.080 - 0.075 + 0.004 * i), 0.030, 0.002, if i % 2 == 0 then RGB(206, 178, 96) else RGB(176, 146, 74), 6)
		end
	end,
}

return StickDesigns
