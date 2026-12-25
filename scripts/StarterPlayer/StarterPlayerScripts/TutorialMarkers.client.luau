--!strict
-- TutorialMarkers (client only, look only): the tutorial's glowing markers on the ice
-- (docs/LOBBY_PLAN.md §16): rings to skate through, the box to stop in, gates between cones, pass
-- targets, the net to shoot at, a circle around the puck, and an arrow in front of you toward the
-- next one while it's far (or the puck, if you've lost it). Nothing to bump into.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local Steps = require(ReplicatedStorage.TutorialSteps)

local state = ReplicatedStorage:WaitForChild("Tutorial")
local player = Players.LocalPlayer

local NOW = Color3.fromRGB(90, 255, 160)
local LATER = Color3.fromRGB(120, 170, 255)
local ICE = Config.Rink.IceY + 0.05
local ARROW_AHEAD = 9.5 -- studs in front of you, past where the puck lies
local ARROW_FROM = 13 -- studs to the target before it shows
local PUCK_LOST = 11 -- studs from you: the arrow points to the puck
local CONE = Color3.fromRGB(255, 130, 40)

local anchor: Part? = nil
local arrow: ConeHandleAdornment
local rings: { CylinderHandleAdornment } = {}
local puckRing: CylinderHandleAdornment?
local groups: { { any } } = {} -- the pieces of each gate or target, in order

local function adorn(class: string, name: string, color: Color3): any
	local a = Instance.new(class) :: any
	a.Name = name
	a.Color3 = color
	a.Adornee = anchor
	a.AlwaysOnTop = false
	a.Parent = anchor
	return a
end

-- Everything for one step, made when it starts.
local function build(step: Steps.Step?)
	if anchor then
		anchor:Destroy()
	end
	local part = Instance.new("Part")
	part.Name = "TutorialMarkers"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.05, 0.05, 0.05)
	part.CFrame = CFrame.new()
	part.Parent = workspace -- client-only part; never replicated
	anchor = part
	rings, groups, puckRing = {}, {}, nil
	arrow = adorn("ConeHandleAdornment", "Arrow", NOW)
	arrow.Radius = 0.4
	arrow.Height = 2.4
	arrow.Visible = false
	if not step then
		return
	end
	if step.kind == "Rings" then
		-- Standing hoops, each facing the way you come from.
		local from = Steps.Start
		for i, spot in step.spots do
			local r = adorn("CylinderHandleAdornment", "Ring" .. i, LATER) :: CylinderHandleAdornment
			r.Radius = Steps.RingRadius
			r.InnerRadius = Steps.RingRadius - 0.35
			r.Height = 0.35
			local at = Vector3.new(spot.X, ICE + Steps.RingRadius - 0.6, spot.Z)
			r.CFrame = CFrame.lookAlong(at, spot - from)
			rings[i] = r
			from = spot
		end
	elseif step.kind == "Box" then
		local half = step.size :: number
		local at = Vector3.new(step.spots[1].X, ICE, step.spots[1].Z)
		local fill = adorn("BoxHandleAdornment", "Fill", NOW) :: BoxHandleAdornment
		fill.Size = Vector3.new(half * 2, 0.02, half * 2)
		fill.CFrame = CFrame.new(at)
		fill.Transparency = 0.75
		for _, side in { -1, 1 } do
			local a = adorn("BoxHandleAdornment", "Side", NOW) :: BoxHandleAdornment
			a.Size = Vector3.new(half * 2 + 0.4, 0.3, 0.4)
			a.CFrame = CFrame.new(at + Vector3.new(0, 0.1, side * half))
			local b = adorn("BoxHandleAdornment", "Side", NOW) :: BoxHandleAdornment
			b.Size = Vector3.new(0.4, 0.3, half * 2 + 0.4)
			b.CFrame = CFrame.new(at + Vector3.new(side * half, 0.1, 0))
		end
	else
		local r = adorn("CylinderHandleAdornment", "PuckRing", NOW) :: CylinderHandleAdornment
		r.Radius = 1.3
		r.InnerRadius = 1.1
		r.Height = 0.03
		puckRing = r
	end
	if step.kind == "Carry" then
		for i, spot in step.spots do
			local half = step.size :: number
			local line = adorn("BoxHandleAdornment", "Gate" .. i, NOW) :: BoxHandleAdornment
			line.Size = Vector3.new(0.4, 0.02, half * 2)
			line.CFrame = CFrame.new(spot.X, ICE, spot.Z)
			groups[i] = { line }
			for _, side in { -1, 1 } do
				local cone = adorn("ConeHandleAdornment", "Cone" .. i, CONE) :: ConeHandleAdornment
				cone.Radius = 0.7
				cone.Height = 2.2
				cone.CFrame = CFrame.new(spot.X, ICE, spot.Z + side * half) * CFrame.Angles(math.pi / 2, 0, 0)
				table.insert(groups[i], cone)
			end
		end
	elseif step.kind == "Pass" then
		for i, spot in step.spots do
			groups[i] = {}
			for _, size in { { step.size :: number, (step.size :: number) - 0.6 }, { 1.5, 0.02 } } do
				local r = adorn("CylinderHandleAdornment", "Target" .. i, NOW) :: CylinderHandleAdornment
				r.Radius = size[1]
				r.InnerRadius = size[2]
				r.Height = 0.03
				r.CFrame = CFrame.new(spot.X, ICE, spot.Z) * CFrame.Angles(math.pi / 2, 0, 0)
				table.insert(groups[i], r)
			end
		end
	elseif step.kind == "Shoot" then
		-- The goal's frame glows.
		local G = Config.Goal
		local x, z, top, thick = step.spots[1].X, G.Width / 2 + G.BarRadius, G.Height + G.BarRadius, G.BarRadius * 2 + 0.15
		groups[1] = {}
		for _, bar in { { Vector3.new(x, top / 2, -z), Vector3.new(thick, top, thick) }, { Vector3.new(x, top / 2, z), Vector3.new(thick, top, thick) }, { Vector3.new(x, top, 0), Vector3.new(thick, thick, z * 2 + thick) } } do
			local b = adorn("BoxHandleAdornment", "Frame", NOW) :: BoxHandleAdornment
			b.CFrame = CFrame.new(bar[1])
			b.Size = bar[2]
			table.insert(groups[1], b)
		end
	end
