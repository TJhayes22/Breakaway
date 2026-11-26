--!strict
-- PuckVisuals (client only): draws the puck (docs/MULTIPLAYER_PLAN.md stage 3).
--
-- The real puck (Workspace.Puck) is simulated and collides as always; it is only hidden on
-- this screen (LocalTransparencyModifier). A look-only copy is drawn on it every frame. It
-- sits exactly on the real puck, except right after a correction, when CorrectionSmoothing
-- eases it over (~0.1 s) instead of letting it snap.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local CorrectionSmoothing = require(script.Parent.CorrectionSmoothing)

local puck = workspace:WaitForChild("Puck") :: BasePart

local look = puck:Clone()
for _, child in look:GetChildren() do
	if not child:IsA("Decal") and not child:IsA("Texture") and not child:IsA("SurfaceAppearance") then
		child:Destroy() -- keep only the looks
	end
end
look.Name = "PuckLook"
look.Anchored = true
look.CanCollide = false
look.CanQuery = false
look.CanTouch = false
look.Massless = true
look.Parent = workspace -- client-only part; never replicated

puck.LocalTransparencyModifier = 1 -- hidden on this screen only; still collides as before

local smoother = CorrectionSmoothing.new(Config.Smoothing.MaxPuckOffset)

RunService:BindToRenderStep("PuckVisuals", Enum.RenderPriority.Last.Value, function(dt: number)
	look.CFrame = smoother:update(puck.CFrame, puck.AssemblyLinearVelocity, puck.AssemblyAngularVelocity, dt)
end)
