local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = {}
SNO.Theme = Theme

Theme.Media = {
    obsidianTile = "Interface\\AddOns\\ShinyNoMore\\Media\\obsidian_tile.tga",
    barGloss = "Interface\\AddOns\\ShinyNoMore\\Media\\bar_gloss.tga",
    ghostStripes = "Interface\\AddOns\\ShinyNoMore\\Media\\ghost_stripes.tga",
    cornerFiligree = "Interface\\AddOns\\ShinyNoMore\\Media\\corner_filigree.tga",
    crestEmblem = "Interface\\AddOns\\ShinyNoMore\\Media\\crest_emblem.tga",
    iconFrame = "Interface\\AddOns\\ShinyNoMore\\Media\\icon_frame.tga",
    glowRadial = "Interface\\AddOns\\ShinyNoMore\\Media\\glow_radial.tga",
    dividerOrnate = "Interface\\AddOns\\ShinyNoMore\\Media\\divider_ornate.tga",
    shadowEdge = "Interface\\AddOns\\ShinyNoMore\\Media\\shadow_edge.tga",
}

Theme.Colors = {
    bg = { 0.067, 0.075, 0.098, 0.96 },        -- Obsidian #111319
    bgDeep = { 0.025, 0.029, 0.042, 0.95 },    -- Fullscreen dimmer
    card = { 0.098, 0.114, 0.153, 0.96 },      -- Card #191D27
    border = { 0.30, 0.33, 0.40, 1.0 },
    gold = { 0.910, 0.729, 0.302, 1.0 },       -- #E8BA4D
    goldDim = { 0.56, 0.43, 0.18, 1.0 },
    violet = { 0.565, 0.435, 1.000, 1.0 },     -- #906FFF
    emerald = { 0.243, 0.788, 0.494, 1.0 },    -- #3EC97E
    arcane = { 0.320, 0.780, 0.980, 1.0 },     -- #52C7FA
    amber = { 0.925, 0.616, 0.240, 1.0 },      -- #EC9D3D
    crimson = { 0.870, 0.282, 0.282, 1.0 },    -- #DE4848
    text = { 0.94, 0.94, 0.96, 1.0 },
    textMuted = { 0.67, 0.71, 0.78, 1.0 },
}

Theme.Hex = {
    gold = "E8BA4D",
    violet = "906FFF",
    emerald = "3EC97E",
    arcane = "52C7FA",
    amber = "EC9D3D",
    crimson = "DE4848",
    muted = "ABB5C7",
}

local SOLID_TEXTURE = "Interface\\Buttons\\WHITE8x8"
local CLASS_ICON_ATLAS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local function ClampColor(v)
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

function Theme.ApplyGradient(tex, orientation, minColor, maxColor)
    if not tex or type(tex.SetGradient) ~= "function" then
        return
    end
    local r1, g1, b1, a1 = minColor[1] or 0, minColor[2] or 0, minColor[3] or 0, minColor[4] or 1
    local r2, g2, b2, a2 = maxColor[1] or 0, maxColor[2] or 0, maxColor[3] or 0, maxColor[4] or 1
    if type(CreateColor) == "function" then
        pcall(tex.SetGradient, tex, orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    else
        pcall(tex.SetVertexColor, tex, r2, g2, b2, a2)
    end
end

function Theme.ApplyBorder(frame, color, thickness)
    local c = color or Theme.Colors.border
    local t = thickness or 1

    frame._snoBorders = frame._snoBorders or {}
    local function MakeEdge(key)
        local tex = frame._snoBorders[key]
        if not tex then
            tex = frame:CreateTexture(nil, "BORDER", nil, 2)
            tex:SetTexture(SOLID_TEXTURE)
            frame._snoBorders[key] = tex
        end
        tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        return tex
    end

    local top = MakeEdge("top")
    top:ClearAllPoints()
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(t)

    local bottom = MakeEdge("bottom")
    bottom:ClearAllPoints()
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(t)

    local left = MakeEdge("left")
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -t)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, t)
    left:SetWidth(t)

    local right = MakeEdge("right")
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -t)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, t)
    right:SetWidth(t)
end

