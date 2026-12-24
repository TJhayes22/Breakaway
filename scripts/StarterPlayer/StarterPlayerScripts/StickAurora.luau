--!strict
--!native
-- StickAurora (client only): the moving look of the Northern Lights stick
-- (docs/COSMETICS_PLAN.md §4). Look only, like everything in StickVisuals.
--
-- One small picture (an EditableImage) is redrawn a few dozen times a second, and every stick
-- with this skin shows that same picture, so ten of them cost the same as one. It needs
-- "Allow Mesh / Image APIs" in Experience Settings; without it (or if anything here fails)
-- the stick just keeps its plain colors.
--
-- The picture is a map of the stick: left to right runs from the toe, round the heel and up
-- the shaft, bottom to top runs across it. The normal stick meshes repeat their picture every
-- quarter stud, so prepare() makes copies of them laid out along that path instead. Their
-- shape, size and bones are unchanged.

local AssetService = game:GetService("AssetService")

local StickArt = require(script.Parent:WaitForChild("StickArt"))

local W, H = 384, 24
local STEP = 1 / 30 -- seconds between pictures, at most this often
local SLICES = 2 -- a picture is worked out over this many frames
local TURN = 2 * math.pi

-- The stick's canonical pose (StickVisuals, tools/blender/build_stick.py): heel at x = -0.7,
-- the shaft leaving it at 45 degrees.
local HEEL_X = -0.7
local DIAG = math.sqrt(0.5)
local U0, U_LENGTH = -1.45, 6.6 -- studs along the path: the picture's left edge and width

local StickAurora = {}

