--!strict
-- ColorWheel (client only): a color wheel (around = the color, outward = stronger) with a
-- brightness bar beside it. Works with mouse and touch. Drawn from plain frames, no pictures.

local UserInputService = game:GetService("UserInputService")

local SkinTone = require(game:GetService("ReplicatedStorage").SkinTone)
local Kit = require(script.Parent:WaitForChild("Kit"))

local ColorWheel = {}

local SPOKES = 72
local BAR_W, BAR_H = 182, 18

export type Wheel = { set: (Color3) -> () }

local function knob(parent: Instance, size: number): Frame
	local k = Kit.box(parent, "Knob", 0, 0, size, size, Kit.White, size)
	k.AnchorPoint = Vector2.new(0.5, 0.5)
	k.ZIndex = 5
	local line = Instance.new("UIStroke")
	line.Color = Color3.fromRGB(20, 24, 32)
	line.Thickness = 2
	line.Parent = k
	return k
end

-- d: the wheel's size in px; the bar is to its right. changed(color) runs while they drag.
function ColorWheel.new(parent: Instance, x: number, y: number, d: number, changed: (Color3) -> ()): Wheel
	local h, s, v = 0, 0, 1
	local disc = Kit.box(parent, "Wheel", x, y, d, d, Kit.White, d)
	disc.Active = true
	for i = 1, SPOKES do
		local a = (i - 1) / SPOKES
		local spoke = Kit.box(disc, "Spoke", 0, 0, d / 2, math.pi * d / SPOKES + 1.5, Kit.White)
		spoke.AnchorPoint = Vector2.new(0.5, 0.5)
		spoke.Position = UDim2.fromScale(0.5 + 0.25 * math.cos(a * 2 * math.pi), 0.5 + 0.25 * math.sin(a * 2 * math.pi))
		spoke.Rotation = a * 360
		local fade = Instance.new("UIGradient")
		fade.Color = ColorSequence.new(Kit.White, Color3.fromHSV(a, 1, 1))
		fade.Parent = spoke
	end
	local wheelKnob = knob(disc, 12)
	local bar = Kit.box(parent, "Brightness", x + d + 14, y + 22, BAR_W, BAR_H, Kit.White, 9)
	bar.Active = true
	local shade = Instance.new("UIGradient")
	shade.Parent = bar
	local barKnob = knob(bar, 20)

	local function draw()
		local a = h * 2 * math.pi
		wheelKnob.Position = UDim2.fromScale(0.5 + 0.5 * s * math.cos(a), 0.5 + 0.5 * s * math.sin(a))
		wheelKnob.BackgroundColor3 = Color3.fromHSV(h, s, 1)
		shade.Color = ColorSequence.new(Color3.fromHSV(h, s, SkinTone.Darkest), Color3.fromHSV(h, s, 1))
		barKnob.Position = UDim2.fromScale((v - SkinTone.Darkest) / (1 - SkinTone.Darkest), 0.5)
		barKnob.BackgroundColor3 = Color3.fromHSV(h, s, v)
	end
	local function use(area: Frame, at: Vector3)
		local p = (Vector2.new(at.X, at.Y) - area.AbsolutePosition) / area.AbsoluteSize
		if area == disc then
			local out = p - Vector2.new(0.5, 0.5)
			h = math.atan2(out.Y, out.X) / (2 * math.pi) % 1
			s = math.min(out.Magnitude * 2, 1)
		else
			v = SkinTone.Darkest + (1 - SkinTone.Darkest) * math.clamp(p.X, 0, 1)
		end
		draw()
		changed(Color3.fromHSV(h, s, v))
	end

	local held: { area: Frame, input: InputObject }? = nil
	for _, area in { disc, bar } do
		area.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				held = { area = area, input = input }
				use(area, input.Position)
			end
		end)
	end
	UserInputService.InputChanged:Connect(function(input)
		if held and (input == held.input or (input.UserInputType == Enum.UserInputType.MouseMovement and held.input.UserInputType == Enum.UserInputType.MouseButton1)) then
			use(held.area, input.Position)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if held and input == held.input then
			held = nil
		end
	end)
	draw()
	return {
		set = function(color: Color3)
			h, s, v = color:ToHSV()
			v = math.max(v, SkinTone.Darkest)
			draw()
		end,
	}
end

return ColorWheel
