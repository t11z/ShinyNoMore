local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local ADDON_NAME = addonName or SNO.Constants.ADDON_NAME
local Constants = SNO.Constants
local initialized = false
local currentCharKey = nil
local cityGraceTicker = nil
local idleTicker = nil
local idleState = nil
local lastIdleInfo = nil
local lastCraftingLegacyPoints = nil
local lastProfSkillsByLine = nil

local function SnapshotProfSkillsByLine(char)
    local map = {}
    local list = (char and char.professions and char.professions.primary) or {}
    for i = 1, #list do
        local p = list[i]
        if p.skillLine then
            map[p.skillLine] = tonumber(p.skill) or 0
        end
    end
    return map
end

local function ComputeProfDeltasByLine(char)
    local current = SnapshotProfSkillsByLine(char)
    local deltas = {}
    if type(lastProfSkillsByLine) == "table" then
        for skillLine, skill in pairs(current) do
            local prev = lastProfSkillsByLine[skillLine] or skill
            if skill > prev then
                deltas[skillLine] = skill - prev
            end
        end
    end
    lastProfSkillsByLine = current
    return deltas
end

local function FindBadgeDef(badgeId)
    if not SNO.FocusRpgEngine then return nil end
    for i = 1, #SNO.FocusRpgEngine.BADGES do
        if SNO.FocusRpgEngine.BADGES[i].id == badgeId then
            return SNO.FocusRpgEngine.BADGES[i]
        end
    end
    return nil
end

local function DispatchRpgEvents(events)
    if type(events) ~= "table" or #events == 0 or not SNO.ToastBanner then
        return
    end
    for i = 1, #events do
        local ev = events[i]
        if ev.kind == "RANK_UP" and ev.rankInfo then
            SNO.ToastBanner.Enqueue({
                title = SNO.L.TOAST_RANK_UP_TITLE,
                subtitle = SNO.Format("TOAST_RANK_UP_SUB", ev.rankInfo.rank, SNO.L[ev.rankInfo.key]),
                icon = ev.rankInfo.icon,
                style = "gold",
                soundKey = "LEVELUP",
            })
        elseif ev.kind == "BADGE" and ev.badgeId then
            local def = FindBadgeDef(ev.badgeId)
            SNO.ToastBanner.Enqueue({
                title = SNO.L.TOAST_BADGE_TITLE,
                subtitle = def and SNO.L[def.nameKey] or ev.badgeId,
                icon = def and def.icon or "Interface\\Icons\\INV_Misc_PocketWatch_01",
                style = "gold",
                soundKey = "UI_EPICLOOT_TOAST",
            })
        elseif ev.kind == "GOAL_COMPLETE" and ev.goal then
            SNO.ToastBanner.Enqueue({
                title = SNO.L.TOAST_GOAL_TITLE,
                subtitle = SNO.Format("TOAST_GOAL_SUB", ev.goal.rewardXP or 60),
                icon = "Interface\\Icons\\INV_Scroll_03",
                style = "emerald",
                soundKey = "READY_CHECK",
            })
        elseif ev.kind == "TEMPTATION_RESISTED" then
            SNO.ToastBanner.Enqueue({
                title = SNO.L.TOAST_TEMPTATION_TITLE,
                subtitle = SNO.Format("TOAST_TEMPTATION_SUB", ev.count or 1),
                icon = "Interface\\Icons\\Ability_Warrior_ShieldWall",
                style = "emerald",
                soundKey = "UI_EPICLOOT_TOAST",
            })
        elseif ev.kind == "LEGACY_POINT" then
            SNO.ToastBanner.Enqueue({
                title = SNO.L.TOAST_LEGACY_TITLE,
                subtitle = SNO.Format("TOAST_LEGACY_SUB", (ev.count or 1) * 100),
                icon = "Interface\\Icons\\INV_Misc_Gem_01",
                style = "gold",
                soundKey = "UI_EPICLOOT_TOAST",
            })
        end
    end
end

