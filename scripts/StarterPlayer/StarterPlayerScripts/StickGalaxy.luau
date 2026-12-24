--!strict
--!native
-- StickGalaxy (client only): the moving picture of the Galaxy stick. The clouds swirl and white
-- motes drift from the grip to the toe. The motes are part of the picture, so they're always on
-- the stick, never beside it. One picture for all sticks with this look (like StickAurora).
--
-- The clouds are worked out small and stretched (they're soft anyway); the motes are stamped on
-- top at full size.

local AssetService = game:GetService("AssetService")

local W, H = 1024, 64
local SW, SH, EDGE = 200, 14, 2 -- the small picture, with a margin so stretching has neighbours
local Q0, Q_LENGTH = -1.45, 6.7 -- StickArt's main layout
local STEP, SLICES = 1 / 30, 2
local TURN = 2 * math.pi
local MOTES, STARS = 85, 60

local StickGalaxy = {}

local STOPS = { { 0.05, Color3.fromRGB(60, 120, 255) }, { 0.35, Color3.fromRGB(125, 70, 255) }, { 0.62, Color3.fromRGB(235, 75, 225) }, { 0.95, Color3.fromRGB(255, 95, 150) } }
local N = 128
local red, green, blue = table.create(N, 0), table.create(N, 0), table.create(N, 0)
for i = 1, N do
	local at = (i - 1) / (N - 1)
	local c = STOPS[1][2]
	for k = 2, #STOPS do
		local a, b = STOPS[k - 1], STOPS[k]
		if at >= a[1] then
			c = a[2]:Lerp(b[2], math.clamp((at - a[1]) / (b[1] - a[1]), 0, 1))
		end
	end
	red[i], green[i], blue[i] = c.R * 255, c.G * 255, c.B * 255
end

local pixels = buffer.create(SW * SH * 4)
local function clouds(t: number, from: number, to: number)
	local sin, noise, clamp, floor, min = math.sin, math.noise, math.clamp, math.floor, math.min
	local w = TURN / 5
	for x = from, to do
		local u = Q0 + (x + 0.5 - EDGE) / (SW - 2 * EDGE) * Q_LENGTH
		for y = 0, SH - 1 do
			local v = (y + 0.5 - EDGE) / (SH - 2 * EDGE) * 2 - 1
			local bend = noise(u * 1.3 + t * 0.10, v * 0.25, t * 0.16)
			local curl = noise(u * 3.4 + t * 0.12, v * 0.55, t * 0.22 + 40)
			-- Bright bands winding round the stick and travelling along it.
			local wide = 0.5 + 0.5 * sin(0.75 * TURN * u + 2.2 * v + w * t + 7 * bend + 4 * curl)
			local thin = 0.5 + 0.5 * sin(1.5 * TURN * u + 3.2 * v + 2 * w * t + 1.7 + 8 * bend + 7 * curl)
			local hue = 0.72 * (0.5 + 0.5 * sin(0.27 * TURN * u + 0.5 * v + w * t + 0.6 + 4 * bend)) + 0.28 * thin
			local light = 0.10 + 0.72 * wide * wide + 0.65 * thin * thin * thin * thin
			local c = floor(clamp(hue, 0, 1) * (N - 1)) + 1
			local hot = 55 * thin * thin * thin * thin * wide -- the brightest wisps go white
			local r, g, b = 10 + red[c] * light + hot, 6 + green[c] * light + hot, 30 + blue[c] * light + hot
			buffer.writeu32(pixels, (y * SW + x) * 4, floor(min(r, 255)) + floor(min(g, 255)) * 256 + floor(min(b, 255)) * 65536 + 4278190080)
		end
	end
end

type Mote = { at: number, v: number, sway: number, speed: number, size: number, phase: number }
local motes: { Mote } = {}
do
	local rng = Random.new(5)
	for i = 1, MOTES + STARS do
		local star = i > MOTES
		motes[i] = {
			at = rng:NextNumber(),
			v = rng:NextNumber(0.10, 0.90),
			sway = if star then 0 else rng:NextNumber(0.03, 0.09),
			speed = if star then 0 else rng:NextNumber(0.045, 0.10), -- stick lengths a second
			size = if star then rng:NextNumber(0.10, 0.20) else rng:NextNumber(0.16, 0.42) ^ 1.15,
			phase = rng:NextNumber(0, TURN),
		}
	end
end

local small: EditableImage? = nil
local dot: EditableImage? = nil
local image: EditableImage? = nil

local function compose(t: number)
	local img, from, stamp = image :: EditableImage, small :: EditableImage, dot :: EditableImage
	from:WritePixelsBuffer(Vector2.zero, from.Size, pixels)
	img:DrawImageTransformed(Vector2.new(W, H) / 2, Vector2.new(W / (SW - 2 * EDGE), H / (SH - 2 * EDGE)), 0, from, { CombineType = Enum.ImageCombineType.Overwrite })
	for _, m in motes do
		local along = (m.at + m.speed * t) % 1
		local v = math.clamp(m.v + m.sway * math.sin(m.phase + t * 0.9), 0.06, 0.94)
		local size = m.size * (0.75 + 0.25 * math.sin(m.phase * 3 + t * 2.3))
		-- A pixel is wider than it's tall on the stick: squeezed here, so it's round there.
		img:DrawImageTransformed(Vector2.new((1 - along) * W, v * H), Vector2.new(size, size * 1.35), 0, stamp, { CombineType = Enum.ImageCombineType.AlphaBlend })
	end
end

-- The picture, made the first time it's asked for.
function StickGalaxy.content(): Content
	if not image then
		small = AssetService:CreateEditableImage({ Size = Vector2.new(SW, SH) })
		local stamp = AssetService:CreateEditableImage({ Size = Vector2.new(16, 16) })
		local soft = buffer.create(16 * 16 * 4)
		for i = 0, 255 do
			local away = Vector2.new(i % 16 - 7.5, i // 16 - 7.5).Magnitude / 7.5
			local a = math.clamp(1 - away, 0, 1)
			buffer.writeu32(soft, i * 4, 16777215 + math.floor(255 * math.min(1, 1.7 * a * a * (3 - 2 * a))) * 16777216)
		end
		stamp:WritePixelsBuffer(Vector2.zero, stamp.Size, soft)
		dot = stamp
		image = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
		clouds(0, 0, SW - 1)
		compose(0)
	end
	return Content.fromObject(image :: EditableImage)
end

-- Every frame while a stick with this look is drawn.
local clock, nextAt = 0, 0
local slice, pictureAt = 0, 0
function StickGalaxy.step(dt: number)
	if not image then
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
	clouds(pictureAt, slice * SW // SLICES, (slice + 1) * SW // SLICES - 1)
	slice = (slice + 1) % SLICES
	if slice == 0 then
		compose(pictureAt)
	end
end

return StickGalaxy
