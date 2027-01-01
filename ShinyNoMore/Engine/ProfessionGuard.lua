local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local ProfessionGuard = {}
SNO.ProfessionGuard = ProfessionGuard

local PROF_BRACKETS = {
    { minSkill = 0, maxSkill = 75, ratePerHour = 55 },
    { minSkill = 75, maxSkill = 150, ratePerHour = 40 },
    { minSkill = 150, maxSkill = 225, ratePerHour = 28 },
    { minSkill = 225, maxSkill = 300, ratePerHour = 18 },
}

local BRACKET_BOUNDARIES = { 75, 150, 225 }

local STAGE_TAG_KEYS = {
    [20] = "STAGE_TAG_20",
    [25] = "STAGE_TAG_25",
    [30] = "STAGE_TAG_30",
    [35] = "STAGE_TAG_35",
    [40] = "STAGE_TAG_40",
    [45] = "STAGE_TAG_45",
    [50] = "STAGE_TAG_50",
    [55] = "STAGE_TAG_55",
    [60] = "STAGE_TAG_60",
}

local SEVERITY_ORDER = {
    SYNCED = 1,
    WARNING = 2,
    CRITICAL = 3,
}

local function Clamp(v, minVal, maxVal)
    if v < minVal then return minVal end
    if v > maxVal then return maxVal end
    return v
end

function ProfessionGuard.GetExpectedSkillForLevel(level)
    local lvl = math.floor(tonumber(level) or 1)
    if lvl < 5 then
        return 0
    end
    return math.min(Constants.MAX_PROFESSION_SKILL, lvl * 5)
end

function ProfessionGuard.EstimateBacktrackMinutes(currentSkill, expectedSkill)
    local cur = Clamp(math.floor(tonumber(currentSkill) or 0), 0, Constants.MAX_PROFESSION_SKILL)
    local exp = Clamp(math.floor(tonumber(expectedSkill) or 0), 0, Constants.MAX_PROFESSION_SKILL)
    if cur >= exp then
        return 0
    end

    local hours = 0
    local pos = cur
    for i = 1, #PROF_BRACKETS do
        if pos >= exp then
            break
        end
        local b = PROF_BRACKETS[i]
        if pos < b.maxSkill then
            local startPos = math.max(pos, b.minSkill)
            local stopPos = math.min(exp, b.maxSkill)
            if stopPos > startPos then
                hours = hours + ((stopPos - startPos) / b.ratePerHour)
                pos = stopPos
            end
        end
    end

    local minutes = hours * 60
    if (exp - cur) >= 20 then
        for i = 1, #BRACKET_BOUNDARIES do
            local boundary = BRACKET_BOUNDARIES[i]
            if cur < boundary and exp > boundary then
                minutes = minutes + 8
            end
        end
    end

    return math.max(1, math.floor(minutes + 0.5))
end

function ProfessionGuard.GetNextLegacyPointInfo(skill, isCrafting)
    if not isCrafting then
        return nil
    end
    local s = math.floor(tonumber(skill) or 0)
    for i = 1, #Constants.LEGACY_POINT_THRESHOLDS do
        local threshold = Constants.LEGACY_POINT_THRESHOLDS[i]
        if s < threshold then
            return {
                target = threshold,
                remaining = threshold - s,
            }
        end
    end
    return nil
end

function ProfessionGuard.EvaluateProfession(profEntry, charLevel, settings)
    local maxSkillCap = Constants.MAX_PROFESSION_SKILL
    local skill = Clamp(math.floor(tonumber(profEntry and profEntry.skill) or 0), 0, maxSkillCap)
    local maxSkill = math.floor(tonumber(profEntry and profEntry.maxSkill) or 0)
    local expectedSkill = ProfessionGuard.GetExpectedSkillForLevel(charLevel)
    local lag = math.max(0, expectedSkill - skill)
    local ahead = math.max(0, skill - expectedSkill)
    local warnLag = (settings and tonumber(settings.professionLagWarn)) or 20
    local critLag = (settings and tonumber(settings.professionLagCritical)) or 45

    local status = "SYNCED"
    if lag >= critLag then
        status = "CRITICAL"
    elseif lag >= warnLag then
        status = "WARNING"
    end

    local isCrafting = (profEntry and profEntry.isCrafting) and true or false
    local isGathering = (profEntry and profEntry.isGathering) and true or false
    local needsTrainerCap = (maxSkill > 0 and maxSkill < maxSkillCap and skill >= (maxSkill - 5))

    return {
        name = (profEntry and profEntry.name) or "",
        skillLine = profEntry and profEntry.skillLine or nil,
        icon = profEntry and profEntry.icon or nil,
        skill = skill,
        maxSkill = maxSkill,
        isCrafting = isCrafting,
        isGathering = isGathering,
        expectedSkill = expectedSkill,
        lag = lag,
        ahead = ahead,
        status = status,
        barRatio = skill / maxSkillCap,
        expectedRatio = expectedSkill / maxSkillCap,
        backtrackMinutes = ProfessionGuard.EstimateBacktrackMinutes(skill, expectedSkill),
        nextLegacyPoint = ProfessionGuard.GetNextLegacyPointInfo(skill, isCrafting),
        needsTrainerCap = needsTrainerCap,
    }
