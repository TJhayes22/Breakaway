--!strict
-- DebugOverlay (dev only): on-screen readout of skater/stick/puck state plus Server
-- Authority health. Misprediction stats aren't available to game scripts
-- (RunService.Misprediction is plugin-only); use Studio's Server Authority visualizer
-- (Ctrl+Shift+F6) or the MCP measurement snippet for those.
--
-- F2 toggles the blade-yaw readout (also settable via the player attribute "StickDebug").
-- G toggles the AI goalies' puck colliders (pads, five-hole, body) as see-through blocks.
-- F1 shows or hides the overlay; it starts hidden. The "net" lines come from NetStats (playtest
-- numbers, docs/MATCH_PLAN.md §20.2). Studio only: live players get neither the overlay nor its
-- keys (user, 2026-12-22).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local StickSim = require(ReplicatedStorage.Simulation.StickSim)
local NetStats = require(script.Parent:WaitForChild("NetStats"))

local player = Players.LocalPlayer
local stickAim = player:WaitForChild("Inputs"):WaitForChild("Controls"):WaitForChild("StickAim") :: InputAction
local lastPrint = 0
local skaterFolder = workspace:WaitForChild("Skaters")
local puck = workspace:WaitForChild("Puck") :: BasePart

local gui = Instance.new("ScreenGui")
gui.Name = "DebugOverlay"
gui.ResetOnSpawn = false
local label = Instance.new("TextLabel")
label.Size = UDim2.fromOffset(380, 206)
label.Position = UDim2.fromOffset(10, 10)
label.BackgroundTransparency = 0.4
label.BackgroundColor3 = Color3.new(0, 0, 0)
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.Code
label.TextSize = 14
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextYAlignment = Enum.TextYAlignment.Top
label.Parent = gui
label.Visible = false
gui.Parent = player:WaitForChild("PlayerGui")

local function myRoot(): BasePart?
	for _, model in skaterFolder:GetChildren() do
		if model:GetAttribute("UserId") == player.UserId then
			return model:FindFirstChild("Root") :: BasePart?
		end
	end
	return nil
end

local function status(inst: Instance?): string
	if not inst then
		return "-"
	end
	local ok, s = pcall(function()
		return RunService:GetPredictionStatus(inst)
	end)
	return if ok then tostring(s):gsub("^Enum%.%w+%.", "") else "err"
end

-- Goalie collider view (G). Local only: Transparency set on the client doesn't replicate,
-- and the parts' size/collision are untouched. Pads orange, body cyan; the goalie's own
-- body is faded so the body collider inside it shows. The gap between the pads is the five-hole.
local GOALIE_BOX_COLORS = {
	PadLeft = Color3.fromRGB(255, 140, 0),
	PadRight = Color3.fromRGB(255, 140, 0),
	Waist = Color3.fromRGB(0, 200, 255),
	Chest = Color3.fromRGB(0, 200, 255),
	Head = Color3.fromRGB(0, 200, 255),
}
local showGoalieBoxes = false

local function applyGoalieBoxes(model: Instance)
	if model:GetAttribute("Goalie") ~= true then
		return
	end
	for name, color in GOALIE_BOX_COLORS do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Transparency = if showGoalieBoxes then 0.4 else 1
			part.Color = color
		end
	end
	local root = model:FindFirstChild("Root")
	if root and root:IsA("BasePart") then
		root.LocalTransparencyModifier = if showGoalieBoxes then 0.8 else 0
	end
end

-- Goalies are rebuilt when a match starts, so style new ones too.
skaterFolder.ChildAdded:Connect(function(model)
	task.delay(0.5, function()
		if showGoalieBoxes and model.Parent then
			applyGoalieBoxes(model)
		end
	end)
end)

