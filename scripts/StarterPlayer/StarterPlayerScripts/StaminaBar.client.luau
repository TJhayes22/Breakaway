--!strict
-- StaminaBar: a plain HUD bar for the local skater's stamina (docs/SKATER_CAMERA_PLAN.md).
-- Render-only: reads the "Stamina" attribute the simulation keeps on the skater's root.
-- Shown only while stamina isn't full. Styling comes in a later UI pass.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")

local gui = Instance.new("ScreenGui")
gui.Name = "StaminaHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local frame = Instance.new("Frame")
frame.Name = "Bar"
frame.AnchorPoint = Vector2.new(0.5, 1)
frame.Position = UDim2.new(0.5, 0, 1, -40)
frame.Size = UDim2.fromOffset(220, 10)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
frame.BackgroundTransparency = 0.4
frame.BorderSizePixel = 0
frame.Parent = gui

local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(1, 1)
fill.BackgroundColor3 = Color3.fromRGB(120, 210, 255)
fill.BorderSizePixel = 0
fill.Parent = frame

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
	fill.Size = UDim2.fromScale(math.clamp(stamina, 0, 1), 1)
	-- Reddish when there isn't enough left for a jump (Milestone 2 stage 2 costs 25%).
	fill.BackgroundColor3 = if stamina < 0.25 then Color3.fromRGB(230, 110, 90) else Color3.fromRGB(120, 210, 255)
end)
