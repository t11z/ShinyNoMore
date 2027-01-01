local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local MainHudFrame = {}
SNO.MainHudFrame = MainHudFrame

local SOLID_TEXTURE = "Interface\\Buttons\\WHITE8x8"
local HUD_WIDTH = 264
local BAR_WIDTH = 240

local frame = nil
local ui = {}
local activeDB = nil
local activeCharKey = nil
local lastIdleInfo = nil
local levelUpProfAlert = nil

local function Clamp01(v)
    local n = tonumber(v) or 0
    if n < 0 then return 0 end
    if n > 1 then return 1 end
    return n
end

local function ApplySavedPosition()
    if not frame then
        return
    end
    local pos = activeDB and activeDB.settings and activeDB.settings.hudPosition
    frame:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.point, pos.x or -40, pos.y or -220)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -220)
    end
end

local function SaveCurrentPosition()
    if not frame or not activeDB or not activeDB.settings then
        return
    end
    local point, _, _, x, y = frame:GetPoint(1)
    if point then
        activeDB.settings.hudPosition = {
            point = point,
            x = math.floor((x or 0) + 0.5),
            y = math.floor((y or 0) + 0.5),
        }
    end
end

local function GetStatusColor(status)
    if status == "CRITICAL" then
        return Theme.Colors.crimson, Theme.Hex.crimson
    elseif status == "WARNING" then
        return Theme.Colors.amber, Theme.Hex.amber
    end
    return Theme.Colors.emerald, Theme.Hex.emerald
end

local function CreateThinBar(parent, width, height, fillColor)
    local track = CreateFrame("Frame", nil, parent)
    track:SetSize(width, height)
    Theme.ApplySolidBackground(track, { 0.051, 0.059, 0.078, 0.96 }, Theme.Colors.border, 1)

    local usable = math.max(1, width - 2)
    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(Theme.Media.barGloss)
    fill:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 1, 1)
    fill:SetVertexColor(fillColor[1], fillColor[2], fillColor[3], 0.98)
    fill:Hide()

    local markers = {}

    function track:SetBar(ratio, color)
        local r = Clamp01(ratio)
        if color then
            fill:SetVertexColor(color[1], color[2], color[3], 0.95)
        end
        if r > 0.001 then
            fill:SetWidth(math.max(1, math.floor(r * usable + 0.5)))
            fill:Show()
        else
            fill:Hide()
        end
    end

    function track:SetTick(index, ratio, color, w)
        local tex = markers[index]
        if not tex then
            tex = self:CreateTexture(nil, "OVERLAY")
            tex:SetTexture(SOLID_TEXTURE)
            markers[index] = tex
        end
        if ratio == nil then
            tex:Hide()
            return
        end
        local r = Clamp01(ratio)
        local xOffset = 1 + math.floor(r * usable + 0.5)
        if xOffset >= usable then xOffset = usable end
        tex:SetWidth(w or 1)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", self, "TOPLEFT", xOffset, -1)
        tex:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", xOffset, 1)
        tex:SetVertexColor(color[1], color[2], color[3], color[4] or 0.95)
        tex:Show()
    end

    return track
end

local function CreateProfRow(parent, yOffset)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(BAR_WIDTH, 28)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset)
    row:EnableMouse(true)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(13, 13)
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon:Hide()

    row.leftText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.leftText:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -1)
    row.leftText:SetJustifyH("LEFT")

    row.rightText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.rightText:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.rightText:SetJustifyH("RIGHT")

    row.bar = CreateThinBar(row, BAR_WIDTH, 9, Theme.Colors.emerald)
    row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)

    row:SetScript("OnEnter", function(self)
        if not GameTooltip or not self._eval then
            return
        end
        local ev = self._eval
        local _, hex = GetStatusColor(ev.status)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(ev.name, Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3])
        GameTooltip:AddLine(SNO.Format("HUD_TOOLTIP_PROF_STATUS", ev.skill, ev.expectedSkill), 1, 1, 1)
        if ev.lag > 0 then
            GameTooltip:AddLine(Theme.ColorText(SNO.Format("HUD_TOOLTIP_PROF_LAG", ev.lag, ev.backtrackMinutes), hex))
        else
            GameTooltip:AddLine(Theme.ColorText(SNO.L.HUD_TOOLTIP_PROF_SYNCED, Theme.Hex.emerald))
        end
        if ev.needsTrainerCap then
            GameTooltip:AddLine(Theme.ColorText(SNO.Format("HUD_TOOLTIP_TRAINER_CAP", ev.maxSkill), Theme.Hex.amber))
        end
        if ev.nextLegacyPoint then
            GameTooltip:AddLine(Theme.ColorText(
                SNO.Format("HUD_TOOLTIP_NEXT_LP", ev.nextLegacyPoint.target, ev.nextLegacyPoint.remaining),
                Theme.Hex.arcane
            ))
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    return row
end

