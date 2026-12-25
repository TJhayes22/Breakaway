--!strict
-- GoalEffectsMatch (client only): the scorer's goal effect (GoalEffects) at the net, the moment the
-- match says "Goal". Which one comes from the server: LastEffect on ReplicatedStorage.Match
-- (MatchServer). The replay plays it again (ReplayController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local GoalEffects = require(script.Parent:WaitForChild("GoalEffects"))

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")

local now: GoalEffects.Effect? = nil
local before = match:GetAttribute("State")

match:GetAttributeChangedSignal("State"):Connect(function()
	local state = match:GetAttribute("State")
	if state == before then
		return -- the signal comes several times for one change
	end
	before = state
	if now then
		now:stop()
		now = nil
	end
	if state ~= "Goal" then
		return
	end
	-- Home attacks +X.
	local side = if match:GetAttribute("LastGoal") == "Home" then 1 else -1
	local onIce = player:GetAttribute("OnIce") == true
	now = GoalEffects.play(match:GetAttribute("LastEffect"), GoalEffects.place(side), {
		volume = if onIce then 1 else Config.Lobby.Volume,
		mood = onIce,
	})
end)
