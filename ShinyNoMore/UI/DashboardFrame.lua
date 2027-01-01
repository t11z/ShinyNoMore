local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local Constants = SNO.Constants
local DashboardFrame = {}
SNO.DashboardFrame = DashboardFrame

local frame = nil
local ui = {}
local activeDB = nil
local activeTab = "overview"
local includeIdle = true
local graveyardRows = {}

local LEVEL_MILESTONES = { 19 / 59, 29 / 59, 39 / 59, 44 / 59 }
local PROF_MILESTONES = { 0.50, 0.75, 1.00 }

local function BuildScenarioSentence(report)
    if not report or not report.mainChar or not report.levelProjection then
        return SNO.L.DASH_SCENARIO_NO_MAIN
    end
    if (report.consideredSeconds or 0) < 60 then
        return SNO.L.DASH_SCENARIO_NO_WASTE
    end

    local lp = report.levelProjection
    local mainName = report.mainChar.name or report.mainKey or "Main"
    local wastedText = Theme.FormatDuration(report.consideredSeconds)
    local sentence
    if lp.reachedCap60 then
        sentence = SNO.Format(
            "DASH_SCENARIO_CAP",
            wastedText,
            mainName,
            Theme.FormatDuration(lp.overflowSecondsAt60)
        )
    else
        sentence = SNO.Format(
            "DASH_SCENARIO_LEVEL",
            wastedText,
            mainName,
            lp.projectedLevel,
            lp.levelsGained
        )
    end

    local bestProf = report.bestProfessionProjection
    if bestProf and bestProf.pointsGained > 0 then
        if bestProf.missedLegacyPoints > 0 then
            sentence = sentence .. SNO.Format(
                "DASH_SCENARIO_PROF_ADDON",
                bestProf.name,
                bestProf.projectedSkill,
                bestProf.missedLegacyPoints
            )
        else
            sentence = sentence .. SNO.Format(
                "DASH_SCENARIO_PROF_ADDON_NO_LP",
                bestProf.name,
                bestProf.projectedSkill
            )
        end
    end
    return sentence
end

local function GetPaceLabel(source)
    if source == "LIVE_SESSION" then
        return SNO.L.DASH_PACE_LIVE
    elseif source == "MAIN_PLAYED" then
        return SNO.L.DASH_PACE_MAIN_PLAYED
    end
    return SNO.L.DASH_PACE_BASELINE
end

local function FormatTimestampDate(ts)
    local t = tonumber(ts)
    if not t or t <= 0 then
        return ""
    end
    if type(date) == "function" then
        return date("%Y-%m-%d", t)
    end
    return ""
end

local function UpdateTabStyles()
    local tabs = {
        { key = "overview", btn = ui.tabOverview, panel = ui.overviewPanel },
        { key = "graveyard", btn = ui.tabGraveyard, panel = ui.graveyardPanel },
        { key = "rpg", btn = ui.tabRpg, panel = ui.rpgPanel },
        { key = "options", btn = ui.tabOptions, panel = ui.optionsPanel },
    }
    for i = 1, #tabs do
        local t = tabs[i]
        if t.btn then
            if activeTab == t.key then
                Theme.ApplyBorder(t.btn, Theme.Colors.gold, 1)
                t.btn._snoBtnBg:SetVertexColor(0.28, 0.21, 0.07, 0.98)
                t.btn._snoLabel:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
            else
                Theme.ApplyBorder(t.btn, Theme.Colors.border, 1)
                t.btn._snoBtnBg:SetVertexColor(0.11, 0.13, 0.17, 0.94)
                t.btn._snoLabel:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
            end
        end
        if t.panel then
            if activeTab == t.key then
                t.panel:Show()
            else
                t.panel:Hide()
            end
        end
    end
end

local function AcquireGraveyardRow(index)
    local row = graveyardRows[index]
    if row then
        return row
    end

    row = Theme.CreatePanel(nil, ui.scrollChild, 646, 46, Theme.Colors.card, Theme.Colors.border, 1)
    if index == 1 then
        row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 2, -2)
    else
        row:SetPoint("TOPLEFT", graveyardRows[index - 1], "BOTTOMLEFT", 0, -6)
    end

    row.classIcon = Theme.CreateClassIcon(row, 30, "UNKNOWN", Theme.Colors.violet)
    row.classIcon:SetPoint("LEFT", row, "LEFT", 10, 0)

    row.titleText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.titleText:SetPoint("TOPLEFT", row, "TOPLEFT", 48, -8)
    row.titleText:SetJustifyH("LEFT")

    row.statsText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.statsText:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 48, 8)
    row.statsText:SetJustifyH("LEFT")
    row.statsText:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    row.costText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.costText:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    row.costText:SetJustifyH("RIGHT")
    row.costText:SetTextColor(Theme.Colors.violet[1], Theme.Colors.violet[2], Theme.Colors.violet[3], 1)

    graveyardRows[index] = row
    return row
end