function SNO.OnLanguageChanged()
    if SNO.WelcomeFrame and SNO.WelcomeFrame.IsShown() then
        SNO.WelcomeFrame.Refresh()
    end
    if SNO.SetupWizard and SNO.SetupWizard.IsShown() then
        local db = _G.ShinyNoMoreDB
        if db then
            local charKey, char = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
            SNO.SetupWizard.Refresh(db, charKey, char)
        end
    end
    if SNO.DashboardFrame and SNO.DashboardFrame.IsShown() then
        SNO.DashboardFrame.Refresh()
    end
    if SNO.MainHudFrame and SNO.MainHudFrame.IsShown() then
        SNO.MainHudFrame.Refresh(lastIdleInfo)
    end
    if SNO.LockdownOverlay and SNO.LockdownOverlay.IsLocked() then
        SNO.LockdownOverlay.RefreshPlayedDisplay()
    end
end

local function StopCityGraceTicker()
    if cityGraceTicker then
        if type(cityGraceTicker.Cancel) == "function" then
            cityGraceTicker:Cancel()
        end
        cityGraceTicker = nil
        return true
    end
    return false
end

local function StopIdleTicker()
    if idleTicker then
        if type(idleTicker.Cancel) == "function" then
            idleTicker:Cancel()
        end
        idleTicker = nil
    end
end

local function RunIdleTick()
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey or not idleState or not SNO.IdleGuard then
        return
    end
    if not (db.contract and db.contract.active and db.contract.mainKey == currentCharKey) then
        StopIdleTicker()
        return
    end
    local _, char, runtime = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
    local isAFK = (type(UnitIsAFK) == "function" and UnitIsAFK("player")) and true or false
    local inCombat = (type(InCombatLockdown) == "function" and InCombatLockdown()) and true or false
    local prevActive = (char.paceSamples and char.paceSamples.activePlaySeconds) or 0
    local info = SNO.IdleGuard.Tick(idleState, db, char, {
        now = time(),
        isResting = runtime.isResting,
        isAFK = isAFK,
        inCombat = inCombat,
        zone = runtime.zone,
    })
    local activeDelta = math.max(0, ((char.paceSamples and char.paceSamples.activePlaySeconds) or 0) - prevActive)
    if activeDelta > 0 and SNO.FocusRpgEngine then
        local events = SNO.FocusRpgEngine.OnMainProgress(db, char, { activeSecondsDelta = activeDelta }, time())
        DispatchRpgEvents(events)
    end
    lastIdleInfo = info
    if info and info.shouldNudge then
        local mins = math.max(1, math.floor((info.idleSeconds or 0) / 60))
        local zone = (info.zone and info.zone ~= "") and info.zone or SNO.L.ZONE_UNKNOWN
        SNO.Print(SNO.Format("IDLE_NUDGE_CHAT", mins, zone, info.levelPercentLost or 0, info.profPointsLost or 0))
        if SNO.ToastBanner then
            SNO.ToastBanner.Enqueue({
                title = SNO.Format("TOAST_IDLE_TITLE", zone),
                subtitle = SNO.Format("TOAST_IDLE_SUB", mins, info.levelPercentLost or 0, info.profPointsLost or 0),
                icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
                style = "amber",
                soundKey = "READY_CHECK",
            })
        else
            PlayFeedbackSound("READY_CHECK")
        end
    end
    if SNO.MainHudFrame and SNO.MainHudFrame.IsShown() then
        SNO.MainHudFrame.Refresh(info)
    end
    if SNO.DashboardFrame and SNO.DashboardFrame.IsShown() then
        SNO.DashboardFrame.Refresh()
    end
end

local function EnsureMainIdleTracking(char)
    if not SNO.IdleGuard then
        return
    end
    if not idleState then
        idleState = SNO.IdleGuard.NewState(char, time())
    end
    if lastCraftingLegacyPoints == nil and SNO.FocusRpgEngine then
        lastCraftingLegacyPoints = SNO.FocusRpgEngine.CountCraftingLegacyPoints(char)
    end
    if lastProfSkillsByLine == nil then
        lastProfSkillsByLine = SnapshotProfSkillsByLine(char)
    end
    if not idleTicker and type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function" then
        idleTicker = C_Timer.NewTicker(15, RunIdleTick)
    end
