--[[
	Faye benchmarks. Run from the Studio command bar:

		require(game.ReplicatedStorage.Test.Benchmark)()

	Each line prints the total time for the run and the time per operation.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Faye = require(ReplicatedStorage.CAM.Faye)
local Defaults = require(ReplicatedStorage.CAM.Faye.Create.Defaults)

local clock = os.clock

local function report(name: string, count: number, elapsed: number)
	print(string.format("  %-46s %8.2f ms   %7.3f us/op", name, elapsed * 1000, elapsed / count * 1e6))
end

local function measure(name: string, count: number, fn: () -> ())
	local start = clock()
	fn()
	report(name, count, clock() - start)
end

-- 1. Instance.new + Defaults vs cloning a template that already has the defaults
local function benchCreate()
	print("Create: Instance.new + Defaults vs Clone")
	local N = 20000
	for _, className in { "Frame", "TextLabel", "TextButton", "ScrollingFrame", "UICorner" } do
		local default = Defaults[className]
		local made = table.create(N)

		measure(className .. " Instance.new", N, function()
			for i = 1, N do
				local object = Instance.new(className)
				if default ~= nil then
					default(object)
				end
				made[i] = object
			end
		end)
		for i = 1, N do
			made[i]:Destroy()
		end

		local template = Instance.new(className)
		if default ~= nil then
			default(template)
		end
		measure(className .. " Clone", N, function()
			for i = 1, N do
				made[i] = template:Clone()
			end
		end)
		for i = 1, N do
			made[i]:Destroy()
		end
		template:Destroy()
	end
end

-- 2. Thread:Remove cost as the thread grows. Linear scaling doubles us/op each row.
local function benchThreadRemove()
	print("Thread:Add then Thread:Remove (oldest first)")
	for _, N in { 1000, 2000, 4000, 8000 } do
		local thread = Faye.new()
		local items = table.create(N)
		for i = 1, N do
			items[i] = function() end
			thread:Add(items[i])
		end
		measure("Remove, thread size " .. N, N, function()
			for i = 1, N do
				thread:Remove(items[i])
			end
		end)
		thread:Destroy()
	end

	print("Destroy wrapped instances one by one (newest first)")
	for _, N in { 1000, 2000, 4000 } do
		local thread = Faye.new()
		local items = table.create(N)
		for i = 1, N do
			items[i] = thread:Create("TextButton")({ Activated = function() end })
		end
		measure("Destroy, thread size " .. N, N, function()
			for i = N, 1, -1 do
				items[i]:Destroy()
			end
		end)
		thread:Destroy()
	end
end

-- 3. Reactive update of a bound property vs writing the property directly
local function benchValueUpdate()
	print("Reactive value update")
	local N = 100000
	local thread = Faye.new()
	local holder = Instance.new("Frame")
	local value = thread:Value(0)
	thread:Create("Frame")({
		Parent = holder,
		BackgroundTransparency = value,
	})
	measure("Value:Set bound to a property", N, function()
		for i = 1, N do
			value:Set(i % 2)
		end
	end)

	local plain = Instance.new("Frame")
	plain.Parent = holder
	measure("Direct property write (baseline)", N, function()
		for i = 1, N do
			plain.BackgroundTransparency = i % 2
		end
	end)
	thread:Destroy()
	holder:Destroy()
end

-- 4. Compile of a typical props table
local function benchCompile()
	print("Create with props")
	local N = 20000
	local thread = Faye.new()
	local holder = Instance.new("Frame")
	local size, color = UDim2.fromOffset(50, 50), Color3.new(1, 0, 0)
	measure("Frame, 4 plain props + Parent", N, function()
		for _ = 1, N do
			thread:Create("Frame")({
				Parent = holder,
				Size = size,
				BackgroundColor3 = color,
				BackgroundTransparency = 0.5,
				Name = "Item",
			})
		end
	end)
	measure("Thread:Destroy of the above", N, function()
		thread:Destroy()
	end)
	holder:Destroy()
end

return function()
	print("---- Faye benchmark ----")
	benchCreate()
	benchThreadRemove()
	benchValueUpdate()
	benchCompile()
	print("---- done ----")
end
