--!strict
-- HeadLookServer: passes each player's free look on to everyone (docs/CHARACTER_PLAN.md §23).
-- The client's HeadLook sends yaw and pitch; this checks them, limits them to what a head can do
-- and puts them on that player's own skater as the attributes HeadYaw / HeadPitch (radians),
-- which SkaterPose draws. Look only: nothing in the simulation reads them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local H = require(ReplicatedStorage.Config).Look.HeadTurn
local YAW, UP, DOWN = math.rad(H.YawMax), math.rad(H.UpMax), math.rad(H.DownMax)
local PER_SECOND = H.SendRate * 2 -- room for messages that arrive bunched up
local skaters = workspace:WaitForChild("Skaters")

local remote = Instance.new("RemoteEvent")
remote.Name = "HeadLook"

local windows: { [Player]: { start: number, count: number } } = {}

local function finite(x: any): boolean
	return typeof(x) == "number" and x == x and math.abs(x) < math.huge
end

remote.OnServerEvent:Connect(function(player: Player, yaw: any, pitch: any)
	if not (H.Enabled and finite(yaw) and finite(pitch)) then
		return
	end
	local now = os.clock()
	local w = windows[player]
	if not w or now - w.start >= 1 then
		w = { start = now, count = 0 }
		windows[player] = w
	end
	w.count += 1
	if w.count > PER_SECOND then
		return
	end
	for _, model in skaters:GetChildren() do
		if model:GetAttribute("UserId") == player.UserId then
			model:SetAttribute("HeadYaw", math.clamp(yaw, -YAW, YAW))
			model:SetAttribute("HeadPitch", math.clamp(pitch, -DOWN, UP))
			return
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	windows[player] = nil
end)

remote.Parent = ReplicatedStorage
