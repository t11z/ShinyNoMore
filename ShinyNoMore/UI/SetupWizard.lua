local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local SetupWizard = {}
SNO.SetupWizard = SetupWizard

local frame = nil
local ui = {}

local function GetBankReasonText(reasonCode, db)
    local maxAlts, maxLevel = SNO.BankAltGuard.GetLimits(db)
    local count = SNO.BankAltGuard.CountBankAlts(db)
    if reasonCode == "MAX" then
        return SNO.Format("SETUP_BANK_REASON_MAX", count, maxAlts)
    elseif reasonCode == "LEVEL" then
        return SNO.Format("SETUP_BANK_REASON_LEVEL", maxLevel)
    elseif reasonCode == "MAIN" then
        return SNO.L.SETUP_BANK_REASON_MAIN
    elseif reasonCode == "GRADUATED" then
        return SNO.L.SETUP_BANK_REASON_GRADUATED
    elseif reasonCode == "ALREADY" then
        return SNO.L.SETUP_BANK_REASON_ALREADY
    elseif reasonCode == "VIOLATED" then
        return SNO.L.SETUP_BANK_REASON_VIOLATED
    end
    return ""
end

local function BuildFrame()
    if frame then
        return frame
    end

    frame = Theme.CreatePanel("ShinyNoMoreSetupFrame", UIParent, 490, 505, Theme.Colors.bg, Theme.Colors.gold, 2, {
        ornate = true,
        cornerSize = 30,
        shadowSize = 16,
    })
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "ShinyNoMoreSetupFrame")
    end

    Theme.CreateHeaderBand(frame, 52, Theme.Colors.gold)

    local crestGlow = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    crestGlow:SetTexture(Theme.Media.glowRadial)
    crestGlow:SetBlendMode("ADD")
    crestGlow:SetSize(88, 88)
    crestGlow:SetVertexColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 0.45)
    Theme.AddPulseAnimation(crestGlow, 0.20, 0.55, 2.6)

    local icon = frame:CreateTexture(nil, "OVERLAY")
    icon:SetSize(42, 42)
    icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -5)
    icon:SetTexture(Theme.Media.crestEmblem)
    crestGlow:SetPoint("CENTER", icon, "CENTER", 0, 0)

    ui.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ui.title:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    ui.title:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.subtitle:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -53)
    ui.subtitle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -53)
    ui.subtitle:SetJustifyH("LEFT")
    ui.subtitle:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    local charCard = Theme.CreatePanel(nil, frame, 454, 42, Theme.Colors.card, Theme.Colors.border, 1)
    charCard:SetPoint("TOP", frame, "TOP", 0, -72)
    ui.charSummary = charCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.charSummary:SetPoint("LEFT", charCard, "LEFT", 12, 0)
    ui.charSummary:SetPoint("RIGHT", charCard, "RIGHT", -12, 0)
    ui.charSummary:SetJustifyH("LEFT")

    ui.goalLevel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.goalLevel:SetPoint("TOPLEFT", charCard, "BOTTOMLEFT", 2, -14)
    ui.goalLevel:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.cbPrimary = Theme.CreateCheckbox(frame, "", true)
    ui.cbPrimary:SetPoint("TOPLEFT", ui.goalLevel, "BOTTOMLEFT", -2, -6)

    ui.cbCooking = Theme.CreateCheckbox(frame, "", false)
    ui.cbCooking:SetPoint("TOPLEFT", ui.cbPrimary, "BOTTOMLEFT", 0, -2)

    ui.cbFirstAid = Theme.CreateCheckbox(frame, "", false)
    ui.cbFirstAid:SetPoint("TOPLEFT", ui.cbCooking, "BOTTOMLEFT", 0, -2)

    ui.cbFishing = Theme.CreateCheckbox(frame, "", false)
    ui.cbFishing:SetPoint("TOPLEFT", ui.cbFirstAid, "BOTTOMLEFT", 0, -2)

    ui.cbAllowGrad = Theme.CreateCheckbox(frame, "", true)
    ui.cbAllowGrad:SetPoint("TOPLEFT", ui.cbFishing, "BOTTOMLEFT", 0, -4)

    local warnCard = Theme.CreatePanel(nil, frame, 454, 72, { 0.22, 0.08, 0.08, 0.95 }, Theme.Colors.crimson, 1)
    warnCard:SetPoint("TOP", frame, "TOP", 0, -280)

    ui.warnTitle = warnCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.warnTitle:SetPoint("TOPLEFT", warnCard, "TOPLEFT", 10, -8)
    ui.warnTitle:SetTextColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 1)

    ui.warnBody = warnCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.warnBody:SetPoint("TOPLEFT", ui.warnTitle, "BOTTOMLEFT", 0, -4)
    ui.warnBody:SetPoint("RIGHT", warnCard, "RIGHT", -10, 0)
    ui.warnBody:SetJustifyH("LEFT")
    ui.warnBody:SetWordWrap(true)

    ui.cbAck = Theme.CreateCheckbox(frame, "", false, function(checked)
        ui.btnSwear:SetVisualEnabled(checked)
    end)
    ui.cbAck:SetPoint("TOPLEFT", warnCard, "BOTTOMLEFT", 0, -8)

    ui.btnSwear = Theme.CreateStyledButton(nil, frame, 290, 32, "", "gold")
    ui.btnSwear:SetPoint("TOPLEFT", ui.cbAck, "BOTTOMLEFT", 0, -8)
    ui.btnSwear:SetVisualEnabled(false)
    ui.btnSwear:SetScript("OnClick", function()
        if not ui.cbAck:GetChecked() then
            return
        end
        local options = {
            targetLevel = SNO.Constants.MAX_LEVEL,
            requirePrimaryProfessions = ui.cbPrimary:GetChecked() and true or false,
            targetPrimarySkill = SNO.Constants.MAX_PROFESSION_SKILL,
            requireSecondaryProfessions = {
                cooking = ui.cbCooking:GetChecked() and true or false,
                firstAid = ui.cbFirstAid:GetChecked() and true or false,
                fishing = ui.cbFishing:GetChecked() and true or false,
            },
            allowGraduatedChars = ui.cbAllowGrad:GetChecked() and true or false,
        }
        if type(SNO.OnContractSignRequested) == "function" then
            SNO.OnContractSignRequested(options)
        end
    end)

    ui.btnClose = Theme.CreateStyledButton(nil, frame, 152, 32, "", "muted")
    ui.btnClose:SetPoint("LEFT", ui.btnSwear, "RIGHT", 12, 0)
    ui.btnClose:SetScript("OnClick", function()
        frame:Hide()
    end)

    local divider = Theme.CreateOrnateDivider(frame, Theme.Colors.goldDim, 454)
    divider:SetHeight(10)
    divider:SetPoint("TOP", frame, "TOP", 0, -420)

    ui.bankTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.bankTitle:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -8)
    ui.bankTitle:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    ui.btnBankAlt = Theme.CreateStyledButton(nil, frame, 454, 28, "", "muted")
    ui.btnBankAlt:SetPoint("TOPLEFT", ui.bankTitle, "BOTTOMLEFT", 0, -6)
    ui.btnBankAlt:SetScript("OnClick", function()
        if type(SNO.OnBankAltRegisterRequested) == "function" then
            SNO.OnBankAltRegisterRequested()
        end
    end)

    ui.bankReason = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.bankReason:SetPoint("TOPLEFT", ui.btnBankAlt, "BOTTOMLEFT", 0, -4)
    ui.bankReason:SetTextColor(Theme.Colors.amber[1], Theme.Colors.amber[2], Theme.Colors.amber[3], 1)

    return frame
