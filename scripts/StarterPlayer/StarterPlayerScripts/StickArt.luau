--!native
-- StickArt (client only): builds the designed sticks (docs/COSMETICS_PLAN.md §4) from the
-- recipes in StickDesigns. Look only, like everything in StickVisuals. Nothing is uploaded: the
-- textures are painted and the extra shapes modeled here, once per design, the first time
-- someone's stick needs it. It needs "Allow Mesh / Image APIs" in Experience Settings; without
-- it (or if anything here fails) the stick keeps its plain colors.
--
-- Stick space, used by all recipes: the origin is the heel, +X runs up the shaft (butt at 5.2),
-- Y is the blade's face normal and Z goes across, in studs. In the stick's usual pose "down"
-- is toward -X and +Z.
--
-- Places on the surface are (q, v, side): q runs along the stick (-1.4 toe, 0 heel, 5.2 butt),
-- v goes round it from its top edge (0) over the face to its bottom edge (1), and side is -1 or
-- 1 for the two faces. Both faces show the same picture.

local AssetService = game:GetService("AssetService")

local StickArt = {}

local C = math.sqrt(0.5)
local STICK = CFrame.fromMatrix(Vector3.new(-0.7, 0, 0), Vector3.new(-C, C, 0), Vector3.new(0, 0, -1), Vector3.new(-C, -C, 0))
local Q0, Q_LENGTH = -1.45, 6.7 -- the main picture: toe to butt
local MAIN_W, WRAP_W, H = 1024, 512, 64
local BLADE_END, GRIP_START, WRAP_LENGTH = 1.45, 3.72, 1.55 -- the wrap picture: blade tape | grip
local BUDGET, BUDGET_MOST = 0.25, 0.012 -- painting: this share of a frame, and at most these seconds
StickArt.Q0, StickArt.QLength = Q0, Q_LENGTH

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
StickArt.smooth = smooth

-- ---------------------------------------------------------------- the stick's shape
-- Half sizes of the section at q: through the faces, and across.
local function shaftHalf(q: number): (number, number)
	local t = smooth((q - 0.45) / 1.4)
	return (0.095 + 0.025 * t) / 2, (0.125 + 0.035 * t) / 2
end
local function bladeHalf(t: number): (number, number)
	local s = math.clamp(t / 1.4, 0, 1)
	return 0.025 - 0.010 * s, 0.125 + 0.015 * s
end
local function onBlade(t: number, h: number, n: number): Vector3
	return Vector3.new(C * (h - t), n, -C * (t + h))
end
StickArt.onBlade = onBlade

-- Round the section: v -> how far off the middle through the faces (>= 0) and across.
local function around(v: number, hn: number, hs: number): (number, number)
	local d = v * (2 * hn + 2 * hs)
	if d < hn then
		return d, -hs
	elseif d <= hn + 2 * hs then
		return hn, d - hn - hs
	end
	return 2 * hn + 2 * hs - d, hs
end
local function roundInv(n: number, s: number, hn: number, hs: number): number
	local a, b = math.abs(n) / hn, s / hs
	local total = 2 * hn + 2 * hs
	if a >= math.abs(b) then
		return (hn + hs + math.clamp(b, -1, 1) * hs) / total
	elseif b > 0 then
		return 1 - math.min(math.abs(n), hn) / total
	end
	return math.min(math.abs(n), hn) / total
end

-- A point on the surface, `pad` studs outside it, with softened corners.
local function surface(q: number, v: number, side: number, pad: number): Vector3
	local function edge(hn: number, hs: number): (number, number)
		local n, s = around(v, hn, hs)
		local a, b = n / hn, s / hs
		local soft = (a ^ 6 + math.abs(b) ^ 6) ^ (-1 / 6)
		n, s = n * soft, s * soft
		local on, os = a ^ 3, math.sign(b) * math.abs(b) ^ 3
		local long = math.sqrt(on * on + os * os)
		return (n + pad * on / long) * side, s + pad * os / long
	end
	local w = smooth((q + 0.3) / 0.6)
	local p = Vector3.zero
	if w > 0 then
		local n, s = edge(shaftHalf(q))
		p += Vector3.new(q, n, s) * w
	end
	if w < 1 then
		local t = math.max(0, -q)
		local n, s = edge(bladeHalf(t))
		local e = math.min(1, t / 1.4)
		p += onBlade(t, -0.025 + 0.015 * e - s, 0.05 * e * e + n) * (1 - w)
	end
	return p
