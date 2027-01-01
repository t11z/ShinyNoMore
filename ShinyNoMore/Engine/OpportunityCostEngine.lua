local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local OpportunityCostEngine = {}
SNO.OpportunityCostEngine = OpportunityCostEngine

local PROF_BRACKETS = {
    { minSkill = 0, maxSkill = 75, ratePerHour = 55 },
    { minSkill = 75, maxSkill = 150, ratePerHour = 40 },
    { minSkill = 150, maxSkill = 225, ratePerHour = 28 },
    { minSkill = 225, maxSkill = 300, ratePerHour = 18 },
}

local MIN_PACE_MULTIPLIER = 0.55
local MAX_PACE_MULTIPLIER = 1.65
local MIN_CALIBRATION_SECONDS = 1800

local function Clamp(value, minVal, maxVal)
    if value < minVal then return minVal end
    if value > maxVal then return maxVal end
    return value
end

function OpportunityCostEngine.TotalXPToMax()
    local total = 0
    for lvl = 1, Constants.MAX_LEVEL - 1 do
        total = total + (Constants.XP_TO_NEXT_LEVEL[lvl] or 0)
    end
    return total
end

function OpportunityCostEngine.CumulativeXP(level, currentXP)
    local lvl = Clamp(math.floor(tonumber(level) or 1), 1, Constants.MAX_LEVEL)
    if lvl >= Constants.MAX_LEVEL then
        return OpportunityCostEngine.TotalXPToMax()
    end
    local total = 0
    for i = 1, lvl - 1 do
        total = total + (Constants.XP_TO_NEXT_LEVEL[i] or 0)
    end
    local levelCap = Constants.XP_TO_NEXT_LEVEL[lvl] or 0
    local xp = Clamp(math.floor(tonumber(currentXP) or 0), 0, levelCap)
    return total + xp
end

function OpportunityCostEngine.BaselineHoursForLevel(level)
    local lvl = Clamp(math.floor(tonumber(level) or 1), 1, Constants.MAX_LEVEL - 1)
    return 0.15 + ((lvl - 1) * 0.068)
end

function OpportunityCostEngine.BaselineCumulativeHours(level, xpFraction)
    local lvl = Clamp(math.floor(tonumber(level) or 1), 1, Constants.MAX_LEVEL)
    local total = 0
    for i = 1, lvl - 1 do
        total = total + OpportunityCostEngine.BaselineHoursForLevel(i)
    end
    if lvl < Constants.MAX_LEVEL then
        local frac = Clamp(tonumber(xpFraction) or 0, 0, 0.9999)
        total = total + frac * OpportunityCostEngine.BaselineHoursForLevel(lvl)
    end
    return total
end

function OpportunityCostEngine.BaselineXpPerHour(level)
    local lvl = Clamp(math.floor(tonumber(level) or 1), 1, Constants.MAX_LEVEL - 1)
    local xpNeeded = Constants.XP_TO_NEXT_LEVEL[lvl] or 1
    local hours = OpportunityCostEngine.BaselineHoursForLevel(lvl)
    if hours <= 0 then
        return xpNeeded
    end
    return xpNeeded / hours
end

function OpportunityCostEngine.LevelToBarRatio(level, xpFraction)
    local lvl = Clamp(tonumber(level) or 1, 1, Constants.MAX_LEVEL)
    if lvl >= Constants.MAX_LEVEL then
        return 1
    end
    local frac = Clamp(tonumber(xpFraction) or 0, 0, 0.9999)
    return Clamp(((lvl - 1) + frac) / (Constants.MAX_LEVEL - 1), 0, 1)
end

local function GetCurrentXpFraction(mainChar)
    local lvl = Clamp(math.floor(tonumber(mainChar and mainChar.level) or 1), 1, Constants.MAX_LEVEL)
    if lvl >= Constants.MAX_LEVEL then
        return 0
    end
    local xp = math.max(0, tonumber(mainChar and mainChar.xp) or 0)
    local xpMax = tonumber(mainChar and mainChar.xpMax)
    if not xpMax or xpMax <= 0 then
        xpMax = Constants.XP_TO_NEXT_LEVEL[lvl] or 1
    end
    return Clamp(xp / xpMax, 0, 0.9999)