end

local function HandleMainProgressCheck(db, char, isLevelUp)
    if not (db and db.contract and db.contract.active and db.contract.mainKey == currentCharKey) then
        return
    end
    local xpDelta, profDelta = 0, 0
    if idleState and SNO.IdleGuard then
        xpDelta, profDelta = SNO.IdleGuard.ObserveProgressDelta(idleState, char, time())
        if (xpDelta > 0 or profDelta > 0) and lastIdleInfo and lastIdleInfo.status == "IDLE_DRIFT" then
            lastIdleInfo = { status = "ACTIVE", shouldNudge = false, idleSeconds = 0 }
        end
    end
    local profDeltasByLine = ComputeProfDeltasByLine(char)
    local crossedLP = 0
    if SNO.FocusRpgEngine then
        local curLP = SNO.FocusRpgEngine.CountCraftingLegacyPoints(char)
        if lastCraftingLegacyPoints ~= nil and curLP > lastCraftingLegacyPoints then
            crossedLP = curLP - lastCraftingLegacyPoints
        end
        lastCraftingLegacyPoints = curLP
        local events = SNO.FocusRpgEngine.OnMainProgress(db, char, {
            levelUps = isLevelUp and 1 or 0,
            newLevel = char.level,
            xpDelta = xpDelta,
            profPointsDelta = profDelta,
            profDeltasBySkillLine = profDeltasByLine,
            crossedLegacyPoints = crossedLP,
        }, time())
        DispatchRpgEvents(events)
    end
    if SNO.ProfessionGuard then
        local newMilestone, isClean, upgraded = SNO.ProfessionGuard.RecordMilestoneIfReached(char, db.settings, time())
        if upgraded then
            SNO.Print(SNO.Format("MILESTONE_UPGRADED_CLEAN", upgraded))
        end
        if newMilestone then
            if isClean then
                SNO.Print(SNO.Format("MILESTONE_REACHED_CLEAN", newMilestone))
                if SNO.FocusRpgEngine then
                    local msEvents = SNO.FocusRpgEngine.OnCleanMilestone(db, newMilestone, time())
                    DispatchRpgEvents(msEvents)
                end
                if SNO.ToastBanner then
                    SNO.ToastBanner.Enqueue({
                        title = SNO.Format("TOAST_MILESTONE_CLEAN_TITLE", newMilestone),
                        subtitle = SNO.L.TOAST_MILESTONE_CLEAN_SUB,
                        icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
                        style = "gold",
                        soundKey = "UI_EPICLOOT_TOAST",
                    })
                end
            else
                local eval = SNO.ProfessionGuard.EvaluateCharacterProfessions(char, db.settings)
                SNO.Print(SNO.Format("MILESTONE_REACHED_DIRTY", newMilestone, eval.totalBacktrackMinutes))
            end
        end
        if isLevelUp then
            local eval = SNO.ProfessionGuard.EvaluateCharacterProfessions(char, db.settings)
            if eval.worstStatus == "CRITICAL" and SNO.MainHudFrame then
                SNO.MainHudFrame.ShowLevelUpProfAlert(eval.totalBacktrackMinutes)
                SNO.Print(SNO.Format("HUD_ALERT_PROF_LEVELUP", eval.totalBacktrackMinutes))
                if SNO.ToastBanner then
                    SNO.ToastBanner.Enqueue({
                        title = SNO.L.TOAST_PROF_CRIT_TITLE,
                        subtitle = SNO.Format("TOAST_PROF_CRIT_SUB", eval.totalBacktrackMinutes),
                        icon = "Interface\\Icons\\Trade_BlackSmithing",
                        style = "crimson",
                        soundKey = "READY_CHECK",
                    })
                else
                    PlayFeedbackSound("READY_CHECK")
                end
            end
        end
    end
end

function SNO.Print(msg)
    local prefix = (SNO.L and SNO.L.PREFIX) or "|cFFE5B84B[ShinyNoMore]|r "
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage(prefix .. tostring(msg))
    elseif type(print) == "function" then
        print(prefix .. tostring(msg))
    end
end