end
StickArt.surface = surface

-- Which (q, v) a point of the normal stick model (the model's frame) sits at.
local function place(modelPoint: Vector3): (number, number)
	local p = STICK:PointToObjectSpace(modelPoint)
	local w = math.clamp((p.X * math.cos(math.pi / 8) + p.Z * math.sin(math.pi / 8) + 0.3) / 0.6, 0, 1)
	w = w * w * w * (w * (6 * w - 15) + 10)
	local q, v = 0, 0
	if w > 0 then
		local hn, hs = shaftHalf(p.X)
		q += w * p.X
		v += w * roundInv(p.Y, p.Z, hn, hs)
	end
	if w < 1 then
		local t, h = -C * (p.X + p.Z), C * (p.X - p.Z)
		local e = math.clamp(t / 1.4, 0, 1)
		local hn, hs = bladeHalf(t)
		q -= (1 - w) * t
		v += (1 - w) * roundInv(p.Y - 0.05 * e * e, -0.025 + 0.015 * e - h, hn, hs)
	end
	return q, v
end

local function mainUV(q: number, v: number): Vector2
	return Vector2.new((q - Q0) / Q_LENGTH, v)
end
local function wrapUV(q: number, v: number): Vector2
	if q < 1.5 then
		return Vector2.new(math.clamp((q + BLADE_END) / WRAP_LENGTH, 0.005, 0.995) / 2, v)
	end
	return Vector2.new(0.5 + math.clamp((q - GRIP_START) / WRAP_LENGTH, 0.005, 0.995) / 2, v)
end
StickArt.mainUV, StickArt.wrapUV = mainUV, wrapUV

-- ---------------------------------------------------------------- pictures
export type Spot = { q: number, v: number, n: number, s: number, d: number, x: number, y: number, z: number, blade: boolean }
-- A painter gets a spot (n, s: off the middle through the faces and across; d: studs round from
-- the top edge; x, y, z: stick space) and returns color (0-255), height (studs), roughness, metal.
export type Painter = (Spot) -> (Vector3, number, number, number)
export type Picture = { color: Content, normal: Content, rough: Content, metal: Content }

local nextBreath, lastFrame = 0, -1
local function breathe() -- a long job, spread over many frames
	while os.clock() > nextBreath do
		local dt = task.wait()
		if time() ~= lastFrame then -- all designs being built share one budget a frame
			lastFrame = time()
			nextBreath = os.clock() + math.min(dt * BUDGET, BUDGET_MOST)
		end
	end
end

local function toImage(pixels: buffer, w: number, h: number): Content
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
	img:WritePixelsBuffer(Vector2.zero, img.Size, pixels)
	return Content.fromObject(img)
end

local function picture(paint: Painter, w: number, whereIs: (number) -> number): Picture
	local color, normal = buffer.create(w * H * 4), buffer.create(w * H * 4)
	local rough, metal = buffer.create(w * H), buffer.create(w * H) -- (a quarter each, 4 bytes a pixel)
	local high = table.create(w * H, 0)
	local spot: Spot = { q = 0, v = 0, n = 0, s = 0, d = 0, x = 0, y = 0, z = 0, blade = false }
	local floor, clamp = math.floor, math.clamp
	for x = 0, w - 1 do
		breathe()
		local q = whereIs((x + 0.5) / w)
		spot.q, spot.blade = q, q < 0
		for y = 0, H - 1 do
			local v = (y + 0.5) / H
			local hn, hs = 0, 0
			if q < 0 then
				hn, hs = bladeHalf(-q)
			else
				hn, hs = shaftHalf(q)
			end
			local n, s = around(v, hn, hs)
			local p = surface(q, v, -1, 0)
			spot.v, spot.n, spot.s, spot.d = v, n, s, v * 2 * (hn + hs)
			spot.x, spot.y, spot.z = p.X, p.Y, p.Z
			local c, up, r, m = paint(spot)
			local i = y * w + x
			buffer.writeu32(color, i * 4, floor(clamp(c.X, 0, 255)) + floor(clamp(c.Y, 0, 255)) * 256 + floor(clamp(c.Z, 0, 255)) * 65536 + 4278190080)
			high[i + 1] = up
			if x % 2 == 0 and y % 2 == 0 then
				local k = (y // 2) * (w // 2) + x // 2
				buffer.writeu32(rough, k * 4, floor(clamp(r, 0, 1) * 255) * 65793 + 4278190080)
				buffer.writeu32(metal, k * 4, floor(clamp(m, 0, 1) * 255) * 65793 + 4278190080)
			end
		end
	end
	-- Bumps: how the height changes from pixel to pixel.
	local stepX, stepY = Q_LENGTH / MAIN_W * 2, 0.0047 * 2
	for x = 0, w - 1 do
		breathe()
		for y = 0, H - 1 do
			local row = y * w + 1
			local dx = (high[row + math.min(x + 1, w - 1)] - high[row + math.max(x - 1, 0)]) / stepX
			local dy = (high[math.min(y + 1, H - 1) * w + x + 1] - high[math.max(y - 1, 0) * w + x + 1]) / stepY
			local long = math.sqrt(dx * dx + dy * dy + 1)
			buffer.writeu32(normal, (row - 1 + x) * 4, floor(127.5 - 127.5 * dx / long) + floor(127.5 + 127.5 * dy / long) * 256 + floor(127.5 + 127.5 / long) * 65536 + 4278190080)
		end
	end
	return { color = toImage(color, w, H), normal = toImage(normal, w, H), rough = toImage(rough, w // 2, H // 2), metal = toImage(metal, w // 2, H // 2) }
end

-- ---------------------------------------------------------------- shapes
type Look = {
	material: Enum.Material?,
	reflect: number?,
	clear: number?, -- transparency
	picture: ("main" | "wrap")?, -- textured like the stick or its tape, not in flat colors
	glow: Color3?, -- with a picture: its metal parts give off this light
	glowPower: number?,
	cover: boolean?, -- lies over the blade: left out when the player tapes the blade
	spin: number?, -- turns a second, round `axis`
	axis: CFrame?, -- stick space; it spins round this frame's Y
}
local Shape = {}
Shape.__index = Shape
export type Shape = typeof(setmetatable({} :: { name: string, look: Look, points: { Vector3 }, uvs: { Vector2 }, faces: { number }, palette: any }, Shape))

-- Flat colors live in one 16 x 16 picture, a pixel each.
local function colorUV(palette: any, c: Color3): Vector2
	local key = c:ToHex()
	local i = palette.at[key]
	if not i then
		i = #palette.list
		assert(i < 256, "too many colors")
		palette.at[key] = i
		table.insert(palette.list, c)
	end
	return Vector2.new((i % 16 + 0.5) / 16, (i // 16 + 0.5) / 16)
end

function Shape.point(self: Shape, p: Vector3, uv: Vector2): number
	table.insert(self.points, p)
	table.insert(self.uvs, uv)
	return #self.points
end
function Shape.tri(self: Shape, a: number, b: number, c: number)
	local p = self.points
	if (p[b] - p[a]):Cross(p[c] - p[a]).Magnitude > 1e-9 then
		table.insert(self.faces, a)
		table.insert(self.faces, b)
		table.insert(self.faces, c)
	end
end
function Shape.quad(self: Shape, a: number, b: number, c: number, d: number)
	self:tri(a, b, c)
	self:tri(a, c, d)
end

-- A turned shape round cf's X axis: profile = { {x, radius}, ... } with x rising. `hard` keeps
-- the edges between its bands sharp. color: a Color3, or one per band.
function Shape.lathe(self: Shape, cf: CFrame, profile: { { number } }, color: any, sides: number?, hard: boolean?, squash: Vector2?)
	local count = sides or 10
	local flat = squash or Vector2.one
	local function ringAt(i: number, band: number): { number }
		local uv = colorUV(self.palette, if typeof(color) == "table" then color[band] else color)
		local out = {}
		for k = 0, count - 1 do
			local a = k / count * 2 * math.pi
			out[k + 1] = self:point(cf * Vector3.new(profile[i][1], math.cos(a) * profile[i][2] * flat.X, math.sin(a) * profile[i][2] * flat.Y), uv)
		end
		return out
	end
	local before = ringAt(1, 1)
	for i = 2, #profile do
		if hard and i > 2 then
			before = ringAt(i - 1, i - 1)
		end
		local now = ringAt(i, i - 1)
		for k = 1, count do
			local j = k % count + 1
			self:quad(before[k], before[j], now[j], now[k])
		end
		before = now
	end
end
function Shape.ball(self: Shape, p: Vector3, r: number, color: Color3, size: Vector3?, turn: CFrame?, rings: number?)
	local n, by = rings or 6, size or Vector3.one
	local profile = {}
	for i = 0, n do
		local a = math.pi * i / n
		profile[i + 1] = { -math.cos(a) * r * by.X, math.sin(a) * r }
	end
	self:lathe(CFrame.new(p) * (turn or CFrame.identity), profile, color, n + 4, false, Vector2.new(by.Y, by.Z))
end
local function along(a: Vector3, b: Vector3): CFrame -- X from a to b
	local x = (b - a).Unit
	local y = (if math.abs(x.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis)
	local z = x:Cross(y).Unit
	return CFrame.fromMatrix(a, x, z:Cross(x), z)
end
function Shape.cone(self: Shape, a: Vector3, b: Vector3, ra: number, rb: number, color: Color3, sides: number?)
	self:lathe(along(a, b), { { 0, 0 }, { 0, ra }, { (b - a).Magnitude, rb }, { (b - a).Magnitude, 0 } }, color, sides, true)
end
function Shape.box(self: Shape, cf: CFrame, size: Vector3, color: Color3)
	local uv = colorUV(self.palette, color)
	for _, f in { { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }, { Vector3.yAxis, Vector3.zAxis, Vector3.xAxis }, { Vector3.zAxis, Vector3.xAxis, Vector3.yAxis } } do
		for _, way in { -1, 1 } do
			local out, a, b = f[1] * way, f[2] * way, f[3]
			local ids = {}
			for i, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
				ids[i] = self:point(cf * ((out + a * c[1] + b * c[2]) * size / 2), uv)
			end
			self:quad(ids[1], ids[2], ids[3], ids[4])
		end
	end
end
-- A round tube through the points; closed joins the ends. radius can be a function of 0..1.
function Shape.tube(self: Shape, points: { Vector3 }, radius: any, color: Color3, sides: number?, closed: boolean?)
	local count, n = sides or 6, #points
	local uv = colorUV(self.palette, color)
	local rings = {}
	local up = Vector3.new(0.13, 0.97, 0.21)
	for i, p in points do
		local before = points[if closed then (i - 2) % n + 1 else math.max(1, i - 1)]
		local after = points[if closed then i % n + 1 else math.min(n, i + 1)]
		local t = (after - before).Unit
		local a = (up - t * up:Dot(t)).Unit
		up = a
		local b = t:Cross(a)
		local r = if typeof(radius) == "function" then radius((i - 1) / (n - 1)) else radius
		local ringOf = {}
		for k = 1, count do
			local turn = k / count * 2 * math.pi
			ringOf[k] = self:point(p + (a * math.cos(turn) + b * math.sin(turn)) * r, uv)
		end
		rings[i] = ringOf
	end
	for i = 1, if closed then n else n - 1 do
		local p, q = rings[i], rings[i % n + 1]
		for k = 1, count do
			local j = k % count + 1
			self:quad(p[k], p[j], q[j], q[k])
		end
	end
end
function Shape.ring(self: Shape, cf: CFrame, r: number, thick: number, color: Color3, segments: number?, sides: number?) -- round cf's Z
	local points = {}
	local n = segments or 14
	for i = 1, n do
		local a = i / n * 2 * math.pi
		points[i] = cf * Vector3.new(math.cos(a) * r, math.sin(a) * r, 0)
	end
	self:tube(points, thick, color, sides or 6, true)
end
-- A thin sheet through a grid of points (rows of the same length), seen from both sides.
function Shape.sheet(self: Shape, rows: { { Vector3 } }, paint: any)
	for _, way in { 1, -1 } do
		local ids = {}
		for i, row in rows do
			ids[i] = {}
			for k, p in row do
				local uv = if typeof(paint) == "function" then paint(i, k) else colorUV(self.palette, paint)
				-- (the back a hair away, or its shading would mix with the front's)
				ids[i][k] = self:point(p + Vector3.new(0, 0.0015 * way, 0), uv)
			end
		end
		for i = 1, #rows - 1 do
			for k = 1, #rows[i] - 1 do
				local a, b, c, d = ids[i][k], ids[i][k + 1], ids[i + 1][k + 1], ids[i + 1][k]
				local normal = (self.points[b] - self.points[a]):Cross(self.points[d] - self.points[a])
				if normal.Y * way >= 0 then
					self:quad(a, b, c, d)
				else
					self:quad(d, c, b, a)
				end
			end
		end
	end
end

local function samples(q: number): { number }
	local hn, hs = 0, 0
	if q < 0 then
		hn, hs = bladeHalf(-q)
	else
		hn, hs = shaftHalf(q)
	end
	local e = hn / (2 * hn + 2 * hs)
	return { 0, e * 0.6, e, e * 1.4, 0.3, 0.5, 0.7, 1 - e * 1.4, 1 - e, 1 - e * 0.6, 1 }
end
-- A sleeve round the stick from q0 to q1 (q0 < q1). pad(q, v, side) = studs outside the surface;
-- paint = a Color3, or uv(q, v). slide(q, v, side) moves points along the stick (torn ends).
function Shape.sleeve(self: Shape, q0: number, q1: number, rings: number, pad: any, paint: any, slide: any)
	local flat = if typeof(paint) == "Color3" then colorUV(self.palette, paint) else nil
	local before: { number }? = nil
	for i = 0, rings do
		local q = q0 + (q1 - q0) * i / rings
		local list = samples(q)
		local now, middle = {}, Vector3.zero
		for k = 1, 21 do -- up one face and down the other; the last point is the first again
			local v, side = if k <= 11 then list[k] else list[22 - k], if k <= 11 then -1 else 1
			local at = q + (if slide then slide(q, v, side) else 0)
			local p = surface(at, v, side, if typeof(pad) == "function" then pad(q, v, side) else pad)
			if k < 21 then
				now[k] = self:point(p, flat or paint(at, v))
				middle += p / 20
			else
				now[k] = now[1]
			end
		end
		if before then
			for k = 1, 20 do
				self:quad(now[k], now[k + 1], before[k + 1], before[k])
			end
		end
		if i == 0 or i == rings then -- close the end
			local ends = {}
			for k = 1, 20 do
				ends[k] = self:point(self.points[now[k]], self.uvs[now[k]])
			end
			local c = self:point(middle, self.uvs[now[1]])
			for k = 1, 20 do
				local j = k % 20 + 1
				if i == 0 then
					self:tri(c, ends[k], ends[j])
				else
					self:tri(c, ends[j], ends[k])
				end
			end
		end
		before = now
	end
end
-- Something soft lying over the top edge and down both faces: cover(q, side) = how far down
-- (studs from the top edge), thick(q, part) with part -1 .. 1 from hem to hem.
function Shape.drape(self: Shape, q0: number, q1: number, rings: number, cover: any, thick: any, color: Color3)
	local uv = colorUV(self.palette, color)
	local before: { number }? = nil
	local across = 14
	for i = 0, rings do
		local q = q0 + (q1 - q0) * i / rings
		local fade = smooth(math.min(i, rings - i) / 3)
		local hn, hs = 0, 0
		if q < 0 then
			hn, hs = bladeHalf(-q)
		else
			hn, hs = shaftHalf(q)
		end
		local now = {}
		for k = 0, across do
			local part = k / across * 2 - 1
			local side = if part < 0 then -1 else 1
			local far = math.abs(part)
			local v = math.clamp(far * cover(q, side) / (2 * hn + 2 * hs), 0, 0.98)
			local hem = math.sqrt(math.max(0, 1 - far ^ 6)) -- rounded off at the hem
			now[k + 1] = self:point(surface(q, v, side, thick(q, part) * hem * fade - 0.004 * (1 - hem * fade)), uv)
		end
		if before then
			for k = 1, across do
				self:quad(now[k + 1], before[k + 1], before[k], now[k])
			end
		end
		before = now
	end
end

-- ---------------------------------------------------------------- putting a design together
local Design = {}
Design.__index = Design
-- A piece of the design. Names of the normal stick's pieces (Shaft, Knob ...) replace that
-- piece; any other name is an extra one. `blade`: it rides the blade, not the shaft.
function Design.shape(self: any, name: string, look: Look?, blade: boolean?): Shape
	local s = setmetatable({ name = name, look = look or {}, points = {}, uvs = {}, faces = {}, palette = self.palette }, Shape)
	table.insert(self.shapes, { shape = s, blade = blade == true })
	return s :: any
end

-- There's room for only a few open meshes on a device: pieces are made one at a time, wait for
-- room, and are closed (bake) when done.
local busy = false
local function alone<T...>(job: (...any) -> T..., ...: any): T...
	while busy do
		task.wait()
	end
	busy = true
	local result = table.pack(pcall(job, ...))
	busy = false
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end
local function open(source: Content?): EditableMesh -- nil = an empty one
	local untilTime = os.clock() + 10
	while true do
		local ok, mesh = pcall(function()
			return if source then AssetService:CreateEditableMeshAsync(source, { FixedSize = true }) else AssetService:CreateEditableMesh()
		end)
		if ok and mesh then
			return mesh
		elseif os.clock() > untilTime then
			error("no room for a mesh: " .. tostring(mesh))
		end
		task.wait(0.25)
	end
end
StickArt.open = open

local function bake(mesh: EditableMesh): MeshPart
	-- A fixed copy, so the editable one's memory comes back.
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
	if result ~= Enum.CreateContentResult.Success then
		error("mesh: " .. tostring(result))
	end
	local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
	mesh:Destroy()
	return part
end
StickArt.bake = bake

-- The normal stick's pieces with a (q, v) layout, shared by all designs.
local base: { [string]: MeshPart } = {}
local fetched: { [string]: EditableMesh | "loading" } = {} -- their meshes, loaded ahead
-- With `cut`, what runs up under the knob ends there (q) instead, so it can't stick out of one.
local function newBasePiece(template: Model, name: string, cut: number?): MeshPart
	local key = name .. (cut or "")
	if not base[key] then
		local source = template:FindFirstChild(name) :: MeshPart
		while fetched[key] == "loading" do
			task.wait()
		end
		local mesh = (fetched[key] or open(source.MeshContent)) :: EditableMesh
		fetched[key] = nil
		local uvOf = if name == "BladeTape" or name == "GripTape" then wrapUV else mainUV
		for _, face in mesh:GetFaces() do
			breathe()
			local corners, uvs = mesh:GetFaceVertices(face), mesh:GetFaceUVs(face)
			for i, vertex in corners do
				mesh:SetUV(uvs[i], uvOf(place(source.CFrame * (mesh:GetPosition(vertex) :: Vector3))))
			end
		end
		local size, middle = source.Size, Vector3.zero
		if cut then
			local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
			for _, vertex in mesh:GetVertices() do
				local p = STICK:PointToObjectSpace(source.CFrame * (mesh:GetPosition(vertex) :: Vector3))
				local at = source.CFrame:PointToObjectSpace(STICK * Vector3.new(math.min(p.X, cut), p.Y, p.Z))
				mesh:SetPosition(vertex, at)
				low, high = low:Min(at), high:Max(at)
			end
			size, middle = high - low, (low + high) / 2
			for _, vertex in mesh:GetVertices() do
				mesh:SetPosition(vertex, (mesh:GetPosition(vertex) :: Vector3) - middle)
			end
		end
		local part = bake(mesh)
		part.CFrame = source.CFrame * CFrame.new(middle)
		part.Size = size
		base[key] = part
	end
	return base[key]
end
local function basePiece(template: Model, name: string, cut: number?): MeshPart
	return base[name .. (cut or "")] or alone(newBasePiece, template, name, cut)
end
local function fetch(template: Model, name: string, cut: number?)
	local key = name .. (cut or "")
	if base[key] or fetched[key] then
		return
	end
	fetched[key] = "loading"
	task.spawn(function()
		local ok, mesh = pcall(function()
			return open((template:FindFirstChild(name) :: MeshPart).MeshContent)
		end)
		fetched[key] = if ok then mesh else nil -- basePiece tries again, and reports it
	end)
end

local function build(shape: Shape): (MeshPart, Vector3)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in shape.points do
		local at = STICK * p
		low, high = low:Min(at), high:Max(at)
	end
	local middle = (low + high) / 2
	local mesh = open()
	local vertices, uvs = {}, {}
	for i, p in shape.points do
		breathe()
		vertices[i] = mesh:AddVertex(STICK * p - middle)
		uvs[i] = mesh:AddUV(shape.uvs[i])
	end
	local f = shape.faces
	for i = 1, #f, 3 do
		breathe()
		local face = mesh:AddTriangle(vertices[f[i]], vertices[f[i + 1]], vertices[f[i + 2]])
		mesh:SetFaceUVs(face, { uvs[f[i]], uvs[f[i + 1]], uvs[f[i + 2]] })
	end
	return bake(mesh), middle
end

type Item = { name: string, part: MeshPart, blade: boolean, at: CFrame, cover: boolean, spin: number?, axis: CFrame? }
type Kit = { state: "working" | "ready" | "failed", items: { Item } }
local kits: { [string]: Kit } = {}

local function skin(part: MeshPart, pic: Picture, look: Look)
	local maps: any = { ColorMap = pic.color, NormalMap = pic.normal, RoughnessMap = pic.rough, MetalnessMap = pic.metal }
	if look.glow then
		maps.EmissiveMask = pic.metal
	end
	local s = AssetService:CreateSurfaceAppearanceAsync(maps)
	if look.glow then
		s.EmissiveTint = look.glow
		s.EmissiveStrength = look.glowPower or 1
	end
	s.Parent = part
	part.Material = look.material or Enum.Material.SmoothPlastic
end

local function make(id: string, recipe: any, template: Model): { Item }
	local design = setmetatable({ shapes = {}, palette = { at = {}, list = {} } }, Design)
	recipe.shapes(design)
	local own: { [string]: boolean } = {}
	for _, entry in design.shapes do
		own[entry.shape.name] = true
	end
	local uses: { { name: string, wrap: boolean, cut: number? } } = {} -- the normal pieces it keeps
	for _, name in { "Blade", "Hosel", "Shaft", "BladeTape", "GripTape" } do
		local wrap = name == "BladeTape" or name == "GripTape"
		if not own[name] and (recipe.only == nil or recipe.only == name) and (if wrap then recipe.wrap else recipe.main or recipe.live) then
			local cut = if name == "Shaft" or name == "GripTape" then recipe.cut else nil
			table.insert(uses, { name = name, wrap = wrap, cut = cut })
			fetch(template, name, cut)
		end
	end
	local pictures: { [string]: Picture } = {}
	if recipe.main then
		pictures.main = picture(recipe.main, MAIN_W, function(u)
			return Q0 + u * Q_LENGTH
		end)
	end
	if recipe.wrap then
		pictures.wrap = recipe.painted or picture(recipe.wrap, WRAP_W, function(u)
			return if u < 0.5 then u * 2 * WRAP_LENGTH - BLADE_END else GRIP_START + (u * 2 - 1) * WRAP_LENGTH
		end)
	end
	if recipe.keep then
		recipe.keep.painted = pictures.wrap -- the handle and the blade share it
	end
	local items: { Item } = {}
	local function dressed(source: MeshPart, look: Look): MeshPart
		local part = source:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Color = Color3.new(1, 1, 1)
		part.Transparency = look.clear or 0
		part.Reflectance = look.reflect or 0
		return part
	end
	local flat: Content? = nil
	for _, entry in design.shapes do
		local shape, look = entry.shape, entry.shape.look
		if #shape.faces > 0 then
			local mesh, middle = alone(build, shape)
			local part = dressed(mesh, look)
			if look.picture then
				skin(part, pictures[look.picture], look)
			else
				if not flat then
					local img = AssetService:CreateEditableImage({ Size = Vector2.new(16, 16) })
					for i, c in design.palette.list do
						img:DrawRectangle(Vector2.new((i - 1) % 16, (i - 1) // 16), Vector2.one, c, 0, Enum.ImageCombineType.Overwrite)
					end
					flat = Content.fromObject(img)
				end
				part.TextureContent = flat :: Content
				part.Material = look.material or Enum.Material.SmoothPlastic
			end
			part.CastShadow = false
			table.insert(items, { name = shape.name, part = part, blade = entry.blade, at = CFrame.new(middle), cover = look.cover == true, spin = look.spin, axis = if look.axis then STICK * look.axis else nil })
		end
	end
	for _, use in uses do
		local source = basePiece(template, use.name, use.cut)
		local look: Look = (if use.wrap then recipe.wrapLook else recipe.look) or {}
		local part = dressed(source, look)
		if not use.wrap and recipe.live then
			part.TextureContent = recipe.live()
			part.Material = Enum.Material.Neon
		else
			skin(part, pictures[if use.wrap then "wrap" else "main"], look)
		end
		table.insert(items, { name = use.name, part = part, blade = false, at = source.CFrame, cover = false })
	end
	return items
end

-- Puts a design on a drawn stick. Yields the first time. Returns the pieces that are new or have
-- moved (in the model's frame), or nil when it couldn't. `recipe` is a StickDesigns entry.
export type Placed = { part: BasePart, blade: boolean, at: CFrame, spin: number?, axis: CFrame? }
local function kitFor(id: string, recipe: any, template: Model): Kit? -- nil = plain colors
	local kit = kits[id]
	if not kit then
		kit = { state = "working", items = {} }
		kits[id] = kit
		local ok, result = pcall(function()
			-- Studio test hook: shows what players without the image and mesh APIs see.
			assert(not workspace:GetAttribute("DevNoLiveLook"), "DevNoLiveLook")
			return make(id, recipe, template)
		end)
		if ok then
			kit.items = result
		else
			warn("[StickArt] plain colors for " .. id .. ": " .. tostring(result))
		end
		kit.state = if ok then "ready" else "failed"
	end
	while kit.state == "working" do
		task.wait()
	end
	return if kit.state == "ready" then kit else nil
end

-- Turns a piece of the drawn stick into the item.
local function wear(part: MeshPart, item: Item)
	part:ApplyMesh(item.part)
	part.Size = item.part.Size
	part.TextureContent = item.part.TextureContent
	part.Color, part.Material = item.part.Color, item.part.Material
	part.Transparency, part.Reflectance = item.part.Transparency, item.part.Reflectance
	for _, child in item.part:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child:Clone().Parent = part
		end
	end
end

function StickArt.dress(model: Model, template: Model, id: string, recipe: any): { Placed }?
	local kit = kitFor(id, recipe, template)
	if not kit or not model.Parent then
		return nil
	end
	local bladeTape = model:FindFirstChild("BladeTape")
	local covered = bladeTape ~= nil and bladeTape:GetAttribute("OwnTape") == true
	local placed: { Placed } = {}
	for _, item in kit.items do
		local part = model:FindFirstChild(item.name)
		if part and part:IsA("MeshPart") then
			if part:GetAttribute("OwnTape") then
				if item.name == "GripTape" and recipe.cut and not part:GetAttribute("Designed") then -- the player's tape, cut to the same length
					local texture = part.TextureContent
					part:ApplyMesh(item.part)
					part.Size, part.TextureContent = item.part.Size, texture
					table.insert(placed, { part = part :: BasePart, blade = false, at = item.at })
				end
				continue
			end
			wear(part, item)
		elseif item.name == "BladeTape" or item.name == "GripTape" or (item.cover and covered) then
			continue -- taken off by the player's tape choice
		else
			part = item.part:Clone()
			part.Name = item.name
			part.Parent = model
		end
		table.insert(placed, { part = part :: BasePart, blade = item.blade, at = item.at, spin = item.spin, axis = item.axis })
	end
	return placed
end

-- Puts a designed tape on one of a drawn stick's wraps (`name`: GripTape or BladeTape), with the
-- pieces it adds there. `cut` is the stick's own (basePiece). Otherwise like dress.
function StickArt.tape(model: Model, template: Model, name: string, id: string, tape: any, cut: number?): { Placed }?
	local grip = name == "GripTape"
	local kit = kitFor(id .. name .. (if grip and cut then cut else ""), {
		only = name,
		cut = cut,
		painted = tape.painted,
		wrap = function(s)
			return tape.wrap(s)
		end,
		wrapLook = tape.look,
		shapes = function(design)
			if grip and tape.shapes then
				tape.shapes(design)
			end
		end,
		keep = tape,
	}, template)
	if not kit or not model.Parent then
		return nil
	end
	local placed: { Placed } = {}
	for _, item in kit.items do
		local part = model:FindFirstChild(item.name)
		if item.name == name then
			if not part then
				continue
			end
			wear(part :: MeshPart, item)
		else
			part = item.part:Clone()
			part.Name = item.name
			part.Parent = model
		end
		table.insert(placed, { part = part :: BasePart, blade = item.blade, at = item.at })
	end
	return placed
end

return StickArt
