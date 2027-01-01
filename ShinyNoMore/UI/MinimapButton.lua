local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Theme = SNO.Theme
local MinimapButton = {}
SNO.MinimapButton = MinimapButton

local button = nil
local isDragging = false
local sizeHooked = false

local function GetRimRadius()
    local width = (Minimap and type(Minimap.GetWidth) == "function" and Minimap:GetWidth()) or 198
    if width <= 0 then
        width = 198
    end
    return (width / 2) + 10
end

local function UpdatePosition(angleDeg)
    if not button or not Minimap then
        return
    end
    local rad = math.rad(angleDeg or 215)
    local radius = GetRimRadius()
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

function MinimapButton.RefreshPosition()
    if not button then
        return
    end
    local db = _G.ShinyNoMoreDB
    local angle = (db and db.settings and db.settings.minimapAngle) or 215
    UpdatePosition(angle)
end

function MinimapButton.Create(db)
    if button or not Minimap then
        return button
    end

    button = CreateFrame("Button", "ShinyNoMoreMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    local backdrop = button:CreateTexture(nil, "BACKGROUND")
    backdrop:SetSize(20, 20)
    backdrop:SetPoint("CENTER", button, "CENTER", 0, 0)
    backdrop:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    backdrop:SetVertexColor(0, 0, 0, 0.75)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    icon:SetTexture(Theme.Media.crestEmblem)
    icon:SetTexCoord(0.04, 0.96, 0.02, 0.94)

    if type(button.CreateMaskTexture) == "function" then
        local mask = button:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(20, 20)
        mask:SetPoint("CENTER", button, "CENTER", 0, 0)
        icon:AddMaskTexture(mask)
        backdrop:AddMaskTexture(mask)
    end

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    button:SetScript("OnDragStart", function()
        isDragging = true
    end)

    button:SetScript("OnDragStop", function()
        isDragging = false
    end)

    button:SetScript("OnUpdate", function()
        if not isDragging or not Minimap then
            return
        end
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale() or 1
        cx = cx / scale
        cy = cy / scale
        local angle = math.deg(math.atan2(cy - my, cx - mx))
        if _G.ShinyNoMoreDB and _G.ShinyNoMoreDB.settings then
            _G.ShinyNoMoreDB.settings.minimapAngle = angle
        end
        UpdatePosition(angle)
    end)

    button:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        local activeDB = _G.ShinyNoMoreDB
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(SNO.L.MINIMAP_TITLE, Theme.Colors.gold[1], Theme.Colors.gold[2], Theme.Colors.gold[3])
        if activeDB and activeDB.contract and activeDB.contract.active then
            local progress = SNO.ContractEngine.GetContractProgress(activeDB)
            if progress then
                GameTooltip:AddLine(
                    SNO.Format("MINIMAP_ACTIVE_CONTRACT", progress.mainName, progress.currentLevel, progress.targetLevel),
                    1, 1, 1
                )
            end
            local wasted = SNO.Database.GetTotalWastedAltSeconds(activeDB)
            GameTooltip:AddLine(
                SNO.Format("MINIMAP_WASTED_TOTAL", Theme.FormatDuration(wasted)),
                Theme.Colors.violet[1], Theme.Colors.violet[2], Theme.Colors.violet[3]
            )
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(SNO.L.MINIMAP_HINT_ACTIVE, 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine(SNO.L.MINIMAP_NO_CONTRACT, 0.9, 0.9, 0.9)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(SNO.L.MINIMAP_HINT_NO_CONTRACT, 0.7, 0.7, 0.7)
        end
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    button:SetScript("OnClick", function()
        if type(SNO.OnMinimapClick) == "function" then
            SNO.OnMinimapClick()
        end
    end)

    if not sizeHooked and type(Minimap.HookScript) == "function" then
        local ok = pcall(Minimap.HookScript, Minimap, "OnSizeChanged", function()
            MinimapButton.RefreshPosition()
        end)
        if ok then
            sizeHooked = true
        end
    end

    local angle = db and db.settings and db.settings.minimapAngle or 215
    UpdatePosition(angle)
    return button
end
