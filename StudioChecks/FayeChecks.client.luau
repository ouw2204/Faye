--[[
	Checks that need a running client: lerps (they need frames) and handlers
	that destroy things while a signal is firing.

	Synced to StarterGui by default.project.json. Press Play and read the
	Output window: one PASS/FAIL line per check, then a summary line.
	If Studio stops responding after the "Signals" line, a signal is looping
	forever.
]]
local Players = game:GetService("Players")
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

-- Waits until the property holds the goal, or the timeout passes.
local function settle(instance: Instance, property: string, goal: any, timeout: number?)
	local deadline = os.clock() + (timeout or 3)
	while (instance :: any)[property] ~= goal and os.clock() < deadline do
		task.wait()
	end
	return (instance :: any)[property]
end

local gui = Instance.new("ScreenGui")
gui.Name = "FayeChecks"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function box(thread, row: number, props: { [string]: any })
	props.Parent = gui
	props.Size = props.Size or UDim2.fromOffset(40, 40)
	props.Position = props.Position or UDim2.fromOffset(0, row * 50)
	return thread:Create("Frame")(props).Instance
end

print("---- Faye client checks ----")

section("Lerp to a pixel offset", function()
	local thread = Faye.new()
	local goal = UDim2.fromOffset(100, 50)
	local from = UDim2.fromOffset(0, 50)
	local frame = box(thread, 1, { Position = thread:Lerp(goal, 0.15, from) })
	check("starts on the From value", frame.Position == from, frame.Position)
	task.wait()
	check("moves gradually, not in one frame", frame.Position ~= goal, frame.Position)
	local final = settle(frame, "Position", goal)
	check("ends exactly on the goal", final == goal, final)
	thread:Destroy()
end)

section("Lerp with a slow factor", function()
	local thread = Faye.new()
	local goal = UDim2.fromOffset(100, 100)
	local frame = box(thread, 2, { Position = thread:Lerp(goal, 0.03, UDim2.fromOffset(0, 100)) })
	local final = settle(frame, "Position", goal, 8)
	check("ends exactly on the goal", final == goal, final)
	thread:Destroy()
end)

section("Lerp following a Value", function()
	local thread = Faye.new()
	local goal = thread:Value(UDim2.fromOffset(0, 150))
	local frame = box(thread, 3, { Position = thread:Lerp(goal, 0.15) })
	check("starts on the value", frame.Position == UDim2.fromOffset(0, 150), frame.Position)

	local first = UDim2.fromOffset(300, 150)
	goal:Set(first)
	local final = settle(frame, "Position", first)
	check("reaches the first goal", final == first, final)

	-- change the goal while it is still moving
	local second = UDim2.fromOffset(37, 150)
	goal:Set(UDim2.fromOffset(600, 150))
	task.wait(0.1)
	local midway = frame.Position.X.Offset
	goal:Set(second)
	final = settle(frame, "Position", second)
	check("was moving when the goal changed", midway > 300 and midway < 600, midway)
	check("reaches a goal set mid-flight", final == second, final)

	-- the lerp must still work after it has finished once
	goal:Set(first)
	final = settle(frame, "Position", first)
	check("replays after finishing", final == first, final)
	thread:Destroy()
end)

section("Lerp shared by two frames", function()
	local thread = Faye.new()
	local goal = UDim2.fromOffset(200, 200)
	local shared = thread:Lerp(goal, 0.15)
	local main = box(thread, 4, { Position = shared })
	local worker = thread:Create("Frame")({
		Parent = gui,
		Size = UDim2.fromOffset(40, 40),
		Position = shared,
	}).Instance
	worker.Position = UDim2.fromOffset(500, 200)
	local mainFinal = settle(main, "Position", goal)
	local workerFinal = settle(worker, "Position", goal)
	check("main frame ends on the goal", mainFinal == goal, mainFinal)
	check("worker frame ends on the goal", workerFinal == goal, workerFinal)
	thread:Destroy()
end)

