local T = ...

local function CreateEnv()
    local SNO = T.newNamespace()
    T.loadAddonFile("ShinyNoMore/Core/Constants.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Core/Database.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/BankAltGuard.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/ContractEngine.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/OpportunityCostEngine.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/ProfessionGuard.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/FocusRpgEngine.lua", SNO)
    return SNO
end

T.test("FocusRpgEngine maps all 10 ranks, ratios, rank-up events, and max cap", function()
    local SNO = CreateEnv()
    local RPG = SNO.FocusRpgEngine
    local db = SNO.Database.Initialize(nil)

    T.assertEqual(#RPG.RANKS, 10, "Exactly 10 ranks")
    local r1 = RPG.GetRankInfo(0)
    T.assertEqual(r1.rank, 1, "0 FXP -> Rank 1")
    T.assertEqual(r1.progressRatio, 0, "0 FXP -> ratio 0")

    local events = {}
    local r2 = RPG.AwardFocusXP(db, 100, events)
    T.assertEqual(r2.rank, 2, "100 FXP -> Rank 2")
    T.assertEqual(#events, 1, "Rank-up event emitted")
    T.assertEqual(events[1].kind, "RANK_UP", "Event kind RANK_UP")

    local rMax = RPG.GetRankInfo(9999)
    T.assertEqual(rMax.rank, 10, "9999 FXP -> Rank 10")
    T.assertTrue(rMax.isMax, "Rank 10 marked isMax")
    T.assertEqual(rMax.progressRatio, 1, "Max rank ratio is 1")
end)

T.test("FocusRpgEngine awards Death Zone bonus, prof points, and Legacy Point bonus", function()
    local SNO = CreateEnv()
    local RPG = SNO.FocusRpgEngine
    local db = SNO.Database.Initialize(nil)
    local char = SNO.Database.EnsureCharacter(db, "Main-R", { name = "Main", level = 24, xp = 0, xpMax = 31700 }, 1000)

    -- Normal level-up outside Death Zone (Lv 12): +50 FXP + completes daily XP goal (+60 FXP) = 110
    RPG.OnMainProgress(db, char, { levelUps = 1, newLevel = 12 }, 1000, "2026-12-01")
    T.assertEqual(db.rpg.focusXP, 110, "Normal level-up (+50) + daily XP goal (+60) = 110 FXP")

    -- Death Zone level-up (Lv 24): +50 + 30 = +80 FXP
    RPG.OnMainProgress(db, char, { levelUps = 1, newLevel = 24 }, 1100, "2026-12-01")
    T.assertEqual(db.rpg.focusXP, 190, "Death Zone level-up adds +80 FXP -> 190")

    -- Profession +5 pts (+10 FXP) + 1 Legacy Point bonus (+100 FXP) + completes daily prof goal (+60 FXP)
    local evs = RPG.OnMainProgress(db, char, { profPointsDelta = 5, crossedLegacyPoints = 1 }, 1200, "2026-12-01")
    T.assertEqual(db.rpg.focusXP, 360, "5*2 + 100 + daily prof goal (+60) = +170 FXP added -> 360")
    local sawLP = false
    for i = 1, #evs do
        if evs[i].kind == "LEGACY_POINT" then sawLP = true end
    end
    T.assertTrue(sawLP, "LEGACY_POINT event emitted")
end)

T.test("FocusRpgEngine rewards temptation resisted inside 30m window only once", function()
    local SNO = CreateEnv()
    local RPG = SNO.FocusRpgEngine
    local db = SNO.Database.Initialize(nil)
    local char = SNO.Database.EnsureCharacter(db, "Main-R", { name = "Main", level = 20, xp = 0, xpMax = 23200 }, 1000)

    -- Alt lockdown at t=1000, Main earns XP at t=2000 (within 1800s)
    RPG.RecordLockdownTemptation(db, "Alt-R", 1000)
    local evs = RPG.OnMainProgress(db, char, { xpDelta = 500 }, 2000, "2026-12-01")
    T.assertEqual(db.rpg.temptationsResisted, 1, "Temptation counted")
    T.assertEqual(db.rpg.focusXP, 75, "+75 FXP for resisting temptation")
    T.assertNotNil(db.rpg.badges.TEMPTATION_RESISTED, "TEMPTATION_RESISTED badge unlocked")

    -- Second progress does not double-count
    RPG.OnMainProgress(db, char, { xpDelta = 500 }, 2100, "2026-12-01")
    T.assertEqual(db.rpg.temptationsResisted, 1, "Not double-counted")

    -- Expired temptation (>1800s) does not count
    RPG.RecordLockdownTemptation(db, "Alt-R", 3000)
    RPG.OnMainProgress(db, char, { xpDelta = 500 }, 5000, "2026-12-01")
    T.assertEqual(db.rpg.temptationsResisted, 1, "Expired window ignored")
    T.assertEqual(db.rpg.focusXP, 75, "No FXP awarded for expired window")
end)

T.test("FocusRpgEngine daily streak counts consecutive days, unlocks badges, and resets on gap", function()
    local SNO = CreateEnv()
    local RPG = SNO.FocusRpgEngine
    local db = SNO.Database.Initialize(nil)

    RPG.TouchProductiveDay(db, "2026-12-25", 1, {})
    T.assertEqual(db.rpg.streakDays, 1, "Day 1")
    RPG.TouchProductiveDay(db, "2026-12-25", 2, {})
    T.assertEqual(db.rpg.streakDays, 1, "Same day stays 1")
    RPG.TouchProductiveDay(db, "2026-12-26", 3, {})
    RPG.TouchProductiveDay(db, "2026-12-27", 4, {})
    T.assertEqual(db.rpg.streakDays, 3, "3 consecutive days")
    T.assertNotNil(db.rpg.badges.STREAK_3, "STREAK_3 unlocked")

    RPG.TouchProductiveDay(db, "2026-12-28", 5, {})
    RPG.TouchProductiveDay(db, "2026-12-29", 6, {})
    RPG.TouchProductiveDay(db, "2026-12-30", 7, {})
    RPG.TouchProductiveDay(db, "2026-12-31", 8, {})
    T.assertEqual(db.rpg.streakDays, 7, "7 consecutive days across year boundary works")
    T.assertNotNil(db.rpg.badges.STREAK_7, "STREAK_7 unlocked")

    -- Skip a day -> resets to 1
    RPG.TouchProductiveDay(db, "2027-01-02", 9, {})
    T.assertEqual(db.rpg.streakDays, 1, "Gap resets streak to 1")
end)

T.test("FocusRpgEngine generates daily micro-goals prioritizing lagging profession and awards +60 FXP", function()
    local SNO = CreateEnv()
    local RPG = SNO.FocusRpgEngine
    local db = SNO.Database.Initialize(nil)
    local char = SNO.Database.EnsureCharacter(db, "Main-R", { name = "Main", level = 26, xp = 0, xpMax = 36400 }, 1000)
    char.professions.primary = {
        { name = "Mining", skillLine = 186, skill = 125, maxSkill = 150, isCrafting = false, isGathering = true },
        { name = "Blacksmithing", skillLine = 164, skill = 95, maxSkill = 150, isCrafting = true, isGathering = false },
    }

    local goals = RPG.EnsureDailySessionGoals(db, char, "2026-12-31")
    T.assertEqual(#goals, 3, "3 daily goals generated")
    T.assertEqual(goals[2].skillLine, 164, "Lagging profession Blacksmithing prioritized")
    T.assertEqual(goals[2].target, 10, "Target 10 pts when lag >= 15")

    -- Progress in Mining should NOT complete Blacksmithing goal
    local evs = {}
    RPG.AdvanceDailyGoals(db, char, { profDeltasBySkillLine = { [186] = 10 } }, "2026-12-31", 1100, evs)
    T.assertFalse(goals[2].completed, "Mining progress does not advance Blacksmithing goal")

    -- Progress in Blacksmithing completes goal and awards +60 FXP once
    RPG.AdvanceDailyGoals(db, char, { profDeltasBySkillLine = { [164] = 10 } }, "2026-12-31", 1200, evs)
    T.assertTrue(goals[2].completed, "Blacksmithing goal completed")
    T.assertEqual(db.rpg.focusXP, 60, "+60 FXP awarded")
    RPG.AdvanceDailyGoals(db, char, { profDeltasBySkillLine = { [164] = 10 } }, "2026-12-31", 1300, evs)
    T.assertEqual(db.rpg.focusXP, 60, "Completion reward is idempotent")
end)

T.test("FocusRpgEngine unlocks passive and lifecycle badges correctly", function()
    local SNO = CreateEnv()
    local RPG = SNO.FocusRpgEngine
    local db = SNO.Database.Initialize(nil)
    local char = SNO.Database.EnsureCharacter(db, "Hero-R", { name = "Hero", level = 1 }, 1000)
    SNO.Database.EnsureCharacter(db, "Alt1-R", { name = "Alt1", level = 5 }, 1000)
    SNO.Database.EnsureCharacter(db, "Alt2-R", { name = "Alt2", level = 12 }, 1000)

    RPG.OnContractSigned(db, char, 1000, "2026-12-31")
    T.assertNotNil(db.rpg.badges.FIRST_OATH, "FIRST_OATH unlocked")
    T.assertNotNil(db.rpg.badges.ALT_AUDITOR, "ALT_AUDITOR unlocked with 2 alts")

    char.level = 45
    char.professions.primary = {
        { name = "Mining", skillLine = 186, skill = 225, maxSkill = 300, isCrafting = false, isGathering = true },
        { name = "Blacksmithing", skillLine = 164, skill = 210, maxSkill = 300, isCrafting = true, isGathering = false },
    }
    RPG.CheckPassiveBadges(db, char, 2000, {})
    T.assertNotNil(db.rpg.badges.DEATH_ZONE_ENTERED, "DEATH_ZONE_ENTERED unlocked")
    T.assertNotNil(db.rpg.badges.DEATH_ZONE_SURVIVOR, "DEATH_ZONE_SURVIVOR unlocked")
    T.assertNotNil(db.rpg.badges.SYNC_MASTER, "SYNC_MASTER unlocked")
    T.assertNotNil(db.rpg.badges.SADDLE_FOCUS, "SADDLE_FOCUS unlocked")
    T.assertNotNil(db.rpg.badges.HALFWAY_XP, "HALFWAY_XP unlocked")
    T.assertNotNil(db.rpg.badges.LEGACY_CRAFTER, "LEGACY_CRAFTER unlocked")

    RPG.OnContractCompleted(db, char, 3000)
    T.assertNotNil(db.rpg.badges.IRON_60, "IRON_60 unlocked")
end)
