--!strict
-- PingShare: everyone's ping for the player list (PlayerList), as the player attribute Ping in ms.
-- A client can only measure its own, so the server shares them.

local Players = game:GetService("Players")

local EVERY = 3 -- s

while true do
	for _, player in Players:GetPlayers() do
		player:SetAttribute("Ping", math.round(player:GetNetworkPing() * 1000))
	end
	task.wait(EVERY)
end
