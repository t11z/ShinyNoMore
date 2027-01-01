local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local FocusRpgEngine = {}
SNO.FocusRpgEngine = FocusRpgEngine

FocusRpgEngine.RANKS = {
    { rank = 1, minXP = 0, key = "RANK_1", icon = "Interface\\Icons\\INV_Misc_Coin_01" },
    { rank = 2, minXP = 100, key = "RANK_2", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
    { rank = 3, minXP = 250, key = "RANK_3", icon = "Interface\\Icons\\INV_Scroll_03" },
    { rank = 4, minXP = 500, key = "RANK_4", icon = "Interface\\Icons\\Ability_Warrior_Cleave" },
    { rank = 5, minXP = 900, key = "RANK_5", icon = "Interface\\Icons\\Spell_Shadow_DeathScream" },
    { rank = 6, minXP = 1400, key = "RANK_6", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    { rank = 7, minXP = 2100, key = "RANK_7", icon = "Interface\\Icons\\Ability_Mount_RidingHorse" },
    { rank = 8, minXP = 3000, key = "RANK_8", icon = "Interface\\Icons\\INV_Misc_Gem_01" },
    { rank = 9, minXP = 4200, key = "RANK_9", icon = "Interface\\Icons\\Ability_Warrior_ShieldWall" },
    { rank = 10, minXP = 6000, key = "RANK_10", icon = "Interface\\Icons\\INV_Crown_01" },
}

FocusRpgEngine.BADGES = {
    { id = "FIRST_OATH", icon = "Interface\\Icons\\INV_Scroll_03" },
    { id = "TEMPTATION_RESISTED", icon = "Interface\\Icons\\Ability_Warrior_ShieldWall" },
    { id = "ALT_AUDITOR", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
    { id = "DEATH_ZONE_ENTERED", icon = "Interface\\Icons\\Spell_Fire_Fire" },
    { id = "DEATH_ZONE_SURVIVOR", icon = "Interface\\Icons\\Ability_Warrior_Cleave" },
    { id = "SYNC_MASTER", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    { id = "SADDLE_FOCUS", icon = "Interface\\Icons\\Ability_Mount_RidingHorse" },
    { id = "HALFWAY_XP", icon = "Interface\\Icons\\INV_Misc_Map_01" },
    { id = "LEGACY_CRAFTER", icon = "Interface\\Icons\\INV_Misc_Gem_01" },
    { id = "STREAK_3", icon = "Interface\\Icons\\Spell_Fire_FlameBolt" },
    { id = "STREAK_7", icon = "Interface\\Icons\\Spell_Fire_Immolation" },
    { id = "IRON_60", icon = "Interface\\Icons\\INV_Crown_01" },
}

for i = 1, #FocusRpgEngine.BADGES do
    local b = FocusRpgEngine.BADGES[i]
    b.nameKey = "BADGE_" .. b.id .. "_NAME"
    b.descKey = "BADGE_" .. b.id .. "_DESC"
end

local TEMPTATION_WINDOW_SECONDS = 1800

local function EnsureRpg(db)
    if type(db.rpg) ~= "table" then
        db.rpg = {}
    end
    local rpg = db.rpg
    if type(rpg.focusXP) ~= "number" then rpg.focusXP = 0 end
    if type(rpg.focusRank) ~= "number" then rpg.focusRank = 1 end
    if type(rpg.streakDays) ~= "number" then rpg.streakDays = 0 end
    if type(rpg.temptationsResisted) ~= "number" then rpg.temptationsResisted = 0 end
    if type(rpg.lastLockdownAltAt) ~= "number" then rpg.lastLockdownAltAt = 0 end
    if type(rpg.badges) ~= "table" then rpg.badges = {} end
    if type(rpg.dailySession) ~= "table" then
        rpg.dailySession = { dateKey = nil, goals = {} }
    end
    if type(rpg.dailySession.goals) ~= "table" then
        rpg.dailySession.goals = {}
    end
    return rpg
end

local function DaysFromCivil(y, m, d)
    if m <= 2 then
        y = y - 1
        m = m + 9
    else
        m = m - 3
    end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * m + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe
end

function FocusRpgEngine.ParseDateKeyToDayNumber(dateKey)
    if type(dateKey) ~= "string" then
        return nil
    end
    local y, m, d = dateKey:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then
        return nil
    end
    return DaysFromCivil(tonumber(y), tonumber(m), tonumber(d))
end

function FocusRpgEngine.GetDateKey(now)
    local ts = tonumber(now)
    if type(date) == "function" then
        return ts and date("%Y-%m-%d", ts) or date("%Y-%m-%d")
    elseif type(os) == "table" and type(os.date) == "function" then
        return ts and os.date("%Y-%m-%d", ts) or os.date("%Y-%m-%d")
    end
    return "2026-01-01"
end

function FocusRpgEngine.GetRankInfo(focusXP)
    local xp = math.max(0, math.floor(tonumber(focusXP) or 0))
    local ranks = FocusRpgEngine.RANKS
    local chosen = ranks[1]
    local nextRank = ranks[2]
    for i = 1, #ranks do
        if xp >= ranks[i].minXP then
            chosen = ranks[i]
            nextRank = ranks[i + 1]
        end
    end

    if not nextRank then
        return {
            rank = chosen.rank,
            key = chosen.key,
            icon = chosen.icon,
            focusXP = xp,
            minXP = chosen.minXP,
            nextMinXP = nil,
            progressRatio = 1,
            isMax = true,
        }
    end

    local span = math.max(1, nextRank.minXP - chosen.minXP)
    local ratio = (xp - chosen.minXP) / span
    if ratio < 0 then ratio = 0 end
    if ratio > 1 then ratio = 1 end

    return {
        rank = chosen.rank,
        key = chosen.key,
        icon = chosen.icon,
        focusXP = xp,
        minXP = chosen.minXP,
        nextMinXP = nextRank.minXP,
        progressRatio = ratio,
        isMax = false,
    }
end

function FocusRpgEngine.CountTrackedAlts(db)
    if type(db) ~= "table" or type(db.characters) ~= "table" then
        return 0
    end
    local count = 0
    for _, char in pairs(db.characters) do
        local isViolatedBank = (char.role == Constants.ROLES.BANK_ALT and char.bankAltViolation ~= nil)
        if char.role == Constants.ROLES.ALT or isViolatedBank then
            count = count + 1
        end
    end
    return count
end

function FocusRpgEngine.CountUnlockedBadges(db)
    local rpg = EnsureRpg(db)
    local count = 0
    for i = 1, #FocusRpgEngine.BADGES do
        if rpg.badges[FocusRpgEngine.BADGES[i].id] then
            count = count + 1
        end
    end
    return count
end

function FocusRpgEngine.CountCraftingLegacyPoints(char)
    local list = (char and char.professions and char.professions.primary) or {}
    local total = 0
    for i = 1, #list do
        local p = list[i]
        if p.isCrafting then
            local skill = tonumber(p.skill) or 0
            for j = 1, #Constants.LEGACY_POINT_THRESHOLDS do
                if skill >= Constants.LEGACY_POINT_THRESHOLDS[j] then
                    total = total + 1
                end
            end
        end
    end
    return total
end

function FocusRpgEngine.AwardFocusXP(db, amount, events)
    local rpg = EnsureRpg(db)
    local delta = math.floor(tonumber(amount) or 0)
    if delta <= 0 then
        return nil
    end
    local prevInfo = FocusRpgEngine.GetRankInfo(rpg.focusXP)
    rpg.focusXP = rpg.focusXP + delta
    local newInfo = FocusRpgEngine.GetRankInfo(rpg.focusXP)
    rpg.focusRank = newInfo.rank

    if newInfo.rank > prevInfo.rank and type(events) == "table" then
        table.insert(events, { kind = "RANK_UP", rankInfo = newInfo })
    end
    return newInfo
end

function FocusRpgEngine.UnlockBadge(db, badgeId, now, events)
    local rpg = EnsureRpg(db)
    if rpg.badges[badgeId] then
        return false
    end
    rpg.badges[badgeId] = tonumber(now) or 1
    if type(events) == "table" then
        table.insert(events, { kind = "BADGE", badgeId = badgeId })
    end
    return true
end

function FocusRpgEngine.TouchProductiveDay(db, dateKey, now, events)
    local rpg = EnsureRpg(db)
    local today = dateKey or FocusRpgEngine.GetDateKey(now)
    if rpg.lastProductiveDay == today then
        return rpg.streakDays
    end

    local prevDayNum = FocusRpgEngine.ParseDateKeyToDayNumber(rpg.lastProductiveDay)
    local todayNum = FocusRpgEngine.ParseDateKeyToDayNumber(today)
    if prevDayNum and todayNum and (todayNum - prevDayNum) == 1 then
        rpg.streakDays = rpg.streakDays + 1
    else
        rpg.streakDays = 1
    end
    rpg.lastProductiveDay = today

    if rpg.streakDays >= 3 then
        FocusRpgEngine.UnlockBadge(db, "STREAK_3", now, events)
    end
    if rpg.streakDays >= 7 then
        FocusRpgEngine.UnlockBadge(db, "STREAK_7", now, events)
    end
    return rpg.streakDays
end

function FocusRpgEngine.CheckPassiveBadges(db, char, now, events)
    if FocusRpgEngine.CountTrackedAlts(db) >= 2 then
        FocusRpgEngine.UnlockBadge(db, "ALT_AUDITOR", now, events)
    end
    if type(char) ~= "table" then
        return
    end
    local level = math.floor(tonumber(char.level) or 1)
    if level >= 20 then
        FocusRpgEngine.UnlockBadge(db, "DEATH_ZONE_ENTERED", now, events)
    end
    if level >= 30 then
        FocusRpgEngine.UnlockBadge(db, "DEATH_ZONE_SURVIVOR", now, events)
        if SNO.ProfessionGuard then
            local eval = SNO.ProfessionGuard.EvaluateCharacterProfessions(char, db.settings)
            if eval.isCleanSync then
                FocusRpgEngine.UnlockBadge(db, "SYNC_MASTER", now, events)
            end
        end
    end
    if level >= 40 then
        FocusRpgEngine.UnlockBadge(db, "SADDLE_FOCUS", now, events)
    end
    if level >= 45 then
        FocusRpgEngine.UnlockBadge(db, "HALFWAY_XP", now, events)
    end
    if FocusRpgEngine.CountCraftingLegacyPoints(char) >= 1 then
        FocusRpgEngine.UnlockBadge(db, "LEGACY_CRAFTER", now, events)
    end
end

function FocusRpgEngine.EnsureDailySessionGoals(db, char, dateKey)
    local rpg = EnsureRpg(db)
    local today = dateKey or FocusRpgEngine.GetDateKey()
    if rpg.dailySession.dateKey == today and #rpg.dailySession.goals > 0 then
        return rpg.dailySession.goals
    end

    local goals = {}
    local level = math.floor(tonumber(char and char.level) or 1)
    if level < Constants.MAX_LEVEL then
        local xpTarget = (level < 40) and 100 or 50
        table.insert(goals, {
            id = "xp",
            kind = "XP_PCT",
            target = xpTarget,
            progress = 0,
            rewardXP = 60,
            completed = false,
        })
    end

    if char then
        local eval = SNO.ProfessionGuard
            and SNO.ProfessionGuard.EvaluateCharacterProfessions(char, db.settings)
            or { items = {} }
        local items = eval.items or {}
        if #items > 0 then
            local pick = nil
            for i = 1, #items do
                local it = items[i]
                if it.skill < Constants.MAX_PROFESSION_SKILL then
                    if not pick then
                        pick = it
                    elseif it.lag > pick.lag then
                        pick = it
                    elseif it.lag == pick.lag and it.skill < pick.skill then
                        pick = it
                    end
                end
            end
            if pick then
                local rawTarget = (pick.lag >= 15) and 10 or 5
                local room = Constants.MAX_PROFESSION_SKILL - pick.skill
                local finalTarget = math.max(1, math.min(rawTarget, room))
                table.insert(goals, {
                    id = "prof",
                    kind = "PROF_PTS",
                    skillLine = pick.skillLine,
                    profName = pick.name,
                    target = finalTarget,
                    progress = 0,
                    rewardXP = 60,
                    completed = false,
                })
            end
        elseif level >= 5 then
            table.insert(goals, {
                id = "prof",
                kind = "PROF_PTS",
                skillLine = nil,
                profName = nil,
                target = 1,
                progress = 0,
                rewardXP = 60,
                completed = false,
            })
        end
    end

    table.insert(goals, {
        id = "focus",
        kind = "ACTIVE_SECONDS",
        target = 1800,
        progress = 0,
        rewardXP = 60,
        completed = false,
    })

    rpg.dailySession = {
        dateKey = today,
        goals = goals,
    }
    return goals
end

function FocusRpgEngine.AdvanceDailyGoals(db, char, deltas, dateKey, now, events)
    local goals = FocusRpgEngine.EnsureDailySessionGoals(db, char, dateKey)
    local d = deltas or {}
    for i = 1, #goals do
        local g = goals[i]
        if not g.completed then
            local add = 0
            if g.kind == "XP_PCT" then
                add = math.max(0, tonumber(d.xpPercent) or 0)
            elseif g.kind == "PROF_PTS" then
                if g.skillLine and type(d.profDeltasBySkillLine) == "table" then
                    add = math.max(0, tonumber(d.profDeltasBySkillLine[g.skillLine]) or 0)
                else
                    add = math.max(0, tonumber(d.profPoints) or 0)
                end
            elseif g.kind == "ACTIVE_SECONDS" then
                add = math.max(0, tonumber(d.activeSeconds) or 0)
            end

            if add > 0 then
                g.progress = math.min(g.target, (g.progress or 0) + add)
                if g.progress >= g.target then
                    g.completed = true
                    FocusRpgEngine.AwardFocusXP(db, g.rewardXP or 60, events)
                    if type(events) == "table" then
                        table.insert(events, { kind = "GOAL_COMPLETE", goal = g })
                    end
                end
            end
        end
    end
    return goals
end

function FocusRpgEngine.RecordLockdownTemptation(db, altKey, now)
    local rpg = EnsureRpg(db)
    rpg.lastLockdownAltAt = tonumber(now) or 0
    rpg.lastLockdownAltKey = altKey
    local events = {}
    FocusRpgEngine.CheckPassiveBadges(db, nil, now, events)
    return events
end

function FocusRpgEngine.OnContractSigned(db, char, now, dateKey)
    local events = {}
    EnsureRpg(db)
    FocusRpgEngine.AwardFocusXP(db, 40, events)
    FocusRpgEngine.UnlockBadge(db, "FIRST_OATH", now, events)
    FocusRpgEngine.EnsureDailySessionGoals(db, char, dateKey or FocusRpgEngine.GetDateKey(now))
    FocusRpgEngine.CheckPassiveBadges(db, char, now, events)
    return events
end

function FocusRpgEngine.OnCleanMilestone(db, level, now, events)
    local out = events or {}
    FocusRpgEngine.AwardFocusXP(db, 120, out)
    return out
end

function FocusRpgEngine.OnMainProgress(db, char, payload, now, dateKey)
    local rpg = EnsureRpg(db)
    local p = payload or {}
    local ts = tonumber(now) or 0
    local today = dateKey or FocusRpgEngine.GetDateKey(ts)
    local events = {}

    local levelUps = math.max(0, math.floor(tonumber(p.levelUps) or 0))
    local xpDelta = math.max(0, tonumber(p.xpDelta) or 0)
    local profPts = math.max(0, math.floor(tonumber(p.profPointsDelta) or 0))
    local crossedLP = math.max(0, math.floor(tonumber(p.crossedLegacyPoints) or 0))
    local activeSec = math.max(0, tonumber(p.activeSecondsDelta) or 0)
    local hadRealProgress = (levelUps > 0 or xpDelta > 0 or profPts > 0)

    if hadRealProgress then
        FocusRpgEngine.TouchProductiveDay(db, today, ts, events)

        if rpg.lastLockdownAltAt > 0 and ts >= rpg.lastLockdownAltAt and (ts - rpg.lastLockdownAltAt) <= TEMPTATION_WINDOW_SECONDS then
            rpg.lastLockdownAltAt = 0
            rpg.lastLockdownAltKey = nil
            rpg.temptationsResisted = rpg.temptationsResisted + 1
            FocusRpgEngine.AwardFocusXP(db, 75, events)
            FocusRpgEngine.UnlockBadge(db, "TEMPTATION_RESISTED", ts, events)
            table.insert(events, { kind = "TEMPTATION_RESISTED", count = rpg.temptationsResisted })
        end
    end

    if levelUps > 0 then
        local newLevel = math.floor(tonumber(p.newLevel) or (char and char.level) or 1)
        local award = levelUps * 50
        if newLevel >= 20 and newLevel <= 35 then
            award = award + 30
        end
        FocusRpgEngine.AwardFocusXP(db, award, events)
    end

    if profPts > 0 then
        FocusRpgEngine.AwardFocusXP(db, profPts * 2, events)
    end

    if crossedLP > 0 then
        FocusRpgEngine.AwardFocusXP(db, crossedLP * 100, events)
        table.insert(events, { kind = "LEGACY_POINT", count = crossedLP })
    end

    local xpPercent = tonumber(p.xpPercentDelta)
    if xpPercent == nil then
        if levelUps > 0 then
            xpPercent = levelUps * 100
        elseif xpDelta > 0 and char then
            local xpMax = (char.xpMax and char.xpMax > 0) and char.xpMax or (Constants.XP_TO_NEXT_LEVEL[char.level or 1] or 1)
            xpPercent = (xpDelta / xpMax) * 100
        else
            xpPercent = 0
        end
    end

    FocusRpgEngine.AdvanceDailyGoals(db, char, {
        xpPercent = xpPercent,
        profPoints = profPts,
        profDeltasBySkillLine = p.profDeltasBySkillLine,
        activeSeconds = activeSec,
    }, today, ts, events)

    FocusRpgEngine.CheckPassiveBadges(db, char, ts, events)
    return events
end

function FocusRpgEngine.OnContractCompleted(db, char, now)
    local events = {}
    FocusRpgEngine.AwardFocusXP(db, 1000, events)
    FocusRpgEngine.UnlockBadge(db, "IRON_60", now, events)
    FocusRpgEngine.CheckPassiveBadges(db, char, now, events)
    return events
end