local function BuildFrame()
    if frame then
        return frame
    end

    frame = Theme.CreatePanel("ShinyNoMoreMainHudFrame", UIParent, HUD_WIDTH, 160, Theme.Colors.bg, Theme.Colors.gold, 1, {
        ornate = true,
        cornerSize = 15,
        shadowSize = 10,
    })
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if activeDB and activeDB.settings and activeDB.settings.hudLocked then
            return
        end
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveCurrentPosition()
    end)
    frame:Hide()

    -- Header bar
    local headerBand = Theme.CreateHeaderBand(frame, 26, Theme.Colors.gold)
    local header = CreateFrame("Button", nil, frame)
    header:SetSize(HUD_WIDTH, 26)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if activeDB and activeDB.settings and activeDB.settings.hudLocked then
            return
        end
        frame:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SaveCurrentPosition()
    end)
    header:SetScript("OnClick", function()
        if activeDB and SNO.DashboardFrame then
            SNO.DashboardFrame.Toggle(activeDB, "overview")
        end
    end)
    header:SetScript("OnEnter", function(self)
        if not GameTooltip or not activeDB then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(SNO.L.HUD_TOOLTIP_HEADER_TITLE, Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3])
        if SNO.FocusRpgEngine and activeDB.rpg then
            local rInfo = SNO.FocusRpgEngine.GetRankInfo(activeDB.rpg.focusXP or 0)
            GameTooltip:AddLine(SNO.Format("HUD_TOOLTIP_RANK", rInfo.rank, rInfo.rank, SNO.L[rInfo.key]), 1, 1, 1)
            if rInfo.isMax then
                GameTooltip:AddLine(SNO.Format("HUD_TOOLTIP_FXP_MAX", rInfo.focusXP), Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3])
            else
                GameTooltip:AddLine(SNO.Format("HUD_TOOLTIP_FXP", rInfo.focusXP, rInfo.nextMinXP), 0.85, 0.87, 0.92)
            end
            GameTooltip:AddLine(SNO.Format("HUD_TOOLTIP_STREAK", activeDB.rpg.streakDays or 0), Theme.Colors.emerald[1], Theme.Colors.emerald[2], Theme.Colors.emerald[3])
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(SNO.L.HUD_TOOLTIP_HINT, 0.68, 0.72, 0.78)
        GameTooltip:Show()
    end)
    header:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local icon = header:CreateTexture(nil, "OVERLAY")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", header, "LEFT", 8, 0)
    icon:SetTexture(Theme.Media.crestEmblem)

    ui.headerTitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.headerTitle:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    ui.headerTitle:SetJustifyH("LEFT")

    ui.btnCollapse = Theme.CreateStyledButton(nil, header, 18, 18, "-", "muted")
    ui.btnCollapse:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    ui.btnCollapse:SetScript("OnClick", function()
        if not activeDB or not activeDB.settings then return end
        activeDB.settings.hudCollapsed = not activeDB.settings.hudCollapsed
        MainHudFrame.Refresh(lastIdleInfo)
    end)

    ui.btnPin = Theme.CreateStyledButton(nil, header, 18, 18, "P", "muted")
    ui.btnPin:SetPoint("RIGHT", ui.btnCollapse, "LEFT", -4, 0)
    ui.btnPin:SetScript("OnClick", function()
        if not activeDB or not activeDB.settings then return end
        activeDB.settings.hudLocked = not activeDB.settings.hudLocked
        MainHudFrame.Refresh(lastIdleInfo)
    end)

    -- Body container
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -26)
    body:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -26)
    body:SetHeight(140)
    ui.body = body

    local dividerTop = Theme.CreateOrnateDivider(body, Theme.Colors.gold, HUD_WIDTH - 24)
    dividerTop:SetHeight(8)
    dividerTop:SetPoint("TOP", body, "TOP", 0, 3)

    -- Stage block
    ui.stageTitle = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.stageTitle:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -8)
    ui.stageTitle:SetJustifyH("LEFT")

    ui.stageEta = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.stageEta:SetPoint("TOPRIGHT", body, "TOPRIGHT", -12, -8)
    ui.stageEta:SetJustifyH("RIGHT")
    ui.stageEta:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    ui.stageBar = CreateThinBar(body, BAR_WIDTH, 11, Theme.Colors.gold)
    ui.stageBar:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -24)

    ui.stageTag = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.stageTag:SetPoint("TOPLEFT", ui.stageBar, "BOTTOMLEFT", 0, -4)
    ui.stageTag:SetJustifyH("LEFT")
    ui.stageTag:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)

    -- Profession rows
    ui.profRows = {
        CreateProfRow(body, -58),
        CreateProfRow(body, -90),
    }

    ui.profDebtText = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.profDebtText:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -120)
    ui.profDebtText:SetPoint("TOPRIGHT", body, "TOPRIGHT", -12, -120)
    ui.profDebtText:SetJustifyH("LEFT")
    ui.profDebtText:SetWordWrap(true)

    -- Conditional alert strip (Idle drift or Level-up critical profession alert)
    local alertStrip = Theme.CreatePanel(nil, body, BAR_WIDTH, 34, { 0.24, 0.08, 0.06, 0.96 }, Theme.Colors.amber, 1, {
        tile = false,
        gradientTop = { 0.34, 0.12, 0.06, 0.98 },
        gradientBottom = { 0.18, 0.05, 0.04, 0.98 },
    })
    local alertGlow = alertStrip:CreateTexture(nil, "BACKGROUND", nil, 0)
    alertGlow:SetTexture(Theme.Media.glowRadial)
    alertGlow:SetBlendMode("ADD")
    alertGlow:SetSize(BAR_WIDTH * 1.15, 68)
    alertGlow:SetPoint("CENTER", alertStrip, "CENTER", 0, 0)
    alertGlow:SetVertexColor(Theme.Colors.amber[1], Theme.Colors.amber[2], Theme.Colors.amber[3], 0.35)
    Theme.AddPulseAnimation(alertGlow, 0.10, 0.45, 1.8)
    alertStrip._snoGlow = alertGlow
    alertStrip:Hide()
    ui.alertStrip = alertStrip

    ui.alertText = alertStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.alertText:SetPoint("LEFT", alertStrip, "LEFT", 8, 0)
    ui.alertText:SetPoint("RIGHT", alertStrip, "RIGHT", -24, 0)
    ui.alertText:SetJustifyH("LEFT")
    ui.alertText:SetWordWrap(true)

    ui.alertDismiss = Theme.CreateStyledButton(nil, alertStrip, 16, 16, "x", "muted")
    ui.alertDismiss:SetPoint("TOPRIGHT", alertStrip, "TOPRIGHT", -4, -4)
    ui.alertDismiss:SetScript("OnClick", function()
        levelUpProfAlert = nil
        MainHudFrame.Refresh(lastIdleInfo)
    end)

    -- Daily session micro-goals block (Etappe 4)
    ui.goalsHeader = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.goalsHeader:SetJustifyH("LEFT")
    ui.goalsHeader:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
    ui.goalsHeader:Hide()

    ui.goalRows = {}
    for i = 1, 3 do
        local gr = CreateFrame("Frame", nil, body)
        gr:SetSize(BAR_WIDTH, 16)
        gr.left = gr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gr.left:SetPoint("LEFT", gr, "LEFT", 0, 0)
        gr.left:SetPoint("RIGHT", gr, "RIGHT", -64, 0)
        gr.left:SetJustifyH("LEFT")

        gr.right = gr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gr.right:SetPoint("RIGHT", gr, "RIGHT", 0, 0)
        gr.right:SetJustifyH("RIGHT")
        gr:Hide()
        ui.goalRows[i] = gr
    end

    ApplySavedPosition()
    return frame