local function BuildFrame()
    if frame then
        return frame
    end

    frame = Theme.CreatePanel("ShinyNoMoreDashboardFrame", UIParent, 740, 525, Theme.Colors.bg, Theme.Colors.gold, 2, {
        ornate = true,
        cornerSize = 32,
        shadowSize = 18,
    })
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 12)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "ShinyNoMoreDashboardFrame")
    end

    Theme.CreateHeaderBand(frame, 48, Theme.Colors.gold)

    local crestGlow = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    crestGlow:SetTexture(Theme.Media.glowRadial)
    crestGlow:SetBlendMode("ADD")
    crestGlow:SetSize(84, 84)
    crestGlow:SetVertexColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 0.42)
    Theme.AddPulseAnimation(crestGlow, 0.18, 0.48, 2.8)

    local icon = frame:CreateTexture(nil, "OVERLAY")
    icon:SetSize(40, 40)
    icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -5)
    icon:SetTexture(Theme.Media.crestEmblem)
    crestGlow:SetPoint("CENTER", icon, "CENTER", 0, 0)

    ui.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ui.title:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    ui.title:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.headerBadge = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.headerBadge:SetPoint("RIGHT", frame, "TOPRIGHT", -56, -26)
    ui.headerBadge:SetJustifyH("RIGHT")

    ui.btnClose = Theme.CreateStyledButton(nil, frame, 26, 26, "X", "muted")
    ui.btnClose:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -16)
    ui.btnClose:SetScript("OnClick", function()
        frame:Hide()
    end)

    -- Tab bar (4 tabs across 700px)
    ui.tabOverview = Theme.CreateStyledButton(nil, frame, 168, 28, "", "muted")
    ui.tabOverview:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -54)
    ui.tabOverview:SetScript("OnClick", function()
        activeTab = "overview"
        UpdateTabStyles()
        DashboardFrame.Refresh()
    end)

    ui.tabGraveyard = Theme.CreateStyledButton(nil, frame, 168, 28, "", "muted")
    ui.tabGraveyard:SetPoint("LEFT", ui.tabOverview, "RIGHT", 9, 0)
    ui.tabGraveyard:SetScript("OnClick", function()
        activeTab = "graveyard"
        UpdateTabStyles()
        DashboardFrame.Refresh()
    end)

    ui.tabRpg = Theme.CreateStyledButton(nil, frame, 168, 28, "", "muted")
    ui.tabRpg:SetPoint("LEFT", ui.tabGraveyard, "RIGHT", 9, 0)
    ui.tabRpg:SetScript("OnClick", function()
        activeTab = "rpg"
        UpdateTabStyles()
        DashboardFrame.Refresh()
    end)

    ui.tabOptions = Theme.CreateStyledButton(nil, frame, 168, 28, "", "muted")
    ui.tabOptions:SetPoint("LEFT", ui.tabRpg, "RIGHT", 9, 0)
    ui.tabOptions:SetScript("OnClick", function()
        activeTab = "options"
        UpdateTabStyles()
        DashboardFrame.Refresh()
    end)

    local tabLine = Theme.CreateOrnateDivider(frame, Theme.Colors.gold, 700)
    tabLine:SetHeight(10)
    tabLine:SetPoint("TOP", frame, "TOP", 0, -82)

    -- ================= Tab 1: Overview =================
    local overviewPanel = CreateFrame("Frame", nil, frame)
    overviewPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -96)
    overviewPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 20)
    ui.overviewPanel = overviewPanel

    local contractCard = Theme.CreatePanel(nil, overviewPanel, 700, 74, Theme.Colors.card, Theme.Colors.goldDim, 1)
    contractCard:SetPoint("TOPLEFT", overviewPanel, "TOPLEFT", 0, 0)

    ui.contractClassIcon = Theme.CreateClassIcon(contractCard, 42, "UNKNOWN", Theme.Colors.gold)
    ui.contractClassIcon:SetPoint("LEFT", contractCard, "LEFT", 14, 0)

    ui.contractMain = contractCard:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ui.contractMain:SetPoint("TOPLEFT", ui.contractClassIcon, "TOPRIGHT", 12, -2)
    ui.contractMain:SetJustifyH("LEFT")

    ui.contractSub = contractCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.contractSub:SetPoint("TOPLEFT", ui.contractMain, "BOTTOMLEFT", 0, -8)
    ui.contractSub:SetJustifyH("LEFT")
    ui.contractSub:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    ui.btnOpenSetup = Theme.CreateStyledButton(nil, contractCard, 210, 30, "", "gold")
    ui.btnOpenSetup:SetPoint("RIGHT", contractCard, "RIGHT", -16, 0)
    ui.btnOpenSetup:Hide()
    ui.btnOpenSetup:SetScript("OnClick", function()
        if not activeDB then
            return
        end
        frame:Hide()
        local charKey, char = SNO.CharacterTracker.SnapshotCurrentCharacter(activeDB)
        if SNO.SetupWizard then
            SNO.SetupWizard.Show(activeDB, charKey, char)
        end
    end)

    -- Ghost-bar panel
    local ghostCard = Theme.CreatePanel(nil, overviewPanel, 700, 238, Theme.Colors.card, Theme.Colors.violet, 1)
    ghostCard:SetPoint("TOPLEFT", contractCard, "BOTTOMLEFT", 0, -10)

    ui.ghostTitle = ghostCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.ghostTitle:SetPoint("TOPLEFT", ghostCard, "TOPLEFT", 16, -14)
    ui.ghostTitle:SetTextColor(Theme.Colors.violet[1], Theme.Colors.violet[2], Theme.Colors.violet[3], 1)

    ui.btnFilterToggle = Theme.CreateStyledButton(nil, ghostCard, 210, 22, "", "muted")
    ui.btnFilterToggle:SetPoint("TOPRIGHT", ghostCard, "TOPRIGHT", -14, -10)
    ui.btnFilterToggle:SetScript("OnClick", function()
        includeIdle = not includeIdle
        DashboardFrame.Refresh()
    end)

    ui.levelGhostBar = SNO.GhostBarWidget.Create(ghostCard, 668, 18, { actualColor = Theme.Colors.gold })
    ui.levelGhostBar:SetPoint("TOPLEFT", ghostCard, "TOPLEFT", 16, -40)
    ui.levelGhostBar:SetMarkers(LEVEL_MILESTONES, { 0.85, 0.85, 0.90, 0.45 })

    ui.profGhostBar1 = SNO.GhostBarWidget.Create(ghostCard, 668, 14, { actualColor = Theme.Colors.emerald, showIcon = true })
    ui.profGhostBar1:SetPoint("TOPLEFT", ui.levelGhostBar, "BOTTOMLEFT", 0, -10)
    ui.profGhostBar1:SetMarkers(PROF_MILESTONES, Theme.Colors.arcane)

    ui.profGhostBar2 = SNO.GhostBarWidget.Create(ghostCard, 668, 14, { actualColor = Theme.Colors.emerald, showIcon = true })
    ui.profGhostBar2:SetPoint("TOPLEFT", ui.profGhostBar1, "BOTTOMLEFT", 0, -8)
    ui.profGhostBar2:SetMarkers(PROF_MILESTONES, Theme.Colors.arcane)

    ui.noProfsText = ghostCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.noProfsText:SetPoint("TOPLEFT", ui.levelGhostBar, "BOTTOMLEFT", 0, -24)
    ui.noProfsText:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
    ui.noProfsText:Hide()

    ui.scenarioText = ghostCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.scenarioText:SetPoint("BOTTOMLEFT", ghostCard, "BOTTOMLEFT", 16, 26)
    ui.scenarioText:SetPoint("BOTTOMRIGHT", ghostCard, "BOTTOMRIGHT", -16, 26)
    ui.scenarioText:SetJustifyH("LEFT")
    ui.scenarioText:SetWordWrap(true)
    ui.scenarioText:SetTextColor(0.95, 0.90, 1.0, 1)

    ui.paceText = ghostCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.paceText:SetPoint("BOTTOMLEFT", ghostCard, "BOTTOMLEFT", 16, 9)
    ui.paceText:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    -- Bottom 3 summary stat cards
    local function CreateStatCard(anchorPoint, xOffset, borderColor)
        local card = Theme.CreatePanel(nil, overviewPanel, 226, 76, Theme.Colors.card, borderColor, 1, {
            gradientTop = { borderColor[1] * 0.22 + 0.06, borderColor[2] * 0.22 + 0.07, borderColor[3] * 0.22 + 0.10, 0.96 },
            gradientBottom = { 0.055, 0.062, 0.086, 0.97 },
        })
        card:SetPoint("TOPLEFT", ghostCard, "BOTTOMLEFT", xOffset, -10)
        local accent = card:CreateTexture(nil, "OVERLAY")
        accent:SetTexture("Interface\\Buttons\\WHITE8x8")
        accent:SetHeight(2)
        accent:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
        accent:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)
        accent:SetVertexColor(borderColor[1], borderColor[2], borderColor[3], 0.85)
        card.titleText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        card.titleText:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
        card.titleText:SetTextColor(borderColor[1], borderColor[2], borderColor[3], 1)

        card.valueText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        card.valueText:SetPoint("LEFT", card, "LEFT", 12, -2)
        card.valueText:SetTextColor(Theme.Colors.text[1], Theme.Colors.text[2], Theme.Colors.text[3], 1)

        card.subText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        card.subText:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 9)
        card.subText:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
        return card
    end

    ui.statAlt = CreateStatCard("TOPLEFT", 0, Theme.Colors.violet)
    ui.statShadow = CreateStatCard("TOPLEFT", 237, Theme.Colors.crimson)
    ui.statIdle = CreateStatCard("TOPLEFT", 474, Theme.Colors.amber)

    -- ================= Tab 2: Graveyard =================
    local graveyardPanel = CreateFrame("Frame", nil, frame)
    graveyardPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -96)
    graveyardPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 20)
    graveyardPanel:Hide()
    ui.graveyardPanel = graveyardPanel

    local tipBar = Theme.CreatePanel(nil, graveyardPanel, 700, 34, { 0.18, 0.14, 0.06, 0.94 }, Theme.Colors.gold, 1)
    tipBar:SetPoint("TOPLEFT", graveyardPanel, "TOPLEFT", 0, 0)

    ui.graveyardTip = tipBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.graveyardTip:SetPoint("LEFT", tipBar, "LEFT", 12, 0)
    ui.graveyardTip:SetPoint("RIGHT", tipBar, "RIGHT", -12, 0)
    ui.graveyardTip:SetJustifyH("LEFT")
    ui.graveyardTip:SetWordWrap(true)
    ui.graveyardTip:SetTextColor(1.0, 0.93, 0.72, 1)

    local listContainer = Theme.CreatePanel(nil, graveyardPanel, 700, 256, { 0.06, 0.07, 0.09, 0.94 }, Theme.Colors.border, 1)
    listContainer:SetPoint("TOPLEFT", tipBar, "BOTTOMLEFT", 0, -10)

    local scrollFrame = CreateFrame("ScrollFrame", "ShinyNoMoreGraveyardScrollFrame", listContainer, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 8, -8)
    scrollFrame:SetPoint("BOTTOMRIGHT", listContainer, "BOTTOMRIGHT", -28, 8)
    ui.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(656, 100)
    scrollFrame:SetScrollChild(scrollChild)
    ui.scrollChild = scrollChild

    ui.graveyardEmpty = listContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ui.graveyardEmpty:SetPoint("CENTER", listContainer, "CENTER", 0, 0)
    ui.graveyardEmpty:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
    ui.graveyardEmpty:Hide()

    -- Bottom split: Bank-Alts & Hall of Fame
    local bankBox = Theme.CreatePanel(nil, graveyardPanel, 344, 96, Theme.Colors.card, Theme.Colors.arcane, 1)
    bankBox:SetPoint("TOPLEFT", listContainer, "BOTTOMLEFT", 0, -10)

    ui.bankBoxTitle = bankBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.bankBoxTitle:SetPoint("TOPLEFT", bankBox, "TOPLEFT", 12, -10)
    ui.bankBoxTitle:SetTextColor(Theme.Colors.arcane[1], Theme.Colors.arcane[2], Theme.Colors.arcane[3], 1)

    ui.bankBoxBody = bankBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.bankBoxBody:SetPoint("TOPLEFT", ui.bankBoxTitle, "BOTTOMLEFT", 0, -8)
    ui.bankBoxBody:SetPoint("BOTTOMRIGHT", bankBox, "BOTTOMRIGHT", -12, 10)
    ui.bankBoxBody:SetJustifyH("LEFT")
    ui.bankBoxBody:SetJustifyV("TOP")
    ui.bankBoxBody:SetWordWrap(true)

    local hofBox = Theme.CreatePanel(nil, graveyardPanel, 344, 96, Theme.Colors.card, Theme.Colors.gold, 1)
    hofBox:SetPoint("TOPRIGHT", listContainer, "BOTTOMRIGHT", 0, -10)

    ui.hofBoxTitle = hofBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.hofBoxTitle:SetPoint("TOPLEFT", hofBox, "TOPLEFT", 12, -10)
    ui.hofBoxTitle:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.hofBoxBody = hofBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.hofBoxBody:SetPoint("TOPLEFT", ui.hofBoxTitle, "BOTTOMLEFT", 0, -8)
    ui.hofBoxBody:SetPoint("BOTTOMRIGHT", hofBox, "BOTTOMRIGHT", -12, 10)
    ui.hofBoxBody:SetJustifyH("LEFT")
    ui.hofBoxBody:SetJustifyV("TOP")
    ui.hofBoxBody:SetWordWrap(true)

    -- ================= Tab 3: Focus-RPG & Badges =================
    local rpgPanel = CreateFrame("Frame", nil, frame)
    rpgPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -96)
    rpgPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 20)
    rpgPanel:Hide()
    ui.rpgPanel = rpgPanel

    local rankCard = Theme.CreatePanel(nil, rpgPanel, 700, 84, Theme.Colors.card, Theme.Colors.gold, 1, {
        gradientTop = { 0.22, 0.17, 0.07, 0.96 },
        gradientBottom = { 0.065, 0.072, 0.095, 0.97 },
    })
    rankCard:SetPoint("TOPLEFT", rpgPanel, "TOPLEFT", 0, 0)

    ui.rankIconHolder = Theme.CreateFramedIcon(rankCard, 52, "Interface\\Icons\\INV_Misc_Coin_01", Theme.Colors.gold, true)
    ui.rankIconHolder:SetPoint("LEFT", rankCard, "LEFT", 16, 0)
    Theme.AddPulseAnimation(ui.rankIconHolder.glow, 0.18, 0.56, 2.4)

    ui.rankTitle = rankCard:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ui.rankTitle:SetPoint("TOPLEFT", ui.rankIconHolder, "TOPRIGHT", 14, -4)
    ui.rankTitle:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.rankXpBar = SNO.GhostBarWidget.Create(rankCard, 396, 12, { actualColor = Theme.Colors.gold })
    ui.rankXpBar:SetPoint("TOPLEFT", ui.rankTitle, "BOTTOMLEFT", 0, -4)

    ui.rpgStatsText = rankCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.rpgStatsText:SetPoint("RIGHT", rankCard, "RIGHT", -16, 0)
    ui.rpgStatsText:SetJustifyH("RIGHT")

    -- Middle daily goals card
    local goalsCard = Theme.CreatePanel(nil, rpgPanel, 700, 98, Theme.Colors.card, Theme.Colors.emerald, 1)
    goalsCard:SetPoint("TOPLEFT", rankCard, "BOTTOMLEFT", 0, -10)

    ui.rpgGoalsTitle = goalsCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.rpgGoalsTitle:SetPoint("TOPLEFT", goalsCard, "TOPLEFT", 14, -10)
    ui.rpgGoalsTitle:SetTextColor(Theme.Colors.emerald[1], Theme.Colors.emerald[2], Theme.Colors.emerald[3], 1)

    ui.rpgGoalRows = {}
    for i = 1, 3 do
        local gr = CreateFrame("Frame", nil, goalsCard)
        gr:SetSize(672, 20)
        gr:SetPoint("TOPLEFT", goalsCard, "TOPLEFT", 14, -28 - ((i - 1) * 22))
        gr.left = gr:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        gr.left:SetPoint("LEFT", gr, "LEFT", 0, 0)
        gr.left:SetJustifyH("LEFT")
        gr.right = gr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gr.right:SetPoint("RIGHT", gr, "RIGHT", 0, 0)
        gr.right:SetJustifyH("RIGHT")
        ui.rpgGoalRows[i] = gr
    end

    -- Bottom 12-Badge Trophy Grid (4x3)
    local badgesCard = Theme.CreatePanel(nil, rpgPanel, 700, 206, Theme.Colors.card, Theme.Colors.border, 1)
    badgesCard:SetPoint("TOPLEFT", goalsCard, "BOTTOMLEFT", 0, -10)

    ui.rpgBadgesTitle = badgesCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.rpgBadgesTitle:SetPoint("TOPLEFT", badgesCard, "TOPLEFT", 14, -10)
    ui.rpgBadgesTitle:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    ui.badgeTiles = {}
    if SNO.FocusRpgEngine then
        local tileW, tileH = 162, 50
        local gapX, gapY = 8, 6
        for i = 1, #SNO.FocusRpgEngine.BADGES do
            local b = SNO.FocusRpgEngine.BADGES[i]
            local col = (i - 1) % 4
            local row = math.floor((i - 1) / 4)
            local tile = Theme.CreatePanel(nil, badgesCard, tileW, tileH, { 0.06, 0.07, 0.09, 0.96 }, Theme.Colors.border, 1)
            tile:SetPoint("TOPLEFT", badgesCard, "TOPLEFT", 14 + (col * (tileW + gapX)), -30 - (row * (tileH + gapY)))
            tile:EnableMouse(true)

            tile.iconHolder = Theme.CreateFramedIcon(tile, 32, b.icon, Theme.Colors.gold, true)
            tile.iconHolder:SetPoint("LEFT", tile, "LEFT", 8, 0)

            tile.name = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            tile.name:SetPoint("LEFT", tile.iconHolder, "RIGHT", 8, 0)
            tile.name:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
            tile.name:SetJustifyH("LEFT")
            tile.name:SetWordWrap(true)

            tile._badge = b
            tile:SetScript("OnEnter", function(self)
                if not GameTooltip or not self._badge then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                local unlockedAt = activeDB and activeDB.rpg and activeDB.rpg.badges and activeDB.rpg.badges[self._badge.id]
                if unlockedAt then
                    GameTooltip:AddLine(SNO.L[self._badge.nameKey], Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3])
                    GameTooltip:AddLine(SNO.L[self._badge.descKey], 1, 1, 1, true)
                    GameTooltip:AddLine(SNO.Format("RPG_BADGE_UNLOCKED_ON", FormatTimestampDate(unlockedAt)), Theme.Colors.emerald[1], Theme.Colors.emerald[2], Theme.Colors.emerald[3])
                else
                    GameTooltip:AddLine(SNO.L[self._badge.nameKey], 0.65, 0.68, 0.74)
                    GameTooltip:AddLine(SNO.L[self._badge.descKey], 0.75, 0.78, 0.82, true)
                    GameTooltip:AddLine(SNO.L.RPG_BADGE_LOCKED, 0.65, 0.55, 0.45)
                end
                GameTooltip:Show()
            end)
            tile:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            ui.badgeTiles[i] = tile
        end
    end

    -- ================= Tab 4: Options & History =================
    local optionsPanel = CreateFrame("Frame", nil, frame)
    optionsPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -96)
    optionsPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 20)
    optionsPanel:Hide()
    ui.optionsPanel = optionsPanel

    local settingsCard = Theme.CreatePanel(nil, optionsPanel, 344, 398, Theme.Colors.card, Theme.Colors.border, 1)
    settingsCard:SetPoint("TOPLEFT", optionsPanel, "TOPLEFT", 0, 0)

    ui.optTitle = settingsCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.optTitle:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14, -14)
    ui.optTitle:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    local optDiv = Theme.CreateOrnateDivider(settingsCard, Theme.Colors.goldDim, 316)
    optDiv:SetHeight(8)
    optDiv:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14, -30)

    ui.optLangLabel = settingsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.optLangLabel:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14, -42)
    ui.optLangLabel:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    local langDefs = {
        { code = "AUTO", label = "Auto" },
        { code = "deDE", label = "DE" },
        { code = "enUS", label = "EN" },
        { code = "frFR", label = "FR" },
        { code = "esES", label = "ES" },
    }
    ui.optLangButtons = {}
    for i = 1, #langDefs do
        local def = langDefs[i]
        local btn = Theme.CreateStyledButton(nil, settingsCard, 58, 24, def.label, "muted")
        btn:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14 + ((i - 1) * 63), -60)
        btn:SetScript("OnClick", function()
            if not activeDB or not activeDB.settings then return end
            if def.code == "AUTO" then
                activeDB.settings.localeOverride = nil
            else
                activeDB.settings.localeOverride = def.code
            end
            if type(SNO.OnLanguageChanged) == "function" then
                SNO.OnLanguageChanged()
            else
                DashboardFrame.Refresh()
            end
        end)
        ui.optLangButtons[i] = { code = def.code, btn = btn }
    end

    ui.optSounds = Theme.CreateCheckbox(settingsCard, "", true, function(checked)
        if activeDB and activeDB.settings then
            activeDB.settings.enableSounds = checked
        end
    end)
    ui.optSounds:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 12, -98)

    local function CreateStepper(yOffset, fieldKey, minVal, maxVal, step, suffix)
        local holder = CreateFrame("Frame", nil, settingsCard)
        holder:SetSize(316, 28)
        holder:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14, yOffset)

        holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        holder.label:SetPoint("LEFT", holder, "LEFT", 0, 0)
        holder.label:SetJustifyH("LEFT")

        holder.btnPlus = Theme.CreateStyledButton(nil, holder, 24, 22, "+", "muted")
        holder.btnPlus:SetPoint("RIGHT", holder, "RIGHT", 0, 0)

        holder.valText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        holder.valText:SetPoint("RIGHT", holder.btnPlus, "LEFT", -8, 0)
        holder.valText:SetJustifyH("CENTER")
        holder.valText:SetWidth(42)

        holder.btnMinus = Theme.CreateStyledButton(nil, holder, 24, 22, "-", "muted")
        holder.btnMinus:SetPoint("RIGHT", holder.valText, "LEFT", -8, 0)

        holder._field = fieldKey
        holder._suffix = suffix or ""
        holder.btnMinus:SetScript("OnClick", function()
            if not activeDB or not activeDB.settings then return end
            local v = (tonumber(activeDB.settings[fieldKey]) or minVal) - step
            if v < minVal then v = minVal end
            activeDB.settings[fieldKey] = v
            DashboardFrame.Refresh()
        end)
        holder.btnPlus:SetScript("OnClick", function()
            if not activeDB or not activeDB.settings then return end
            local v = (tonumber(activeDB.settings[fieldKey]) or minVal) + step
            if v > maxVal then v = maxVal end
            activeDB.settings[fieldKey] = v
            DashboardFrame.Refresh()
        end)
        return holder
    end

    ui.stepIdle = CreateStepper(-142, "idleNudgeMinutes", 5, 60, 5, "m")
    ui.stepWarn = CreateStepper(-180, "professionLagWarn", 10, 60, 5, "")
    ui.stepCrit = CreateStepper(-218, "professionLagCritical", 25, 100, 5, "")

    ui.btnResetHud = Theme.CreateStyledButton(nil, settingsCard, 316, 28, "", "muted")
    ui.btnResetHud:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14, -270)
    ui.btnResetHud:SetScript("OnClick", function()
        if SNO.MainHudFrame then
            SNO.MainHudFrame.ResetPosition(activeDB)
        end
    end)

    ui.btnOpenWelcome = Theme.CreateStyledButton(nil, settingsCard, 316, 28, "", "muted")
    ui.btnOpenWelcome:SetPoint("TOPLEFT", settingsCard, "TOPLEFT", 14, -306)
    ui.btnOpenWelcome:SetScript("OnClick", function()
        if not activeDB then return end
        frame:Hide()
        local ck, ch, rt = SNO.CharacterTracker.SnapshotCurrentCharacter(activeDB)
        local acc = SNO.ContractEngine.EvaluateAccess(activeDB, ck, rt)
        if SNO.WelcomeFrame then
            SNO.WelcomeFrame.Show(activeDB, ck, ch, acc)
        end
    end)

    ui.optNoUnlockNote = settingsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.optNoUnlockNote:SetPoint("BOTTOMLEFT", settingsCard, "BOTTOMLEFT", 14, 14)
    ui.optNoUnlockNote:SetPoint("BOTTOMRIGHT", settingsCard, "BOTTOMRIGHT", -14, 14)
    ui.optNoUnlockNote:SetJustifyH("LEFT")
    ui.optNoUnlockNote:SetWordWrap(true)
    ui.optNoUnlockNote:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    -- Right Chronicle card
    local histCard = Theme.CreatePanel(nil, optionsPanel, 344, 398, Theme.Colors.card, Theme.Colors.border, 1)
    histCard:SetPoint("TOPRIGHT", optionsPanel, "TOPRIGHT", 0, 0)

    ui.histTitle = histCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.histTitle:SetPoint("TOPLEFT", histCard, "TOPLEFT", 14, -14)
    ui.histTitle:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    local histDiv = Theme.CreateOrnateDivider(histCard, Theme.Colors.goldDim, 316)
    histDiv:SetHeight(8)
    histDiv:SetPoint("TOPLEFT", histCard, "TOPLEFT", 14, -30)

    local compBox = Theme.CreatePanel(nil, histCard, 316, 148, { 0.06, 0.07, 0.09, 0.94 }, Theme.Colors.gold, 1)
    compBox:SetPoint("TOPLEFT", histCard, "TOPLEFT", 14, -40)
    ui.compTitle = compBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.compTitle:SetPoint("TOPLEFT", compBox, "TOPLEFT", 10, -8)
    ui.compTitle:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
    ui.compBody = compBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.compBody:SetPoint("TOPLEFT", ui.compTitle, "BOTTOMLEFT", 0, -6)
    ui.compBody:SetPoint("BOTTOMRIGHT", compBox, "BOTTOMRIGHT", -10, 8)
    ui.compBody:SetJustifyH("LEFT")
    ui.compBody:SetJustifyV("TOP")
    ui.compBody:SetWordWrap(true)

    local brokeBox = Theme.CreatePanel(nil, histCard, 316, 148, { 0.06, 0.07, 0.09, 0.94 }, Theme.Colors.crimson, 1)
    brokeBox:SetPoint("TOPLEFT", compBox, "BOTTOMLEFT", 0, -10)
    ui.brokeTitle = brokeBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.brokeTitle:SetPoint("TOPLEFT", brokeBox, "TOPLEFT", 10, -8)
    ui.brokeTitle:SetTextColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 1)
    ui.brokeBody = brokeBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.brokeBody:SetPoint("TOPLEFT", ui.brokeTitle, "BOTTOMLEFT", 0, -6)
    ui.brokeBody:SetPoint("BOTTOMRIGHT", brokeBox, "BOTTOMRIGHT", -10, 8)
    ui.brokeBody:SetJustifyH("LEFT")
    ui.brokeBody:SetJustifyV("TOP")
    ui.brokeBody:SetWordWrap(true)

    ui.histBreakNote = histCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.histBreakNote:SetPoint("BOTTOMLEFT", histCard, "BOTTOMLEFT", 14, 14)
    ui.histBreakNote:SetPoint("BOTTOMRIGHT", histCard, "BOTTOMRIGHT", -14, 14)
    ui.histBreakNote:SetJustifyH("LEFT")
    ui.histBreakNote:SetWordWrap(true)
    ui.histBreakNote:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    return frame