end

function SetupWizard.Refresh(db, charKey, char)
    local f = BuildFrame()
    if not db or not char then
        return
    end

    ui.title:SetText(SNO.L.SETUP_TITLE)
    ui.subtitle:SetText(SNO.L.SETUP_SUBTITLE)

    local classHex = Theme.GetClassColorHex(char.classFile)
    local classLabel = (char.className and char.className ~= "") and char.className or SNO.L.CLASS_UNKNOWN
    ui.charSummary:SetText(SNO.Format(
        "SETUP_CHAR_SUMMARY",
        Theme.ColorText(char.name or charKey, classHex),
        char.level or 1,
        classLabel,
        char.realm or ""
    ))

    ui.goalLevel:SetText(SNO.Format("SETUP_GOAL_LEVEL", SNO.Constants.MAX_LEVEL))
    ui.cbPrimary._snoLabel:SetText(SNO.Format("SETUP_OPT_PRIMARY_PROFS", SNO.Constants.MAX_PROFESSION_SKILL))
    ui.cbCooking._snoLabel:SetText(SNO.L.SETUP_OPT_COOKING)
    ui.cbFirstAid._snoLabel:SetText(SNO.L.SETUP_OPT_FIRST_AID)
    ui.cbFishing._snoLabel:SetText(SNO.L.SETUP_OPT_FISHING)
    ui.cbAllowGrad._snoLabel:SetText(SNO.L.SETUP_OPT_ALLOW_GRADUATED)

    ui.warnTitle:SetText(SNO.L.SETUP_WARNING_TITLE)
    ui.warnBody:SetText(SNO.L.SETUP_WARNING_BODY)
    ui.cbAck._snoLabel:SetText(SNO.L.SETUP_ACK_LABEL)
    ui.btnSwear:SetText(SNO.L.SETUP_BTN_SWEAR)
    ui.btnClose:SetText(SNO.L.SETUP_BTN_CLOSE)
    ui.btnSwear:SetVisualEnabled(ui.cbAck:GetChecked() and true or false)

    local maxAlts, maxLevel = SNO.BankAltGuard.GetLimits(db)
    local count = SNO.BankAltGuard.CountBankAlts(db)
    ui.bankTitle:SetText(SNO.L.SETUP_BANK_SECTION_TITLE)
    ui.btnBankAlt:SetText(SNO.Format("SETUP_BTN_BANK_ALT", count, maxAlts, maxLevel))

    local canBank, reasonCode = SNO.BankAltGuard.CanRegisterBankAlt(db, charKey, char.level or 1)
    ui.btnBankAlt:SetVisualEnabled(canBank)
    if canBank then
        ui.bankReason:SetText("")
    else
        ui.bankReason:SetText(GetBankReasonText(reasonCode, db))
    end
end

function SetupWizard.Show(db, charKey, char)
    local f = BuildFrame()
    ui.cbAck:SetChecked(false)
    SetupWizard.Refresh(db, charKey, char)
    f:Show()
end

function SetupWizard.Hide()
    if frame then
        frame:Hide()
    end
end

function SetupWizard.IsShown()
    return frame and frame:IsShown() or false
end
