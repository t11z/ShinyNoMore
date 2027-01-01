local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local CharacterTracker = {}
SNO.CharacterTracker = CharacterTracker

local awaitingSilentTimePlayed = false
local silentRequestToken = 0
local filterInstalled = false
local sessionSyncAnchor = nil

local function BuildPatternFromGlobal(globalStr)
    if type(globalStr) ~= "string" or globalStr == "" then
        return nil
    end
    -- Escape Lua pattern magic characters except %s, then turn %s into .+
    local escaped = globalStr:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    escaped = escaped:gsub("%%%%s", ".+")
    return "^" .. escaped
end

local function TimePlayedSystemFilter(_, _, msg)
    if not awaitingSilentTimePlayed or type(msg) ~= "string" then
        return false
    end
    local totalPat = BuildPatternFromGlobal(_G.TIME_PLAYED_TOTAL)
    local levelPat = BuildPatternFromGlobal(_G.TIME_PLAYED_LEVEL)
    if (totalPat and msg:find(totalPat)) or (levelPat and msg:find(levelPat)) then
        return true
    end
    return false
end

local function ClearSilentFlagLater(delaySeconds)
    local token = silentRequestToken
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(delaySeconds, function()
            if silentRequestToken == token then
                awaitingSilentTimePlayed = false
            end
        end)
    else
        awaitingSilentTimePlayed = false
    end
end

local function EnsureChatFilter()
    if filterInstalled then
        return
    end
    if type(ChatFrame_DisplayTimePlayed) == "function" then
        local origDisplayTimePlayed = ChatFrame_DisplayTimePlayed
        _G.ChatFrame_DisplayTimePlayed = function(...)
            if awaitingSilentTimePlayed then
                return
            end
            return origDisplayTimePlayed(...)
        end
    end
    if type(_G.ChatFrameMixin) == "table" and type(_G.ChatFrameMixin.DisplayTimePlayed) == "function" then
        local origMixinDisplayTimePlayed = _G.ChatFrameMixin.DisplayTimePlayed
        _G.ChatFrameMixin.DisplayTimePlayed = function(...)
            if awaitingSilentTimePlayed then
                return
            end
            return origMixinDisplayTimePlayed(...)
        end
    end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.AddMessageEventFilter) == "function" then
        ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_SYSTEM", TimePlayedSystemFilter)
        filterInstalled = true
    elseif type(ChatFrame_AddMessageEventFilter) == "function" then
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", TimePlayedSystemFilter)
        filterInstalled = true
    elseif type(ChatFrame_DisplayTimePlayed) == "function"
        or (type(_G.ChatFrameMixin) == "table" and type(_G.ChatFrameMixin.DisplayTimePlayed) == "function") then
        filterInstalled = true
    end
end

function CharacterTracker.ApplyTimePlayedUpdate(charRecord, serverTotalPlayed, serverLevelPlayed, now)
    local total = math.max(0, math.floor(tonumber(serverTotalPlayed) or 0))
    local levelPlayed = math.max(0, math.floor(tonumber(serverLevelPlayed) or 0))
    local untrackedDelta = 0

    if charRecord.expectedTotalAtLastLogout ~= nil then
        local diff = total - charRecord.expectedTotalAtLastLogout
        if diff > Constants.TIME_PLAYED_SKEW_GRACE_SECONDS then
            untrackedDelta = diff
            charRecord.untrackedPlaySeconds = (charRecord.untrackedPlaySeconds or 0) + diff
        end
    end

    charRecord.totalTimePlayed = total
    charRecord.levelTimePlayed = levelPlayed
    charRecord.timePlayedAtLastCheck = total
    charRecord.expectedTotalAtLastLogout = total
    charRecord.lastTimePlayedSyncAt = now or 0

    return untrackedDelta
end

