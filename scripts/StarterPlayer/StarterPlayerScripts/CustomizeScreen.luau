--!strict
-- CustomizeScreen (client only; "Customize" in Screens): your hockey player in a plain grey
-- jersey, with your name, number and stick (docs/LOBBY_PLAN.md, L1). Drag to look around it.
--
-- The player is a display-only skater on this screen, standing still on a small stage outside
-- the arena, in workspace.PreviewSkaters. SkaterLooks and StickVisuals draw it with the same
-- code as on the ice, from the same attributes, so what you see here is what everyone sees in a
-- match. The simulation never knows about it.
--
-- SAVE sends it all to the server (ReplicatedStorage.SaveLook, JerseyService), which checks it
-- again, filters the name and saves it. Closing without SAVE changes nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local JerseyRules = require(ReplicatedStorage.JerseyRules)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local StickSim = require(ReplicatedStorage.Simulation.StickSim)
local Ui = require(script.Parent:WaitForChild("Ui"))

local AT = Vector3.new(0, Config.Rink.IceY, -260) -- the stage, well behind the lobby
local FOV, DISTANCE = 40, 14
local FRONT, BACK = math.rad(-32), math.rad(180) -- the camera's side: 0 = straight in front
local DRAG = 0.008 -- radians per pixel
local W, H = 340, 470

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("SaveLook") :: RemoteFunction

local folder = Instance.new("Folder")
folder.Name = "PreviewSkaters"
folder.Parent = workspace

local stage: Folder? = nil
local skater: Model? = nil
local yaw, yawGoal = FRONT, FRONT
local before: CFrame? = nil -- the lobby view, put back on closing

local function still(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Parent = parent
	return p
end

local function buildStage(): Folder
	local f = Instance.new("Folder")
	f.Name = "CustomizeStage"
	local wall = Color3.fromRGB(38, 46, 62)
	local at = CFrame.new(AT)
	for _, s in { -1, 1 } do
		still(f, "Wall", Vector3.new(60, 40, 1), at * CFrame.new(0, 15, s * 30), wall)
		still(f, "Wall", Vector3.new(1, 40, 60), at * CFrame.new(s * 30, 15, 0), wall)
	end
	still(f, "Floor", Vector3.new(60, 1, 60), at * CFrame.new(0, -0.6, 0), Color3.fromRGB(28, 34, 46))
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	local rim = still(f, "Rim", Vector3.new(0.3, 13, 13), at * CFrame.new(0, -0.2, 0) * flat, Color3.fromRGB(70, 160, 255))
	rim.Shape = Enum.PartType.Cylinder
	rim.Material = Enum.Material.Neon
	local ice = still(f, "Ice", Vector3.new(0.3, 12.6, 12.6), at * CFrame.new(0, -0.15, 0) * flat, Color3.fromRGB(226, 236, 244))
	ice.Shape = Enum.PartType.Cylinder
	f.Parent = workspace
	return f
end

-- The body and stick the look scripts draw over, in the pose a skater stands in on the ice.
local function buildSkater(): Model
	local m = Instance.new("Model")
	m.Name = "Preview"
	m:SetAttribute("Preview", true)
	m:SetAttribute("Team", "Plain") -- Config.Look.Kits.Plain
	m:SetAttribute("StickSkin", player:GetAttribute("StickSkin"))
	local size = Config.Skater.BodySize
	local center = AT + Vector3.new(0, size.Y / 2 + 0.05, 0)
	still(m, "Root", size, CFrame.new(center), Ui.Gray)
	local stick = Instance.new("Model")
	stick.Name = "Stick"
	local S = Config.Stick
	local pose = StickSim.computePose(center, 0, Vector2.new(0.2, 0.35), 0)
	local shaft, grip = StickSim.shaftTargets(pose.blade, pose.toward, pose.tilt, pose.free, pose.shoulder)
	still(stick, "Blade", S.BladeSize, pose.blade, Ui.Gray)
	still(stick, "Shaft", Vector3.new(S.ShaftThickness, S.ShaftThickness, S.ShaftLength), shaft, Ui.Gray)
	still(stick, "Handle", Vector3.new(S.GripThickness, S.GripThickness, S.GripLength), grip, Ui.Gray)
	stick.Parent = m
	m.Parent = folder
	return m
end

local dress: () -> ()
local function onShow()
	yaw, yawGoal = FRONT, FRONT
	before = workspace.CurrentCamera.CFrame
	stage = buildStage()
	skater = buildSkater()
	player:SetAttribute("OwnCamera", true)
	dress()
end
local function onHide()
	if before then
		workspace.CurrentCamera.CFrame = before
	end
	player:SetAttribute("OwnCamera", false) -- CameraController takes it back
	if skater then
		skater:Destroy()
		skater = nil
	end
	if stage then
		stage:Destroy()
		stage = nil
	end
end

local gui, panel = Ui.screen("Customize", "CUSTOMIZE", W, H, nil, onShow, onHide)
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.Position = UDim2.new(1, -40, 0.5, 0)

Ui.text(panel, "NameHead", "Name", 15, 24, 62, 150, Ui.Gray)
local counter = Ui.text(panel, "Counter", "", 13, W - 104, 64, 80, Ui.Gray, Ui.Right)
local nameBox = Ui.input(panel, "NameBox", "Your name", 24, 86, W - 48)
Ui.text(panel, "NumberHead", "Number", 15, 24, 138, 150, Ui.Gray)
local numberBox = Ui.input(panel, "NumberBox", "0-99", 24, 162, 90)
Ui.text(panel, "StickHead", "Stick", 15, 24, 214, 150, Ui.Gray)
local picked = StickCosmetics.DefaultId
local sticks: { [string]: UIStroke } = {}
for i, skin in StickCosmetics.List do
	local b = Ui.button(panel, skin.id, skin.displayName, 15, 24, 238 + (i - 1) * 48, W - 48, 40, Ui.Mid)
	b.TextXAlignment = Ui.Left
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 52)
	pad.Parent = b
	local swatch = Ui.box(b, "Swatch", -40, 8, 28, 24, skin.shaft.color, 5)
	Ui.box(swatch, "Tape", 18, 0, 10, 24, skin.bladeTape.color)
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Color = Color3.fromRGB(255, 205, 60)
	ring.Thickness = 3
	ring.Enabled = false
	ring.Parent = b
	sticks[skin.id] = ring
	b.Activated:Connect(function()
		picked = skin.id
		yawGoal = FRONT
		dress()
	end)