RunService.RenderStepped:Connect(function()
	if not label.Visible then
		return
	end
	local root = myRoot()
	local blade = root and root.Parent and root.Parent:FindFirstChild("Stick") and (root.Parent :: Instance).Stick:FindFirstChild("Blade") :: BasePart?
	local speed = if root then Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude else 0
	local bladeSpeed = if blade then blade.AssemblyLinearVelocity.Magnitude else 0
	label.Text = table.concat({
		string.format(" skater  %5.1f studs/s  heading %4.0f deg", speed, math.deg((root and root:GetAttribute("Heading") :: number?) or 0)),
		string.format(" blade   %5.1f studs/s", bladeSpeed),
		string.format(" puck    %5.1f studs/s  y=%.2f", puck.AssemblyLinearVelocity.Magnitude, puck.Position.Y),
		string.format(" predict root=%s blade=%s puck=%s", status(root), status(blade), status(puck)),
		string.format(" blade steps %s", tostring((root and root:GetAttribute("BladeSteps")) or "-")),
		" WASD skate | Shift sprint | Ctrl carve | C stop | Space jump | R puck",
		" mouse stick | scroll blade | RMB look | LMB track puck | F2 stick debug | F3 stick skin",
		" F4 add/remove bot opponent, F6 own every item, P get packs (Studio) | G goalie boxes | R puck outside matches | F1 hide",
	}, "\n") .. "\n" .. table.concat(NetStats.lines(), "\n")

	if player:GetAttribute("StickDebug") == true then
		local state = stickAim:GetState()
		local aim = if typeof(state) == "Vector2" then state else Vector2.zero
		local b = StickSim.computeBladeYaw(aim)
		local side = if math.abs(b.lateral) <= StickSim.BLADE_YAW.FlipWidth then "middle" elseif b.lateral > 0 then "right" else "left"
		-- Forehand forward when the toe points to the forehand side (right for a right shot).
		local forehandToe = if Config.Stick.Handedness == "Left" then -1 else 1
		local face = if math.abs(b.flip) < 0.5 then "flipping" elseif b.flip * forehandToe > 0 then "FOREHAND" else "BACKHAND"
		-- Measured: the actual blade's toe yaw relative to the heading, to compare with target.
		local measured = "-"
		if root and blade then
			local x = CFrame.Angles(0, (root:GetAttribute("Heading") :: number?) or 0, 0):VectorToObjectSpace(blade.CFrame.XVector)
			measured = string.format("%+.1f", math.deg(math.atan2(x.X, -x.Z)))
		end
		-- Scroll tilt (STICK_DESIGN.md §12): what the current scroll step does to the pose.
		local steps = (root and root:GetAttribute("BladeSteps") :: number?) or 0
		local t = StickSim.computeTilt(aim, steps)
		local lines = {
			string.format(" STICK lateral %+.2f  depth %.2f  side %s  face %s", b.lateral, b.depth, side, face),
			string.format(" face %+.1f deg  toe target %+.1f / blade %s deg", math.deg(b.faceYaw), math.deg(b.toeYaw), measured),
			string.format(" flip %+.2f  side %.2f  pullback %.2f", b.flip, b.sideWeight, b.pullBack),
			string.format(" tilt step %+d  roll %+.1f  shaft lie %.1f  blade vs shaft %+.1f  face lean %+.1f", steps, math.deg(t.roll), math.deg(t.lie), math.deg(t.swing), math.deg(t.alpha)),
		}
		-- Reach (STICK_DESIGN.md §13): blended reach and lift, close-in lean, where the hands are
		-- against their rest point (out = forward along the heading, down), the arm's stretch,
		-- and the drawn stick's measured length (heel to butt; should never change).
		if root then
			local heading = (root:GetAttribute("Heading") :: number?) or 0
			local p = StickSim.computePose(root.Position, heading, aim, steps)
			local d = CFrame.Angles(0, heading, 0):VectorToObjectSpace(p.hands - p.restHands)
			local R = Config.Stick.Reach
			local reachStuds = R.Min + (R.Max - R.Min) * p.reach
			local length = "-"
			local stick = root.Parent and root.Parent:FindFirstChild("Stick")
			local shaft = stick and stick:FindFirstChild("Shaft") :: BasePart?
			local handle = stick and stick:FindFirstChild("Handle") :: BasePart?
			if shaft and handle then
				local heel = shaft.CFrame * Vector3.new(0, 0, shaft.Size.Z / 2)
				local butt = handle.CFrame * Vector3.new(0, 0, -handle.Size.Z / 2)
				length = string.format("%.2f", (butt - heel).Magnitude)
			end
			table.insert(lines, string.format(" reach %.2f studs  lift %.2f  close %.2f  hands fwd %+.2f side %+.2f up %+.2f  arm %.2f/%.2f  stick %s",
				reachStuds, p.lift, p.close, -d.Z, d.X, d.Y, (p.hands - p.shoulder).Magnitude, R.ArmLength, length))
		end
		label.Size = UDim2.fromOffset(700, 296)
		label.Text ..= "\n" .. table.concat(lines, "\n")
		local now = os.clock()
		if now - lastPrint > 0.5 then
			lastPrint = now
			print("[StickDebug]" .. table.concat(lines, " |"))
		end
	else
		label.Size = UDim2.fromOffset(380, 206)
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.F1 then
		label.Visible = not label.Visible
	elseif not processed and input.KeyCode == Enum.KeyCode.G and not ReplicatedStorage.Practice:GetAttribute("On") then
		-- (On the practice rink G is the goalie switch: PracticeHud.)
		showGoalieBoxes = not showGoalieBoxes
		for _, model in skaterFolder:GetChildren() do
			applyGoalieBoxes(model)
		end
	elseif not processed and input.KeyCode == Enum.KeyCode.F2 then
		player:SetAttribute("StickDebug", player:GetAttribute("StickDebug") ~= true)
	elseif not processed and input.KeyCode == Enum.KeyCode.F3 then
		-- Studio only: DevTestHarness creates this remote (cycles the stick skin).
		local cycle = ReplicatedStorage:FindFirstChild("DevCycleStickSkin")
		if cycle and cycle:IsA("RemoteEvent") then
			cycle:FireServer()
		end
	elseif not processed and input.KeyCode == Enum.KeyCode.F4 then
		-- Studio only: DevTestHarness creates this remote (adds or removes a bot opponent).
		local toggle = ReplicatedStorage:FindFirstChild("DevToggleBotOpponent")
		if toggle and toggle:IsA("RemoteEvent") then
			toggle:FireServer()
		end
	elseif not processed and input.KeyCode == Enum.KeyCode.F6 then
		-- Studio only too: every item, for this playtest.
		local ownAll = ReplicatedStorage:FindFirstChild("DevOwnAll")
		if ownAll and ownAll:IsA("RemoteEvent") then
			ownAll:FireServer()
		end
	elseif not processed and input.KeyCode == Enum.KeyCode.P then
		-- Studio only too: one of every pack.
		local givePacks = ReplicatedStorage:FindFirstChild("DevGivePacks")
		if givePacks and givePacks:IsA("RemoteEvent") then
			givePacks:FireServer()
		end
	end
end)