end

function OpportunityCostEngine.EstimateMainPace(mainChar)
    if type(mainChar) ~= "table" then
        return { multiplier = 1.0, source = "BASELINE" }
    end

    local samples = mainChar.paceSamples
    if type(samples) == "table"
        and (tonumber(samples.activePlaySeconds) or 0) >= MIN_CALIBRATION_SECONDS
        and (tonumber(samples.earnedXP) or 0) > 0
    then
        local activeHours = samples.activePlaySeconds / 3600
        local actualXpPerHour = samples.earnedXP / activeHours
        local baseXpPerHour = OpportunityCostEngine.BaselineXpPerHour(mainChar.level or 1)
        if baseXpPerHour > 0 then
            return {
                multiplier = Clamp(actualXpPerHour / baseXpPerHour, MIN_PACE_MULTIPLIER, MAX_PACE_MULTIPLIER),
                source = "LIVE_SESSION",
            }
        end
    end

    local totalPlayed = tonumber(mainChar.totalTimePlayed) or 0
    local level = math.floor(tonumber(mainChar.level) or 1)
    if totalPlayed >= MIN_CALIBRATION_SECONDS and level >= 3 then
        local xpFrac = GetCurrentXpFraction(mainChar)
        local baseHours = OpportunityCostEngine.BaselineCumulativeHours(level, xpFrac)
        local actualHours = totalPlayed / 3600
        if actualHours > 0 and baseHours > 0 then
            return {
                multiplier = Clamp(baseHours / actualHours, MIN_PACE_MULTIPLIER, MAX_PACE_MULTIPLIER),
                source = "MAIN_PLAYED",
            }
        end
    end

    return { multiplier = 1.0, source = "BASELINE" }
end

function OpportunityCostEngine.ProjectLevelFromExtraSeconds(mainChar, extraSeconds)
    local currentLevel = Clamp(math.floor(tonumber(mainChar and mainChar.level) or 1), 1, Constants.MAX_LEVEL)
    local currentXpFrac = GetCurrentXpFraction(mainChar)
    local currentBarRatio = OpportunityCostEngine.LevelToBarRatio(currentLevel, currentXpFrac)
    local pace = OpportunityCostEngine.EstimateMainPace(mainChar)
    local remaining = math.max(0, tonumber(extraSeconds) or 0)

    if currentLevel >= Constants.MAX_LEVEL then
        return {
            currentLevel = Constants.MAX_LEVEL,
            currentXpFraction = 0,
            currentBarRatio = 1,
            projectedLevel = Constants.MAX_LEVEL,
            projectedXpFraction = 0,
            projectedBarRatio = 1,
            levelsGained = 0,
            wholeLevelsGained = 0,
            reachedCap60 = true,
            overflowSecondsAt60 = remaining,
            paceMultiplier = pace.multiplier,
            paceSource = pace.source,
        }
    end

    local lvl = currentLevel
    local frac = currentXpFrac
    while remaining > 0 and lvl < Constants.MAX_LEVEL do
        local neededFrac = 1 - frac
        local secondsForLevel = (neededFrac * OpportunityCostEngine.BaselineHoursForLevel(lvl) / pace.multiplier) * 3600
        if secondsForLevel <= 0 then
            lvl = lvl + 1
            frac = 0
        elseif remaining >= secondsForLevel then
            remaining = remaining - secondsForLevel
            lvl = lvl + 1
            frac = 0
        else
            frac = frac + (remaining / secondsForLevel) * neededFrac
            remaining = 0
            break
        end
    end

    local reachedCap60 = (lvl >= Constants.MAX_LEVEL)
    if reachedCap60 then
        lvl = Constants.MAX_LEVEL
        frac = 0
    else
        frac = Clamp(frac, 0, 0.9999)
    end

    local currentTotal = currentLevel + currentXpFrac
    local projectedTotal = lvl + frac

    return {
        currentLevel = currentLevel,
        currentXpFraction = currentXpFrac,
        currentBarRatio = currentBarRatio,
        projectedLevel = lvl,
        projectedXpFraction = frac,
        projectedBarRatio = OpportunityCostEngine.LevelToBarRatio(lvl, frac),
        levelsGained = math.max(0, projectedTotal - currentTotal),
        wholeLevelsGained = math.max(0, lvl - currentLevel),
        reachedCap60 = reachedCap60,
        overflowSecondsAt60 = reachedCap60 and math.floor(remaining) or 0,
        paceMultiplier = pace.multiplier,
        paceSource = pace.source,
    }
