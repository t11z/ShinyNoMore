local T = ...

local function CreateEnv()
    local SNO = T.newNamespace()
    T.loadAddonFile("ShinyNoMore/Core/Constants.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Core/Database.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/BankAltGuard.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/ContractEngine.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/OpportunityCostEngine.lua", SNO)
    return SNO
end

T.test("OpportunityCostEngine baseline curve scales monotonically and totals ~125h", function()
    local SNO = CreateEnv()
    local E = SNO.OpportunityCostEngine
    T.assertEqual(E.TotalXPToMax(), 4084700, "TotalXPToMax exact Classic/Forever sum")
    T.assertEqual(E.CumulativeXP(1, 0), 0, "Lv 1 0 XP -> 0 cumulative")
    T.assertEqual(E.CumulativeXP(2, 100), 500, "Lv 2 + 100 XP -> 500 cumulative")
    T.assertEqual(E.CumulativeXP(60, 99999), 4084700, "Lv 60 capped at TotalXPToMax")

    local prev = 0
    for lvl = 1, 59 do
        local h = E.BaselineHoursForLevel(lvl)
        T.assertTrue(h > prev, "Baseline hours increase at level " .. lvl)
        prev = h
    end
    local totalHours = E.BaselineCumulativeHours(60, 0)
    T.assertTrue(totalHours >= 115 and totalHours <= 135, "Total 1->60 baseline hours realistic: " .. totalHours)
end)

T.test("EstimateMainPace follows LIVE_SESSION -> MAIN_PLAYED -> BASELINE priority and clamps", function()
    local SNO = CreateEnv()
    local E = SNO.OpportunityCostEngine

    -- Fallback baseline with no played time
    local pBase = E.EstimateMainPace({ level = 10, totalTimePlayed = 600 })
    T.assertEqual(pBase.source, "BASELINE", "Short played -> BASELINE")
    T.assertEqual(pBase.multiplier, 1.0, "Baseline multiplier is 1.0")

    -- MAIN_PLAYED calibration clamped at max 1.65 (super fast)
    local pFast = E.EstimateMainPace({ level = 30, xp = 0, xpMax = 47400, totalTimePlayed = 3600 })
    T.assertEqual(pFast.source, "MAIN_PLAYED", "Uses MAIN_PLAYED")
    T.assertEqual(pFast.multiplier, 1.65, "Clamped at 1.65")

    -- MAIN_PLAYED calibration clamped at min 0.55 (very slow)
    local pSlow = E.EstimateMainPace({ level = 5, xp = 0, xpMax = 2800, totalTimePlayed = 360000 })
    T.assertEqual(pSlow.source, "MAIN_PLAYED", "Uses MAIN_PLAYED slow")
    T.assertEqual(pSlow.multiplier, 0.55, "Clamped at 0.55")

    -- LIVE_SESSION overrides MAIN_PLAYED when >= 30m active samples exist
    local baseXpH = E.BaselineXpPerHour(25)
    local pLive = E.EstimateMainPace({
        level = 25,
        xp = 0,
        xpMax = 34000,
        totalTimePlayed = 360000,
        paceSamples = { activePlaySeconds = 3600, earnedXP = baseXpH * 1.2 },
    })
    T.assertEqual(pLive.source, "LIVE_SESSION", "LIVE_SESSION overrides MAIN_PLAYED")
    T.assertTrue(pLive.multiplier > 1.15 and pLive.multiplier < 1.25, "Multiplier near 1.2: " .. pLive.multiplier)
end)

T.test("ProjectLevelFromExtraSeconds handles zero, large gain, and Lv 60 overflow", function()
    local SNO = CreateEnv()
    local E = SNO.OpportunityCostEngine

    local main = { level = 26, xp = 0, xpMax = 36400, totalTimePlayed = 0 }
    local zeroProj = E.ProjectLevelFromExtraSeconds(main, 0)
    T.assertEqual(zeroProj.projectedLevel, 26, "Zero extra time -> same level")
    T.assertEqual(zeroProj.levelsGained, 0, "Zero levels gained")

    -- 38 hours at baseline from Lv 26 lands in the early 40s (~Lv 41-44)
    local bigProj = E.ProjectLevelFromExtraSeconds(main, 38 * 3600)
    T.assertTrue(bigProj.projectedLevel >= 40 and bigProj.projectedLevel <= 45,
        "Lv 26 + 38h projected realistically: " .. bigProj.projectedLevel)
    T.assertFalse(bigProj.reachedCap60, "Not capped at 60")
    T.assertTrue(bigProj.projectedBarRatio > bigProj.currentBarRatio, "Ghost bar exceeds real bar")

    -- Huge overflow caps at Lv 60 with spare seconds
    local capProj = E.ProjectLevelFromExtraSeconds({ level = 58, xp = 0, xpMax = 202300 }, 20 * 3600)
    T.assertTrue(capProj.reachedCap60, "Reaches cap 60")
    T.assertEqual(capProj.projectedLevel, 60, "Capped at level 60")
    T.assertEqual(capProj.projectedBarRatio, 1, "Ratio is 1 at cap 60")
    T.assertTrue(capProj.overflowSecondsAt60 > 36000, "Substantial overflow seconds recorded")
end)