end

local function clear()
	if anchor then
		anchor:Destroy()
		anchor = nil
	end
end

local built = -1
local function draw()
	local on = state:GetAttribute("On") == true and player:GetAttribute("OnIce") == true and state:GetAttribute("Phase") == "Do"
	local i = if on then (state:GetAttribute("Step") :: number?) or 1 else 0
	if i ~= built then
		built = i
		if on then
			build(Steps.List[i])
		else
			clear()
		end
	end
	if not on then
		return
	end
	local step = Steps.List[i]
	local target: Vector3? = nil
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 5)
	local view = workspace.CurrentCamera.CFrame
	local here = Vector3.new(view.X, 0, view.Z)
	if step.kind == "Rings" then
		local nextOne = ((state:GetAttribute("Progress") :: number?) or 0) + 1
		for k, r in rings do
			r.Visible = k >= nextOne
			r.Color3 = if k == nextOne then NOW else LATER
			r.Transparency = if k == nextOne then 0.25 * pulse else 0.6
		end
		target = step.spots[nextOne]
	elseif step.kind == "Box" then
		target = step.spots[1]
	else
		local nextOne = ((state:GetAttribute("Progress") :: number?) or 0) + 1
		for k, pieces in groups do
			for _, piece in pieces do
				piece.Visible = k == nextOne or (k > nextOne and step.kind == "Carry")
				if piece:IsA("ConeHandleAdornment") then
					piece.Transparency = 0 -- cones are always solid; the line between them shows whose turn it is
				else
					piece.Color3 = if k == nextOne then NOW else LATER
					piece.Transparency = if k == nextOne then 0.3 * pulse else 0.45
				end
			end
		end
		target = step.spots[nextOne]
		local puck = (workspace:FindFirstChild("PuckLook") or workspace:FindFirstChild("Puck")) :: BasePart?
		if puck and puckRing then
			local at = Vector3.new(puck.Position.X, 0, puck.Position.Z)
			if not target or (at - here).Magnitude > PUCK_LOST then
				target = at
			end
			puckRing.CFrame = CFrame.new(puck.Position.X, ICE, puck.Position.Z) * CFrame.Angles(math.pi / 2, 0, 0)
			puckRing.Transparency = 0.4 * pulse
		end
	end
	-- The arrow lies on the ice in front of the view, pointing at the target.
	local look = Vector3.new(view.LookVector.X, 0, view.LookVector.Z)
	local to = if target then target - here else Vector3.zero
	arrow.Visible = target ~= nil and to.Magnitude > ARROW_FROM and look.Magnitude > 0.01
	if arrow.Visible then
		local at = here + look.Unit * ARROW_AHEAD + Vector3.new(0, ICE + 0.4, 0)
		arrow.CFrame = CFrame.lookAlong(at, to)
	end
end
RunService:BindToRenderStep("TutorialMarkers", Enum.RenderPriority.Last.Value, draw)
