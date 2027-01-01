local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local GhostBarWidget = {}
SNO.GhostBarWidget = GhostBarWidget

local SOLID_TEXTURE = "Interface\\Buttons\\WHITE8x8"

local function Clamp01(v)
    local n = tonumber(v) or 0
    if n < 0 then return 0 end
    if n > 1 then return 1 end
    return n
end

function GhostBarWidget.Create(parent, width, barHeight, opts)
    local options = opts or {}
    local totalWidth = width or 400
    local h = barHeight or 16
    local showIcon = options.showIcon and true or false
    local leftOffset = showIcon and (h + 22) or 0
    local containerHeight = math.max(h + 18, showIcon and (h + 18) or 0)

    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(totalWidth, containerHeight)

    local iconHolder = nil
    if showIcon then
        iconHolder = Theme.CreateFramedIcon(container, h + 14, Theme.Media.crestEmblem, Theme.Colors.gold, false)
        iconHolder:SetPoint("LEFT", container, "LEFT", 0, -1)
    end

    local leftLabel = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    leftLabel:SetPoint("TOPLEFT", container, "TOPLEFT", leftOffset, 0)
    leftLabel:SetJustifyH("LEFT")
    leftLabel:SetTextColor(Theme.Colors.text[1], Theme.Colors.text[2], Theme.Colors.text[3], 1)

    local rightLabel = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightLabel:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
    rightLabel:SetJustifyH("RIGHT")
    rightLabel:SetTextColor(Theme.Colors.textMuted[1], Theme.Colors.textMuted[2], Theme.Colors.textMuted[3], 1)

    local trackWidth = math.max(20, totalWidth - leftOffset)
    local track = CreateFrame("Frame", nil, container)
    track:SetSize(trackWidth, h)
    track:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", leftOffset, 0)
    track:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
    Theme.ApplySolidBackground(track, { 0.035, 0.042, 0.058, 0.98 }, Theme.Colors.border, 1, {
        tile = false,
        gradientTop = { 0.025, 0.030, 0.044, 0.98 },
        gradientBottom = { 0.068, 0.078, 0.105, 0.98 },
    })

    local innerPad = 1
    local usableWidth = math.max(1, trackWidth - (innerPad * 2))

    -- Subtle inner top shadow for recessed RPG trough depth
    local troughShadow = track:CreateTexture(nil, "BACKGROUND", nil, 0)
    troughShadow:SetTexture(SOLID_TEXTURE)
    troughShadow:SetHeight(math.max(2, math.floor(h * 0.28)))
    troughShadow:SetPoint("TOPLEFT", track, "TOPLEFT", innerPad, -innerPad)
    troughShadow:SetPoint("TOPRIGHT", track, "TOPRIGHT", -innerPad, -innerPad)
    troughShadow:SetVertexColor(0, 0, 0, 0.36)

    -- Ghost fill layer (spectral violet gloss + diagonal hatched stripes)
    local ghostFill = track:CreateTexture(nil, "ARTWORK", nil, 0)
    ghostFill:SetTexture(Theme.Media.barGloss)
    ghostFill:SetPoint("TOPLEFT", track, "TOPLEFT", innerPad, -innerPad)
    ghostFill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", innerPad, innerPad)
    ghostFill:SetVertexColor(Theme.Colors.violet[1], Theme.Colors.violet[2], Theme.Colors.violet[3], 0.62)
    ghostFill:Hide()

    local ghostStripes = track:CreateTexture(nil, "ARTWORK", nil, 1)
    local tileOk = pcall(ghostStripes.SetTexture, ghostStripes, Theme.Media.ghostStripes, "REPEAT", "REPEAT")
    if not tileOk then
        ghostStripes:SetTexture(Theme.Media.ghostStripes)
    end
    if type(ghostStripes.SetHorizTile) == "function" then
        ghostStripes:SetHorizTile(true)
        ghostStripes:SetVertTile(true)
    end
    ghostStripes:SetPoint("TOPLEFT", ghostFill, "TOPLEFT", 0, 0)
    ghostStripes:SetPoint("BOTTOMRIGHT", ghostFill, "BOTTOMRIGHT", 0, 0)
    ghostStripes:SetVertexColor(0.84, 0.76, 1.0, 0.42)
    ghostStripes:Hide()

    local ghostCap = track:CreateTexture(nil, "ARTWORK", nil, 2)
    ghostCap:SetTexture(SOLID_TEXTURE)
    ghostCap:SetWidth(2)
    ghostCap:SetPoint("TOP", ghostFill, "TOPRIGHT", 0, 0)
    ghostCap:SetPoint("BOTTOM", ghostFill, "BOTTOMRIGHT", 0, 0)
    ghostCap:SetVertexColor(0.82, 0.74, 1.0, 0.98)
    ghostCap:Hide()

    -- Actual fill layer (glossy metallic RPG bar above ghost layer)
    local defaultActual = options.actualColor or Theme.Colors.gold
    local actualFill = track:CreateTexture(nil, "ARTWORK", nil, 3)
    actualFill:SetTexture(Theme.Media.barGloss)
    actualFill:SetPoint("TOPLEFT", track, "TOPLEFT", innerPad, -innerPad)
    actualFill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", innerPad, innerPad)
    actualFill:SetVertexColor(defaultActual[1], defaultActual[2], defaultActual[3], 0.98)
    actualFill:Hide()

    local actualCap = track:CreateTexture(nil, "ARTWORK", nil, 4)
    actualCap:SetTexture(SOLID_TEXTURE)
    actualCap:SetWidth(2)
    actualCap:SetPoint("TOP", actualFill, "TOPRIGHT", 0, 0)
    actualCap:SetPoint("BOTTOM", actualFill, "BOTTOMRIGHT", 0, 0)
    actualCap:SetVertexColor(1.0, 0.97, 0.86, 0.98)
    actualCap:Hide()

    local markerTextures = {}

    container._snoTrack = track
    container._snoLeft = leftLabel
    container._snoRight = rightLabel
    container._snoUsableWidth = usableWidth
    container._snoIconHolder = iconHolder

    function container:SetIcon(texturePath)
        if self._snoIconHolder then
            self._snoIconHolder:SetIcon(texturePath or Theme.Media.crestEmblem)
        end
    end

    function container:SetMarkers(ratios, color)
        for i = 1, #markerTextures do
            markerTextures[i].line:Hide()
            markerTextures[i].halo:Hide()
        end
        if type(ratios) ~= "table" then
            return
        end
        local c = color or Theme.Colors.arcane
        local w = self._snoUsableWidth
        for i = 1, #ratios do
            local r = Clamp01(ratios[i])
            local m = markerTextures[i]
            if not m then
                local halo = track:CreateTexture(nil, "OVERLAY", nil, 4)
                halo:SetTexture(SOLID_TEXTURE)
                halo:SetWidth(4)
                local line = track:CreateTexture(nil, "OVERLAY", nil, 5)
                line:SetTexture(SOLID_TEXTURE)
                line:SetWidth(2)
                m = { halo = halo, line = line }
                markerTextures[i] = m
            end
            local xOffset = innerPad + math.floor(r * w + 0.5)
            if xOffset >= innerPad + w then
                xOffset = innerPad + w - 1
            end
            m.halo:ClearAllPoints()
            m.halo:SetPoint("TOPLEFT", track, "TOPLEFT", xOffset - 1, -innerPad)
            m.halo:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", xOffset - 1, innerPad)
            m.halo:SetVertexColor(c[1], c[2], c[3], 0.28)
            m.halo:Show()

            m.line:ClearAllPoints()
            m.line:SetPoint("TOPLEFT", track, "TOPLEFT", xOffset, -innerPad)
            m.line:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", xOffset, innerPad)
            m.line:SetVertexColor(c[1], c[2], c[3], c[4] or 0.96)
            m.line:Show()
        end
    end

    function container:SetValues(actualRatio, ghostRatio, leftText, rightText, actualColor)
        local aRatio = Clamp01(actualRatio)
        local gRatio = Clamp01(ghostRatio)
        if gRatio < aRatio then
            gRatio = aRatio
        end

        if leftText ~= nil then
            leftLabel:SetText(leftText)
        end
        if rightText ~= nil then
            rightLabel:SetText(rightText)
        end

        local ac = actualColor or defaultActual
        actualFill:SetVertexColor(ac[1], ac[2], ac[3], 0.98)

        local w = self._snoUsableWidth
        if gRatio > 0.001 then
            local gW = math.max(1, math.floor(gRatio * w + 0.5))
            ghostFill:SetWidth(gW)
            ghostStripes:SetTexCoord(0, math.max(1, gW / 24), 0, 1)
            ghostFill:Show()
            ghostStripes:Show()
            ghostCap:Show()
        else
            ghostFill:Hide()
            ghostStripes:Hide()
            ghostCap:Hide()
        end

        if aRatio > 0.001 then
            actualFill:SetWidth(math.max(1, math.floor(aRatio * w + 0.5)))
            actualFill:Show()
            actualCap:Show()
        else
            actualFill:Hide()
            actualCap:Hide()
        end
    end

    return container
end