local function PlayFeedbackSound(soundKey)
    local db = _G.ShinyNoMoreDB
    if db and db.settings and db.settings.enableSounds == false then
        return
    end
    if type(PlaySound) == "function" and type(SOUNDKIT) == "table" and SOUNDKIT[soundKey] then
        pcall(PlaySound, SOUNDKIT[soundKey], "Master")
    end
end

local function EvaluateAndApplyAccess(incrementTrigger, overrideLevel)
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey then
        return
    end

    local _, char, runtime = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
    if overrideLevel and overrideLevel > (char.level or 1) then
        char.level = overrideLevel
        runtime.level = overrideLevel
    end

    local accessCode, meta = SNO.ContractEngine.EvaluateAccess(db, currentCharKey, runtime)
    local _, maxBankLevel = SNO.BankAltGuard.GetLimits(db)

    if meta and meta.justArrivedInCity then
        SNO.Print(SNO.Format("BANK_ARRIVED_CITY", char.name or currentCharKey))
        PlayFeedbackSound("READY_CHECK")
    end

    if accessCode == Constants.ACCESS.ALLOWED_BANK_CITY_GRACE then
        SNO.LockdownOverlay.Hide()
        local remaining = (meta and meta.graceRemainingSeconds) or 1
        SNO.BankTransitBanner.ShowCityGrace(math.max(1, math.ceil(remaining)))
        if not cityGraceTicker then
            PlayFeedbackSound("READY_CHECK")
            if type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function" then
                cityGraceTicker = C_Timer.NewTicker(1, function()
                    EvaluateAndApplyAccess(false)
                end)
            end
        end
        return accessCode, char, runtime
    end

    local wasInGrace = StopCityGraceTicker()

    if SNO.ContractEngine.IsAccessLocked(accessCode) then
        StopIdleTicker()
        if SNO.MainHudFrame then SNO.MainHudFrame.Hide() end
        SNO.BankTransitBanner.Hide()
        local shouldCountTrigger = incrementTrigger or (wasInGrace and accessCode == Constants.ACCESS.LOCKED_BANK_LEFT_CITY)
        if shouldCountTrigger and SNO.FocusRpgEngine then
            SNO.FocusRpgEngine.RecordLockdownTemptation(db, currentCharKey, time())
        end
        SNO.LockdownOverlay.Show(db, currentCharKey, accessCode, shouldCountTrigger)
    elseif accessCode == Constants.ACCESS.ALLOWED_BANK_TRANSIT then
        StopIdleTicker()
        if SNO.MainHudFrame then SNO.MainHudFrame.Hide() end
        SNO.LockdownOverlay.Hide()
        SNO.BankTransitBanner.Show(char.level or 1, maxBankLevel)
    elseif accessCode == Constants.ACCESS.ALLOWED_BANK_CITY then
        StopIdleTicker()
        if SNO.MainHudFrame then SNO.MainHudFrame.Hide() end
        SNO.LockdownOverlay.Hide()
        SNO.BankTransitBanner.Hide()
    elseif accessCode == Constants.ACCESS.ALLOWED_MAIN then
        SNO.LockdownOverlay.Hide()
        SNO.BankTransitBanner.Hide()
        EnsureMainIdleTracking(char)
        if SNO.MainHudFrame then
            if db.settings and db.settings.hudVisible ~= false then
                SNO.MainHudFrame.Show(db, currentCharKey)
                SNO.MainHudFrame.Refresh(lastIdleInfo)
            else
                SNO.MainHudFrame.Hide()
            end
        end
        local completed, archive = SNO.ContractEngine.CheckContractCompletion(db, currentCharKey, time())
        if completed and archive then
            StopIdleTicker()
            if SNO.MainHudFrame then SNO.MainHudFrame.Hide() end
            SNO.Print(SNO.Format("CONTRACT_COMPLETE_BANNER", archive.mainName))
            if SNO.FocusRpgEngine then
                local cEvents = SNO.FocusRpgEngine.OnContractCompleted(db, char, time())
                DispatchRpgEvents(cEvents)
            end
            if SNO.ToastBanner then
                SNO.ToastBanner.Enqueue({
                    title = SNO.L.TOAST_CONTRACT_DONE_TITLE,
                    subtitle = SNO.Format("TOAST_CONTRACT_DONE_SUB", archive.mainName),
                    icon = "Interface\\Icons\\INV_Crown_01",
                    style = "gold",
                    soundKey = "LEVELUP",
                })
            else
                PlayFeedbackSound("LEVELUP")
            end
        end
    else
        StopIdleTicker()
        if SNO.MainHudFrame then SNO.MainHudFrame.Hide() end
        SNO.LockdownOverlay.Hide()
        SNO.BankTransitBanner.Hide()
    end

    return accessCode, char, runtime
