local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local Constants = SNO.Constants
local LockdownOverlay = {}
SNO.LockdownOverlay = LockdownOverlay

local overlay = nil
local ui = {}
local isLocked = false
local currentContext = {
    db = nil,
    charKey = nil,
    accessCode = nil,
    quipIndex = 1,
    showFirstSeen = false,
}

local function ConfigureSecureButton(btn, macroText)
    if not btn then
        return
    end
    btn:EnableMouse(true)
    btn:RegisterForClicks("AnyUp")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("type1", "macro")
    btn:SetAttribute("macrotext", macroText)
    btn:SetAttribute("macrotext1", macroText)
end

local function ApplyActionButtonsLayout(accessCode)
    if not ui.btnLogout or not ui.btnHearth then
        return
    end
    SNO.Events.RunOutOfCombat(function()
        ConfigureSecureButton(ui.btnLogout, "/logout")
        ConfigureSecureButton(ui.btnHearth, "/use item:" .. tostring(Constants.HEARTHSTONE_ITEM_ID))
        ui.btnLogout:ClearAllPoints()
        ui.btnHearth:ClearAllPoints()
        if accessCode == Constants.ACCESS.LOCKED_BANK_LEFT_CITY then
            ui.btnHearth:SetSize(272, 38)
            ui.btnHearth:SetPoint("BOTTOMRIGHT", ui.card, "BOTTOM", -8, 72)
            ui.btnHearth:Show()
            ui.btnLogout:SetSize(272, 38)
            ui.btnLogout:SetPoint("BOTTOMLEFT", ui.card, "BOTTOM", 8, 72)
            ui.btnLogout:Show()
        else
            ui.btnHearth:Hide()
            ui.btnLogout:SetSize(360, 38)
            ui.btnLogout:SetPoint("BOTTOM", ui.card, "BOTTOM", 0, 72)
            ui.btnLogout:Show()
        end
    end)
end

local function SetKeyboardLocked(locked)
    if not overlay then
        return
    end
    SNO.Events.RunOutOfCombat(function()
        if locked then
            overlay:EnableKeyboard(true)
            if type(overlay.SetPropagateKeyboardInput) == "function" then
                overlay:SetPropagateKeyboardInput(false)
            end
        else
            if type(overlay.SetPropagateKeyboardInput) == "function" then
                overlay:SetPropagateKeyboardInput(true)
            end
            overlay:EnableKeyboard(false)
        end
    end)
end

