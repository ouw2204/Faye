local RunService = game:GetService("RunService")
local FayeUtility = require(script.Parent.Parent.Parent.Parent.Misc.FayeUtility)

local Active = setmetatable({},{__mode = "k"}); -- weak
local numbertxt = "number"
local tof = typeof
local function lerpValue(from, to, alpha)
    if tof(from) == numbertxt then
        return from + (to - from) * alpha
    end
    return from:Lerp(to, alpha)
end

-- Each target (the animation's own entity and every worker) keeps the value it
-- started from and how much of the distance is left. The property is always
-- computed from that start, never from what was read back, because Roblox
-- rounds some properties (UDim2 offsets are whole pixels) and small steps
-- would otherwise round away and leave the lerp short of its goal.
local finishedAt = 0.0001
local function step(state, To, decay)
    local entity, property = state.Entity, state.Property
    local current = entity[property]
    if state.Start == nil or state.Goal ~= To or current ~= state.Applied then
        -- first frame, a new goal, or something else moved the property
        if current == To then
            state.Start = nil
            return true
        end
        state.Start = current
        state.Goal = To
        state.Remaining = 1
    end
    if decay >= 1 then
        state.Start = nil
        return true
    end
    local remaining = state.Remaining * decay
    if remaining <= finishedAt then
        entity[property] = To
        state.Start = nil
        return true
    end
    state.Remaining = remaining
    entity[property] = lerpValue(state.Start, To, 1 - remaining)
    state.Applied = entity[property]
    return false
end

local m = {
    Holder = {
        Indexes = {};
        Anims = {};
    };
    Count = 0;
};

function updateFunction(dt: number)
    for _,v in ipairs(m.Holder.Indexes) do

        local Anim = m.Holder.Anims[v]
        if Anim.Last == false then
            m.Remove(v)
            continue
        end
        Anim.Last = false;
        if Anim.Entity ~= nil and Anim.Entity.Parent ~= nil  then
            local decay = (1 - Anim.Factor) ^ (dt * 60)
            local allDone = step(Anim,Anim.To,decay)
            if Anim.Workers then
                for i = Anim.Workers.Count, 1, -1 do
                    local worker = Anim.Workers[i]
                    if worker.Entity == nil or worker.Entity.Parent == nil then
                        table.remove(Anim.Workers, i)
                        Anim.Workers.Count -= 1
                    elseif not step(worker,Anim.To,decay) then
                        allDone = false
                    end
                end
            end
            if allDone then
                if Anim.IsValue then
                    Anim.Delete(true);
                else
                    Anim.Delete();
                end
                continue
            end
        else
           Anim.Delete();
           continue
        end
        Anim.Last = true;
    end
end

function m.Add(id: string, Entity: Instance,Index: string,To: any,Factor: number,IsValue: boolean,Delete,Workers: {{Entity: Instance, Property: string}}?)
    local Anim = m.Holder.Anims[id]
    if Anim then
        Anim.To = To
        return
    end
    
    if Active[Entity] ~= nil and Active[Entity][Index] ~= nil then
        local existingId = Active[Entity][Index]
        if existingId ~= id then
            local existingAnim = m.Holder.Anims[existingId]
            if existingAnim then
                existingAnim.To = To
                existingAnim.Factor = Factor
                existingAnim.Delete = Delete
                existingAnim.IsValue = IsValue
                existingAnim.Workers = Workers
                existingAnim.Last = true
            end
            return
        end
    end
    if Active[Entity] == nil then Active[Entity] = {Count = 0} end
    Active[Entity].Count += 1
    Active[Entity][Index] = id

    table.insert(m.Holder.Indexes,id)
    m.Holder.Anims[id] = {
        Entity = Entity;
        Property = Index;
        Factor = Factor;
        To = To;
        Last = true;
        IsValue = IsValue;
        Workers = Workers;
        Delete = Delete;
    }
    m.Count += 1;
    if m.Count == 1 then
        m.Connection = RunService.PreRender:Connect(updateFunction)
    end
end
function m.Find(id)
    local index = FayeUtility.tf(m.Holder.Indexes,id)
    return index,m.Holder.Anims[id];
end
function m.Remove(id)
    local index = m.Find(id)
    if index ~= nil then
        local Anim = m.Holder.Anims[id]
        if Anim then
            local t = Active[Anim.Entity]
            if t and t[Anim.Property] == id then
                t[Anim.Property] = nil
                t.Count -= 1
                if t.Count <= 0 then
                    Active[Anim.Entity] = nil
                end
            end
        end
        FayeUtility.tr(m.Holder.Indexes,index)
        m.Count -= 1;
        if m.Count == 0 then
            if m.Connection ~= nil then
                m.Connection:Disconnect();
                m.Connection = nil;
            end
        end
        m.Holder.Anims[id] = nil;
    end
end

return m;