end

function SNO.PrintStatus()
    local db = _G.ShinyNoMoreDB
    if not db then
        return
    end
    local progress = SNO.ContractEngine.GetContractProgress(db)
    if not progress then
        SNO.Print(SNO.L.CMD_STATUS_NO_CONTRACT)
    else
        local bankCount = SNO.BankAltGuard.CountBankAlts(db)
        local maxAlts = SNO.BankAltGuard.GetLimits(db)
        local wasted = SNO.Database.GetTotalWastedAltSeconds(db)
        SNO.Print(SNO.Format(
            "CMD_STATUS_ACTIVE",
            progress.mainName,
            progress.currentLevel,
            progress.targetLevel,
            bankCount,
            maxAlts,
            SNO.Theme.FormatDuration(wasted)
        ))
        if progress.requirePrimaryProfessions then
            SNO.Print(SNO.Format("CMD_STATUS_PROFS", progress.targetPrimarySkill, progress.primaryMetCount))
        end
    end

    local gradCount = SNO.ContractEngine.CountGraduated(db)
    if gradCount > 0 then
        SNO.Print(SNO.Format("CMD_STATUS_GRADUATED", gradCount))
    end
    local brokenCount = (db.history and db.history.brokenContracts and #db.history.brokenContracts) or 0
    if brokenCount > 0 then
        SNO.Print(SNO.Format("CMD_STATUS_BROKEN", brokenCount))
    end
end

function SNO.OnContractSignRequested(options)
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey then
        return
    end
    local ok, result = SNO.ContractEngine.SignContract(db, currentCharKey, options, time())
    if not ok then
        if result == "ALREADY_ACTIVE" then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_ACTIVE)
        end
        return
    end

    SNO.SetupWizard.Hide()
    local char = SNO.Database.EnsureCharacter(db, currentCharKey)
    SNO.Print(SNO.Format("SETUP_CONTRACT_SIGNED", char.name or currentCharKey, result.targetLevel))
    if SNO.FocusRpgEngine then
        local events = SNO.FocusRpgEngine.OnContractSigned(db, char, time())
        DispatchRpgEvents(events)
    else
        PlayFeedbackSound("READY_CHECK")
    end
    EvaluateAndApplyAccess(false)
end

function SNO.OnBankAltRegisterRequested()
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey then
        return
    end
    local _, char, runtime = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
    local ok, stateOrReason = SNO.BankAltGuard.RegisterBankAlt(db, currentCharKey, runtime.isResting, runtime.level)
    if not ok then
        return
    end

    SNO.SetupWizard.Hide()
    local maxAlts, maxLevel = SNO.BankAltGuard.GetLimits(db)
    local count = SNO.BankAltGuard.CountBankAlts(db)
    if stateOrReason == Constants.BANK_STATES.IN_TRANSIT then
        SNO.Print(SNO.Format("BANK_REGISTERED_TRANSIT", char.name or currentCharKey, count, maxAlts, maxLevel))
    else
        SNO.Print(SNO.Format("BANK_REGISTERED_CITY", char.name or currentCharKey, count, maxAlts))
    end
    PlayFeedbackSound("READY_CHECK")
    EvaluateAndApplyAccess(false)
end

function SNO.OnMinimapClick()
    local db = _G.ShinyNoMoreDB
    if not db or SNO.LockdownOverlay.IsLocked() then
        return
    end
    if not (db.contract and db.contract.active) then
        local charKey, char = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
        SNO.SetupWizard.Show(db, charKey, char)
    elseif SNO.DashboardFrame then
        SNO.DashboardFrame.Toggle(db, "overview")
    else
        SNO.PrintStatus()
    end
