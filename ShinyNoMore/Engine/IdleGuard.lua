local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local IdleGuard = {}
SNO.IdleGuard = IdleGuard

local MAX_TICK_DT_SECONDS = 120
local ERRAND_GRACE_SECONDS = 300
local NUDGE_REPEAT_COOLDOWN_SECONDS = 600

local function SumPrimarySkills(char)
    local sum = 0
    local list = (char and char.professions and char.professions.primary) or {}
    for i = 1, #list do
        sum = sum + (tonumber(list[i].skill) or 0)
    end
    return sum
end

local function EnsurePaceSamples(char)
    if type(char.paceSamples) ~= "table" then
        char.paceSamples = {
            activePlaySeconds = 0,
            earnedXP = 0,
            earnedProfPoints = 0,
            profActiveSeconds = 0,
        }
    end
    return char.paceSamples
end

function IdleGuard.NewState(char, now)
    local ts = tonumber(now) or 0
    return {
        lastTickAt = ts,
        lastProductiveAt = ts,
        idleSecondsInCity = 0,
        lastNudgeAt = 0,
        lastObservedLevel = (char and tonumber(char.level)) or 1,
        lastObservedXP = (char and tonumber(char.xp)) or 0,
        lastProfSum = SumPrimarySkills(char),
    }
end

function IdleGuard.RecordProductiveActivity(state, char, kind, amount, now)
    if type(state) == "table" then
        state.idleSecondsInCity = 0
        state.lastProductiveAt = tonumber(now) or state.lastProductiveAt or 0
    end
    if type(char) ~= "table" then
        return
    end
    local samples = EnsurePaceSamples(char)
    local amt = tonumber(amount) or 0
    if kind == "XP" and amt > 0 then
        samples.earnedXP = (samples.earnedXP or 0) + amt
    elseif kind == "PROFESSION" and amt > 0 then
        samples.earnedProfPoints = (samples.earnedProfPoints or 0) + amt
    end
end

function IdleGuard.ObserveProgressDelta(state, char, now)
    if type(state) ~= "table" or type(char) ~= "table" then
        return 0, 0
    end

    local curLevel = math.floor(tonumber(char.level) or 1)
    local curXP = math.max(0, math.floor(tonumber(char.xp) or 0))
    local prevLevel = math.floor(tonumber(state.lastObservedLevel) or curLevel)
    local prevXP = math.max(0, math.floor(tonumber(state.lastObservedXP) or curXP))

    local xpDelta = 0
    if curLevel > prevLevel then
        local needed = Constants.XP_TO_NEXT_LEVEL[prevLevel] or 0
        xpDelta = math.max(0, needed - prevXP)
        for lvl = prevLevel + 1, curLevel - 1 do
            xpDelta = xpDelta + (Constants.XP_TO_NEXT_LEVEL[lvl] or 0)
        end
        xpDelta = xpDelta + curXP
    elseif curLevel == prevLevel and curXP > prevXP then
        xpDelta = curXP - prevXP
    end

    local curProfSum = SumPrimarySkills(char)
    local prevProfSum = tonumber(state.lastProfSum) or curProfSum
    local profDelta = 0
    if curProfSum > prevProfSum then
        profDelta = curProfSum - prevProfSum
    end

    state.lastObservedLevel = curLevel
    state.lastObservedXP = curXP
    state.lastProfSum = curProfSum

    if xpDelta > 0 then
        IdleGuard.RecordProductiveActivity(state, char, "XP", xpDelta, now)
    end
    if profDelta > 0 then
        IdleGuard.RecordProductiveActivity(state, char, "PROFESSION", profDelta, now)
    end

    return xpDelta, profDelta
end

function IdleGuard.Tick(state, db, char, runtimeState)
    if type(state) ~= "table" or type(char) ~= "table" then
        return { status = "ACTIVE", shouldNudge = false, idleSeconds = 0 }
    end

    local rt = runtimeState or {}
    local now = tonumber(rt.now) or state.lastTickAt or 0
    local dt = now - (state.lastTickAt or now)
    if dt < 0 then dt = 0 end
    if dt > MAX_TICK_DT_SECONDS then dt = MAX_TICK_DT_SECONDS end
    state.lastTickAt = now

    if rt.isAFK then
        return {
            status = "AFK",
            shouldNudge = false,
            idleSeconds = state.idleSecondsInCity,
            zone = rt.zone or "",
        }
    end

    local samples = EnsurePaceSamples(char)
    if rt.inCombat or not rt.isResting then
        state.idleSecondsInCity = 0
        samples.activePlaySeconds = (samples.activePlaySeconds or 0) + dt
        return {
            status = "ACTIVE",
            shouldNudge = false,
            idleSeconds = 0,
            zone = rt.zone or "",
        }
    end

    -- Resting zone, non-AFK, out of combat
    local prevIdle = state.idleSecondsInCity or 0
    local newIdle = prevIdle + dt
    state.idleSecondsInCity = newIdle

    if newIdle > ERRAND_GRACE_SECONDS then
        local wastedAdd = (prevIdle >= ERRAND_GRACE_SECONDS) and dt or (newIdle - ERRAND_GRACE_SECONDS)
        char.wastedIdleSeconds = (char.wastedIdleSeconds or 0) + wastedAdd
    end

    local nudgeMinutes = (db and db.settings and tonumber(db.settings.idleNudgeMinutes)) or 15
    local nudgeThreshold = math.max(60, nudgeMinutes * 60)
    if newIdle >= nudgeThreshold then
        local shouldNudge = (state.lastNudgeAt == 0)
            or ((now - state.lastNudgeAt) >= NUDGE_REPEAT_COOLDOWN_SECONDS)
        if shouldNudge then
            state.lastNudgeAt = now
        end

        local levelPercentLost = 0
        local profPointsLost = math.floor((newIdle / 3600) * 35)
        if SNO.OpportunityCostEngine then
            local lp = SNO.OpportunityCostEngine.ProjectLevelFromExtraSeconds(char, newIdle)
            levelPercentLost = math.max(0, lp.levelsGained * 100)
            local primaryList = (char.professions and char.professions.primary) or {}
            local bestPts = 0
            for i = 1, #primaryList do
                local pp = SNO.OpportunityCostEngine.ProjectProfessionFromExtraSeconds(primaryList[i], newIdle)
                if pp.pointsGained > bestPts then
                    bestPts = pp.pointsGained
                end
            end
            if #primaryList > 0 then
                profPointsLost = bestPts
            end
        end

        return {
            status = "IDLE_DRIFT",
            shouldNudge = shouldNudge,
            idleSeconds = newIdle,
            levelPercentLost = levelPercentLost,
            profPointsLost = profPointsLost,
            zone = rt.zone or "",
        }
    end

    return {
        status = "RESTING_OK",
        shouldNudge = false,
        idleSeconds = newIdle,
        zone = rt.zone or "",
    }
end