end

function OpportunityCostEngine.CountLegacyPoints(skill, isCrafting)
    if not isCrafting then
        return 0
    end
    local s = tonumber(skill) or 0
    local count = 0
    for i = 1, #Constants.LEGACY_POINT_THRESHOLDS do
        if s >= Constants.LEGACY_POINT_THRESHOLDS[i] then
            count = count + 1
        end
    end
    return count
end

function OpportunityCostEngine.ProjectProfessionFromExtraSeconds(profEntry, extraSeconds)
    local maxSkill = Constants.MAX_PROFESSION_SKILL
    local currentSkill = Clamp(math.floor(tonumber(profEntry and profEntry.skill) or 0), 0, maxSkill)
    local isCrafting = (profEntry and profEntry.isCrafting) and true or false
    local isGathering = (profEntry and profEntry.isGathering) and true or false
    local remainingHours = math.max(0, tonumber(extraSeconds) or 0) / 3600

    local skillPos = currentSkill
    if remainingHours > 0 and skillPos < maxSkill then
        for i = 1, #PROF_BRACKETS do
            if remainingHours <= 0 or skillPos >= maxSkill then
                break
            end
            local b = PROF_BRACKETS[i]
            if skillPos < b.maxSkill then
                local startSkill = math.max(skillPos, b.minSkill)
                local room = b.maxSkill - startSkill
                local hoursNeeded = room / b.ratePerHour
                if remainingHours >= hoursNeeded then
                    skillPos = b.maxSkill
                    remainingHours = remainingHours - hoursNeeded
                else
                    skillPos = startSkill + (remainingHours * b.ratePerHour)
                    remainingHours = 0
                end
            end
        end
    end

    local projectedSkill = Clamp(math.floor(skillPos + 0.0001), currentSkill, maxSkill)
    local currentLP = OpportunityCostEngine.CountLegacyPoints(currentSkill, isCrafting)
    local projectedLP = OpportunityCostEngine.CountLegacyPoints(projectedSkill, isCrafting)

    return {
        name = (profEntry and profEntry.name) or "",
        skillLine = profEntry and profEntry.skillLine or nil,
        icon = profEntry and profEntry.icon or nil,
        isCrafting = isCrafting,
        isGathering = isGathering,
        currentSkill = currentSkill,
        projectedSkill = projectedSkill,
        pointsGained = projectedSkill - currentSkill,
        currentBarRatio = currentSkill / maxSkill,
        projectedBarRatio = projectedSkill / maxSkill,
        currentLegacyPoints = currentLP,
        projectedLegacyPoints = projectedLP,
        missedLegacyPoints = math.max(0, projectedLP - currentLP),
    }
end

local function SortGraveyard(a, b)
    local ta = a.totalTimePlayed or 0
    local tb = b.totalTimePlayed or 0
    if ta ~= tb then
        return ta > tb
    end
    return tostring(a.name or a.key) < tostring(b.name or b.key)
end

local function SortByName(a, b)
    return tostring(a.name or a.key) < tostring(b.name or b.key)
end

