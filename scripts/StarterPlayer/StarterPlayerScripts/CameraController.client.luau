--!strict
-- CameraController: first-person camera locked to the local skater's head.
-- Render-only: reads simulation state, never writes it.
-- Faces the skater's heading with a downward pitch. Milestone 2 (docs/SKATER_CAMERA_PLAN.md):
-- carve crouch, hold right mouse to look around, hold left click to track the puck, and
-- a sprint FOV kick (Config.Camera.SprintFov) and optional stride bob/sway (StrideBob, off).
-- Knocked down (docs/MATCH_PLAN.md §18, Q67): the eye drops toward the ice with a short shake
-- and a gentle roll, and rises back up as the skater gets up. The view keeps the heading the
-- skater had when hit, so it stays readable while the body tumbles.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local CorrectionSmoothing = require(script.Parent:WaitForChild("CorrectionSmoothing"))
local HeadLook = require(script.Parent:WaitForChild("HeadLook"))
local MyPuck = require(script.Parent:WaitForChild("MyPuck"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local player = Players.LocalPlayer
-- Your own corrections (docs/MATCH_PLAN.md §24): on a live server the body's position and
-- heading get small corrections when your inputs change. The view eases them out over
-- Config.Smoothing.Time instead of snapping.
local ownSmoother = CorrectionSmoothing.new(Config.Smoothing.MaxOwnOffset)
-- The puck being watched, placed exactly as PuckVisuals draws it.
local puckSmoother = CorrectionSmoothing.new(Config.Smoothing.MaxPuckOffset)
local watched: BasePart? = nil
local camera = workspace.CurrentCamera
local skaterFolder = workspace:WaitForChild("Skaters")

local root: BasePart? = nil

local function findRoot()
	for _, model in skaterFolder:GetChildren() do
		if model:GetAttribute("UserId") == player.UserId then
			local r = model:FindFirstChild("Root")
			if r and r:IsA("BasePart") then
				r.LocalTransparencyModifier = 1 -- don't render our own body from inside it
				return r
			end
		end
	end
	return nil
end

-- The lobby's inside (LobbyBuilder), a little in from its walls. The camera stays in here: Roblox's
-- own camera stops at walls but goes through see-through ones, like the window and the glass roof.
local LOBBY_MIN, LOBBY_MAX = Vector3.new(-39.3, 9.7, -133.2), Vector3.new(39.3, 27.4, -65.9)
player.CameraMaxZoomDistance = 16

-- Pulls the lobby camera in toward the player until it's inside.
local function keepInLobby()
	local from = camera.Focus.Position
	local way = camera.CFrame.Position - from
	local t = 1
	for _, axis in { "X", "Y", "Z" } do
		local a, w = (from :: any)[axis], (way :: any)[axis]
		local lo, hi = (LOBBY_MIN :: any)[axis], (LOBBY_MAX :: any)[axis]
		if w > 1e-4 then
			t = math.min(t, (hi - a) / w)
		elseif w < -1e-4 then
			t = math.min(t, (lo - a) / w)
		end
	end
	if t < 1 then
		camera.CFrame = camera.CFrame.Rotation + from + way * math.max(t, 0)
	end
end

local Settings = require(script.Parent:WaitForChild("Settings"))
local CC = Config.Camera
local moveAction = player:WaitForChild("Inputs"):WaitForChild("Controls"):WaitForChild("Move") :: InputAction

local crouch = 0 -- current eye drop from carving (studs), eased
local lookYaw, lookPitch = 0, 0 -- free-look offset from the default view (rad)
local track = 0 -- 0..1: how far the view has turned onto the puck
local bobAmount = 0 -- 0..1: stride bob/sway strength, eased
local stridePhase = 0 -- radians; one full turn = a left and a right stride
local fovKick = 0 -- degrees added while sprinting, eased
local down = 0 -- 0..1: how far the view has dropped for a knockdown, eased
local shake = 0 -- seconds of knockdown shake left
local wasDown = false

-- Move current toward target, ~95% of the way after `time` seconds.
local function ease(current: number, target: number, time: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-3 * dt / time))
end

local function wrapAngle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

RunService:BindToRenderStep("BreakawayCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	if not (root and root.Parent) then
		root = findRoot()
		if not root then
			if player:GetAttribute("OwnCamera") == true then
				return -- a screen has the camera (CustomizeScreen)
			end
			-- In the lobby: Roblox's own third-person camera (docs/LOBBY_PLAN.md).
			if camera.CameraType ~= Enum.CameraType.Custom then
				camera.CameraType = Enum.CameraType.Custom
				camera.FieldOfView = 70
			end
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and camera.CameraSubject ~= humanoid then
				camera.CameraSubject = humanoid
			end
			keepInLobby()
			return
		end
		ownSmoother:reset()
		HeadLook.reset()
	end
	local r = root :: BasePart
	camera.CameraType = Enum.CameraType.Scriptable
	local heading = (r:GetAttribute("Heading") :: number?) or 0
	local turnVel = (r:GetAttribute("TurnVel") :: number?) or 0
	-- Heading is where the current step ends. Above 60 fps the physics can be partway through it, so
	-- turn by the same share, or the stick and the view would turn on different frames (seen as two
	-- sticks).
	heading -= turnVel / 60 * (1 - CorrectionSmoothing.stepShare())
	-- Your body as drawn: eased over after a correction.
	local pose = CFrame.new(r.Position) * CFrame.Angles(0, heading, 0)
	local drawn = ownSmoother:update(pose, r.AssemblyLinearVelocity, Vector3.new(0, turnVel, 0), dt)
	local base = drawn.Position
	local _, yawOffset = (pose.Rotation:Inverse() * drawn.Rotation):ToEulerAnglesYXZ()
	heading += yawOffset
	-- Carve crouch: ease the eye down while carving, back up after.
	local target = if r:GetAttribute("Carving") then CC.CarveCrouch else 0
	crouch += (target - crouch) * (1 - math.exp(-dt / CC.CrouchTime))
	local eye = base + Vector3.new(0, Config.Skater.EyeHeight - crouch, 0)

	-- Knockdown: drop toward the ice while lying, back up during the get-up.
	local CK = Config.Checking
	local downFrames = (r:GetAttribute("DownFrames") :: number?) or 0
	local lying = downFrames > math.round(CK.GetUpTime * 60)
	if downFrames > 0 and not wasDown then
		shake = CK.ShakeTime
	end
	wasDown = downFrames > 0
	down = ease(down, if lying then 1 else 0, if lying then CK.CameraDropTime else CK.GetUpTime, dt)
	if down > 1e-3 then
		local iceEye = Config.Rink.IceY + CK.DownEyeHeight
		eye = Vector3.new(eye.X, eye.Y + (iceEye - eye.Y) * down, eye.Z)
	end
	if shake > 0 then
		shake = math.max(0, shake - dt)
		local a = CK.ShakeAmount * shake / CK.ShakeTime
		local t = os.clock() * 40
		eye += Vector3.new(math.noise(t, 1) * a, math.noise(t, 2) * a, math.noise(t, 3) * a)
	end

	-- Free-look (hold right mouse): the mouse turns the view. StickInputController leaves the
	-- stick where it was meanwhile. On release the view eases back to the heading.
	local touch = TouchControls.usingTouch() -- a finger also counts as a mouse button; WATCH is a button there
	if not touch and Settings.isDown("Look") then
		local d = UserInputService:GetMouseDelta()
		lookYaw = math.clamp(lookYaw - d.X * CC.LookSensitivity, -CC.LookYawMax, CC.LookYawMax)
		lookPitch = math.clamp(lookPitch - d.Y * CC.LookSensitivity, CC.LookPitchMin + CC.PitchDown, CC.LookPitchMax + CC.PitchDown)
	else
		lookYaw = ease(lookYaw, 0, CC.LookReturnTime, dt)
		lookPitch = ease(lookPitch, 0, CC.LookReturnTime, dt)
	end
	HeadLook.report(lookYaw, lookPitch) -- turns your head on other players' screens
	local yaw = heading + lookYaw
	local pitch = -CC.PitchDown + lookPitch

	-- Puck tracking (hold left click): the view eases onto the puck and follows it. The mouse
	-- keeps driving the stick (Q24).
	local puck = MyPuck.get()
	local tracking = puck ~= nil and (if touch then TouchControls.watching() else Settings.isDown("Watch"))
	track = ease(track, if tracking then 1 else 0, if tracking then CC.TrackInTime else CC.TrackOutTime, dt)
	if puck ~= watched then
		watched = puck
		puckSmoother:reset()
	end
	local puckAt = if puck then puckSmoother:update(puck.CFrame, puck.AssemblyLinearVelocity, puck.AssemblyAngularVelocity, dt).Position else nil
	if puckAt and track > 1e-3 then
		local to = puckAt - eye
		local puckYaw = math.atan2(-to.X, -to.Z)
		local puckPitch = math.clamp(math.atan2(to.Y, math.sqrt(to.X * to.X + to.Z * to.Z)), CC.LookPitchMin, CC.LookPitchMax)
		yaw += wrapAngle(puckYaw - yaw) * track
		pitch += (puckPitch - pitch) * track
	end

	-- Effects: a small dip and slight side-to-side roll each stride while pushing
	-- (Config.Camera.StrideBob), and a wider view while sprinting (Config.Camera.SprintFov).
	local bob, roll, fov = 0, 0, Settings.get("View")
	if CC.StrideBob then
		local v = r.AssemblyLinearVelocity
		local speed = math.sqrt(v.X * v.X + v.Z * v.Z)
		local move = moveAction:GetState()
		local pushing = typeof(move) == "Vector2" and move.Y > 0.1 and not r:GetAttribute("Airborne")
		bobAmount = ease(bobAmount, if pushing then math.min(speed / Config.Skater.MaxSpeed, 1) else 0, 0.3, dt)
		stridePhase = (stridePhase + speed * dt / CC.StrideLength * 2 * math.pi) % (2 * math.pi)
		bob = -CC.BobHeight * bobAmount * math.abs(math.sin(stridePhase))
		roll = CC.SwayRoll * bobAmount * math.sin(stridePhase)
	end
	roll += Config.Checking.DownRoll * down
	if CC.SprintFov then
		fovKick = ease(fovKick, if r:GetAttribute("Sprinting") then CC.SprintFovKick else 0, 0.3, dt)
		fov += fovKick
	end
	camera.FieldOfView = fov
	camera.CFrame = CFrame.new(eye + Vector3.new(0, bob, 0))
		* CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(pitch, 0, 0)
		* CFrame.Angles(0, 0, roll)
end)
