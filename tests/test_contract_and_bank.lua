local T = ...

local function CreateEnv()
    local SNO = T.newNamespace()
    T.loadAddonFile("ShinyNoMore/Core/Constants.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Core/Database.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Core/Events.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/BankAltGuard.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Engine/ContractEngine.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Data/ProfessionTracker.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Data/CharacterTracker.lua", SNO)
    return SNO
end

T.test("Database.Initialize preserves existing values and false booleans", function()
    local SNO = CreateEnv()
    local existing = {
        settings = {
            enableSounds = false,
            idleNudgeMinutes = 25,
        },
        contract = {
            active = true,
            mainKey = "Hero-Everdawn",
        },
    }
    local db = SNO.Database.Initialize(existing)
    T.assertFalse(db.settings.enableSounds, "false boolean must be preserved")
    T.assertEqual(db.settings.idleNudgeMinutes, 25, "custom value must be preserved")
    T.assertEqual(db.settings.maxBankAlts, 2, "missing default must be populated")
    T.assertEqual(db.contract.mainKey, "Hero-Everdawn", "active mainKey preserved")
    T.assertTrue(db.contract.requirePrimaryProfessions, "default requirePrimaryProfessions")
    T.assertEqual(db._MANUAL_OVERRIDE_NOTE, SNO.Constants.MANUAL_OVERRIDE_NOTE, "override note enforced")
end)

T.test("ContractEngine signs contract, blocks double-sign, and enforces all access states", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    SNO.Database.EnsureCharacter(db, "Warriorking-Everdawn", { name = "Warriorking", level = 22 }, 1000)
    SNO.Database.EnsureCharacter(db, "Shinyrogue-Everdawn", { name = "Shinyrogue", level = 5 }, 1100)
    SNO.Database.EnsureCharacter(db, "OldChamp-Everdawn", { name = "OldChamp", level = 60 }, 900)
    db.characters["OldChamp-Everdawn"].role = C.ROLES.GRADUATED

    -- Before contract: unmarked char is allowed setup, graduated stays graduated
    T.assertEqual(
        SNO.ContractEngine.EvaluateAccess(db, "Warriorking-Everdawn", { level = 22, isResting = false }),
        C.ACCESS.ALLOWED_NO_CONTRACT,
        "No contract -> ALLOWED_NO_CONTRACT"
    )
    T.assertEqual(
        SNO.ContractEngine.EvaluateAccess(db, "OldChamp-Everdawn", { level = 60, isResting = true }),
        C.ACCESS.ALLOWED_GRADUATED,
        "Graduated without contract -> ALLOWED_GRADUATED"
    )

    -- Sign contract
    local ok, err = SNO.ContractEngine.SignContract(db, "Warriorking-Everdawn", {
        targetLevel = 60,
        requirePrimaryProfessions = true,
        targetPrimarySkill = 300,
        allowGraduatedChars = true,
    }, 1000)
    T.assertTrue(ok, "SignContract succeeds")
    T.assertEqual(db.characters["Warriorking-Everdawn"].role, C.ROLES.MAIN, "Role set to MAIN")

    -- Refuse second contract while active
    local ok2, reason2 = SNO.ContractEngine.SignContract(db, "Shinyrogue-Everdawn", {}, 1200)
    T.assertFalse(ok2, "Cannot overwrite active contract")
    T.assertEqual(reason2, "ALREADY_ACTIVE", "Reason ALREADY_ACTIVE")

    -- Evaluate Main, Alt, Graduated (allowed)
    T.assertEqual(
        SNO.ContractEngine.EvaluateAccess(db, "Warriorking-Everdawn", { level = 22, isResting = false }),
        C.ACCESS.ALLOWED_MAIN,
        "Main allowed"
    )
    local altAccess = SNO.ContractEngine.EvaluateAccess(db, "Shinyrogue-Everdawn", { level = 5, isResting = false })
    T.assertEqual(altAccess, C.ACCESS.LOCKED_UNMARKED_ALT, "Unmarked alt locked")
    T.assertTrue(SNO.ContractEngine.IsAccessLocked(altAccess), "IsAccessLocked true")

    T.assertEqual(
        SNO.ContractEngine.EvaluateAccess(db, "OldChamp-Everdawn", { level = 60, isResting = true }),
        C.ACCESS.ALLOWED_GRADUATED,
        "Graduated allowed when allowGraduatedChars = true"
    )

    -- Strict contract locks even graduated characters
    db.contract.allowGraduatedChars = false
    T.assertEqual(
        SNO.ContractEngine.EvaluateAccess(db, "OldChamp-Everdawn", { level = 60, isResting = true }),
        C.ACCESS.LOCKED_GRADUATED_STRICT,
        "Graduated locked under strict contract"
    )
end)

