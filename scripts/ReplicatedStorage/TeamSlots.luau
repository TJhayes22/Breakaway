--!strict
-- TeamSlots: the six spots on the ice, a center and two defensemen on each team, and who has
-- them. Used by the lobby's picker to show them (SpotPicker) and by the server to check a pick
-- (PlayerSetup) and to place bots (MatchServer), so both always agree on the rules:
--   * one skater per spot;
--   * you can't join the team that already has more players.
-- A spot is taken by a skater on the ice (attributes Team and Position) or by a player counting
-- down to jump in (player attributes JoinTeam and JoinPosition).

local Players = game:GetService("Players")

local TeamSlots = {}

TeamSlots.Order = { "C", "LD", "RD" } -- also the order they step in for a missing center
TeamSlots.Names = { C = "Center", LD = "Left defense", RD = "Right defense" } :: { [string]: string }

export type Team = { count: number, taken: { [string]: string } } -- position -> who has it
export type Slots = { [string]: Team }

-- Who has what now, leaving out `ignore`.
function TeamSlots.read(ignore: Player?): Slots
	local slots: Slots = { Home = { count = 0, taken = {} }, Away = { count = 0, taken = {} } }
	local function add(team: any, position: any, name: string)
		local t = slots[team]
		if t then
			t.count += 1
			if typeof(position) == "string" then
				t.taken[position] = name
			end
		end
	end
	local skating: { [number]: boolean } = {}
	local folder = workspace:FindFirstChild("Skaters")
	for _, m in if folder then folder:GetChildren() else {} do
		local userId = m:GetAttribute("UserId")
		if typeof(userId) == "number" then
			skating[userId] = true
		end
		if m:GetAttribute("Goalie") ~= true and not (ignore and userId == ignore.UserId) then
			local who = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
			add(m:GetAttribute("Team"), m:GetAttribute("Position"), if who then who.DisplayName else m.Name)
		end
	end
	for _, p in Players:GetPlayers() do
		if p ~= ignore and not skating[p.UserId] and p:GetAttribute("JoinTeam") then
			add(p:GetAttribute("JoinTeam"), p:GetAttribute("JoinPosition"), p.DisplayName)
		end
	end
	return slots
end

-- May someone join this spot? If not, why.
function TeamSlots.check(slots: Slots, team: string, position: string): (boolean, string?)
	local other = if team == "Home" then "Away" else "Home"
	if slots[team].taken[position] then
		return false, slots[team].taken[position] .. " has that spot."
	end
	if slots[team].count > slots[other].count then
		return false, string.upper(team) .. " has more players right now."
	end
	return true, nil
end

function TeamSlots.firstFree(slots: Slots, team: string): string?
	for _, position in TeamSlots.Order do
		if not slots[team].taken[position] then
			return position
		end
	end
	return nil
end

return TeamSlots
