local addonName, FP = ...

-------------------------------------------------------------------------------
-- UI/MinimapButton.lua – Circular Minimap quick launcher for modules & config
-------------------------------------------------------------------------------

local MINIMAP_SHAPES = {
    ["ROUND"]                 = { true,  true,  true,  true  },
    ["SQUARE"]                = { false, false, false, false },
    ["CORNER-TOPLEFT"]        = { false, false, false, true  },
    ["CORNER-TOPRIGHT"]       = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]     = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]    = { true,  false, false, false },
    ["SIDE-LEFT"]             = { false, true,  false, true  },
    ["SIDE-RIGHT"]            = { true,  false, true,  false },
    ["SIDE-TOP"]              = { false, false, true,  true  },
    ["SIDE-BOTTOM"]           = { true,  true,  false, false },
    ["TRICORNER-TOPLEFT"]     = { false, true,  true,  true  },
    ["TRICORNER-TOPRIGHT"]    = { true,  false, true,  true  },
    ["TRICORNER-BOTTOMLEFT"]  = { true,  true,  false, true  },
    ["TRICORNER-BOTTOMRIGHT"] = { true,  true,  true,  false },
}

local atan2Compat = math.atan2 or math.atan or atan2

local function GetSettings()
    return (NexusKitDB and NexusKitDB.settings) or {}
end

local function IsMinimapButtonEnabled()
    return GetSettings().showMinimapButton ~= false
end

local function IsFrameVisible(frameName)
    local f = _G[frameName]
    return f and f.IsShown and f:IsShown() and true or false
end

local ICON_IDLE_SIZE = 33
local ICON_PRESS_SIZE = 30

local minimapBtn = CreateFrame("Button", "NexusKitMinimapButton", Minimap or UIParent)
minimapBtn:SetSize(34, 34)
minimapBtn:SetFrameStrata("MEDIUM")
minimapBtn:SetFrameLevel(8)
minimapBtn:EnableMouse(true)
minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
minimapBtn:RegisterForDrag("LeftButton")
minimapBtn:SetClampedToScreen(true)
minimapBtn:Hide()

-- Logo.tga already renders its own circular golden ring and transparent alpha,
-- so render it edge-to-edge without Blizzard's smaller TrackingBorder/Background overlay.
local iconTex = minimapBtn:CreateTexture(nil, "ARTWORK")
iconTex:SetSize(ICON_IDLE_SIZE, ICON_IDLE_SIZE)
iconTex:SetPoint("CENTER", 0, 0)
iconTex:SetTexture(FP.LOGO_TEXTURE or "Interface\\AddOns\\NexusKit\\Media\\Logo.tga")

minimapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

