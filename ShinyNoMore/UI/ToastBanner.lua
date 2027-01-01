local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local ToastBanner = {}
SNO.ToastBanner = ToastBanner

local STYLE_COLORS = {
    gold = { bg = { 0.14, 0.11, 0.05, 0.96 }, border = Theme.Colors.gold, title = Theme.Colors.gold },
    emerald = { bg = { 0.05, 0.14, 0.09, 0.96 }, border = Theme.Colors.emerald, title = Theme.Colors.emerald },
    amber = { bg = { 0.18, 0.12, 0.04, 0.96 }, border = Theme.Colors.amber, title = Theme.Colors.amber },
    crimson = { bg = { 0.20, 0.06, 0.06, 0.96 }, border = Theme.Colors.crimson, title = Theme.Colors.crimson },
}

local FADE_IN = 0.25
local HOLD = 3.6
local FADE_OUT = 0.5
local TOTAL_TIME = FADE_IN + HOLD + FADE_OUT

local frame = nil
local ui = {}
local queue = {}
local activeItem = nil
local elapsed = 0

local function PlayToastSound(soundKey)
    if not soundKey then
        return
    end
    local db = _G.ShinyNoMoreDB
    if db and db.settings and db.settings.enableSounds == false then
        return
    end
    if type(PlaySound) == "function" and type(SOUNDKIT) == "table" and SOUNDKIT[soundKey] then
        pcall(PlaySound, SOUNDKIT[soundKey], "Master")
    end
end

local function ShowNext()
    if #queue == 0 then
        activeItem = nil
        if frame then
            frame:SetScript("OnUpdate", nil)
            frame:Hide()
        end
        return
    end

    activeItem = table.remove(queue, 1)
    elapsed = 0
    local style = STYLE_COLORS[activeItem.style or "gold"] or STYLE_COLORS.gold
    Theme.ApplySolidBackground(frame, style.bg, style.border, 2, {
        ornate = true,
        cornerSize = 22,
        shadowSize = 14,
        gradientTop = { style.border[1] * 0.28 + 0.05, style.border[2] * 0.28 + 0.05, style.border[3] * 0.28 + 0.06, 0.97 },
        gradientBottom = { style.bg[1] * 0.65, style.bg[2] * 0.65, style.bg[3] * 0.70, 0.98 },
    })
    if ui.iconHolder then
        ui.iconHolder:SetIcon(activeItem.icon or Theme.Media.crestEmblem)
        ui.iconHolder:SetBorderColor(style.border)
    end
    ui.title:SetText(activeItem.title or "")
    ui.title:SetTextColor(style.title[1], style.title[2], style.title[3], 1)
    ui.subtitle:SetText(activeItem.subtitle or "")

    frame:SetAlpha(0)
    frame:Show()
    PlayToastSound(activeItem.soundKey)

    frame:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed < FADE_IN then
            self:SetAlpha(elapsed / FADE_IN)
        elseif elapsed < (FADE_IN + HOLD) then
            self:SetAlpha(1)
        elseif elapsed < TOTAL_TIME then
            self:SetAlpha(1 - ((elapsed - FADE_IN - HOLD) / FADE_OUT))
        else
            ShowNext()
        end
    end)
end

local function BuildFrame()
    if frame then
        return frame
    end

    frame = CreateFrame("Button", "ShinyNoMoreToastBanner", UIParent)
    frame:SetSize(376, 72)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -88)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    frame:RegisterForClicks("LeftButtonUp")
    frame:SetScript("OnClick", function()
        ShowNext()
    end)
    frame:Hide()

    Theme.ApplySolidBackground(frame, STYLE_COLORS.gold.bg, STYLE_COLORS.gold.border, 2, {
        ornate = true,
        cornerSize = 22,
        shadowSize = 14,
    })

    ui.iconHolder = Theme.CreateFramedIcon(frame, 44, Theme.Media.crestEmblem, Theme.Colors.gold, true)
    ui.iconHolder:SetPoint("LEFT", frame, "LEFT", 14, 0)
    Theme.AddPulseAnimation(ui.iconHolder.glow, 0.20, 0.60, 1.8)

    ui.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.title:SetPoint("TOPLEFT", ui.iconHolder, "TOPRIGHT", 12, -2)
    ui.title:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    ui.title:SetJustifyH("LEFT")

    ui.subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.subtitle:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -4)
    ui.subtitle:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    ui.subtitle:SetJustifyH("LEFT")
    ui.subtitle:SetWordWrap(true)
    ui.subtitle:SetTextColor(0.92, 0.93, 0.96, 1)

    return frame
end

function ToastBanner.Enqueue(item)
    if type(item) ~= "table" or type(CreateFrame) ~= "function" then
        return false
    end
    BuildFrame()
    table.insert(queue, item)
    if not activeItem then
        ShowNext()
    end
    return true
end

function ToastBanner.Clear()
    queue = {}
    activeItem = nil
    if frame then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    end
end
