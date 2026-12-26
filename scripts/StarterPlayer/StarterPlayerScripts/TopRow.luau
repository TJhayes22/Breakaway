--!strict
-- TopRow (client only): shares out the top of the screen on the ice. Our round buttons (TopIcons) are
-- at its left end and LOBBY (LobbyController) at its right; the score, the practice buttons and the
-- tutorial's box take a seat between them: in the middle of the screen if that's free, else in the
-- middle of the gap, else in the middle of the screen just below the round buttons.

local TopRow = {}

local GAP = 8
local ends: { [string]: GuiObject } = {}
local seated: { [GuiObject]: number } = {} -- -> its distance from the top when it's in the row

local function place(o: GuiObject, y: number)
	local gui = o:FindFirstAncestorOfClass("ScreenGui")
	if not gui or gui.AbsoluteSize.X < 1 then
		return
	end
	local from, wide, w = gui.AbsolutePosition, gui.AbsoluteSize.X, o.AbsoluteSize.X
	local least, most, below = GAP, wide - GAP, y
	local left, right = ends.Left, ends.Right
	if left and left.Visible then
		least = left.AbsolutePosition.X - from.X + left.AbsoluteSize.X + GAP
		below = left.AbsolutePosition.Y - from.Y + left.AbsoluteSize.Y + GAP
	end
	if right and right.Visible then
		most = right.AbsolutePosition.X - from.X - GAP
	end
	local middle = wide / 2
	if most - least >= w then
		middle, below = math.clamp(middle, least + w / 2, most - w / 2), y
	end
	o.Position = UDim2.fromOffset(math.round(middle), math.round(below))
end
local function update()
	for o, y in seated do
		place(o, y)
	end
end
local function follow(o: GuiObject)
	for _, property in { "AbsoluteSize", "AbsolutePosition", "Visible" } do
		o:GetPropertyChangedSignal(property):Connect(update)
	end
	update()
end

-- What's at the "Left" or "Right" end.
function TopRow.setEnd(side: string, o: GuiObject)
	ends[side] = o
	follow(o)
end

-- Seats `o`, `y` from the top.
function TopRow.seat(o: GuiObject, y: number)
	o.AnchorPoint = Vector2.new(0.5, 0)
	seated[o] = y
	o:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	local gui = o:FindFirstAncestorOfClass("ScreenGui")
	if gui then
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
		gui:GetPropertyChangedSignal("Enabled"):Connect(update)
	end
	update()
end

return TopRow