local function BuildOverlay()
    if overlay then
        return overlay
    end

    overlay = CreateFrame("Frame", "ShinyNoMoreLockdownFrame", UIParent)
    overlay:SetAllPoints(UIParent)
    overlay:SetFrameStrata("FULLSCREEN_DIALOG")
    overlay:SetFrameLevel(100)
    overlay:EnableMouse(true)
    overlay:EnableMouseWheel(true)
    overlay:Hide()

    -- Fullscreen opaque obsidian dimmer
    local dim = overlay:CreateTexture(nil, "BACKGROUND")
    dim:SetTexture("Interface\\Buttons\\WHITE8x8")
    dim:SetAllPoints(overlay)
    dim:SetVertexColor(Theme.Colors.bgDeep[1], Theme.Colors.bgDeep[2], Theme.Colors.bgDeep[3], 0.94)

    -- Swallow all clicks & keys; never register in UISpecialFrames.
    overlay:SetScript("OnMouseDown", function() end)
    overlay:SetScript("OnMouseUp", function() end)
    overlay:SetScript("OnMouseWheel", function() end)
    overlay:SetScript("OnKeyDown", function(self)
        if isLocked then
            SNO.Events.RunOutOfCombat(function()
                if isLocked and type(self.SetPropagateKeyboardInput) == "function" then
                    self:SetPropagateKeyboardInput(false)
                end
            end)
        end
    end)
    overlay:SetScript("OnHide", function(self)
        if isLocked then
            SNO.Events.RunOutOfCombat(function()
                if isLocked then
                    self:Show()
                end
            end)
        end
    end)

    local card = Theme.CreatePanel(nil, overlay, 640, 562, Theme.Colors.bg, Theme.Colors.crimson, 2, {
        ornate = true,
        cornerSize = 32,
        shadowSize = 18,
        gradientTop = { 0.145, 0.055, 0.068, 0.98 },
        gradientBottom = { 0.045, 0.048, 0.064, 0.99 },
    })
    card:SetPoint("CENTER", overlay, "CENTER", 0, 10)
    card:SetFrameLevel(110)
    card:EnableMouse(true)
    ui.card = card

    local firstSeenBar = Theme.CreatePanel(nil, card, 572, 34, { 0.20, 0.15, 0.05, 0.96 }, Theme.Colors.gold, 1, {
        gradientTop = { 0.28, 0.21, 0.07, 0.96 },
        gradientBottom = { 0.14, 0.10, 0.04, 0.96 },
    })
    firstSeenBar:SetPoint("TOP", card, "TOP", 0, -12)
    firstSeenBar:SetFrameLevel(115)
    firstSeenBar:Hide()
    ui.firstSeenBar = firstSeenBar

    ui.firstSeenText = firstSeenBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.firstSeenText:SetPoint("LEFT", firstSeenBar, "LEFT", 10, 0)
    ui.firstSeenText:SetPoint("RIGHT", firstSeenBar, "RIGHT", -10, 0)
    ui.firstSeenText:SetJustifyH("CENTER")
    ui.firstSeenText:SetWordWrap(true)
    ui.firstSeenText:SetTextColor(1.0, 0.93, 0.72, 1)

    local crestAura = card:CreateTexture(nil, "BACKGROUND", nil, 0)
    crestAura:SetTexture(Theme.Media.glowRadial)
    crestAura:SetBlendMode("ADD")
    crestAura:SetSize(150, 150)
    crestAura:SetVertexColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 0.48)
    Theme.AddPulseAnimation(crestAura, 0.20, 0.62, 2.5)
    ui.crestAura = crestAura

    local icon = card:CreateTexture(nil, "OVERLAY", nil, 3)
    icon:SetSize(56, 56)
    icon:SetPoint("TOP", card, "TOP", 0, -14)
    icon:SetTexture(Theme.Media.crestEmblem)
    ui.icon = icon
    crestAura:SetPoint("CENTER", icon, "CENTER", 0, 0)

    ui.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    ui.title:SetPoint("TOP", icon, "BOTTOM", 0, -4)
    ui.title:SetTextColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 1)

    ui.quip = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.quip:SetPoint("TOPLEFT", card, "TOPLEFT", 36, -108)
    ui.quip:SetPoint("TOPRIGHT", card, "TOPRIGHT", -36, -108)
    ui.quip:SetJustifyH("CENTER")
    ui.quip:SetWordWrap(true)
    ui.quip:SetTextColor(0.96, 0.90, 0.78, 1)

    ui.quipDivider = Theme.CreateOrnateDivider(card, Theme.Colors.crimson, 440)
    ui.quipDivider:SetPoint("TOP", ui.quip, "BOTTOM", 0, -6)

    -- Left column: This character
    local leftBox = Theme.CreatePanel(nil, card, 276, 152, Theme.Colors.card, Theme.Colors.border, 1)
    leftBox:SetPoint("TOPLEFT", card, "TOPLEFT", 34, -162)
    leftBox:SetFrameLevel(115)
    ui.leftBox = leftBox

    ui.leftHeader = leftBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.leftHeader:SetPoint("TOPLEFT", leftBox, "TOPLEFT", 12, -10)
    ui.leftHeader:SetTextColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 1)

    ui.altClassIcon = Theme.CreateClassIcon(leftBox, 30, "UNKNOWN", Theme.Colors.crimson)
    ui.altClassIcon:SetPoint("TOPLEFT", ui.leftHeader, "BOTTOMLEFT", 0, -8)

    ui.altIdentity = leftBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.altIdentity:SetPoint("LEFT", ui.altClassIcon, "RIGHT", 8, 0)
    ui.altIdentity:SetPoint("RIGHT", leftBox, "RIGHT", -12, 0)
    ui.altIdentity:SetJustifyH("LEFT")

    ui.altPlayed = leftBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.altPlayed:SetPoint("TOPLEFT", ui.altClassIcon, "BOTTOMLEFT", 0, -10)
    ui.altPlayed:SetJustifyH("LEFT")

    ui.altUntracked = leftBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.altUntracked:SetPoint("TOPLEFT", ui.altPlayed, "BOTTOMLEFT", 0, -6)
    ui.altUntracked:SetJustifyH("LEFT")
    ui.altUntracked:SetTextColor(Theme.Colors.amber[1], Theme.Colors.amber[2], Theme.Colors.amber[3], 1)

    ui.altTriggers = leftBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.altTriggers:SetPoint("TOPLEFT", ui.altUntracked, "BOTTOMLEFT", 0, -8)
    ui.altTriggers:SetJustifyH("LEFT")
    ui.altTriggers:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    -- Right column: Waiting main
    local rightBox = Theme.CreatePanel(nil, card, 276, 152, Theme.Colors.card, Theme.Colors.gold, 1)
    rightBox:SetPoint("TOPRIGHT", card, "TOPRIGHT", -34, -162)
    rightBox:SetFrameLevel(115)
    ui.rightBox = rightBox

    ui.rightHeader = rightBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.rightHeader:SetPoint("TOPLEFT", rightBox, "TOPLEFT", 12, -10)
    ui.rightHeader:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.mainClassIcon = Theme.CreateClassIcon(rightBox, 30, "UNKNOWN", Theme.Colors.gold)
    ui.mainClassIcon:SetPoint("TOPLEFT", ui.rightHeader, "BOTTOMLEFT", 0, -8)

    ui.mainWaiting = rightBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.mainWaiting:SetPoint("LEFT", ui.mainClassIcon, "RIGHT", 8, 0)
    ui.mainWaiting:SetPoint("RIGHT", rightBox, "RIGHT", -12, 0)
    ui.mainWaiting:SetJustifyH("LEFT")

    ui.mainZone = rightBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.mainZone:SetPoint("TOPLEFT", ui.mainClassIcon, "BOTTOMLEFT", 0, -10)
    ui.mainZone:SetPoint("RIGHT", rightBox, "RIGHT", -12, 0)
    ui.mainZone:SetJustifyH("LEFT")
    ui.mainZone:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    ui.mainProgress = rightBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.mainProgress:SetPoint("TOPLEFT", ui.mainZone, "BOTTOMLEFT", 0, -6)
    ui.mainProgress:SetPoint("RIGHT", rightBox, "RIGHT", -12, 0)
    ui.mainProgress:SetJustifyH("LEFT")

    ui.totalWasted = rightBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.totalWasted:SetPoint("TOPLEFT", ui.mainProgress, "BOTTOMLEFT", 0, -8)
    ui.totalWasted:SetJustifyH("LEFT")
    ui.totalWasted:SetTextColor(Theme.Colors.violet[1], Theme.Colors.violet[2], Theme.Colors.violet[3], 1)

    -- Ghost-Bar "What if..." panel
    local ghostPanel = Theme.CreatePanel(nil, card, 572, 82, Theme.Colors.card, Theme.Colors.violet, 1)
    ghostPanel:SetFrameLevel(115)
    ghostPanel:SetPoint("TOP", card, "TOP", 0, -326)
    ui.ghostPanel = ghostPanel

    ui.whatIfSingle = ghostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.whatIfSingle:SetPoint("TOPLEFT", ghostPanel, "TOPLEFT", 12, -10)
    ui.whatIfSingle:SetPoint("TOPRIGHT", ghostPanel, "TOPRIGHT", -12, -10)
    ui.whatIfSingle:SetJustifyH("CENTER")
    ui.whatIfSingle:SetWordWrap(true)
    ui.whatIfSingle:SetTextColor(0.95, 0.90, 1.0, 1)

    ui.ghostBar = SNO.GhostBarWidget.Create(ghostPanel, 548, 16, { actualColor = Theme.Colors.gold })
    ui.ghostBar:SetFrameLevel(116)
    ui.ghostBar:SetPoint("BOTTOM", ghostPanel, "BOTTOM", 0, 10)
    ui.ghostBar:SetMarkers({ 19 / 59, 29 / 59, 39 / 59, 44 / 59 }, { 0.85, 0.85, 0.90, 0.45 })

    -- Secure Hearthstone Button (shown only for LOCKED_BANK_LEFT_CITY)
    ui.btnHearth = Theme.CreateStyledButton(
        "ShinyNoMoreSecureHearthButton",
        card,
        272,
        38,
        "",
        "gold",
        "SecureActionButtonTemplate"
    )
    ui.btnHearth:SetFrameLevel(130)
    ui.btnHearth:SetPoint("BOTTOMRIGHT", card, "BOTTOM", -8, 72)
    ui.btnHearth:Hide()

    -- Secure Logout Button (only general way out in-game)
    ui.btnLogout = Theme.CreateStyledButton(
        "ShinyNoMoreSecureLogoutButton",
        card,
        360,
        38,
        "",
        "crimson",
        "SecureActionButtonTemplate"
    )
    ui.btnLogout:SetFrameLevel(130)
    ui.btnLogout:SetPoint("BOTTOM", card, "BOTTOM", 0, 72)
    ui.btnLogout:HookScript("PostClick", function()
        if ui.statusFeedback then
            ui.statusFeedback:SetText(SNO.L.LOCKDOWN_LOGGING_OUT)
            ui.statusFeedback:Show()
        end
    end)
    SNO.Events.RunOutOfCombat(function()
        ConfigureSecureButton(ui.btnHearth, "/use item:" .. tostring(Constants.HEARTHSTONE_ITEM_ID))
        ConfigureSecureButton(ui.btnLogout, "/logout")
    end)

    ui.statusFeedback = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.statusFeedback:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 32, 118)
    ui.statusFeedback:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -32, 118)
    ui.statusFeedback:SetJustifyH("CENTER")
    ui.statusFeedback:SetWordWrap(true)
    ui.statusFeedback:SetTextColor(Theme.Colors.amber[1], Theme.Colors.amber[2], Theme.Colors.amber[3], 1)
    ui.statusFeedback:Hide()

    -- Conditional Bank-Alt registration button (only for unmarked alts eligible for Bank-Alt)
    ui.btnBankAlt = Theme.CreateStyledButton(nil, card, 300, 26, "", "muted")
    ui.btnBankAlt:SetFrameLevel(130)
    ui.btnBankAlt:SetPoint("TOP", ui.btnLogout, "BOTTOM", 0, -8)
    ui.btnBankAlt:SetScript("OnClick", function()
        ui.bankConfirmBox:Show()
        ui.btnBankAlt:Hide()
    end)

    ui.bankConfirmBox = Theme.CreatePanel(nil, card, 560, 56, { 0.14, 0.12, 0.08, 0.98 }, Theme.Colors.amber, 1)
    ui.bankConfirmBox:SetFrameLevel(140)
    ui.bankConfirmBox:SetPoint("BOTTOM", card, "BOTTOM", 0, 12)
    ui.bankConfirmBox:Hide()

    ui.bankConfirmText = ui.bankConfirmBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.bankConfirmText:SetPoint("TOPLEFT", ui.bankConfirmBox, "TOPLEFT", 10, -7)
    ui.bankConfirmText:SetPoint("TOPRIGHT", ui.bankConfirmBox, "TOPRIGHT", -10, -7)
    ui.bankConfirmText:SetJustifyH("CENTER")
    ui.bankConfirmText:SetWordWrap(true)

    ui.btnBankYes = Theme.CreateStyledButton(nil, ui.bankConfirmBox, 160, 22, "", "gold")
    ui.btnBankYes:SetFrameLevel(145)
    ui.btnBankYes:SetPoint("BOTTOMRIGHT", ui.bankConfirmBox, "BOTTOM", -6, 6)
    ui.btnBankYes:SetScript("OnClick", function()
        ui.bankConfirmBox:Hide()
        if type(SNO.OnBankAltRegisterRequested) == "function" then
            SNO.OnBankAltRegisterRequested()
        end
    end)

    ui.btnBankNo = Theme.CreateStyledButton(nil, ui.bankConfirmBox, 110, 22, "", "muted")
    ui.btnBankNo:SetFrameLevel(145)
    ui.btnBankNo:SetPoint("BOTTOMLEFT", ui.bankConfirmBox, "BOTTOM", 6, 6)
    ui.btnBankNo:SetScript("OnClick", function()
        ui.bankConfirmBox:Hide()
        ui.btnBankAlt:Show()
    end)

    ui.footer = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.footer:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 32, 14)
    ui.footer:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -32, 14)
    ui.footer:SetJustifyH("CENTER")
    ui.footer:SetWordWrap(true)
    ui.footer:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    return overlay