local function UpdateButtonPosition()
    if not Minimap then return end
    if minimapBtn:GetParent() ~= Minimap then
        minimapBtn:SetParent(Minimap)
    end
    local deg = tonumber(GetSettings().minimapButtonPos) or 220
    local rad = math.rad(deg)
    local cos = math.cos(rad)
    local sin = math.sin(rad)

    local radius = ((Minimap:GetWidth() or 140) * 0.5) + 6
    local shape = (type(GetMinimapShape) == "function" and GetMinimapShape()) or "ROUND"
    local quadTable = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES["ROUND"]

    local q = 1
    if cos < 0 then q = q + 1 end
    if sin > 0 then q = q + 2 end

    local x, y
    if quadTable[q] then
        x, y = cos * radius, sin * radius
    else
        local diag = math.sqrt(2 * (radius * radius)) - 10
        x = math.max(-radius, math.min(radius, cos * diag))
        y = math.max(-radius, math.min(radius, sin * diag))
    end

    minimapBtn:SetFrameStrata((Minimap.GetFrameStrata and Minimap:GetFrameStrata()) or "MEDIUM")
    minimapBtn:SetFrameLevel(math.max(8, (Minimap:GetFrameLevel() or 2) + 8))
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function FP:OpenMinimapLauncherMenu(anchorBtn)
    if not self.ShowPopupMenu then return end
    local L = self.L or {}
    local owner = anchorBtn or minimapBtn

    local items = {
        -- Section 1: Finestre & Guide
        {
            text = L["MINIMAP_MENU_SEC_WINDOWS"] or "FINESTRE & GUIDE",
            isHeader = true,
        },
        {
            text = L["MINIMAP_MENU_TRACKER"] or "Tracker Percorso",
            checked = function() return IsFrameVisible("NexusKitTrackerFrame") end,
            func = function()
                if FP.ToggleTrackerFrame then FP:ToggleTrackerFrame() end
            end,
        },
        {
            text = L["MINIMAP_MENU_SYNC"] or "Sincronia Quest Log",
            checked = function() return (FP.IsQuestSyncActive and FP:IsQuestSyncActive()) or false end,
            keepOpen = true,
            func = function()
                if FP.ToggleQuestSync then FP:ToggleQuestSync() end
            end,
        },
        {
            text = L["MINIMAP_MENU_DUNGEON"] or "Guida Boss Dungeon & Raid",
            checked = function() return IsFrameVisible("NexusKitDungeonFrame") end,
            func = function()
                if FP.ToggleDungeonGuide then FP:ToggleDungeonGuide() end
            end,
        },
        {
            text = L["MINIMAP_MENU_TODO"] or "To-Do List / Promemoria",
            checked = function() return IsFrameVisible("NexusKitTodoFrame") end,
            func = function()
                if FP.ToggleTodoList then FP:ToggleTodoList() end
            end,
        },
        {
            text = L["IMPORT_TITLE"] or "Importa pacchetto percorso",
            checked = function() return IsFrameVisible("NexusKitImporterFrame") end,
            func = function()
                if FP.ToggleImporterFrame then FP:ToggleImporterFrame() end
            end,
        },

        -- Section 2: Advisor (attivazione e configurazione nelle rispettive finestre)
        {
            text = L["CFG_SEC_ADVISORS"] or "ADVISOR",
            isHeader = true,
        },
        {
            text = L["MINIMAP_MENU_CFG_ROTATION"] or "Advisor: Rotazione & Custom...",
            func = function()
                if FP.ToggleSettingsFrame then FP:ToggleSettingsFrame("rotation") end
            end,
        },
        {
            text = L["MINIMAP_MENU_CFG_BUFFS"] or "Advisor: Buff...",
            func = function()
                if FP.ToggleSettingsFrame then FP:ToggleSettingsFrame("buffs") end
            end,
        },
        {
            text = L["MINIMAP_MENU_CFG_PROF"] or "Advisor: Professioni...",
            func = function()
                if FP.ToggleSettingsFrame then FP:ToggleSettingsFrame("prof") end
            end,
        },
        {
            text = L["MINIMAP_MENU_CFG_DISPEL"] or "Advisor: Dispel...",
            func = function()
                if FP.ToggleSettingsFrame then FP:ToggleSettingsFrame("dispel") end
            end,
        },

        -- Section 3: Impostazioni
        {
            text = L["CFG_SEC_SETTINGS"] or "IMPOSTAZIONI",
            isHeader = true,
        },
        {
            text = L["MINIMAP_MENU_UNLOCK_ALL"] or "Sblocca / Sposta Finestre",
            checked = function() return (FP.AreAllHUDsUnlocked and FP:AreAllHUDsUnlocked()) or false end,
            keepOpen = true,
            func = function()
                if FP.SetAllHUDsUnlocked and FP.AreAllHUDsUnlocked then
                    FP:SetAllHUDsUnlocked(not FP:AreAllHUDsUnlocked())
                end
            end,
        },
        {
            text = L["SETTINGS_TITLE"] or "Impostazioni NexKit",
            checked = function() return IsFrameVisible("NexusKitSettingsFrame") end,
            func = function()
                if FP.ToggleSettingsFrame then FP:ToggleSettingsFrame() end
            end,
        },
        {
            text = L["HELP_BTN_TIP"] or "Guida e Comandi (/nk help)",
            checked = function() return IsFrameVisible("NexusKitWelcomeFrame") end,
            func = function()
                if FP.ToggleWelcomeFrame then FP:ToggleWelcomeFrame() end
            end,
        },
    }

    self:ShowPopupMenu(owner, "TOPRIGHT", "BOTTOMLEFT", -4, 4, 245, items)