T.test("BankAltGuard enforces max 2 limit, max Lv 10, IN_TRANSIT -> CITY_LOCKED, and violations", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    SNO.Database.EnsureCharacter(db, "Main-R", { name = "Main", level = 20 }, 100)
    SNO.ContractEngine.SignContract(db, "Main-R", {}, 100)

    -- Cannot register Main as Bank-Alt
    local canMain, mainReason = SNO.BankAltGuard.CanRegisterBankAlt(db, "Main-R", 5)
    T.assertFalse(canMain, "Main cannot be Bank-Alt")
    T.assertEqual(mainReason, "MAIN", "Reason MAIN")

    -- Cannot register Lv 11 as Bank-Alt
    SNO.Database.EnsureCharacter(db, "TooHigh-R", { name = "TooHigh", level = 11 }, 100)
    local canHigh, highReason = SNO.BankAltGuard.CanRegisterBankAlt(db, "TooHigh-R", 11)
    T.assertFalse(canHigh, "Lv 11 cannot be Bank-Alt")
    T.assertEqual(highReason, "LEVEL", "Reason LEVEL")

    -- Register Bank1 in starting zone (not resting) -> IN_TRANSIT
    SNO.Database.EnsureCharacter(db, "Bank1-R", { name = "Bank1", level = 1 }, 100)
    local ok1, state1 = SNO.BankAltGuard.RegisterBankAlt(db, "Bank1-R", false, 1)
    T.assertTrue(ok1, "Bank1 registered")
    T.assertEqual(state1, C.BANK_STATES.IN_TRANSIT, "Starts IN_TRANSIT")

    local acc, meta = SNO.ContractEngine.EvaluateAccess(db, "Bank1-R", { level = 1, isResting = false })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_TRANSIT, "Allowed while IN_TRANSIT outside city")
    T.assertFalse(meta.justArrivedInCity, "Not arrived yet")

    -- Enter capital/inn -> permanently flips to CITY_LOCKED
    acc, meta = SNO.ContractEngine.EvaluateAccess(db, "Bank1-R", { level = 1, isResting = true })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY, "Allowed in resting zone")
    T.assertTrue(meta.justArrivedInCity, "justArrivedInCity flagged once")
    T.assertEqual(db.characters["Bank1-R"].bankAltState, C.BANK_STATES.CITY_LOCKED, "State locked to CITY_LOCKED")

    -- Leave capital -> LOCKED_BANK_LEFT_CITY
    acc, meta = SNO.ContractEngine.EvaluateAccess(db, "Bank1-R", { level = 1, isResting = false })
    T.assertEqual(acc, C.ACCESS.LOCKED_BANK_LEFT_CITY, "Locked when leaving city after arrival")
    T.assertFalse(meta.justArrivedInCity, "justArrivedInCity false")

    -- Re-enter city -> playable again
    acc = SNO.ContractEngine.EvaluateAccess(db, "Bank1-R", { level = 1, isResting = true })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY, "Allowed again inside resting zone")

    -- Register Bank2 already in city -> straight to CITY_LOCKED
    SNO.Database.EnsureCharacter(db, "Bank2-R", { name = "Bank2", level = 10 }, 100)
    local ok2, state2 = SNO.BankAltGuard.RegisterBankAlt(db, "Bank2-R", true, 10)
    T.assertTrue(ok2, "Bank2 registered")
    T.assertEqual(state2, C.BANK_STATES.CITY_LOCKED, "Direct CITY_LOCKED when resting")

    -- Third Bank-Alt rejected due to limit 2
    SNO.Database.EnsureCharacter(db, "Bank3-R", { name = "Bank3", level = 1 }, 100)
    local ok3, reason3 = SNO.BankAltGuard.CanRegisterBankAlt(db, "Bank3-R", 1)
    T.assertFalse(ok3, "Third Bank-Alt blocked")
    T.assertEqual(reason3, "MAX", "Reason MAX")

    -- Bank2 overlevels to 11 -> permanent violation lockdown
    acc = SNO.ContractEngine.EvaluateAccess(db, "Bank2-R", { level = 11, isResting = true })
    T.assertEqual(acc, C.ACCESS.LOCKED_BANK_LEVEL_EXCEEDED, "Locked at level 11")
    T.assertEqual(db.characters["Bank2-R"].bankAltViolation, "LEVEL_EXCEEDED", "Violation recorded")
    local canReReg, reReason = SNO.BankAltGuard.CanRegisterBankAlt(db, "Bank2-R", 10)
    T.assertFalse(canReReg, "Violated Bank-Alt cannot be re-registered")
    T.assertEqual(reReason, "VIOLATED", "Reason VIOLATED")