end

local function RefreshLabels()
    local db = currentContext.db
    local charKey = currentContext.charKey
    local accessCode = currentContext.accessCode
    if not db or not charKey or not overlay then
        return
    end

    local char = SNO.Database.EnsureCharacter(db, charKey)
    local mainKey = db.contract and db.contract.mainKey
    local mainChar = (mainKey and db.characters and db.characters[mainKey]) or nil
    local mainName = (mainChar and mainChar.name) or mainKey or "Main"
    local mainLevel = (mainChar and mainChar.level) or 1
    local _, maxBankLevel = SNO.BankAltGuard.GetLimits(db)
    local maxAlts = SNO.BankAltGuard.GetLimits(db)
    local bankCount = SNO.BankAltGuard.CountBankAlts(db)

    local titleText = SNO.L.LOCKDOWN_TITLE_UNMARKED
    local quipText = SNO.GetQuip("LOCKDOWN_QUIPS", currentContext.quipIndex, mainName, mainLevel)
    if accessCode == Constants.ACCESS.LOCKED_BANK_LEFT_CITY then
        titleText = SNO.L.LOCKDOWN_TITLE_BANK_CITY
        quipText = SNO.GetQuip("BANK_LEFT_CITY_QUIPS", currentContext.quipIndex, char.name or charKey)
    elseif accessCode == Constants.ACCESS.LOCKED_BANK_LEVEL_EXCEEDED then
        titleText = SNO.L.LOCKDOWN_TITLE_BANK_LEVEL
        quipText = SNO.GetQuip("BANK_LEVEL_QUIPS", currentContext.quipIndex, char.name or charKey, maxBankLevel)
    elseif accessCode == Constants.ACCESS.LOCKED_GRADUATED_STRICT then
        titleText = SNO.L.LOCKDOWN_TITLE_GRADUATED
        quipText = SNO.GetQuip("LOCKDOWN_QUIPS", currentContext.quipIndex, mainName, mainLevel)
    end

    ui.title:SetText(titleText)
    ui.quip:SetText(quipText)

    ui.icon:ClearAllPoints()
    ui.quip:ClearAllPoints()
    ui.leftBox:ClearAllPoints()
    ui.rightBox:ClearAllPoints()
    ui.ghostPanel:ClearAllPoints()
    if currentContext.showFirstSeen then
        ui.card:SetHeight(610)
        ui.firstSeenText:SetText(SNO.Format("LOCKDOWN_FIRST_SEEN_BANNER", mainName))
        ui.firstSeenBar:Show()
        ui.icon:SetPoint("TOP", ui.card, "TOP", 0, -52)
        ui.quip:SetPoint("TOPLEFT", ui.card, "TOPLEFT", 36, -146)
        ui.quip:SetPoint("TOPRIGHT", ui.card, "TOPRIGHT", -36, -146)
        ui.leftBox:SetPoint("TOPLEFT", ui.card, "TOPLEFT", 34, -200)
        ui.rightBox:SetPoint("TOPRIGHT", ui.card, "TOPRIGHT", -34, -200)
        ui.ghostPanel:SetPoint("TOP", ui.card, "TOP", 0, -364)
    else
        ui.card:SetHeight(562)
        ui.firstSeenBar:Hide()
        ui.icon:SetPoint("TOP", ui.card, "TOP", 0, -14)
        ui.quip:SetPoint("TOPLEFT", ui.card, "TOPLEFT", 36, -108)
        ui.quip:SetPoint("TOPRIGHT", ui.card, "TOPRIGHT", -36, -108)
        ui.leftBox:SetPoint("TOPLEFT", ui.card, "TOPLEFT", 34, -162)
        ui.rightBox:SetPoint("TOPRIGHT", ui.card, "TOPRIGHT", -34, -162)
        ui.ghostPanel:SetPoint("TOP", ui.card, "TOP", 0, -326)
    end

    if ui.altClassIcon then ui.altClassIcon:SetClass(char.classFile) end
    if ui.mainClassIcon then ui.mainClassIcon:SetClass(mainChar and mainChar.classFile) end

    ui.leftHeader:SetText(SNO.L.LOCKDOWN_COL_THIS_ALT)
    local classHex = Theme.GetClassColorHex(char.classFile)
    local className = (char.className and char.className ~= "") and char.className or SNO.L.CLASS_UNKNOWN
    ui.altIdentity:SetText(SNO.Format(
        "LOCKDOWN_ALT_IDENTITY",
        Theme.ColorText(char.name or charKey, classHex),
        char.level or 1,
        className
    ))

    if char.lastTimePlayedSyncAt then
        ui.altPlayed:SetText(SNO.Format("LOCKDOWN_ALT_PLAYED", Theme.FormatDuration(char.totalTimePlayed or 0)))
    else
        ui.altPlayed:SetText(SNO.L.LOCKDOWN_ALT_PLAYED_SCANNING)
    end

    if (char.untrackedPlaySeconds or 0) > 0 then
        ui.altUntracked:SetText(SNO.Format("LOCKDOWN_ALT_UNTRACKED", Theme.FormatDuration(char.untrackedPlaySeconds)))
        ui.altUntracked:Show()
    else
        ui.altUntracked:SetText("")
        ui.altUntracked:Hide()
    end

    ui.altTriggers:SetText(SNO.Format("LOCKDOWN_ALT_TRIGGERS", char.lockdownTriggers or 1))

    ui.rightHeader:SetText(SNO.L.LOCKDOWN_COL_MAIN)
    local mainHex = Theme.GetClassColorHex(mainChar and mainChar.classFile)
    ui.mainWaiting:SetText(SNO.Format("LOCKDOWN_MAIN_WAITING", Theme.ColorText(mainName, mainHex), mainLevel))
    local mainZone = (mainChar and mainChar.lastZone and mainChar.lastZone ~= "") and mainChar.lastZone or SNO.L.ZONE_UNKNOWN
    ui.mainZone:SetText(SNO.Format("LOCKDOWN_MAIN_ZONE", mainZone))

    local progress = SNO.ContractEngine.GetContractProgress(db)
    if progress and progress.requirePrimaryProfessions then
        ui.mainProgress:SetText(SNO.Format(
            "LOCKDOWN_MAIN_PROGRESS",
            progress.targetLevel,
            progress.primaryMetCount,
            2,
            progress.targetPrimarySkill
        ))
    elseif progress then
        ui.mainProgress:SetText(SNO.Format("LOCKDOWN_MAIN_PROGRESS_NO_PROF", progress.targetLevel))
    else
        ui.mainProgress:SetText("")
    end

    local totalWasted = SNO.Database.GetTotalWastedAltSeconds(db)
    ui.totalWasted:SetText(SNO.Format("LOCKDOWN_TOTAL_WASTED", Theme.FormatDuration(totalWasted)))

    if SNO.OpportunityCostEngine then
        local singleReport = SNO.OpportunityCostEngine.BuildOpportunityReport(db, { singleAltKey = charKey })
        local allReport = SNO.OpportunityCostEngine.BuildOpportunityReport(db, { includeIdle = true })
        local slp = singleReport.levelProjection
        local alp = allReport.levelProjection

        if not char.lastTimePlayedSyncAt then
            ui.whatIfSingle:SetText(SNO.L.LOCKDOWN_WHATIF_SCANNING)
        elseif slp and slp.reachedCap60 then
            ui.whatIfSingle:SetText(SNO.Format(
                "LOCKDOWN_WHATIF_SINGLE_CAP",
                char.name or charKey,
                Theme.FormatDuration(singleReport.consideredSeconds),
                mainName,
                Theme.FormatDuration(slp.overflowSecondsAt60)
            ))
        elseif slp then
            ui.whatIfSingle:SetText(SNO.Format(
                "LOCKDOWN_WHATIF_SINGLE",
                char.name or charKey,
                Theme.FormatDuration(singleReport.consideredSeconds),
                mainName,
                slp.projectedLevel,
                slp.levelsGained
            ))
        else
            ui.whatIfSingle:SetText("")
        end

        if alp then
            ui.ghostBar:SetValues(
                alp.currentBarRatio,
                alp.projectedBarRatio,
                SNO.Format("LOCKDOWN_WHATIF_ALL_BAR_LABEL", Theme.FormatDuration(allReport.consideredSeconds)),
                SNO.Format("LOCKDOWN_WHATIF_ALL_BAR_RIGHT", alp.currentLevel, alp.projectedLevel),
                Theme.Colors.gold
            )
            ui.ghostPanel:Show()
        else
            ui.ghostPanel:Hide()
        end
    else
        ui.ghostPanel:Hide()
    end

    if mainChar and mainChar.name then
        ui.btnLogout:SetText(SNO.Format("LOCKDOWN_BTN_LOGOUT", mainChar.name))
    else
        ui.btnLogout:SetText(SNO.L.LOCKDOWN_BTN_LOGOUT_GENERIC)
    end
    ui.btnHearth:SetText(SNO.L.LOCKDOWN_BTN_HEARTHSTONE)
    ApplyActionButtonsLayout(accessCode)

    if accessCode == Constants.ACCESS.LOCKED_BANK_LEFT_CITY then
        ui.footer:SetText(SNO.L.LOCKDOWN_HEARTH_HINT)
    else
        ui.footer:SetText(SNO.Format("LOCKDOWN_FOOTER_NOTE", mainName))
    end

    -- Bank-Alt registration option only on unmarked eligible alts
    local canBank = (accessCode == Constants.ACCESS.LOCKED_UNMARKED_ALT)
        and SNO.BankAltGuard.CanRegisterBankAlt(db, charKey, char.level or 1)
    if canBank then
        ui.btnBankAlt:SetText(SNO.Format("LOCKDOWN_BTN_REGISTER_BANK", bankCount, maxAlts, maxBankLevel))
        ui.bankConfirmText:SetText(SNO.Format("LOCKDOWN_BANK_CONFIRM_TEXT", maxBankLevel))
        ui.btnBankYes:SetText(SNO.L.LOCKDOWN_BANK_CONFIRM_YES)
        ui.btnBankNo:SetText(SNO.L.LOCKDOWN_BANK_CONFIRM_NO)
        if not ui.bankConfirmBox:IsShown() then
            ui.btnBankAlt:Show()
        end
        ui.footer:Hide()
    else
        ui.btnBankAlt:Hide()
        ui.bankConfirmBox:Hide()
        ui.footer:Show()
    end