function CharacterTracker.RecordTrackedLogout(charRecord, elapsedSinceLastSync, now)
    local elapsed = math.max(0, math.floor(tonumber(elapsedSinceLastSync) or 0))
    if charRecord.timePlayedAtLastCheck ~= nil then
        local expected = charRecord.timePlayedAtLastCheck + elapsed
        charRecord.expectedTotalAtLastLogout = expected
        if expected > (charRecord.totalTimePlayed or 0) then
            charRecord.totalTimePlayed = expected
        end
    end
    if now and now > 0 then
        charRecord.lastSeenAt = now
    end
end

function CharacterTracker.MarkSessionStart(now)
    sessionSyncAnchor = now or (type(time) == "function" and time() or 0)
end

function CharacterTracker.HandleTimePlayedMessage(db, charKey, serverTotalPlayed, serverLevelPlayed, now)
    local ts = now or (type(time) == "function" and time() or 0)
    local char = SNO.Database.EnsureCharacter(db, charKey, nil, ts)
    local untrackedDelta = CharacterTracker.ApplyTimePlayedUpdate(char, serverTotalPlayed, serverLevelPlayed, ts)
    ClearSilentFlagLater(0.25)
    sessionSyncAnchor = ts
    return untrackedDelta, char
end

function CharacterTracker.HandleLogout(db, charKey, now)
    local ts = now or (type(time) == "function" and time() or 0)
    local char = db and db.characters and db.characters[charKey]
    if not char then
        return
    end
    local elapsed = 0
    if sessionSyncAnchor and ts >= sessionSyncAnchor then
        elapsed = ts - sessionSyncAnchor
    end
    CharacterTracker.RecordTrackedLogout(char, elapsed, ts)
end

function CharacterTracker.BuildCurrentCharKey()
    local name = (type(UnitName) == "function" and UnitName("player")) or "Unknown"
    local realm = nil
    if type(GetNormalizedRealmName) == "function" then
        realm = GetNormalizedRealmName()
    end
    if not realm or realm == "" then
        local rawRealm = (type(GetRealmName) == "function" and GetRealmName()) or "Unknown"
        realm = rawRealm:gsub("%s+", "")
    end
    return name .. "-" .. realm, name, realm
end

function CharacterTracker.GetCurrentRuntimeState()
    local level = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    local isResting = (type(IsResting) == "function" and IsResting()) and true or false
    local zone = (type(GetRealZoneText) == "function" and GetRealZoneText()) or ""
    if zone == "" and type(GetZoneText) == "function" then
        zone = GetZoneText() or ""
    end
    return {
        level = level,
        isResting = isResting,
        zone = zone,
        now = (type(time) == "function" and time() or 0),
    }
end

function CharacterTracker.SnapshotCurrentCharacter(db, now)
    local ts = now or (type(time) == "function" and time() or 0)
    local charKey, name, realm = CharacterTracker.BuildCurrentCharKey()
    local className, classFile = "", "UNKNOWN"
    if type(UnitClass) == "function" then
        local cName, cFile = UnitClass("player")
        className = cName or ""
        classFile = cFile or "UNKNOWN"
    end
    local runtime = CharacterTracker.GetCurrentRuntimeState()
    local xp = (type(UnitXP) == "function" and UnitXP("player")) or 0
    local xpMax = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 1
    if xpMax <= 0 then xpMax = 1 end
    local guid = (type(UnitGUID) == "function" and UnitGUID("player")) or nil
    local professions = SNO.ProfessionTracker.CaptureCurrentProfessions()

    local char = SNO.Database.EnsureCharacter(db, charKey, {
        name = name,
        realm = realm,
        guid = guid,
        classFile = classFile,
        className = className,
        level = runtime.level,
        xp = xp,
        xpMax = xpMax,
        lastZone = runtime.zone,
        professions = professions,
    }, ts)

    return charKey, char, runtime
end

function CharacterTracker.RequestSilentTimePlayed()
    if type(RequestTimePlayed) ~= "function" then
        return false
    end
    EnsureChatFilter()
    silentRequestToken = silentRequestToken + 1
    awaitingSilentTimePlayed = true
    ClearSilentFlagLater(Constants.TIME_PLAYED_FILTER_TIMEOUT_SECONDS)
    RequestTimePlayed()
    return true
end