end)

T.test("BankAltGuard applies persistent 15s city-return grace period and unlocks on Hearthstone return", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    SNO.Database.EnsureCharacter(db, "Main-R", { name = "Main", level = 20 }, 100)
    SNO.ContractEngine.SignContract(db, "Main-R", {}, 100)

    SNO.Database.EnsureCharacter(db, "BankGrace-R", { name = "BankGrace", level = 1 }, 100)
    local ok, state = SNO.BankAltGuard.RegisterBankAlt(db, "BankGrace-R", true, 1)
    T.assertTrue(ok, "BankGrace registered")
    T.assertEqual(state, C.BANK_STATES.CITY_LOCKED, "Starts CITY_LOCKED")

    -- Step outside city at t=1000 -> grace starts with 15s remaining
    local acc, meta = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 1, isResting = false, now = 1000 })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY_GRACE, "Grace active at t=1000")
    T.assertEqual(meta.graceRemainingSeconds, 15, "15s remaining")
    T.assertEqual(db.characters["BankGrace-R"].leftCityAt, 1000, "leftCityAt persisted")

    -- Still outside at t=1010 -> 5s remaining
    acc, meta = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 1, isResting = false, now = 1010 })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY_GRACE, "Grace active at t=1010")
    T.assertEqual(meta.graceRemainingSeconds, 5, "5s remaining")

    -- Return inside city within grace -> cleared
    acc, meta = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 1, isResting = true, now = 1012 })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY, "Allowed back inside city")
    T.assertNil(db.characters["BankGrace-R"].leftCityAt, "leftCityAt cleared on return")

    -- Leave again at t=2000, simulate relog at t=2020 (anti-relog: persisted leftCityAt expired)
    acc = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 1, isResting = false, now = 2000 })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY_GRACE, "New grace started at t=2000")
    acc, meta = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 1, isResting = false, now = 2020 })
    T.assertEqual(acc, C.ACCESS.LOCKED_BANK_LEFT_CITY, "Locked after grace expires across relog")
    T.assertEqual(meta.graceRemainingSeconds, 0, "0s remaining after expiration")

    -- Hearthstone brings Bank-Alt back to resting zone -> unlocks automatically
    acc = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 1, isResting = true, now = 2045 })
    T.assertEqual(acc, C.ACCESS.ALLOWED_BANK_CITY, "Unlocked automatically after Hearthstone arrival")
    T.assertNil(db.characters["BankGrace-R"].leftCityAt, "leftCityAt cleared after Hearthstone")

    -- Overleveling bypasses grace period immediately
    acc = SNO.ContractEngine.EvaluateAccess(db, "BankGrace-R", { level = 11, isResting = false, now = 3000 })
    T.assertEqual(acc, C.ACCESS.LOCKED_BANK_LEVEL_EXCEEDED, "Overlevel locks immediately with no grace")
end)