end

local function HandleSlashCommand(rawInput)
    local msg = (rawInput or ""):match("^%s*(.-)%s*$")
    local cmd, arg = msg:match("^(%S+)%s*(.*)$")
    cmd = cmd and string.lower(cmd) or ""

    local db = _G.ShinyNoMoreDB
    if cmd == "" or cmd == "dashboard" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        if SNO.DashboardFrame then
            SNO.DashboardFrame.Toggle(db, "overview")
        else
            SNO.PrintStatus()
        end
        return
    end

    if cmd == "graveyard" or cmd == "friedhof" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        if SNO.DashboardFrame then
            SNO.DashboardFrame.Show(db, "graveyard")
        end
        return
    end

    if cmd == "rpg" or cmd == "badges" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        if SNO.DashboardFrame then
            SNO.DashboardFrame.Show(db, "rpg")
        end
        return
    end

    if cmd == "options" or cmd == "config" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        if SNO.DashboardFrame then
            SNO.DashboardFrame.Show(db, "options")
        end
        return
    end

    if cmd == "status" then
        SNO.PrintStatus()
        return
    end

    if cmd == "hud" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        if not (db and db.contract and db.contract.active and db.contract.mainKey == currentCharKey) then
            SNO.Print(SNO.L.CMD_HUD_MAIN_ONLY)
            return
        end
        if string.lower(arg or "") == "reset" then
            SNO.MainHudFrame.ResetPosition(db)
            SNO.Print(SNO.L.CMD_HUD_RESET)
            return
        end
        local nextVisible = not (db.settings.hudVisible ~= false)
        db.settings.hudVisible = nextVisible
        if nextVisible then
            SNO.MainHudFrame.Show(db, currentCharKey)
            SNO.MainHudFrame.Refresh(lastIdleInfo)
            SNO.Print(SNO.L.CMD_HUD_SHOWN)
        else
            SNO.MainHudFrame.Hide()
            SNO.Print(SNO.L.CMD_HUD_HIDDEN)
        end
        return
    end

    if cmd == "help" then
        SNO.Print(SNO.L.CMD_HELP_HEADER)
        SNO.Print(SNO.L.CMD_HELP_DASHBOARD)
        SNO.Print(SNO.L.CMD_HELP_GRAVEYARD)
        SNO.Print(SNO.L.CMD_HELP_RPG)
        SNO.Print(SNO.L.CMD_HELP_OPTIONS)
        SNO.Print(SNO.L.CMD_HELP_HUD)
        SNO.Print(SNO.L.CMD_HELP_STATUS)
        SNO.Print(SNO.L.CMD_HELP_SETUP)
        SNO.Print(SNO.L.CMD_HELP_WELCOME)
        SNO.Print(SNO.L.CMD_HELP_LANG)
        SNO.Print(SNO.L.CMD_HELP_NO_UNLOCK)
        return
    end

    if cmd == "welcome" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        local charKey, char, runtime = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
        local accessCode = SNO.ContractEngine.EvaluateAccess(db, charKey, runtime)
        SNO.WelcomeFrame.Show(db, charKey, char, accessCode)
        return
    end

    if cmd == "setup" then
        if SNO.LockdownOverlay.IsLocked() then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_LOCKED)
            return
        end
        if db and db.contract and db.contract.active then
            SNO.Print(SNO.L.CMD_SETUP_BLOCKED_ACTIVE)
            return
        end
        local charKey, char = SNO.CharacterTracker.SnapshotCurrentCharacter(db)
        SNO.SetupWizard.Show(db, charKey, char)
        return
    end

    if cmd == "lang" then
        local resolved = SNO.ResolveLocaleAlias(arg)
        if not resolved then
            SNO.Print(SNO.L.CMD_LANG_INVALID)
            return
        end
        if resolved == "AUTO" then
            db.settings.localeOverride = nil
            SNO.Print(SNO.Format("CMD_LANG_CHANGED", "auto (" .. SNO.GetActiveLocaleCode() .. ")"))
        else
            db.settings.localeOverride = resolved
            SNO.Print(SNO.Format("CMD_LANG_CHANGED", resolved))
        end
        SNO.OnLanguageChanged()
        return
    end

    SNO.Print(SNO.L.CMD_UNKNOWN)
