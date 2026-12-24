--!strict
-- MyPuck (client only): which puck this screen is about. In a match there's only one. On the
-- practice rink (docs/LOBBY_PLAN.md §14) it's the one you last touched or dropped (the pucks'
-- By and Touched attributes, written by the simulation), or the nearest until you've touched one.
-- Used by the camera (hold left click), the landing marker and the goalies' drawn heads.

local Players = game:GetService("Players")

local MyPuck = {}

local mySkater = "Skater_" .. Players.LocalPlayer.Name

local function extras(): { Instance }
	local folder = workspace:FindFirstChild("PracticePucks")
	return if folder then folder:GetChildren() else {}
end

function MyPuck.get(): BasePart?
	local main = workspace:FindFirstChild("Puck") :: BasePart?
	local list = extras()
	if #list == 0 or not main then
		return main
	end
	table.insert(list, main)
	local eye = workspace.CurrentCamera.CFrame.Position
	local best: BasePart?, bestScore = main, math.huge
	for _, p in list do
		if p:IsA("BasePart") then
			local score = if p:GetAttribute("By") == mySkater
				then -((p:GetAttribute("Touched") :: number?) or 0)
				else (p.Position - eye).Magnitude
			if score < bestScore then
				best, bestScore = p, score
			end
		end
	end
	return best
end

-- The puck a goalie is playing (Root attribute Watch, practice only), else the match puck.
function MyPuck.watchedBy(root: BasePart): BasePart?
	local name = root:GetAttribute("Watch")
	if typeof(name) == "string" then
		for _, p in extras() do
			if p.Name == name then
				return p :: BasePart
			end
		end
	end
	return workspace:FindFirstChild("Puck") :: BasePart?
end

return MyPuck