end

local function RefreshOverview(db, report)
    local progress = SNO.ContractEngine.GetContractProgress(db)
    if progress and report.mainChar then
        if ui.contractClassIcon then ui.contractClassIcon:SetClass(report.mainChar.classFile) end
        local classHex = Theme.GetClassColorHex(report.mainChar.classFile)
        local days = 1
        local startedAt = db.contract and db.contract.startedAt or 0
        if startedAt > 0 and type(time) == "function" and time() >= startedAt then
            days = math.floor((time() - startedAt) / 86400) + 1
        end
        ui.headerBadge:SetText(Theme.ColorText(SNO.L.DASH_BADGE_SEALED, Theme.Hex.gold))
        ui.contractMain:SetText(SNO.Format(
            "DASH_CONTRACT_MAIN_LINE",
            Theme.ColorText(progress.mainName, classHex),
            progress.currentLevel,
            progress.targetLevel
        ))
        if progress.requirePrimaryProfessions then
            ui.contractSub:SetText(SNO.Format("DASH_CONTRACT_DAY_PROFS", days, progress.primaryMetCount, progress.targetPrimarySkill))
        else
            ui.contractSub:SetText(SNO.Format("DASH_CONTRACT_DAY_NO_PROFS", days))
        end
        ui.btnOpenSetup:Hide()
    else
        if ui.contractClassIcon then ui.contractClassIcon:SetClass(nil) end
        ui.headerBadge:SetText(Theme.ColorText(SNO.L.DASH_BADGE_NO_CONTRACT, Theme.Hex.amber))
        ui.contractMain:SetText(SNO.L.DASH_NO_CONTRACT_TEXT)
        ui.contractSub:SetText("")
        ui.btnOpenSetup:SetText(SNO.L.DASH_BTN_OPEN_SETUP)
        ui.btnOpenSetup:Show()
    end

    ui.ghostTitle:SetText(SNO.L.DASH_GHOST_SECTION_TITLE)
    if includeIdle then
        ui.btnFilterToggle:SetText(SNO.L.DASH_FILTER_ALTS_AND_IDLE)
    else
        ui.btnFilterToggle:SetText(SNO.L.DASH_FILTER_ALTS_ONLY)
    end

    local lp = report.levelProjection
    if lp then
        local rightText
        if lp.reachedCap60 then
            rightText = SNO.Format("DASH_LEVEL_BAR_RIGHT_CAP", lp.currentLevel, Theme.FormatDuration(lp.overflowSecondsAt60))
        else
            rightText = SNO.Format(
                "DASH_LEVEL_BAR_RIGHT",
                lp.currentLevel,
                math.floor(lp.currentXpFraction * 100 + 0.5),
                lp.projectedLevel,
                lp.levelsGained
            )
        end
        ui.levelGhostBar:SetValues(lp.currentBarRatio, lp.projectedBarRatio, SNO.L.DASH_LEVEL_BAR_LABEL, rightText, Theme.Colors.gold)
        ui.paceText:SetText(SNO.Format("DASH_PACE_CAPTION", GetPaceLabel(lp.paceSource), lp.paceMultiplier))
    else
        ui.levelGhostBar:SetValues(0, 0, SNO.L.DASH_LEVEL_BAR_LABEL, "-", Theme.Colors.gold)
        ui.paceText:SetText("")
    end

    local profs = report.professionProjections or {}
    local profBars = { ui.profGhostBar1, ui.profGhostBar2 }
    if #profs == 0 then
        ui.profGhostBar1:Hide()
        ui.profGhostBar2:Hide()
        ui.noProfsText:SetText(SNO.L.DASH_NO_PRIMARY_PROFS)
        ui.noProfsText:Show()
    else
        ui.noProfsText:Hide()
        for i = 1, 2 do
            local bar = profBars[i]
            local p = profs[i]
            if p then
                local rightText
                if p.missedLegacyPoints > 0 then
                    rightText = SNO.Format("DASH_PROF_BAR_RIGHT_LP", p.currentSkill, p.projectedSkill, p.missedLegacyPoints)
                else
                    rightText = SNO.Format("DASH_PROF_BAR_RIGHT", p.currentSkill, p.projectedSkill, p.pointsGained)
                end
                local barColor = (p.currentSkill >= 300) and Theme.Colors.gold or Theme.Colors.emerald
                bar:SetIcon(p.icon)
                bar:SetValues(p.currentBarRatio, p.projectedBarRatio, p.name, rightText, barColor)
                bar:Show()
            else
                bar:Hide()
            end
        end
    end

    ui.scenarioText:SetText(BuildScenarioSentence(report))

    -- Bottom 3 stat cards
    ui.statAlt.titleText:SetText(SNO.L.DASH_STAT_ALT_TIME_TITLE)
    ui.statAlt.valueText:SetText(Theme.FormatDuration(report.wastedAltSeconds))
    ui.statAlt.subText:SetText(SNO.Format("DASH_STAT_ALT_TIME_SUB", #report.graveyard))

    ui.statShadow.titleText:SetText(SNO.L.DASH_STAT_SHADOW_TITLE)
    ui.statShadow.valueText:SetText(Theme.FormatDuration(report.untrackedSeconds))
    if report.untrackedSeconds > 0 then
        ui.statShadow.valueText:SetTextColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 1)
    else
        ui.statShadow.valueText:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
    end
    ui.statShadow.subText:SetText(SNO.L.DASH_STAT_SHADOW_SUB)

    ui.statIdle.titleText:SetText(SNO.L.DASH_STAT_IDLE_TITLE)
    ui.statIdle.valueText:SetText(Theme.FormatDuration(report.mainIdleSeconds))
    ui.statIdle.subText:SetText(SNO.L.DASH_STAT_IDLE_SUB)
end

local function RefreshGraveyard(db, report)
    ui.graveyardTip:SetText(SNO.L.DASH_GRAVEYARD_TIP)

    local list = report.graveyard or {}
    for i = 1, #graveyardRows do
        graveyardRows[i]:Hide()
    end

    if #list == 0 then
        ui.graveyardEmpty:SetText(SNO.L.DASH_GRAVEYARD_EMPTY)
        ui.graveyardEmpty:Show()
        ui.scrollChild:SetHeight(40)
    else
        ui.graveyardEmpty:Hide()
        for i = 1, #list do
            local entry = list[i]
            local row = AcquireGraveyardRow(i)
            if row.classIcon then row.classIcon:SetClass(entry.classFile) end
            local classHex = Theme.GetClassColorHex(entry.classFile)
            local className = (entry.className and entry.className ~= "") and entry.className or SNO.L.CLASS_UNKNOWN
            row.titleText:SetText(SNO.Format(
                "DASH_GRAVEYARD_ROW_META",
                Theme.ColorText(entry.name, classHex),
                entry.level,
                className
            ))

            local stats = SNO.Format("DASH_GRAVEYARD_ROW_STATS", Theme.FormatDuration(entry.totalTimePlayed), entry.lockdownTriggers)
            if (entry.untrackedPlaySeconds or 0) > 0 then
                stats = stats .. Theme.ColorText(
                    SNO.Format("DASH_GRAVEYARD_ROW_SHADOW", Theme.FormatDuration(entry.untrackedPlaySeconds)),
                    Theme.Hex.amber
                )
            end
            if entry.isViolatedBank then
                stats = stats .. " · " .. Theme.ColorText(SNO.L.DASH_GRAVEYARD_ROW_VIOLATION, Theme.Hex.crimson)
            end
            row.statsText:SetText(stats)

            local cost = entry.levelCost
            if not cost then
                row.costText:SetText(SNO.L.DASH_GRAVEYARD_ROW_COST_NONE)
            elseif cost.reachedCap60 then
                row.costText:SetText(SNO.Format("DASH_GRAVEYARD_ROW_COST_CAP", Theme.FormatDuration(cost.overflowSecondsAt60)))
            else
                row.costText:SetText(SNO.Format(
                    "DASH_GRAVEYARD_ROW_COST",
                    cost.levelsGained,
                    cost.currentLevel,
                    cost.projectedLevel
                ))
            end
            row:Show()
        end
        ui.scrollChild:SetHeight(math.max(40, #list * 52))
    end

    local maxBankAlts = SNO.BankAltGuard.GetLimits(db)
    local bankList = report.bankAlts or {}
    ui.bankBoxTitle:SetText(SNO.Format("DASH_BANK_BOX_TITLE", #bankList, maxBankAlts))
    if #bankList == 0 then
        ui.bankBoxBody:SetText(Theme.ColorText(SNO.L.DASH_BANK_BOX_EMPTY, Theme.Hex.muted))
    else
        local lines = {}
        for i = 1, #bankList do
            local b = bankList[i]
            local classHex = Theme.GetClassColorHex(b.classFile)
            local stateTag
            if b.bankAltState == Constants.BANK_STATES.IN_TRANSIT then
                stateTag = Theme.ColorText(SNO.L.STATE_IN_TRANSIT, Theme.Hex.amber)
            else
                stateTag = Theme.ColorText(SNO.L.STATE_CITY_LOCKED, Theme.Hex.arcane)
            end
            lines[i] = string.format("%s (Lv %d) — %s", Theme.ColorText(b.name, classHex), b.level, stateTag)
        end
        ui.bankBoxBody:SetText(table.concat(lines, "\n"))
    end

    local hofList = report.graduated or {}
    ui.hofBoxTitle:SetText(SNO.Format("DASH_HOF_BOX_TITLE", #hofList))
    if #hofList == 0 then
        ui.hofBoxBody:SetText(Theme.ColorText(SNO.L.DASH_HOF_BOX_EMPTY, Theme.Hex.muted))
    else
        local lines = {}
        for i = 1, #hofList do
            local g = hofList[i]
            local classHex = Theme.GetClassColorHex(g.classFile)
            lines[i] = string.format("%s (Lv %d) — %s", Theme.ColorText(g.name, classHex), g.level, Theme.FormatDuration(g.totalTimePlayed))
        end
        ui.hofBoxBody:SetText(table.concat(lines, "\n"))
    end
end

local function RefreshRpg(db, report)
    if not SNO.FocusRpgEngine then
        return
    end
    local rpg = db.rpg or {}
    local rInfo = SNO.FocusRpgEngine.GetRankInfo(rpg.focusXP or 0)
    if ui.rankIconHolder then
        ui.rankIconHolder:SetIcon(rInfo.icon)
    end
    ui.rankTitle:SetText(SNO.Format("RPG_RANK_HEADER", rInfo.rank, SNO.L[rInfo.key]))

    local xpRight
    if rInfo.isMax then
        xpRight = SNO.Format("RPG_XP_MAX", rInfo.focusXP)
    else
        xpRight = SNO.Format("RPG_XP_PROGRESS", rInfo.focusXP, rInfo.nextMinXP)
    end
    ui.rankXpBar:SetValues(rInfo.progressRatio, rInfo.progressRatio, SNO.L.RPG_XP_LABEL, xpRight, Theme.Colors.gold)

    local unlockedCount = SNO.FocusRpgEngine.CountUnlockedBadges(db)
    ui.rpgStatsText:SetText(SNO.Format(
        "RPG_STATS_BLOCK",
        rpg.streakDays or 0,
        rpg.temptationsResisted or 0,
        unlockedCount,
        #SNO.FocusRpgEngine.BADGES
    ))

    ui.rpgGoalsTitle:SetText(SNO.L.RPG_GOALS_TITLE)
    local goals = SNO.FocusRpgEngine.EnsureDailySessionGoals(db, report.mainChar)
    for i = 1, 3 do
        local gr = ui.rpgGoalRows[i]
        local g = goals[i]
        if g then
            local mark = g.completed
                and "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t "
                or "[ ] "
            local labelText
            local progText
            if g.kind == "XP_PCT" then
                labelText = SNO.Format("GOAL_XP_FULL", g.target)
                progText = string.format("%d%% / %d%%", math.floor((g.progress or 0) + 0.5), g.target)
            elseif g.kind == "PROF_PTS" then
                local pName = (g.profName and g.profName ~= "") and g.profName or SNO.L.GOAL_ANY_PROF
                labelText = SNO.Format("GOAL_PROF_FULL", g.target, pName)
                progText = string.format("%d / %d", math.floor(g.progress or 0), g.target)
            else
                local targetMins = math.floor(g.target / 60)
                local progMins = math.floor((g.progress or 0) / 60)
                labelText = SNO.Format("GOAL_FOCUS_FULL", targetMins)
                progText = string.format("%d / %dm", progMins, targetMins)
            end
            gr.left:SetText(mark .. labelText)
            if g.completed then
                gr.left:SetTextColor(Theme.Colors.emerald[1], Theme.Colors.emerald[2], Theme.Colors.emerald[3], 1)
                gr.right:SetText(Theme.ColorText(SNO.Format("RPG_GOAL_DONE", g.rewardXP or 60), Theme.Hex.emerald))
            else
                gr.left:SetTextColor(Theme.Colors.text[1], Theme.Colors.text[2], Theme.Colors.text[3], 1)
                gr.right:SetText(progText .. "  " .. Theme.ColorText("+" .. tostring(g.rewardXP or 60) .. " FXP", Theme.Hex.gold))
            end
            gr:Show()
        else
            gr:Hide()
        end
    end

    ui.rpgBadgesTitle:SetText(SNO.Format("RPG_BADGES_TITLE", unlockedCount, #SNO.FocusRpgEngine.BADGES))
    for i = 1, #ui.badgeTiles do
        local tile = ui.badgeTiles[i]
        local b = tile._badge
        local unlocked = rpg.badges and rpg.badges[b.id]
        tile.name:SetText(SNO.L[b.nameKey])
        if unlocked then
            Theme.ApplyBorder(tile, Theme.Colors.gold, 1)
            tile.iconHolder:SetBorderColor(Theme.Colors.gold)
            tile.iconHolder:SetDesaturated(false)
            tile.iconHolder:SetGlowVisible(true)
            tile.iconHolder:SetAlpha(1)
            tile.name:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
        else
            Theme.ApplyBorder(tile, Theme.Colors.border, 1)
            tile.iconHolder:SetBorderColor(Theme.Colors.border)
            tile.iconHolder:SetDesaturated(true)
            tile.iconHolder:SetGlowVisible(false)
            tile.iconHolder:SetAlpha(0.45)
            tile.name:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
        end
    end
end

local function RefreshOptions(db)
    local settings = db.settings or {}
    ui.optTitle:SetText(SNO.L.OPT_SETTINGS_TITLE)
    ui.optLangLabel:SetText(SNO.L.OPT_LANGUAGE_LABEL)

    local currentOverride = settings.localeOverride or "AUTO"
    for i = 1, #ui.optLangButtons do
        local entry = ui.optLangButtons[i]
        if entry.code == currentOverride then
            Theme.ApplyBorder(entry.btn, Theme.Colors.gold, 1)
            entry.btn._snoLabel:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
        else
            Theme.ApplyBorder(entry.btn, Theme.Colors.border, 1)
            entry.btn._snoLabel:SetTextColor(Theme.Colors.text[1], Theme.Colors.text[2], Theme.Colors.text[3], 1)
        end
    end

    ui.optSounds:SetChecked(settings.enableSounds ~= false)
    ui.optSounds._snoLabel:SetText(SNO.L.OPT_ENABLE_SOUNDS)

    ui.stepIdle.label:SetText(SNO.L.OPT_IDLE_MINUTES)
    ui.stepIdle.valText:SetText(tostring(settings.idleNudgeMinutes or 15) .. "m")
    ui.stepWarn.label:SetText(SNO.L.OPT_PROF_WARN)
    ui.stepWarn.valText:SetText(tostring(settings.professionLagWarn or 20))
    ui.stepCrit.label:SetText(SNO.L.OPT_PROF_CRIT)
    ui.stepCrit.valText:SetText(tostring(settings.professionLagCritical or 45))

    ui.btnResetHud:SetText(SNO.L.OPT_BTN_RESET_HUD)
    ui.btnOpenWelcome:SetText(SNO.L.OPT_BTN_WELCOME)
    ui.optNoUnlockNote:SetText(SNO.L.OPT_NO_UNLOCK_NOTE)

    ui.histTitle:SetText(SNO.L.OPT_HISTORY_TITLE)
    local comp = (db.history and db.history.completedContracts) or {}
    ui.compTitle:SetText(SNO.Format("OPT_COMPLETED_TITLE", #comp))
    if #comp == 0 then
        ui.compBody:SetText(Theme.ColorText(SNO.L.OPT_COMPLETED_EMPTY, Theme.Hex.muted))
    else
        local lines = {}
        for i = #comp, math.max(1, #comp - 5), -1 do
            local c = comp[i]
            table.insert(lines, string.format("%s (Lv %d) — %s", c.mainName or "?", c.targetLevel or 60, FormatTimestampDate(c.completedAt)))
        end
        ui.compBody:SetText(table.concat(lines, "\n"))
    end

    local broke = (db.history and db.history.brokenContracts) or {}
    ui.brokeTitle:SetText(SNO.Format("OPT_BROKEN_TITLE", #broke))
    if #broke == 0 then
        ui.brokeBody:SetText(Theme.ColorText(SNO.L.OPT_BROKEN_EMPTY, Theme.Hex.muted))
    else
        local lines = {}
        for i = #broke, math.max(1, #broke - 5), -1 do
            local b = broke[i]
            table.insert(lines, string.format("%s (Lv %d/%d) — %s", b.mainName or "?", b.reachedLevel or 1, b.targetLevel or 60, FormatTimestampDate(b.brokenAt)))
        end
        ui.brokeBody:SetText(table.concat(lines, "\n"))
    end

    ui.histBreakNote:SetText(SNO.L.OPT_EXTERNAL_BREAK_NOTE)
end

function DashboardFrame.Refresh()
    if not frame or not activeDB then
        return
    end
    ui.title:SetText(SNO.L.DASH_TITLE)
    ui.tabOverview:SetText(SNO.L.DASH_TAB_OVERVIEW)
    ui.tabGraveyard:SetText(SNO.L.DASH_TAB_GRAVEYARD)
    ui.tabRpg:SetText(SNO.L.DASH_TAB_RPG)
    ui.tabOptions:SetText(SNO.L.DASH_TAB_OPTIONS)
    UpdateTabStyles()

    local report = SNO.OpportunityCostEngine.BuildOpportunityReport(activeDB, { includeIdle = includeIdle })
    RefreshOverview(activeDB, report)
    RefreshGraveyard(activeDB, report)
    RefreshRpg(activeDB, report)
    RefreshOptions(activeDB)
end

function DashboardFrame.Show(db, tabName)
    activeDB = db or _G.ShinyNoMoreDB
    if tabName == "overview" or tabName == "graveyard" or tabName == "rpg" or tabName == "options" then
        activeTab = tabName
    end
    local f = BuildFrame()
    DashboardFrame.Refresh()
    f:Show()
end

function DashboardFrame.Toggle(db, tabName)
    if frame and frame:IsShown() and (not tabName or activeTab == tabName) then
        frame:Hide()
    else
        DashboardFrame.Show(db, tabName)
    end
end

function DashboardFrame.Hide()
    if frame then
        frame:Hide()
    end
end

function DashboardFrame.IsShown()
    return frame and frame:IsShown() or false
end