end
local listEnd = 238 + #StickCosmetics.List * 48
local status = Ui.text(panel, "Status", "", 14, 24, listEnd + 4, W - 48, Ui.Gray)
status.Size = UDim2.fromOffset(W - 48, 36)
status.TextWrapped = true
local save = Ui.button(panel, "Save", "SAVE", 20, 24, H - 72, W - 48, 48, Ui.Go)

local tip = Ui.text(gui, "Tip", "Drag to turn", 15, 0, 0, 300, nil, Ui.Middle)
tip.AnchorPoint = Vector2.new(0.5, 1)
tip.Position = UDim2.new(0.36, 0, 1, -24)
tip.TextStrokeTransparency = 0.6

-- Puts what's typed and picked on the player, and says what's wrong with it.
local busy = false
dress = function()
	local name = JerseyRules.normalizeName(nameBox.Text)
	local okName, why = JerseyRules.checkName(name)
	local okNumber, number = JerseyRules.checkNumber(numberBox.Text)
	if skater then
		skater:SetAttribute("JerseyName", if okName then name else "")
		skater:SetAttribute("JerseyNumber", if okNumber then number else "")
		skater:SetAttribute("StickSkin", picked)
	end
	for id, ring in sticks do
		ring.Enabled = id == picked
	end
	counter.Text = #name .. "/" .. JerseyRules.MaxNameLength
	status.Text = if not okName then why or "" elseif not okNumber then "Numbers 0-99 or 00." else ""
	save.Active = okName and okNumber and not busy
	save.AutoButtonColor = save.Active
	save.BackgroundColor3 = if save.Active then Ui.Go else Ui.Mid
end

-- What's saved, back into the boxes (each time it opens).
gui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if gui.Enabled then
		nameBox.Text = (player:GetAttribute("JerseyName") :: string?) or ""
		numberBox.Text = (player:GetAttribute("JerseyNumber") :: string?) or ""
		picked = StickCosmetics.get(player:GetAttribute("StickSkin")).id
		dress()
	else
		nameBox:ReleaseFocus()
		numberBox:ReleaseFocus()
	end
end)

for _, b in { nameBox, numberBox } do
	b:GetPropertyChangedSignal("Text"):Connect(dress)
	b.Focused:Connect(function()
		yawGoal = BACK -- show the back while you type
	end)
end

save.Activated:Connect(function()
	if not save.Active then
		return
	end
	busy = true
	dress()
	status.Text = "Saving..."
	local ok, result = pcall(function()
		return remote:InvokeServer(nameBox.Text, numberBox.Text, picked)
	end)
	busy = false
	if ok and typeof(result) == "table" and result.ok then
		nameBox.Text = result.name or ""
		numberBox.Text = result.number or ""
	end
	dress()
	status.Text = if ok and typeof(result) == "table" then tostring(result.message or "") else "That didn't work. Try again."
end)

-- Turning: a drag anywhere beside the panel.
local dragging: InputObject? = nil
local last = Vector3.zero
UserInputService.InputBegan:Connect(function(input, processed)
	if gui.Enabled and not processed and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = input
		last = input.Position
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input == dragging or (input.UserInputType == Enum.UserInputType.MouseMovement and dragging.UserInputType == Enum.UserInputType.MouseButton1)) then
		yawGoal += (input.Position.X - last.X) * DRAG
		yaw = yawGoal
		last = input.Position
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input == dragging then
		dragging = nil
	end
end)

RunService:BindToRenderStep("CustomizeCamera", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
	local camera = workspace.CurrentCamera
	if not gui.Enabled or not camera then
		return
	end
	yaw += (yawGoal - yaw) * (1 - math.exp(-dt / 0.15))
	local target = AT + Vector3.new(0, 2.7, 0)
	local from = target + Vector3.new(math.sin(yaw), 0.12, -math.cos(yaw)) * DISTANCE
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.lookAt(from, target) * CFrame.new(2, 0, 0) -- the player left of the panel
end)

return nil