function Theme.ApplyDropShadow(frame, size)
    local s = size or 12
    frame._snoShadows = frame._snoShadows or {}
    local function MakeShadow(key)
        local tex = frame._snoShadows[key]
        if not tex then
            tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
            tex:SetTexture(Theme.Media.shadowEdge)
            frame._snoShadows[key] = tex
        end
        tex:SetVertexColor(0, 0, 0, 1)
        return tex
    end

    local top = MakeShadow("top")
    top:SetTexCoord(0, 1, 1, 0)
    top:ClearAllPoints()
    top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -s * 0.25, 0)
    top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", s * 0.25, 0)
    top:SetHeight(s)

    local bottom = MakeShadow("bottom")
    bottom:SetTexCoord(0, 1, 0, 1)
    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -s * 0.25, 0)
    bottom:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", s * 0.25, 0)
    bottom:SetHeight(s)

    local left = MakeShadow("left")
    left:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    left:ClearAllPoints()
    left:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, s * 0.25)
    left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, -s * 0.25)
    left:SetWidth(s)

    local right = MakeShadow("right")
    right:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, s * 0.25)
    right:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, -s * 0.25)
    right:SetWidth(s)
end

function Theme.ApplyFiligreeCorners(frame, color, size)
    local c = color or Theme.Colors.gold
    local s = size or 26
    frame._snoCorners = frame._snoCorners or {}

    local defs = {
        { key = "tl", point = "TOPLEFT", ox = -2, oy = 2, coords = { 0, 1, 0, 1 } },
        { key = "tr", point = "TOPRIGHT", ox = 2, oy = 2, coords = { 1, 0, 0, 1 } },
        { key = "bl", point = "BOTTOMLEFT", ox = -2, oy = -2, coords = { 0, 1, 1, 0 } },
        { key = "br", point = "BOTTOMRIGHT", ox = 2, oy = -2, coords = { 1, 0, 1, 0 } },
    }
    for i = 1, #defs do
        local d = defs[i]
        local tex = frame._snoCorners[d.key]
        if not tex then
            tex = frame:CreateTexture(nil, "OVERLAY", nil, 7)
            tex:SetTexture(Theme.Media.cornerFiligree)
            frame._snoCorners[d.key] = tex
        end
        tex:SetSize(s, s)
        tex:ClearAllPoints()
        tex:SetPoint(d.point, frame, d.point, d.ox, d.oy)
        tex:SetTexCoord(d.coords[1], d.coords[2], d.coords[3], d.coords[4])
        tex:SetVertexColor(c[1], c[2], c[3], c[4] or 0.96)
        tex:Show()
    end
end

function Theme.ApplySolidBackground(frame, bgColor, borderColor, borderThickness, opts)
    local bg = bgColor or Theme.Colors.bg
    local options = opts or {}

    if not frame._snoBg then
        frame._snoBg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        frame._snoBg:SetTexture(SOLID_TEXTURE)
        frame._snoBg:SetAllPoints(frame)
    end
    local topCol = options.gradientTop or {
        ClampColor(bg[1] * 1.38 + 0.015),
        ClampColor(bg[2] * 1.38 + 0.018),
        ClampColor(bg[3] * 1.38 + 0.025),
        bg[4] or 0.96,
    }
    local botCol = options.gradientBottom or {
        ClampColor(bg[1] * 0.72),
        ClampColor(bg[2] * 0.72),
        ClampColor(bg[3] * 0.76),
        bg[4] or 0.96,
    }
    frame._snoBg:SetVertexColor(1, 1, 1, 1)
    Theme.ApplyGradient(frame._snoBg, "VERTICAL", botCol, topCol)

    if options.tile ~= false then
        if not frame._snoTile then
            frame._snoTile = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
            local ok = pcall(frame._snoTile.SetTexture, frame._snoTile, Theme.Media.obsidianTile, "REPEAT", "REPEAT")
            if not ok then
                frame._snoTile:SetTexture(Theme.Media.obsidianTile)
            end
            if type(frame._snoTile.SetHorizTile) == "function" then
                frame._snoTile:SetHorizTile(true)
                frame._snoTile:SetVertTile(true)
            end
            frame._snoTile:SetAllPoints(frame)
        end
        frame._snoTile:SetVertexColor(1, 1, 1, options.tileAlpha or 0.14)
        frame._snoTile:Show()
    elseif frame._snoTile then
        frame._snoTile:Hide()
    end

    if not frame._snoTopSheen then
        frame._snoTopSheen = frame:CreateTexture(nil, "BORDER", nil, 1)
        frame._snoTopSheen:SetTexture(SOLID_TEXTURE)
        frame._snoTopSheen:SetHeight(1)
        frame._snoTopSheen:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        frame._snoTopSheen:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    end
    frame._snoTopSheen:SetVertexColor(1, 1, 1, 0.11)

    if borderColor ~= false then
        Theme.ApplyBorder(frame, borderColor or Theme.Colors.border, borderThickness or 1)
    end

    if options.ornate then
        Theme.ApplyDropShadow(frame, options.shadowSize or 14)
        Theme.ApplyFiligreeCorners(frame, borderColor or Theme.Colors.gold, options.cornerSize or 28)
    elseif options.shadow then
        Theme.ApplyDropShadow(frame, options.shadowSize or 10)
    end
