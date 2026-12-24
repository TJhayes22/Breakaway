--!strict
-- PuckVisuals (client only): draws the puck (docs/MULTIPLAYER_PLAN.md stage 3).
--
-- The real puck (Workspace.Puck) is simulated and collides as always; it is only hidden on
-- this screen (LocalTransparencyModifier). A look-only copy is drawn on it every frame. It
-- sits exactly on the real puck, except right after a correction, when CorrectionSmoothing
-- eases it over (~0.1 s) instead of letting it snap. The practice rink's extra pucks
-- (Workspace.PracticePucks) are drawn the same way.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local CorrectionSmoothing = require(script.Parent.CorrectionSmoothing)

local drawn: { [BasePart]: { look: BasePart, smoother: any } } = {}

local function draw(puck: BasePart, name: string)
	local look = puck:Clone()
	for _, child in look:GetChildren() do
		if not child:IsA("Decal") and not child:IsA("Texture") and not child:IsA("SurfaceAppearance") then
			child:Destroy() -- keep only the looks
		end
	end
	look.Name = name
	look.Anchored = true
	look.CanCollide = false
	look.CanQuery = false
	look.CanTouch = false
	look.Massless = true
	look.Parent = workspace -- client-only part; never replicated
	puck.LocalTransparencyModifier = 1 -- hidden on this screen only; still collides as before
	drawn[puck] = { look = look, smoother = CorrectionSmoothing.new(Config.Smoothing.MaxPuckOffset) }
end

draw(workspace:WaitForChild("Puck") :: BasePart, "PuckLook") -- ReplayController looks for this name

task.spawn(function()
	local extras = workspace:WaitForChild("PracticePucks")
	extras.ChildAdded:Connect(function(p)
		draw(p :: BasePart, "PracticePuckLook")
	end)
	extras.ChildRemoved:Connect(function(p)
		local d = drawn[p :: BasePart]
		if d then
			drawn[p :: BasePart] = nil
			d.look:Destroy()
		end
	end)
	for _, p in extras:GetChildren() do
		draw(p :: BasePart, "PracticePuckLook")
	end
end)

RunService:BindToRenderStep("PuckVisuals", Enum.RenderPriority.Last.Value, function(dt: number)
	for puck, d in drawn do
		d.look.CFrame = d.smoother:update(puck.CFrame, puck.AssemblyLinearVelocity, puck.AssemblyAngularVelocity, dt)
	end
end)
