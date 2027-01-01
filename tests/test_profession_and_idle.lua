local T = ...

local function CreateEnv()
    local SNO = T.newNamespace()
    T.loadAddonFile("ShinyNoMore/Core/Constants.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Core/Database.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/BankAltGuard.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/ContractEngine.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/OpportunityCostEngine.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/ProfessionGuard.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/IdleGuard.lua", SNO)
    return SNO
end

T.test("ProfessionGuard expected skill follows Level * 5 with Lv 1-4 = 0 and cap 300", function()
    local SNO = CreateEnv()
    local PG = SNO.ProfessionGuard
    T.assertEqual(PG.GetExpectedSkillForLevel(1), 0, "Lv 1 expected 0")
    T.assertEqual(PG.GetExpectedSkillForLevel(4), 0, "Lv 4 expected 0")
    T.assertEqual(PG.GetExpectedSkillForLevel(5), 25, "Lv 5 expected 25")
    T.assertEqual(PG.GetExpectedSkillForLevel(20), 100, "Lv 20 expected 100")
    T.assertEqual(PG.GetExpectedSkillForLevel(26), 130, "Lv 26 expected 130")
    T.assertEqual(PG.GetExpectedSkillForLevel(60), 300, "Lv 60 capped at 300")
end)

T.test("ProfessionGuard evaluates SYNCED/WARNING/CRITICAL, trainer cap, Legacy Points, and backtrack mins", function()
    local SNO = CreateEnv()
    local PG = SNO.ProfessionGuard
    local settings = { professionLagWarn = 20, professionLagCritical = 45 }

    local synced = PG.EvaluateProfession(
        { name = "Mining", skillLine = 186, skill = 120, maxSkill = 150, isCrafting = false, isGathering = true },
        26,
        settings
    )
    T.assertEqual(synced.status, "SYNCED", "Lag 10 -> SYNCED")
    T.assertEqual(synced.lag, 10, "Lag is 10")
    T.assertNil(synced.nextLegacyPoint, "Gathering has no Legacy Point info")
    T.assertFalse(synced.needsTrainerCap, "120/150 does not trigger trainer cap yet")
    T.assertTrue(synced.backtrackMinutes > 0, "Lag 10 still has positive backtrack minutes")

    local warn = PG.EvaluateProfession(
        { name = "Blacksmithing", skillLine = 164, skill = 100, maxSkill = 150, isCrafting = true, isGathering = false },
        26,
        settings
    )
    T.assertEqual(warn.status, "WARNING", "Lag 30 -> WARNING")
    T.assertEqual(warn.nextLegacyPoint.target, 150, "Next LP threshold is 150")
    T.assertEqual(warn.nextLegacyPoint.remaining, 50, "50 pts remaining to 150")

    local crit = PG.EvaluateProfession(
        { name = "Alchemy", skillLine = 171, skill = 70, maxSkill = 75, isCrafting = true, isGathering = false },
        26,
        settings
    )
    T.assertEqual(crit.status, "CRITICAL", "Lag 60 -> CRITICAL")
    T.assertTrue(crit.needsTrainerCap, "70/75 triggers trainer cap warning")
    T.assertTrue(crit.backtrackMinutes > warn.backtrackMinutes, "Larger gap + crossed bracket increases backtrack mins")

    T.assertEqual(PG.EstimateBacktrackMinutes(150, 130), 0, "Ahead -> 0 backtrack minutes")
end)