end

function Theme.CreatePanel(name, parent, width, height, bgColor, borderColor, borderThickness, opts)
    local frame = CreateFrame("Frame", name, parent or UIParent)
    if width and height then
        frame:SetSize(width, height)
    end
    Theme.ApplySolidBackground(frame, bgColor or Theme.Colors.bg, borderColor or Theme.Colors.border, borderThickness or 1, opts)
    return frame
end

function Theme.CreateOrnateDivider(parent, color, width)
    local c = color or Theme.Colors.gold
    local tex = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    tex:SetTexture(Theme.Media.dividerOrnate)
    tex:SetHeight(14)
    if width then
        tex:SetWidth(width)
    end
    tex:SetVertexColor(c[1], c[2], c[3], c[4] or 0.92)
    return tex
end

function Theme.CreateHeaderBand(parent, height, accentColor)
    local ac = accentColor or Theme.Colors.gold
    local band = CreateFrame("Frame", nil, parent)
    band:SetHeight(height or 50)
    band:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)

    local bg = band:CreateTexture(nil, "BACKGROUND", nil, -5)
    bg:SetTexture(SOLID_TEXTURE)
    bg:SetAllPoints(band)
    Theme.ApplyGradient(
        bg,
        "VERTICAL",
        { ac[1] * 0.04, ac[2] * 0.04, ac[3] * 0.05, 0.12 },
        { ac[1] * 0.24, ac[2] * 0.18, ac[3] * 0.12, 0.50 }
    )

    local glow = band:CreateTexture(nil, "BACKGROUND", nil, -4)
    glow:SetTexture(Theme.Media.glowRadial)
    glow:SetBlendMode("ADD")
    glow:SetSize(220, height * 2.2)
    glow:SetPoint("LEFT", band, "LEFT", -30, 0)
    glow:SetVertexColor(ac[1], ac[2], ac[3], 0.20)
    band._snoGlow = glow

    local line = band:CreateTexture(nil, "BORDER", nil, 2)
    line:SetTexture(SOLID_TEXTURE)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", 6, 0)
    line:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -6, 0)
    line:SetVertexColor(ac[1], ac[2], ac[3], 0.40)

    return band
end

function Theme.AddPulseAnimation(region, minAlpha, maxAlpha, duration)
    if not region or type(region.CreateAnimationGroup) ~= "function" then
        return nil
    end
    local ag = region:CreateAnimationGroup()
    ag:SetLooping("REPEAT")

    local lo = minAlpha or 0.18
    local hi = maxAlpha or 0.62
    local half = (duration or 2.2) / 2

    local fadeIn = ag:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(lo)
    fadeIn:SetToAlpha(hi)
    fadeIn:SetDuration(half)
    fadeIn:SetSmoothing("IN_OUT")
    fadeIn:SetOrder(1)

    local fadeOut = ag:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(hi)
    fadeOut:SetToAlpha(lo)
    fadeOut:SetDuration(half)
    fadeOut:SetSmoothing("IN_OUT")
    fadeOut:SetOrder(2)

    region:SetAlpha(lo)
    ag:Play()
    region._snoPulse = ag
    return ag
end

