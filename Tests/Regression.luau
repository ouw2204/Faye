--[[
	Faye regression checks. Run from the Studio command bar:

		require(game.ReplicatedStorage.Test.Regression)()

	Prints PASS/FAIL per check and a summary line.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Faye = require(ReplicatedStorage.CAM.Faye)

local passed, failed = 0, 0
local function check(name: string, condition: boolean, detail: any?)
	if condition then
		passed += 1
		print("  PASS  " .. name)
	else
		failed += 1
		warn("  FAIL  " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
	end
end

local function section(name: string, fn: () -> ())
	print(name)
	local ok, err = pcall(fn)
	if not ok then
		failed += 1
		warn("  FAIL  " .. name .. " errored: " .. tostring(err))
	end
end

return function()
	passed, failed = 0, 0
	print("---- Faye regression ----")

	section("Listener", function()
		local thread = Faye.new()
		local bindable = Instance.new("BindableEvent")
		local count, gotName, gotArg = 0, nil, nil
		thread:Listener(bindable, "Event", function(eventName, arg)
			count += 1
			gotName, gotArg = eventName, arg
		end)
		bindable:Fire("hello")
		task.wait()
		check("fires once per event", count == 1, count)
		check("passes event name then arguments", gotName == "Event" and gotArg == "hello")

		thread:Destroy()
		bindable:Fire("again")
		task.wait()
		check("disconnected after Thread:Destroy", count == 1, count)
		bindable:Destroy()
	end)

	section("Listener with several events", function()
		local thread = Faye.new()
		local frame = Instance.new("Frame")
		local counts = {}
		thread:Listener(frame, { "ChildAdded", "ChildRemoved" }, function(eventName)
			counts[eventName] = (counts[eventName] or 0) + 1
		end)
		local child = Instance.new("Frame")
		child.Parent = frame
		task.wait()
		child.Parent = nil
		task.wait()
		check("ChildAdded fired once", counts.ChildAdded == 1, counts.ChildAdded)
		check("ChildRemoved fired once", counts.ChildRemoved == 1, counts.ChildRemoved)
		thread:Destroy()
		frame:Destroy()
		child:Destroy()
	end)

	section("Event on a created instance", function()
		local thread = Faye.new()
		local holder = Instance.new("Frame")
		local count = 0
		local frame = thread:Create("Frame")({
			Parent = holder,
			ChildAdded = function()
				count += 1
			end,
		})
		local child = Instance.new("Frame")
		child.Parent = frame.Instance
		task.wait()
		check("fires once", count == 1, count)
		thread:Destroy()
		holder:Destroy()
	end)

	section("Event returned from a State", function()
		local thread = Faye.new()
		local holder = Instance.new("Frame")
		local toggle = thread:Value(1)
		local count = 0
		local frame = thread:Create("Frame")({
			Parent = holder,
			thread:State(function(grab)
				grab(toggle)
				return {
					ChildAdded = function()
						count += 1
					end,
				}
			end),
		})
		task.wait()
		local child = Instance.new("Frame")
		child.Parent = frame.Instance
		task.wait()
		check("fires once", count == 1, count)

		toggle:Set(2) -- rebuilds the state; the old connection must be gone
		task.wait()
		count = 0
		local second = Instance.new("Frame")
		second.Parent = frame.Instance
		task.wait()
		check("fires once after the state rebuilds", count == 1, count)
		thread:Destroy()
		holder:Destroy()
	end)

	section("OnChanged", function()
		local thread = Faye.new()
		local holder = Instance.new("Frame")
		local count = 0
		local frame = thread:Create("Frame")({
			Parent = holder,
			NameOnChanged = function()
				count += 1
			end,
		})
		frame.Instance.Name = "Renamed"
		task.wait()
		check("fires once per change", count == 1, count)
		thread:Destroy()
		holder:Destroy()
	end)

	section("Value bound to a property", function()
		local thread = Faye.new()
		local holder = Instance.new("Frame")
		local value = thread:Value(0.25)
		local frame = thread:Create("Frame")({
			Parent = holder,
			BackgroundTransparency = value,
		}).Instance
		check("initial value applied", frame.BackgroundTransparency == 0.25)
		value:Set(0.5)
		check("update applied", frame.BackgroundTransparency == 0.5)
		value:Set(Color3.new(1, 0, 0))
		check("wrong type ignored", frame.BackgroundTransparency == 0.5)
		value:Set(0.75)
		check("update applied after a wrong type", frame.BackgroundTransparency == 0.75)
		value:Set(1)
		value:Set(0)
		check("repeated updates applied", frame.BackgroundTransparency == 0)
		thread:Destroy()
		holder:Destroy()
	end)

	section("Value bound to Parent", function()
		local thread = Faye.new()
		local first, second = Instance.new("Frame"), Instance.new("Frame")
		local parent = thread:Value(first)
		local frame = thread:Create("Frame")({ Parent = parent }).Instance
		check("initial parent applied", frame.Parent == first)
		parent:Set(second)
		check("reparented on update", frame.Parent == second)
		thread:Destroy()
		first:Destroy()
		second:Destroy()
	end)

	section("FayeInstance:Add / :Remove", function()
		local thread = Faye.new()
		local wrapper = thread:Create("TextButton")({ Activated = function() end })
		local regular, priority = function() end, function() end
		wrapper:Add(regular)
		wrapper:Add(priority, true)
		wrapper:Remove(regular)
		check("regular item removed", table.find(wrapper.Cache, regular) == nil)
		wrapper:Remove(priority)
		check("priority item removed", table.find(wrapper.Cache.Priority, priority) == nil)
		thread:Destroy()
	end)

	section("Create defaults", function()
		local thread = Faye.new()
		local first = thread:Create("Frame")({ Name = "First" })
		local second = thread:Create("Frame")({ Name = "Second" })
		check("defaults applied", first.Size == UDim2.fromOffset(100, 100) and first.BorderSizePixel == 0 and first.BackgroundColor3 == Color3.new(1, 1, 1))
		check("each create is a separate instance", first ~= second and first.Name == "First" and second.Name == "Second")
		first.Size = UDim2.fromOffset(5, 5)
		local third = thread:Create("Frame")({ Name = "Third" })
		check("changing one does not affect later creates", third.Size == UDim2.fromOffset(100, 100))
		check("created without a parent or children", third.Parent == nil and #third:GetChildren() == 0)
		local label = thread:Create("TextLabel")({ Name = "Label" })
		check("TextLabel default text is empty", label.Text == "")
		check("class without defaults still creates", thread:Create("UICorner")({ Name = "Corner" }).ClassName == "UICorner")
		first:Destroy()
		second:Destroy()
		third:Destroy()
		label:Destroy()
		thread:Destroy()
	end)

	section("Thread:Remove", function()
		local thread = Faye.new()
		local order = {}
		local items = {}
		for i = 1, 5 do
			items[i] = function()
				table.insert(order, i)
			end
			thread:Add(items[i])
		end
		check("removing the newest item returns true", thread:Remove(items[5]) == true)
		check("removing an older item returns true", thread:Remove(items[2]) == true)
		check("removing a missing item does not return true", thread:Remove(function() end) ~= true)
		local connection = thread:Connect(Instance.new("BindableEvent").Event, function() end)
		thread:Remove(connection)
		check("priority item removed", table.find(thread.Priority, connection) == nil)
		connection:Disconnect()
		thread:Destroy()
		check("remaining items cleaned in reverse order", table.concat(order, ",") == "4,3,1", table.concat(order, ","))
	end)

	section("Thread cleanup", function()
		local thread = Faye.new()
		local order = {}
		thread:Add(function()
			table.insert(order, "first")
		end)
		thread:Add(function()
			table.insert(order, "second")
		end)
		local removed = function()
			table.insert(order, "removed")
		end
		thread:Add(removed)
		thread:Remove(removed)
		local child = thread:Extend()
		local instance = Instance.new("Frame")
		child:Add(instance)
		thread:Destroy()
		check("items cleaned in reverse order", order[1] == "second" and order[2] == "first" and #order == 2, table.concat(order, ","))
		check("child thread cleaned", instance.Parent == nil and not pcall(function()
			instance.Parent = workspace
		end))
	end)

	print(string.format("---- %d passed, %d failed ----", passed, failed))
end