T.test("ProfessionGuard escalates missing slots and upgrades unclean milestones retroactively", function()
    local SNO = CreateEnv()
    local PG = SNO.ProfessionGuard
    local settings = { professionLagWarn = 20, professionLagCritical = 45 }

    local char = {
        level = 25,
        xp = 0,
        xpMax = 34000,
        professions = {
            primary = {
                { name = "Mining", skillLine = 186, skill = 120, maxSkill = 150, isCrafting = false, isGathering = true },
            },
        },
        milestones = {},
    }

    local evalMissing = PG.EvaluateCharacterProfessions(char, settings)
    T.assertEqual(evalMissing.missingSlots, 1, "1 missing primary slot at Lv 25")
    T.assertEqual(evalMissing.worstStatus, "CRITICAL", "Missing slot at Lv 25 escalates to CRITICAL")
    T.assertFalse(evalMissing.isCleanSync, "Unclean when missing slot")

    -- Reaches Lv 25 unclean
    local ms, clean, upgraded = PG.RecordMilestoneIfReached(char, settings, 1000)
    T.assertEqual(ms, 25, "Recorded Lv 25 milestone")
    T.assertFalse(clean, "Lv 25 marked unclean")
    T.assertNil(upgraded, "Nothing upgraded yet")

    -- Learns second profession and catches up
    table.insert(char.professions.primary, {
        name = "Blacksmithing", skillLine = 164, skill = 110, maxSkill = 150, isCrafting = true, isGathering = false,
    })
    ms, clean, upgraded = PG.RecordMilestoneIfReached(char, settings, 2000)
    T.assertNil(ms, "Lv 25 not re-created")
    T.assertEqual(upgraded, 25, "Lv 25 retroactively upgraded to Gold Check")
    T.assertTrue(char.milestones[25].cleanProfessionSync, "Stored milestone now clean")
end)

T.test("ProfessionGuard GetCurrentStage calculates 5-level stages and milestone tags", function()
    local SNO = CreateEnv()
    local PG = SNO.ProfessionGuard

    local s26 = PG.GetCurrentStage({ level = 26, xp = 18200, xpMax = 36400 })
    T.assertEqual(s26.stageStart, 25, "Lv 26 starts at 25")
    T.assertEqual(s26.stageTarget, 30, "Lv 26 targets 30")
    T.assertEqual(s26.stageNumber, 6, "Stage 6")
    T.assertEqual(s26.tagKey, "STAGE_TAG_30", "Death zone breakout tag")
    T.assertTrue(s26.progress > 0.29 and s26.progress < 0.31, "1.5 / 5 = 0.30 progress")
    T.assertTrue(s26.etaSeconds > 3600, "ETA positive in seconds")

    local s60 = PG.GetCurrentStage({ level = 60, xp = 0, xpMax = 1 })
    T.assertEqual(s60.progress, 1, "Lv 60 progress is 1")
    T.assertEqual(s60.etaSeconds, 0, "Lv 60 ETA is 0")
    T.assertEqual(s60.tagKey, "STAGE_TAG_60", "Lv 60 tag")
end)