function Theme.CreateFramedIcon(parent, size, texturePath, borderColor, withGlow)
    local s = size or 36
    local bc = borderColor or Theme.Colors.gold
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(s, s)

    if withGlow then
        local glow = holder:CreateTexture(nil, "BACKGROUND", nil, 0)
        glow:SetTexture(Theme.Media.glowRadial)
        glow:SetBlendMode("ADD")
        glow:SetSize(s * 2.1, s * 2.1)
        glow:SetPoint("CENTER", holder, "CENTER", 0, 0)
        glow:SetVertexColor(bc[1], bc[2], bc[3], 0.45)
        holder.glow = glow
    end

    local pad = math.max(2, math.floor(s * 0.08 + 0.5))
    local icon = holder:CreateTexture(nil, "ARTWORK", nil, 1)
    icon:SetPoint("TOPLEFT", holder, "TOPLEFT", pad, -pad)
    icon:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -pad, pad)
    icon:SetTexture(texturePath or Theme.Media.crestEmblem)
    if texturePath and texturePath ~= Theme.Media.crestEmblem then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        icon:SetTexCoord(0, 1, 0, 1)
    end
    holder.icon = icon

    local border = holder:CreateTexture(nil, "OVERLAY", nil, 3)
    border:SetTexture(Theme.Media.iconFrame)
    border:SetAllPoints(holder)
    border:SetVertexColor(bc[1], bc[2], bc[3], 1)
    holder.border = border

    function holder:SetIcon(path, texCoords)
        self.icon:SetTexture(path or Theme.Media.crestEmblem)
        if texCoords then
            self.icon:SetTexCoord(texCoords[1], texCoords[2], texCoords[3], texCoords[4])
        elseif path and path ~= Theme.Media.crestEmblem then
            self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            self.icon:SetTexCoord(0, 1, 0, 1)
        end
    end

    function holder:SetBorderColor(c)
        local col = c or Theme.Colors.gold
        self.border:SetVertexColor(col[1], col[2], col[3], col[4] or 1)
        if self.glow then
            self.glow:SetVertexColor(col[1], col[2], col[3], 0.45)
        end
    end

    function holder:SetDesaturated(desat)
        if type(self.icon.SetDesaturated) == "function" then
            self.icon:SetDesaturated(desat and true or false)
        end
        if type(self.border.SetDesaturated) == "function" then
            self.border:SetDesaturated(desat and true or false)
        end
    end

    function holder:SetGlowVisible(visible)
        if self.glow then
            if visible then
                self.glow:Show()
            else
                self.glow:Hide()
            end
        end
    end

    return holder
end

function Theme.CreateClassIcon(parent, size, classFile, borderColor)
    local holder = Theme.CreateFramedIcon(parent, size, Theme.Media.crestEmblem, borderColor or Theme.Colors.gold, false)
    function holder:SetClass(cf)
        local coords = cf and type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[cf] or nil
        if coords then
            self.icon:SetTexture(CLASS_ICON_ATLAS)
            self.icon:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
        else
            self.icon:SetTexture(Theme.Media.crestEmblem)
            self.icon:SetTexCoord(0, 1, 0, 1)
        end
    end
    holder:SetClass(classFile)
    return holder
end

local BUTTON_STYLES = {
    gold = {
        bgTop = { 0.72, 0.52, 0.14, 0.98 },
        bgBot = { 0.36, 0.24, 0.06, 0.98 },
        hoverTop = { 0.92, 0.68, 0.20, 1.0 },
        hoverBot = { 0.48, 0.33, 0.08, 1.0 },
        disabledTop = { 0.19, 0.20, 0.24, 0.85 },
        disabledBot = { 0.12, 0.13, 0.16, 0.85 },
        border = Theme.Colors.gold,
        text = { 1.0, 0.96, 0.82, 1.0 },
    },
    crimson = {
        bgTop = { 0.68, 0.17, 0.17, 0.98 },
        bgBot = { 0.34, 0.07, 0.07, 0.98 },
        hoverTop = { 0.88, 0.24, 0.22, 1.0 },
        hoverBot = { 0.48, 0.10, 0.10, 1.0 },
        disabledTop = { 0.19, 0.20, 0.24, 0.85 },
        disabledBot = { 0.12, 0.13, 0.16, 0.85 },
        border = Theme.Colors.crimson,
        text = { 1.0, 0.93, 0.93, 1.0 },
    },
    muted = {
        bgTop = { 0.22, 0.25, 0.32, 0.96 },
        bgBot = { 0.11, 0.13, 0.17, 0.96 },
        hoverTop = { 0.31, 0.35, 0.44, 1.0 },
        hoverBot = { 0.16, 0.19, 0.25, 1.0 },
        disabledTop = { 0.14, 0.15, 0.19, 0.75 },
        disabledBot = { 0.09, 0.10, 0.13, 0.75 },
        border = Theme.Colors.border,
        text = Theme.Colors.text,
    },
}

