--!strict
-- StickInputController: mouse -> stick aim, scroll -> blade angle.
--
-- The client sends an ABSOLUTE aim (not mouse deltas) through Scriptable input bindings.
-- Absolute values survive dropped/late inputs without drift, and the server clamps them.
-- Scroll is a wrist roll that stays with the blade (STICK_DESIGN.md §10.8): scroll down
-- opens the forehand (lifts) and closes the backhand; scroll up does the reverse.
-- (bladeSteps + = forehand closed / backhand open; see StickSim's alpha.)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)

local Settings = require(script.Parent:WaitForChild("Settings"))

local player = Players.LocalPlayer
local controls = player:WaitForChild("Inputs"):WaitForChild("Controls")
local aimBinding = controls:WaitForChild("StickAim"):WaitForChild("Script") :: InputBinding
local bladeBinding = controls:WaitForChild("BladeAngle"):WaitForChild("Script") :: InputBinding

local STEPS = Config.Stick.BladeAngleSteps

-- Start with the stick centered, blade straight out in front.
local aim = Vector2.new(0, 0.5)
local bladeSteps = 0

aimBinding:Fire(aim)
bladeBinding:Fire(0)

-- How the aim reaches the simulation (live lag investigation, docs/MATCH_PLAN.md §24): the
-- mouse moves `aim` every rendered frame, but the aim is fired from inside the simulation
-- step, right before Simulation reads it (priority 1000; Simulation runs at the default
-- 2000), so each aim value belongs to exactly one step. Skipped while resimulating: the
-- engine replays recorded inputs then. (Firing from the render loop between steps was the
-- old way; the live A/B felt better this way.)
local sentAim = aim

RunService:BindToSimulation(function()
	if RunService:IsResimulating() then
		return
	end
	if aim ~= sentAim then
		sentAim = aim
		aimBinding:Fire(aim)
	end
end, Enum.StepFrequency.Hz60, 1000)

-- F8: our own input delivery on/off, for comparing on a live server (kept until the first
-- 3v3 test). F7 is taken by Roblox's core scripts, F9 opens its console.
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.F8 then
		-- Switch between our own input delivery and Roblox's (Simulation.InputNet; the server
		-- flips the skater's OwnInput attribute, so both sides switch on the same frame).
		local mode = ReplicatedStorage:FindFirstChild("InputNetMode")
		if mode and mode:IsA("RemoteEvent") then
			mode:FireServer()
		end
	end
end)

local wasOnIce = false
RunService.RenderStepped:Connect(function()
	-- In the lobby the mouse belongs to Roblox's camera: free it once, then leave it alone.
	local onIce = player:GetAttribute("OnIce") == true
	if not onIce then
		if wasOnIce then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end
		wasOnIce = false
		return
	end
	wasOnIce = true
	-- A menu is open (ControlsScreen sets MenuOpen) or the player turned their mouse on (M,
	-- LobbyController sets MouseFree): free mouse, the stick stays put.
	if player:GetAttribute("MenuOpen") == true or player:GetAttribute("MouseFree") == true then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false

	-- Holding right mouse ("Look" in Settings) is free-look (CameraController): the mouse turns the view and the
	-- stick keeps its last aim.
	local delta = if Settings.isDown("Look")
		then Vector2.zero
		else UserInputService:GetMouseDelta()
	-- Studio test hook: workspace attribute DevAimDelta (Vector2, pixels per frame) stands in
	-- for mouse movement, since scripted mouse input can't move a locked mouse.
	if RunService:IsStudio() then
		local fake = workspace:GetAttribute("DevAimDelta")
		if typeof(fake) == "Vector2" then
			delta += fake
		end
	end
	if delta.X ~= 0 or delta.Y ~= 0 then
		local speed = Settings.get("StickSpeed") / 100
		aim = Vector2.new(
			math.clamp(aim.X + delta.X * speed * Config.Input.StickSensitivityX, -1, 1),
			math.clamp(aim.Y - delta.Y * speed * Config.Input.StickSensitivityY, 0, 1) -- mouse forward = reach out
		)
	end
end)

UserInputService.InputChanged:Connect(function(input, processed)
	if processed or not wasOnIce or input.UserInputType ~= Enum.UserInputType.MouseWheel then
		return
	end
	if input.Position.Z > 0 then
		bladeSteps = math.min(bladeSteps + 1, STEPS) -- scroll up: forehand closes
	elseif input.Position.Z < 0 then
		bladeSteps = math.max(bladeSteps - 1, -STEPS) -- scroll down: forehand opens
	end
	bladeBinding:Fire(bladeSteps / STEPS)
end)
