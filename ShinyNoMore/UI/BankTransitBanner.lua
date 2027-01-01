local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local BankTransitBanner = {}
SNO.BankTransitBanner = BankTransitBanner

local frame = nil
local iconHolder = nil
local label = nil

local function BuildFrame()
    if frame then
        return frame
    end

    frame = Theme.CreatePanel("ShinyNoMoreTransitBanner", UIParent, 470, 48, { 0.18, 0.13, 0.05, 0.96 }, Theme.Colors.amber, 1, {
        ornate = true,
        cornerSize = 16,
        shadowSize = 10,
    })
    frame:SetPoint("TOP", UIParent, "TOP", 0, -28)
    frame:SetFrameStrata("HIGH")
    frame:Hide()

    iconHolder = Theme.CreateFramedIcon(frame, 30, "Interface\\Icons\\INV_Misc_Map_01", Theme.Colors.amber, true)
    iconHolder:SetPoint("LEFT", frame, "LEFT", 10, 0)
    Theme.AddPulseAnimation(iconHolder.glow, 0.18, 0.56, 1.8)

    label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", iconHolder, "RIGHT", 10, 0)
    label:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(true)
    label:SetTextColor(1.0, 0.92, 0.72, 1.0)

    return frame
end

function BankTransitBanner.Show(level, maxLevel)
    local f = BuildFrame()
    Theme.ApplySolidBackground(f, { 0.18, 0.13, 0.05, 0.96 }, Theme.Colors.amber, 1, {
        ornate = true,
        cornerSize = 16,
        shadowSize = 10,
        gradientTop = { 0.26, 0.18, 0.06, 0.97 },
        gradientBottom = { 0.11, 0.08, 0.03, 0.97 },
    })
    iconHolder:SetIcon("Interface\\Icons\\INV_Misc_Map_01")
    iconHolder:SetBorderColor(Theme.Colors.amber)
    label:SetTextColor(1.0, 0.92, 0.72, 1.0)
    label:SetText(SNO.Format("BANK_TRANSIT_BANNER", level or 1, maxLevel or SNO.Constants.DEFAULT_BANK_ALT_MAX_LEVEL))
    f:Show()
end

function BankTransitBanner.ShowCityGrace(secondsRemaining)
    local f = BuildFrame()
    Theme.ApplySolidBackground(f, { 0.28, 0.06, 0.06, 0.98 }, Theme.Colors.crimson, 2, {
        ornate = true,
        cornerSize = 18,
        shadowSize = 12,
        gradientTop = { 0.40, 0.08, 0.07, 0.98 },
        gradientBottom = { 0.16, 0.04, 0.04, 0.98 },
    })
    iconHolder:SetIcon(Theme.Media.crestEmblem)
    iconHolder:SetBorderColor(Theme.Colors.crimson)
    label:SetTextColor(1.0, 0.88, 0.88, 1.0)
    label:SetText(SNO.Format("BANK_GRACE_BANNER", math.max(1, math.ceil(tonumber(secondsRemaining) or 1))))
    f:Show()
end

function BankTransitBanner.Hide()
    if frame then
        frame:Hide()
    end
end