-- ---------------------------------------------------------------- colors
local function ramp(stops: { { any } }, at: number): Color3
	if at <= stops[1][1] then
		return stops[1][2]
	end
	for i = 2, #stops do
		local a, b = stops[i - 1], stops[i]
		if at <= b[1] then
			return a[2]:Lerp(b[2], (at - a[1]) / (b[1] - a[1]))
		end
	end
	return stops[#stops][2]
end

-- Lighter than they should look: the game's lighting deepens them.
local GREEN, TEAL = Color3.fromRGB(90, 255, 160), Color3.fromRGB(75, 240, 225)
local BLUE, VIOLET = Color3.fromRGB(105, 150, 255), Color3.fromRGB(200, 115, 255)
local DEEP, INDIGO, PINK = Color3.fromRGB(55, 170, 235), Color3.fromRGB(140, 100, 250), Color3.fromRGB(250, 95, 200)
local NIGHT_LOW, NIGHT_HIGH = Color3.fromRGB(8, 32, 48), Color3.fromRGB(34, 22, 72)

local N = 128 -- steps in the tables below
local front = { r = table.create(N, 0), g = table.create(N, 0), b = table.create(N, 0), light = table.create(N, 0) }
local back = { r = table.create(N, 0), g = table.create(N, 0), b = table.create(N, 0), light = table.create(N, 0) }

-- How bright a curtain is above its lower edge: a quick rise, then a long fade.
local function curtainLight(at: number, soft: number, fall: number): number
	if at < soft then
		local t = at / soft
		return t * t * (3 - 2 * t)
	elseif at < soft + fall * 0.45 then
		return 1 - 0.35 * (at - soft) / (fall * 0.45)
	end
	return math.max(0, 0.65 * (1 - (at - soft - fall * 0.45) / (fall * 0.55)))
end

for i = 1, N do
	local at = (i - 1) / (N - 1)
	local a = ramp({ { 0.05, GREEN }, { 0.32, TEAL }, { 0.58, BLUE }, { 0.85, VIOLET } }, at)
	front.r[i], front.g[i], front.b[i] = a.R * 255, a.G * 255, a.B * 255
	front.light[i] = curtainLight(at, 0.14, 0.85)
	local b = ramp({ { 0.10, DEEP }, { 0.40, INDIGO }, { 0.75, PINK } }, at)
	back.r[i], back.g[i], back.b[i] = b.R * 255 * 0.7, b.G * 255 * 0.7, b.B * 255 * 0.7
	back.light[i] = curtainLight(at, 0.24, 0.80)
end

-- The night sky behind it, stars included: never changes.
local night = { r = table.create(W * H, 0), g = table.create(W * H, 0), b = table.create(W * H, 0) }
for y = 0, H - 1 do
	local c = NIGHT_LOW:Lerp(NIGHT_HIGH, 1 - y / (H - 1))
	for x = 0, W - 1 do
		local i = y * W + x + 1
		night.r[i], night.g[i], night.b[i] = c.R * 255, c.G * 255, c.B * 255
	end
end
do
	local rng = Random.new(74)
	for _ = 1, 110 do
		-- Not near the edges: those rows are stretched over the stick's narrow sides.
		local x, y, bright = rng:NextInteger(0, W - 1), rng:NextInteger(5, H - 7), rng:NextNumber(60, 230)
		for dy = 0, 1 do -- a pixel is wider than it's tall on the stick, so two make a dot
			local i = (y + dy) * W + x + 1
			night.r[i] += bright * 0.9
			night.g[i] += bright * 0.95
			night.b[i] += bright
		end
	end
end

-- ---------------------------------------------------------------- the picture
local pixels = buffer.create(W * H * 4)

-- Works out columns `from` to `to` of the picture at time t.
local function draw(t: number, from: number, to: number)
	local sin, noise, clamp, floor, min = math.sin, math.noise, math.clamp, math.floor, math.min
	local w = TURN / 5 -- the waves travel from the grip to the toe
	local fr, fg, fb, fl = front.r, front.g, front.b, front.light
	local br, bg, bb, bl = back.r, back.g, back.b, back.light
	local nr, ng, nb = night.r, night.g, night.b
	local top = N - 1
	for x = from, to do
		local u = U0 + (x + 0.5) / W * U_LENGTH
		-- Lower edges of the two curtains (-1 .. 1 across the stick).
		local e1 = -0.78 + 0.22 * sin(0.42 * TURN * u + w * t) + 0.12 * sin(0.95 * TURN * u + 2 * w * t + 1.3) + 0.7 * noise(u * 1.1, t * 0.22, 0.5)
		local e2 = -0.15 + 0.34 * sin(0.31 * TURN * u + w * t + 2.4) + 0.14 * sin(0.77 * TURN * u + w * t + 0.4) + 0.9 * noise(u * 1.1, t * 0.18, 7.5)
		-- Soft upright rays, and a slow drift of the colors.
		local ray1 = 0.6 + 0.4 * clamp(noise(u * 5 + t * 0.5, t * 0.5, 20.5) * 1.1 + 0.5, 0, 1)
		local ray2 = 0.6 + 0.4 * clamp(noise(u * 4 + t * 0.4, t * 0.4, 30.5) * 1.1 + 0.5, 0, 1)
		local shift = 0.6 * noise(u * 0.7, t * 0.2, 3.5)
		for y = 0, H - 1 do
			local v = 1 - 2 * (y + 0.5) / H
			local i = y * W + x
			local r, g, b = nr[i + 1], ng[i + 1], nb[i + 1]
			local h1 = (v - e1) * 0.5
			if h1 > 0 and h1 < 1 then
				local light = fl[floor(h1 * top) + 1] * ray1
				local c = floor(clamp(h1 + shift, 0, 1) * top) + 1
				r += fr[c] * light
				g += fg[c] * light
				b += fb[c] * light
			end
			local h2 = (v - e2) * 0.5
			if h2 > 0 and h2 < 1 then
				local light = bl[floor(h2 * top) + 1] * ray2
				local c = floor(clamp(h2 + shift, 0, 1) * top) + 1
				r += br[c] * light
				g += bg[c] * light
				b += bb[c] * light
			end
			buffer.writeu32(pixels, i * 4, floor(min(r, 255)) + floor(min(g, 255)) * 256 + floor(min(b, 255)) * 65536 + 4278190080)
		end
	end
end

-- ---------------------------------------------------------------- the pieces
type Kit = { meshes: { [string]: MeshPart }, textures: { [string]: Content } }
local kit: Kit? = nil
local image: EditableImage? = nil
local state: "new" | "working" | "ready" | "failed" = "new"

-- Where a point of the stick (the model's frame) sits in the picture.
local function pathUV(p: Vector3): Vector2
	local px, py = p.X - HEEL_X, p.Y
	local x, z = DIAG * (py - px), -DIAG * (px + py) -- up the shaft, and across it
	local w = math.clamp((x * math.cos(math.pi / 8) + z * math.sin(math.pi / 8) + 0.3) / 0.6, 0, 1)
	w = w * w * w * (w * (6 * w - 15) + 10) -- 0 on the blade, 1 on the shaft
	local u = (1 - w) * DIAG * (x + z) + w * x
	local v = (1 - w) * (((z - x) * DIAG - 0.02) / 0.14) + w * z / 0.08
	return Vector2.new((u - U0) / U_LENGTH, (1 + math.clamp(v, -0.95, 0.95)) / 2)
end

local function alongPath(source: MeshPart): MeshPart
	local mesh = StickArt.open(source.MeshContent)
	for _, face in mesh:GetFaces() do
		local corners, uvs = mesh:GetFaceVertices(face), mesh:GetFaceUVs(face)
		for i, vertex in corners do
			mesh:SetUV(uvs[i], pathUV(source.CFrame * mesh:GetPosition(vertex)))
		end
	end
	return StickArt.bake(mesh)
end

-- The grip's own layout goes round it (u) and along it (v, a turn every quarter stud): slanted
-- by one turn each way round, a flat line becomes one line winding up the handle.
local function wound(source: MeshPart): MeshPart
	local mesh = StickArt.open(source.MeshContent)
	local round = 0
	for _, id in mesh:GetUVs() do
		round = math.max(round, (mesh:GetUV(id) :: Vector2).X)
	end
	for _, id in mesh:GetUVs() do
		local uv = mesh:GetUV(id) :: Vector2
		mesh:SetUV(id, Vector2.new(0.5, uv.Y * 1.45 + uv.X / round))
	end
	return StickArt.bake(mesh)
end

-- A cut crystal for the butt end, in the shaft's frame (-Z = out of the end).
local SIDES = 6
local CRYSTAL_RINGS = { { 0.11, 0.100 }, { 0.02, 0.128 }, { -0.10, 0.075 } } -- z, radius
local CRYSTAL_TIP = -0.165
local function crystal(): MeshPart
	local mesh = StickArt.open()
	local middle = (CRYSTAL_RINGS[1][1] + CRYSTAL_TIP) / 2
	local function corner(ring: number, side: number): Vector3
		local a = (side + ring * 0.5) / SIDES * TURN
		local z, radius = CRYSTAL_RINGS[ring][1], CRYSTAL_RINGS[ring][2]
		return Vector3.new(math.cos(a) * radius, math.sin(a) * radius, z - middle)
	end
	local facet = 0
	local function triangle(a: Vector3, b: Vector3, c: Vector3)
		if (b - a):Cross(c - a):Dot((a + b + c) / 3) < 0 then
			b, c = c, b
		end
		local face = mesh:AddTriangle(mesh:AddVertex(a), mesh:AddVertex(b), mesh:AddVertex(c))
		local uv = mesh:AddUV(Vector2.new((facet % 8 + 0.5) / 8, (math.floor(facet / 8) + 0.5) / 8))
		mesh:SetFaceUVs(face, { uv, uv, uv }) -- one flat color a facet
		facet += 1
	end
	for side = 0, SIDES - 1 do
		for ring = 1, #CRYSTAL_RINGS - 1 do
			triangle(corner(ring, side), corner(ring, side + 1), corner(ring + 1, side))
			triangle(corner(ring, side + 1), corner(ring + 1, side + 1), corner(ring + 1, side))
		end
		triangle(corner(3, side), corner(3, side + 1), Vector3.new(0, 0, CRYSTAL_TIP - middle))
		triangle(corner(1, side), corner(1, side + 1), Vector3.new(0, 0, CRYSTAL_RINGS[1][1] - middle))
	end
	return StickArt.bake(mesh)
end

-- Where the crystal's center sits in the drawn shaft's frame (the butt is at -length / 2).
function StickAurora.crystalOffset(stickLength: number): CFrame
	return CFrame.new(0, 0, -stickLength / 2 + (CRYSTAL_RINGS[1][1] + CRYSTAL_TIP) / 2)
end

local function crystalImage(): EditableImage
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(8, 8) })
	local rng = Random.new(12)
	for i = 0, 63 do
		local c = ramp({ { 0, GREEN }, { 0.35, TEAL }, { 0.65, BLUE }, { 1, VIOLET } }, (i * 0.31) % 1)
		c = c:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0.05, 0.45))
		img:DrawRectangle(Vector2.new(i % 8, math.floor(i / 8)), Vector2.one, c, 0, Enum.ImageCombineType.Overwrite)
	end
	return img
