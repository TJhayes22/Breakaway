--!strict
-- JerseyLettering: draws a line of jersey text from the letter sheets (JerseyGlyphs,
-- docs/CHARACTER_PLAN.md §18) into any GUI container: the SurfaceGuis on the skater bodies
-- and the Jersey panel's preview.
--
-- Each character is two ImageLabels cut from the sheets: the outline (if any) under the fill,
-- each tinted with ImageColor3. Everything is in the container's pixels. The line is centered
-- in the area. Too wide for maxWidth: the letters get narrower first (down to squeezeMin of
-- their width, like real jerseys), then the whole line shrinks (§16).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage.JerseyGlyphs)

local JerseyLettering = {}

export type Style = {
	capHeight: number, -- pixels
	maxWidth: number, -- pixels
	squeezeMin: number,
	fill: Color3,
	outline: Color3?,
}

-- The line's width in sheet pixels (pen travel).
local function lineWidth(text: string): number
	local w = 0
	for i = 1, #text do
		local ch = string.sub(text, i, i)
		local g = G.Glyphs[ch]
		w += if g then g.advance else G.Space
	end
	return w
end

-- Removes what draw() made in the container.
function JerseyLettering.clear(container: Instance)
	for _, c in container:GetChildren() do
		if c:GetAttribute("JerseyGlyph") then
			c:Destroy()
		end
	end
end

-- Draws `text` centered in an area of `area` pixels (the container's size). Returns the
-- horizontal and vertical scale used (1, 1 = full size).
function JerseyLettering.draw(container: Instance, area: Vector2, text: string, style: Style): (number, number)
	JerseyLettering.clear(container)
	if text == "" then
		return 1, 1
	end
	local s = style.capHeight / G.CapHeight -- container pixels per sheet pixel
	local width = lineWidth(text) * s
	local sx, sy = 1, 1
	if width > style.maxWidth then
		sx = math.max(style.maxWidth / width, style.squeezeMin)
		if width * sx > style.maxWidth then
			sy = style.maxWidth / (width * sx)
			sx *= sy
		end
	end
	local hs, vs = s * sx, s * sy
	local pen = (area.X - width * sx) / 2
	local baseline = area.Y / 2 + style.capHeight * sy / 2
	for i = 1, #text do
		local ch = string.sub(text, i, i)
		local g = G.Glyphs[ch]
		if g then
			local pos = UDim2.fromOffset(pen + g.left * hs, baseline + G.CellTop * vs)
			local size = UDim2.fromOffset(g.w * hs, G.CellHeight * vs)
			local layers: { { image: string, color: Color3, z: number } } = { { image = G.Fill, color = style.fill, z = 2 } }
			if style.outline then
				table.insert(layers, { image = G.Outline, color = style.outline, z = 1 })
			end
			for _, layer in layers do
				local label = Instance.new("ImageLabel")
				label.Name = ch
				label:SetAttribute("JerseyGlyph", true)
				label.BackgroundTransparency = 1
				label.Image = layer.image
				label.ImageColor3 = layer.color
				label.ZIndex = layer.z
				label.ImageRectOffset = Vector2.new(g.x, g.y)
				label.ImageRectSize = Vector2.new(g.w, G.CellHeight)
				label.Position = pos
				label.Size = size
				label.Parent = container
			end
			pen += g.advance * hs
		else
			pen += G.Space * hs
		end
	end
	return sx, sy
end

return JerseyLettering