T.test("ContractEngine completes contract only when level, primary, and optional secondary goals are met", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    local main = SNO.Database.EnsureCharacter(db, "Hero-R", { name = "Hero", level = 59 }, 100)
    main.professions = SNO.ProfessionTracker.NormalizeProfessionsList(
        {
            { skillLine = 164, name = "Blacksmithing", skill = 299, maxSkill = 300 },
            { skillLine = 186, name = "Mining", skill = 300, maxSkill = 300 },
        },
        {
            { skillLine = 185, name = "Cooking", skill = 250, maxSkill = 300 },
        }
    )

    SNO.ContractEngine.SignContract(db, "Hero-R", {
        targetLevel = 60,
        requirePrimaryProfessions = true,
        targetPrimarySkill = 300,
        requireSecondaryProfessions = { cooking = true },
    }, 100)

    local done = SNO.ContractEngine.CheckContractCompletion(db, "Hero-R", 200)
    T.assertFalse(done, "Not complete at Lv 59")

    main.level = 60
    done = SNO.ContractEngine.CheckContractCompletion(db, "Hero-R", 250)
    T.assertFalse(done, "Not complete with Blacksmithing 299")

    main.professions.primary[1].skill = 300
    done = SNO.ContractEngine.CheckContractCompletion(db, "Hero-R", 300)
    T.assertFalse(done, "Not complete with Cooking 250")

    main.professions.secondary.cooking.skill = 300
    local archive
    done, archive = SNO.ContractEngine.CheckContractCompletion(db, "Hero-R", 400)
    T.assertTrue(done, "Complete when all conditions met")
    T.assertNotNil(archive, "Archive record returned")
    T.assertFalse(db.contract.active, "Contract deactivated")
    T.assertEqual(main.role, C.ROLES.GRADUATED, "Main promoted to GRADUATED")
    T.assertEqual(#db.history.completedContracts, 1, "Archived in completedContracts")
end)

T.test("Database.ProcessManualBreakOverride archives shame record and resets streak", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    local main = SNO.Database.EnsureCharacter(db, "Quitmain-R", { name = "Quitmain", level = 28 }, 100)
    SNO.ContractEngine.SignContract(db, "Quitmain-R", {}, 100)
    db.rpg.streakDays = 9

    -- Normal login without override flag does nothing
    local brokeNo = SNO.Database.ProcessManualBreakOverride(db, 200)
    T.assertFalse(brokeNo, "No override -> contract stays active")
    T.assertTrue(db.contract.active, "Still active")

    -- User edits SavedVariables externally
    db.contract.manualBreakOverride = true
    local brokeYes, record = SNO.Database.ProcessManualBreakOverride(db, 300)
    T.assertTrue(brokeYes, "Override detected and processed")
    T.assertNotNil(record, "Broken record returned")
    T.assertFalse(db.contract.active, "Contract deactivated")
    T.assertFalse(db.contract.manualBreakOverride, "Override flag reset to false")
    T.assertEqual(main.role, C.ROLES.ALT, "Previous main demoted to ALT")
    T.assertEqual(db.rpg.streakDays, 0, "Streak reset to 0")
    T.assertEqual(#db.history.brokenContracts, 1, "Recorded in brokenContracts")
    T.assertNotNil(db.meta.pendingBrokenNotice, "Pending broken notice set")
end)

T.test("CharacterTracker detects shadow playtime without false positives", function()
    local SNO = CreateEnv()
    local db = SNO.Database.Initialize(nil)
    local key = "Alt-R"
    SNO.Database.EnsureCharacter(db, key, { name = "Alt", level = 15 }, 1000)

    -- First-ever scan seeds totalTimePlayed with 0 untracked time
    SNO.CharacterTracker.MarkSessionStart(1000)
    local delta = SNO.CharacterTracker.HandleTimePlayedMessage(db, key, 36000, 1200, 1001)
    T.assertEqual(delta, 0, "Initial scan must report 0 untracked")
    T.assertEqual(db.characters[key].totalTimePlayed, 36000, "Total played seeded")
    T.assertEqual(db.characters[key].untrackedPlaySeconds, 0, "Untracked stays 0")

    -- Normal tracked play for 600s then logout
    SNO.CharacterTracker.HandleLogout(db, key, 1601)
    T.assertEqual(db.characters[key].expectedTotalAtLastLogout, 36600, "Expected total updated on logout")

    -- Relogin with 30s clock skew (within 60s grace) -> no false positive
    SNO.CharacterTracker.MarkSessionStart(2000)
    delta = SNO.CharacterTracker.HandleTimePlayedMessage(db, key, 36630, 1830, 2001)
    T.assertEqual(delta, 0, "30s skew must be ignored")
    T.assertEqual(db.characters[key].untrackedPlaySeconds, 0, "No false positive untracked")

    -- Logout cleanly, then user disables addon and plays 1800s secretly
    SNO.CharacterTracker.HandleLogout(db, key, 2101) -- expected = 36730
    SNO.CharacterTracker.MarkSessionStart(5000)
    delta = SNO.CharacterTracker.HandleTimePlayedMessage(db, key, 38530, 3630, 5001)
    T.assertEqual(delta, 1800, "1800s disabled-addon playtime detected")
    T.assertEqual(db.characters[key].untrackedPlaySeconds, 1800, "Accumulated untracked playtime")
end)

T.test("ProfessionTracker classifies crafting, gathering, and secondary skill lines", function()
    local SNO = CreateEnv()
    local normalized = SNO.ProfessionTracker.NormalizeProfessionsList(
        {
            { skillLine = 171, name = "Alchemy", skill = 120, maxSkill = 150 },
            { skillLine = 182, name = "Herbalism", skill = 135, maxSkill = 150 },
        },
        {
            { skillLine = 129, name = "First Aid", skill = 110, maxSkill = 150 },
        }
    )
    T.assertTrue(normalized.primary[1].isCrafting, "Alchemy is crafting")
    T.assertFalse(normalized.primary[1].isGathering, "Alchemy is not gathering")
    T.assertFalse(normalized.primary[2].isCrafting, "Herbalism is not crafting")
    T.assertTrue(normalized.primary[2].isGathering, "Herbalism is gathering")
    T.assertEqual(normalized.secondary.firstAid.skill, 110, "First Aid captured")
end)

T.test("Total wasted alt seconds includes alts and violated bank-alts only", function()
    local SNO = CreateEnv()
    local C = SNO.Constants
    local db = SNO.Database.Initialize(nil)

    local m = SNO.Database.EnsureCharacter(db, "Main-R", { level = 30 }, 100)
    m.role = C.ROLES.MAIN; m.totalTimePlayed = 50000

    local g = SNO.Database.EnsureCharacter(db, "Grad-R", { level = 60 }, 100)
    g.role = C.ROLES.GRADUATED; g.totalTimePlayed = 400000

    local bOk = SNO.Database.EnsureCharacter(db, "BankOk-R", { level = 1 }, 100)
    bOk.role = C.ROLES.BANK_ALT; bOk.totalTimePlayed = 3600

    local bBad = SNO.Database.EnsureCharacter(db, "BankBad-R", { level = 12 }, 100)
    bBad.role = C.ROLES.BANK_ALT; bBad.bankAltViolation = "LEVEL_EXCEEDED"; bBad.totalTimePlayed = 7200

    local a = SNO.Database.EnsureCharacter(db, "Alt-R", { level = 19 }, 100)
    a.role = C.ROLES.ALT; a.totalTimePlayed = 10000

    T.assertEqual(SNO.Database.GetTotalWastedAltSeconds(db), 17200, "Only alts + violated bank-alts counted")
end)

T.test("Constants XP table has all 59 levels summing near classic 4.08M baseline", function()
    local SNO = CreateEnv()
    local sum = 0
    for lvl = 1, 59 do
        local xp = SNO.Constants.XP_TO_NEXT_LEVEL[lvl]
        T.assertNotNil(xp, "Missing XP entry for level " .. lvl)
        sum = sum + xp
    end
    T.assertTrue(sum >= 4000000 and sum <= 4200000, "XP sum out of expected Classic/Forever range: " .. sum)
end)

T.test("Database tracks welcomeSeen independently per character and preserves it", function()
    local SNO = CreateEnv()
    local db = SNO.Database.Initialize(nil)

    local c1 = SNO.Database.EnsureCharacter(db, "CharOne-R", { name = "CharOne", level = 10 }, 100)
    local c2 = SNO.Database.EnsureCharacter(db, "CharTwo-R", { name = "CharTwo", level = 1 }, 110)

    T.assertFalse(c1.welcomeSeen, "CharOne starts with welcomeSeen = false")
    T.assertFalse(c2.welcomeSeen, "CharTwo starts with welcomeSeen = false")

    c1.welcomeSeen = true
    local reinit = SNO.Database.Initialize(db)
    local c1After = SNO.Database.EnsureCharacter(reinit, "CharOne-R", { level = 11 }, 200)
    local c2After = SNO.Database.EnsureCharacter(reinit, "CharTwo-R", { level = 1 }, 200)

    T.assertTrue(c1After.welcomeSeen, "CharOne keeps welcomeSeen = true")
    T.assertFalse(c2After.welcomeSeen, "CharTwo remains welcomeSeen = false")
end)