end

local function RegisterSlashCommands()
    _G.SLASH_SHINYNOMORE1 = "/sno"
    _G.SLASH_SHINYNOMORE2 = "/shinynomore"
    SlashCmdList["SHINYNOMORE"] = HandleSlashCommand
end

local function OnAddonLoaded(_, loadedName)
    if loadedName ~= ADDON_NAME then
        return
    end
    _G.ShinyNoMoreDB = SNO.Database.Initialize(_G.ShinyNoMoreDB)
    RegisterSlashCommands()
end

local function OnPlayerLogin()
    if initialized then
        return
    end
    initialized = true

    local db = _G.ShinyNoMoreDB or SNO.Database.Initialize(_G.ShinyNoMoreDB)
    _G.ShinyNoMoreDB = db

    local now = time()
    SNO.CharacterTracker.MarkSessionStart(now)

    -- Check intentional external manual break override before access evaluation
    SNO.Database.ProcessManualBreakOverride(db, now)

    local charKey, char = SNO.CharacterTracker.SnapshotCurrentCharacter(db, now)
    currentCharKey = charKey

    if db.meta and db.meta.pendingBrokenNotice then
        local notice = db.meta.pendingBrokenNotice
        SNO.Print(SNO.L.MANUAL_BREAK_NOTICE_TITLE)
        SNO.Print(SNO.GetQuip("MANUAL_BREAK_QUIPS", nil, notice.mainName or "Main"))
        SNO.Print(SNO.Format("MANUAL_BREAK_NOTICE_BODY", notice.mainName or "Main"))
        db.meta.pendingBrokenNotice = nil
    end

    SNO.MinimapButton.Create(db)

    local accessCode = EvaluateAndApplyAccess(true)
    if not SNO.ContractEngine.IsAccessLocked(accessCode) then
        if char.welcomeSeen ~= true then
            SNO.WelcomeFrame.Show(db, charKey, char, accessCode)
        elseif accessCode == Constants.ACCESS.ALLOWED_NO_CONTRACT then
            SNO.SetupWizard.Show(db, charKey, char)
        end
    end

    SNO.CharacterTracker.RequestSilentTimePlayed()
end

local function OnEnteringWorld()
    if not initialized then
        return
    end
    SNO.MinimapButton.RefreshPosition()
    EvaluateAndApplyAccess(false)
end

local function OnLevelUp(_, newLevel)
    if not initialized then
        return
    end
    local _, char = EvaluateAndApplyAccess(false, tonumber(newLevel))
    local db = _G.ShinyNoMoreDB
    if db and char then
        HandleMainProgressCheck(db, char, true)
    end
    if SNO.MainHudFrame and SNO.MainHudFrame.IsShown() then
        SNO.MainHudFrame.Refresh(lastIdleInfo)
    end
    if SNO.DashboardFrame and SNO.DashboardFrame.IsShown() then
        SNO.DashboardFrame.Refresh()
    end
end

local function OnRestingOrZoneChanged()
    if not initialized then
        return
    end
    EvaluateAndApplyAccess(false)
    RunIdleTick()
end

local function OnPlayerFlagsChanged(_, unit)
    if not initialized or (unit and unit ~= "player") then
        return
    end
    RunIdleTick()
end

local function OnCombatStart()
    if not initialized then
        return
    end
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey or not idleState or not SNO.IdleGuard then
        return
    end
    if db.contract and db.contract.active and db.contract.mainKey == currentCharKey then
        local _, char, runtime = SNO.CharacterTracker.SnapshotCurrentCharacter(db, time())
        if not runtime.isResting then
            SNO.IdleGuard.RecordProductiveActivity(idleState, char, "COMBAT", 0, time())
            lastIdleInfo = { status = "ACTIVE", shouldNudge = false, idleSeconds = 0 }
        end
    end
end

