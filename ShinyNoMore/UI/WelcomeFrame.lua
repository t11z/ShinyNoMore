local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local Constants = SNO.Constants
local WelcomeFrame = {}
SNO.WelcomeFrame = WelcomeFrame

local frame = nil
local ui = {}
local currentContext = {
    db = nil,
    charKey = nil,
    char = nil,
    accessCode = nil,
}

local LANG_OPTIONS = {
    { code = "deDE", label = "DE" },
    { code = "enUS", label = "EN" },
    { code = "frFR", label = "FR" },
    { code = "esES", label = "ES" },
}

local function MarkWelcomeSeen()
    if currentContext.char then
        currentContext.char.welcomeSeen = true
    end
end

local function GetRoleBadge(db, char, accessCode)
    if accessCode == Constants.ACCESS.ALLOWED_NO_CONTRACT then
        return Theme.ColorText(SNO.L.WELCOME_ROLE_NO_CONTRACT, Theme.Hex.amber)
    end
    if char.role == Constants.ROLES.MAIN then
        return Theme.ColorText(SNO.L.ROLE_MAIN, Theme.Hex.gold)
    end
    if char.role == Constants.ROLES.GRADUATED then
        return Theme.ColorText(SNO.L.ROLE_GRADUATED, Theme.Hex.emerald)
    end
    if char.role == Constants.ROLES.BANK_ALT then
        local stateText = (char.bankAltState == Constants.BANK_STATES.IN_TRANSIT)
            and SNO.L.STATE_IN_TRANSIT
            or SNO.L.STATE_CITY_LOCKED
        return Theme.ColorText(SNO.L.ROLE_BANK_ALT .. " · " .. stateText, Theme.Hex.arcane)
    end
    return Theme.ColorText(SNO.L.ROLE_ALT, Theme.Hex.muted)
end

local function BuildFrame()
    if frame then
        return frame
    end

    frame = Theme.CreatePanel("ShinyNoMoreWelcomeFrame", UIParent, 520, 445, Theme.Colors.bg, Theme.Colors.gold, 2, {
        ornate = true,
        cornerSize = 30,
        shadowSize = 16,
    })
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnHide", function()
        MarkWelcomeSeen()
    end)
    frame:Hide()

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "ShinyNoMoreWelcomeFrame")
    end

    Theme.CreateHeaderBand(frame, 66, Theme.Colors.gold)

    local crestGlow = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    crestGlow:SetTexture(Theme.Media.glowRadial)
    crestGlow:SetBlendMode("ADD")
    crestGlow:SetSize(104, 104)
    crestGlow:SetVertexColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 0.45)
    Theme.AddPulseAnimation(crestGlow, 0.20, 0.55, 2.5)

    local icon = frame:CreateTexture(nil, "OVERLAY")
    icon:SetSize(52, 52)
    icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -9)
    icon:SetTexture(Theme.Media.crestEmblem)
    crestGlow:SetPoint("CENTER", icon, "CENTER", 0, 0)

    ui.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ui.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -2)
    ui.title:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.greeting = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.greeting:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -4)

    ui.roleLine = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.roleLine:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 2, -10)
    ui.roleLine:SetJustifyH("LEFT")

    local card = Theme.CreatePanel(nil, frame, 476, 214, Theme.Colors.card, Theme.Colors.border, 1)
    card:SetPoint("TOP", frame, "TOP", 0, -98)

    ui.bullet1 = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.bullet1:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -16)
    ui.bullet1:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -16)
    ui.bullet1:SetJustifyH("LEFT")
    ui.bullet1:SetWordWrap(true)

    ui.bullet2 = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.bullet2:SetPoint("TOPLEFT", ui.bullet1, "BOTTOMLEFT", 0, -12)
    ui.bullet2:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    ui.bullet2:SetJustifyH("LEFT")
    ui.bullet2:SetWordWrap(true)

    ui.bullet3 = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.bullet3:SetPoint("TOPLEFT", ui.bullet2, "BOTTOMLEFT", 0, -12)
    ui.bullet3:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    ui.bullet3:SetJustifyH("LEFT")
    ui.bullet3:SetWordWrap(true)

    local tipDivider = Theme.CreateOrnateDivider(card, Theme.Colors.goldDim, 444)
    tipDivider:SetHeight(10)
    tipDivider:SetPoint("BOTTOM", card, "BOTTOM", 0, 44)

    ui.tip = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.tip:SetPoint("TOPLEFT", tipDivider, "BOTTOMLEFT", 2, -8)
    ui.tip:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    ui.tip:SetJustifyH("LEFT")
    ui.tip:SetWordWrap(true)
    ui.tip:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    -- Language quick switcher row
    ui.langLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.langLabel:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 2, -20)
    ui.langLabel:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    ui.langButtons = {}
    local prevBtn = nil
    for i = 1, #LANG_OPTIONS do
        local opt = LANG_OPTIONS[i]
        local btn = Theme.CreateStyledButton(nil, frame, 46, 24, opt.label, "muted")
        if not prevBtn then
            btn:SetPoint("LEFT", ui.langLabel, "RIGHT", 10, 0)
        else
            btn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        end
        btn:SetScript("OnClick", function()
            if currentContext.db and currentContext.db.settings then
                currentContext.db.settings.localeOverride = opt.code
            end
            WelcomeFrame.Refresh()
        end)
        ui.langButtons[i] = { code = opt.code, btn = btn }
        prevBtn = btn
    end

    -- Primary + Secondary CTA buttons
    ui.btnPrimary = Theme.CreateStyledButton(nil, frame, 290, 34, "", "gold")
    ui.btnPrimary:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 22, 24)
    ui.btnPrimary:SetScript("OnClick", function()
        local needsSetup = currentContext.accessCode == Constants.ACCESS.ALLOWED_NO_CONTRACT
            and currentContext.db
            and not (currentContext.db.contract and currentContext.db.contract.active)
        MarkWelcomeSeen()
        frame:Hide()
        if needsSetup and SNO.SetupWizard then
            SNO.SetupWizard.Show(currentContext.db, currentContext.charKey, currentContext.char)
        end
    end)

    ui.btnLater = Theme.CreateStyledButton(nil, frame, 174, 34, "", "muted")
    ui.btnLater:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -22, 24)
    ui.btnLater:SetScript("OnClick", function()
        MarkWelcomeSeen()
        frame:Hide()
    end)

    return frame
