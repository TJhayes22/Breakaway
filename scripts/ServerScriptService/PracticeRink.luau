--!strict
-- PracticeRink: the practice rink's server side (docs/LOBBY_PLAN.md §14). Skate and shoot with a
-- set of pucks: no clock, score or faceoffs, even with friends on both teams (MatchServer starts
-- no match while it's on).
--   * Every private server is one, from its first player until it closes (PlayerSetup, Travel).
--     Public servers never are.
--   * Pucks: the match puck plus Config.Practice.Pucks - 1 copies in Workspace.PracticePucks,
--     lined up along the red line. The simulation steps them all, and R (in the simulation)
--     brings the one untouched the longest.
--   * A goal does nothing special (no horn: user, 2026-12-23); the puck stays in the net until R
--     or a line-up takes it.
--   * ReplicatedStorage.Practice holds what screens show: attributes On, Goalies (in the nets or
--     not; MatchServer builds them) and ServerId (this private server's, for invites).
--   * ReplicatedStorage.PracticeCommand ("LineUp" | "Goalies"): the T and G keys (PracticeHud).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local PuckSim = require(ReplicatedStorage.Simulation.PuckSim)

local C = Config.Practice
local puck = workspace:WaitForChild("Puck") :: BasePart

local PracticeRink = {}

local extras = Instance.new("Folder")
extras.Name = "PracticePucks"
extras.Parent = workspace

local practice = Instance.new("Configuration")
practice.Name = "Practice"
practice:SetAttribute("On", false)
practice:SetAttribute("Goalies", false)
practice.Parent = ReplicatedStorage

function PracticeRink.isOn(): boolean
	return practice:GetAttribute("On") == true
end

function PracticeRink.wantsGoalies(): boolean
	return PracticeRink.isOn() and practice:GetAttribute("Goalies") == true
end

local function all(): { BasePart }
	local list = extras:GetChildren() :: { any }
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	table.insert(list, 1, puck)
	return list
end

-- Where puck i of the row lies.
local function rowSpot(i: number): Vector3
	return Config.Puck.StartPosition + Vector3.new(0, 0, (i - (C.Pucks + 1) / 2) * C.RowSpacing)
end

function PracticeRink.lineUp()
	for i, p in all() do
		PuckSim.place(p, rowSpot(i))
		p:SetAttribute("Touched", 0)
		p:SetAttribute("By", "")
	end
end

-- Makes this server a practice rink, for good.
function PracticeRink.start(serverId: string)
	if PracticeRink.isOn() then
		return
	end
	practice:SetAttribute("ServerId", serverId)
	for i = 2, C.Pucks do
		local p = puck:Clone()
		p.Name = string.format("Puck%02d", i)
		PuckSim.place(p, rowSpot(i))
		p:SetAttribute("Touched", 0)
		p:SetAttribute("By", "")
		p.Parent = extras
	end
	practice:SetAttribute("On", true)
	PracticeRink.lineUp()
end

local lastCommand = 0
local command = Instance.new("RemoteEvent")
command.Name = "PracticeCommand"
command.OnServerEvent:Connect(function(player: Player, what: any)
	if not PracticeRink.isOn() or player:GetAttribute("OnIce") ~= true or os.clock() - lastCommand < C.CommandCooldown then
		return
	end
	if what == "LineUp" then
		lastCommand = os.clock()
		PracticeRink.lineUp()
	elseif what == "Goalies" then
		lastCommand = os.clock()
		practice:SetAttribute("Goalies", practice:GetAttribute("Goalies") ~= true)
	end
end)
command.Parent = ReplicatedStorage

return PracticeRink