T.test("ProjectProfessionFromExtraSeconds walks all 4 brackets and counts Legacy Points for crafting only", function()
    local SNO = CreateEnv()
    local E = SNO.OpportunityCostEngine

    -- Crafting profession starting at 95:
    -- 95->150 (1.375h), 150->225 (2.679h), 225->300 (4.167h), total 8.22h
    local craft = { skillLine = 164, name = "Blacksmithing", skill = 95, maxSkill = 150, isCrafting = true, isGathering = false }
    local cProj6 = SNO.OpportunityCostEngine.ProjectProfessionFromExtraSeconds(craft, 6 * 3600)
    T.assertEqual(cProj6.currentLegacyPoints, 0, "95 skill -> 0 LP")
    T.assertTrue(cProj6.projectedSkill >= 255 and cProj6.projectedSkill <= 265,
        "Blacksmithing 6h lands near 260: " .. cProj6.projectedSkill)
    T.assertEqual(cProj6.missedLegacyPoints, 2, "6h crosses 150 and 225 -> 2 missed LP")

    local cProj10 = SNO.OpportunityCostEngine.ProjectProfessionFromExtraSeconds(craft, 10 * 3600)
    T.assertEqual(cProj10.projectedSkill, 300, "10h caps Blacksmithing at 300")
    T.assertEqual(cProj10.missedLegacyPoints, 3, "10h crosses 150, 225, and 300 -> 3 missed LP")

    -- Gathering profession awards 0 Legacy Points even past 300
    local gather = { skillLine = 186, name = "Mining", skill = 100, maxSkill = 150, isCrafting = false, isGathering = true }
    local gProj = E.ProjectProfessionFromExtraSeconds(gather, 20 * 3600)
    T.assertEqual(gProj.projectedSkill, 300, "Mining caps at 300")
    T.assertEqual(gProj.missedLegacyPoints, 0, "Gathering yields 0 Legacy Points")
    T.assertEqual(gProj.projectedLegacyPoints, 0, "Gathering total LP is 0")
end)

T.test("BuildOpportunityReport sorts graveyard, toggles idle, separates bank/graduated, picks best prof", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    local main = SNO.Database.EnsureCharacter(db, "Hartwin-R", { name = "Hartwin", level = 23, xp = 1000, xpMax = 29400 }, 100)
    main.wastedIdleSeconds = 3600
    main.professions = {
        primary = {
            { skillLine = 186, name = "Mining", skill = 100, maxSkill = 150, isCrafting = false, isGathering = true },
            { skillLine = 164, name = "Blacksmithing", skill = 95, maxSkill = 150, isCrafting = true, isGathering = false },
        },
        secondary = {},
    }
    SNO.ContractEngine.SignContract(db, "Hartwin-R", {}, 100)

    local altSmall = SNO.Database.EnsureCharacter(db, "Wells-R", { name = "Wells", level = 1 }, 100)
    altSmall.totalTimePlayed = 1440
    altSmall.untrackedPlaySeconds = 300

    local altBig = SNO.Database.EnsureCharacter(db, "Talyra-R", { name = "Talyra", level = 11 }, 100)
    altBig.totalTimePlayed = 20880 -- 5h 48m

    local bankOk = SNO.Database.EnsureCharacter(db, "Vault-R", { name = "Vault", level = 1 }, 100)
    bankOk.role = C.ROLES.BANK_ALT
    bankOk.bankAltState = C.BANK_STATES.CITY_LOCKED
    bankOk.totalTimePlayed = 5000

    local bankBad = SNO.Database.EnsureCharacter(db, "Sneak-R", { name = "Sneak", level = 12 }, 100)
    bankBad.role = C.ROLES.BANK_ALT
    bankBad.bankAltViolation = "LEVEL_EXCEEDED"
    bankBad.totalTimePlayed = 7200

    local grad = SNO.Database.EnsureCharacter(db, "Champ-R", { name = "Champ", level = 60 }, 100)
    grad.role = C.ROLES.GRADUATED
    grad.totalTimePlayed = 400000

    local reportWithIdle = SNO.OpportunityCostEngine.BuildOpportunityReport(db, { includeIdle = true })
    T.assertEqual(#reportWithIdle.graveyard, 3, "Graveyard has 2 alts + 1 violated bank-alt")
    T.assertEqual(reportWithIdle.graveyard[1].name, "Talyra", "Sorted descending by playtime")
    T.assertEqual(reportWithIdle.graveyard[2].name, "Sneak", "Violated bank-alt in graveyard")
    T.assertTrue(reportWithIdle.graveyard[2].isViolatedBank, "Flagged as violated bank-alt")
    T.assertEqual(reportWithIdle.graveyard[3].name, "Wells", "Smallest alt last")
    T.assertEqual(#reportWithIdle.bankAlts, 1, "Compliant Bank-Alt separated")
    T.assertEqual(#reportWithIdle.graduated, 1, "Graduated separated")
    T.assertEqual(reportWithIdle.wastedAltSeconds, 20880 + 7200 + 1440, "Exact wasted alt sum")
    T.assertEqual(reportWithIdle.untrackedSeconds, 300, "Exact shadow playtime sum")
    T.assertEqual(reportWithIdle.consideredSeconds, 20880 + 7200 + 1440 + 3600, "Includes Main idle time")
    T.assertNotNil(reportWithIdle.bestProfessionProjection, "Best profession selected")
    T.assertEqual(reportWithIdle.bestProfessionProjection.name, "Blacksmithing", "Crafting prof with missed LP prioritized")

    local reportNoIdle = SNO.OpportunityCostEngine.BuildOpportunityReport(db, { includeIdle = false })
    T.assertEqual(reportNoIdle.consideredSeconds, 20880 + 7200 + 1440, "Excludes idle when includeIdle = false")

    local reportSingle = SNO.OpportunityCostEngine.BuildOpportunityReport(db, { singleAltKey = "Talyra-R" })
    T.assertEqual(reportSingle.consideredSeconds, 20880, "Single alt uses only Talyra playtime")
    T.assertTrue(reportSingle.levelProjection.projectedLevel > 23, "Single alt projection increases Main level")
end)
