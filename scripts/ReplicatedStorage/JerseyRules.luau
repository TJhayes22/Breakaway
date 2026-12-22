--!strict
-- JerseyRules: what a jersey name and number may be (docs/CHARACTER_PLAN.md §16, §18).
-- Shared: the Jersey panel checks as you type, the server (JerseyService) checks again and
-- decides. Names are shown in capitals; the filter runs on the server only.

local JerseyRules = {}

JerseyRules.MaxNameLength = 16
JerseyRules.ChangeCooldown = 60 -- seconds between name changes (Roblox's rule for shown text)

-- Allowed: letters, digits, space, - . ' (the letter sheets also have # for filtered text).
local ALLOWED = "^[A-Z0-9 %-%.']*$"

-- Capitals, no spaces at the ends, no double spaces.
function JerseyRules.normalizeName(raw: string): string
	local s = string.upper(raw)
	s = string.gsub(s, "%s+", " ")
	s = string.gsub(s, "^ ", "")
	s = string.gsub(s, " $", "")
	return s
end

-- (ok, reason) for a normalized name. Empty is allowed (no name on the back).
function JerseyRules.checkName(name: string): (boolean, string?)
	if utf8.len(name) == nil or #name > JerseyRules.MaxNameLength then
		return false, "Up to " .. JerseyRules.MaxNameLength .. " characters."
	end
	if not string.match(name, ALLOWED) then
		return false, "Letters, numbers, spaces, - . and ' only."
	end
	return true, nil
end

-- (ok, normalized) for a number: "0" to "99", or "00".
function JerseyRules.checkNumber(raw: string): (boolean, string)
	local s = string.gsub(raw, "%s", "")
	if s == "00" then
		return true, s
	end
	if string.match(s, "^%d%d?$") then
		return true, tostring(tonumber(s))
	end
	return false, s
end

-- The name everyone starts with: the Roblox username in capitals, "_" shown as a space.
-- Usernames are always letters, digits and "_", so every default can be drawn.
function JerseyRules.defaultName(username: string): string
	local s = JerseyRules.normalizeName((string.gsub(username, "_", " ")))
	return string.sub(s, 1, JerseyRules.MaxNameLength)
end

-- A starting number from the user id (1-98), so teammates rarely match.
function JerseyRules.defaultNumber(userId: number): string
	return tostring(1 + math.abs(userId) % 98)
end

return JerseyRules