section("Lerp on scale and on a number", function()
	local thread = Faye.new()
	local goal = UDim2.fromScale(0.5, 0.5)
	local frame = box(thread, 5, {
		Position = thread:Lerp(goal, 0.15, UDim2.fromScale(0, 0.5)),
		BackgroundTransparency = thread:Lerp(0.5, 0.15, 0),
	})
	local final = settle(frame, "Position", goal)
	check("scale ends exactly on the goal", final == goal, final)
	task.wait(0.2)
	check("number ends on the goal", math.abs(frame.BackgroundTransparency - 0.5) < 1e-6, frame.BackgroundTransparency)
	thread:Destroy()
end)

section("Lerp:Skip and Lerp:Stop", function()
	local thread = Faye.new()
	local goal = UDim2.fromOffset(400, 300)
	local skipped = thread:Lerp(goal, 0.05, UDim2.fromOffset(0, 300))
	local frame = box(thread, 6, { Position = skipped })
	task.wait(0.1)
	skipped:Skip()
	check("Skip jumps to the goal", frame.Position == goal, frame.Position)

	local stopped = thread:Lerp(UDim2.fromOffset(400, 350), 0.05, UDim2.fromOffset(0, 350))
	local second = box(thread, 7, { Position = stopped })
	task.wait(0.1)
	stopped:Stop()
	local at = second.Position
	task.wait(0.2)
	check("Stop holds the current position", second.Position == at and at ~= UDim2.fromOffset(400, 350), at)
	thread:Destroy()
end)

print("Signals (Studio freezing here means a signal is looping forever)")
task.wait(0.1) -- let the line above reach the Output window first

section("Handler destroys its thread while the value fires", function()
	local thread = Faye.new()
	local health = thread:Value(100)
	local log = {}
	health.Changed:Connect(function()
		table.insert(log, "A")
	end)
	health.Changed:Connect(function()
		table.insert(log, "B")
	end)
	health.Changed:Connect(function(new)
		table.insert(log, "C")
		if new <= 0 then
			thread:Destroy()
		end
	end)
	health:Set(0)
	check("Set returns", true)
	check("handlers removed by the destroy do not run", table.concat(log) == "C", table.concat(log))
end)

section("Handler closes a menu bound to the same value", function()
	local owner = Faye.new()
	local menu = owner:Extend()
	local health = owner:Value(100)
	local seen = 0
	-- three listeners owned by the menu, connected before the closing handler
	for _ = 1, 3 do
		menu:Connect(health.Changed, function()
			seen += 1
		end)
	end
	local frame = menu:Create("Frame")({
		Parent = gui,
		Size = UDim2.fromOffset(40, 40),
		BackgroundTransparency = health,
	}).Instance
	owner:Connect(health.Changed, function(new)
		if new >= 1 then
			menu:Destroy()
		end
	end)
	health:Set(1)
	check("Set returns", true)
	check("menu was destroyed", frame.Parent == nil)
	check("the menu's listeners did not run after it closed", seen == 0, seen)
	health:Set(0.5)
	check("value still works afterwards", health:Get() == 0.5 and seen == 0, seen)
	owner:Destroy()
end)

section("Handler disconnects another listener", function()
	local thread = Faye.new()
	local value = thread:Value(0)
	local log = {}
	local first = value.Changed:Connect(function()
		table.insert(log, "first")
	end)
	value.Changed:Connect(function()
		table.insert(log, "second")
		first:Disconnect()
	end)
	value:Set(1)
	check("each handler runs at most once", table.concat(log, ",") == "second", table.concat(log, ","))
	thread:Destroy()
end)

gui:Destroy()
print(string.format("---- client checks: %d passed, %d failed ----", passed, failed))

print("Running the regression script on the client")
local ok, err = pcall(function()
	require(ReplicatedStorage.Test.Regression)()
end)
if not ok then
	warn("Regression script errored: " .. tostring(err))
end