end

local isDragging = false

minimapBtn:SetScript("OnMouseDown", function(_, mouseBtn)
    if mouseBtn == "LeftButton" then
        iconTex:SetSize(ICON_PRESS_SIZE, ICON_PRESS_SIZE)
    end
end)

minimapBtn:SetScript("OnMouseUp", function()
    iconTex:SetSize(ICON_IDLE_SIZE, ICON_IDLE_SIZE)
end)

minimapBtn:SetScript("OnDragStart", function(self)
    if not Minimap or not atan2Compat then return end
    isDragging = true
    if FP.ClosePopupMenu then FP:ClosePopupMenu() end
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        if mx and my and cx and cy and scale and scale > 0 then
            local deg = math.deg(atan2Compat((cy / scale) - my, (cx / scale) - mx))
            if NexusKitDB and NexusKitDB.settings then
                NexusKitDB.settings.minimapButtonPos = deg
            end
            UpdateButtonPosition()
        end
    end)
end)

minimapBtn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    iconTex:SetSize(ICON_IDLE_SIZE, ICON_IDLE_SIZE)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function() isDragging = false end)
    else
        isDragging = false
    end
end)

minimapBtn:SetScript("OnClick", function(self, mouseBtn)
    if isDragging then return end
    if mouseBtn == "RightButton" then
        if FP.ClosePopupMenu then FP:ClosePopupMenu() end
        if FP.ToggleSettingsFrame then
            FP:ToggleSettingsFrame()
        end
    elseif IsShiftKeyDown and IsShiftKeyDown() then
        if FP.ClosePopupMenu then FP:ClosePopupMenu() end
        if FP.ToggleTrackerFrame then
            FP:ToggleTrackerFrame()
        end
    else
        FP:OpenMinimapLauncherMenu(self)
    end
end)

minimapBtn:SetScript("OnEnter", function(self)
    if not GameTooltip or (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then return end
    local L = FP.L or {}
    local r, g, b = FP:GetAccentColor()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("NexusKit |cff8899aav" .. (FP.VERSION or "0.1") .. "|r", r, g, b)
    GameTooltip:AddLine(L["MINIMAP_BTN_TIP_LEFT"] or "Left-click: Open modules & windows menu", 1, 1, 1)
    GameTooltip:AddLine(L["MINIMAP_BTN_TIP_RIGHT"] or "Right-click: Open Settings", 0.45, 0.92, 1.0)
    GameTooltip:AddLine(L["MINIMAP_BTN_TIP_SHIFT"] or "Shift + Left-click: Toggle Route Tracker", 0.85, 0.88, 0.92)
    GameTooltip:AddLine(L["MINIMAP_BTN_TIP_DRAG"] or "Drag: Move icon around Minimap", 0.65, 0.70, 0.78)
    GameTooltip:Show()
end)

minimapBtn:SetScript("OnLeave", function()
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
        GameTooltip:Hide()
    end
end)

function FP:RefreshMinimapButton()
    if not Minimap or not Minimap:IsVisible() then
        minimapBtn:Hide()
        return
    end
    if not IsMinimapButtonEnabled() then
        minimapBtn:Hide()
        return
    end
    UpdateButtonPosition()
    minimapBtn:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    FP:RefreshMinimapButton()
end)
