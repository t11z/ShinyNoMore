local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Events = {}
SNO.Events = Events

local handlers = {}
local combatQueue = {}
local eventFrame = nil

local function InCombat()
    if type(InCombatLockdown) == "function" then
        return InCombatLockdown() and true or false
    end
    return false
end

local function EnsureFrame()
    if eventFrame or type(CreateFrame) ~= "function" then
        return eventFrame
    end
    eventFrame = CreateFrame("Frame")
    pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_REGEN_ENABLED")
    eventFrame:SetScript("OnEvent", function(_, eventName, ...)
        if eventName == "PLAYER_REGEN_ENABLED" then
            Events.FlushCombatQueue()
        end
        local list = handlers[eventName]
        if not list then
            return
        end
        for i = 1, #list do
            list[i](eventName, ...)
        end
    end)
    return eventFrame
end

function Events.Register(eventName, handler)
    if type(eventName) ~= "string" or type(handler) ~= "function" then
        return false
    end

    if not handlers[eventName] then
        handlers[eventName] = {}
        local frame = EnsureFrame()
        if frame then
            local ok, err = pcall(frame.RegisterEvent, frame, eventName)
            if not ok then
                handlers[eventName] = nil
                if type(SNO.Print) == "function" then
                    SNO.Print(SNO.Format("EVENT_WARN_UNSUPPORTED", eventName))
                end
                return false, err
            end
        end
    end

    table.insert(handlers[eventName], handler)
    return true
end

function Events.RunOutOfCombat(fn)
    if type(fn) ~= "function" then
        return false
    end
    if not InCombat() then
        fn()
        return true
    end
    table.insert(combatQueue, fn)
    return false
end

function Events.FlushCombatQueue()
    if InCombat() then
        return 0
    end
    local count = #combatQueue
    if count == 0 then
        return 0
    end
    local pending = combatQueue
    combatQueue = {}
    for i = 1, #pending do
        pending[i]()
    end
    return count
end

function Events.ResetForTests()
    handlers = {}
    combatQueue = {}
end