function OpportunityCostEngine.BuildOpportunityReport(db, options)
    local opts = options or {}
    local includeIdle = true
    if opts.includeIdle ~= nil then
        includeIdle = opts.includeIdle and true or false
    end
    local singleAltKey = opts.singleAltKey

    local characters = (type(db) == "table" and type(db.characters) == "table") and db.characters or {}
    local mainKey = db and db.contract and db.contract.mainKey or nil
    local mainChar = mainKey and characters[mainKey] or nil

    local graveyard = {}
    local bankAlts = {}
    local graduated = {}

    for key, char in pairs(characters) do
        local isViolatedBank = (char.role == Constants.ROLES.BANK_ALT and char.bankAltViolation ~= nil)
        if char.role == Constants.ROLES.ALT or isViolatedBank then
            local played = tonumber(char.totalTimePlayed) or 0
            local levelCost = mainChar and OpportunityCostEngine.ProjectLevelFromExtraSeconds(mainChar, played) or nil
            table.insert(graveyard, {
                key = key,
                name = char.name or key,
                classFile = char.classFile or "UNKNOWN",
                className = char.className or "",
                level = char.level or 1,
                totalTimePlayed = played,
                untrackedPlaySeconds = tonumber(char.untrackedPlaySeconds) or 0,
                lockdownTriggers = tonumber(char.lockdownTriggers) or 0,
                isViolatedBank = isViolatedBank,
                bankAltViolation = char.bankAltViolation,
                lastZone = char.lastZone or "",
                levelCost = levelCost,
            })
        elseif char.role == Constants.ROLES.BANK_ALT then
            table.insert(bankAlts, {
                key = key,
                name = char.name or key,
                classFile = char.classFile or "UNKNOWN",
                level = char.level or 1,
                bankAltState = char.bankAltState or Constants.BANK_STATES.CITY_LOCKED,
                totalTimePlayed = tonumber(char.totalTimePlayed) or 0,
            })
        elseif char.role == Constants.ROLES.GRADUATED then
            table.insert(graduated, {
                key = key,
                name = char.name or key,
                classFile = char.classFile or "UNKNOWN",
                level = char.level or Constants.MAX_LEVEL,
                totalTimePlayed = tonumber(char.totalTimePlayed) or 0,
            })
        end
    end

    table.sort(graveyard, SortGraveyard)
    table.sort(bankAlts, SortByName)
    table.sort(graduated, SortByName)

    local wastedAltSeconds = SNO.Database.GetTotalWastedAltSeconds(db)
    local untrackedSeconds = SNO.Database.GetTotalUntrackedSeconds(db)
    local mainIdleSeconds = (mainChar and tonumber(mainChar.wastedIdleSeconds)) or 0

    local consideredSeconds
    if singleAltKey then
        local singleChar = characters[singleAltKey]
        consideredSeconds = (singleChar and tonumber(singleChar.totalTimePlayed)) or 0
    else
        consideredSeconds = wastedAltSeconds + (includeIdle and mainIdleSeconds or 0)
    end

    local levelProjection = nil
    local professionProjections = {}
    local bestProfessionProjection = nil

    if mainChar then
        levelProjection = OpportunityCostEngine.ProjectLevelFromExtraSeconds(mainChar, consideredSeconds)
        local primaryList = (mainChar.professions and mainChar.professions.primary) or {}
        for i = 1, #primaryList do
            local proj = OpportunityCostEngine.ProjectProfessionFromExtraSeconds(primaryList[i], consideredSeconds)
            table.insert(professionProjections, proj)
            if not bestProfessionProjection then
                bestProfessionProjection = proj
            elseif proj.missedLegacyPoints > bestProfessionProjection.missedLegacyPoints then
                bestProfessionProjection = proj
            elseif proj.missedLegacyPoints == bestProfessionProjection.missedLegacyPoints
                and proj.pointsGained > bestProfessionProjection.pointsGained
            then
                bestProfessionProjection = proj
            end
        end
    end

    return {
        mainKey = mainKey,
        mainChar = mainChar,
        includeIdle = includeIdle,
        singleAltKey = singleAltKey,
        consideredSeconds = consideredSeconds,
        wastedAltSeconds = wastedAltSeconds,
        untrackedSeconds = untrackedSeconds,
        mainIdleSeconds = mainIdleSeconds,
        levelProjection = levelProjection,
        professionProjections = professionProjections,
        bestProfessionProjection = bestProfessionProjection,
        graveyard = graveyard,
        bankAlts = bankAlts,
        graduated = graduated,
    }
end
