--!strict
-- StaminaBar: a plain HUD bar for the local skater's stamina (docs/SKATER_CAMERA_PLAN.md).
-- Render-only: reads the "Stamina" attribute the simulation keeps on the skater's root.
-- One solid bar, no words. Shown only while stamina isn't full.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent:WaitForChild("Kit"))

local player = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")

local W, H = 320, 14
local gui = Kit.screenGui("StaminaHud", 0)
local frame = Kit.plate(gui, "Bar", 0, 0, W + 6, H + 6, Kit.Ink, { slant = 6 })
frame.AnchorPoint = Vector2.new(0.5, 1)
frame.Position = UDim2.new(0.5, 0, 1, -26)
Kit.fit(frame, 0.6, 1.2)
-- The full bar, seen through a window that narrows as it empties.
local window = Kit.group(frame, "Window", 3, 3, W, H)
window.ClipsDescendants = true
local fill = Kit.plate(window, "Fill", 0, 0, W, H, Kit.GlowBlue, { slant = 5 })

gui.Parent = player:WaitForChild("PlayerGui")

local root: BasePart? = nil

RunService.RenderStepped:Connect(function()
	if not (root and root.Parent) then
		root = nil
		for _, model in skaterFolder:GetChildren() do
			if model:GetAttribute("UserId") == player.UserId then
				root = model:FindFirstChild("Root") :: BasePart?
			end
		end
	end
	local stamina = if root then (root:GetAttribute("Stamina") :: number?) or 1 else 1
	frame.Visible = stamina < 0.999
	window.Size = UDim2.fromOffset(W * math.clamp(stamina, 0, 1), H)
	-- Red when there isn't enough left for a jump (Milestone 2 stage 2 costs 25%).
	fill.BackgroundColor3 = if stamina < 0.25 then Kit.GlowRed else Kit.GlowBlue
end)