end

local function gripImage(): EditableImage
	local size = 64
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(4, size) })
	for y = 0, size - 1 do
		local away = math.abs(y - size / 2) / (size / 2) -- 0 on the line, 1 between two turns
		local c = Color3.fromRGB(9, 11, 18):Lerp(Color3.fromRGB(22, 25, 36), 1 - away)
		if away < 0.11 then
			c = Color3.fromRGB(90, 255, 170)
		elseif away < 0.3 then
			c = c:Lerp(Color3.fromRGB(20, 150, 95), 1 - (away - 0.11) / 0.19)
		end
		img:DrawRectangle(Vector2.new(0, y), Vector2.new(4, 1), c, 0, Enum.ImageCombineType.Overwrite)
	end
	return img
end

-- Makes the pieces and the picture, once. Yields. False when this device or game can't.
local function prepare(template: Model): boolean
	while state == "working" do
		task.wait()
	end
	if state == "new" then
		state = "working"
		local ok, why = pcall(function()
			-- Studio test hook: shows what players without the image and mesh APIs see.
			assert(not workspace:GetAttribute("DevNoLiveLook"), "DevNoLiveLook")
			local img = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
			draw(0, 0, W - 1)
			img:WritePixelsBuffer(Vector2.zero, img.Size, pixels)
			local meshes: { [string]: MeshPart } = {}
			for _, name in { "Blade", "Hosel", "Shaft" } do
				meshes[name] = alongPath(template:FindFirstChild(name) :: MeshPart)
			end
			meshes.GripTape = wound(template:FindFirstChild("GripTape") :: MeshPart)
			meshes.Knob = crystal()
			local moving = Content.fromObject(img)
			kit = {
				meshes = meshes,
				textures = {
					Blade = moving,
					Hosel = moving,
					Shaft = moving,
					GripTape = Content.fromObject(gripImage()),
					Knob = Content.fromObject(crystalImage()),
				},
			}
			image = img
		end)
		state = if ok then "ready" else "failed"
		if not ok then
			warn("[StickAurora] plain colors instead: " .. tostring(why))
		end
	end
	return state == "ready"