local function OnSkillLinesChanged()
    if not initialized then
        return
    end
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey then
        return
    end
    local _, char = SNO.CharacterTracker.SnapshotCurrentCharacter(db, time())
    HandleMainProgressCheck(db, char, false)
    local completed, archive = SNO.ContractEngine.CheckContractCompletion(db, currentCharKey, time())
    if completed and archive then
        StopIdleTicker()
        if SNO.MainHudFrame then SNO.MainHudFrame.Hide() end
        SNO.Print(SNO.Format("CONTRACT_COMPLETE_BANNER", archive.mainName))
        if SNO.FocusRpgEngine then
            local cEvents = SNO.FocusRpgEngine.OnContractCompleted(db, char, time())
            DispatchRpgEvents(cEvents)
        end
        if SNO.ToastBanner then
            SNO.ToastBanner.Enqueue({
                title = SNO.L.TOAST_CONTRACT_DONE_TITLE,
                subtitle = SNO.Format("TOAST_CONTRACT_DONE_SUB", archive.mainName),
                icon = "Interface\\Icons\\INV_Crown_01",
                style = "gold",
                soundKey = "LEVELUP",
            })
        else
            PlayFeedbackSound("LEVELUP")
        end
    end
    if SNO.MainHudFrame and SNO.MainHudFrame.IsShown() then
        SNO.MainHudFrame.Refresh(lastIdleInfo)
    end
    if SNO.DashboardFrame and SNO.DashboardFrame.IsShown() then
        SNO.DashboardFrame.Refresh()
    end
end

local function OnXpUpdate()
    if not initialized then
        return
    end
    local db = _G.ShinyNoMoreDB
    if db and currentCharKey then
        local _, char = SNO.CharacterTracker.SnapshotCurrentCharacter(db, time())
        HandleMainProgressCheck(db, char, false)
    end
    if SNO.MainHudFrame and SNO.MainHudFrame.IsShown() then
        SNO.MainHudFrame.Refresh(lastIdleInfo)
    end
    if SNO.DashboardFrame and SNO.DashboardFrame.IsShown() then
        SNO.DashboardFrame.Refresh()
    end
end

local function OnTimePlayedMsg(_, totalPlayed, levelPlayed)
    local db = _G.ShinyNoMoreDB
    if not db or not currentCharKey then
        return
    end
    SNO.CharacterTracker.HandleTimePlayedMessage(db, currentCharKey, totalPlayed, levelPlayed, time())
    if SNO.DashboardFrame and SNO.DashboardFrame.IsShown() then
        SNO.DashboardFrame.Refresh()
    end
    if SNO.LockdownOverlay.IsLocked() then
        SNO.LockdownOverlay.RefreshPlayedDisplay()
    end
end

local function OnPlayerLogout()
    StopCityGraceTicker()
    StopIdleTicker()
    local db = _G.ShinyNoMoreDB
    if db and currentCharKey then
        SNO.CharacterTracker.HandleLogout(db, currentCharKey, time())
    end
end

SNO.Events.Register("ADDON_LOADED", OnAddonLoaded)
SNO.Events.Register("PLAYER_LOGIN", OnPlayerLogin)
SNO.Events.Register("PLAYER_ENTERING_WORLD", OnEnteringWorld)
SNO.Events.Register("PLAYER_LEVEL_UP", OnLevelUp)
SNO.Events.Register("PLAYER_XP_UPDATE", OnXpUpdate)
SNO.Events.Register("PLAYER_UPDATE_RESTING", OnRestingOrZoneChanged)
SNO.Events.Register("ZONE_CHANGED_NEW_AREA", OnRestingOrZoneChanged)
SNO.Events.Register("PLAYER_FLAGS_CHANGED", OnPlayerFlagsChanged)
SNO.Events.Register("PLAYER_REGEN_DISABLED", OnCombatStart)
SNO.Events.Register("SKILL_LINES_CHANGED", OnSkillLinesChanged)
SNO.Events.Register("TIME_PLAYED_MSG", OnTimePlayedMsg)
SNO.Events.Register("PLAYER_LOGOUT", OnPlayerLogout)
