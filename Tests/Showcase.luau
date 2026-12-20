--[[
	Visual check for Faye. Load this module with your UI loader.

	Every counter should go up by exactly 1 per action. A counter that jumps by 2
	means an event is connected twice.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Faye = require(ReplicatedStorage.CAM.Faye)

local PANEL = Color3.fromRGB(28, 30, 36)
local SURFACE = Color3.fromRGB(44, 47, 56)
local ACCENT = Color3.fromRGB(88, 130, 255)
local ACCENT_ALT = Color3.fromRGB(64, 176, 132)
local TEXT = Color3.fromRGB(235, 237, 242)
local MUTED = Color3.fromRGB(160, 165, 178)

return function(Target)
	local Thread = Faye.new()

	local Clicks = Thread:Value(0)
	local StateClicks = Thread:Value(0)
	local Mode = Thread:Value(false)
	local Enters = Thread:Value(0)
	local Leaves = Thread:Value(0)
	local Rows = Thread:Value(3)
	local HoverColor = Thread:Value(SURFACE)

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	-- gives an already created instance its position in the panel
	local function placed(instance: Instance)
		(instance :: any).LayoutOrder = nextOrder()
		return instance
	end

	local function corner()
		return Thread:Create "UICorner" { CornerRadius = UDim.new(0, 6) }
	end

	local function heading(text: string)
		return Thread:Create "TextLabel" {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			TextColor3 = MUTED,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = text,
		}
	end

	-- text is a string or a Thread:Do
	local function readout(text: any)
		return Thread:Create "TextLabel" {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
			TextColor3 = TEXT,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = text,
		}
	end

	local function button(text: string, color: Color3, onActivated: () -> ())
		return Thread:Create "TextButton" {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = color,
			TextColor3 = TEXT,
			TextSize = 15,
			AutoButtonColor = true,
			Text = text,
			Activated = function()
				onActivated()
			end,
			corner(),
		}
	end

	-- hover area for Thread:Listener, which needs the raw Instance
	local hoverArea = Thread:Create "TextLabel" {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = SURFACE,
		TextColor3 = TEXT,
		TextSize = 15,
		Text = "Move the mouse in and out of here",
	}
	corner().Parent = hoverArea
	Thread:Listener(hoverArea, { "MouseEnter", "MouseLeave" }, function(eventName)
		if eventName == "MouseEnter" then
			Enters:Add(1)
		else
			Leaves:Add(1)
		end
	end)

	Thread:Create "Frame" {
		Parent = Target,
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(340, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = PANEL,

		corner(),
		Thread:Create "UIPadding" {
			PaddingTop = UDim.new(0, 14),
			PaddingBottom = UDim.new(0, 14),
			PaddingLeft = UDim.new(0, 14),
			PaddingRight = UDim.new(0, 14),
		},
		Thread:Create "UIListLayout" {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		},

		-- 1. event on a created instance
		heading("EVENT ON A CREATED INSTANCE"),
		readout(Thread:Do(function(Grab)
			return `Clicks: {Grab(Clicks)}`
		end)),
		button("Click me", ACCENT, function()
			Clicks:Add(1)
		end),

		-- 2. event returned from a State
		heading("EVENT RETURNED FROM A STATE"),
		readout(Thread:Do(function(Grab)
			return `State clicks: {Grab(StateClicks)}`
		end)),
		Thread:Create "TextButton" {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 34),
			TextColor3 = TEXT,
			TextSize = 15,
			corner(),
			Thread:State(function(Grab)
				local alternate = Grab(Mode)
				return {
					Text = alternate and "Mode B - click me" or "Mode A - click me",
					BackgroundColor3 = alternate and ACCENT_ALT or ACCENT,
					Activated = function()
						StateClicks:Add(1)
					end,
				}
			end),
		},
		button("Switch mode (rebuilds the state)", SURFACE, function()
			Mode:Set(not Mode:Get())
		end),

		-- 3. Thread:Listener
		heading("THREAD:LISTENER"),
		readout(Thread:Do(function(Grab)
			return `Entered: {Grab(Enters)}   Left: {Grab(Leaves)}`
		end)),
		placed(hoverArea),

		-- 4. animation driven by a value
		heading("ANIMATION DRIVEN BY A VALUE"),
		Thread:Create "TextLabel" {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 34),
			TextColor3 = TEXT,
			TextSize = 15,
			Text = "Hover to change color",
			BackgroundColor3 = Thread:Animation(HoverColor, Thread.Info(0.25), { From = SURFACE }),
			MouseEnter = function()
				HoverColor:Set(ACCENT)
			end,
			MouseLeave = function()
				HoverColor:Set(SURFACE)
			end,
			corner(),
		},

		-- 5. Iterate
		heading("ITERATE"),
		readout(Thread:Do(function(Grab)
			return `Rows: {Grab(Rows)}`
		end)),
		button("Add row", ACCENT, function()
			Rows:Add(1)
		end),
		button("Remove row", SURFACE, function()
			if Rows:Get() > 0 then
				Rows:Remove(1)
			end
		end),
		Thread:Create "Frame" {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Thread:Create "UIListLayout" {
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 4),
			},
			Thread:Iterate(Rows, function(Index, _, RowThread, Entity)
				return RowThread:Create "TextLabel" {
					Parent = Entity,
					LayoutOrder = Index,
					Size = UDim2.new(1, 0, 0, 26),
					BackgroundColor3 = SURFACE,
					TextColor3 = TEXT,
					TextSize = 14,
					Text = `Row {Index}`,
				}
			end),
		},
	}

	return function()
		Thread:Destroy()
	end
end
