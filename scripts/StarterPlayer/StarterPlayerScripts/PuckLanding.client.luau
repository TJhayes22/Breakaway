--!strict
-- PuckLanding (client only, look only): the landing marker, like Rocket League's ball marker.
-- While the puck is in the air, a solid spot on the ice shows where it will come down, and a
-- ring around it closes, meeting it as the puck lands. The spot comes from
-- Simulation.PuckFlight every frame, so a tip or a rebound moves it right away.
-- Everyone sees the same marker. Settings: Config.PuckLanding.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local PuckFlight = require(ReplicatedStorage.Simulation.PuckFlight)

local C = Config.PuckLanding
if not C.Enabled then
	return
end

local MyPuck = require(script.Parent:WaitForChild("MyPuck"))
workspace:WaitForChild("Puck")
local match = ReplicatedStorage:WaitForChild("Match")
local HEIGHT = Config.Rink.IceY + 0.04 -- just above the painted lines

local anchor = Instance.new("Part")
anchor.Name = "PuckLandingMarker"
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.CastShadow = false
anchor.Transparency = 1
anchor.Size = Vector3.new(0.05, 0.05, 0.05)
anchor.Parent = workspace -- client-only part; never replicated

local function ring(name: string): CylinderHandleAdornment
	local r = Instance.new("CylinderHandleAdornment")
	r.Name = name
	r.Adornee = anchor
	r.CFrame = CFrame.Angles(math.pi / 2, 0, 0) -- flat on the ice
	r.Height = 0.02
	r.Color3 = C.Color
	r.AlwaysOnTop = false -- players and sticks cover it
	r.Transparency = 1
	r.Visible = false
	r.Parent = anchor
	return r
end
local spot = ring("Spot")
spot.Radius = C.SpotRadius
spot.InnerRadius = 0.02 -- a pinhole: with none, the solid disc didn't draw in its color
local closing = ring("Closing")

local alpha = 0 -- 0 hidden, 1 shown
local shownAt: Vector3? = nil
local flying = false -- this flight got high enough to show
local shownFor: BasePart? = nil -- the puck it's about (the practice rink has several)

RunService:BindToRenderStep("PuckLanding", Enum.RenderPriority.Last.Value, function(dt: number)
	local puck = MyPuck.get()
	if not puck then
		return
	end
	if puck ~= shownFor then
		shownFor, flying = puck, false
	end
	local position, velocity = puck.Position, puck.AssemblyLinearVelocity
	local inAir = position.Y > Config.Puck.FlatOnIceY
	if not inAir then
		flying = false
	elseif PuckFlight.peak(position, velocity) >= C.MinPeak then
		flying = true
	end

	local target: Vector3?, left = nil, 0
	local state = match:GetAttribute("State")
	if flying and state ~= "Replay" and state ~= "Faceoff" then
		target, left = PuckFlight.landing(position, velocity)
	end

	if target then
		local from = shownAt
		if alpha <= 0 or not from or (target - from).Magnitude > 3 then
			shownAt = target -- a new flight or a rebound: go straight there
		else
			shownAt = from:Lerp(target, 1 - math.exp(-3 * dt / C.FollowTime))
		end
		local radius = math.min(C.SpotRadius + C.LineWidth + C.GrowPerSecond * left, C.MaxRadius)
		closing.Radius = radius
		closing.InnerRadius = radius - C.LineWidth
	end
	alpha = math.clamp(alpha + (if target then dt else -dt) / C.FadeTime, 0, 1)

	local visible = alpha > 0
	spot.Visible = visible
	closing.Visible = visible
	if visible and shownAt then
		anchor.CFrame = CFrame.new(shownAt.X, HEIGHT, shownAt.Z)
		local transparency = 1 - alpha * (1 - C.Transparency)
		spot.Transparency = transparency
		closing.Transparency = transparency
	end
end)
