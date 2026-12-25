--!strict
-- Screens (client only): makes sure only one full screen menu is open at a time. Each screen
-- registers how to show and hide itself; anything can open or close one by name:
-- "Play", "Servers", "Spots", "Customize", "Controls", "Stats", "Settings", "Daily", "Packs", "Shop", "PracticeOffer", "TutorialOffer",
-- "TutorialEnd".

local Screens = {}

type Screen = { show: () -> (), hide: () -> () }
local screens: { [string]: Screen } = {}
local open = ""
local changed = Instance.new("BindableEvent")
Screens.Changed = changed.Event

function Screens.register(name: string, show: () -> (), hide: () -> ())
	screens[name] = { show = show, hide = hide }
end

-- The open screen's name, or "".
function Screens.current(): string
	return open
end

-- Closes the open screen, or only if it's `name`.
function Screens.close(name: string?)
	if open == "" or (name and name ~= open) then
		return
	end
	local was = screens[open]
	open = ""
	was.hide()
	changed:Fire()
end

function Screens.open(name: string)
	if open == name or not screens[name] then
		return
	end
	Screens.close()
	open = name
	screens[name].show()
	changed:Fire()
end

return Screens