end

function ProfessionGuard.EvaluateCharacterProfessions(char, settings)
    local level = math.floor(tonumber(char and char.level) or 1)
    local expectedSkill = ProfessionGuard.GetExpectedSkillForLevel(level)
    local primaryList = (char and char.professions and char.professions.primary) or {}
    local items = {}
    local worstStatus = "SYNCED"
    local totalBacktrack = 0
    local maxLag = 0

    for i = 1, #primaryList do
        local eval = ProfessionGuard.EvaluateProfession(primaryList[i], level, settings)
        table.insert(items, eval)
        totalBacktrack = totalBacktrack + eval.backtrackMinutes
        if eval.lag > maxLag then
            maxLag = eval.lag
        end
        if SEVERITY_ORDER[eval.status] > SEVERITY_ORDER[worstStatus] then
            worstStatus = eval.status
        end
    end

    local missingSlots = (level >= 10) and math.max(0, 2 - #primaryList) or 0
    if missingSlots > 0 then
        local slotStatus = "SYNCED"
        if level >= 25 then
            slotStatus = "CRITICAL"
        elseif level >= 15 then
            slotStatus = "WARNING"
        end
        if SEVERITY_ORDER[slotStatus] > SEVERITY_ORDER[worstStatus] then
            worstStatus = slotStatus
        end
    end

    local isCleanSync = (level < 10) or (missingSlots == 0 and maxLag <= 25)

    return {
        expectedSkill = expectedSkill,
        missingSlots = missingSlots,
        items = items,
        worstStatus = worstStatus,
        totalBacktrackMinutes = totalBacktrack,
        isCleanSync = isCleanSync,
    }
end

function ProfessionGuard.GetCurrentStage(char)
    local level = Clamp(math.floor(tonumber(char and char.level) or 1), 1, Constants.MAX_LEVEL)
    if level >= Constants.MAX_LEVEL then
        return {
            stageNumber = 12,
            stageStart = 55,
            stageTarget = 60,
            progress = 1,
            etaSeconds = 0,
            tagKey = "STAGE_TAG_60",
        }
    end

    local xp = math.max(0, tonumber(char and char.xp) or 0)
    local xpMax = tonumber(char and char.xpMax)
    if not xpMax or xpMax <= 0 then
        xpMax = Constants.XP_TO_NEXT_LEVEL[level] or 1
    end
    local xpFrac = Clamp(xp / xpMax, 0, 0.9999)

    local stageTarget = math.min(Constants.MAX_LEVEL, (math.floor(level / 5) + 1) * 5)
    local stageStart = math.max(1, stageTarget - 5)
    local stageNumber = math.floor(stageTarget / 5)
    local span = math.max(1, stageTarget - stageStart)
    local progress = Clamp(((level - stageStart) + xpFrac) / span, 0, 1)

    local etaSeconds = 0
    if SNO.OpportunityCostEngine then
        local pace = SNO.OpportunityCostEngine.EstimateMainPace(char)
        local mult = (pace and pace.multiplier) or 1.0
        local remainingHours = (1 - xpFrac) * SNO.OpportunityCostEngine.BaselineHoursForLevel(level) / mult
        for lvl = level + 1, stageTarget - 1 do
            remainingHours = remainingHours + (SNO.OpportunityCostEngine.BaselineHoursForLevel(lvl) / mult)
        end
        etaSeconds = math.max(0, math.floor(remainingHours * 3600 + 0.5))
    end

    return {
        stageNumber = stageNumber,
        stageStart = stageStart,
        stageTarget = stageTarget,
        progress = progress,
        etaSeconds = etaSeconds,
        tagKey = STAGE_TAG_KEYS[stageTarget] or "STAGE_TAG_DEFAULT",
    }
end

function ProfessionGuard.RecordMilestoneIfReached(char, settings, now)
    if type(char) ~= "table" then
        return nil, nil, nil
    end
    if type(char.milestones) ~= "table" then
        char.milestones = {}
    end

    local eval = ProfessionGuard.EvaluateCharacterProfessions(char, settings)
    local upgradedMilestone = nil
    if eval.isCleanSync then
        for m, data in pairs(char.milestones) do
            if type(data) == "table" and data.cleanProfessionSync == false then
                data.cleanProfessionSync = true
                if not upgradedMilestone or m > upgradedMilestone then
                    upgradedMilestone = m
                end
            end
        end
    end

    local level = math.floor(tonumber(char.level) or 1)
    if level >= 10 and (level % 5 == 0) and level <= Constants.MAX_LEVEL and not char.milestones[level] then
        char.milestones[level] = {
            reachedAt = now or 0,
            cleanProfessionSync = eval.isCleanSync,
        }
        return level, eval.isCleanSync, upgradedMilestone
    end

    return nil, nil, upgradedMilestone
end