end

function LockdownOverlay.Show(db, charKey, accessCode, incrementTrigger)
    local f = BuildOverlay()
    if SNO.WelcomeFrame then
        SNO.WelcomeFrame.Hide()
    end
    if SNO.SetupWizard then
        SNO.SetupWizard.Hide()
    end
    if SNO.BankTransitBanner then
        SNO.BankTransitBanner.Hide()
    end

    local char = SNO.Database.EnsureCharacter(db, charKey)
    if incrementTrigger then
        char.lockdownTriggers = (char.lockdownTriggers or 0) + 1
    end

    local wasLocked = isLocked
    isLocked = true
    currentContext.db = db
    currentContext.charKey = charKey
    currentContext.accessCode = accessCode
    if not wasLocked then
        currentContext.showFirstSeen = (char.welcomeSeen ~= true)
        char.welcomeSeen = true
        local poolKey = "LOCKDOWN_QUIPS"
        if accessCode == Constants.ACCESS.LOCKED_BANK_LEFT_CITY then
            poolKey = "BANK_LEFT_CITY_QUIPS"
        elseif accessCode == Constants.ACCESS.LOCKED_BANK_LEVEL_EXCEEDED then
            poolKey = "BANK_LEVEL_QUIPS"
        end
        local pool = SNO.L[poolKey]
        local maxIdx = (type(pool) == "table" and #pool > 0) and #pool or 1
        currentContext.quipIndex = math.random(1, maxIdx)
    end

    ui.bankConfirmBox:Hide()
    if not wasLocked and ui.statusFeedback then
        ui.statusFeedback:SetText("")
        ui.statusFeedback:Hide()
    end
    RefreshLabels()

    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        SNO.Print(SNO.L.LOCKDOWN_COMBAT_DEFER)
    end

    SNO.Events.RunOutOfCombat(function()
        if isLocked then
            ApplyActionButtonsLayout(accessCode)
            f:Show()
        end
    end)
    -- Show visual overlay immediately even if combat defers keyboard/secure setup
    if not f:IsShown() and not (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        f:Show()
    end
    SetKeyboardLocked(true)
end

function LockdownOverlay.RefreshPlayedDisplay()
    if isLocked and overlay then
        RefreshLabels()
    end
end

function LockdownOverlay.Hide()
    isLocked = false
    SetKeyboardLocked(false)
    if overlay then
        SNO.Events.RunOutOfCombat(function()
            if not isLocked and overlay then
                overlay:Hide()
            end
        end)
    end
end

function LockdownOverlay.IsLocked()
    return isLocked
end