end

-- Puts the look on a drawn stick's pieces (by name). Yields the first time. Returns whether it did.
function StickAurora.dress(model: Model, template: Model): boolean
	if not prepare(template) or not model.Parent then
		return false
	end
	local ready = kit :: Kit
	for name, mesh in ready.meshes do
		local part = model:FindFirstChild(name)
		if part and part:IsA("MeshPart") and not part:GetAttribute("OwnTape") then
			local size = if name == "Knob" then mesh.Size else part.Size
			part:ApplyMesh(mesh)
			part.Size = size
			part.TextureContent = ready.textures[name]
			part.Color = Color3.new(1, 1, 1)
			part.Material = Enum.Material.Neon -- its own light: as bright in a dim lobby as on the ice
			part.CastShadow = name ~= "Knob"
		end
	end
	return true
end

-- Every frame while a stick with this look is drawn: the next picture, when it's time.
local clock, nextAt = 0, 0
local slice, pictureAt = 0, 0
function StickAurora.step(dt: number)
	local img = image
	if not img then
		return
	end
	clock += dt
	if slice == 0 then
		if clock < nextAt then
			return
		end
		nextAt = clock + STEP
		pictureAt = clock
	end
	draw(pictureAt, slice * W // SLICES, (slice + 1) * W // SLICES - 1)
	slice = (slice + 1) % SLICES
	if slice == 0 then
		img:WritePixelsBuffer(Vector2.zero, img.Size, pixels)
	end
end

return StickAurora