end

function MainHudFrame.Refresh(idleInfo)
    if idleInfo ~= nil then
        lastIdleInfo = idleInfo
    end
    if not frame or not activeDB or not activeCharKey then
        return
    end
    local char = activeDB.characters and activeDB.characters[activeCharKey]
    if not char then
        return
    end

    local classHex = Theme.GetClassColorHex(char.classFile)
    local headerText = Theme.ColorText(char.name or activeCharKey, classHex) .. "  Lv " .. tostring(char.level or 1)
    if SNO.FocusRpgEngine and activeDB.rpg then
        local rInfo = SNO.FocusRpgEngine.GetRankInfo(activeDB.rpg.focusXP)
        local streak = activeDB.rpg.streakDays or 0
        headerText = Theme.ColorText("R" .. tostring(rInfo.rank), Theme.Hex.gold) .. " " .. headerText
        if streak > 0 then
            headerText = headerText .. " " .. Theme.ColorText(tostring(streak) .. SNO.L.HUD_STREAK_SHORT, Theme.Hex.emerald)
        end
    end
    ui.headerTitle:SetText(headerText)

    local isLocked = activeDB.settings and activeDB.settings.hudLocked
    if isLocked then
        Theme.ApplyBorder(ui.btnPin, Theme.Colors.gold, 1)
        ui.btnPin._snoLabel:SetTextColor(Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3], 1)
    else
        Theme.ApplyBorder(ui.btnPin, Theme.Colors.border, 1)
        ui.btnPin._snoLabel:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)
    end

    local isCollapsed = activeDB.settings and activeDB.settings.hudCollapsed
    if isCollapsed then
        ui.btnCollapse:SetText("+")
        ui.body:Hide()
        frame:SetHeight(26)
        return
    end
    ui.btnCollapse:SetText("-")
    ui.body:Show()

    -- Stage block
    local stage = SNO.ProfessionGuard.GetCurrentStage(char)
    local pct = math.floor(stage.progress * 100 + 0.5)
    ui.stageTitle:SetText(SNO.Format("HUD_STAGE_TITLE", stage.stageNumber, stage.stageStart, stage.stageTarget, pct))
    if stage.etaSeconds > 0 then
        ui.stageEta:SetText(SNO.Format("HUD_STAGE_ETA", Theme.FormatDuration(stage.etaSeconds)))
    else
        ui.stageEta:SetText("")
    end
    ui.stageBar:SetBar(stage.progress, Theme.Colors.gold)

    local tagStr = SNO.L[stage.tagKey] or ""
    local lastMilestone = math.floor((char.level or 1) / 5) * 5
    local msData = (lastMilestone >= 10 and char.milestones and char.milestones[lastMilestone]) or nil
    if msData then
        local mark = msData.cleanProfessionSync
            and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
            or Theme.ColorText("!", Theme.Hex.amber)
        tagStr = tagStr .. "  (" .. mark .. " Lv " .. tostring(lastMilestone) .. ")"
    end
    ui.stageTag:SetText(tagStr)

    -- Profession guard rows
    local eval = SNO.ProfessionGuard.EvaluateCharacterProfessions(char, activeDB.settings)
    local yCursor = -58
    for i = 1, 2 do
        local row = ui.profRows[i]
        local item = eval.items[i]
        if item then
            row._eval = item
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, yCursor)
            local color, hex = GetStatusColor(item.status)
            if item.icon then
                row.icon:SetTexture(item.icon)
                row.icon:Show()
                row.leftText:ClearAllPoints()
                row.leftText:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -1)
            else
                row.icon:Hide()
                row.leftText:ClearAllPoints()
                row.leftText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
            end
            row.leftText:SetText(item.name)
            local rightStr
            if item.lag > 0 then
                rightStr = string.format("%d/%d %s", item.skill, item.expectedSkill, Theme.ColorText("-" .. tostring(item.lag), hex))
            else
                rightStr = string.format("%d/%d %s", item.skill, item.expectedSkill, Theme.ColorText("OK", hex))
            end
            row.rightText:SetText(rightStr)
            row.bar:SetBar(item.barRatio, color)
            row.bar:SetTick(1, item.expectedRatio, { 1, 1, 1, 0.9 }, 2)
            if item.isCrafting then
                row.bar:SetTick(2, 0.50, Theme.Colors.arcane, 1)
                row.bar:SetTick(3, 0.75, Theme.Colors.arcane, 1)
                row.bar:SetTick(4, 1.00, Theme.Colors.arcane, 1)
            else
                row.bar:SetTick(2, nil)
                row.bar:SetTick(3, nil)
                row.bar:SetTick(4, nil)
            end
            row:Show()
            yCursor = yCursor - 31
        else
            row._eval = nil
            row:Hide()
        end
    end

    -- Missing slots or backtracking debt summary
    local debtParts = {}
    if eval.missingSlots > 0 then
        table.insert(debtParts, Theme.ColorText(SNO.Format("HUD_PROF_MISSING_SLOTS", eval.missingSlots), Theme.Hex.amber))
    end
    if eval.totalBacktrackMinutes > 0 then
        local _, debtHex = GetStatusColor(eval.worstStatus)
        table.insert(debtParts, Theme.ColorText(SNO.Format("HUD_PROF_BACKTRACK_DEBT", eval.totalBacktrackMinutes), debtHex))
    end
    if #debtParts > 0 then
        ui.profDebtText:ClearAllPoints()
        ui.profDebtText:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, yCursor)
        ui.profDebtText:SetPoint("TOPRIGHT", ui.body, "TOPRIGHT", -12, yCursor)
        ui.profDebtText:SetText(table.concat(debtParts, " · "))
        ui.profDebtText:Show()
        yCursor = yCursor - 20
    else
        ui.profDebtText:Hide()
    end

    -- Daily session micro-goals block
    if SNO.FocusRpgEngine and activeDB.rpg then
        local goals = SNO.FocusRpgEngine.EnsureDailySessionGoals(activeDB, char)
        if #goals > 0 then
            ui.goalsHeader:ClearAllPoints()
            ui.goalsHeader:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, yCursor - 4)
            ui.goalsHeader:SetText(SNO.L.HUD_GOALS_HEADER)
            ui.goalsHeader:Show()
            yCursor = yCursor - 20

            for i = 1, 3 do
                local gr = ui.goalRows[i]
                local g = goals[i]
                if g then
                    local mark = g.completed
                        and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t "
                        or "[ ] "
                    local labelText = ""
                    local progText = ""
                    if g.kind == "XP_PCT" then
                        labelText = SNO.Format("GOAL_XP_SHORT", g.target)
                        progText = string.format("%d%%", math.floor((g.progress or 0) + 0.5))
                    elseif g.kind == "PROF_PTS" then
                        local pLabel = (g.profName and g.profName ~= "") and g.profName or SNO.L.GOAL_ANY_PROF
                        labelText = SNO.Format("GOAL_PROF_SHORT", g.target, pLabel)
                        progText = string.format("%d/%d", math.floor(g.progress or 0), g.target)
                    else
                        local targetMins = math.floor(g.target / 60)
                        local progMins = math.floor((g.progress or 0) / 60)
                        labelText = SNO.Format("GOAL_FOCUS_SHORT", targetMins)
                        progText = string.format("%d/%dm", progMins, targetMins)
                    end

                    gr.left:SetText(mark .. labelText)
                    if g.completed then
                        gr.left:SetTextColor(Theme.Colors.emerald[1], Theme.Colors.emerald[2], Theme.Colors.emerald[3], 1)
                        gr.right:SetText(Theme.ColorText("+" .. tostring(g.rewardXP or 60), Theme.Hex.emerald))
                    else
                        gr.left:SetTextColor(Theme.Colors.text[1], Theme.Colors.text[2], Theme.Colors.text[3], 1)
                        gr.right:SetText(Theme.ColorText(progText, Theme.Hex.muted))
                    end
                    gr:ClearAllPoints()
                    gr:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, yCursor)
                    gr:Show()
                    yCursor = yCursor - 17
                else
                    gr:Hide()
                end
            end
            yCursor = yCursor - 4
        else
            ui.goalsHeader:Hide()
            for i = 1, 3 do ui.goalRows[i]:Hide() end
        end
    else
        ui.goalsHeader:Hide()
        for i = 1, 3 do ui.goalRows[i]:Hide() end
    end

    -- Conditional alert strip
    local showIdleAlert = (lastIdleInfo and lastIdleInfo.status == "IDLE_DRIFT")
    if showIdleAlert then
        local mins = math.max(1, math.floor((lastIdleInfo.idleSeconds or 0) / 60))
        local zone = (lastIdleInfo.zone and lastIdleInfo.zone ~= "") and lastIdleInfo.zone or SNO.L.ZONE_UNKNOWN
        Theme.ApplyBorder(ui.alertStrip, Theme.Colors.amber, 1)
        if ui.alertStrip._snoGlow then
            ui.alertStrip._snoGlow:SetVertexColor(Theme.Colors.amber[1], Theme.Colors.amber[2], Theme.Colors.amber[3], 0.38)
        end
        ui.alertText:SetText(SNO.Format("HUD_ALERT_IDLE", mins, zone))
        ui.alertText:SetTextColor(1.0, 0.90, 0.68, 1)
        ui.alertDismiss:Hide()
        ui.alertStrip:ClearAllPoints()
        ui.alertStrip:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, yCursor - 4)
        ui.alertStrip:Show()
        yCursor = yCursor - 42
    elseif levelUpProfAlert then
        Theme.ApplyBorder(ui.alertStrip, Theme.Colors.crimson, 1)
        if ui.alertStrip._snoGlow then
            ui.alertStrip._snoGlow:SetVertexColor(Theme.Colors.crimson[1], Theme.Colors.crimson[2], Theme.Colors.crimson[3], 0.44)
        end
        ui.alertText:SetText(SNO.Format("HUD_ALERT_PROF_LEVELUP", levelUpProfAlert))
        ui.alertText:SetTextColor(1.0, 0.85, 0.85, 1)
        ui.alertDismiss:Show()
        ui.alertStrip:ClearAllPoints()
        ui.alertStrip:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, yCursor - 4)
        ui.alertStrip:Show()
        yCursor = yCursor - 42
    else
        ui.alertStrip:Hide()
    end

    local bodyHeight = math.max(60, (-yCursor) + 10)
    ui.body:SetHeight(bodyHeight)
    frame:SetHeight(26 + bodyHeight)
end

function MainHudFrame.Show(db, charKey)
    activeDB = db or _G.ShinyNoMoreDB
    activeCharKey = charKey
    local f = BuildFrame()
    ApplySavedPosition()
    MainHudFrame.Refresh(lastIdleInfo)
    f:Show()
end

function MainHudFrame.Hide()
    if frame then
        frame:Hide()
    end
end

function MainHudFrame.ShowLevelUpProfAlert(backtrackMins)
    levelUpProfAlert = math.max(1, math.floor(tonumber(backtrackMins) or 1))
    if frame and frame:IsShown() then
        MainHudFrame.Refresh(lastIdleInfo)
    end
end

function MainHudFrame.ResetPosition(db)
    activeDB = db or activeDB or _G.ShinyNoMoreDB
    if activeDB and activeDB.settings then
        activeDB.settings.hudPosition = { point = "TOPRIGHT", x = -40, y = -220 }
        activeDB.settings.hudCollapsed = false
        activeDB.settings.hudVisible = true
    end
    if frame then
        ApplySavedPosition()
        MainHudFrame.Refresh(lastIdleInfo)
        frame:Show()
    end
end

function MainHudFrame.IsShown()
    return frame and frame:IsShown() or false
end