function Theme.CreateStyledButton(name, parent, width, height, label, styleKey, secureTemplate)
    local style = BUTTON_STYLES[styleKey or "muted"] or BUTTON_STYLES.muted
    local btn
    if secureTemplate then
        btn = CreateFrame("Button", name, parent, secureTemplate)
    else
        btn = CreateFrame("Button", name, parent)
    end
    btn:SetSize(width, height)
    btn:EnableMouse(true)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(Theme.Media.barGloss)
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(1, 1, 1, 1)
    Theme.ApplyGradient(bg, "VERTICAL", style.bgBot, style.bgTop)
    btn._snoBtnBg = bg
    btn._snoStyle = style

    local topSheen = btn:CreateTexture(nil, "BORDER", nil, 1)
    topSheen:SetTexture(SOLID_TEXTURE)
    topSheen:SetHeight(1)
    topSheen:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    topSheen:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    topSheen:SetVertexColor(1, 1, 1, 0.22)
    btn._snoTopSheen = topSheen

    Theme.ApplyBorder(btn, style.border, 1)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label or "")
    fs:SetTextColor(style.text[1], style.text[2], style.text[3], style.text[4])
    btn:SetFontString(fs)
    btn._snoLabel = fs

    btn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            Theme.ApplyGradient(self._snoBtnBg, "VERTICAL", style.hoverBot, style.hoverTop)
            self._snoTopSheen:SetVertexColor(1, 0.96, 0.85, 0.42)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if self:IsEnabled() then
            Theme.ApplyGradient(self._snoBtnBg, "VERTICAL", style.bgBot, style.bgTop)
            self._snoTopSheen:SetVertexColor(1, 1, 1, 0.22)
        else
            Theme.ApplyGradient(self._snoBtnBg, "VERTICAL", style.disabledBot, style.disabledTop)
            self._snoTopSheen:SetVertexColor(1, 1, 1, 0.05)
        end
    end)

    btn.SetVisualEnabled = function(self, enabled)
        if enabled then
            self:Enable()
            Theme.ApplyGradient(self._snoBtnBg, "VERTICAL", style.bgBot, style.bgTop)
            self._snoTopSheen:SetVertexColor(1, 1, 1, 0.22)
            Theme.ApplyBorder(self, style.border, 1)
            self._snoLabel:SetTextColor(style.text[1], style.text[2], style.text[3], 1.0)
        else
            self:Disable()
            Theme.ApplyGradient(self._snoBtnBg, "VERTICAL", style.disabledBot, style.disabledTop)
            self._snoTopSheen:SetVertexColor(1, 1, 1, 0.05)
            Theme.ApplyBorder(self, Theme.Colors.border, 1)
            self._snoLabel:SetTextColor(0.50, 0.52, 0.58, 1.0)
        end
    end

    return btn
end

function Theme.CreateCheckbox(parent, labelText, initialChecked, onChange)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetChecked(initialChecked and true or false)

    local label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    label:SetJustifyH("LEFT")
    label:SetText(labelText or "")
    cb._snoLabel = label

    cb:SetScript("OnClick", function(self)
        if type(onChange) == "function" then
            onChange(self:GetChecked() and true or false)
        end
    end)

    return cb
end

function Theme.FormatDuration(seconds)
    local secs = tonumber(seconds)
    if not secs or secs < 0 then
        return SNO.L.DURATION_UNKNOWN
    end
    secs = math.floor(secs)
    if secs < 60 then
        return SNO.L.DURATION_LESS_THAN_MIN
    end
    local days = math.floor(secs / 86400)
    local hours = math.floor((secs - (days * 86400)) / 3600)
    local mins = math.floor((secs % 3600) / 60)

    if days > 0 then
        return SNO.Format("DURATION_DAYS_HOURS", days, hours)
    end
    if hours > 0 then
        return SNO.Format("DURATION_HOURS_MINS", hours, mins)
    end
    return SNO.Format("DURATION_MINS", mins)
end

function Theme.GetClassColorHex(classFile)
    if classFile and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        local r = math.floor((c.r or 1) * 255 + 0.5)
        local g = math.floor((c.g or 1) * 255 + 0.5)
        local b = math.floor((c.b or 1) * 255 + 0.5)
        return string.format("%02X%02X%02X", r, g, b)
    end
    return Theme.Hex.gold
end

function Theme.ColorText(text, hex)
    return "|cFF" .. (hex or Theme.Hex.gold) .. tostring(text or "") .. "|r"
end