T.test("IdleGuard pauses on AFK, respects 5m errand grace, nudges at 15m with 10m cooldown", function()
    local SNO = CreateEnv()
    local IG = SNO.IdleGuard
    local db = SNO.Database.Initialize(nil)
    local char = SNO.Database.EnsureCharacter(db, "Main-R", { name = "Main", level = 26, xp = 0, xpMax = 36400 }, 1000)
    char.professions.primary = {
        { name = "Mining", skillLine = 186, skill = 100, maxSkill = 150, isCrafting = false, isGathering = true },
    }

    local state = IG.NewState(char, 1000)

    -- Active questing outside city (60s) -> adds activePlaySeconds, 0 wasted
    local res = IG.Tick(state, db, char, { now = 1060, isResting = false, isAFK = false, inCombat = false, zone = "Hillsbrad" })
    T.assertEqual(res.status, "ACTIVE", "Outside city -> ACTIVE")
    T.assertEqual(char.paceSamples.activePlaySeconds, 60, "Active play tracked")
    T.assertEqual(char.wastedIdleSeconds, 0, "No wasted idle outside city")

    -- Idle in city for 320s in 100s/100s/120s steps -> crosses 300s grace by 20s!
    IG.Tick(state, db, char, { now = 1160, isResting = true, isAFK = false, inCombat = false, zone = "Stormwind" })
    IG.Tick(state, db, char, { now = 1260, isResting = true, isAFK = false, inCombat = false, zone = "Stormwind" })
    IG.Tick(state, db, char, { now = 1380, isResting = true, isAFK = false, inCombat = false, zone = "Stormwind" })
    T.assertEqual(state.idleSecondsInCity, 320, "320s idle accumulated")
    T.assertEqual(char.wastedIdleSeconds, 20, "Only 20s above 300s errand grace counted as wasted")

    -- Go AFK for 120s -> pauses fairly, adds neither active nor wasted time
    res = IG.Tick(state, db, char, { now = 1500, isResting = true, isAFK = true, inCombat = false, zone = "Stormwind" })
    T.assertEqual(res.status, "AFK", "AFK status")
    T.assertEqual(state.idleSecondsInCity, 320, "Idle paused during AFK")
    T.assertEqual(char.wastedIdleSeconds, 20, "Wasted idle paused during AFK")

    -- Advance non-AFK in 120s ticks up to >= 900s (15 min) -> first nudge fires
    local t = 1500
    local nudgedCount = 0
    for i = 1, 5 do
        t = t + 120
        res = IG.Tick(state, db, char, { now = t, isResting = true, isAFK = false, inCombat = false, zone = "Stormwind" })
        if res.shouldNudge then
            nudgedCount = nudgedCount + 1
        end
    end
    T.assertEqual(res.status, "IDLE_DRIFT", "At 920s -> IDLE_DRIFT")
    T.assertEqual(nudgedCount, 1, "First nudge fired exactly once")
    T.assertTrue(res.levelPercentLost > 0, "Level percent lost computed")

    -- Next tick 120s later stays within 600s repeat cooldown -> no second nudge
    t = t + 120
    res = IG.Tick(state, db, char, { now = t, isResting = true, isAFK = false, inCombat = false, zone = "Stormwind" })
    T.assertEqual(res.status, "IDLE_DRIFT", "Still IDLE_DRIFT")
    T.assertFalse(res.shouldNudge, "Suppressed by 10m cooldown")

    -- Advance 5 more ticks (600s elapsed since first nudge) -> repeat nudge fires
    for i = 1, 4 do
        t = t + 120
        res = IG.Tick(state, db, char, { now = t, isResting = true, isAFK = false, inCombat = false, zone = "Stormwind" })
    end
    T.assertTrue(res.shouldNudge, "Second nudge fires after 10m cooldown")
end)

T.test("IdleGuard ObserveProgressDelta tracks XP across level-up and profession skill-ups", function()
    local SNO = CreateEnv()
    local IG = SNO.IdleGuard
    local char = {
        level = 20,
        xp = 20000,
        xpMax = 23200,
        professions = { primary = { { name = "Mining", skill = 90 } } },
        paceSamples = { activePlaySeconds = 0, earnedXP = 0, earnedProfPoints = 0, profActiveSeconds = 0 },
    }
    local state = IG.NewState(char, 1000)
    state.idleSecondsInCity = 500

    -- Level up 20 -> 21 (3200 remaining at Lv 20 + 1500 into Lv 21 = 4700 XP) + Mining 90 -> 93 (+3)
    char.level = 21
    char.xp = 1500
    char.professions.primary[1].skill = 93

    local xpDelta, profDelta = IG.ObserveProgressDelta(state, char, 1200)
    T.assertEqual(xpDelta, 4700, "Exact XP delta across level-up")
    T.assertEqual(profDelta, 3, "Exact profession delta")
    T.assertEqual(char.paceSamples.earnedXP, 4700, "Stored in paceSamples.earnedXP")
    T.assertEqual(char.paceSamples.earnedProfPoints, 3, "Stored in paceSamples.earnedProfPoints")
    T.assertEqual(state.idleSecondsInCity, 0, "Idle drift reset by productive progress")
end)