end

local function UpdateLangButtonHighlight()
    if not ui.langButtons then
        return
    end
    local activeCode = SNO.GetActiveLocaleCode()
    for i = 1, #ui.langButtons do
        local entry = ui.langButtons[i]
        if entry.code == activeCode then
            Theme.ApplyBorder(entry.btn, Theme.Colors.gold, 1)
            entry.btn._snoLabel:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
        else
            Theme.ApplyBorder(entry.btn, Theme.Colors.border, 1)
            entry.btn._snoLabel:SetTextColor(Theme.Colors.text[1], Theme.Colors.text[2], Theme.Colors.text[3], 1)
        end
    end
end

function WelcomeFrame.Refresh()
    local f = BuildFrame()
    local db = currentContext.db
    local char = currentContext.char
    if not db or not char then
        return
    end

    local maxAlts, maxBankLevel = SNO.BankAltGuard.GetLimits(db)
    local classHex = Theme.GetClassColorHex(char.classFile)
    local coloredName = Theme.ColorText(char.name or currentContext.charKey or "Hero", classHex)

    ui.title:SetText(SNO.L.WELCOME_TITLE)
    ui.greeting:SetText(SNO.Format("WELCOME_GREETING", coloredName))
    ui.roleLine:SetText(SNO.Format("WELCOME_ROLE_LINE", GetRoleBadge(db, char, currentContext.accessCode)))

    ui.bullet1:SetText(SNO.L.WELCOME_BULLET_1)
    ui.bullet2:SetText(SNO.Format("WELCOME_BULLET_2", maxAlts, maxBankLevel))
    ui.bullet3:SetText(SNO.L.WELCOME_BULLET_3)
    ui.tip:SetText(SNO.L.WELCOME_INVENTORY_TIP)
    ui.langLabel:SetText(SNO.L.WELCOME_LANG_LABEL)
    UpdateLangButtonHighlight()

    local canOpenSetup = currentContext.accessCode == Constants.ACCESS.ALLOWED_NO_CONTRACT
        and not (db.contract and db.contract.active)

    ui.btnPrimary:ClearAllPoints()
    if canOpenSetup then
        ui.btnPrimary:SetSize(290, 34)
        ui.btnPrimary:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 22, 24)
        ui.btnPrimary:SetText(SNO.L.WELCOME_BTN_TO_SETUP)
        ui.btnLater:SetText(SNO.L.WELCOME_BTN_LATER)
        ui.btnLater:Show()
    else
        ui.btnPrimary:SetSize(320, 34)
        ui.btnPrimary:SetPoint("BOTTOM", f, "BOTTOM", 0, 24)
        ui.btnPrimary:SetText(SNO.L.WELCOME_BTN_CONTINUE)
        ui.btnLater:Hide()
    end
end

function WelcomeFrame.Show(db, charKey, char, accessCode)
    currentContext.db = db
    currentContext.charKey = charKey
    currentContext.char = char
    currentContext.accessCode = accessCode
    local f = BuildFrame()
    WelcomeFrame.Refresh()
    f:Show()
end

function WelcomeFrame.Hide()
    if frame then
        frame:Hide()
    end
end

function WelcomeFrame.IsShown()
    return frame and frame:IsShown() or false
end
