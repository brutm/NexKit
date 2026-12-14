-- NexusKit - UI/ClassFrames.lua
-- Class colors, Class badges, Spec tooltips, Party Name colors, and Permanent Party Buffs/Debuffs.
local addonName, FP = ...

local FALLBACK_CLASS_COORDS = {
    ["WARRIOR"]     = {0, 0.25, 0, 0.25},
    ["MAGE"]        = {0.25, 0.49609375, 0, 0.25},
    ["ROGUE"]       = {0.49609375, 0.7421875, 0, 0.25},
    ["DRUID"]       = {0.7421875, 0.98828125, 0, 0.25},
    ["HUNTER"]      = {0, 0.25, 0.25, 0.5},
    ["SHAMAN"]      = {0.25, 0.49609375, 0.25, 0.5},
    ["PRIEST"]      = {0.49609375, 0.7421875, 0.25, 0.5},
    ["WARLOCK"]     = {0.7421875, 0.98828125, 0.25, 0.5},
    ["PALADIN"]     = {0, 0.25, 0.5, 0.75},
}

local DISPEL_COLORS = {
    ["Magic"]   = { r = 0.2, g = 0.6, b = 1.0 },
    ["Curse"]   = { r = 0.6, g = 0.0, b = 1.0 },
    ["Disease"] = { r = 0.8, g = 0.4, b = 0.1 },
    ["Poison"]  = { r = 0.0, g = 0.8, b = 0.0 },
    ["none"]    = { r = 0.8, g = 0.0, b = 0.0 },
}

local function IsSecretVal(v)
    return v ~= nil and (((issecretvalue and issecretvalue(v)) or (issecret and issecret(v))) == true)
end

local function IsAccessibleVal(v)
    return v ~= nil and not IsSecretVal(v)
end

local function IsForbiddenObj(obj)
    local t = type(obj)
    if t ~= "table" and t ~= "userdata" then return true end
    return (obj.IsForbidden and obj:IsForbidden()) and true or false
end

local function SafeBoolean(val, fallback)
    if val == nil then return fallback end
    if (issecretvalue and issecretvalue(val)) or (issecret and issecret(val)) then return fallback end
    local ok, res = pcall(function()
        if val then return true else return false end
    end)
    if ok then
        return res
    end
    return fallback
end

local function SafeNumber(val, fallback)
    if val == nil then return fallback end
    if (issecretvalue and issecretvalue(val)) or (issecret and issecret(val)) then return fallback end
    local ok, res = pcall(function()
        if type(val) == "number" and val == val then return val else return fallback end
    end)
    if ok then
        return res
    end
    return fallback
end

local function IsSafeStr(v)
    return type(v) == "string" and not ((issecretvalue and issecretvalue(v)) or (issecret and issecret(v))) and v ~= ""
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    for i = 2, #results do
        if (issecretvalue and issecretvalue(results[i])) or (issecret and issecret(results[i])) then
            results[i] = nil
        end
    end
    return unpack(results, 2)
end

local function SafeUnitExists(unit)
    return unit and UnitExists and SafeBoolean(SafeCall(UnitExists, unit), false) or false
end

local function SafeUnitIsPlayer(unit)
    return unit and UnitIsPlayer and SafeBoolean(SafeCall(UnitIsPlayer, unit), false) or false
end

local function SafeUnitIsUnit(a, b)
    return a and b and UnitIsUnit and SafeBoolean(SafeCall(UnitIsUnit, a, b), false) or false
end

local function SafeUnitName(unit)
    if not unit or not UnitName then return nil end
    local n = SafeCall(UnitName, unit)
    return IsSafeStr(n) and n or nil
end

local function SafeUnitGUID(unit)
    if not unit or not UnitGUID then return nil end
    local g = SafeCall(UnitGUID, unit)
    return IsSafeStr(g) and g or nil
end

local function GetSettings()
    local db = NexKitDB or NexusKitDB
    return (db and db.settings) or {}
end

local function IsClassFeaturesEnabled()
    return GetSettings().showClassColorsAndIcons ~= false
end

local LOCALIZED_CLASS_MAP = {
    -- Italian
    ["Guerriero"] = "WARRIOR", ["Guerriera"] = "WARRIOR",
    ["Mago"] = "MAGE", ["Maga"] = "MAGE",
    ["Ladro"] = "ROGUE", ["Ladra"] = "ROGUE",
    ["Druido"] = "DRUID", ["Druida"] = "DRUID",
    ["Cacciatore"] = "HUNTER", ["Cacciatrice"] = "HUNTER",
    ["Sciamano"] = "SHAMAN", ["Sciamana"] = "SHAMAN",
    ["Sacerdote"] = "PRIEST", ["Sacerdotessa"] = "PRIEST",
    ["Stregone"] = "WARLOCK", ["Stregona"] = "WARLOCK",
    ["Paladino"] = "PALADIN", ["Paladina"] = "PALADIN",
    -- German
    ["Krieger"] = "WARRIOR", ["Magier"] = "MAGE", ["Schurke"] = "ROGUE",
    ["Druide"] = "DRUID", ["Jäger"] = "HUNTER", ["Schamane"] = "SHAMAN",
    ["Priester"] = "PRIEST", ["Hexenmeister"] = "WARLOCK",
    -- French
    ["Guerrier"] = "WARRIOR", ["Mage"] = "MAGE", ["Voleur"] = "ROGUE",
    ["Druide"] = "DRUID", ["Chasseur"] = "HUNTER", ["Chaman"] = "SHAMAN",
    ["Prêtre"] = "PRIEST", ["Démoniste"] = "WARLOCK",
    -- Spanish
    ["Guerrero"] = "WARRIOR", ["Pícaro"] = "ROGUE",
    ["Cazador"] = "HUNTER", ["Chamán"] = "SHAMAN",
    ["Sacerdote"] = "PRIEST", ["Brujo"] = "WARLOCK",
    -- Russian
    ["Воин"] = "WARRIOR", ["Маг"] = "MAGE", ["Разбойник"] = "ROGUE",
    ["Друид"] = "DRUID", ["Охотник"] = "HUNTER", ["Шаман"] = "SHAMAN",
    ["Жрец"] = "PRIEST", ["Чернокнижник"] = "WARLOCK", ["Паладин"] = "PALADIN",
}

local CLASS_CIRCLE_TEXTURE = "Interface\\TargetingFrame\\UI-Classes-Circles"
local CLASS_CREATE_TEXTURE = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

local function GetUnitClassColor(unit)
    if not unit then return nil, nil end
    local okE, exists = pcall(UnitExists, unit)
    if not okE or SafeBoolean(exists, false) ~= true then return nil, nil end

    local isPartyOrPlayer = (unit == "player") or (type(unit) == "string" and unit:match("^party%d+$") ~= nil)
    if not isPartyOrPlayer then
        local okP, isPlayer = pcall(UnitIsPlayer, unit)
        if not okP or SafeBoolean(isPlayer, false) ~= true then
            return nil, nil
        end
    end

    local ok, locClass, class = pcall(UnitClass, unit)
    if not ok then return nil, nil end
    if issecretvalue and (issecretvalue(class) or issecretvalue(locClass)) then return nil, nil end
    if not class or class == "" then
        if locClass and LOCALIZED_CLASS_MAP[locClass] then
            class = LOCALIZED_CLASS_MAP[locClass]
        else
            return nil, nil
        end
    end

    if type(class) ~= "string" or class == "" then return nil, nil end

    class = string.upper(class)
    local color = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
        or (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
        or { r = 0.8, g = 0.8, b = 0.8 }
    return color, class
end

local function ApplyClassIconToPortrait(portrait, class)
    if not portrait or not class then return end
    class = string.upper(class)
    if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
        portrait:SetTexture(CLASS_CIRCLE_TEXTURE)
        portrait:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
    elseif FALLBACK_CLASS_COORDS[class] then
        portrait:SetTexture(CLASS_CREATE_TEXTURE)
        portrait:SetTexCoord(unpack(FALLBACK_CLASS_COORDS[class]))
    end
end

local function ApplyClassTextureToIcon(icon, class)
    if not icon or not class then return end
    ApplyClassIconToPortrait(icon, class)
end

-------------------------------------------------------------------------------
-- Specialization, Role & Talent Detection (Player & Inspected Party/Target)
-------------------------------------------------------------------------------
local ROLE_ICON_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_ICON_TCOORDS = {
    ["TANK"]    = { 0, 19 / 64, 22 / 64, 41 / 64 },
    ["HEALER"]  = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    ["DAMAGER"] = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}
local ROLE_ATLAS_FALLBACK = {
    ["TANK"]    = { "UI-LFG-RoleIcon-Tank-Micro", "roleicon-tiny-tank" },
    ["HEALER"]  = { "UI-LFG-RoleIcon-Healer-Micro", "roleicon-tiny-healer" },
    ["DAMAGER"] = { "UI-LFG-RoleIcon-DPS-Micro", "roleicon-tiny-dps" },
}
local ROLE_TOOLTIP_LABELS = {
    ["TANK"]    = "|cff4db8ffTank|r",
    ["HEALER"]  = "|cff40ff80Healer|r",
    ["DAMAGER"] = "|cffff6655DPS|r",
}
local PURE_DPS_CLASSES = {
    ["MAGE"]    = true,
    ["ROGUE"]   = true,
    ["HUNTER"]  = true,
    ["WARLOCK"] = true,
}

local cachedPlayerSpecs = {}
local cachedAuraRoles = {}
local lastAuraRoleScanByGuid = {}
local lastInspectAttemptByGuid = {}
local lastInspectTargetGUID = nil
local lastInspectTargetUnit = nil
local lastInspectTime = 0
local currentTooltipOwner = nil
local currentTooltipUnit = nil

local function IsValidRole(role)
    return role == "TANK" or role == "HEALER" or role == "DAMAGER"
end

local function ApplyRoleIcon(holder, tex, role)
    if not holder or not tex then return end
    if not IsValidRole(role) then
        holder:Hide()
        return
    end
    local l, r, t, b
    if GetTexCoordsForRoleSmallCircle then
        local okC, cL, cR, cT, cB = pcall(GetTexCoordsForRoleSmallCircle, role)
        if okC and type(cL) == "number" and type(cR) == "number" and type(cT) == "number" and type(cB) == "number"
            and cR > cL and cB > cT and cL >= 0 and cR <= 1 and cT >= 0 and cB <= 1
        then
            l, r, t, b = cL, cR, cT, cB
        end
    end
    if not l then
        local coords = ROLE_ICON_TCOORDS[role]
        l, r, t, b = coords[1], coords[2], coords[3], coords[4]
    end
    tex:SetTexture(ROLE_ICON_TEXTURE)
    tex:SetTexCoord(l, r, t, b)
    if (not tex:GetTexture()) and C_Texture and C_Texture.GetAtlasInfo and tex.SetAtlas then
        for _, atlasName in ipairs(ROLE_ATLAS_FALLBACK[role]) do
            local okA, info = pcall(C_Texture.GetAtlasInfo, atlasName)
            if okA and info then
                tex:SetTexCoord(0, 1, 0, 1)
                pcall(tex.SetAtlas, tex, atlasName, false)
                break
            end
        end
    end
    holder:Show()
end

local function ResolveRoleFromClassAndTab(classTag, tabIdx)
    if not IsSafeStr(classTag) then return nil end
    classTag = string.upper(classTag)
    if PURE_DPS_CLASSES[classTag] then
        return "DAMAGER"
    end
    if type(tabIdx) ~= "number" or tabIdx <= 0 then return nil end
    if classTag == "WARRIOR" then
        return (tabIdx == 3) and "TANK" or "DAMAGER"
    elseif classTag == "PALADIN" then
        if tabIdx == 1 then
            return "HEALER"
        elseif tabIdx == 2 then
            return "TANK"
        end
        return "DAMAGER"
    elseif classTag == "PRIEST" then
        return (tabIdx == 1 or tabIdx == 2) and "HEALER" or "DAMAGER"
    elseif classTag == "SHAMAN" then
        return (tabIdx == 3) and "HEALER" or "DAMAGER"
    elseif classTag == "DRUID" then
        if tabIdx == 3 then
            return "HEALER"
        elseif tabIdx == 1 then
            return "DAMAGER"
        end
        -- Tab 2 (Feral Combat) defaults to DAMAGER unless Bear/Dire Bear form is active
        return "DAMAGER"
    elseif classTag == "DEATHKNIGHT" then
        return (tabIdx == 1) and "TANK" or "DAMAGER"
    end
    return nil
end

local function AreAurasSecretRightNow()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local okS, sec = pcall(C_Secrets.ShouldAurasBeSecret)
        if okS then
            return SafeBoolean(sec, true) == true
        end
    end
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

local function UnitHasHelpfulAuraSpell(unit, spellID)
    if not unit or not spellID then return false end
    if C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, spellID)
        if ok and aura ~= nil and not IsSecretVal(aura) then
            return true
        end
    end
    return false
end

local function ScanUnitRoleFromAuras(unit, guid, classTag)
    if not unit or not IsSafeStr(classTag) then return nil end
    classTag = string.upper(classTag)
    if classTag ~= "PALADIN" and classTag ~= "DRUID" and classTag ~= "PRIEST" then
        return nil
    end

    local isPlayer = SafeUnitIsUnit(unit, "player")
    if isPlayer and classTag == "DRUID" and GetShapeshiftFormID then
        local formID = SafeNumber(SafeCall(GetShapeshiftFormID), 0)
        if formID == 5 or formID == 8 then
            return "TANK"
        elseif formID == 1 or formID == 31 then
            return "DAMAGER"
        end
    end

    local now = (GetTime and SafeCall(GetTime)) or 0
    if guid and cachedAuraRoles[guid] and (now - (lastAuraRoleScanByGuid[guid] or 0)) < 1.0 then
        return cachedAuraRoles[guid].role
    end

    if AreAurasSecretRightNow() then
        local cached = guid and cachedAuraRoles[guid]
        if cached and (now - (cached.time or 0)) <= 180 then
            return cached.role
        end
        return nil
    end

    if guid then
        lastAuraRoleScanByGuid[guid] = now
    end

    local detected = nil
    if classTag == "PALADIN" then
        if UnitHasHelpfulAuraSpell(unit, 25780) then -- Righteous Fury
            detected = "TANK"
        end
    elseif classTag == "DRUID" then
        if UnitHasHelpfulAuraSpell(unit, 5487) or UnitHasHelpfulAuraSpell(unit, 9634) then
            detected = "TANK"
        elseif UnitHasHelpfulAuraSpell(unit, 33891) then
            detected = "HEALER"
        elseif UnitHasHelpfulAuraSpell(unit, 768) or UnitHasHelpfulAuraSpell(unit, 24858) then
            detected = "DAMAGER"
        end
    elseif classTag == "PRIEST" then
        if UnitHasHelpfulAuraSpell(unit, 15473) then -- Shadowform
            detected = "DAMAGER"
        end
    end

    if detected and guid then
        cachedAuraRoles[guid] = { role = detected, time = now }
        return detected
    elseif classTag == "DRUID" and guid and cachedAuraRoles[guid] and cachedAuraRoles[guid].role == "TANK"
        and (now - (cachedAuraRoles[guid].time or 0)) <= 120
    then
        -- Keep tank role between pulls if druid shifts to caster form briefly without entering Cat/Moonkin
        return "TANK"
    elseif guid then
        cachedAuraRoles[guid] = nil
    end
    return nil
end

local function ReadTalentTabCompat(tab, isInspect)
    if FP.ReadTalentTabCompat then
        return FP.ReadTalentTabCompat(tab, isInspect)
    end
    if type(GetTalentTabInfo) ~= "function" then return nil, 0 end
    local a, b, c, _, e = SafeCall(GetTalentTabInfo, tab, isInspect)
    if type(a) == "number" and IsSafeStr(b) then
        return b, SafeNumber(e, 0)
    elseif IsSafeStr(a) then
        return a, SafeNumber(c, 0)
    end
    return nil, 0
end

local function GetUnitSpecInfo(unit)
    if not SafeUnitExists(unit) or not SafeUnitIsPlayer(unit) then return nil, nil end

    if SafeUnitIsUnit(unit, "player") then
        -- 1. Modern WoW Specialization API (Retail, 1.60.1 / 11.0+, etc.)
        local getSpec = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
        local getSpecInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
        if type(getSpec) == "function" and type(getSpecInfo) == "function" then
            local specIndex = SafeCall(getSpec)
            if type(specIndex) == "number" and specIndex > 0 then
                local _, name = SafeCall(getSpecInfo, specIndex)
                if IsSafeStr(name) then
                    return name, nil
                end
            end
        end

        -- 2. Classic Talent Tabs API (supports both 3-return and 5-return signatures)
        if type(GetTalentTabInfo) == "function" then
            local maxPoints = -1
            local topName = nil
            local p = {}
            local numTabs = SafeNumber((type(GetNumTalentTabs) == "function") and SafeCall(GetNumTalentTabs) or 3, 3)
            if numTabs < 1 or numTabs > 4 then numTabs = 3 end
            for tab = 1, numTabs do
                local name, points = ReadTalentTabCompat(tab)
                points = points or 0
                p[#p + 1] = points
                if points > maxPoints then
                    maxPoints = points
                    topName = name
                end
            end
            local pts = (#p > 0) and table.concat(p, "/") or nil
            if maxPoints <= 0 then
                return nil, pts
            end
            return topName, pts
        end
    else
        local guid = SafeUnitGUID(unit)
        if guid and cachedPlayerSpecs[guid] then
            return cachedPlayerSpecs[guid].specName, cachedPlayerSpecs[guid].pts
        end
    end
    return nil, nil
end

local refreshPartyAfterInspect = nil

local function RequestInspectUnit(unit, minInterval, isBackground)
    if not SafeUnitExists(unit) or not SafeUnitIsPlayer(unit) then return end
    if SafeUnitIsUnit(unit, "player") then return end
    if not CanInspect or not SafeBoolean(SafeCall(CanInspect, unit, false), false) then return end
    if InCombatLockdown and InCombatLockdown() then return end

    local now = (GetTime and SafeCall(GetTime)) or 0
    local throttle = minInterval or 1.0
    if (now - lastInspectTime) < throttle then return end

    local guid = SafeUnitGUID(unit)
    if not guid then return end
    if cachedPlayerSpecs[guid] and ((now - (cachedPlayerSpecs[guid].time or 0)) < 300) then
        return
    end
    if isBackground and lastInspectAttemptByGuid[guid] and ((now - lastInspectAttemptByGuid[guid]) < 15) then
        return
    end

    if InspectFrame and InspectFrame:IsShown() then return end

    lastInspectTargetGUID = guid
    lastInspectTargetUnit = unit
    lastInspectTime = now
    lastInspectAttemptByGuid[guid] = now
    pcall(NotifyInspect, unit)
end

local ResolveUnitPartyRole

local function ShowPortraitTooltip(owner, unit)
    if not owner or not unit or not UnitExists(unit) then return end
    pcall(function()
        local isPlayer = UnitIsPlayer(unit)
        local name = UnitName(unit)
        local color, class = GetUnitClassColor(unit)
        local className = (UnitClass and select(1, UnitClass(unit))) or class
        local level = UnitLevel(unit)
        local race = UnitRace and select(1, UnitRace(unit))
        local specName, pts = GetUnitSpecInfo(unit)
        local role = isPlayer and ResolveUnitPartyRole and ResolveUnitPartyRole(unit, class, false) or nil
        local roleLabel = role and ROLE_TOOLTIP_LABELS[role]

        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()

        local hex = (color and string.format("%02x%02x%02x", color.r * 255, color.g * 255, color.b * 255)) or "00ff96"

        if isPlayer and color then
            GameTooltip:AddLine(string.format("|cff%s%s|r", hex, name or "Giocatore"), 1, 1, 1)
        else
            GameTooltip:AddLine(name or "Bersaglio", 1, 1, 1)
        end

        local levelStr = "??"
        if level then
            local okLvl, isPos = pcall(function() return level > 0 end)
            if okLvl and isPos then
                levelStr = "Livello " .. tostring(level)
            end
        end

        if isPlayer then
            if specName then
                local specDisplay = (pts and pts ~= "") and string.format("%s (%s)", specName, pts) or specName
                if roleLabel then
                    GameTooltip:AddLine(string.format("|cff%s%s|r — |cffffffff%s|r [%s]", hex, className or "Classe", specDisplay, roleLabel), 1, 1, 1)
                else
                    GameTooltip:AddLine(string.format("|cff%s%s|r — |cffffffff%s|r", hex, className or "Classe", specDisplay), 1, 1, 1)
                end
            else
                if roleLabel then
                    GameTooltip:AddLine(string.format("|cff%s%s|r [%s]", hex, className or "Classe", roleLabel), 1, 1, 1)
                else
                    GameTooltip:AddLine(string.format("|cff%s%s|r", hex, className or "Classe"), 1, 1, 1)
                end
                if not UnitIsUnit(unit, "player") then
                    RequestInspectUnit(unit)
                end
            end

            if race then
                GameTooltip:AddLine(string.format("|cffaaaaaa%s %s|r", levelStr, race), 0.8, 0.8, 0.8)
            else
                GameTooltip:AddLine(string.format("|cffaaaaaa%s|r", levelStr), 0.8, 0.8, 0.8)
            end
        else
            local creatureType = UnitCreatureType and UnitCreatureType(unit)
            if creatureType then
                GameTooltip:AddLine(string.format("|cffaaaaaa%s %s|r", levelStr, creatureType), 0.8, 0.8, 0.8)
            else
                GameTooltip:AddLine(string.format("|cffaaaaaa%s|r", levelStr), 0.8, 0.8, 0.8)
            end
        end

        GameTooltip:Show()
        currentTooltipOwner = owner
        currentTooltipUnit = unit
    end)
end

local function ResolveInspectTargetUnit(guid)
    if lastInspectTargetUnit and SafeUnitExists(lastInspectTargetUnit) then
        if SafeUnitGUID(lastInspectTargetUnit) == guid then
            return lastInspectTargetUnit
        end
    end
    for _, u in ipairs({ "target", "focus", "mouseover", "party1", "party2", "party3", "party4", "player" }) do
        if SafeUnitExists(u) and SafeUnitGUID(u) == guid then
            return u
        end
    end
    return currentTooltipUnit or "target"
end

local function HandleInspectReady(guid)
    local actualGuid = IsSafeStr(guid) and guid or lastInspectTargetGUID
    if not IsSafeStr(actualGuid) then return end
    if lastInspectTargetGUID and actualGuid ~= lastInspectTargetGUID then return end
    local inspectUnit = ResolveInspectTargetUnit(actualGuid)
    lastInspectTargetGUID = nil
    lastInspectTargetUnit = nil

    local topName = nil
    local topRole = nil
    local modernRole = nil
    local bestTab = nil
    local pts = nil

    -- 1. Classic Talent Tabs Inspect FIRST (accurate on hybrid 1.60.1 builds)
    if type(GetTalentTabInfo) == "function" then
        local numTabs = SafeNumber((type(GetNumTalentTabs) == "function") and SafeCall(GetNumTalentTabs, true) or 3, 3)
        if numTabs < 1 or numTabs > 4 then numTabs = 3 end
        local maxPoints = -1
        local p = {}
        for tab = 1, numTabs do
            local name, points = ReadTalentTabCompat(tab, true)
            points = points or 0
            p[#p + 1] = points
            if points > maxPoints then
                maxPoints = points
                topName = name
                bestTab = tab
            end
        end
        if #p > 0 then
            pts = table.concat(p, "/")
        end
        if maxPoints <= 0 then
            topName = nil
            bestTab = nil
        end
    end

    -- 2. Modern WoW Inspect Specialization fallback (Retail, TWW 11.0+)
    if GetInspectSpecialization and GetSpecializationInfoByID and SafeUnitExists(inspectUnit) then
        local specID = SafeCall(GetInspectSpecialization, inspectUnit)
        if type(specID) == "number" and specID > 0 then
            local _, name, _, _, sRole = SafeCall(GetSpecializationInfoByID, specID)
            if (not topName) and IsSafeStr(name) then
                topName = name
            end
            if IsSafeStr(sRole) and IsValidRole(sRole) then
                modernRole = sRole
            end
        end
    end

    if bestTab and SafeUnitExists(inspectUnit) then
        local _, inspectClass = GetUnitClassColor(inspectUnit)
        topRole = ResolveRoleFromClassAndTab(inspectClass, bestTab)
    end
    if not topRole and modernRole then
        topRole = modernRole
    end

    cachedPlayerSpecs[actualGuid] = {
        specName = topName,
        pts      = pts,
        role     = topRole,
        time     = (GetTime and SafeCall(GetTime)) or 0,
    }

    if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then
        pcall(ClearInspectPlayer)
    end

    if currentTooltipOwner and currentTooltipUnit and SafeUnitExists(currentTooltipUnit) then
        if SafeUnitGUID(currentTooltipUnit) == actualGuid and GameTooltip:IsShown() then
            ShowPortraitTooltip(currentTooltipOwner, currentTooltipUnit)
        end
    end
    if refreshPartyAfterInspect then
        refreshPartyAfterInspect()
    end
end

ResolveUnitPartyRole = function(unit, classTag, allowInspect)
    if not unit or not SafeUnitExists(unit) then return nil end

    -- 1. Authoritative Blizzard group role (LFD / Leader assignment)
    if UnitGroupRolesAssigned then
        local okR, grpRole = pcall(UnitGroupRolesAssigned, unit)
        if okR and IsSafeStr(grpRole) and IsValidRole(grpRole) then
            return grpRole
        end
    end

    local resolvedClass = classTag
    if not IsSafeStr(resolvedClass) then
        local _, cls = GetUnitClassColor(unit)
        resolvedClass = cls
    end
    local guid = SafeUnitGUID(unit)

    -- 2. Live form / stance / buff clues (Righteous Fury, Bear Form, Tree of Life, Shadowform)
    local auraRole = ScanUnitRoleFromAuras(unit, guid, resolvedClass)
    if IsValidRole(auraRole) then
        return auraRole
    end

    -- 3. Player self specialization / classic talent tree
    if SafeUnitIsUnit(unit, "player") then
        if FP and FP.GetPlayerSpecInfo then
            local info = FP:GetPlayerSpecInfo()
            if info and IsValidRole(info.role) then
                return info.role
            end
        end
        return "DAMAGER"
    end

    -- 4. Pure DPS classes never require inspection
    if IsSafeStr(resolvedClass) and PURE_DPS_CLASSES[string.upper(resolvedClass)] then
        return "DAMAGER"
    end

    -- 5. Cached inspected specialization / talent tree role
    if guid and cachedPlayerSpecs[guid] and IsValidRole(cachedPlayerSpecs[guid].role) then
        return cachedPlayerSpecs[guid].role
    end

    -- 6. Gentle out-of-combat background inspect for unresolved hybrid party members
    if allowInspect and SafeUnitIsPlayer(unit) then
        RequestInspectUnit(unit, 2.5, true)
    end
    return nil
end

-------------------------------------------------------------------------------
-- Party Member Dispel & Buff Detection
-------------------------------------------------------------------------------
local function GetPlayerDispelCapabilities()
    if FP.GetPlayerDispelInfo then
        local info = FP:GetPlayerDispelInfo()
        if info and info.schools then
            return info.schools, info.classTag
        end
    end
    local _, playerClass = UnitClass("player")
    local dispels = {}
    if playerClass == "PRIEST" then
        dispels["Magic"] = true
        dispels["Disease"] = true
    elseif playerClass == "PALADIN" then
        dispels["Magic"] = true
        dispels["Poison"] = true
        dispels["Disease"] = true
    elseif playerClass == "MAGE" then
        dispels["Curse"] = true
    elseif playerClass == "DRUID" then
        dispels["Curse"] = true
        dispels["Poison"] = true
    elseif playerClass == "SHAMAN" then
        dispels["Poison"] = true
        dispels["Disease"] = true
    elseif playerClass == "WARLOCK" then
        dispels["Magic"] = true
    end
    return dispels, playerClass
end

local PLAYER_BUFF_SPELLS = {
    -- Paladin (combat / external cooldowns & HoTs)
    ["Blessing of Protection"] = true, ["Benedizione della Protezione"] = true,
    ["Hand of Protection"] = true, ["Mano della Protezione"] = true,
    ["Blessing of Freedom"] = true, ["Benedizione della Libertà"] = true,
    ["Hand of Freedom"] = true, ["Mano della Libertà"] = true,
    ["Blessing of Sacrifice"] = true, ["Benedizione del Sacrificio"] = true,
    ["Hand of Sacrifice"] = true, ["Mano del Sacrificio"] = true,
    ["Hand of Salvation"] = true, ["Mano della Salvezza"] = true,
    ["Sacred Shield"] = true, ["Scudo Sacro"] = true,
    ["Beacon of Light"] = true, ["Faro di Luce"] = true,
    ["Holy Shield"] = true, ["Scudo Benedetto"] = true,
    ["Divine Shield"] = true, ["Scudo Divino"] = true,
    ["Divine Protection"] = true, ["Protezione Divina"] = true,
    ["Avenging Wrath"] = true, ["Ira Vendicatrice"] = true,
    -- Priest
    ["Renew"] = true, ["Rinnovamento"] = true,
    ["Power Word: Shield"] = true, ["Parola del Potere: Scudo"] = true,
    ["Fear Ward"] = true, ["Difesa dalla Paura"] = true,
    ["Pain Suppression"] = true, ["Soppressione del Dolore"] = true,
    ["Guardian Spirit"] = true, ["Spirito Guardiano"] = true,
    ["Power Infusion"] = true, ["Infusione di Potere"] = true,
    ["Prayer of Mending"] = true, ["Preghiera di Guarigione"] = true,
    -- Druid
    ["Rejuvenation"] = true, ["Ringiovanimento"] = true,
    ["Regrowth"] = true, ["Ricrescita"] = true,
    ["Lifebloom"] = true, ["Fiore di Vita"] = true,
    ["Wild Growth"] = true, ["Crescita Rigogliosa"] = true,
    ["Innervate"] = true, ["Innervazione"] = true,
    ["Barkskin"] = true, ["Pelledura"] = true,
    -- Shaman
    ["Earth Shield"] = true, ["Scudo di Terra"] = true,
    ["Riptide"] = true, ["Risacca"] = true,
    ["Bloodlust"] = true, ["Brama di Sangue"] = true,
    ["Heroism"] = true, ["Eroismo"] = true,
    -- Warrior
    ["Battle Shout"] = true, ["Urlo di Battaglia"] = true,
    ["Commanding Shout"] = true, ["Urlo di Comando"] = true,
    ["Shield Wall"] = true, ["Muro di Scudi"] = true,
    ["Last Stand"] = true, ["Ultima Difesa"] = true,
    -- Hunter / Rogue / Mage / DK / Party Buffs
    ["Misdirection"] = true, ["Depistaggio"] = true,
    ["Tricks of the Trade"] = true, ["Trucchi del Mestiere"] = true,
    ["Time Warp"] = true, ["Distorsione Temporale"] = true,
    ["Ice Barrier"] = true, ["Barriera di Ghiaccio"] = true,
    -- Core Castable Party / Raid Buffs (shown when cast by player, priority 40 below combat CDs/HoTs)
    ["Blessing of Might"] = true, ["Benedizione della Potenza"] = true,
    ["Greater Blessing of Might"] = true, ["Benedizione Superiore della Potenza"] = true,
    ["Blessing of Wisdom"] = true, ["Benedizione della Saggezza"] = true,
    ["Greater Blessing of Wisdom"] = true, ["Benedizione Superiore della Saggezza"] = true,
    ["Blessing of Kings"] = true, ["Benedizione dei Re"] = true,
    ["Greater Blessing of Kings"] = true, ["Benedizione Superiore dei Re"] = true,
    ["Blessing of Salvation"] = true, ["Benedizione della Salvezza"] = true,
    ["Greater Blessing of Salvation"] = true, ["Benedizione Superiore della Salvezza"] = true,
    ["Blessing of Light"] = true, ["Benedizione della Luce"] = true,
    ["Greater Blessing of Light"] = true, ["Benedizione Superiore della Luce"] = true,
    ["Blessing of Sanctuary"] = true, ["Benedizione del Rifugio"] = true,
    ["Greater Blessing of Sanctuary"] = true, ["Benedizione Superiore del Rifugio"] = true,
    ["Power Word: Fortitude"] = true, ["Parola del Potere: Fortezza"] = true,
    ["Prayer of Fortitude"] = true, ["Preghiera di Fortezza"] = true,
    ["Divine Spirit"] = true, ["Spirito Divino"] = true,
    ["Prayer of Spirit"] = true, ["Preghiera dello Spirito"] = true,
    ["Shadow Protection"] = true, ["Protezione dall'Ombra"] = true,
    ["Prayer of Shadow Protection"] = true, ["Preghiera di Protezione dall'Ombra"] = true,
    ["Arcane Intellect"] = true, ["Intelletto Arcano"] = true,
    ["Arcane Brilliance"] = true, ["Brillantezza Arcana"] = true,
    ["Amplify Magic"] = true, ["Amplificazione Magica"] = true,
    ["Dampen Magic"] = true, ["Attenuazione Magica"] = true,
    ["Mark of the Wild"] = true, ["Marchio Selvaggio"] = true,
    ["Gift of the Wild"] = true, ["Dono del Selvaggio"] = true,
    ["Thorns"] = true, ["Spine"] = true,
    ["Unending Breath"] = true, ["Respiro Inesauribile"] = true,
    ["Detect Invisibility"] = true, ["Individuazione dell'Invisibilità"] = true,
    ["Fire Shield"] = true, ["Scudo di Fuoco"] = true,
    ["Soulstone Resurrection"] = true, ["Resurrezione con Pietra dell'Anima"] = true,
    ["Water Walking"] = true, ["Camminata sull'Acqua"] = true,
    ["Water Breathing"] = true, ["Respiro Acquatico"] = true,
}

-- DBM-style noise filter: never clutter party/raid frames with passive toggles, auras, stances, trackers or food
local IGNORED_PASSIVE_BUFFS = {
    -- Gathering & Hunter tracking toggles
    ["Find Minerals"] = true, ["Trova Minerali"] = true,
    ["Find Herbs"] = true, ["Trova Erbe"] = true,
    ["Find Treasure"] = true, ["Trova Tesori"] = true,
    ["Find Fish"] = true, ["Trova Pesci"] = true,
    ["Track Beasts"] = true, ["Traccia Bestie"] = true,
    ["Track Humanoids"] = true, ["Traccia Umanoidi"] = true,
    ["Track Undead"] = true, ["Traccia Non Morti"] = true,
    ["Track Demons"] = true, ["Traccia Demoni"] = true,
    ["Track Giants"] = true, ["Traccia Giganti"] = true,
    ["Track Dragonkin"] = true, ["Traccia Dragoidi"] = true,
    ["Track Elementals"] = true, ["Traccia Elementali"] = true,
    ["Track Hidden"] = true, ["Traccia Nascosti"] = true,
    ["Sense Undead"] = true, ["Percezione dei Non Morti"] = true,
    ["Sense Demons"] = true, ["Percezione dei Demoni"] = true,
    -- Paladin Auras, Seals & Righteous Fury
    ["Devotion Aura"] = true, ["Aura di Devozione"] = true,
    ["Retribution Aura"] = true, ["Aura di Ritorsione"] = true,
    ["Concentration Aura"] = true, ["Aura di Concentrazione"] = true,
    ["Shadow Resistance Aura"] = true, ["Aura di Resistenza all'Ombra"] = true,
    ["Frost Resistance Aura"] = true, ["Aura di Resistenza al Gelo"] = true,
    ["Fire Resistance Aura"] = true, ["Aura di Resistenza al Fuoco"] = true,
    ["Sanctity Aura"] = true, ["Aura di Santità"] = true,
    ["Crusader Aura"] = true, ["Aura del Crociato"] = true,
    ["Righteous Fury"] = true, ["Furia Giusta"] = true,
    ["Seal of Righteousness"] = true, ["Sigillo di Rettitudine"] = true,
    ["Seal of Command"] = true, ["Sigillo del Comando"] = true,
    ["Seal of Light"] = true, ["Sigillo di Luce"] = true,
    ["Seal of Wisdom"] = true, ["Sigillo di Saggezza"] = true,
    ["Seal of Justice"] = true, ["Sigillo di Giustizia"] = true,
    ["Seal of the Crusader"] = true, ["Sigillo del Crociato"] = true,
    ["Seal of Vengeance"] = true, ["Sigillo della Vendetta"] = true,
    ["Seal of Corruption"] = true, ["Sigillo della Corruzione"] = true,
    ["Seal of Blood"] = true, ["Sigillo del Sangue"] = true,
    ["Seal of the Martyr"] = true, ["Sigillo del Martire"] = true,
    -- Warrior Stances & DK Presences
    ["Battle Stance"] = true, ["Postura da Battaglia"] = true,
    ["Defensive Stance"] = true, ["Postura Difensiva"] = true,
    ["Berserker Stance"] = true, ["Postura Berserker"] = true,
    ["Blood Presence"] = true, ["Presenza del Sangue"] = true,
    ["Frost Presence"] = true, ["Presenza del Gelo"] = true,
    ["Unholy Presence"] = true, ["Presenza Empia"] = true,
    -- Druid Forms & Hunter Aspects
    ["Bear Form"] = true, ["Forma d'Orso"] = true,
    ["Dire Bear Form"] = true, ["Forma d'Orso Feroce"] = true,
    ["Cat Form"] = true, ["Forma Felina"] = true,
    ["Travel Form"] = true, ["Forma di Viaggio"] = true,
    ["Aquatic Form"] = true, ["Forma Acquatica"] = true,
    ["Moonkin Form"] = true, ["Forma di Lunagufo"] = true,
    ["Tree of Life"] = true, ["Albero della Vita"] = true,
    ["Flight Form"] = true, ["Forma di Volo"] = true,
    ["Swift Flight Form"] = true, ["Forma di Volo Rapida"] = true,
    ["Aspect of the Hawk"] = true, ["Aspetto del Falco"] = true,
    ["Aspect of the Dragonhawk"] = true, ["Aspetto del Dragofalco"] = true,
    ["Aspect of the Monkey"] = true, ["Aspetto della Scimmia"] = true,
    ["Aspect of the Cheetah"] = true, ["Aspetto del Ghepardo"] = true,
    ["Aspect of the Pack"] = true, ["Aspetto del Branco"] = true,
    ["Aspect of the Beast"] = true, ["Aspetto della Bestia"] = true,
    ["Aspect of the Wild"] = true, ["Aspetto della Natura"] = true,
    ["Aspect of the Viper"] = true, ["Aspetto della Vipera"] = true,
    ["Trueshot Aura"] = true, ["Aura di Precisione"] = true,
    -- Self armors / forms / shields / long non-combat buffs
    ["Shadowform"] = true, ["Forma d'Ombra"] = true,
    ["Inner Fire"] = true, ["Fuoco Interiore"] = true,
    ["Frost Armor"] = true, ["Armatura del Gelo"] = true,
    ["Ice Armor"] = true, ["Armatura di Ghiaccio"] = true,
    ["Mage Armor"] = true, ["Armatura del Mago"] = true,
    ["Molten Armor"] = true, ["Armatura Fusa"] = true,
    ["Demon Armor"] = true, ["Armatura Demoniaca"] = true,
    ["Demon Skin"] = true, ["Pelle di Demone"] = true,
    ["Fel Armor"] = true, ["Armatura Vile"] = true,
    ["Soul Link"] = true, ["Legame dell'Anima"] = true,
    ["Lightning Shield"] = true, ["Scudo di Fulmini"] = true,
    ["Water Shield"] = true, ["Scudo d'Acqua"] = true,
    ["Ghost Wolf"] = true, ["Lupo Spettrale"] = true,
    ["Stealth"] = true, ["Furtività"] = true,
    ["Prowl"] = true, ["Agguato"] = true,
    ["Shadowmeld"] = true, ["Fondersi nell'Ombra"] = true,
    ["Well Fed"] = true, ["Ben Nutrito"] = true,
    ["Food"] = true, ["Cibo"] = true,
    ["Drink"] = true, ["Bevanda"] = true,
    ["Refreshment"] = true, ["Ristoro"] = true,
    ["Honorless Target"] = true, ["Bersaglio senza Onore"] = true,
    ["Ghost"] = true, ["Fantasma"] = true,
}

local IGNORED_PASSIVE_IDS = {
    [2580] = true,  -- Find Minerals
    [2383] = true,  -- Find Herbs
    [2481] = true,  -- Find Treasure
    [43308] = true, -- Find Fish
    [1494] = true,  -- Track Beasts
    [19878] = true, -- Track Demons
    [19879] = true, -- Track Dragonkin
    [19880] = true, -- Track Elementals
    [19882] = true, -- Track Giants
    [19883] = true, -- Track Humanoids
    [19884] = true, -- Track Undead
    [19885] = true, -- Track Hidden
    [5500] = true,  -- Sense Demons
    [5502] = true,  -- Sense Undead
    [25780] = true, -- Righteous Fury
    [19746] = true, -- Concentration Aura
    [20218] = true, -- Sanctity Aura
    [32223] = true, -- Crusader Aura
}

-- DBM-style priority whitelist:
-- 100 = Major Immunities, Tank/Personal Defensives & Raid Bloodlust/Heroism
--  90 = External Saves, Absorbs & CC/Threat Utility
--  80 = Healer HoTs & Active Tank Mitigations
--  65 = Encounter / Raid Shouts & Major Offensive Cooldowns
local IMPORTANT_COMBAT_BUFFS = {
    -- Tier 1 (100): Immunities, Major Defensives & Heroism/Bloodlust
    ["Divine Shield"] = { prio = 100, cat = "DEFENSIVE" }, ["Scudo Divino"] = { prio = 100, cat = "DEFENSIVE" },
    ["Divine Protection"] = { prio = 100, cat = "DEFENSIVE" }, ["Protezione Divina"] = { prio = 100, cat = "DEFENSIVE" },
    ["Blessing of Protection"] = { prio = 100, cat = "DEFENSIVE" }, ["Benedizione della Protezione"] = { prio = 100, cat = "DEFENSIVE" },
    ["Hand of Protection"] = { prio = 100, cat = "DEFENSIVE" }, ["Mano della Protezione"] = { prio = 100, cat = "DEFENSIVE" },
    ["Shield Wall"] = { prio = 100, cat = "DEFENSIVE" }, ["Muro di Scudi"] = { prio = 100, cat = "DEFENSIVE" },
    ["Last Stand"] = { prio = 100, cat = "DEFENSIVE" }, ["Ultima Difesa"] = { prio = 100, cat = "DEFENSIVE" },
    ["Ice Block"] = { prio = 100, cat = "DEFENSIVE" }, ["Blocco di Ghiaccio"] = { prio = 100, cat = "DEFENSIVE" },
    ["Dispersion"] = { prio = 100, cat = "DEFENSIVE" }, ["Dispersione"] = { prio = 100, cat = "DEFENSIVE" },
    ["Pain Suppression"] = { prio = 100, cat = "DEFENSIVE" }, ["Soppressione del Dolore"] = { prio = 100, cat = "DEFENSIVE" },
    ["Guardian Spirit"] = { prio = 100, cat = "DEFENSIVE" }, ["Spirito Guardiano"] = { prio = 100, cat = "DEFENSIVE" },
    ["Barkskin"] = { prio = 100, cat = "DEFENSIVE" }, ["Pelledura"] = { prio = 100, cat = "DEFENSIVE" },
    ["Survival Instincts"] = { prio = 100, cat = "DEFENSIVE" }, ["Istinto di Sopravvivenza"] = { prio = 100, cat = "DEFENSIVE" },
    ["Anti-Magic Shell"] = { prio = 100, cat = "DEFENSIVE" }, ["Scudo Antimagia"] = { prio = 100, cat = "DEFENSIVE" },
    ["Icebound Fortitude"] = { prio = 100, cat = "DEFENSIVE" }, ["Fermezza Glaciale"] = { prio = 100, cat = "DEFENSIVE" },
    ["Vampiric Blood"] = { prio = 100, cat = "DEFENSIVE" }, ["Sangue Vampirico"] = { prio = 100, cat = "DEFENSIVE" },
    ["Deterrence"] = { prio = 100, cat = "DEFENSIVE" }, ["Deterrenza"] = { prio = 100, cat = "DEFENSIVE" },
    ["Evasion"] = { prio = 100, cat = "DEFENSIVE" }, ["Evasione"] = { prio = 100, cat = "DEFENSIVE" },
    ["Cloak of Shadows"] = { prio = 100, cat = "DEFENSIVE" }, ["Manto d'Ombra"] = { prio = 100, cat = "DEFENSIVE" },
    ["Ardent Defender"] = { prio = 100, cat = "DEFENSIVE" }, ["Difensore Ardente"] = { prio = 100, cat = "DEFENSIVE" },
    ["Bloodlust"] = { prio = 100, cat = "DEFENSIVE" }, ["Brama di Sangue"] = { prio = 100, cat = "DEFENSIVE" },
    ["Heroism"] = { prio = 100, cat = "DEFENSIVE" }, ["Eroismo"] = { prio = 100, cat = "DEFENSIVE" },
    ["Time Warp"] = { prio = 100, cat = "DEFENSIVE" }, ["Distorsione Temporale"] = { prio = 100, cat = "DEFENSIVE" },
    ["Limited Invulnerability Potion"] = { prio = 100, cat = "DEFENSIVE" },
    ["Pozione d'Invulnerabilità Limitata"] = { prio = 100, cat = "DEFENSIVE" },

    -- Tier 2 (90-95): Externals, Absorbs & Saves
    ["Blessing of Sacrifice"] = { prio = 95, cat = "EXTERNAL" }, ["Benedizione del Sacrificio"] = { prio = 95, cat = "EXTERNAL" },
    ["Hand of Sacrifice"] = { prio = 95, cat = "EXTERNAL" }, ["Mano del Sacrificio"] = { prio = 95, cat = "EXTERNAL" },
    ["Blessing of Freedom"] = { prio = 92, cat = "EXTERNAL" }, ["Benedizione della Libertà"] = { prio = 92, cat = "EXTERNAL" },
    ["Hand of Freedom"] = { prio = 92, cat = "EXTERNAL" }, ["Mano della Libertà"] = { prio = 92, cat = "EXTERNAL" },
    ["Hand of Salvation"] = { prio = 90, cat = "EXTERNAL" }, ["Mano della Salvezza"] = { prio = 90, cat = "EXTERNAL" },
    ["Power Word: Shield"] = { prio = 90, cat = "EXTERNAL" }, ["Parola del Potere: Scudo"] = { prio = 90, cat = "EXTERNAL" },
    ["Fear Ward"] = { prio = 90, cat = "EXTERNAL" }, ["Difesa dalla Paura"] = { prio = 90, cat = "EXTERNAL" },
    ["Innervate"] = { prio = 90, cat = "EXTERNAL" }, ["Innervazione"] = { prio = 90, cat = "EXTERNAL" },
    ["Power Infusion"] = { prio = 90, cat = "EXTERNAL" }, ["Infusione di Potere"] = { prio = 90, cat = "EXTERNAL" },
    ["Spell Reflection"] = { prio = 90, cat = "EXTERNAL" }, ["Riflesso dell'Incantesimo"] = { prio = 90, cat = "EXTERNAL" },
    ["Frenzied Regeneration"] = { prio = 90, cat = "EXTERNAL" }, ["Rigenerazione Furiosa"] = { prio = 90, cat = "EXTERNAL" },
    ["Ice Barrier"] = { prio = 90, cat = "EXTERNAL" }, ["Barriera di Ghiaccio"] = { prio = 90, cat = "EXTERNAL" },
    ["Intervene"] = { prio = 90, cat = "EXTERNAL" }, ["Intervento"] = { prio = 90, cat = "EXTERNAL" },
    ["Free Action Potion"] = { prio = 90, cat = "EXTERNAL" }, ["Pozione d'Azione Libera"] = { prio = 90, cat = "EXTERNAL" },

    -- Tier 3 (80): Healer HoTs & Tank Maintenance Buffs
    ["Renew"] = { prio = 80, cat = "HOT" }, ["Rinnovamento"] = { prio = 80, cat = "HOT" },
    ["Prayer of Mending"] = { prio = 82, cat = "HOT" }, ["Preghiera di Guarigione"] = { prio = 82, cat = "HOT" },
    ["Rejuvenation"] = { prio = 80, cat = "HOT" }, ["Ringiovanimento"] = { prio = 80, cat = "HOT" },
    ["Regrowth"] = { prio = 80, cat = "HOT" }, ["Ricrescita"] = { prio = 80, cat = "HOT" },
    ["Lifebloom"] = { prio = 82, cat = "HOT" }, ["Fiore di Vita"] = { prio = 82, cat = "HOT" },
    ["Wild Growth"] = { prio = 82, cat = "HOT" }, ["Crescita Rigogliosa"] = { prio = 82, cat = "HOT" },
    ["Earth Shield"] = { prio = 85, cat = "HOT" }, ["Scudo di Terra"] = { prio = 85, cat = "HOT" },
    ["Riptide"] = { prio = 80, cat = "HOT" }, ["Risacca"] = { prio = 80, cat = "HOT" },
    ["Sacred Shield"] = { prio = 85, cat = "HOT" }, ["Scudo Sacro"] = { prio = 85, cat = "HOT" },
    ["Beacon of Light"] = { prio = 85, cat = "HOT" }, ["Faro di Luce"] = { prio = 85, cat = "HOT" },
    ["Holy Shield"] = { prio = 80, cat = "HOT" }, ["Scudo Benedetto"] = { prio = 80, cat = "HOT" },
    ["Shield Block"] = { prio = 82, cat = "HOT" }, ["Blocco con Scudo"] = { prio = 82, cat = "HOT" },
    ["Inspiration"] = { prio = 78, cat = "HOT" }, ["Ispirazione"] = { prio = 78, cat = "HOT" },
    ["Ancestral Fortitude"] = { prio = 78, cat = "HOT" }, ["Fermezza Ancestrale"] = { prio = 78, cat = "HOT" },
    ["Abolish Poison"] = { prio = 78, cat = "HOT" }, ["Abolizione del Veleno"] = { prio = 78, cat = "HOT" },
    ["Abolish Disease"] = { prio = 78, cat = "HOT" }, ["Abolizione della Malattia"] = { prio = 78, cat = "HOT" },

    -- Tier 4 (65): Shouts, Threat Redirects & Major Active Cooldowns
    ["Battle Shout"] = { prio = 65, cat = "COMBAT" }, ["Urlo di Battaglia"] = { prio = 65, cat = "COMBAT" },
    ["Commanding Shout"] = { prio = 65, cat = "COMBAT" }, ["Urlo di Comando"] = { prio = 65, cat = "COMBAT" },
    ["Misdirection"] = { prio = 72, cat = "COMBAT" }, ["Depistaggio"] = { prio = 72, cat = "COMBAT" },
    ["Tricks of the Trade"] = { prio = 72, cat = "COMBAT" }, ["Trucchi del Mestiere"] = { prio = 72, cat = "COMBAT" },
    ["Avenging Wrath"] = { prio = 70, cat = "COMBAT" }, ["Ira Vendicatrice"] = { prio = 70, cat = "COMBAT" },
    ["Tranquility"] = { prio = 75, cat = "COMBAT" }, ["Tranquillità"] = { prio = 75, cat = "COMBAT" },
    ["Divine Hymn"] = { prio = 75, cat = "COMBAT" }, ["Inno Divino"] = { prio = 75, cat = "COMBAT" },
    ["Hymn of Hope"] = { prio = 75, cat = "COMBAT" }, ["Inno della Speranza"] = { prio = 75, cat = "COMBAT" },
    ["Divine Plea"] = { prio = 65, cat = "COMBAT" }, ["Supplica Divina"] = { prio = 65, cat = "COMBAT" },
    ["Evocation"] = { prio = 65, cat = "COMBAT" }, ["Evocazione"] = { prio = 65, cat = "COMBAT" },
    ["Berserk"] = { prio = 68, cat = "COMBAT" },
    ["Recklessness"] = { prio = 68, cat = "COMBAT" }, ["Temerarietà"] = { prio = 68, cat = "COMBAT" },
    ["Death Wish"] = { prio = 68, cat = "COMBAT" }, ["Desiderio di Morte"] = { prio = 68, cat = "COMBAT" },
    ["Bestial Wrath"] = { prio = 68, cat = "COMBAT" }, ["Ira Bestiale"] = { prio = 68, cat = "COMBAT" },
    ["Rapid Fire"] = { prio = 65, cat = "COMBAT" }, ["Fuoco Rapido"] = { prio = 65, cat = "COMBAT" },
    ["Adrenaline Rush"] = { prio = 68, cat = "COMBAT" }, ["Scarica di Adrenalina"] = { prio = 68, cat = "COMBAT" },
    ["Icy Veins"] = { prio = 65, cat = "COMBAT" }, ["Vene Gelide"] = { prio = 65, cat = "COMBAT" },
    ["Arcane Power"] = { prio = 65, cat = "COMBAT" }, ["Potere Arcano"] = { prio = 65, cat = "COMBAT" },
    ["Stampeding Roar"] = { prio = 72, cat = "COMBAT" }, ["Ruggito Impetuoso"] = { prio = 72, cat = "COMBAT" },
    ["Sprint"] = { prio = 65, cat = "COMBAT" }, ["Scatto"] = { prio = 65, cat = "COMBAT" },
    ["Dash"] = { prio = 65, cat = "COMBAT" }, ["Scatto Felino"] = { prio = 65, cat = "COMBAT" },
}

local IMPORTANT_COMBAT_IDS = {
    [642]   = { prio = 100, cat = "DEFENSIVE" }, -- Divine Shield
    [498]   = { prio = 100, cat = "DEFENSIVE" }, -- Divine Protection
    [1022]  = { prio = 100, cat = "DEFENSIVE" }, -- Blessing/Hand of Protection
    [871]   = { prio = 100, cat = "DEFENSIVE" }, -- Shield Wall
    [12975] = { prio = 100, cat = "DEFENSIVE" }, -- Last Stand
    [45438] = { prio = 100, cat = "DEFENSIVE" }, -- Ice Block
    [47585] = { prio = 100, cat = "DEFENSIVE" }, -- Dispersion
    [33206] = { prio = 100, cat = "DEFENSIVE" }, -- Pain Suppression
    [47788] = { prio = 100, cat = "DEFENSIVE" }, -- Guardian Spirit
    [22812] = { prio = 100, cat = "DEFENSIVE" }, -- Barkskin
    [61336] = { prio = 100, cat = "DEFENSIVE" }, -- Survival Instincts
    [48707] = { prio = 100, cat = "DEFENSIVE" }, -- Anti-Magic Shell
    [48792] = { prio = 100, cat = "DEFENSIVE" }, -- Icebound Fortitude
    [55233] = { prio = 100, cat = "DEFENSIVE" }, -- Vampiric Blood
    [2825]  = { prio = 100, cat = "DEFENSIVE" }, -- Bloodlust
    [32182] = { prio = 100, cat = "DEFENSIVE" }, -- Heroism
    [80353] = { prio = 100, cat = "DEFENSIVE" }, -- Time Warp
    [6940]  = { prio = 95,  cat = "EXTERNAL" },  -- Hand/Blessing of Sacrifice
    [1044]  = { prio = 92,  cat = "EXTERNAL" },  -- Hand/Blessing of Freedom
    [1038]  = { prio = 90,  cat = "EXTERNAL" },  -- Hand of Salvation
    [6346]  = { prio = 90,  cat = "EXTERNAL" },  -- Fear Ward
    [29166] = { prio = 90,  cat = "EXTERNAL" },  -- Innervate
    [10060] = { prio = 90,  cat = "EXTERNAL" },  -- Power Infusion
    [23920] = { prio = 90,  cat = "EXTERNAL" },  -- Spell Reflection
    [20925] = { prio = 80,  cat = "HOT" },       -- Holy Shield
    [53601] = { prio = 85,  cat = "HOT" },       -- Sacred Shield
    [53563] = { prio = 85,  cat = "HOT" },       -- Beacon of Light
    [974]   = { prio = 85,  cat = "HOT" },       -- Earth Shield
    [33763] = { prio = 82,  cat = "HOT" },       -- Lifebloom
    [48438] = { prio = 82,  cat = "HOT" },       -- Wild Growth
    [33076] = { prio = 82,  cat = "HOT" },       -- Prayer of Mending
    [61295] = { prio = 80,  cat = "HOT" },       -- Riptide
    [2565]  = { prio = 82,  cat = "HOT" },       -- Shield Block
    [31884] = { prio = 70,  cat = "COMBAT" },    -- Avenging Wrath
    [34477] = { prio = 72,  cat = "COMBAT" },    -- Misdirection
    [57934] = { prio = 72,  cat = "COMBAT" },    -- Tricks of the Trade
}

local function SafeSetAuraTexture(tex, rawIcon, fallbackIcon)
    if not tex then return end
    local okTex = false
    if IsSecretVal(rawIcon) then
        okTex = pcall(tex.SetTexture, tex, rawIcon)
    elseif rawIcon ~= nil then
        okTex = pcall(tex.SetTexture, tex, rawIcon)
    end
    if not okTex then
        tex:SetTexture(fallbackIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
    end
end

local function ApplyAuraSlotCooldown(cdFrame, auraEntry)
    if not cdFrame then return end
    local dur = (auraEntry and tonumber(auraEntry.duration)) or 0
    local expTime = (auraEntry and tonumber(auraEntry.expirationTime)) or 0
    if dur > 0 and expTime > 0 then
        local startTime = expTime - dur
        if startTime >= 0 then
            local now = (GetTime and GetTime()) or 0
            if expTime > now then
                local okCd = pcall(cdFrame.SetCooldown, cdFrame, startTime, dur)
                if okCd then
                    cdFrame:Show()
                    return
                end
            end
        end
    end
    if auraEntry and auraEntry.durationObj and cdFrame.SetCooldownFromDurationObject then
        local okObj = pcall(cdFrame.SetCooldownFromDurationObject, cdFrame, auraEntry.durationObj)
        if okObj then
            cdFrame:Show()
            return
        end
    end
    pcall(cdFrame.Clear, cdFrame)
    cdFrame:Hide()
end

local GRID_UNITS = { "player", "party1", "party2", "party3", "party4" }
local RAID_UNITS = {}
for r = 1, 40 do
    RAID_UNITS[r] = "raid" .. r
end

local function IsInRaidGroupNow()
    if IsInRaid and SafeBoolean(SafeCall(IsInRaid), false) == true then
        return true
    end
    return SafeUnitExists("raid1")
end

local function GetActiveGroupUnits()
    return IsInRaidGroupNow() and RAID_UNITS or GRID_UNITS
end
local knownAuraMetaByUnit = {}
local lastGuidByUnit = {}
local lastNameByUnit = {}
local lastGuidByName = {}

local combatBuffCacheByKey = {}
local combatCastBuffsByKey = {}
local combatDebuffCacheByKey = {}
local pendingCastTargets = {}
local playerPreCombatBuffFrameCount = nil

local function RememberUnitIdentity(unit, guid, name)
    if not unit then return end
    if guid then
        lastGuidByUnit[unit] = guid
    end
    if name then
        lastNameByUnit[unit] = name
        if guid then
            lastGuidByName[name] = guid
        end
    end
end

local function ClearUnitSlotMetadata(unit)
    if unit and knownAuraMetaByUnit[unit] then
        knownAuraMetaByUnit[unit] = nil
    end
end

local function GetUnitCacheKey(unit)
    local liveGuid = SafeUnitGUID(unit)
    local liveName = SafeUnitName(unit)
    if liveGuid then
        RememberUnitIdentity(unit, liveGuid, liveName)
        return liveGuid
    elseif liveName then
        if lastGuidByName[liveName] and not lastGuidByUnit[unit] then
            lastGuidByUnit[unit] = lastGuidByName[liveName]
        end
        lastNameByUnit[unit] = liveName
        return lastGuidByUnit[unit] or lastGuidByName[liveName] or liveName or unit
    end
    return (unit and lastGuidByUnit[unit]) or unit
end

local function ResolvePartyUnitByName(targetName)
    if not IsSafeStr(targetName) then return nil end
    local shortTarget = targetName:match("^([^%-]+)") or targetName
    for _, u in ipairs(GetActiveGroupUnits()) do
        if SafeUnitExists(u) then
            local uName = SafeUnitName(u)
            if uName then
                local shortUnit = uName:match("^([^%-]+)") or uName
                if uName == targetName or shortUnit == shortTarget then
                    return u
                end
            elseif lastNameByUnit[u] then
                local shortCached = lastNameByUnit[u]:match("^([^%-]+)") or lastNameByUnit[u]
                if lastNameByUnit[u] == targetName or shortCached == shortTarget then
                    return u
                end
            end
        end
    end
    return nil
end

local function ReadBlizzAuraIcon(cf)
    if not cf then return nil end
    local iconObj = cf.Icon or cf.icon
    if not iconObj or not iconObj.GetTexture then return nil end
    local okTx, rawTx = pcall(iconObj.GetTexture, iconObj)
    if not okTx or rawTx == nil then return nil end
    if IsSecretVal(rawTx) then
        return rawTx, "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    if rawTx == 0 or rawTx == "" then return nil end
    return rawTx, rawTx
end

local function ClassifyBorderColorRegion(border, dispels)
    if not border or IsForbiddenObj(border) or not border.IsShown then
        return "none", false, false, nil
    end
    local okSh, shown = pcall(border.IsShown, border)
    if not okSh or SafeBoolean(shown, false) ~= true then
        return "none", false, false, nil
    end
    if border.GetAlpha then
        local okA, alphaVal = pcall(border.GetAlpha, border)
        if okA and not IsSecretVal(alphaVal) and type(alphaVal) == "number" and alphaVal <= 0.05 then
            return "none", false, false, nil
        end
    end
    if not border.GetVertexColor then return "none", false, false, nil end
    local okCol, r, g, b, a = pcall(border.GetVertexColor, border)
    if not okCol or r == nil or g == nil or b == nil then
        return "none", false, false, nil
    end
    if not IsSecretVal(a) and type(a) == "number" and a <= 0.05 then
        return "none", false, false, nil
    end
    if IsSecretVal(r) or IsSecretVal(g) or IsSecretVal(b) or IsSecretVal(a) then
        local colorObj = {
            GetRGBA = function()
                return r, g, b, (a ~= nil and a or 1)
            end,
        }
        return "none", false, false, colorObj
    end
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        return "none", false, false, nil
    end
    local school = "none"
    if b > r + 0.18 and b > g + 0.05 then
        school = "Magic"
    elseif r > g + 0.12 and b > g + 0.12 then
        school = "Curse"
    elseif r > b + 0.20 and g > b + 0.08 then
        school = "Disease"
    elseif g > r + 0.12 and g > b + 0.08 then
        school = "Poison"
    end
    local canDispel = (school ~= "none") and (dispels and dispels[school] == true) or false
    return school, canDispel, canDispel, nil
end

local function ClassifyBlizzBorderColor(cf, dispels)
    if not cf then return "none", false, false, nil end
    for _, border in ipairs({ cf.DebuffBorder, cf.Border, cf.border }) do
        if border then
            local sc, canD, ver, secCol = ClassifyBorderColorRegion(border, dispels)
            if canD or sc ~= "none" or secCol ~= nil then
                return sc, canD, ver, secCol
            end
        end
    end
    return "none", false, false, nil
end

local function FindBlizzardCompactFrameForUnit(unit)
    if not unit then return nil end
    local function Matches(f)
        if not f or IsForbiddenObj(f) then return false end
        local okSh, sh = pcall(function() return f.IsShown and f:IsShown() end)
        if not okSh or SafeBoolean(sh, false) ~= true then return false end
        local mfUnit = f.displayedUnit or f.unit
        return mfUnit ~= nil and SafeUnitIsUnit(mfUnit, unit)
    end

    for i = 1, 5 do
        local cpf = _G["CompactPartyFrameMember" .. i]
        if Matches(cpf) then return cpf end
    end

    local crfc = _G["CompactRaidFrameContainer"]
    if crfc and not IsForbiddenObj(crfc) then
        local okSh, sh = pcall(crfc.IsShown, crfc)
        if okSh and SafeBoolean(sh, false) == true then
            for i = 1, 40 do
                local crf = _G["CompactRaidFrame" .. i]
                if Matches(crf) then return crf end
            end
            if CompactRaidFrameContainer_ApplyToFrames then
                local found = nil
                pcall(CompactRaidFrameContainer_ApplyToFrames, crfc, "normal", function(f)
                    if not found and Matches(f) then found = f end
                end)
                if found then return found end
            end
        end
    end
    return nil
end

local function ReadCompactDispelOverlay(cpf, dispels)
    local ov = cpf and cpf.DispelOverlay
    if not ov or IsForbiddenObj(ov) or not ov.IsShown then return nil end
    local okSh, sh = pcall(ov.IsShown, ov)
    if not okSh or SafeBoolean(sh, false) ~= true then return nil end
    if ov.GetAlpha then
        local okA, alphaVal = pcall(ov.GetAlpha, ov)
        if okA and not IsSecretVal(alphaVal) and type(alphaVal) == "number" and alphaVal <= 0.05 then
            return nil
        end
    end

    local regionsToCheck = {}
    local seenReg = {}
    local function QueueReg(rg)
        if rg and not IsForbiddenObj(rg) and not seenReg[rg] then
            seenReg[rg] = true
            regionsToCheck[#regionsToCheck + 1] = rg
        end
    end
    QueueReg(ov.Border)
    QueueReg(ov.Gradient)
    QueueReg(ov.Background)
    if ov.GetRegions then
        local okR, regs = pcall(function() return { ov:GetRegions() } end)
        if okR and type(regs) == "table" then
            for _, rg in ipairs(regs) do QueueReg(rg) end
        end
    end
    if ov.GetChildren then
        local okC, kids = pcall(function() return { ov:GetChildren() } end)
        if okC and type(kids) == "table" then
            for _, ch in ipairs(kids) do
                if ch and not IsForbiddenObj(ch) then
                    local okChSh, chSh = pcall(function() return ch.IsShown and ch:IsShown() end)
                    if okChSh and SafeBoolean(chSh, false) == true and ch.GetRegions then
                        local okCR, cRegs = pcall(function() return { ch:GetRegions() } end)
                        if okCR and type(cRegs) == "table" then
                            for _, rg in ipairs(cRegs) do QueueReg(rg) end
                        end
                    end
                end
            end
        end
    end

    local shownCount = 0
    local bestSchool, bestVerified, bestSecCol = "none", false, nil
    for _, rg in ipairs(regionsToCheck) do
        local okRSh, rSh = pcall(function() return rg.IsShown and rg:IsShown() end)
        if okRSh and SafeBoolean(rSh, false) == true then
            local alphaOk = true
            if rg.GetAlpha then
                local okRA, rA = pcall(rg.GetAlpha, rg)
                if okRA and not IsSecretVal(rA) and type(rA) == "number" and rA <= 0.05 then
                    alphaOk = false
                end
            end
            if alphaOk then
                local sc, _, ver, secCol = ClassifyBorderColorRegion(rg, dispels)
                local colVisible = true
                if rg.GetVertexColor then
                    local okVC, _, _, _, vcA = pcall(rg.GetVertexColor, rg)
                    if okVC and not IsSecretVal(vcA) and type(vcA) == "number" and vcA <= 0.05 then
                        colVisible = false
                    end
                end
                if colVisible then
                    shownCount = shownCount + 1
                    if ver and not bestVerified then
                        bestSchool, bestVerified, bestSecCol = sc, true, nil
                    elseif secCol and not bestVerified and not bestSecCol then
                        bestSecCol = secCol
                    end
                end
            end
        end
    end

    if shownCount == 0 then
        return nil
    end

    local rawTx, safeTx = nil, "Interface\\Icons\\INV_Misc_QuestionMark"
    local iconObj = ov.Icon or ov.DispelIcon
    if iconObj then
        local rT, sT = ReadBlizzAuraIcon({ Icon = iconObj })
        if rT ~= nil then rawTx, safeTx = rT, sT end
    end

    return {
        index              = 1,
        auraFilter         = "BLIZZ_CUF_DISPEL_OV",
        fromDispelOverlay  = true,
        name               = "Debuff",
        icon               = safeTx,
        rawIcon            = rawTx,
        count              = 0,
        dispelType         = bestSchool,
        dispelTypeVerified = bestVerified,
        canDispel          = true,
        secretColorObj     = bestSecCol,
        duration           = 0,
        expirationTime     = 0,
    }
end

local function CollectBlizzardPlayerBuffFrames()
    local out = {}
    local bf = _G["BuffFrame"]
    if not bf or type(bf.auraFrames) ~= "table" then return out end
    for _, af in ipairs(bf.auraFrames) do
        local okSh, shown = pcall(function() return af and af.IsShown and af:IsShown() end)
        if okSh and SafeBoolean(shown, false) == true then
            local rawTx, safeTx = ReadBlizzAuraIcon(af)
            if rawTx ~= nil then
                out[#out + 1] = {
                    rawIcon = rawTx,
                    icon    = safeTx,
                }
            end
        end
    end
    return out
end

local function CollectBlizzardDebuffFrames(unit, dispels)
    local out = {}
    if not unit then return out end
    local seenFrames = {}

    local function PushAuraButton(af, filterTag, forceCanDispel)
        if not af or IsForbiddenObj(af) or seenFrames[af] then return nil end
        local okSh, shown = pcall(function() return af.IsShown and af:IsShown() end)
        if not okSh or SafeBoolean(shown, false) ~= true then return nil end
        local rawTx, safeTx = ReadBlizzAuraIcon(af)
        if rawTx == nil then return nil end
        seenFrames[af] = true
        local school, canDispel, verified, secCol = ClassifyBlizzBorderColor(af, dispels)
        if forceCanDispel then canDispel = true end
        local entry = {
            index              = #out + 1,
            auraFilter         = filterTag,
            name               = "Debuff",
            icon               = safeTx,
            rawIcon            = rawTx,
            count              = 0,
            dispelType         = school,
            dispelTypeVerified = verified,
            canDispel          = canDispel,
            secretColorObj     = secCol,
            duration           = 0,
            expirationTime     = 0,
        }
        out[#out + 1] = entry
        return entry
    end

    local cpf = FindBlizzardCompactFrameForUnit(unit)
    local overlayEntry = nil
    if cpf then
        if type(cpf.dispelDebuffFrames) == "table" then
            for _, df in ipairs(cpf.dispelDebuffFrames) do
                PushAuraButton(df, "BLIZZ_CUF_DISPEL_BTN", true)
            end
        end
        overlayEntry = ReadCompactDispelOverlay(cpf, dispels)
        if overlayEntry then
            overlayEntry.index = #out + 1
            out[#out + 1] = overlayEntry
        end
        if type(cpf.debuffFrames) == "table" then
            for _, df in ipairs(cpf.debuffFrames) do
                PushAuraButton(df, "BLIZZ_CUF_DEBUFF", false)
            end
        end
    end

    local function MergeOverlayMeta(ovEntry, entries)
        if not ovEntry or ovEntry.rawIcon ~= nil then return nil end
        local matchSrc = nil
        for _, pe in ipairs(entries) do
            if pe ~= ovEntry and pe.rawIcon ~= nil then
                if pe.canDispel or pe.secretColorObj then
                    matchSrc = pe
                    break
                elseif not matchSrc then
                    matchSrc = pe
                end
            end
        end
        if not matchSrc then return nil end
        ovEntry.rawIcon = matchSrc.rawIcon
        ovEntry.icon = matchSrc.icon
        if not ovEntry.secretColorObj then
            ovEntry.secretColorObj = matchSrc.secretColorObj
        end
        if matchSrc.dispelTypeVerified and not ovEntry.dispelTypeVerified then
            ovEntry.dispelType = matchSrc.dispelType
            ovEntry.dispelTypeVerified = true
        end
        return matchSrc
    end

    local function RemoveEntryFromOut(targetEntry, fromIdx)
        if not targetEntry then return end
        for idx = #out, (fromIdx or 1), -1 do
            if out[idx] == targetEntry then
                table.remove(out, idx)
                return
            end
        end
    end

    if SafeUnitIsUnit(unit, "player") then
        local df = _G["DebuffFrame"]
        if df and type(df.auraFrames) == "table" then
            local startIdx = #out + 1
            for i = 1, math.min(16, #df.auraFrames) do
                PushAuraButton(df.auraFrames[i], "BLIZZ_DEBUFF", false)
            end
            RemoveEntryFromOut(MergeOverlayMeta(overlayEntry, out), startIdx)
        end
        return out
    end

    local pf = _G["PartyFrame"]
    if pf then
        local matchedFrame = nil
        for mIdx = 1, 4 do
            local mf = pf["MemberFrame" .. mIdx]
            if mf then
                local mfUnit = mf.displayedUnit or mf.unit
                if mfUnit and SafeUnitIsUnit(mfUnit, unit) then
                    matchedFrame = mf
                    break
                end
            end
        end
        if not matchedFrame and pf.PartyMemberFramePool and pf.PartyMemberFramePool.EnumerateActive then
            pcall(function()
                for mf in pf.PartyMemberFramePool:EnumerateActive() do
                    local mfUnit = mf and (mf.displayedUnit or mf.unit)
                    if mfUnit and SafeUnitIsUnit(mfUnit, unit) then
                        matchedFrame = mf
                        break
                    end
                end
            end)
        end
        if matchedFrame then
            if matchedFrame.AuraFramePool and matchedFrame.AuraFramePool.EnumerateActive then
                pcall(function()
                    for af in matchedFrame.AuraFramePool:EnumerateActive() do
                        PushAuraButton(af, "BLIZZ_PARTY_DEBUFF", false)
                    end
                end)
            end
            if matchedFrame.AuraFrameContainer and matchedFrame.AuraFrameContainer.GetChildren then
                local okC, kids = pcall(function() return { matchedFrame.AuraFrameContainer:GetChildren() } end)
                if okC and type(kids) == "table" then
                    for _, ch in ipairs(kids) do
                        PushAuraButton(ch, "BLIZZ_PARTY_DEBUFF", false)
                    end
                end
            end
        end
    end

    for mIdx = 1, 4 do
        local pmf = _G["PartyMemberFrame" .. mIdx]
        if pmf and not IsForbiddenObj(pmf) then
            local mfUnit = pmf.unit or ("party" .. mIdx)
            if SafeUnitIsUnit(mfUnit, unit) then
                for dIdx = 1, 4 do
                    local debBtn = _G["PartyMemberFrame" .. mIdx .. "Debuff" .. dIdx]
                    PushAuraButton(debBtn, "BLIZZ_LEGACY_PARTY_DEBUFF", false)
                end
                break
            end
        end
    end
    RemoveEntryFromOut(MergeOverlayMeta(overlayEntry, out), 1)
    return out
end

-- Spell name -> combat buff metadata (handles all spell ranks during combat when C_UnitAuras is secret-blocked)
local COMBAT_CAST_BUFF_SPELLS = {
    -- Paladin
    ["Blessing of Wisdom"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Benedizione della Saggezza"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Greater Blessing of Wisdom"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF", group = true },
    ["Blessing of Kings"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Benedizione dei Re"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Greater Blessing of Kings"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF", group = true },
    ["Blessing of Might"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Benedizione della Potenza"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Greater Blessing of Might"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF", group = true },
    ["Blessing of Sanctuary"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Benedizione del Rifugio"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Blessing of Protection"] = { dur = 10, prio = 100, cat = "DEFENSIVE" }, ["Benedizione della Protezione"] = { dur = 10, prio = 100, cat = "DEFENSIVE" },
    ["Hand of Protection"] = { dur = 10, prio = 100, cat = "DEFENSIVE" }, ["Mano della Protezione"] = { dur = 10, prio = 100, cat = "DEFENSIVE" },
    ["Blessing of Freedom"] = { dur = 10, prio = 92, cat = "EXTERNAL" }, ["Benedizione della Libertà"] = { dur = 10, prio = 92, cat = "EXTERNAL" },
    ["Hand of Freedom"] = { dur = 10, prio = 92, cat = "EXTERNAL" }, ["Mano della Libertà"] = { dur = 10, prio = 92, cat = "EXTERNAL" },
    ["Blessing of Sacrifice"] = { dur = 12, prio = 95, cat = "EXTERNAL" }, ["Benedizione del Sacrificio"] = { dur = 12, prio = 95, cat = "EXTERNAL" },
    ["Hand of Sacrifice"] = { dur = 12, prio = 95, cat = "EXTERNAL" }, ["Mano del Sacrificio"] = { dur = 12, prio = 95, cat = "EXTERNAL" },
    ["Hand of Salvation"] = { dur = 10, prio = 90, cat = "EXTERNAL" }, ["Mano della Salvezza"] = { dur = 10, prio = 90, cat = "EXTERNAL" },
    ["Sacred Shield"] = { dur = 30, prio = 85, cat = "HOT" }, ["Scudo Sacro"] = { dur = 30, prio = 85, cat = "HOT" },
    ["Beacon of Light"] = { dur = 60, prio = 85, cat = "HOT" }, ["Faro di Luce"] = { dur = 60, prio = 85, cat = "HOT" },
    ["Holy Shield"] = { dur = 10, prio = 80, cat = "HOT", selfOnly = true }, ["Scudo Benedetto"] = { dur = 10, prio = 80, cat = "HOT", selfOnly = true },
    ["Divine Shield"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Scudo Divino"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Divine Protection"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Protezione Divina"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Avenging Wrath"] = { dur = 20, prio = 72, cat = "COMBAT", selfOnly = true }, ["Ira Vendicatrice"] = { dur = 20, prio = 72, cat = "COMBAT", selfOnly = true },
    ["Divine Plea"] = { dur = 15, prio = 65, cat = "COMBAT", selfOnly = true }, ["Supplica Divina"] = { dur = 15, prio = 65, cat = "COMBAT", selfOnly = true },
    -- Priest
    ["Power Word: Shield"] = { dur = 30, prio = 85, cat = "HOT" }, ["Parola del Potere: Scudo"] = { dur = 30, prio = 85, cat = "HOT" },
    ["Renew"] = { dur = 15, prio = 80, cat = "HOT" }, ["Rinnovamento"] = { dur = 15, prio = 80, cat = "HOT" },
    ["Prayer of Mending"] = { dur = 30, prio = 82, cat = "HOT" }, ["Preghiera di Guarigione"] = { dur = 30, prio = 82, cat = "HOT" },
    ["Power Word: Fortitude"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Parola del Potere: Fermezza"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Prayer of Fortitude"] = { dur = 3600, prio = 48, cat = "PLAYER_BUFF", group = true },
    ["Divine Spirit"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Spirito Divino"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Shadow Protection"] = { dur = 600, prio = 45, cat = "PLAYER_BUFF" }, ["Protezione dall'Ombra"] = { dur = 600, prio = 45, cat = "PLAYER_BUFF" },
    ["Fear Ward"] = { dur = 180, prio = 90, cat = "EXTERNAL" }, ["Difesa dalla Paura"] = { dur = 180, prio = 90, cat = "EXTERNAL" },
    ["Pain Suppression"] = { dur = 8, prio = 100, cat = "DEFENSIVE" }, ["Soppressione del Dolore"] = { dur = 8, prio = 100, cat = "DEFENSIVE" },
    ["Guardian Spirit"] = { dur = 10, prio = 100, cat = "DEFENSIVE" }, ["Spirito Guardiano"] = { dur = 10, prio = 100, cat = "DEFENSIVE" },
    ["Power Infusion"] = { dur = 15, prio = 90, cat = "EXTERNAL" }, ["Infusione di Potere"] = { dur = 15, prio = 90, cat = "EXTERNAL" },
    ["Dispersion"] = { dur = 6, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Dispersione"] = { dur = 6, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    -- Druid
    ["Rejuvenation"] = { dur = 15, prio = 80, cat = "HOT" }, ["Ringiovanimento"] = { dur = 15, prio = 80, cat = "HOT" },
    ["Regrowth"] = { dur = 21, prio = 80, cat = "HOT" }, ["Ricrescita"] = { dur = 21, prio = 80, cat = "HOT" },
    ["Lifebloom"] = { dur = 7, prio = 82, cat = "HOT" }, ["Fiore di Vita"] = { dur = 7, prio = 82, cat = "HOT" },
    ["Wild Growth"] = { dur = 7, prio = 82, cat = "HOT", group = true }, ["Crescita Rigogliosa"] = { dur = 7, prio = 82, cat = "HOT", group = true },
    ["Mark of the Wild"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" }, ["Marchio Selvaggio"] = { dur = 1800, prio = 48, cat = "PLAYER_BUFF" },
    ["Gift of the Wild"] = { dur = 3600, prio = 48, cat = "PLAYER_BUFF", group = true },
    ["Innervate"] = { dur = 10, prio = 90, cat = "EXTERNAL" }, ["Innervazione"] = { dur = 10, prio = 90, cat = "EXTERNAL" },
    ["Barkskin"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Pelledura"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Survival Instincts"] = { dur = 20, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Istinto di Sopravvivenza"] = { dur = 20, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    -- Shaman
    ["Earth Shield"] = { dur = 600, prio = 85, cat = "HOT" }, ["Scudo di Terra"] = { dur = 600, prio = 85, cat = "HOT" },
    ["Riptide"] = { dur = 15, prio = 80, cat = "HOT" }, ["Risacca"] = { dur = 15, prio = 80, cat = "HOT" },
    ["Bloodlust"] = { dur = 40, prio = 100, cat = "DEFENSIVE", group = true }, ["Brama di Sangue"] = { dur = 40, prio = 100, cat = "DEFENSIVE", group = true },
    ["Heroism"] = { dur = 40, prio = 100, cat = "DEFENSIVE", group = true }, ["Eroismo"] = { dur = 40, prio = 100, cat = "DEFENSIVE", group = true },
    -- Mage / Warrior / Rogue / DK
    ["Arcane Intellect"] = { dur = 1800, prio = 45, cat = "PLAYER_BUFF" }, ["Intelletto Arcano"] = { dur = 1800, prio = 45, cat = "PLAYER_BUFF" },
    ["Arcane Brilliance"] = { dur = 3600, prio = 45, cat = "PLAYER_BUFF", group = true },
    ["Ice Block"] = { dur = 10, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Blocco di Ghiaccio"] = { dur = 10, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Shield Wall"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Muro di Scudi"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Last Stand"] = { dur = 20, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Ultima Difesa"] = { dur = 20, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Battle Shout"] = { dur = 120, prio = 65, cat = "COMBAT", group = true }, ["Urlo di Battaglia"] = { dur = 120, prio = 65, cat = "COMBAT", group = true },
    ["Commanding Shout"] = { dur = 120, prio = 65, cat = "COMBAT", group = true }, ["Urlo di Comando"] = { dur = 120, prio = 65, cat = "COMBAT", group = true },
    ["Anti-Magic Shell"] = { dur = 5, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Scudo Antimagia"] = { dur = 5, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Icebound Fortitude"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true }, ["Fermezza Glaciale"] = { dur = 12, prio = 100, cat = "DEFENSIVE", selfOnly = true },
    ["Evasion"] = { dur = 15, prio = 95, cat = "DEFENSIVE", selfOnly = true }, ["Evasione"] = { dur = 15, prio = 95, cat = "DEFENSIVE", selfOnly = true },
    ["Cloak of Shadows"] = { dur = 5, prio = 98, cat = "DEFENSIVE", selfOnly = true }, ["Manto d'Ombra"] = { dur = 5, prio = 98, cat = "DEFENSIVE", selfOnly = true },
    ["Abolish Poison"] = { dur = 12, prio = 78, cat = "HOT" }, ["Abolizione del Veleno"] = { dur = 12, prio = 78, cat = "HOT" },
    ["Abolish Disease"] = { dur = 20, prio = 78, cat = "HOT" }, ["Abolizione della Malattia"] = { dur = 20, prio = 78, cat = "HOT" },
}

local COMBAT_DISPEL_SPELLS = {
    ["Cleanse"] = { Magic = true, Poison = true, Disease = true }, ["Purificazione"] = { Magic = true, Poison = true, Disease = true },
    ["Purify"] = { Poison = true, Disease = true }, ["Purifica"] = { Poison = true, Disease = true },
    ["Dispel Magic"] = { Magic = true }, ["Dissoluzione Magia"] = { Magic = true }, ["Dissolvi Magia"] = { Magic = true },
    ["Cure Disease"] = { Disease = true }, ["Cura Malattia"] = { Disease = true },
    ["Abolish Disease"] = { Disease = true }, ["Abolizione della Malattia"] = { Disease = true },
    ["Cure Poison"] = { Poison = true }, ["Cura Veleno"] = { Poison = true },
    ["Abolish Poison"] = { Poison = true }, ["Abolizione del Veleno"] = { Poison = true },
    ["Remove Curse"] = { Curse = true }, ["Rimuovi Maledizione"] = { Curse = true },
    ["Remove Lesser Curse"] = { Curse = true }, ["Rimozione Maledizione Minore"] = { Curse = true },
    ["Cleanse Spirit"] = { Curse = true, Poison = true, Disease = true }, ["Purificazione Spirituale"] = { Curse = true, Poison = true, Disease = true },
}

local function GetSpellNameAndIconSafe(spellId)
    if not IsAccessibleVal(spellId) then return nil, nil end
    local name, icon
    if C_Spell and C_Spell.GetSpellInfo then
        local okI, info = pcall(C_Spell.GetSpellInfo, spellId)
        if okI and type(info) == "table" then
            name = IsSafeStr(info.name) and info.name or nil
            icon = IsAccessibleVal(info.iconID) and info.iconID or nil
        end
    end
    if not name and GetSpellInfo then
        local okS, sName, _, sIcon = pcall(GetSpellInfo, spellId)
        if okS then
            name = IsSafeStr(sName) and sName or nil
            icon = IsAccessibleVal(sIcon) and sIcon or nil
        end
    end
    if not icon and C_Spell and C_Spell.GetSpellTexture then
        local okT, tx = pcall(C_Spell.GetSpellTexture, spellId)
        if okT and IsAccessibleVal(tx) then icon = tx end
    end
    return name, icon
end

local function StampCombatCastBuff(unit, casterUnit, spellName, spellId, icon, meta)
    if not unit or not SafeUnitExists(unit) then return end
    local uKey = GetUnitCacheKey(unit)
    if not uKey then return end
    local now = (GetTime and SafeCall(GetTime)) or 0
    combatCastBuffsByKey[uKey] = combatCastBuffsByKey[uKey] or {}
    local list = combatCastBuffsByKey[uKey]
    local isMine = SafeUnitIsUnit(casterUnit, "player")
    for idx = #list, 1, -1 do
        local ex = list[idx]
        if (ex.expirationTime and ex.expirationTime > 0 and ex.expirationTime <= now)
            or (spellName and (ex.readableName == spellName or ex.name == spellName))
            or (spellId and ex.spellId == spellId) then
            table.remove(list, idx)
        end
    end
    list[#list + 1] = {
        index          = 1,
        auraFilter     = "COMBAT_CAST",
        name           = spellName or "Buff",
        readableName   = spellName,
        icon           = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        rawIcon        = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        count          = 1,
        duration       = meta.dur or 15,
        expirationTime = (meta.dur and meta.dur > 0) and (now + meta.dur) or 0,
        source         = casterUnit,
        isPlayerBuff   = isMine,
        isVerifiedMine = isMine,
        spellId        = spellId,
        priority       = meta.prio or 60,
        dbmCat         = meta.cat or "COMBAT",
    }
end

local function HandleCombatSpellCastSent(casterUnit, targetName, castGUID, spellId)
    if not IsSafeStr(castGUID) then return end
    pendingCastTargets[castGUID] = {
        targetName = IsSafeStr(targetName) and targetName or nil,
        spellId    = IsAccessibleVal(spellId) and spellId or nil,
        ts         = (GetTime and SafeCall(GetTime)) or 0,
    }
end

local function HandleCombatSpellCastSucceeded(casterUnit, castGUID, spellId)
    local uStr = casterUnit and tostring(casterUnit) or ""
    if not casterUnit or not (SafeUnitIsUnit(casterUnit, "player") or uStr:match("^party%d+$") or uStr:match("^raid%d+$")) then
        return
    end
    local pending = IsSafeStr(castGUID) and pendingCastTargets[castGUID] or nil
    if IsSafeStr(castGUID) then pendingCastTargets[castGUID] = nil end
    local resolvedSpellId = IsAccessibleVal(spellId) and spellId or (pending and pending.spellId) or nil
    local spellName, spellIcon = GetSpellNameAndIconSafe(resolvedSpellId)
    if not spellName then return end

    local activeUnits = GetActiveGroupUnits()
    local dispelSchools = COMBAT_DISPEL_SPELLS[spellName]
    local targetUnit = (pending and pending.targetName and ResolvePartyUnitByName(pending.targetName)) or nil
    if not targetUnit and SafeUnitIsUnit(casterUnit, "player") then
        if SafeUnitExists("target") and SafeBoolean(SafeCall(UnitIsFriend, "player", "target"), false) == true then
            for _, u in ipairs(activeUnits) do
                if SafeUnitExists(u) and SafeUnitIsUnit("target", u) then
                    targetUnit = u
                    break
                end
            end
        end
    end
    if not targetUnit then targetUnit = casterUnit end

    if dispelSchools and targetUnit then
        local tKey = GetUnitCacheKey(targetUnit)
        local debList = tKey and combatDebuffCacheByKey[tKey]
        if type(debList) == "table" then
            for idx = #debList, 1, -1 do
                local d = debList[idx]
                if d and d.dispelType and dispelSchools[d.dispelType] then
                    table.remove(debList, idx)
                end
            end
        end
    end

    local meta = COMBAT_CAST_BUFF_SPELLS[spellName]
    if meta then
        if meta.group then
            for _, u in ipairs(activeUnits) do
                if SafeUnitExists(u) then
                    StampCombatCastBuff(u, casterUnit, spellName, resolvedSpellId, spellIcon, meta)
                end
            end
        elseif meta.selfOnly then
            StampCombatCastBuff(casterUnit, casterUnit, spellName, resolvedSpellId, spellIcon, meta)
        else
            StampCombatCastBuff(targetUnit, casterUnit, spellName, resolvedSpellId, spellIcon, meta)
        end
    end
end

function FP:GetCombatFallbackBuffs(unit)
    local out = {}
    if not unit or not SafeUnitExists(unit) then return out end
    local uKey = GetUnitCacheKey(unit)
    local now = (GetTime and SafeCall(GetTime)) or 0
    local seenNames = {}
    local seenIcons = {}

    local function PushEntry(entry)
        if not entry then return end
        if entry.expirationTime and entry.expirationTime > 0 and entry.expirationTime <= now then
            return
        end
        local nm = entry.readableName or entry.name
        if nm and nm ~= "Buff" and seenNames[nm] then return end
        if IsAccessibleVal(entry.rawIcon) and seenIcons[entry.rawIcon] then return end
        if nm and nm ~= "Buff" then seenNames[nm] = true end
        if IsAccessibleVal(entry.rawIcon) then seenIcons[entry.rawIcon] = true end
        out[#out + 1] = entry
    end

    local castList = uKey and combatCastBuffsByKey[uKey]
    if type(castList) == "table" then
        for idx = #castList, 1, -1 do
            if castList[idx].expirationTime and castList[idx].expirationTime > 0 and castList[idx].expirationTime <= now then
                table.remove(castList, idx)
            else
                PushEntry(castList[idx])
            end
        end
    end

    local cached = uKey and combatBuffCacheByKey[uKey]
    if type(cached) == "table" and type(cached.buffs) == "table" then
        for _, entry in ipairs(cached.buffs) do
            PushEntry(entry)
        end
    end

    if SafeUnitIsUnit(unit, "player") then
        local liveFrames = CollectBlizzardPlayerBuffFrames()
        if playerPreCombatBuffFrameCount ~= nil then
            if #liveFrames > playerPreCombatBuffFrameCount then
                for idx = playerPreCombatBuffFrameCount + 1, #liveFrames do
                    local lf = liveFrames[idx]
                    out[#out + 1] = {
                        index          = idx,
                        auraFilter     = "BLIZZ_BUFF_MIRROR",
                        name           = "Buff",
                        icon           = lf.icon,
                        rawIcon        = lf.rawIcon,
                        count          = 0,
                        duration       = 0,
                        expirationTime = 0,
                        isPlayerBuff   = true,
                        isVerifiedMine = false,
                        priority       = 84,
                        dbmCat         = "COMBAT",
                    }
                end
            end
        elseif #out == 0 then
            for idx = 1, math.min(3, #liveFrames) do
                local lf = liveFrames[idx]
                out[#out + 1] = {
                    index          = idx,
                    auraFilter     = "BLIZZ_BUFF_MIRROR",
                    name           = "Buff",
                    icon           = lf.icon,
                    rawIcon        = lf.rawIcon,
                    count          = 0,
                    duration       = 0,
                    expirationTime = 0,
                    isPlayerBuff   = false,
                    isVerifiedMine = false,
                    priority       = 60,
                    dbmCat         = "COMBAT",
                }
            end
        end
    end

    pcall(function()
        table.sort(out, function(a, b)
            local aV = SafeBoolean(a.isVerifiedMine, false)
            local bV = SafeBoolean(b.isVerifiedMine, false)
            if aV and not bV then return true end
            if not aV and bV then return false end
            return (a.priority or 0) > (b.priority or 0)
        end)
    end)
    return out
end

function FP:GetCombatFallbackDebuffs(unit, dispels)
    local out = {}
    if not unit or not SafeUnitExists(unit) then return out end
    local uKey = GetUnitCacheKey(unit)
    local now = (GetTime and SafeCall(GetTime)) or 0

    local blizz = CollectBlizzardDebuffFrames(unit, dispels)
    local cached = uKey and combatDebuffCacheByKey[uKey]
    if type(cached) == "table" then
        for idx = #cached, 1, -1 do
            if cached[idx].expirationTime and cached[idx].expirationTime > 0 and cached[idx].expirationTime <= now then
                table.remove(cached, idx)
            end
        end
    end

    if #blizz > 0 then
        for idx, bEntry in ipairs(blizz) do
            local cMatch = (not bEntry.fromDispelOverlay) and type(cached) == "table" and cached[idx] or nil
            if cMatch and not bEntry.dispelTypeVerified and cMatch.dispelType and cMatch.dispelType ~= "none" and (bEntry.canDispel or cMatch.canDispel) then
                bEntry.name = cMatch.name or bEntry.name
                bEntry.dispelType = cMatch.dispelType
                bEntry.dispelTypeVerified = cMatch.dispelTypeVerified
                bEntry.canDispel = (dispels and dispels[cMatch.dispelType] == true) or cMatch.canDispel
                bEntry.duration = cMatch.duration or 0
                bEntry.expirationTime = cMatch.expirationTime or 0
                bEntry.spellId = cMatch.spellId
            end
            out[#out + 1] = bEntry
        end
    elseif type(cached) == "table" and #cached > 0 then
        for _, cEntry in ipairs(cached) do
            out[#out + 1] = cEntry
        end
    end
    return out
end

local function SafeReadDebuffAura(unit, aura)
    local okI, rawInstanceID = pcall(function() return aura.auraInstanceID end)
    if not okI then rawInstanceID = nil end
    local okN, rawName = pcall(function() return aura.name end)
    if not okN then rawName = nil end
    local okIc, rawIcon = pcall(function() return aura.icon end)
    if not okIc then rawIcon = nil end
    local okC, rawApps = pcall(function() return aura.applications end)
    if not okC then rawApps = nil end
    local okD, rawDispel = pcall(function() return aura.dispelName end)
    if not okD then rawDispel = nil end
    local okDu, rawDur = pcall(function() return aura.duration end)
    if not okDu then rawDur = nil end
    local okEx, rawExp = pcall(function() return aura.expirationTime end)
    if not okEx then rawExp = nil end
    local okS, rawSpell = pcall(function() return aura.spellId end)
    if not okS then rawSpell = nil end

    local durObj = nil
    if C_UnitAuras and C_UnitAuras.GetAuraDuration and unit and rawInstanceID ~= nil then
        local okDO, resDO = pcall(C_UnitAuras.GetAuraDuration, unit, rawInstanceID)
        if okDO and resDO ~= nil then
            durObj = resDO
        end
    end

    return {
        rawInstanceID  = rawInstanceID,
        safeInstanceID = IsAccessibleVal(rawInstanceID) and rawInstanceID or nil,
        safeName       = IsSafeStr(rawName) and rawName or "Debuff",
        rawIcon        = rawIcon,
        icon           = IsAccessibleVal(rawIcon) and rawIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
        count          = SafeNumber(rawApps, 0),
        safeType       = IsSafeStr(rawDispel) and rawDispel or nil,
        dispelIsSecret = IsSecretVal(rawDispel) and true or false,
        duration       = SafeNumber(rawDur, 0),
        expirationTime = SafeNumber(rawExp, 0),
        durationObj    = durObj,
        spellId        = SafeNumber(rawSpell, nil),
    }
end

local function GetPartyUnitDebuffs(unit)
    local debuffs = {}
    if not unit then return debuffs end
    local okE, exists = pcall(UnitExists, unit)
    if not okE or SafeBoolean(exists, false) ~= true then return debuffs end
    local dispels = GetPlayerDispelCapabilities()
    local fallbackSchool = (dispels and dispels["Magic"]) and "Magic" or (next(dispels or {}) or "Magic")

    -- Collect combat-safe dispellable instance IDs from Midnight native filter, pre-combat cache & ColorCurve probe
    local knownDebuffSchools = FP.nkKnownDebuffSchools
    if not knownDebuffSchools then
        knownDebuffSchools = {}
        FP.nkKnownDebuffSchools = knownDebuffSchools
    end
    local nonDispellable = FP.NON_DISPELLABLE_DEBUFFS or {}
    local function ResolveSecretDebuff(f)
        local cached = f.safeInstanceID and knownDebuffSchools[f.safeInstanceID] or nil
        if cached == false then
            return nil, nil
        elseif cached and dispels and dispels[cached] then
            return cached, nil
        end
        if FP.ProbeAuraDispelColor then
            local probeStatus, probeSchool, probeColor = FP:ProbeAuraDispelColor(unit, f.rawInstanceID, dispels)
            if probeStatus == "matched" then
                if f.safeInstanceID then knownDebuffSchools[f.safeInstanceID] = probeSchool end
                return probeSchool, probeColor
            elseif probeStatus == "none" then
                if f.safeInstanceID then knownDebuffSchools[f.safeInstanceID] = false end
                return nil, nil
            elseif probeStatus == "secret" then
                return "SECRET_UNVERIFIED", probeColor
            end
        end
        return "SECRET_UNVERIFIED", nil
    end

    local apiBlocked = false
    local filterDispellableIDs = {}
    local filterEntries = {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 16 do
            local okF, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL|RAID_PLAYER_DISPELLABLE")
            if not okF then
                apiBlocked = true
                break
            end
            if type(aura) ~= "table" then break end
            local f = SafeReadDebuffAura(unit, aura)
            if f.safeName and nonDispellable[f.safeName] then
                if f.safeInstanceID then knownDebuffSchools[f.safeInstanceID] = false end
            elseif not (f.safeInstanceID and filterDispellableIDs[f.safeInstanceID]) then
                local dSchool, secretColObj, verified = nil, nil, false
                if not f.dispelIsSecret then
                    if f.safeInstanceID then
                        knownDebuffSchools[f.safeInstanceID] = f.safeType or false
                    end
                    if f.safeType and dispels and dispels[f.safeType] then
                        dSchool = f.safeType
                        verified = true
                    end
                else
                    local resolved, colObj = ResolveSecretDebuff(f)
                    secretColObj = colObj
                    if resolved == "SECRET_UNVERIFIED" then
                        dSchool = fallbackSchool
                        verified = false
                    elseif resolved then
                        dSchool = resolved
                        verified = true
                    end
                end
                if dSchool then
                    if f.safeInstanceID then
                        filterDispellableIDs[f.safeInstanceID] = dSchool
                    end
                    filterEntries[#filterEntries + 1] = {
                        index = i,
                        auraFilter = "HARMFUL|RAID_PLAYER_DISPELLABLE",
                        rawInstanceID = f.rawInstanceID,
                        name = f.safeName,
                        icon = f.icon,
                        rawIcon = f.rawIcon,
                        count = f.count,
                        dispelType = dSchool,
                        dispelTypeVerified = verified,
                        canDispel = true,
                        secretColorObj = secretColObj,
                        duration = f.duration,
                        expirationTime = f.expirationTime,
                        durationObj = f.durationObj,
                        spellId = f.spellId,
                    }
                end
            end
        end
    end

    local anyCanDispelFound = false
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 16 do
            local okC, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
            if not okC then
                apiBlocked = true
                break
            end
            if type(aura) ~= "table" then break end
            local f = SafeReadDebuffAura(unit, aura)
            local isNonDispellable = (f.safeName and nonDispellable[f.safeName]) and true or false
            if isNonDispellable then
                if f.safeInstanceID then knownDebuffSchools[f.safeInstanceID] = false end
            elseif not f.dispelIsSecret and f.safeInstanceID then
                knownDebuffSchools[f.safeInstanceID] = f.safeType or false
            end
            local safeType = (not isNonDispellable) and f.safeType or nil
            local canDispel = (safeType ~= nil and dispels and dispels[safeType] == true) or false
            local verified = canDispel
            local secretColObj = nil
            if not isNonDispellable and not canDispel and f.dispelIsSecret then
                local resolved, colObj = ResolveSecretDebuff(f)
                secretColObj = colObj
                if resolved and resolved ~= "SECRET_UNVERIFIED" then
                    canDispel = true
                    safeType = resolved
                    verified = true
                elseif resolved == "SECRET_UNVERIFIED" then
                    if f.safeInstanceID and filterDispellableIDs[f.safeInstanceID] then
                        canDispel = true
                        safeType = filterDispellableIDs[f.safeInstanceID]
                    elseif f.rawInstanceID ~= nil and C_UnitAuras.IsAuraFilteredOutByInstanceID then
                        local okFo, fo = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, f.rawInstanceID, "HARMFUL|RAID_PLAYER_DISPELLABLE")
                        if okFo and not IsSecretVal(fo) and fo == false then
                            canDispel = true
                            safeType = fallbackSchool
                        end
                    end
                end
            end
            if canDispel then anyCanDispelFound = true end
            debuffs[#debuffs + 1] = {
                index = i,
                auraFilter = "HARMFUL",
                rawInstanceID = f.rawInstanceID,
                name = f.safeName,
                icon = f.icon,
                rawIcon = f.rawIcon,
                count = f.count,
                dispelType = safeType or "none",
                dispelTypeVerified = verified,
                canDispel = canDispel,
                secretColorObj = secretColObj,
                duration = f.duration,
                expirationTime = f.expirationTime,
                durationObj = f.durationObj,
                spellId = f.spellId,
            }
        end
    elseif UnitDebuff then
        for i = 1, 16 do
            local okD, dName, dIcon, dCount, dDispel, dDur, dExp, _, _, _, dSpellId = pcall(UnitDebuff, unit, i)
            if not okD or not dName then break end
            local safeType = IsSafeStr(dDispel) and dDispel or nil
            local canDispel = (safeType ~= nil and dispels and dispels[safeType] == true) or false
            if canDispel then anyCanDispelFound = true end
            debuffs[#debuffs + 1] = {
                index = i,
                name = IsSafeStr(dName) and dName or "Debuff",
                icon = IsAccessibleVal(dIcon) and dIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
                rawIcon = dIcon,
                count = SafeNumber(dCount, 0),
                dispelType = safeType or "none",
                dispelTypeVerified = canDispel,
                canDispel = canDispel,
                duration = SafeNumber(dDur, 0),
                expirationTime = SafeNumber(dExp, 0),
                spellId = SafeNumber(dSpellId, nil),
            }
        end
    end

    local uKey = GetUnitCacheKey(unit)
    if apiBlocked then
        return FP:GetCombatFallbackDebuffs(unit, dispels)
    end

    if not anyCanDispelFound and #filterEntries > 0 then
        for idx = #filterEntries, 1, -1 do
            table.insert(debuffs, 1, filterEntries[idx])
        end
    end

    -- Sort debuffs: dispellable debuffs FIRST, then ColorCurve secret debuffs
    pcall(function()
        table.sort(debuffs, function(a, b)
            local aDisp = SafeBoolean(a.canDispel, false)
            local bDisp = SafeBoolean(b.canDispel, false)
            if aDisp and not bDisp then return true end
            if not aDisp and bDisp then return false end
            local aSec = (a.secretColorObj ~= nil)
            local bSec = (b.secretColorObj ~= nil)
            if aSec and not bSec then return true end
            if not aSec and bSec then return false end
            return (a.index or 0) < (b.index or 0)
        end)
    end)

    if uKey then
        local cachedList = {}
        for idx = 1, #debuffs do
            cachedList[idx] = debuffs[idx]
        end
        combatDebuffCacheByKey[uKey] = cachedList
    end

    return debuffs
end

local function SafeReadBuffAura(aura, unit)
    local okN, rawName = pcall(function() return aura.name end)
    if not okN then rawName = nil end
    local okIc, rawIcon = pcall(function() return aura.icon end)
    if not okIc then rawIcon = nil end
    local okC, rawApps = pcall(function() return aura.applications end)
    if not okC then rawApps = nil end
    local okDu, rawDur = pcall(function() return aura.duration end)
    if not okDu then rawDur = nil end
    local okEx, rawExp = pcall(function() return aura.expirationTime end)
    if not okEx then rawExp = nil end
    local okSr, rawSrc = pcall(function() return aura.sourceUnit end)
    if not okSr then rawSrc = nil end
    local okS, rawSpell = pcall(function() return aura.spellId end)
    if not okS then rawSpell = nil end
    local okPlr, isPlrAura = pcall(function() return aura.isFromPlayerOrPlayerPet end)
    if not okPlr then isPlrAura = nil end
    local okInst, rawInstId = pcall(function() return aura.auraInstanceID end)
    if not okInst then rawInstId = nil end

    local durObj = nil
    if C_UnitAuras and C_UnitAuras.GetAuraDuration and unit and rawInstId ~= nil then
        local okDO, resDO = pcall(C_UnitAuras.GetAuraDuration, unit, rawInstId)
        if okDO and resDO ~= nil then
            durObj = resDO
        end
    end

    local safeName = IsSafeStr(rawName) and rawName or nil
    local safeSrc = IsSafeStr(rawSrc) and rawSrc or nil
    local playerVerified = nil
    if IsAccessibleVal(isPlrAura) then
        playerVerified = (isPlrAura == true)
    elseif safeSrc ~= nil then
        playerVerified = (safeSrc == "player")
    end

    return {
        readableName   = safeName,
        safeName       = safeName or "Buff",
        rawIcon        = rawIcon,
        icon           = IsAccessibleVal(rawIcon) and rawIcon or nil,
        count          = SafeNumber(rawApps, 0),
        duration       = SafeNumber(rawDur, 0),
        expirationTime = SafeNumber(rawExp, 0),
        durationObj    = durObj,
        source         = safeSrc,
        isPlayerBuff   = (playerVerified == true),
        isVerifiedMine = (playerVerified == true),
        playerVerified = playerVerified,
        spellId        = SafeNumber(rawSpell, nil),
        rawInstanceID  = rawInstId,
    }
end

local function SyncGuidCacheForUnitList(unitList)
    for _, u in ipairs(unitList) do
        if not SafeUnitExists(u) then
            lastGuidByUnit[u] = nil
            lastNameByUnit[u] = nil
            ClearUnitSlotMetadata(u)
        else
            local liveGuid = SafeUnitGUID(u)
            local liveName = SafeUnitName(u)
            if liveGuid then
                if lastGuidByUnit[u] and lastGuidByUnit[u] ~= liveGuid then
                    ClearUnitSlotMetadata(u)
                end
                RememberUnitIdentity(u, liveGuid, liveName)
            elseif liveName then
                if lastNameByUnit[u] ~= liveName then
                    ClearUnitSlotMetadata(u)
                    lastGuidByUnit[u] = lastGuidByName[liveName]
                    lastNameByUnit[u] = liveName
                end
            elseif u ~= "player" then
                -- If both GUID and Name are secret and slot count shrank, keep "player" intact
                -- and retain slot mapping only if its previous occupant still matches.
            end
        end
    end
end

local function SyncGuidCacheOnRosterUpdate()
    SyncGuidCacheForUnitList(GRID_UNITS)
    if IsInRaidGroupNow() then
        SyncGuidCacheForUnitList(RAID_UNITS)
    else
        for _, u in ipairs(RAID_UNITS) do
            lastGuidByUnit[u] = nil
            lastNameByUnit[u] = nil
            ClearUnitSlotMetadata(u)
        end
    end
end

local function IsBuffSecretInstanceMatched(unit, rawInstanceID)
    if rawInstanceID == nil or not C_UnitAuras or not C_UnitAuras.IsAuraFilteredOutByInstanceID then
        return nil, nil
    end
    for _, spec in ipairs({
        { filter = "HELPFUL|RAID_IN_COMBAT", prio = 78, cat = "COMBAT" },
        { filter = "HELPFUL|IMPORTANT",      prio = 70, cat = "COMBAT" },
        { filter = "HELPFUL|PLAYER",         prio = 45, cat = "PLAYER_BUFF" },
    }) do
        local okF, fo = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, rawInstanceID, spec.filter)
        if okF and IsAccessibleVal(fo) and fo == false then
            return spec.prio, spec.cat
        end
    end
    return nil, nil
end

local function ClassifyDBMBuff(unit, f, filterPrio, filterCat, isPlayerFilter, secretFallbackOut)
    local rName = f.readableName
    local sid = f.spellId
    local instKey = IsAccessibleVal(f.rawInstanceID) and f.rawInstanceID or nil
    local liveGuid = SafeUnitGUID(unit)
    local liveName = SafeUnitName(unit)
    if liveGuid then
        RememberUnitIdentity(unit, liveGuid, liveName)
    elseif liveName and lastGuidByName[liveName] and not lastGuidByUnit[unit] then
        lastGuidByUnit[unit] = lastGuidByName[liveName]
        lastNameByUnit[unit] = liveName
    end
    local guidKey = liveGuid or (unit and lastGuidByUnit[unit]) or (liveName and lastGuidByName[liveName]) or unit
    local unitMeta = guidKey and knownAuraMetaByUnit[guidKey]
    if not unitMeta and guidKey then
        unitMeta = {}
        knownAuraMetaByUnit[guidKey] = unitMeta
    end

    if f.playerVerified == true then
        f.isPlayerBuff = true
        f.isVerifiedMine = true
    else
        f.isPlayerBuff = false
        f.isVerifiedMine = false
    end

    if rName ~= nil then
        -- Always discard passive trackers, auras, stances, forms, seals & food
        if IGNORED_PASSIVE_BUFFS[rName] or (sid and IGNORED_PASSIVE_IDS[sid]) then
            if unitMeta and instKey then unitMeta[instKey] = { ignored = true } end
            return nil, nil
        end

        local match = IMPORTANT_COMBAT_BUFFS[rName] or (sid and IMPORTANT_COMBAT_IDS[sid])
        local dur = f.duration or 0
        local isCombatRelevant = (match ~= nil) or (dur > 0 and dur <= 125) or ((filterPrio or 0) >= 70)

        -- Allow player-cast buffs AND major combat/defensive/HoT buffs from party members
        local allowUnverified = (isPlayerFilter and f.playerVerified == nil) or isCombatRelevant
        if not f.isVerifiedMine and not allowUnverified then
            if unitMeta and instKey then unitMeta[instKey] = { ignored = true } end
            return nil, nil
        end

        if match then
            local prio = math.max(filterPrio or 0, match.prio)
            local cat = (filterPrio and filterPrio >= 95 and filterCat) or match.cat
            if unitMeta and instKey then unitMeta[instKey] = { prio = prio, cat = cat, mine = f.isVerifiedMine } end
            return prio, cat
        end

        if dur > 0 and dur <= 125 then
            local prio = math.max(filterPrio or 0, 60)
            local cat = filterCat or "COMBAT"
            if unitMeta and instKey then unitMeta[instKey] = { prio = prio, cat = cat, mine = f.isVerifiedMine } end
            return prio, cat
        end

        local prio = math.max(filterPrio or 0, 40)
        local cat = filterCat or "PLAYER_BUFF"
        if unitMeta and instKey then unitMeta[instKey] = { prio = prio, cat = cat, mine = f.isVerifiedMine } end
        return prio, cat
    end

    -- In combat (Midnight Secret Values): respect pre-combat cache for this player/unit
    local cached = unitMeta and instKey and unitMeta[instKey]
    if cached then
        if cached.ignored then
            return nil, nil
        end
        if cached.prio then
            local isMine = (f.playerVerified == true) or (cached.mine == true)
            f.isPlayerBuff = isMine
            f.isVerifiedMine = isMine
            return math.max(filterPrio or 0, cached.prio), cached.cat or filterCat or "PLAYER_BUFF"
        end
    end

    if f.playerVerified == true then
        f.isPlayerBuff = true
        f.isVerifiedMine = true
    elseif filterPrio and filterPrio >= 70 then
        -- Matched Midnight combat filter (BIG_DEFENSIVE, EXTERNAL_DEFENSIVE, RAID_IN_COMBAT, IMPORTANT)
        return filterPrio, filterCat or "COMBAT"
    elseif isPlayerFilter and f.playerVerified ~= false then
        return math.max(filterPrio or 0, 45), filterCat or "PLAYER_BUFF"
    else
        local fPrio, fCat = IsBuffSecretInstanceMatched(unit, f.rawInstanceID)
        if fPrio then
            return fPrio, fCat
        end
        if secretFallbackOut and f.playerVerified ~= false then
            secretFallbackOut[#secretFallbackOut + 1] = f
        end
        return nil, nil
    end

    local dur = f.duration or 0
    if dur > 0 and dur <= 125 then
        return math.max(filterPrio or 0, 60), filterCat or "COMBAT"
    end

    return math.max(filterPrio or 0, 40), filterCat or "PLAYER_BUFF"
end

local function MakeBuffDisplayEntry(i, auraFilter, f, prio, cat)
    return {
        index          = i,
        auraFilter     = auraFilter,
        rawInstanceID  = f.rawInstanceID,
        name           = f.safeName,
        readableName   = f.readableName,
        icon           = f.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        rawIcon        = f.rawIcon,
        count          = f.count,
        duration       = f.duration,
        expirationTime = f.expirationTime,
        durationObj    = f.durationObj,
        source         = f.source,
        isPlayerBuff   = f.isPlayerBuff,
        isVerifiedMine = f.isVerifiedMine,
        spellId        = f.spellId,
        priority       = prio,
        dbmCat         = cat,
    }
end

local function GetPartyUnitBuffs(unit)
    local buffs = {}
    if not unit then return buffs end
    local okE, exists = pcall(UnitExists, unit)
    if not okE or SafeBoolean(exists, false) ~= true then return buffs end

    local apiBlocked = false
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local seenInst = {}
        local seenByKey = {}
        local secretFallback = {}
        local function CollectFiltered(auraFilter, filterPrio, filterCat, isPlayerFilter, collectFallback)
            for i = 1, 40 do
                local okC, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, auraFilter)
                if not okC then
                    apiBlocked = true
                    break
                end
                if type(aura) ~= "table" then break end
                local f = SafeReadBuffAura(aura, unit)
                if IsSecretVal(f.rawIcon) or f.rawIcon ~= nil or f.icon ~= nil then
                    local instKey = IsAccessibleVal(f.rawInstanceID) and f.rawInstanceID or nil
                    local nameKey = (not instKey and f.readableName) and f.readableName or nil
                    if (instKey and seenInst[instKey]) or (nameKey and seenByKey[nameKey]) then
                        -- Already collected in a higher-priority Midnight filter pass
                    else
                        local prio, cat = ClassifyDBMBuff(unit, f, filterPrio, filterCat, isPlayerFilter, collectFallback and secretFallback or nil)
                        if prio then
                            if instKey then seenInst[instKey] = true end
                            if nameKey then seenByKey[nameKey] = true end
                            buffs[#buffs + 1] = MakeBuffDisplayEntry(i, auraFilter, f, prio, cat)
                        end
                    end
                end
            end
        end

        CollectFiltered("HELPFUL|BIG_DEFENSIVE", 100, "DEFENSIVE", false, false)
        CollectFiltered("HELPFUL|EXTERNAL_DEFENSIVE", 98, "EXTERNAL", false, false)
        CollectFiltered("HELPFUL|PLAYER|RAID_IN_COMBAT", 88, "HOT", true, false)
        CollectFiltered("HELPFUL|RAID_IN_COMBAT", 78, "COMBAT", false, false)
        CollectFiltered("HELPFUL|IMPORTANT", 70, "COMBAT", false, false)
        CollectFiltered("HELPFUL|PLAYER", 45, "PLAYER_BUFF", true, false)
        CollectFiltered("HELPFUL", 0, nil, false, true)

        -- Safety net: if all compound Midnight filters returned empty in combat, never leave buffs blank
        if #buffs == 0 and #secretFallback > 0 then
            for idx = 1, math.min(#secretFallback, 3) do
                local f = secretFallback[idx]
                local dur = f.duration or 0
                local prio = (dur > 0 and dur <= 125) and 60 or 30
                buffs[#buffs + 1] = MakeBuffDisplayEntry(idx, "HELPFUL", f, prio, "COMBAT")
            end
        end
    elseif UnitBuff then
        local rawEntries = {}
        for i = 1, 40 do
            local okB, bName, bIcon, bCount, _, bDur, bExp, bSrc, _, _, bSpellId = pcall(UnitBuff, unit, i)
            if not okB or not bName then break end
            local safeName = IsSafeStr(bName) and bName or nil
            local safeSrc = IsSafeStr(bSrc) and bSrc or nil
            local isPlayerBuff = (safeSrc == "player")
            if IsAccessibleVal(bIcon) or bIcon ~= nil then
                rawEntries[#rawEntries + 1] = {
                    index = i,
                    name = safeName or "Buff",
                    readableName = safeName,
                    icon = IsAccessibleVal(bIcon) and bIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
                    rawIcon = bIcon,
                    count = SafeNumber(bCount, 0),
                    duration = SafeNumber(bDur, 0),
                    expirationTime = SafeNumber(bExp, 0),
                    source = safeSrc,
                    isPlayerBuff = isPlayerBuff,
                    isVerifiedMine = isPlayerBuff,
                    playerVerified = (safeSrc ~= nil) and (safeSrc == "player") or nil,
                    spellId = SafeNumber(bSpellId, nil),
                }
            end
        end
        local secretFallback = {}
        for _, entry in ipairs(rawEntries) do
            local prio, cat = ClassifyDBMBuff(unit, entry, 0, nil, false, secretFallback)
            if prio then
                entry.priority = prio
                entry.dbmCat = cat
                buffs[#buffs + 1] = entry
            end
        end
        if #buffs == 0 and #secretFallback > 0 then
            for idx = 1, math.min(#secretFallback, 3) do
                local entry = secretFallback[idx]
                entry.priority = 30
                entry.dbmCat = "COMBAT"
                buffs[#buffs + 1] = entry
            end
        end
    end

    local uKey = GetUnitCacheKey(unit)
    if apiBlocked then
        return FP:GetCombatFallbackBuffs(unit)
    end

    -- Sort buffs: confirmed player-cast buffs FIRST, then DBM importance tier, then aura index
    pcall(function()
        table.sort(buffs, function(a, b)
            local aVerified = SafeBoolean(a.isVerifiedMine, false)
            local bVerified = SafeBoolean(b.isVerifiedMine, false)
            if aVerified and not bVerified then return true end
            if not aVerified and bVerified then return false end
            local ap = a.priority or 0
            local bp = b.priority or 0
            if ap ~= bp then return ap > bp end
            local aMine = SafeBoolean(a.isPlayerBuff, false)
            local bMine = SafeBoolean(b.isPlayerBuff, false)
            if aMine and not bMine then return true end
            if not aMine and bMine then return false end
            return (a.index or 0) < (b.index or 0)
        end)
    end)

    if uKey then
        local snapshot = {}
        for idx = 1, math.min(#buffs, 8) do
            snapshot[idx] = buffs[idx]
        end
        combatBuffCacheByKey[uKey] = {
            buffs   = snapshot,
            savedAt = (GetTime and SafeCall(GetTime)) or 0,
        }
        combatCastBuffsByKey[uKey] = nil
    end
    if SafeUnitIsUnit(unit, "player") then
        local liveBlizz = CollectBlizzardPlayerBuffFrames()
        playerPreCombatBuffFrameCount = #liveBlizz
    end

    return buffs
end

-- Permanent Buffs & Debuffs to the RIGHT of the Party Frame (ALWAYS visible without mouse hover!)
local function UpdatePartyAuras(frame)
    if not frame or IsForbiddenObj(frame) then return end
    if not IsClassFeaturesEnabled() then
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    local id = frame.GetID and frame:GetID()
    local unit = frame.unit or (id and ("party" .. id))
    if not unit or not SafeUnitExists(unit) then
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    -- Hide Blizzard's built-in duplicate debuffs so they don't conflict or duplicate
    local frameName = frame.GetName and frame:GetName()
    if frameName then
        for d = 1, 4 do
            local bDebuff = _G[frameName .. "Debuff" .. d]
            if bDebuff then
                bDebuff:SetAlpha(0)
                bDebuff:Hide()
            end
        end
    end

    local container = frame.nkPermanentAuras
    if not container then
        container = CreateFrame("Frame", nil, frame)
        -- Positioned to the RIGHT of the party frame (anchored TOPLEFT to frame's TOPRIGHT, 6px offset)
        container:SetSize(190, 44)
        container:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, -2)
        container:SetFrameStrata("MEDIUM")
        container:SetFrameLevel(45)
        frame.nkPermanentAuras = container

        -- Row 1: Debuffs (up to 4 debuffs, 18x18, dispel borders)
        container.debuffSlots = {}
        for d = 1, 4 do
            local btn = CreateFrame("Button", nil, container)
            btn:SetSize(18, 18)
            btn:SetPoint("TOPLEFT", container, "TOPLEFT", (d - 1) * 21, 0)

            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(btn)
            btn.icon = icon

            local border = btn:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface\\Buttons\\UI-Debuff-Overlays")
            border:SetTexCoord(0.296875, 0.5703125, 0, 0.515625)
            border:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
            border:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
            btn.border = border

            local countFs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            countFs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
            btn.countFs = countFs
            btn.secretOverlay = FP.CreateEdgeBorderOverlay and FP:CreateEdgeBorderOverlay(btn, 1.5, 1, btn:GetFrameLevel() + 5) or nil

            btn:SetScript("OnEnter", function(self)
                if not self.unit then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local ok = false
                if self.rawInstanceID ~= nil and GameTooltip.SetUnitDebuffByAuraInstanceID then
                    ok = pcall(GameTooltip.SetUnitDebuffByAuraInstanceID, GameTooltip, self.unit, self.rawInstanceID)
                end
                if not ok and self.auraIndex then
                    pcall(GameTooltip.SetUnitDebuff, GameTooltip, self.unit, self.auraIndex, self.auraFilter)
                end
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
            end)

            container.debuffSlots[d] = btn
        end

        -- Row 2: Buffs (up to 8 buffs, 16x16)
        container.buffSlots = {}
        for b = 1, 8 do
            local btn = CreateFrame("Button", nil, container, "BackdropTemplate")
            btn:SetSize(16, 16)
            btn:SetPoint("TOPLEFT", container, "TOPLEFT", (b - 1) * 19, -21)
            btn:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            btn:SetBackdropColor(0.05, 0.05, 0.08, 0.85)
            btn:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.7)

            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.icon = icon

            local countFs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            countFs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
            btn.countFs = countFs

            btn:SetScript("OnEnter", function(self)
                if not self.unit then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local ok = false
                if self.rawInstanceID ~= nil and GameTooltip.SetUnitBuffByAuraInstanceID then
                    ok = pcall(GameTooltip.SetUnitBuffByAuraInstanceID, GameTooltip, self.unit, self.rawInstanceID)
                end
                if not ok and self.auraIndex then
                    pcall(GameTooltip.SetUnitBuff, GameTooltip, self.unit, self.auraIndex, self.auraFilter)
                end
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
            end)

            container.buffSlots[b] = btn
        end
    end

    container:Show()

    local debuffs = GetPartyUnitDebuffs(unit)
    local buffs = GetPartyUnitBuffs(unit)

    local numDebuffs = math.min(#debuffs, 4)
    local numBuffs = math.min(#buffs, 8)

    -- If no debuffs are present, vertically center buffs at Y = -11; if debuffs exist, place on Row 2 at Y = -21
    local buffYOffset = (numDebuffs > 0) and -21 or -11

    -- 1. Display Debuffs (dispellable ones first with bright dispel color)
    for d = 1, 4 do
        local btn = container.debuffSlots[d]
        if d <= numDebuffs then
            local debuff = debuffs[d]
            btn.unit = unit
            btn.auraIndex = debuff.index
            btn.auraFilter = debuff.auraFilter
            btn.rawInstanceID = debuff.rawInstanceID
            SafeSetAuraTexture(btn.icon, debuff.rawIcon, debuff.icon)
            if not debuff.dispelTypeVerified and debuff.secretColorObj and FP.ApplySecretBorderColor then
                btn.border:SetVertexColor(0.35, 0.35, 0.40, 0.85)
                btn.border:Show()
                FP:ApplySecretBorderColor(btn.secretOverlay, debuff.secretColorObj)
            else
                local col = DISPEL_COLORS[debuff.dispelType] or DISPEL_COLORS["none"]
                btn.border:SetVertexColor(col.r, col.g, col.b, 1)
                btn.border:Show()
                if btn.secretOverlay then btn.secretOverlay:Hide() end
            end
            local dCount = SafeNumber(debuff.count, 0)
            if dCount > 1 then
                btn.countFs:SetText(dCount)
                btn.countFs:Show()
            else
                btn.countFs:Hide()
            end
            btn:Show()
        else
            btn.unit = nil
            btn.auraIndex = nil
            btn.auraFilter = nil
            btn.rawInstanceID = nil
            if btn.secretOverlay then btn.secretOverlay:Hide() end
            btn:Hide()
        end
    end

    -- 2. Display Buffs (player's own buffs in golden yellow, others subtle)
    for b = 1, 8 do
        local btn = container.buffSlots[b]
        if b <= numBuffs then
            local buff = buffs[b]
            btn.unit = unit
            btn.auraIndex = buff.index
            btn.auraFilter = buff.auraFilter
            btn.rawInstanceID = buff.rawInstanceID
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", container, "TOPLEFT", (b - 1) * 19, buffYOffset)
            SafeSetAuraTexture(btn.icon, buff.rawIcon, buff.icon)
            if btn.SetBackdropBorderColor then
                if buff.isVerifiedMine then
                    btn:SetBackdropBorderColor(0.15, 1.00, 0.45, 1.0)
                elseif buff.isPlayerBuff then
                    btn:SetBackdropBorderColor(1.0, 0.82, 0.0, 0.95)
                else
                    btn:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.7)
                end
            elseif btn.border then
                btn.border:Hide()
            end
            local bCount = SafeNumber(buff.count, 0)
            if bCount > 1 then
                btn.countFs:SetText(bCount)
                btn.countFs:Show()
            else
                btn.countFs:Hide()
            end
            btn:Show()
        else
            btn.unit = nil
            btn.auraIndex = nil
            btn.auraFilter = nil
            btn.rawInstanceID = nil
            btn:Hide()
        end
    end
end

local function UpdateAllPartyAuras()
    for i = 1, 4 do
        local f = _G["PartyMemberFrame" .. i]
        if f then
            UpdatePartyAuras(f)
        end
    end
end

-------------------------------------------------------------------------------
-- 1. Party Frames (PartyMemberFrame1..4)
-------------------------------------------------------------------------------
local function UpdateBlizzRoleBadge(frame, unit, class, size, anchorPoint, xOfs, yOfs, levelOffset)
    local role = ResolveUnitPartyRole(unit, class, true)
    if IsValidRole(role) then
        local rb = frame.nkRoleBadge
        if not rb then
            rb = CreateFrame("Frame", nil, frame)
            rb:SetSize(size, size)
            rb:SetPoint(anchorPoint, frame, anchorPoint, xOfs, yOfs)
            rb:SetFrameLevel((frame:GetFrameLevel() or 1) + levelOffset)
            local icon = rb:CreateTexture(nil, "OVERLAY")
            icon:SetAllPoints(rb)
            rb.icon = icon
            frame.nkRoleBadge = rb
        end
        ApplyRoleIcon(rb, rb.icon, role)
    elseif frame.nkRoleBadge then
        frame.nkRoleBadge:Hide()
    end
end

local function UpdatePartyMember(frame)
    if not frame or IsForbiddenObj(frame) then return end
    if not IsClassFeaturesEnabled() then
        if frame.nkClassBadge then frame.nkClassBadge:Hide() end
        if frame.nkRoleBadge then frame.nkRoleBadge:Hide() end
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    local unit = frame.unit
    if not unit or unit == "" then
        local id = frame.GetID and frame:GetID()
        if id and id > 0 then
            unit = "party" .. id
        else
            local num = frame:GetName() and frame:GetName():match("PartyMemberFrame(%d+)")
            if num then unit = "party" .. num end
        end
    end

    local exists = false
    if unit and UnitExists then
        local okE, ex = pcall(UnitExists, unit)
        if okE then exists = SafeBoolean(ex, false) end
    end
    if not exists then
        frame.nkLastClassColor = nil
        frame.nkLastClass = nil
        if frame.nkClassBadge then frame.nkClassBadge:Hide() end
        if frame.nkRoleBadge then frame.nkRoleBadge:Hide() end
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    -- Hide old floating badge if any
    if frame.nkClassBadge then
        frame.nkClassBadge:Hide()
    end

    local color, class = GetUnitClassColor(unit)
    if color and class then
        frame.nkLastClassColor = color
        frame.nkLastClass = class
        frame.nkRetryCount = 0
    elseif frame.nkLastClassColor and frame.nkLastClass then
        color, class = frame.nkLastClassColor, frame.nkLastClass
    else
        frame.nkRetryCount = (frame.nkRetryCount or 0) + 1
        if frame.nkRetryCount <= 10 and C_Timer and C_Timer.After then
            C_Timer.After(0.3, function()
                if frame and not IsForbiddenObj(frame) then
                    UpdatePartyMember(frame)
                end
            end)
        end
        pcall(UpdatePartyAuras, frame)
        return
    end

    local frameName = frame.GetName and frame:GetName()

    -- 1. Normal Portrait (Keep 2D/3D character face, update online status)
    local portrait = frame.portrait or (frameName and _G[frameName .. "Portrait"])
    if portrait then
        local isConn = true
        if UnitIsConnected then
            local okC, conn = pcall(UnitIsConnected, unit)
            if okC then isConn = SafeBoolean(conn, true) end
        end
        if isConn then
            portrait:SetVertexColor(1, 1, 1, 1)
        else
            portrait:SetVertexColor(0.5, 0.5, 0.5, 1)
        end
    end

    -- 2. Class-color Party Member Healthbar & lockColor = true to prevent Blizzard resets
    local healthbar = frame.healthbar or (frameName and _G[frameName .. "HealthBar"])
    if healthbar and healthbar.SetStatusBarColor then
        healthbar.lockColor = true
        healthbar.nkClassColor = color
        healthbar:SetStatusBarColor(color.r, color.g, color.b)
        if not healthbar.nkColorHooked then
            healthbar.nkColorHooked = true
            hooksecurefunc(healthbar, "SetStatusBarColor", function(self, r, g, b)
                if self.nkIsSettingColor then return end
                if not IsClassFeaturesEnabled() then return end
                local c = self.nkClassColor
                if c and (math.abs(r - c.r) > 0.01 or math.abs(g - c.g) > 0.01 or math.abs(b - c.b) > 0.01) then
                    self.nkIsSettingColor = true
                    self.lockColor = true
                    self:SetStatusBarColor(c.r, c.g, c.b)
                    self.nkIsSettingColor = false
                end
            end)
        end
    end

    -- 3. Class-color Party Member Name text
    local nameFs = frame.name or (frameName and _G[frameName .. "Name"])
    if nameFs and nameFs.SetTextColor then
        nameFs.nkClassColor = color
        nameFs:SetTextColor(color.r, color.g, color.b)
        if not nameFs.nkColorHooked then
            nameFs.nkColorHooked = true
            hooksecurefunc(nameFs, "SetTextColor", function(self, r, g, b)
                if self.nkIsSettingColor then return end
                if not IsClassFeaturesEnabled() then return end
                local c = self.nkClassColor
                if c and (math.abs(r - c.r) > 0.01 or math.abs(g - c.g) > 0.01 or math.abs(b - c.b) > 0.01) then
                    self.nkIsSettingColor = true
                    self:SetTextColor(c.r, c.g, c.b)
                    self.nkIsSettingColor = false
                end
            end)
        end
    end

    -- 4. Party Role Icon (only if Blizzard's native role icon isn't already displayed)
    local nativeRole = frame.roleIcon or (frameName and _G[frameName .. "RoleIcon"])
    local nativeRoleShown = nativeRole and nativeRole.IsShown and SafeBoolean(SafeCall(nativeRole.IsShown, nativeRole), false) or false
    if nativeRoleShown then
        if frame.nkRoleBadge then frame.nkRoleBadge:Hide() end
    else
        UpdateBlizzRoleBadge(frame, unit, class, 14, "TOPLEFT", 36, -3, 5)
    end

    -- 5. Update Party Auras (Permanently visible: Buffs & Debuffs to the right of frame)
    pcall(UpdatePartyAuras, frame)
end

-------------------------------------------------------------------------------
-- 1b. Raid-Style / Compact Party Frames (CompactUnitFrame / CompactPartyFrame)
-------------------------------------------------------------------------------
local function UpdateCompactPartyAuras(frame)
    if not frame or IsForbiddenObj(frame) then return end
    local unit = frame.unit or frame.displayedUnit
    if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    if not IsClassFeaturesEnabled() then
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    local container = frame.nkPermanentAuras
    if not container then
        container = CreateFrame("Frame", nil, frame)
        container:SetSize(120, 16)
        container:SetPoint("LEFT", frame, "RIGHT", 4, 0)
        container:SetFrameLevel((frame:GetFrameLevel() or 1) + 25)
        frame.nkPermanentAuras = container

        container.slots = {}
        for s = 1, 6 do
            local btn = CreateFrame("Button", nil, container, "BackdropTemplate")
            btn:SetSize(14, 14)
            btn:SetPoint("LEFT", container, "LEFT", (s - 1) * 16, 0)
            btn:SetBackdrop({
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            btn:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.8)

            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.icon = icon

            local countFs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            countFs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
            btn.countFs = countFs

            btn:SetScript("OnEnter", function(self)
                if not self.unit or not self.auraIndex then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if self.isDebuff then
                    pcall(GameTooltip.SetUnitDebuff, GameTooltip, self.unit, self.auraIndex)
                else
                    pcall(GameTooltip.SetUnitBuff, GameTooltip, self.unit, self.auraIndex)
                end
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
            end)

            container.slots[s] = btn
        end
    end

    container:Show()

    local debuffs = GetPartyUnitDebuffs(unit)
    local buffs = GetPartyUnitBuffs(unit)
    local slotIndex = 1

    -- 1. Debuffs first (dispellable ones highlighted)
    for d = 1, math.min(#debuffs, 3) do
        if slotIndex <= 6 then
            local btn = container.slots[slotIndex]
            local debuff = debuffs[d]
            btn.unit = unit
            btn.auraIndex = debuff.index
            btn.isDebuff = true
            SafeSetAuraTexture(btn.icon, debuff.rawIcon, debuff.icon)
            local col = DISPEL_COLORS[debuff.dispelType] or DISPEL_COLORS["none"]
            if btn.SetBackdropBorderColor then
                btn:SetBackdropBorderColor(col.r, col.g, col.b, 1)
            elseif btn.border then
                btn.border:SetVertexColor(col.r, col.g, col.b, 1)
                btn.border:Show()
            end
            if debuff.count and debuff.count > 1 then
                btn.countFs:SetText(debuff.count)
                btn.countFs:Show()
            else
                btn.countFs:Hide()
            end
            btn:Show()
            slotIndex = slotIndex + 1
        end
    end

    -- 2. Buffs (player buffs in golden yellow)
    for b = 1, #buffs do
        if slotIndex <= 6 then
            local btn = container.slots[slotIndex]
            local buff = buffs[b]
            btn.unit = unit
            btn.auraIndex = buff.index
            btn.isDebuff = false
            SafeSetAuraTexture(btn.icon, buff.rawIcon, buff.icon)
            if btn.SetBackdropBorderColor then
                if buff.isPlayerBuff then
                    btn:SetBackdropBorderColor(1.0, 0.82, 0.0, 0.95)
                else
                    btn:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.7)
                end
            elseif btn.border then
                btn.border:Hide()
            end
            if buff.count and buff.count > 1 then
                btn.countFs:SetText(buff.count)
                btn.countFs:Show()
            else
                btn.countFs:Hide()
            end
            btn:Show()
            slotIndex = slotIndex + 1
        end
    end

    for s = slotIndex, 6 do
        container.slots[s]:Hide()
    end
end

local function UpdateCompactPartyFrame(frame, includeAuras)
    if not frame or IsForbiddenObj(frame) then return end
    local unit = frame.unit or frame.displayedUnit
    if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then
        if frame.nkClassBadge then frame.nkClassBadge:Hide() end
        if frame.nkRoleBadge then frame.nkRoleBadge:Hide() end
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    if not IsClassFeaturesEnabled() then
        if frame.nkClassBadge then frame.nkClassBadge:Hide() end
        if frame.nkRoleBadge then frame.nkRoleBadge:Hide() end
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
        return
    end

    local color, class = GetUnitClassColor(unit)
    if color and class then
        -- 1. Class-color Compact HealthBar
        local healthBar = frame.healthBar or frame.HealthBar
        if healthBar and healthBar.SetStatusBarColor then
            healthBar:SetStatusBarColor(color.r, color.g, color.b)
        end

        -- 2. Class-color Compact Name Text
        local nameFs = frame.name or frame.Name
        if nameFs and nameFs.SetTextColor then
            nameFs:SetTextColor(color.r, color.g, color.b)
        end

        -- 3. Circular Class Badge Button with Spec Tooltip
        local badge = frame.nkClassBadge
        if not badge then
            badge = CreateFrame("Button", nil, frame)
            badge:SetSize(18, 18)
            badge:SetFrameLevel((frame:GetFrameLevel() or 1) + 25)

            local icon = badge:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(badge)
            badge.icon = icon

            local border = badge:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
            border:SetSize(32, 32)
            border:SetPoint("CENTER", badge, "CENTER", 5, -4)
            badge.border = border

            badge:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)

            badge:SetScript("OnEnter", function(self)
                if not IsClassFeaturesEnabled() then return end
                local u = self.unit
                if u and UnitExists(u) then
                    ShowPortraitTooltip(self, u)
                end
            end)
            badge:SetScript("OnLeave", function(self)
                if currentTooltipOwner == self then
                    currentTooltipOwner = nil
                    currentTooltipUnit = nil
                end
                GameTooltip:Hide()
            end)
            badge:SetScript("OnClick", function(self)
                local u = self.unit
                if u and UnitExists(u) and not (InCombatLockdown and InCombatLockdown()) then
                    pcall(TargetUnit, u)
                end
            end)

            frame.nkClassBadge = badge
        end

        badge.unit = unit
        ApplyClassTextureToIcon(badge.icon, class)
        badge:Show()

        -- 4. Role Badge (top-right corner, clear of top-left class badge covering native role icon)
        UpdateBlizzRoleBadge(frame, unit, class, 13, "TOPRIGHT", -2, -2, 25)

        -- 5. Compact frames have native Blizzard auras; custom aura injection is omitted on compact frames to prevent taint
    else
        if frame.nkClassBadge then frame.nkClassBadge:Hide() end
        if frame.nkRoleBadge then frame.nkRoleBadge:Hide() end
        if frame.nkPermanentAuras then frame.nkPermanentAuras:Hide() end
    end
end

-------------------------------------------------------------------------------
-- 1c. Raid-Style Grid Party Frames (Grid / Incursione Stile)
-------------------------------------------------------------------------------
local function IsInRaidOrBattleground()
    if IsInRaid and SafeBoolean(SafeCall(IsInRaid), false) == true then
        return true, "raid"
    end
    if UnitInBattleground then
        local okB, bgIdx = pcall(UnitInBattleground, "player")
        if okB and bgIdx ~= nil and SafeBoolean(bgIdx, false) == true then
            if type(bgIdx) ~= "number" or bgIdx > 0 then
                return true, "pvp"
            end
        end
    end
    if C_PvP and C_PvP.IsBattleground and SafeBoolean(SafeCall(C_PvP.IsBattleground), false) == true then
        return true, "pvp"
    end
    if IsInInstance then
        local okI, inInst, instType = pcall(IsInInstance)
        if okI and SafeBoolean(inInst, false) == true and (instType == "raid" or instType == "pvp") then
            return true, instType
        end
    end
    return false, nil
end

local function IsGridRaidEnabled()
    return IsClassFeaturesEnabled() and (GetSettings().useGridRaidFrames == true)
end

local function IsGridPartyEnabled()
    if not IsClassFeaturesEnabled() then return false end
    local s = GetSettings()
    if IsInRaidOrBattleground() then
        return s.useGridRaidFrames == true
    end
    return s.useGridPartyFrames ~= false
end

function FP:IsNexusKitGridActive()
    return IsGridPartyEnabled()
end

local blizzHiddenByNK = {}

local BLIZZ_GROUP_CONTAINERS = {
    "CompactRaidFrameContainer",
    "CompactPartyFrame",
    "PartyFrame",
    "PartyMemberFrame1",
    "PartyMemberFrame2",
    "PartyMemberFrame3",
    "PartyMemberFrame4",
}

local function IsEditModeActiveSafe()
    local em = _G["EditModeManagerFrame"]
    if em and not IsForbiddenObj(em) and em.IsEditModeActive then
        local ok, active = pcall(em.IsEditModeActive, em)
        if ok and SafeBoolean(active, false) == true then
            return true
        end
    end
    return false
end

local function IsCompactPartyCVarEnabled()
    if GetCVarBool then
        local okC, val = pcall(GetCVarBool, "useCompactPartyFrames")
        if okC then return SafeBoolean(val, false) == true end
    elseif GetCVar then
        local okC, val = pcall(GetCVar, "useCompactPartyFrames")
        if okC then return (val == "1" or val == true) end
    end
    return false
end

local function IsGroupOrGridVisibleNow(s)
    local inGrp = (IsInGroup and SafeBoolean(SafeCall(IsInGroup), false))
        or (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0) > 0)
        or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0) > 0)
    if inGrp then return true end
    if s.gridPartyShowSolo == true then return true end
    local now = (GetTime and SafeCall(GetTime)) or 0
    return (s.gridPartyLocked == false) or (gridPreviewUntil > now)
end

local function ComputeBlizzHideFlags()
    if not IsGridPartyEnabled() then
        return false, false
    end
    local s = GetSettings()
    if IsInRaidOrBattleground() then
        return false, (s.useGridRaidFrames == true)
    end
    if not IsGroupOrGridVisibleNow(s) then
        return false, false
    end
    return (s.hideBlizzardPartyFrames ~= false), false
end

local function ShouldHideBlizzContainer(gName, wantHideParty, wantReplaceRaid)
    if not gName then return false end
    if gName == "CompactRaidFrameContainer" then
        return wantReplaceRaid or (wantHideParty and not _G["CompactPartyFrame"])
    end
    return wantHideParty or wantReplaceRaid
end

local function HookBlizzardGroupContainers()
    for _, gName in ipairs(BLIZZ_GROUP_CONTAINERS) do
        local f = _G[gName]
        if f and not IsForbiddenObj(f) and f.HookScript and not f.nkGroupHideHooked then
            f.nkGroupHideHooked = true
            f:HookScript("OnShow", function(self)
                if IsEditModeActiveSafe() then return end
                local wantHideParty, wantReplaceRaid = ComputeBlizzHideFlags()
                if ShouldHideBlizzContainer(gName, wantHideParty, wantReplaceRaid) then
                    if not (InCombatLockdown and InCombatLockdown()) then
                        blizzHiddenByNK[gName] = true
                        pcall(self.Hide, self)
                    else
                        pendingCombatGridSync = true
                    end
                end
            end)
        end
    end
end

local function SyncBlizzardGroupVisibility(wantHideParty, wantReplaceRaid)
    HookBlizzardGroupContainers()
    if InCombatLockdown and InCombatLockdown() then
        pendingCombatGridSync = true
        return
    end
    if IsEditModeActiveSafe() then return end

    local toRestore = {}
    local hasRestore = false
    for _, gName in ipairs(BLIZZ_GROUP_CONTAINERS) do
        local f = _G[gName]
        if ShouldHideBlizzContainer(gName, wantHideParty, wantReplaceRaid) then
            if f and not IsForbiddenObj(f) and f.IsShown and f:IsShown() then
                blizzHiddenByNK[gName] = true
                pcall(f.Hide, f)
            end
        elseif blizzHiddenByNK[gName] then
            toRestore[gName] = true
            blizzHiddenByNK[gName] = nil
            hasRestore = true
        end
    end

    if not hasRestore then return end

    local inRaidOrBG = IsInRaidOrBattleground()
    local inGrp = (IsInGroup and SafeBoolean(SafeCall(IsInGroup), false))
        or (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0) > 0)
        or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0) > 0)
    local useCompact = IsCompactPartyCVarEnabled()

    if not wantHideParty and not wantReplaceRaid then
        if UpdateRaidAndPartyFrames then
            pcall(UpdateRaidAndPartyFrames)
        end
        if inRaidOrBG and CompactRaidFrameManager_UpdateShown and CompactRaidFrameManager and not IsForbiddenObj(CompactRaidFrameManager) then
            pcall(CompactRaidFrameManager_UpdateShown, CompactRaidFrameManager)
        end
    end

    if toRestore["CompactRaidFrameContainer"] and not ShouldHideBlizzContainer("CompactRaidFrameContainer", wantHideParty, wantReplaceRaid) then
        local crfc = _G["CompactRaidFrameContainer"]
        if crfc and not IsForbiddenObj(crfc) and not crfc:IsShown() then
            if inRaidOrBG or (not _G["CompactPartyFrame"] and inGrp and useCompact) then
                pcall(crfc.Show, crfc)
            end
        end
    end

    if toRestore["CompactPartyFrame"] and not wantHideParty and not wantReplaceRaid and inGrp and not inRaidOrBG and useCompact then
        local cpf = _G["CompactPartyFrame"]
        if cpf and not IsForbiddenObj(cpf) and not cpf:IsShown() then
            pcall(cpf.Show, cpf)
        end
    end

    if toRestore["PartyFrame"] and not wantHideParty and not wantReplaceRaid and inGrp and not inRaidOrBG and not useCompact then
        local pf = _G["PartyFrame"]
        if pf and not IsForbiddenObj(pf) and not pf:IsShown() then
            pcall(pf.Show, pf)
        end
    end

    if not wantHideParty and not wantReplaceRaid and inGrp and not inRaidOrBG and not useCompact then
        for i = 1, 4 do
            local gName = "PartyMemberFrame" .. i
            if toRestore[gName] then
                local pf = _G[gName]
                local u = pf and (pf.unit or ("party" .. i))
                if pf and not IsForbiddenObj(pf) and u and UnitExists(u) and not pf:IsShown() then
                    pcall(pf.Show, pf)
                end
            end
        end
    end
end

local function UpdateVisibleBlizzardPartyFrames()
    if IsInRaidOrBattleground() then return end
    for i = 1, 4 do
        local frame = _G["PartyMemberFrame" .. i]
        if frame and not IsForbiddenObj(frame) and frame:IsShown() then
            UpdatePartyMember(frame)
        end
    end
    if CompactPartyFrame and not IsForbiddenObj(CompactPartyFrame) and CompactPartyFrame:IsShown() then
        for i = 1, 5 do
            local f = _G["CompactPartyFrameMember" .. i]
            if f then
                UpdateCompactPartyFrame(f, false)
            end
        end
    end
end

local GRID_POS_PRESETS = {
    { key = "LEFT",        labelKey = "GRID_POS_LEFT",        fallback = "Left (Default)",      point = "LEFT",       relPoint = "LEFT",       x = 30,   y = 40   },
    { key = "TOPLEFT",     labelKey = "GRID_POS_TOPLEFT",     fallback = "Top Left",            point = "TOPLEFT",    relPoint = "TOPLEFT",    x = 24,   y = -120 },
    { key = "BOTTOMLEFT",  labelKey = "GRID_POS_BOTTOMLEFT",  fallback = "Bottom Left",         point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 24,   y = 180  },
    { key = "CENTER_LEFT", labelKey = "GRID_POS_CENTER_LEFT", fallback = "Center Left",         point = "CENTER",     relPoint = "CENTER",     x = -260, y = 0    },
    { key = "RIGHT",       labelKey = "GRID_POS_RIGHT",       fallback = "Right",               point = "RIGHT",      relPoint = "RIGHT",      x = -160, y = 40   },
    { key = "CUSTOM",      labelKey = "GRID_POS_CUSTOM",      fallback = "Custom (Drag / X-Y)" },
}
FP.GRID_POS_PRESETS = GRID_POS_PRESETS

local function FindGridPosPreset(key)
    for _, opt in ipairs(GRID_POS_PRESETS) do
        if opt.key == key then return opt end
    end
    return GRID_POS_PRESETS[1]
end

local gridPreviewUntil = 0
local gridMembers = {}
local raidMembers = {}
local playerRaidBtn = nil
local gridContainer = CreateFrame("Frame", "NexusKitPartyGrid", UIParent)
gridContainer:SetSize(114, 240)
gridContainer:SetClampedToScreen(true)
gridContainer:EnableMouse(false)
gridContainer:SetPoint("LEFT", UIParent, "LEFT", 30, 40)
gridContainer:Hide()

-- Unprotected mover overlay (parented to UIParent with ZERO SecureUnitButtonTemplate children)
-- so dragging NEVER calls StartMoving/StopMovingOrSizing on NexusKitPartyGrid itself.
local gridMover = CreateFrame("Frame", "NKPartyGridMover", UIParent, "BackdropTemplate")
gridMover:SetSize(114, 140)
gridMover:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", 0, 0)
gridMover:SetFrameStrata("DIALOG")
gridMover:SetFrameLevel(40)
gridMover:SetClampedToScreen(true)
gridMover:SetMovable(true)
gridMover:EnableMouse(true)
gridMover:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1.5,
})
gridMover:SetBackdropColor(0.0, 0.85, 0.55, 0.20)
gridMover:SetBackdropBorderColor(0.0, 0.95, 0.62, 0.95)
gridMover:Hide()

local gridMoverLabel = gridMover:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
gridMoverLabel:SetPoint("CENTER", gridMover, "CENTER", 0, 0)
gridMoverLabel:SetJustifyH("CENTER")
gridMoverLabel:SetShadowOffset(1, -1)
gridMover.label = gridMoverLabel

local function SyncGridPercentFromContainer()
    local left, top = gridContainer:GetLeft(), gridContainer:GetTop()
    if not left or not top then return end
    local uiW = (UIParent and UIParent:GetWidth()) or 1920
    local uiH = (UIParent and UIParent:GetHeight()) or 1080
    if uiW <= 0 or uiH <= 0 then return end
    local scale = gridContainer:GetScale() or 1.0
    local absLeft = left * scale
    local absTop = top * scale
    local s = GetSettings()
    s.gridPartyPosX = math.max(0, math.min(92, math.floor((absLeft / uiW) * 100 + 0.5)))
    s.gridPartyPosY = math.max(8, math.min(95, math.floor((absTop / uiH) * 100 + 0.5)))
end

local function SyncGridMoverToContainer()
    if InCombatLockdown and InCombatLockdown() then return end
    if gridMover.nkDragging then return end
    gridMover:ClearAllPoints()
    local cw = gridContainer:GetWidth() or 114
    local ch = gridContainer:GetHeight() or 44
    gridMover:SetSize(math.max(114, cw), math.max(140, ch))
    gridMover:SetScale(gridContainer:GetScale() or 1.0)
    gridMover:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", 0, 0)
    if gridMover.label then
        gridMover.label:SetText((FP.L and FP.L["GRID_MOVER_LABEL"]) or "|cff00ff96Griglia NexKit|r\n|cffffffffTrascina ovunque|r")
    end
end

local function ApplyGridContainerPosition()
    if InCombatLockdown and InCombatLockdown() then return end
    local s = GetSettings()
    local scale = s.gridPartyScale or 1.0
    if scale <= 0 then scale = 1.0 end
    if type(s.gridPartyPos) == "table" and s.gridPartyPos.point and not s.gridPartyPos.unscaled then
        s.gridPartyPos.x = (s.gridPartyPos.x or 30) * scale
        s.gridPartyPos.y = (s.gridPartyPos.y or 40) * scale
        s.gridPartyPos.unscaled = true
        s.gridPartyPosPreset = "CUSTOM"
    end
    gridContainer:SetScale(scale)
    gridContainer:ClearAllPoints()
    if type(s.gridPartyPos) == "table" and s.gridPartyPos.point then
        local px = (s.gridPartyPos.x or 30) / scale
        local py = (s.gridPartyPos.y or 40) / scale
        gridContainer:SetPoint(s.gridPartyPos.point, UIParent, s.gridPartyPos.relPoint or "BOTTOMLEFT", px, py)
    else
        local preset = FindGridPosPreset(s.gridPartyPosPreset or "LEFT")
        if preset.key == "CUSTOM" then preset = GRID_POS_PRESETS[1] end
        gridContainer:SetPoint(preset.point, UIParent, preset.relPoint, preset.x / scale, preset.y / scale)
    end
    gridContainer.posLoaded = true
    if (s.gridPartyPosPreset or "LEFT") ~= "CUSTOM" or s.gridPartyPosX == nil or s.gridPartyPosY == nil then
        SyncGridPercentFromContainer()
    end
    if not gridMover.nkDragging and gridMover:IsShown() then
        SyncGridMoverToContainer()
    end
end

local function CommitGridMoverPosition()
    if gridMover.nkDragging then
        gridMover:SetScript("OnUpdate", nil)
        gridMover.nkDragging = false
        pcall(gridMover.StopMovingOrSizing, gridMover)
    end
    if InCombatLockdown and InCombatLockdown() then return end
    local left, top = gridMover:GetLeft(), gridMover:GetTop()
    if left and top then
        local s = GetSettings()
        local scale = gridMover:GetScale() or 1.0
        s.gridPartyPosPreset = "CUSTOM"
        s.gridPartyPos = {
            point = "TOPLEFT",
            relPoint = "BOTTOMLEFT",
            x = left * scale,
            y = top * scale,
            unscaled = true,
        }
        ApplyGridContainerPosition()
        SyncGridPercentFromContainer()
        SyncGridMoverToContainer()
        if FP.RefreshSettingsUI then FP:RefreshSettingsUI() end
    end
end

gridMover:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local startL, startT = self:GetLeft(), self:GetTop()
    if startL and startT then
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", startL, startT)
    end
    self.nkDragging = true
    self:StartMoving()
    self:SetScript("OnUpdate", function(mv)
        if InCombatLockdown and InCombatLockdown() then
            mv:SetScript("OnUpdate", nil)
            mv.nkDragging = false
            pcall(mv.StopMovingOrSizing, mv)
            mv:Hide()
            return
        end
        local l, t = mv:GetLeft(), mv:GetTop()
        if l and t then
            gridContainer:ClearAllPoints()
            gridContainer:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
            if mv.label then
                local uiW = (UIParent and UIParent:GetWidth()) or 1920
                local uiH = (UIParent and UIParent:GetHeight()) or 1080
                local mScale = mv:GetScale() or 1.0
                local xP = math.max(0, math.min(92, math.floor(((l * mScale) / uiW) * 100 + 0.5)))
                local yP = math.max(8, math.min(95, math.floor(((t * mScale) / uiH) * 100 + 0.5)))
                mv.label:SetText(string.format("|cff00ff96Griglia NexKit|r\n|cffffffff%d%%  /  %d%%|r", xP, yP))
            end
        end
    end)
end)
gridMover:SetScript("OnMouseUp", function(self, button)
    if button == "LeftButton" then
        CommitGridMoverPosition()
    end
end)
gridMover:SetScript("OnHide", function(self)
    if self.nkDragging then
        self:SetScript("OnUpdate", nil)
        self.nkDragging = false
        pcall(self.StopMovingOrSizing, self)
    end
end)

-- Pure C++ 4-edge texture overlay so Blizzard's ColorCurve secret RGBA values can tint borders
-- via Texture:SetVertexColor() without running Backdrop.lua Lua comparisons.
local function CreateEdgeBorderOverlay(parent, thickness, outset, frameLevel)
    return FP:CreateEdgeBorderOverlay(parent, thickness, outset, frameLevel)
end

local function ApplySecretBorderColor(overlay, colorObj)
    FP:ApplySecretBorderColor(overlay, colorObj)
end

local function CheckUnitRange(unit)
    if not unit then return false end
    if UnitExists then
        local okE, exists = pcall(UnitExists, unit)
        if not okE or SafeBoolean(exists, false) ~= true then return false end
    end
    if UnitIsUnit then
        local okU, isSelf = pcall(UnitIsUnit, unit, "player")
        if okU and SafeBoolean(isSelf, false) == true then return true end
    end
    -- Note: Never call CheckInteractDistance(unit, 4) automatically on unit frames:
    -- in WoW 12.0 / Midnight it is a protected/restricted API that triggers ADDON_ACTION_BLOCKED.
    if UnitInRange then
        local okR, inRange, checked = pcall(UnitInRange, unit)
        if okR then
            local isChecked = SafeBoolean(checked, nil)
            if isChecked == true then
                return SafeBoolean(inRange, true)
            elseif isChecked == nil then
                -- Classic / Midnight fallback if 2nd return value is omitted or secret
                return SafeBoolean(inRange, true)
            end
        end
    end
    return true
end

local function ConfigureGridDispelBinding(btn)
    if not btn or (InCombatLockdown and InCombatLockdown()) then return end
    local dispelInfo = FP.GetPlayerDispelInfo and FP:GetPlayerDispelInfo()
    local pickedSpell = nil
    if dispelInfo and dispelInfo.spellsBySchool then
        pickedSpell = dispelInfo.spellsBySchool["Magic"]
        if not pickedSpell then
            local _, firstSpell = next(dispelInfo.spellsBySchool)
            pickedSpell = firstSpell
        end
    end
    if pickedSpell and pickedSpell.name then
        pcall(btn.SetAttribute, btn, "shift-type1", "spell")
        pcall(btn.SetAttribute, btn, "shift-spell1", pickedSpell.name)
    else
        pcall(btn.SetAttribute, btn, "shift-type1", nil)
        pcall(btn.SetAttribute, btn, "shift-spell1", nil)
    end
end

local function RefreshAllGridDispelBindings()
    if InCombatLockdown and InCombatLockdown() then return end
    for i = 1, #gridMembers do
        if gridMembers[i] then
            ConfigureGridDispelBinding(gridMembers[i])
        end
    end
    for r = 1, #raidMembers do
        if raidMembers[r] then
            ConfigureGridDispelBinding(raidMembers[r])
        end
    end
end

local RAID_CELL_W = 86
local RAID_CELL_H = 38
local RAID_COL_STEP = 89
local RAID_ROW_STEP = 41

local function CreateGridMemberButton(frameName, unit, isRaidCell)
    local isRaid = (isRaidCell == true)
    local btn = CreateFrame("Button", frameName, gridContainer, "SecureUnitButtonTemplate")
    btn:SetSize(isRaid and RAID_CELL_W or 114, isRaid and RAID_CELL_H or 44)
    btn:SetAttribute("type1", "target")
    if isRaid then
        btn:SetAttribute("type2", "togglemenu")
    end
    btn:SetAttribute("unit", unit)
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn.unit = unit
    btn.isRaidCell = isRaid
    ConfigureGridDispelBinding(btn)

    -- 1px cell border
    local border = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    border:SetAllPoints(btn)
    border:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    border:SetBackdropBorderColor(0.12, 0.12, 0.12, 0.95)
    btn.border = border

    -- Threat / Aggro Border (Red)
    local threatBorder = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    threatBorder:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
    threatBorder:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
    threatBorder:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 2,
    })
    threatBorder:SetBackdropBorderColor(1.0, 0.1, 0.1, 1.0)
    threatBorder:Hide()
    btn.threatBorder = threatBorder

    -- Target Highlight Border (Gold/White)
    local targetBorder = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    targetBorder:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
    targetBorder:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
    targetBorder:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1.5,
    })
    targetBorder:SetBackdropBorderColor(1.0, 0.95, 0.6, 0.95)
    targetBorder:Hide()
    btn.targetBorder = targetBorder

    -- Dispellable Debuff Glow Border (Bright school color around grid member)
    local dispelBorder = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    dispelBorder:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
    dispelBorder:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    dispelBorder:SetFrameLevel(btn:GetFrameLevel() + 6)
    dispelBorder:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 2.5,
    })
    dispelBorder:SetBackdropBorderColor(0.20, 0.65, 1.00, 1.00)
    dispelBorder:Hide()
    btn.dispelBorder = dispelBorder

    btn.secretDispelLayers = {}
    for dl = 1, 4 do
        btn.secretDispelLayers[dl] = CreateEdgeBorderOverlay(btn, 2.5, 2, btn:GetFrameLevel() + 7 + dl)
    end

    -- Health Bar
    local barBottom = isRaid and 5 or 6
    local hpBar = CreateFrame("StatusBar", nil, btn)
    hpBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hpBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, barBottom)
    hpBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    hpBar:SetMinMaxValues(0, 1)
    hpBar:SetValue(1)
    btn.hpBar = hpBar

    -- Darkened background for missing health deficit
    local hpBg = hpBar:CreateTexture(nil, "BACKGROUND")
    hpBg:SetAllPoints(hpBar)
    hpBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    hpBg:SetVertexColor(0.1, 0.1, 0.1, 0.88)
    btn.hpBg = hpBg

    -- Power Bar (bottom)
    local powerBar = CreateFrame("StatusBar", nil, btn)
    powerBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
    powerBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    powerBar:SetHeight(isRaid and 4 or 5)
    powerBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    powerBar:SetMinMaxValues(0, 1)
    powerBar:SetValue(1)
    btn.powerBar = powerBar

    local powerBg = powerBar:CreateTexture(nil, "BACKGROUND")
    powerBg:SetAllPoints(powerBar)
    powerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    powerBg:SetVertexColor(0.05, 0.05, 0.05, 0.9)
    btn.powerBg = powerBg

    -- Name Text (Row 1 Left; width clamped cleanly so debuffs at Top-Right and secret names never collide)
    local nameText = hpBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", hpBar, "TOPLEFT", isRaid and 3 or 4, isRaid and -2 or -3)
    nameText:SetWidth(isRaid and 52 or 72)
    nameText:SetWordWrap(false)
    if isRaid then
        local nFont = nameText:GetFont()
        if nFont then nameText:SetFont(nFont, 10, "") end
    end
    nameText:SetShadowOffset(1, -1)
    nameText:SetJustifyH("LEFT")
    btn.nameText = nameText

    -- Character Level Text (Party only; omitted on compact Raid cells so HoT icons sit cleanly in bottom-left)
    if not isRaid then
        local levelText = hpBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        levelText:SetPoint("BOTTOMLEFT", hpBar, "BOTTOMLEFT", 3, 2)
        local lFont = levelText:GetFont()
        if lFont then levelText:SetFont(lFont, 9, "OUTLINE") end
        levelText:SetShadowOffset(1, -1)
        levelText:SetJustifyH("LEFT")
        btn.levelText = levelText
    end

    -- Health Deficit / Status Text (Row 2 Right, clear of Name & Debuffs on Row 1 and Role icon at Bottom-Right)
    local hpText = hpBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hpText:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", isRaid and -16 or -19, 2)
    hpText:SetWidth(isRaid and 30 or 54)
    hpText:SetWordWrap(false)
    if isRaid then
        local hFont = hpText:GetFont()
        if hFont then hpText:SetFont(hFont, 9, "") end
    end
    hpText:SetShadowOffset(1, -1)
    hpText:SetJustifyH("RIGHT")
    btn.hpText = hpText

    -- Crisp Death Cross shown next to bottom status text when Dead / Ghost
    local deadCross = CreateFrame("Frame", nil, hpBar)
    deadCross:SetSize(9, 10)
    deadCross:SetPoint("RIGHT", hpText, "LEFT", -2, 0)
    deadCross:SetFrameLevel(hpBar:GetFrameLevel() + 2)
    deadCross:Hide()

    local dcV = deadCross:CreateTexture(nil, "OVERLAY")
    dcV:SetTexture("Interface\\Buttons\\WHITE8x8")
    dcV:SetSize(2, 10)
    dcV:SetPoint("CENTER", deadCross, "CENTER", 0, 0)
    local dcH = deadCross:CreateTexture(nil, "OVERLAY")
    dcH:SetTexture("Interface\\Buttons\\WHITE8x8")
    dcH:SetSize(8, 2)
    dcH:SetPoint("CENTER", deadCross, "CENTER", 0, 2)
    deadCross.vTex = dcV
    deadCross.hTex = dcH
    btn.deadCross = deadCross

    -- Role Icon (Tank / Healer / DPS in bottom-right of health bar, clear of debuffs & buffs)
    local roleOverlay = CreateFrame("Frame", nil, hpBar)
    roleOverlay:SetSize(isRaid and 12 or 14, isRaid and 12 or 14)
    roleOverlay:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", isRaid and -2 or -3, 2)
    roleOverlay:SetFrameLevel(hpBar:GetFrameLevel() + 2)
    roleOverlay:Hide()

    local roleIcon = roleOverlay:CreateTexture(nil, "OVERLAY")
    roleIcon:SetAllPoints(roleOverlay)
    btn.roleOverlay = roleOverlay
    btn.roleIcon = roleIcon

    -- Player Buff Icons (Party: 3 slots outside right; Raid: 2 compact slots inside bottom-left)
    btn.buffSlots = {}
    local numBuffs = isRaid and 2 or 3
    for b = 1, numBuffs do
        local bParent = isRaid and hpBar or btn
        local bBtn = CreateFrame("Button", nil, bParent, "BackdropTemplate")
        bBtn:SetSize(isRaid and 12 or 18, isRaid and 12 or 18)
        bBtn:SetFrameLevel(isRaid and (hpBar:GetFrameLevel() + 3) or (btn:GetFrameLevel() + 5))
        if isRaid then
            bBtn:SetPoint("BOTTOMLEFT", hpBar, "BOTTOMLEFT", 2 + (b - 1) * 14, 2)
        else
            bBtn:SetPoint("LEFT", btn, "RIGHT", 5 + (b - 1) * 20, 0)
        end
        bBtn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        bBtn:SetBackdropColor(0.05, 0.05, 0.08, 0.85)
        bBtn:SetBackdropBorderColor(0.45, 0.45, 0.50, 0.8)

        local icon = bBtn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", bBtn, "TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", bBtn, "BOTTOMRIGHT", -1, 1)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        bBtn.icon = icon

        local cd = CreateFrame("Cooldown", nil, bBtn, "CooldownFrameTemplate")
        cd:SetPoint("TOPLEFT", bBtn, "TOPLEFT", 1, -1)
        cd:SetPoint("BOTTOMRIGHT", bBtn, "BOTTOMRIGHT", -1, 1)
        if cd.SetReverse then cd:SetReverse(true) end
        if cd.SetDrawEdge then cd:SetDrawEdge(true) end
        if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.48) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        cd:Hide()
        bBtn.cd = cd

        local overlay = CreateFrame("Frame", nil, bBtn)
        overlay:SetAllPoints(bBtn)
        overlay:SetFrameLevel(cd:GetFrameLevel() + 5)

        local countFs = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        countFs:SetPoint("BOTTOMRIGHT", bBtn, "BOTTOMRIGHT", 2, -1)
        bBtn.countFs = countFs

        bBtn:SetScript("OnEnter", function(self)
            if not self.unit then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local ok = false
            if self.rawInstanceID ~= nil and GameTooltip.SetUnitBuffByAuraInstanceID then
                ok = pcall(GameTooltip.SetUnitBuffByAuraInstanceID, GameTooltip, self.unit, self.rawInstanceID)
            end
            if not ok and self.auraIndex then
                pcall(GameTooltip.SetUnitBuff, GameTooltip, self.unit, self.auraIndex, self.auraFilter)
            end
            GameTooltip:Show()
        end)
        bBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if bBtn.SetPropagateMouseClicks then pcall(bBtn.SetPropagateMouseClicks, bBtn, true) end
        bBtn:Hide()

        btn.buffSlots[b] = bBtn
    end

    -- Debuff Icons (2 slots in top right)
    btn.debuffSlots = {}
    local debSize = isRaid and 12 or 16
    local debStep = isRaid and 14 or 18
    for d = 1, 2 do
        local dBtn = CreateFrame("Button", nil, hpBar, "BackdropTemplate")
        dBtn:SetSize(debSize, debSize)
        dBtn:SetPoint("TOPRIGHT", hpBar, "TOPRIGHT", -((d - 1) * debStep + 2), -2)
        dBtn:SetFrameLevel(hpBar:GetFrameLevel() + 3)
        dBtn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        dBtn:SetBackdropColor(0.05, 0.05, 0.08, 0.85)
        dBtn:SetBackdropBorderColor(0.85, 0.2, 0.2, 1.0)

        local icon = dBtn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", dBtn, "TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", dBtn, "BOTTOMRIGHT", -1, 1)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        dBtn.icon = icon

        local cd = CreateFrame("Cooldown", nil, dBtn, "CooldownFrameTemplate")
        cd:SetPoint("TOPLEFT", dBtn, "TOPLEFT", 1, -1)
        cd:SetPoint("BOTTOMRIGHT", dBtn, "BOTTOMRIGHT", -1, 1)
        if cd.SetReverse then cd:SetReverse(true) end
        if cd.SetDrawEdge then cd:SetDrawEdge(true) end
        if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.48) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        cd:Hide()
        dBtn.cd = cd

        local overlay = CreateFrame("Frame", nil, dBtn)
        overlay:SetAllPoints(dBtn)
        overlay:SetFrameLevel(cd:GetFrameLevel() + 5)

        local countFs = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        countFs:SetPoint("BOTTOMRIGHT", dBtn, "BOTTOMRIGHT", 2, -1)
        dBtn.countFs = countFs
        dBtn.secretOverlay = CreateEdgeBorderOverlay(dBtn, 1.5, 0, overlay:GetFrameLevel() + 2)

        dBtn:SetScript("OnEnter", function(self)
            if not self.unit then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local ok = false
            if self.rawInstanceID ~= nil and GameTooltip.SetUnitDebuffByAuraInstanceID then
                ok = pcall(GameTooltip.SetUnitDebuffByAuraInstanceID, GameTooltip, self.unit, self.rawInstanceID)
            end
            if not ok and self.auraIndex then
                pcall(GameTooltip.SetUnitDebuff, GameTooltip, self.unit, self.auraIndex, self.auraFilter)
            end
            GameTooltip:Show()
        end)
        dBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if dBtn.SetPropagateMouseClicks then pcall(dBtn.SetPropagateMouseClicks, dBtn, true) end
        dBtn:Hide()

        btn.debuffSlots[d] = dBtn
    end

    btn:SetScript("OnEnter", function(self)
        if self.unit and UnitExists(self.unit) then
            ShowPortraitTooltip(self, self.unit)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if currentTooltipOwner == self then
            currentTooltipOwner = nil
            currentTooltipUnit = nil
        end
        GameTooltip:Hide()
    end)
    if not isRaid then
        btn:SetScript("OnMouseUp", function(self, button)
            if button == "RightButton" and not (InCombatLockdown and InCombatLockdown()) then
                local u = self.unit
                if u and UnitExists(u) then
                    if u == "player" and PlayerFrameDropDown then
                        ToggleDropDownMenu(1, nil, PlayerFrameDropDown, "cursor")
                    else
                        local num = u:match("^party(%d+)$")
                        local dd = num and _G["PartyMemberFrame" .. num .. "DropDown"]
                        if dd then
                            ToggleDropDownMenu(1, nil, dd, "cursor")
                        end
                    end
                end
            end
        end)
    end

    return btn
end

for i = 1, 5 do
    local btn = CreateGridMemberButton("NKPartyGridMember" .. i, GRID_UNITS[i], false)
    btn:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", 0, -((i - 1) * 47))
    btn:Hide()
    gridMembers[i] = btn
end

local function EnsureRaidGridMembers()
    if #raidMembers == 40 then return true end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    for r = 1, 40 do
        if not raidMembers[r] then
            local btn = CreateGridMemberButton("NKPartyGridRaidMember" .. r, RAID_UNITS[r], true)
            local col = math.floor((r - 1) / 5)
            local row = (r - 1) % 5
            btn:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", col * RAID_COL_STEP, -(row * RAID_ROW_STEP))
            btn:Hide()
            raidMembers[r] = btn
        end
    end
    return true
end

local pendingCombatGridSync = false
local gridDriversMode = "none" -- "none" | "party" | "raid"
local gridDriversActive = false
local gridDriversSoloState = nil

-- Register Blizzard secure unit visibility drivers (RegisterUnitWatch for party1..4 / raid1..40
-- and RegisterStateDriver for player) so members joining or leaving DURING combat appear and
-- disappear immediately without InCombatLockdown() blocking btn:Show()/btn:Hide().
local function UnregisterGridMemberList(list)
    for idx = 1, #list do
        local mBtn = list[idx]
        if mBtn then
            if UnregisterUnitWatch then pcall(UnregisterUnitWatch, mBtn) end
            if UnregisterStateDriver then pcall(UnregisterStateDriver, mBtn, "visibility") end
            mBtn:Hide()
        end
    end
end

local function SyncGridVisibilityDrivers(mode, showSolo)
    if mode == true then mode = "party" elseif mode == false or not mode then mode = "none" end
    if not (RegisterUnitWatch and RegisterStateDriver) then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingCombatGridSync = true
        return
    end
    local wantSolo = (showSolo == true)
    if mode == "party" then
        if gridDriversMode == "party" and gridDriversSoloState == wantSolo then
            return
        end
        UnregisterGridMemberList(raidMembers)
        local pBtn = gridMembers[1]
        if pBtn then
            if UnregisterUnitWatch then pcall(UnregisterUnitWatch, pBtn) end
            pcall(RegisterStateDriver, pBtn, "visibility", wantSolo and "show" or "[group] show; hide")
        end
        for i = 2, 5 do
            local mBtn = gridMembers[i]
            if mBtn then
                if UnregisterStateDriver then pcall(UnregisterStateDriver, mBtn, "visibility") end
                pcall(RegisterUnitWatch, mBtn)
            end
        end
        gridDriversMode = "party"
        gridDriversActive = true
        gridDriversSoloState = wantSolo
    elseif mode == "raid" then
        if gridDriversMode == "raid" then
            return
        end
        if not EnsureRaidGridMembers() then
            pendingCombatGridSync = true
            return
        end
        UnregisterGridMemberList(gridMembers)
        for r = 1, 40 do
            local rBtn = raidMembers[r]
            if rBtn then
                if UnregisterStateDriver then pcall(UnregisterStateDriver, rBtn, "visibility") end
                pcall(RegisterUnitWatch, rBtn)
            end
        end
        gridDriversMode = "raid"
        gridDriversActive = true
        gridDriversSoloState = nil
    else
        if gridDriversMode == "none" and not gridDriversActive then return end
        UnregisterGridMemberList(gridMembers)
        UnregisterGridMemberList(raidMembers)
        gridDriversMode = "none"
        gridDriversActive = false
        gridDriversSoloState = nil
    end
end

local function ReadUnitBarValues(unit, valFn, maxFn)
    local rawVal, rawMax = nil, nil
    if valFn then
        local ok, v = pcall(valFn, unit)
        if ok and v ~= nil then rawVal = v end
    end
    if maxFn then
        local ok, v = pcall(maxFn, unit)
        if ok and v ~= nil then rawMax = v end
    end
    local isSafe = (rawVal ~= nil and rawMax ~= nil)
        and (not IsSecretVal(rawVal))
        and (not IsSecretVal(rawMax))
    if isSafe then
        local okDiff = pcall(function()
            return type(rawVal) == "number" and type(rawMax) == "number" and (rawMax - rawVal)
        end)
        if not okDiff or type(rawVal) ~= "number" or type(rawMax) ~= "number" then
            isSafe = false
        end
    end
    return rawVal, rawMax, isSafe
end

-- StatusBar:SetMinMaxValues and SetValue accept WoW Midnight 12.0 secret numbers natively,
-- allowing live health/power bar animation in combat without exposing secret arithmetic.
local function ApplyUnitStatusBarValues(bar, unit, rawVal, rawMax, isSafe, forceEmpty, fallbackFull, pctFn)
    if forceEmpty then
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        return
    end
    if isSafe then
        bar:SetMinMaxValues(0, (rawMax > 0) and rawMax or 1)
        bar:SetValue(rawVal)
        return
    end
    local okBar = false
    if rawVal ~= nil and rawMax ~= nil then
        local okMM = pcall(bar.SetMinMaxValues, bar, 0, rawMax)
        if okMM then
            okBar = pcall(bar.SetValue, bar, rawVal)
        end
    end
    if not okBar and pctFn then
        local okP, pct = pcall(pctFn, unit)
        if okP and pct ~= nil then
            local okP1 = pcall(bar.SetMinMaxValues, bar, 0, 1)
            if okP1 then
                okBar = pcall(bar.SetValue, bar, pct)
            end
        end
    end
    if not okBar then
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(fallbackFull and 1 or 0)
    end
end

local function UpdateGridMember(btn)
    if not btn then return end
    local unit = btn.unit
    local exists = SafeUnitExists(unit)
    local inCombat = InCombatLockdown and InCombatLockdown()
    if not exists then
        if not gridDriversActive then
            if not inCombat then
                btn:Hide()
            else
                pendingCombatGridSync = true
            end
        end
        return
    end

    if not gridDriversActive then
        if not inCombat then
            btn:Show()
        elseif not btn:IsShown() then
            pendingCombatGridSync = true
            return
        end
    elseif not btn:IsShown() then
        return
    end

    local color, class = GetUnitClassColor(unit)
    color = color or { r = 0.6, g = 0.6, b = 0.6 }

    local okName, rawName = pcall(UnitName, unit)
    if okName and IsSafeStr(rawName) then
        local maxLen = btn.isRaidCell and 8 or 11
        local cutLen = btn.isRaidCell and 7 or 9
        local dispName = (#rawName > maxLen) and (string.sub(rawName, 1, cutLen) .. "..") or rawName
        btn.lastSafeName = dispName
        btn.nameText:SetText(dispName)
    elseif okName and IsSecretVal(rawName) then
        local okSet = pcall(btn.nameText.SetText, btn.nameText, rawName)
        if not okSet then
            btn.nameText:SetText(btn.lastSafeName or unit)
        end
    else
        btn.nameText:SetText(btn.lastSafeName or unit)
    end

    if btn.levelText then
        local lvl = UnitLevel and SafeNumber(SafeCall(UnitLevel, unit), 0) or 0
        if lvl > 0 then
            btn.levelText:SetText(string.format("|cffffd100%d|r", lvl))
            btn.levelText:Show()
        elseif lvl == -1 then
            btn.levelText:SetText("|cffff4040??|r")
            btn.levelText:Show()
        else
            btn.levelText:SetText("")
            btn.levelText:Hide()
        end
    end

    if btn.roleOverlay and btn.roleIcon then
        local unitRole = ResolveUnitPartyRole(unit, class, not btn.isRaidCell)
        ApplyRoleIcon(btn.roleOverlay, btn.roleIcon, unitRole)
    end
    if btn.hpText and btn.hpBar then
        btn.hpText:ClearAllPoints()
        if btn.roleOverlay and btn.roleOverlay:IsShown() then
            btn.hpText:SetPoint("BOTTOMRIGHT", btn.roleOverlay, "BOTTOMLEFT", -3, 0)
        else
            btn.hpText:SetPoint("BOTTOMRIGHT", btn.hpBar, "BOTTOMRIGHT", btn.isRaidCell and -3 or -4, 2)
        end
    end

    local rawHp, rawMaxHp, isSafeHp = ReadUnitBarValues(unit, UnitHealth, UnitHealthMax)

    local isDead = false
    local isGhost = false
    if UnitIsGhost then
        local okG, ghost = pcall(UnitIsGhost, unit)
        if okG then isGhost = SafeBoolean(ghost, false) end
    end
    if UnitIsDead then
        local okD, dead = pcall(UnitIsDead, unit)
        if okD then isDead = SafeBoolean(dead, false) end
    end
    if isGhost then isDead = true end

    local isConnected = true
    if UnitIsConnected then
        local okC, conn = pcall(UnitIsConnected, unit)
        if okC then isConnected = SafeBoolean(conn, true) end
    end

    if not isConnected then
        ApplyUnitStatusBarValues(btn.hpBar, unit, rawHp, rawMaxHp, isSafeHp, true, false, UnitHealthPercent)
        btn.hpBar:SetStatusBarColor(0.4, 0.4, 0.4)
        btn.hpBg:SetVertexColor(0.15, 0.15, 0.15, 0.9)
        btn.hpText:SetText("|cff888888Off|r")
        if btn.deadCross then btn.deadCross:Hide() end
    elseif isDead then
        ApplyUnitStatusBarValues(btn.hpBar, unit, rawHp, rawMaxHp, isSafeHp, true, false, UnitHealthPercent)
        btn.hpBar:SetStatusBarColor(0.25, 0.25, 0.25)
        btn.hpBg:SetVertexColor(0.1, 0.1, 0.1, 0.9)
        if isGhost then
            btn.hpText:SetText(btn.isRaidCell and "|cffaaaaaaFant.|r" or "|cffaaaaaaFantasma|r")
        else
            btn.hpText:SetText("|cffff2020Morto|r")
        end
        if btn.deadCross then
            local cr, cg, cb = isGhost and 0.72 or 1.0, isGhost and 0.76 or 0.22, isGhost and 0.85 or 0.22
            btn.deadCross.vTex:SetVertexColor(cr, cg, cb, 0.95)
            btn.deadCross.hTex:SetVertexColor(cr, cg, cb, 0.95)
            btn.deadCross:Show()
        end
    else
        if btn.deadCross then btn.deadCross:Hide() end
        ApplyUnitStatusBarValues(btn.hpBar, unit, rawHp, rawMaxHp, isSafeHp, false, true, UnitHealthPercent)
        btn.hpBar:SetStatusBarColor(color.r, color.g, color.b)
        btn.hpBg:SetVertexColor(color.r * 0.22, color.g * 0.22, color.b * 0.22, 0.9)
        local deficit = (isSafeHp and (rawMaxHp - rawHp)) or 0
        if isSafeHp and deficit > 0 then
            if deficit >= 1000 then
                btn.hpText:SetText(string.format("-%.1fk", deficit / 1000))
            else
                btn.hpText:SetText(string.format("-%d", deficit))
            end
            btn.hpText:SetTextColor(1.0, 0.35, 0.35, 1.0)
        elseif not isSafeHp and UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
            local okPct, pct100 = pcall(UnitHealthPercent, unit, false, CurveConstants.ScaleTo100)
            local okFmt = okPct and pct100 ~= nil and pcall(btn.hpText.SetFormattedText, btn.hpText, "%.0f%%", pct100)
            if okFmt then
                btn.hpText:SetTextColor(1.0, 0.92, 0.72, 0.90)
            else
                btn.hpText:SetText("")
            end
        else
            btn.hpText:SetText("")
        end
    end

    local rawPower, rawMaxPower, isSafePower = ReadUnitBarValues(unit, UnitPower, UnitPowerMax)
    ApplyUnitStatusBarValues(btn.powerBar, unit, rawPower, rawMaxPower, isSafePower, (not isConnected or isDead), false, UnitPowerPercent)

    local powerType = 0
    if UnitPowerType then
        local ok, pt = pcall(UnitPowerType, unit)
        if ok then powerType = SafeNumber(pt, 0) end
    end
    if powerType == 0 then
        btn.powerBar:SetStatusBarColor(0.18, 0.45, 0.95)
    elseif powerType == 1 then
        btn.powerBar:SetStatusBarColor(0.92, 0.2, 0.2)
    elseif powerType == 3 then
        btn.powerBar:SetStatusBarColor(0.95, 0.85, 0.15)
    elseif powerType == 6 then
        btn.powerBar:SetStatusBarColor(0.0, 0.82, 1.0)
    else
        btn.powerBar:SetStatusBarColor(0.5, 0.5, 0.5)
    end

    -- Threat / Aggro Border (Red)
    local threat = nil
    if UnitThreatSituation then
        local okT, tVal = pcall(UnitThreatSituation, unit)
        if okT and IsAccessibleVal(tVal) then
            local okNum, isNum = pcall(function() return type(tVal) == "number" and tVal >= 0 end)
            if okNum and isNum then
                threat = tVal
            end
        end
    end
    if threat and threat >= 3 then
        btn.threatBorder:Show()
        btn.threatBorder:SetBackdropBorderColor(1.0, 0.1, 0.1, 1.0)
    elseif threat and threat >= 2 then
        btn.threatBorder:Show()
        btn.threatBorder:SetBackdropBorderColor(1.0, 0.6, 0.0, 1.0)
    else
        btn.threatBorder:Hide()
    end

    -- Target Highlight Border
    local isTarget = false
    if UnitIsUnit then
        local okT, same = pcall(UnitIsUnit, unit, "target")
        if okT then isTarget = SafeBoolean(same, false) end
    end
    if isTarget then
        btn.targetBorder:Show()
    else
        btn.targetBorder:Hide()
    end

    -- Range Check / Fading
    local inRange = CheckUnitRange(unit)
    btn:SetAlpha(inRange and 1.0 or 0.55)

    -- Auras (DBM-filtered Major Combat Buffs, Externals, Defensives & HoTs)
    local buffs = GetPartyUnitBuffs(unit)
    local maxBuffSlots = #btn.buffSlots
    for b = 1, maxBuffSlots do
        local bBtn = btn.buffSlots[b]
        if b <= #buffs then
            local buff = buffs[b]
            bBtn.unit = unit
            bBtn.auraIndex = buff.index
            bBtn.auraFilter = buff.auraFilter
            bBtn.rawInstanceID = buff.rawInstanceID
            SafeSetAuraTexture(bBtn.icon, buff.rawIcon, buff.icon)
            local prio = buff.priority or 0
            if buff.isVerifiedMine then
                -- Confirmed player-cast buff (Bright Emerald Green)
                bBtn:SetBackdropBorderColor(0.15, 1.00, 0.45, 1.0)
            elseif prio >= 95 then
                -- Major Defensive / Immunity / External save (Bright Cyan)
                bBtn:SetBackdropBorderColor(0.15, 0.88, 1.0, 1.0)
            elseif buff.isPlayerBuff then
                -- Player buff (Bright Gold)
                bBtn:SetBackdropBorderColor(1.0, 0.85, 0.0, 0.95)
            else
                -- Other / unverified buff when source is hidden in combat (Steel-Blue)
                bBtn:SetBackdropBorderColor(0.45, 0.58, 0.82, 0.85)
            end
            ApplyAuraSlotCooldown(bBtn.cd, buff)
            local bCount = SafeNumber(buff.count, 0)
            if bCount > 1 then
                bBtn.countFs:SetText(tostring(bCount))
                bBtn.countFs:Show()
            else
                bBtn.countFs:Hide()
            end
            bBtn:Show()
        else
            bBtn.unit = nil
            bBtn.auraIndex = nil
            bBtn.auraFilter = nil
            bBtn.rawInstanceID = nil
            if bBtn.cd then pcall(bBtn.cd.Clear, bBtn.cd); bBtn.cd:Hide() end
            bBtn:Hide()
        end
    end

    -- Debuffs (Top right) & Grid Dispel Glow
    local debuffs = GetPartyUnitDebuffs(unit)
    local firstDispellable = nil
    local secretEntries = {}
    for d = 1, #debuffs do
        if debuffs[d].canDispel and not firstDispellable then
            firstDispellable = debuffs[d]
        elseif debuffs[d].secretColorObj then
            secretEntries[#secretEntries + 1] = debuffs[d].secretColorObj
        end
    end
    if btn.dispelBorder then
        if firstDispellable and firstDispellable.dispelTypeVerified then
            local dCol = DISPEL_COLORS[firstDispellable.dispelType] or DISPEL_COLORS["Magic"]
            btn.dispelBorder:SetBackdropBorderColor(dCol.r, dCol.g, dCol.b, 1.0)
            btn.dispelBorder:Show()
            if btn.secretDispelLayers then
                for dl = 1, #btn.secretDispelLayers do btn.secretDispelLayers[dl]:Hide() end
            end
        elseif firstDispellable and firstDispellable.secretColorObj and btn.secretDispelLayers then
            btn.dispelBorder:Hide()
            ApplySecretBorderColor(btn.secretDispelLayers[1], firstDispellable.secretColorObj)
            for dl = 2, #btn.secretDispelLayers do
                ApplySecretBorderColor(btn.secretDispelLayers[dl], secretEntries[dl - 1])
            end
        elseif firstDispellable then
            local dCol = DISPEL_COLORS[firstDispellable.dispelType] or DISPEL_COLORS["Magic"]
            btn.dispelBorder:SetBackdropBorderColor(dCol.r, dCol.g, dCol.b, 1.0)
            btn.dispelBorder:Show()
            if btn.secretDispelLayers then
                for dl = 1, #btn.secretDispelLayers do btn.secretDispelLayers[dl]:Hide() end
            end
        else
            btn.dispelBorder:Hide()
            if btn.secretDispelLayers then
                for dl = 1, #btn.secretDispelLayers do
                    ApplySecretBorderColor(btn.secretDispelLayers[dl], secretEntries[dl])
                end
            end
        end
    end
    local maxDebuffSlots = #btn.debuffSlots
    for d = 1, maxDebuffSlots do
        local dBtn = btn.debuffSlots[d]
        if d <= #debuffs then
            local debuff = debuffs[d]
            dBtn.unit = unit
            dBtn.auraIndex = debuff.index
            dBtn.auraFilter = debuff.auraFilter
            dBtn.rawInstanceID = debuff.rawInstanceID
            SafeSetAuraTexture(dBtn.icon, debuff.rawIcon, debuff.icon)
            if not debuff.dispelTypeVerified and debuff.secretColorObj then
                dBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.85)
                ApplySecretBorderColor(dBtn.secretOverlay, debuff.secretColorObj)
            else
                local col = DISPEL_COLORS[debuff.dispelType] or DISPEL_COLORS["none"]
                dBtn:SetBackdropBorderColor(col.r, col.g, col.b, 1)
                if dBtn.secretOverlay then dBtn.secretOverlay:Hide() end
            end
            ApplyAuraSlotCooldown(dBtn.cd, debuff)
            local dCount = SafeNumber(debuff.count, 0)
            if dCount > 1 then
                dBtn.countFs:SetText(tostring(dCount))
                dBtn.countFs:Show()
            else
                dBtn.countFs:Hide()
            end
            dBtn:Show()
        else
            dBtn.unit = nil
            dBtn.auraIndex = nil
            dBtn.auraFilter = nil
            dBtn.rawInstanceID = nil
            if dBtn.secretOverlay then dBtn.secretOverlay:Hide() end
            if dBtn.cd then pcall(dBtn.cd.Clear, dBtn.cd); dBtn.cd:Hide() end
            dBtn:Hide()
        end
    end
end

local function UpdateGridMemberByUnit(unit)
    if not unit or not IsGridPartyEnabled() then return end
    if gridDriversMode == "raid" then
        local rIdx = tonumber(type(unit) == "string" and unit:match("^raid(%d+)$"))
        if rIdx and raidMembers[rIdx] then
            UpdateGridMember(raidMembers[rIdx])
            return
        end
        if unit == "player" and playerRaidBtn then
            UpdateGridMember(playerRaidBtn)
        end
        return
    end
    if unit == "player" then
        if gridMembers[1] then UpdateGridMember(gridMembers[1]) end
    elseif type(unit) == "string" then
        local pIdx = tonumber(unit:match("^party(%d+)$"))
        if pIdx and gridMembers[pIdx + 1] then
            UpdateGridMember(gridMembers[pIdx + 1])
        end
    end
end

local function LayoutAndUpdateRaidGrid(s, inCombat, isLocked)
    if not EnsureRaidGridMembers() then
        pendingCombatGridSync = true
        return
    end
    SyncGridVisibilityDrivers("raid", false)
    SyncBlizzardGroupVisibility(false, true)

    local grouped = {}
    for g = 1, 8 do grouped[g] = {} end
    local activeSet = {}
    playerRaidBtn = nil

    for r = 1, 40 do
        local rUnit = RAID_UNITS[r]
        if SafeUnitExists(rUnit) then
            activeSet[r] = true
            if SafeUnitIsUnit(rUnit, "player") then
                playerRaidBtn = raidMembers[r]
            end
            local sub = nil
            if GetRaidRosterInfo then
                local _, _, sg = SafeCall(GetRaidRosterInfo, r)
                if type(sg) == "number" and sg >= 1 and sg <= 8 then
                    sub = sg
                end
            end
            if not sub then
                sub = math.floor((r - 1) / 5) + 1
            end
            grouped[sub][#grouped[sub] + 1] = r
        end
    end

    local col = 0
    local maxRows = 1
    local usedCols = 0

    for g = 1, 8 do
        local list = grouped[g]
        if #list > 0 then
            local row = 0
            for _, rIdx in ipairs(list) do
                if row >= 5 then
                    col = col + 1
                    row = 0
                end
                local rBtn = raidMembers[rIdx]
                if not inCombat and rBtn then
                    rBtn:ClearAllPoints()
                    rBtn:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", col * RAID_COL_STEP, -(row * RAID_ROW_STEP))
                end
                row = row + 1
                if row > maxRows then maxRows = row end
                usedCols = math.max(usedCols, col + 1)
                if rBtn then
                    UpdateGridMember(rBtn)
                end
            end
            col = col + 1
        end
    end

    if usedCols == 0 then
        usedCols = 1
    end

    -- Assign distinct overflow positions to inactive raid buttons out of combat so
    -- late joiners revealed by RegisterUnitWatch during combat never stack at (0, 0).
    if not inCombat then
        local ovCol = usedCols
        local ovRow = 0
        for r = 1, 40 do
            if not activeSet[r] and raidMembers[r] then
                if ovRow >= 5 then
                    ovCol = ovCol + 1
                    ovRow = 0
                end
                raidMembers[r]:ClearAllPoints()
                raidMembers[r]:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", ovCol * RAID_COL_STEP, -(ovRow * RAID_ROW_STEP))
                ovRow = ovRow + 1
            end
        end
        gridContainer:SetSize(math.max(RAID_CELL_W, usedCols * RAID_COL_STEP - 3), math.max(RAID_CELL_H, maxRows * RAID_ROW_STEP - 3))
        if not isLocked and gridMover:IsShown() then
            SyncGridMoverToContainer()
        end
    else
        pendingCombatGridSync = true
    end
end

local function UpdatePartyGrid()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local inRaidOrBG = IsInRaidOrBattleground()
    local s = GetSettings()
    local now = (GetTime and SafeCall(GetTime)) or 0
    local isLocked = (s.gridPartyLocked ~= false)
    local unlocked = (not isLocked)
    local inPosPreview = unlocked or (gridPreviewUntil > now)
    local gridFeatureEnabled = IsClassFeaturesEnabled() and (s.useGridPartyFrames ~= false or s.useGridRaidFrames == true)

    if not IsGridPartyEnabled() and not (gridFeatureEnabled and inPosPreview and not inCombat) then
        SyncGridVisibilityDrivers("none", false)
        SyncBlizzardGroupVisibility(false, false)
        if gridContainer:IsShown() then
            if not inCombat then gridContainer:Hide() else pendingCombatGridSync = true end
        end
        if not inCombat and gridMover and gridMover:IsShown() then
            gridMover:Hide()
        end
        return
    end

    local inGrp = (IsInGroup and SafeBoolean(SafeCall(IsInGroup), false))
        or (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0) > 0)
        or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0) > 0)

    local showSolo = s.gridPartyShowSolo == true
    if not gridContainer.posLoaded and not inCombat then
        ApplyGridContainerPosition()
    end

    if not inGrp and (inRaidOrBG or not showSolo) and not inPosPreview then
        SyncGridVisibilityDrivers("none", false)
        SyncBlizzardGroupVisibility(false, false)
        if gridContainer:IsShown() then
            if not inCombat then gridContainer:Hide() else pendingCombatGridSync = true end
        end
        if not inCombat and gridMover and gridMover:IsShown() then
            gridMover:Hide()
        end
        return
    end

    if not inCombat then
        gridContainer:Show()
        local scale = s.gridPartyScale or 1.0
        if math.abs((gridContainer:GetScale() or 1.0) - scale) > 0.005 then
            ApplyGridContainerPosition()
        end
    elseif not gridContainer:IsShown() then
        pendingCombatGridSync = true
    end

    local useRaidGrid = inRaidOrBG and IsInRaidGroupNow() and IsGridPartyEnabled()
    if useRaidGrid then
        LayoutAndUpdateRaidGrid(s, inCombat, isLocked)
        if not inCombat then
            if isLocked then
                gridMover:Hide()
            else
                SyncGridMoverToContainer()
                gridMover:Show()
            end
        end
        return
    end

    local effectiveSolo = showSolo or inPosPreview
    SyncGridVisibilityDrivers("party", effectiveSolo)
    local wantHideParty = IsGridPartyEnabled() and (not inRaidOrBG) and (s.hideBlizzardPartyFrames ~= false)
    local wantReplaceRaid = IsGridPartyEnabled() and inRaidOrBG and (s.useGridRaidFrames == true)
    SyncBlizzardGroupVisibility(wantHideParty, wantReplaceRaid)

    local activeCount = 0
    for i = 1, 5 do
        local btn = gridMembers[i]
        local unit = btn.unit
        local exists = SafeUnitExists(unit)
        if ((not inGrp) or (inRaidOrBG and not IsGridPartyEnabled())) and effectiveSolo and i > 1 then
            exists = false
        end
        if exists then
            UpdateGridMember(btn)
            activeCount = activeCount + 1
        elseif not gridDriversActive then
            if not inCombat then
                btn:Hide()
            else
                pendingCombatGridSync = true
            end
        end
    end

    if not inCombat then
        local h = math.max(44, activeCount * 47)
        if inPosPreview and activeCount <= 1 and unlocked then
            h = math.max(h, 140)
        end
        gridContainer:SetSize(114, h)
        if isLocked then
            gridMover:Hide()
        else
            SyncGridMoverToContainer()
            gridMover:Show()
        end
    else
        pendingCombatGridSync = true
    end

    if not wantHideParty and not inRaidOrBG then
        UpdateVisibleBlizzardPartyFrames()
    end
end

local function UpdateAllPartyMembers()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local s = GetSettings()
    local now = (GetTime and SafeCall(GetTime)) or 0
    local inPosPreview = (s.gridPartyLocked == false) or (gridPreviewUntil > now)
    local gridFeatureEnabled = IsClassFeaturesEnabled() and (s.useGridPartyFrames ~= false or s.useGridRaidFrames == true)
    if IsGridPartyEnabled() or (gridFeatureEnabled and inPosPreview and not inCombat) then
        UpdatePartyGrid()
    else
        SyncGridVisibilityDrivers("none", false)
        SyncBlizzardGroupVisibility(false, false)
        if gridContainer and gridContainer:IsShown() then
            if not inCombat then
                gridContainer:Hide()
                if gridMover then gridMover:Hide() end
            else
                pendingCombatGridSync = true
            end
        elseif not inCombat and gridMover and gridMover:IsShown() then
            gridMover:Hide()
        end
        UpdateVisibleBlizzardPartyFrames()
    end
end

refreshPartyAfterInspect = UpdateAllPartyMembers

-------------------------------------------------------------------------------
-- 2. Target Frame (Target PG: healthbar verde Blizzard, badge classe + tooltip)
-------------------------------------------------------------------------------
local function UpdateTargetFrame()
    if not TargetFrame or IsForbiddenObj(TargetFrame) then return end
    if not TargetFrame:IsShown() then
        if TargetFrame.nkClassBadge then TargetFrame.nkClassBadge:Hide() end
        return
    end

    local unit = TargetFrame.unit or "target"
    local healthbar = TargetFrameHealthBar or TargetFrame.healthbar

    -- Ensure TargetFrame healthbar is always Blizzard's default green (0, 1, 0)
    if healthbar and healthbar.SetStatusBarColor and UnitExists(unit) then
        healthbar:SetStatusBarColor(0.0, 1.0, 0.0)
    end

    if not IsClassFeaturesEnabled() then
        if TargetFrame.nkClassBadge then TargetFrame.nkClassBadge:Hide() end
        return
    end

    local color, class = GetUnitClassColor(unit)
    if color and class then
        local badge = TargetFrame.nkClassBadge
        if not badge then
            badge = CreateFrame("Button", nil, TargetFrame)
            badge:SetSize(22, 22)
            badge:SetFrameLevel(TargetFrame:GetFrameLevel() + 25)
            badge:SetPoint("TOPRIGHT", TargetFrame, "TOPRIGHT", -22, -10)

            local icon = badge:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(badge)
            badge.icon = icon

            local border = badge:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
            border:SetSize(38, 38)
            border:SetPoint("CENTER", badge, "CENTER", 6, -5)
            badge.border = border

            badge:SetScript("OnEnter", function(self)
                if not IsClassFeaturesEnabled() then return end
                if UnitExists("target") and UnitIsPlayer("target") then
                    ShowPortraitTooltip(self, "target")
                end
            end)
            badge:SetScript("OnLeave", function(self)
                if currentTooltipOwner == self then
                    currentTooltipOwner = nil
                    currentTooltipUnit = nil
                end
                GameTooltip:Hide()
            end)

            TargetFrame.nkClassBadge = badge
        end
        ApplyClassTextureToIcon(badge.icon, class)
        badge:Show()
    else
        if TargetFrame.nkClassBadge then
            TargetFrame.nkClassBadge:Hide()
        end
    end
end

-------------------------------------------------------------------------------
-- 3. Nameplates (Barra + Nome con colore di classe + Badge Circolare su ogni PG)
-------------------------------------------------------------------------------
local activePlayerPlates = {}

local function UpdateNameplateUnit(unit)
    if not unit or not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or IsForbiddenObj(plate) then return end

    local host = (plate.UnitFrame and not IsForbiddenObj(plate.UnitFrame) and plate.UnitFrame) or plate
    if IsForbiddenObj(host) then return end

    if not IsClassFeaturesEnabled() or not SafeUnitIsPlayer(unit) then
        if host.nkClassBadge then host.nkClassBadge:Hide() end
        activePlayerPlates[plate] = nil
        return
    end

    local color, class = GetUnitClassColor(unit)
    if color and class then
        activePlayerPlates[plate] = unit

        local healthBar = host.healthBar or host.HealthBar
        if healthBar and healthBar.SetStatusBarColor then
            healthBar:SetStatusBarColor(color.r, color.g, color.b)
        end

        local nameFs = host.name or host.Name
        if nameFs and nameFs.SetTextColor then
            nameFs:SetTextColor(color.r, color.g, color.b)
        end

        local badge = host.nkClassBadge
        if not badge then
            badge = CreateFrame("Frame", nil, host)
            badge:SetSize(22, 22)
            badge:EnableMouse(false)

            local icon = badge:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(badge)
            badge.icon = icon

            local border = badge:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
            border:SetSize(36, 36)
            border:SetPoint("CENTER", badge, "CENTER", 5.5, -4.5)
            badge.border = border

            host.nkClassBadge = badge
        end

        local baseLevel = (healthBar and healthBar.GetFrameLevel and healthBar:GetFrameLevel())
            or (host.GetFrameLevel and host:GetFrameLevel()) or 1
        badge:SetFrameLevel(baseLevel + 25)

        badge:ClearAllPoints()
        local nameShown = nameFs and nameFs.IsShown and nameFs:IsShown()
        local barShown = healthBar and healthBar.IsShown and healthBar:IsShown()
        local anchor = host
        if nameShown and barShown then
            local okT, nTop = pcall(nameFs.GetTop, nameFs)
            local okB, bTop = pcall(healthBar.GetTop, healthBar)
            if okT and okB and type(nTop) == "number" and type(bTop) == "number" then
                anchor = (nTop >= bTop) and nameFs or healthBar
            else
                anchor = nameFs
            end
        elseif nameShown then
            anchor = nameFs
        elseif barShown then
            anchor = healthBar
        end
        badge:SetPoint("BOTTOM", anchor, "TOP", 0, 4)

        ApplyClassTextureToIcon(badge.icon, class)
        badge:Show()
    else
        if host.nkClassBadge then host.nkClassBadge:Hide() end
        activePlayerPlates[plate] = nil
    end
end

local function RemoveNameplateUnit(unit)
    if not unit or not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if plate and not IsForbiddenObj(plate) then
        local host = (plate.UnitFrame and not IsForbiddenObj(plate.UnitFrame) and plate.UnitFrame) or plate
        if host and host.nkClassBadge then
            host.nkClassBadge:Hide()
        end
        activePlayerPlates[plate] = nil
    end
end

-------------------------------------------------------------------------------
-- Hooks & Event Wiring
-------------------------------------------------------------------------------
local function EnhanceUnitTooltip(tooltip, unitOverride)
    if not tooltip or not IsClassFeaturesEnabled() then return end
    local _, unit = tooltip:GetUnit()
    unit = unit or unitOverride
    if not SafeUnitExists(unit) then return end

    if not SafeUnitIsPlayer(unit) then
        -- For NPC / creature units, show tracked reagent drops in tooltip if any
        local uName = SafeUnitName(unit)
        if uName and FP.GetUnitTrackedReagent then
            local rInfo = FP:GetUnitTrackedReagent(unit, string.lower(uName))
            if rInfo then
                local n = tooltip:NumLines() or 0
                local tName = tooltip:GetName()
                local alreadyHas = false
                if tName then
                    for i = 1, n do
                        local line = _G[tName .. "TextLeft" .. i]
                        local txt = line and line.GetText and line:GetText()
                        if IsSafeStr(txt) and txt:find("Reagente", 1, true) then
                            alreadyHas = true
                            break
                        end
                    end
                end
                if not alreadyHas then
                    local countStr = ""
                    if rInfo.targetCount and rInfo.targetCount > 0 then
                        countStr = string.format(" (%d/%d)", rInfo.curCount or 0, rInfo.targetCount)
                    elseif rInfo.curCount and rInfo.curCount > 0 then
                        countStr = string.format(" (%d)", rInfo.curCount)
                    end
                    tooltip:AddLine(string.format("|cff40e0d0Reagente tracciato:|r |cffffffff%s|r|cffffd100%s|r", rInfo.name or "Reagente", countStr), 1, 1, 1)
                    tooltip:Show()
                end
            end
        end
        return
    end

    local n = tooltip:NumLines() or 0
    local name = tooltip:GetName()
    if name then
        for i = 1, n do
            local line = _G[name .. "TextLeft" .. i]
            if line then
                local text = line:GetText()
                if IsSafeStr(text) and (text:find("Spec:", 1, true) or text:find("Specializzazione:", 1, true)) then
                    return
                end
            end
        end
    end

    local specName, pts = GetUnitSpecInfo(unit)
    if specName then
        local specLine = (pts and pts ~= "") and string.format("|cffffd100Spec:|r |cff00ff96%s|r |cff888888(%s)|r", specName, pts)
            or string.format("|cffffd100Spec:|r |cff00ff96%s|r", specName)
        tooltip:AddLine(specLine, 1, 1, 1)
        tooltip:Show()
    else
        if not SafeUnitIsUnit(unit, "player") then
            RequestInspectUnit(unit)
        end
    end
end

local function HookBlizzardUnitFrames()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
            pcall(EnhanceUnitTooltip, tooltip)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetUnit", function(self)
            pcall(EnhanceUnitTooltip, self)
        end)
    end

    -- Normal portraits preserved (no class icon override)
    if PartyMemberFrame_UpdateMember then
        hooksecurefunc("PartyMemberFrame_UpdateMember", function(frame)
            UpdatePartyMember(frame)
        end)
    end
    if PartyMemberFrame_UpdateMemberHealth then
        hooksecurefunc("PartyMemberFrame_UpdateMemberHealth", function(frame)
            UpdatePartyMember(frame)
        end)
    end
    if PartyMemberFrame_UpdateArt then
        hooksecurefunc("PartyMemberFrame_UpdateArt", function(frame)
            UpdatePartyMember(frame)
        end)
    end
    if PartyMemberFrame_UpdateOnlineStatus then
        hooksecurefunc("PartyMemberFrame_UpdateOnlineStatus", function(frame)
            UpdatePartyMember(frame)
        end)
    end
    if PartyMemberFrameMixin then
        if type(PartyMemberFrameMixin.UpdateMember) == "function" then
            hooksecurefunc(PartyMemberFrameMixin, "UpdateMember", function(frame) UpdatePartyMember(frame) end)
        end
        if type(PartyMemberFrameMixin.UpdateHealth) == "function" then
            hooksecurefunc(PartyMemberFrameMixin, "UpdateHealth", function(frame) UpdatePartyMember(frame) end)
        end
        if type(PartyMemberFrameMixin.UpdateArt) == "function" then
            hooksecurefunc(PartyMemberFrameMixin, "UpdateArt", function(frame) UpdatePartyMember(frame) end)
        end
    end
    if PartyMemberBuffTooltip and not PartyMemberBuffTooltip.nkHooked then
        PartyMemberBuffTooltip.nkHooked = true
        PartyMemberBuffTooltip:HookScript("OnShow", function(self)
            if IsClassFeaturesEnabled() then
                self:Hide()
            end
        end)
    end
    HookBlizzardGroupContainers()
    local em = _G["EditModeManagerFrame"]
    if em and not IsForbiddenObj(em) and em.HookScript and not em.nkPartySyncHooked then
        em.nkPartySyncHooked = true
        em:HookScript("OnHide", function()
            if C_Timer and C_Timer.After then
                C_Timer.After(0, UpdateAllPartyMembers)
            else
                UpdateAllPartyMembers()
            end
        end)
    end
    for i = 1, 4 do
        local f = _G["PartyMemberFrame" .. i]
        if f then
            if f.HookScript and not f.nkShowHooked then
                f.nkShowHooked = true
                f:HookScript("OnShow", function(self)
                    local wantHideParty, wantReplaceRaid = ComputeBlizzHideFlags()
                    if ShouldHideBlizzContainer(self:GetName(), wantHideParty, wantReplaceRaid) then
                        return
                    end
                    UpdatePartyMember(self)
                end)
            end
            if f.HookScript and not f.nkEventHooked then
                f.nkEventHooked = true
                f:HookScript("OnEvent", function(self, event, ...)
                    UpdatePartyMember(self)
                end)
            end
            if type(f.UpdateMember) == "function" and not f.nkUpdateMemberHooked then
                f.nkUpdateMemberHooked = true
                hooksecurefunc(f, "UpdateMember", function(self) UpdatePartyMember(self) end)
            end
            if type(f.UpdateHealth) == "function" and not f.nkUpdateHealthHooked then
                f.nkUpdateHealthHooked = true
                hooksecurefunc(f, "UpdateHealth", function(self) UpdatePartyMember(self) end)
            end
        end
    end
    if PartyMemberFrame_OnEnter then
        hooksecurefunc("PartyMemberFrame_OnEnter", function(self)
            if not IsClassFeaturesEnabled() then return end
            local u = self.unit or (self.GetID and ("party" .. self:GetID()))
            if u and UnitExists(u) and UnitIsPlayer(u) then
                EnhanceUnitTooltip(GameTooltip, u)
            end
        end)
    end
    if PartyMemberFrame_UpdateDebuffs then
        hooksecurefunc("PartyMemberFrame_UpdateDebuffs", function(frame)
            if not IsClassFeaturesEnabled() or not frame then return end
            -- Hide Blizzard's duplicate hover debuffs to keep the permanent row clean
            local frameName = frame.GetName and frame:GetName()
            if frameName then
                for d = 1, 4 do
                    local bDebuff = _G[frameName .. "Debuff" .. d]
                    if bDebuff then bDebuff:Hide() end
                end
            end
            UpdatePartyAuras(frame)
        end)
    end
    if UnitFrameHealthBar_Update then
        hooksecurefunc("UnitFrameHealthBar_Update", function(bar, unit)
            local actualUnit = unit or (bar and bar.unit) or (bar and bar.GetParent and bar:GetParent() and bar:GetParent().unit)
            if not IsClassFeaturesEnabled() or not actualUnit or not UnitExists(actualUnit) then return end
            if actualUnit == "target" then
                UpdateTargetFrame()
            elseif type(actualUnit) == "string" and actualUnit:match("^party%d+$") then
                local num = actualUnit:match("^party(%d+)$")
                local f = _G["PartyMemberFrame" .. num]
                if f then UpdatePartyMember(f) end
            end
        end)
    end
    if HealthBar_OnValueChanged then
        hooksecurefunc("HealthBar_OnValueChanged", function(bar, value)
            local actualUnit = (bar and bar.unit) or (bar and bar.GetParent and bar:GetParent() and bar:GetParent().unit)
            if not IsClassFeaturesEnabled() or not actualUnit or not UnitExists(actualUnit) then return end
            if actualUnit == "target" then
                UpdateTargetFrame()
            elseif type(actualUnit) == "string" and actualUnit:match("^party%d+$") then
                local num = actualUnit:match("^party(%d+)$")
                local f = _G["PartyMemberFrame" .. num]
                if f then UpdatePartyMember(f) end
            end
        end)
    end
    if TargetFrame_Update then
        hooksecurefunc("TargetFrame_Update", function()
            UpdateTargetFrame()
        end)
    end

    -- Note: CompactUnitFrame_Update* functions are intentionally NOT hooked.
    -- Hooking Blizzard's secure CompactUnitFrame execution stack taints internal raid frames,
    -- causing Blizzard's own CompactUnitFrame_UpdateAuras to fail with secret aura restrictions.
    -- Nameplates are updated independently via NAME_PLATE_UNIT_ADDED / UNIT_NAME_UPDATE without taint.
end

local function SafeRegisterEvent(frame, evt)
    pcall(frame.RegisterEvent, frame, evt)
end

local function IsGroupOrRaidUnit(u)
    return type(u) == "string" and (u == "player" or u:match("^party%d+$") or u:match("^raid%d+$")) ~= nil
end

local evFrame = CreateFrame("Frame")
SafeRegisterEvent(evFrame, "PLAYER_LOGIN")
SafeRegisterEvent(evFrame, "PLAYER_ENTERING_WORLD")
SafeRegisterEvent(evFrame, "GROUP_ROSTER_UPDATE")
SafeRegisterEvent(evFrame, "PARTY_MEMBERS_CHANGED")
SafeRegisterEvent(evFrame, "PARTY_LEADER_CHANGED")
SafeRegisterEvent(evFrame, "PLAYER_ROLES_ASSIGNED")
SafeRegisterEvent(evFrame, "ROLE_CHANGED_INFORM")
SafeRegisterEvent(evFrame, "PARTY_MEMBER_ENABLE")
SafeRegisterEvent(evFrame, "PARTY_MEMBER_DISABLE")
SafeRegisterEvent(evFrame, "RAID_ROSTER_UPDATE")
SafeRegisterEvent(evFrame, "UPDATE_BATTLEFIELD_STATUS")
SafeRegisterEvent(evFrame, "PVP_MATCH_STATE_CHANGED")
SafeRegisterEvent(evFrame, "UNIT_CONNECTION")
SafeRegisterEvent(evFrame, "UNIT_PORTRAIT_UPDATE")
SafeRegisterEvent(evFrame, "ZONE_CHANGED_NEW_AREA")
SafeRegisterEvent(evFrame, "PLAYER_TARGET_CHANGED")
SafeRegisterEvent(evFrame, "NAME_PLATE_UNIT_ADDED")
SafeRegisterEvent(evFrame, "NAME_PLATE_UNIT_REMOVED")
SafeRegisterEvent(evFrame, "UNIT_NAME_UPDATE")
SafeRegisterEvent(evFrame, "UNIT_HEALTH")
SafeRegisterEvent(evFrame, "UNIT_MAXHEALTH")
SafeRegisterEvent(evFrame, "UNIT_AURA")
SafeRegisterEvent(evFrame, "UNIT_POWER_UPDATE")
SafeRegisterEvent(evFrame, "UNIT_MANA")
SafeRegisterEvent(evFrame, "UNIT_ENERGY")
SafeRegisterEvent(evFrame, "UNIT_RAGE")
SafeRegisterEvent(evFrame, "UNIT_THREAT_SITUATION_UPDATE")
SafeRegisterEvent(evFrame, "INSPECT_READY")
SafeRegisterEvent(evFrame, "PLAYER_TALENT_UPDATE")
SafeRegisterEvent(evFrame, "CHARACTER_POINTS_CHANGED")
SafeRegisterEvent(evFrame, "SPELLS_CHANGED")
SafeRegisterEvent(evFrame, "PLAYER_REGEN_DISABLED")
SafeRegisterEvent(evFrame, "PLAYER_REGEN_ENABLED")
SafeRegisterEvent(evFrame, "UNIT_SPELLCAST_SENT")
SafeRegisterEvent(evFrame, "UNIT_SPELLCAST_SUCCEEDED")
SafeRegisterEvent(evFrame, "CVAR_UPDATE")

evFrame:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4, ...)
    local okEv, errEv = pcall(function()
        if event == "PLAYER_LOGIN" then
            HookBlizzardUnitFrames()
            ApplyGridContainerPosition()
            RefreshAllGridDispelBindings()
            UpdateAllPartyMembers()
            UpdateTargetFrame()
        elseif event == "PLAYER_REGEN_DISABLED" then
            if gridMover then
                gridMover:SetScript("OnUpdate", nil)
                gridMover.nkDragging = false
                gridMover:Hide()
            end
            if FP.OnPartyDebugCombatStart then FP:OnPartyDebugCombatStart() end
        elseif event == "PLAYER_REGEN_ENABLED" then
            pendingCastTargets = {}
            RefreshAllGridDispelBindings()
            if FP.RefreshPartyGridLock then FP:RefreshPartyGridLock() end
            if pendingCombatGridSync then
                pendingCombatGridSync = false
                UpdateAllPartyMembers()
            end
            if FP.OnPartyDebugCombatEnd then FP:OnPartyDebugCombatEnd() end
        elseif event == "SPELLS_CHANGED" then
            RefreshAllGridDispelBindings()
        elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED"
            or event == "PARTY_LEADER_CHANGED" or event == "PLAYER_ROLES_ASSIGNED" or event == "ROLE_CHANGED_INFORM"
            or event == "PARTY_MEMBER_ENABLE" or event == "PARTY_MEMBER_DISABLE"
            or event == "RAID_ROSTER_UPDATE" or event == "UPDATE_BATTLEFIELD_STATUS" or event == "PVP_MATCH_STATE_CHANGED"
            or event == "UNIT_CONNECTION" or event == "ZONE_CHANGED_NEW_AREA" then
            if event == "PLAYER_ENTERING_WORLD" then
                lastGuidByUnit = {}
                lastNameByUnit = {}
                lastGuidByName = {}
                cachedAuraRoles = {}
                lastAuraRoleScanByGuid = {}
                lastInspectAttemptByGuid = {}
                combatBuffCacheByKey = {}
                combatCastBuffsByKey = {}
                combatDebuffCacheByKey = {}
                pendingCastTargets = {}
                playerPreCombatBuffFrameCount = nil
                for _, u in ipairs(GRID_UNITS) do
                    ClearUnitSlotMetadata(u)
                end
                for _, u in ipairs(RAID_UNITS) do
                    ClearUnitSlotMetadata(u)
                end
            elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
                lastInspectAttemptByGuid = {}
                SyncGuidCacheOnRosterUpdate()
            end
            UpdateAllPartyMembers()
            UpdateTargetFrame()
        elseif event == "CVAR_UPDATE" and arg1 == "useCompactPartyFrames" then
            UpdateAllPartyMembers()
        elseif event == "UNIT_PORTRAIT_UPDATE" then
            if arg1 and arg1:match("^party%d+$") then
                local num = arg1:match("^party(%d+)$")
                local f = _G["PartyMemberFrame" .. num]
                if f then UpdatePartyMember(f) end
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            UpdateTargetFrame()
            if IsGridPartyEnabled() then
                UpdatePartyGrid()
            end
            if UnitExists("target") and UnitIsPlayer("target") then
                UpdateNameplateUnit("target")
            end
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            UpdateNameplateUnit(arg1)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            RemoveNameplateUnit(arg1)
        elseif event == "UNIT_NAME_UPDATE" then
            if arg1 and arg1:match("^nameplate%d+$") then
                UpdateNameplateUnit(arg1)
            elseif IsGroupOrRaidUnit(arg1) then
                if IsGridPartyEnabled() then
                    UpdateGridMemberByUnit(arg1)
                elseif type(arg1) == "string" and arg1:match("^party%d+$") then
                    local num = arg1:match("^party(%d+)$")
                    local f = _G["PartyMemberFrame" .. num]
                    if f then UpdatePartyMember(f) end
                end
            end
        elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
            if arg1 == "target" then
                UpdateTargetFrame()
            elseif IsGroupOrRaidUnit(arg1) then
                if IsGridPartyEnabled() then
                    UpdateGridMemberByUnit(arg1)
                elseif type(arg1) == "string" and arg1:match("^party%d+$") then
                    local num = arg1:match("^party(%d+)$")
                    local f = num and _G["PartyMemberFrame" .. num]
                    if f then UpdatePartyMember(f) end
                end
            elseif arg1 and arg1:match("^nameplate%d+$") then
                UpdateNameplateUnit(arg1)
            end
        elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MANA" or event == "UNIT_ENERGY" or event == "UNIT_RAGE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
            if IsGridPartyEnabled() and IsGroupOrRaidUnit(arg1) then
                UpdateGridMemberByUnit(arg1)
            end
        elseif event == "UNIT_AURA" then
            if arg1 then
                if FP.RecordCombatUnitAuraEvent and InCombatLockdown and InCombatLockdown() then
                    pcall(FP.RecordCombatUnitAuraEvent, FP, arg1, arg2)
                end
                if IsGridPartyEnabled() and IsGroupOrRaidUnit(arg1) then
                    UpdateGridMemberByUnit(arg1)
                elseif type(arg1) == "string" and arg1:match("^party%d+$") then
                    local num = arg1:match("^party(%d+)$")
                    local f = _G["PartyMemberFrame" .. num]
                    if f then pcall(UpdatePartyAuras, f) end
                end
            end
        elseif event == "INSPECT_READY" then
            HandleInspectReady(arg1)
        elseif event == "UNIT_SPELLCAST_SENT" then
            pcall(HandleCombatSpellCastSent, arg1, arg2, arg3, arg4)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if FP.RecordCombatSpellCastEvent and InCombatLockdown and InCombatLockdown() then
                pcall(FP.RecordCombatSpellCastEvent, FP, arg1, arg2, arg3)
            end
            pcall(HandleCombatSpellCastSucceeded, arg1, arg2, arg3)
            if IsGridPartyEnabled() and IsGroupOrRaidUnit(arg1) then
                UpdateGridMemberByUnit(arg1)
            end
        elseif event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED" then
            RefreshAllGridDispelBindings()
            UpdateAllPartyMembers()
            if currentTooltipOwner and currentTooltipUnit and UnitIsUnit(currentTooltipUnit, "player") then
                ShowPortraitTooltip(currentTooltipOwner, currentTooltipUnit)
            end
        end
    end)
    if not okEv and FP.RecordCombatDebugError then
        FP:RecordCombatDebugError("evFrame:" .. tostring(event), errEv)
    end
end)

-- Lightweight polling ticker while in party (refreshes party frames every 0.25s so class info, colors, portraits, range, and auras are NEVER delayed or lost, including during combat)
local partyElapsed = 0
evFrame:SetScript("OnUpdate", function(self, elapsed)
    if FP.TickPartyCombatDebug then
        FP:TickPartyCombatDebug(elapsed or 0)
    end
    partyElapsed = partyElapsed + (elapsed or 0)
    local pollInterval = (gridDriversMode == "raid") and 0.50 or 0.25
    if partyElapsed >= pollInterval then
        partyElapsed = 0
        if IsClassFeaturesEnabled() then
            local inGroup = (IsInGroup and SafeBoolean(SafeCall(IsInGroup), false))
                or (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0) > 0)
                or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0) > 0)
            local showSolo = GetSettings().gridPartyShowSolo == true
            if inGroup or showSolo or (gridContainer and gridContainer:IsShown()) or blizzRaidFramesHiddenByNK then
                if IsGridPartyEnabled() or (not IsInRaidOrBattleground()) or (gridContainer and gridContainer:IsShown()) or blizzRaidFramesHiddenByNK then
                    local okUp, errUp = pcall(UpdateAllPartyMembers)
                    if not okUp and FP.RecordCombatDebugError then
                        FP:RecordCombatDebugError("UpdateAllPartyMembers", errUp)
                    end
                end
            end
        end
    end
end)

-- Immediate initialization if already in-game (e.g. after /reload)
if IsLoggedIn and IsLoggedIn() then
    HookBlizzardUnitFrames()
    ApplyGridContainerPosition()
    UpdateAllPartyMembers()
    UpdateTargetFrame()
end

function FP:RefreshClassFrames()
    UpdateAllPartyMembers()
    UpdateTargetFrame()
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local plates = C_NamePlate.GetNamePlates()
        if type(plates) == "table" then
            for _, plate in ipairs(plates) do
                if plate and plate.UnitFrame and plate.UnitFrame.unit then
                    UpdateNameplateUnit(plate.UnitFrame.unit)
                end
            end
        end
    end
end

function FP:RefreshPartyGridLock()
    if InCombatLockdown and InCombatLockdown() then
        pendingCombatGridSync = true
        return
    end
    UpdateAllPartyMembers()
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function FP:SetPartyGridLocked(locked)
    local s = GetSettings()
    s.gridPartyLocked = (locked == true)
    if s.gridPartyLocked then
        gridPreviewUntil = 0
    end
    self:RefreshPartyGridLock()
end

function FP:SetPartyGridScale(scale)
    if gridContainer and scale then
        if InCombatLockdown and InCombatLockdown() then
            pendingCombatGridSync = true
            return
        end
        local s = GetSettings()
        if type(s.gridPartyPos) == "table" and s.gridPartyPos.point and not s.gridPartyPos.unscaled then
            local oldL, oldT = gridContainer:GetLeft(), gridContainer:GetTop()
            local oldS = gridContainer:GetScale() or 1.0
            if oldL and oldT then
                s.gridPartyPos = {
                    point = "TOPLEFT",
                    relPoint = "BOTTOMLEFT",
                    x = oldL * oldS,
                    y = oldT * oldS,
                    unscaled = true,
                }
                s.gridPartyPosPreset = "CUSTOM"
            end
        end
        gridPreviewUntil = ((GetTime and SafeCall(GetTime)) or 0) + 3.0
        ApplyGridContainerPosition()
        UpdateAllPartyMembers()
    end
end

function FP:SetPartyGridPosPreset(presetKey)
    local s = GetSettings()
    local chosen = FindGridPosPreset(presetKey)
    s.gridPartyPosPreset = chosen.key
    if chosen.key == "CUSTOM" then
        s.gridPartyLocked = false
    else
        s.gridPartyPos = nil
    end
    gridContainer.posLoaded = false
    gridPreviewUntil = ((GetTime and SafeCall(GetTime)) or 0) + 4.0
    if not (InCombatLockdown and InCombatLockdown()) then
        ApplyGridContainerPosition()
        SyncGridPercentFromContainer()
        UpdateAllPartyMembers()
    else
        pendingCombatGridSync = true
    end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function FP:SetPartyGridXY(xPct, yPct)
    local s = GetSettings()
    local curX = tonumber(xPct) or tonumber(s.gridPartyPosX) or 2
    local curY = tonumber(yPct) or tonumber(s.gridPartyPosY) or 55
    curX = math.max(0, math.min(92, math.floor(curX + 0.5)))
    curY = math.max(8, math.min(95, math.floor(curY + 0.5)))
    local uiW = (UIParent and UIParent:GetWidth()) or 1920
    local uiH = (UIParent and UIParent:GetHeight()) or 1080
    s.gridPartyPosPreset = "CUSTOM"
    s.gridPartyPosX = curX
    s.gridPartyPosY = curY
    s.gridPartyPos = {
        point = "TOPLEFT",
        relPoint = "BOTTOMLEFT",
        x = (curX / 100) * uiW,
        y = (curY / 100) * uiH,
        unscaled = true,
    }
    gridContainer.posLoaded = false
    gridPreviewUntil = ((GetTime and SafeCall(GetTime)) or 0) + 4.0
    if not (InCombatLockdown and InCombatLockdown()) then
        ApplyGridContainerPosition()
        UpdateAllPartyMembers()
    else
        pendingCombatGridSync = true
    end
end

function FP:ResetPartyGridPos()
    local s = GetSettings()
    s.gridPartyPosPreset = "LEFT"
    s.gridPartyPos = nil
    gridContainer.posLoaded = false
    gridPreviewUntil = ((GetTime and SafeCall(GetTime)) or 0) + 4.0
    if not (InCombatLockdown and InCombatLockdown()) then
        ApplyGridContainerPosition()
        SyncGridPercentFromContainer()
        UpdateAllPartyMembers()
    else
        pendingCombatGridSync = true
    end
    FP:Print((FP.L and FP.L["GRID_POS_RESET_MSG"]) or "Party/Raid Grid position reset.")
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

local debugSeenErrors = {}
local debugChatErrCount = 0
local combatDebugState = {
    autoEnabled = false,
    preSaved = false,
    preTimer = 0,
    inCombatArmed = false,
    phase = 0,
    timer = 0,
    autoCapturedOnce = false,
}

local function GetDebugDB()
    return NexKitDB or NexusKitDB
end

local function DebugRaw(val)
    if val == nil then return "nil" end
    if IsSecretVal(val) then
        return "SEC:" .. type(val)
    end
    local t = type(val)
    if t == "string" then
        if #val > 28 then
            return val:sub(1, 28) .. ".."
        end
        return val
    elseif t == "boolean" or t == "number" then
        return tostring(val)
    end
    return t
end

local function DebugTex(tex)
    if not tex or not tex.GetTexture then return "nil" end
    local ok, val = pcall(tex.GetTexture, tex)
    if not ok then return "ERR" end
    return DebugRaw(val)
end

local function ProbeAuraFilterCount(unit, auraFilter)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
        return "noAPI"
    end
    local cnt = 0
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, auraFilter)
        if not ok then
            return string.format("ERR(%d:%s)", i, tostring(aura):sub(1, 32))
        end
        if type(aura) ~= "table" then break end
        cnt = cnt + 1
    end
    return tostring(cnt)
end

local function ProbeFilteredOut(unit, rawInstId, auraFilter)
    if not (C_UnitAuras and C_UnitAuras.IsAuraFilteredOutByInstanceID) then
        return "noAPI"
    end
    if rawInstId == nil then return "nilId" end
    local ok, res = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, rawInstId, auraFilter)
    if not ok then return "ERR" end
    return DebugRaw(res)
end

local function ProbeLegacyCount(fn, unit)
    if not fn then return "noAPI" end
    local cnt = 0
    for i = 1, 40 do
        local ok, name = pcall(fn, unit, i)
        if not ok then return "ERR" end
        if not name then break end
        cnt = cnt + 1
    end
    return tostring(cnt)
end

function FP:RecordCombatDebugError(source, errMsg)
    local srcStr = tostring(source or "?")
    local errStr = tostring(errMsg or "unknown")
    local key = srcStr .. "|" .. errStr
    if debugSeenErrors[key] then return end
    debugSeenErrors[key] = true

    local inCbt = (InCombatLockdown and InCombatLockdown()) and true or false
    local ts = (date and date("%H:%M:%S")) or "00:00:00"
    local gt = string.format("%.1f", (GetTime and GetTime()) or 0)

    local db = GetDebugDB()
    if type(db) == "table" then
        db.combatDebugErrors = db.combatDebugErrors or {}
        local errs = db.combatDebugErrors
        errs[#errs + 1] = { ts = ts, gt = gt, combat = inCbt, src = srcStr, err = errStr }
        while #errs > 30 do
            table.remove(errs, 1)
        end
    end

    if combatDebugState.autoEnabled and debugChatErrCount < 8 and FP.Print then
        debugChatErrCount = debugChatErrCount + 1
        FP:Print(string.format("|cffff4444[NK-ERR]|r %s (combat=%s): %s", srcStr, tostring(inCbt), errStr))
    end
end

local function AppendUnitDebugLines(lines, unit, btn)
    local okE, rawEx = pcall(UnitExists, unit)
    local exists = okE and SafeBoolean(rawEx, false) == true
    local okC, rawConn = pcall(UnitIsConnected, unit)
    local okD, rawDead = pcall(UnitIsDeadOrGhost, unit)
    local okG, rawGuid = pcall(UnitGUID, unit)
    local okN, rawName = pcall(UnitName, unit)

    lines[#lines + 1] = string.format(
        "UNIT %s: ex=%s conn=%s dead=%s guid=%s name=%s lastG=%s lastN=%s",
        tostring(unit),
        tostring(exists),
        okC and DebugRaw(rawConn) or "ERR",
        okD and DebugRaw(rawDead) or "ERR",
        okG and DebugRaw(rawGuid) or "ERR",
        okN and DebugRaw(rawName) or "ERR",
        tostring(lastGuidByUnit[unit]),
        tostring(lastNameByUnit[unit])
    )
    if not exists then return end

    if btn then
        local bInfo = {}
        for b = 1, 3 do
            local sb = btn.buffSlots and btn.buffSlots[b]
            bInfo[#bInfo + 1] = string.format("b%d=%s/%s(%s)",
                b,
                sb and tostring(sb:IsShown() and true or false) or "-",
                sb and tostring(sb:IsVisible() and true or false) or "-",
                DebugTex(sb and sb.icon))
        end
        local dInfo = {}
        for d = 1, 2 do
            local sd = btn.debuffSlots and btn.debuffSlots[d]
            dInfo[#dInfo + 1] = string.format("d%d=%s/%s(%s)",
                d,
                sd and tostring(sd:IsShown() and true or false) or "-",
                sd and tostring(sd:IsVisible() and true or false) or "-",
                DebugTex(sd and sd.icon))
        end
        local secLayersShown = 0
        if btn.secretDispelLayers then
            for dl = 1, #btn.secretDispelLayers do
                if btn.secretDispelLayers[dl]:IsShown() then
                    secLayersShown = secLayersShown + 1
                end
            end
        end
        local okNmTxt, nmTxt = pcall(function() return btn.nameText and btn.nameText:GetText() end)
        local okHpTxt, hpTxt = pcall(function() return btn.hpText and btn.hpText:GetText() end)
        lines[#lines + 1] = string.format(
            "  UI: btn=%s/%s a=%.2f nm=%s hp=%s | %s | %s | dispB=%s secL=%d",
            tostring(btn:IsShown() and true or false),
            tostring(btn:IsVisible() and true or false),
            tonumber(btn:GetAlpha() or 0) or 0,
            okNmTxt and DebugRaw(nmTxt) or "ERR",
            okHpTxt and DebugRaw(hpTxt) or "ERR",
            table.concat(bInfo, " "),
            table.concat(dInfo, " "),
            tostring(btn.dispelBorder and btn.dispelBorder:IsShown() or false),
            secLayersShown
        )
    end

    -- Raw filter counts
    lines[#lines + 1] = string.format(
        "  FILT_BUFF: BIG=%s EXT=%s PLR_RAID=%s RAID_CBT=%s IMP=%s PLR=%s HELP=%s | UnitBuff=%s",
        ProbeAuraFilterCount(unit, "HELPFUL|BIG_DEFENSIVE"),
        ProbeAuraFilterCount(unit, "HELPFUL|EXTERNAL_DEFENSIVE"),
        ProbeAuraFilterCount(unit, "HELPFUL|PLAYER|RAID_IN_COMBAT"),
        ProbeAuraFilterCount(unit, "HELPFUL|RAID_IN_COMBAT"),
        ProbeAuraFilterCount(unit, "HELPFUL|IMPORTANT"),
        ProbeAuraFilterCount(unit, "HELPFUL|PLAYER"),
        ProbeAuraFilterCount(unit, "HELPFUL"),
        ProbeLegacyCount(UnitBuff, unit)
    )

    local slotsOk, slotCount = "noAPI", 0
    if C_UnitAuras and C_UnitAuras.GetAuraSlots then
        local okS, tok, s1 = pcall(C_UnitAuras.GetAuraSlots, unit, "HELPFUL")
        if okS then
            local allS = { C_UnitAuras.GetAuraSlots(unit, "HELPFUL") }
            slotsOk = string.format("tok=%s,n=%d", DebugRaw(tok), math.max(0, #allS - 1))
        else
            slotsOk = "ERR:" .. tostring(tok):sub(1, 24)
        end
    end

    local okGB, unitBuffs = pcall(GetPartyUnitBuffs, unit)
    if okGB and type(unitBuffs) == "table" then
        local bSum = {}
        for idx = 1, math.min(#unitBuffs, 3) do
            local e = unitBuffs[idx]
            bSum[#bSum + 1] = string.format("[%d:%s/%s/p=%s/%s/ic=%s/mine=%s/d=%s]",
                idx, tostring(e.auraFilter), tostring(e.dbmCat), tostring(e.priority),
                DebugRaw(e.readableName or e.name), DebugRaw(e.rawIcon), tostring(e.isVerifiedMine), tostring(e.duration))
        end
        lines[#lines + 1] = string.format("  GET_BUFFS(cnt=%d, slots=%s): %s",
            #unitBuffs, slotsOk, (#bSum > 0) and table.concat(bSum, " ") or "EMPTY")
    else
        lines[#lines + 1] = string.format("  GET_BUFFS ERROR (slots=%s): %s", slotsOk, tostring(unitBuffs))
    end

    -- Inspect first 6 raw HELPFUL auras directly
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local liveGuid = SafeUnitGUID(unit)
        local liveName = SafeUnitName(unit)
        local guidKey = liveGuid or lastGuidByUnit[unit] or (liveName and lastGuidByName[liveName]) or unit
        local unitMeta = guidKey and knownAuraMetaByUnit[guidKey]
        for i = 1, 6 do
            local okA, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not okA then
                lines[#lines + 1] = string.format("    RAW_HELP#%d: ERR(%s)", i, tostring(aura))
                break
            end
            if type(aura) ~= "table" then break end
            local f = SafeReadBuffAura(aura, unit)
            local instKey = IsAccessibleVal(f.rawInstanceID) and f.rawInstanceID or nil
            local cached = unitMeta and instKey and unitMeta[instKey]
            local cacheTag = cached and (cached.ignored and "ign" or ("p=" .. tostring(cached.prio))) or "none"
            local fBig = ProbeFilteredOut(unit, f.rawInstanceID, "HELPFUL|BIG_DEFENSIVE")
            local fImp = ProbeFilteredOut(unit, f.rawInstanceID, "HELPFUL|IMPORTANT")
            local fPlr = ProbeFilteredOut(unit, f.rawInstanceID, "HELPFUL|PLAYER")
            lines[#lines + 1] = string.format(
                "    RAW_HELP#%d: nm=%s ic=%s inst=%s sp=%s dur=%s src=%s plrV=%s filtOut[B=%s,I=%s,P=%s] cache=%s",
                i,
                DebugRaw(f.readableName),
                DebugRaw(f.rawIcon),
                DebugRaw(f.rawInstanceID),
                DebugRaw(f.spellId),
                tostring(f.duration),
                DebugRaw(f.source),
                tostring(f.playerVerified),
                fBig, fImp, fPlr, cacheTag
            )
        end
    end

    -- Debuffs & Dispel probes
    local okGD, unitDebs = pcall(GetPartyUnitDebuffs, unit)
    local debSummary = "EMPTY"
    if okGD and type(unitDebs) == "table" and #unitDebs > 0 then
        local dList = {}
        for idx = 1, math.min(#unitDebs, 3) do
            local d = unitDebs[idx]
            dList[#dList + 1] = string.format("[%s/dis=%s/ver=%s/can=%s/sc=%s]",
                DebugRaw(d.name), tostring(d.dispelType), tostring(d.dispelTypeVerified),
                tostring(d.canDispel), tostring(d.secretColorObj ~= nil))
        end
        debSummary = table.concat(dList, " ")
    elseif not okGD then
        debSummary = "ERR:" .. tostring(unitDebs)
    end
    lines[#lines + 1] = string.format(
        "  DEBUFFS: RAID_DISP=%s HARMFUL=%s UnitDebuff=%s | GET_DEB(cnt=%s): %s",
        ProbeAuraFilterCount(unit, "HARMFUL|RAID_PLAYER_DISPELLABLE"),
        ProbeAuraFilterCount(unit, "HARMFUL"),
        ProbeLegacyCount(UnitDebuff, unit),
        okGD and tostring(#unitDebs) or "ERR",
        debSummary
    )

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local dispels = GetPlayerDispelCapabilities()
        for i = 1, 4 do
            local okD, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
            if not okD or type(aura) ~= "table" then break end
            local f = SafeReadDebuffAura(unit, aura)
            local probeSt, probeSc, probeCol = "noFn", nil, nil
            if FP.ProbeAuraDispelColor then
                probeSt, probeSc, probeCol = FP:ProbeAuraDispelColor(unit, f.rawInstanceID, dispels)
            end
            local fDisp = ProbeFilteredOut(unit, f.rawInstanceID, "HARMFUL|RAID_PLAYER_DISPELLABLE")
            local knownMap = FP.nkKnownDebuffSchools
            local cachedSc = f.safeInstanceID and knownMap and knownMap[f.safeInstanceID]
            lines[#lines + 1] = string.format(
                "    RAW_HARM#%d: nm=%s ic=%s inst=%s dis=%s sec=%s probe=(%s,%s,col=%s) filtDispOut=%s cacheSc=%s",
                i, DebugRaw(f.safeName), DebugRaw(f.rawIcon), DebugRaw(f.rawInstanceID),
                DebugRaw(f.safeType), tostring(f.dispelIsSecret),
                tostring(probeSt), tostring(probeSc), tostring(probeCol ~= nil),
                fDisp, tostring(cachedSc)
            )
        end
    end
end

function FP:BuildPartyAuraDebugLines(tag)
    local lines = {}
    local inCbt = (InCombatLockdown and InCombatLockdown()) and true or false
    local ts = (date and date("%H:%M:%S")) or "00:00:00"
    local gt = string.format("%.1f", (GetTime and GetTime()) or 0)
    local bVer, bNum = (GetBuildInfo and GetBuildInfo()) or "?", "?"
    lines[#lines + 1] = string.format("=== NK_PARTY_LOG tag=%s time=%s gt=%s combat=%s build=%s(%s) ===",
        tostring(tag or "MANUAL"), ts, gt, tostring(inCbt), tostring(bVer), tostring(bNum))

    local secAuras = "noAPI"
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local okS, sVal = pcall(C_Secrets.ShouldAurasBeSecret)
        secAuras = okS and DebugRaw(sVal) or ("ERR:" .. tostring(sVal))
    end
    local s = GetSettings()
    local pmf1 = _G["PartyMemberFrame1"]
    lines[#lines + 1] = string.format(
        "FLAGS: enabled=%s grid=%s solo=%s secAuras=%s gridShown=%s/%s pmf1Shown=%s pendSync=%s drv=%s",
        tostring(IsClassFeaturesEnabled()),
        tostring(IsGridPartyEnabled()),
        tostring(s.gridPartyShowSolo == true),
        secAuras,
        tostring(gridContainer and gridContainer:IsShown() or false),
        tostring(gridContainer and gridContainer:IsVisible() or false),
        tostring(pmf1 and pmf1:IsShown() or false),
        tostring(pendingCombatGridSync),
        tostring(gridDriversActive)
    )

    local dispels = GetPlayerDispelCapabilities()
    local capKeys = {}
    for k, v in pairs(dispels or {}) do
        if v then capKeys[#capKeys + 1] = tostring(k) end
    end
    table.sort(capKeys)
    if FP.GetDispelAlertDebugInfo then
        local da = FP:GetDispelAlertDebugInfo()
        lines[#lines + 1] = string.format(
            "DISPEL_ALERT: caps=[%s] en=%s lock=%s shown=%s canAny=%s sch=[%s] scanOk=%s matches=%d top=%s probes={%s}",
            table.concat(capKeys, ","), tostring(da.enabled), tostring(da.locked), tostring(da.shown),
            tostring(da.canDispelAny), tostring(da.schools), tostring(da.scanOk),
            da.matchCount or 0, tostring(da.topDesc), tostring(da.unitProbes)
        )
        if da.scanErr then
            lines[#lines + 1] = "  DISPEL_ALERT_ERR: " .. tostring(da.scanErr)
        end
    else
        lines[#lines + 1] = "DISPEL_ALERT: caps=[" .. table.concat(capKeys, ",") .. "] helper=missing"
    end

    local db = GetDebugDB()
    local errs = type(db) == "table" and db.combatDebugErrors or nil
    lines[#lines + 1] = "ERRORS recorded=" .. tostring(errs and #errs or 0)
    if errs and #errs > 0 then
        for idx = math.max(1, #errs - 2), #errs do
            local er = errs[idx]
            lines[#lines + 1] = string.format("  ERR#%d [%s combat=%s] %s: %s",
                idx, tostring(er.ts), tostring(er.combat), tostring(er.src), tostring(er.err))
        end
    end

    for idx, u in ipairs(GRID_UNITS) do
        local btn = gridMembers[idx]
        if idx <= 2 or SafeUnitExists(u) then
            AppendUnitDebugLines(lines, u, btn)
        end
    end

    -- Probe all available Midnight / 1.60.1 aura APIs & Blizzard untainted UI frames
    local function ListTableKeys(tbl)
        if type(tbl) ~= "table" then return "none" end
        local keys = {}
        for k in pairs(tbl) do
            keys[#keys + 1] = tostring(k)
        end
        table.sort(keys)
        return table.concat(keys, ",")
    end
    lines[#lines + 1] = "API_KEYS C_UnitAuras=[" .. ListTableKeys(C_UnitAuras) .. "]"
    lines[#lines + 1] = "API_KEYS C_Secrets=[" .. ListTableKeys(C_Secrets) .. "] C_CooldownViewer=[" .. ListTableKeys(C_CooldownViewer) .. "]"

    local function ProbeCall(label, fn, ...)
        if type(fn) ~= "function" then return label .. "=noFn" end
        local ok, r1, r2 = pcall(fn, ...)
        if not ok then
            return string.format("%s=ERR(%s)", label, tostring(r1):gsub("[\r\n]+", " "):sub(1, 55))
        end
        if type(r1) == "table" then
            local okL, len = pcall(function() return #r1 end)
            local firstType = nil
            local okN, k1 = pcall(next, r1)
            if okN then firstType = k1 end
            local sub = ""
            if okL and type(len) == "number" and len > 0 and type(r1[1]) == "table" then
                local okI, ic = pcall(function() return r1[1].icon end)
                local okId, idv = pcall(function() return r1[1].auraInstanceID end)
                local okNm, nm = pcall(function() return r1[1].name end)
                sub = string.format(",1=[ic=%s,id=%s,nm=%s]",
                    okI and DebugRaw(ic) or "ERR",
                    okId and DebugRaw(idv) or "ERR",
                    okNm and DebugRaw(nm) or "ERR")
            end
            return string.format("%s=tbl(n=%s,k=%s%s)", label, okL and tostring(len) or "?", DebugRaw(firstType), sub)
        end
        return string.format("%s=OK(%s,%s)", label, DebugRaw(r1), DebugRaw(r2))
    end

    -- Grab a known instanceId & spellId cached in knownAuraMetaByUnit (or hard fallback 19852 Wisdom / 976 ShadowProt)
    local testPlrInst, testP1Inst = nil, nil
    for k, metaTbl in pairs(knownAuraMetaByUnit) do
        if type(metaTbl) == "table" then
            for instId, entry in pairs(metaTbl) do
                if type(entry) == "table" and not entry.ignored then
                    if k == lastGuidByUnit["player"] or k == "player" then
                        testPlrInst = testPlrInst or instId
                    elseif k == lastGuidByUnit["party1"] or k == "party1" then
                        testP1Inst = testP1Inst or instId
                    end
                end
            end
        end
    end

    if C_UnitAuras then
        lines[#lines + 1] = "PROBE_UA_PLR: " .. table.concat({
            ProbeCall("GetUnitAuras", C_UnitAuras.GetUnitAuras, "player", "HELPFUL"),
            ProbeCall("GetUnitAuraInstanceIDs", C_UnitAuras.GetUnitAuraInstanceIDs, "player", "HELPFUL"),
            ProbeCall("GetByInst", C_UnitAuras.GetAuraDataByAuraInstanceID, "player", testPlrInst or 1),
            ProbeCall("GetPlrBySp(19852)", C_UnitAuras.GetPlayerAuraBySpellID, 19852),
            ProbeCall("GetUnitBySp(19852)", C_UnitAuras.GetUnitAuraBySpellID, "player", 19852),
            ProbeCall("GetBuffByIdx", C_UnitAuras.GetBuffDataByIndex, "player", 1),
            ProbeCall("GetDebByIdx", C_UnitAuras.GetDebuffDataByIndex, "player", 1),
            ProbeCall("FiltOutInst", C_UnitAuras.IsAuraFilteredOutByInstanceID, "player", testPlrInst or 1, "HELPFUL"),
            ProbeCall("GetAuraDur", C_UnitAuras.GetAuraDuration, "player", testPlrInst or 1),
        }, " | ")
        lines[#lines + 1] = "PROBE_UA_EXTRA: " .. table.concat({
            ProbeCall("BySpName(Wis)", C_UnitAuras.GetAuraDataBySpellName, "player", "Blessing of Wisdom", "HELPFUL"),
            ProbeCall("GrpVisAlerts", C_UnitAuras.GetGroupBuffVisualAlerts),
            ProbeCall("HiddenGrp", C_UnitAuras.GetHiddenGroupBuffs),
            ProbeCall("CooldownAura(19852)", C_UnitAuras.GetCooldownAuraBySpellID, 19852),
            C_CooldownViewer and ProbeCall("CVAvail", C_CooldownViewer.IsCooldownViewerAvailable) or "CV=nil",
            C_CooldownViewer and ProbeCall("CVGrpItems", C_CooldownViewer.GetGroupBuffItems) or "",
        }, " | ")
    end
    if C_Secrets then
        lines[#lines + 1] = "PROBE_SEC: " .. table.concat({
            ProbeCall("IdxSec(p,1)", C_Secrets.ShouldUnitAuraIndexBeSecret, "player", 1),
            ProbeCall("InstSec(p)", C_Secrets.ShouldUnitAuraInstanceBeSecret, "player", testPlrInst or 1),
            ProbeCall("SpSec(19852)", C_Secrets.ShouldSpellAuraBeSecret, 19852),
            ProbeCall("UnitAurasSec", C_Secrets.ShouldUnitAurasBeSecret, "player"),
        }, " | ")
    end
    if C_TooltipInfo then
        lines[#lines + 1] = "PROBE_TT: " .. table.concat({
            ProbeCall("TTBuff", C_TooltipInfo.GetUnitBuff, "player", 1),
            ProbeCall("TTAura", C_TooltipInfo.GetUnitAura, "player", 1, "HELPFUL"),
        }, " | ")
    end

    local function InspectAuraChildFrame(cf)
        if not cf then return "nil" end
        local okSh, sh = pcall(function() return cf.IsShown and cf:IsShown() end)
        local okIc, ic = pcall(function()
            local t = cf.Icon or cf.icon
            return t and t.GetTexture and t:GetTexture()
        end)
        local okId, aid = pcall(function() return cf.auraInstanceID end)
        local okSp, sp = pcall(function()
            return cf.spellID or cf.spellId or (cf.buttonInfo and cf.buttonInfo.spellId) or (cf.auraInfo and cf.auraInfo.spellId)
        end)
        local okCd, cdS, cdD = pcall(function()
            local c = cf.Cooldown or cf.cooldown
            if c and c.GetCooldownTimes then return c:GetCooldownTimes() end
        end)
        local okDis, dis = pcall(function()
            return (cf.buttonInfo and cf.buttonInfo.dispelName) or (cf.auraInfo and cf.auraInfo.dispelName) or cf.dispelType
        end)
        return string.format("sh=%s,ic=%s,id=%s,sp=%s,dis=%s,cd=(%s,%s)",
            okSh and DebugRaw(sh) or "ERR",
            okIc and DebugRaw(ic) or "ERR",
            okId and DebugRaw(aid) or "ERR",
            okSp and DebugRaw(sp) or "ERR",
            okDis and DebugRaw(dis) or "ERR",
            okCd and DebugRaw(cdS) or "ERR",
            okCd and DebugRaw(cdD) or "ERR")
    end

    local function InspectUnitFrameDetail(tagName, uf)
        if not uf then return tagName .. "=nil" end
        local okU, uVal = pcall(function() return uf.displayedUnit or uf.unit end)
        local okSh, sh = pcall(function() return uf.IsShown and uf:IsShown() end)
        local auraKeys = {}
        local okK = pcall(function()
            for k in pairs(uf) do
                if type(k) == "string" and (k:lower():find("aura") or k:lower():find("buff") or k:lower():find("debuff") or k:lower():find("dispel")) then
                    auraKeys[#auraKeys + 1] = k
                end
            end
        end)
        table.sort(auraKeys)
        local samples = {}
        for _, fld in ipairs({ "buffFrames", "debuffFrames", "dispelDebuffFrames", "auraFrames" }) do
            local arr = uf[fld]
            if type(arr) == "table" and #arr > 0 then
                local vis = 0
                local firstTxt = nil
                for _, item in ipairs(arr) do
                    local okV, v = pcall(function() return item and item.IsShown and item:IsShown() end)
                    if okV and v == true then
                        vis = vis + 1
                        if not firstTxt then firstTxt = InspectAuraChildFrame(item) end
                    end
                end
                samples[#samples + 1] = string.format("%s=%d(vis=%d)[%s]", fld, #arr, vis, firstTxt or "-")
            end
        end
        for _, poolFld in ipairs({ "AuraFramePool", "buffFramePool", "debuffFramePool" }) do
            local p = uf[poolFld]
            if p and p.EnumerateActive then
                local act = {}
                pcall(function()
                    for item in p:EnumerateActive() do
                        if #act < 2 then act[#act + 1] = InspectAuraChildFrame(item) end
                    end
                end)
                local okN, nAct = pcall(p.GetNumActive, p)
                samples[#samples + 1] = string.format("%s=%s[%s]", poolFld, okN and tostring(nAct) or "?", table.concat(act, "; "))
            end
        end
        return string.format("%s(u=%s,sh=%s) keys=[%s] data={%s}",
            tagName, okU and DebugRaw(uVal) or "ERR", okSh and DebugRaw(sh) or "ERR",
            table.concat(auraKeys, ","), table.concat(samples, " "))
    end

    lines[#lines + 1] = "BLIZZ_CUF_1: " .. InspectUnitFrameDetail("CPF1", _G["CompactPartyFrameMember1"])
    lines[#lines + 1] = "BLIZZ_CUF_2: " .. InspectUnitFrameDetail("CPF2", _G["CompactPartyFrameMember2"])

    -- Inspect children/overlays on CompactPartyFrameMember1 & PartyFrame.MemberFrame1..2
    local function InspectChildrenAndFields(tag, obj)
        if not obj then return tag .. "=nil" end
        local childList = {}
        local okCh, kids = pcall(function() return { obj:GetChildren() } end)
        if okCh and type(kids) == "table" then
            for ci, ch in ipairs(kids) do
                if ci <= 12 then
                    local okNm, cNm = pcall(function() return ch.GetName and ch:GetName() end)
                    local okSh, cSh = pcall(function() return ch.IsShown and ch:IsShown() end)
                    local okCh2, nSub = pcall(function() return ch.GetNumChildren and ch:GetNumChildren() end)
                    childList[#childList + 1] = string.format("%s(sh=%s,ch=%s)",
                        okNm and DebugRaw(cNm) or ("c" .. ci),
                        okSh and DebugRaw(cSh) or "ERR",
                        okCh2 and tostring(nSub) or "?")
                end
            end
        end
        local regList = {}
        local okR, regs = pcall(function() return { obj:GetRegions() } end)
        if okR and type(regs) == "table" then
            for ri, rg in ipairs(regs) do
                if ri <= 6 then
                    local okSh, rSh = pcall(function() return rg.IsShown and rg:IsShown() end)
                    local okTx, rTx = pcall(function() return rg.GetTexture and rg:GetTexture() end)
                    if okTx and rTx ~= nil then
                        regList[#regList + 1] = string.format("r%d(sh=%s,tx=%s)", ri, okSh and DebugRaw(rSh) or "?", DebugRaw(rTx))
                    end
                end
            end
        end
        return string.format("%s ch=[%s] reg=[%s]", tag, table.concat(childList, ","), table.concat(regList, ","))
    end

    local cpf1 = _G["CompactPartyFrameMember1"]
    if cpf1 then
        lines[#lines + 1] = InspectChildrenAndFields("CPF1_SUB", cpf1)
        local okK6, kids6 = pcall(function() return { cpf1:GetChildren() } end)
        if okK6 and type(kids6) == "table" and kids6[6] then
            lines[#lines + 1] = InspectChildrenAndFields("CPF1_CH6", kids6[6])
            local okSub6, subKids6 = pcall(function() return { kids6[6]:GetChildren() } end)
            if okSub6 and type(subKids6) == "table" and subKids6[1] then
                lines[#lines + 1] = InspectChildrenAndFields("CPF1_CH6_1", subKids6[1])
            end
        end
        if cpf1.DispelOverlay then
            local okSh, ovSh = pcall(function() return cpf1.DispelOverlay:IsShown() end)
            local okA, ovA = pcall(function() return cpf1.DispelOverlay:GetAlpha() end)
            local okNR, ovNR = pcall(function() return cpf1.DispelOverlay:GetNumRegions() end)
            lines[#lines + 1] = string.format("%s sh=%s a=%s nReg=%s",
                InspectChildrenAndFields("CPF1_DISP_OV", cpf1.DispelOverlay),
                okSh and DebugRaw(ovSh) or "ERR",
                okA and DebugRaw(ovA) or "ERR",
                okNR and tostring(ovNR) or "?")
        end
        if cpf1.BigDefensiveBuff then
            lines[#lines + 1] = InspectChildrenAndFields("CPF1_BIGDEF", cpf1.BigDefensiveBuff)
        end
    end

    local function InspectTblSizeAndSample(tbl)
        if type(tbl) ~= "table" then return tostring(tbl) end
        local keys = {}
        local v1 = nil
        pcall(function()
            for k, v in pairs(tbl) do
                keys[#keys + 1] = tostring(k)
                if not v1 then v1 = v end
            end
        end)
        table.sort(keys)
        local sub = ""
        if type(v1) == "table" then
            local okI, ic = pcall(function() return v1.icon end)
            local okN, nm = pcall(function() return v1.name end)
            sub = string.format(",1=[ic=%s,nm=%s]", okI and DebugRaw(ic) or "ERR", okN and DebugRaw(nm) or "ERR")
        end
        return string.format("tbl(n=%d,keys=[%s]%s)", #keys, table.concat(keys, ",", 1, math.min(#keys, 10)), sub)
    end

    if _G["PartyFrame"] then
        local pf = _G["PartyFrame"]
        local ucv = (GetCVar and SafeCall(GetCVar, "useCompactPartyFrames"))
        lines[#lines + 1] = "BLIZZ_PARTY_CVAR useCompactPartyFrames=" .. tostring(ucv)
        for mIdx = 1, 2 do
            local mf = pf["MemberFrame" .. mIdx]
            if mf then
                lines[#lines + 1] = "BLIZZ_PF_M" .. mIdx .. ": " .. InspectUnitFrameDetail("M" .. mIdx, mf)
                local okB, bTbl = pcall(function() return mf.buffs end)
                local okD, dTbl = pcall(function() return mf.debuffs end)
                lines[#lines + 1] = string.format("  M%d_TBLS buffs=%s debuffs=%s numDeb=%s",
                    mIdx,
                    okB and InspectTblSizeAndSample(bTbl) or "ERR",
                    okD and InspectTblSizeAndSample(dTbl) or "ERR",
                    tostring(mf.numDebuffs))
                if mf.AuraFrameContainer then
                    lines[#lines + 1] = "  M" .. mIdx .. "_" .. InspectChildrenAndFields("AuraCont", mf.AuraFrameContainer)
                end
            end
        end
    end

    for _, bfName in ipairs({ "BuffFrame", "DebuffFrame" }) do
        local bf = _G[bfName]
        if bf and type(bf.auraFrames) == "table" then
            if bf.auraFrames[1] then
                lines[#lines + 1] = bfName .. "_F1_KEYS=" .. InspectTblSizeAndSample(bf.auraFrames[1])
                local af1 = bf.auraFrames[1]
                local okDurTxt, dTxt = pcall(function() return af1.Duration and af1.Duration:GetText() end)
                local okCntTxt, cTxt = pcall(function() return af1.Count and af1.Count:GetText() end)
                lines[#lines + 1] = string.format("  %s_F1 durTxt=%s cntTxt=%s hasCooldown=%s hasDebuffBorder=%s",
                    bfName,
                    okDurTxt and DebugRaw(dTxt) or "ERR",
                    okCntTxt and DebugRaw(cTxt) or "ERR",
                    tostring(af1.Cooldown ~= nil),
                    tostring(af1.DebuffBorder ~= nil or af1.Border ~= nil))
            end
            local visList = {}
            for idx, af in ipairs(bf.auraFrames) do
                local okV, v = pcall(function() return af and af.IsShown and af:IsShown() end)
                if okV and v == true and #visList < 10 then
                    local regTx = InspectChildrenAndFields("f" .. idx, af)
                    visList[#visList + 1] = "#" .. idx .. "(" .. InspectAuraChildFrame(af) .. " " .. regTx .. ")"
                end
            end
            lines[#lines + 1] = "BLIZZ_" .. bfName .. "_VIS: " .. (#visList > 0 and table.concat(visList, " | ") or "none")
        end
    end

    if combatUnitAuraLog and #combatUnitAuraLog > 0 then
        lines[#lines + 1] = "COMBAT_UNIT_AURA_EVENTS=" .. tostring(#combatUnitAuraLog)
        for _, ln in ipairs(combatUnitAuraLog) do
            lines[#lines + 1] = "  " .. ln
        end
    else
        lines[#lines + 1] = "COMBAT_UNIT_AURA_EVENTS=0"
    end
    return lines
end

function FP:DumpPartyAuraDebug(tag, printToChat)
    local lines = self:BuildPartyAuraDebugLines(tag)
    local db = GetDebugDB()
    if type(db) == "table" then
        local entry = {
            tag = tostring(tag or "MANUAL"),
            ts = (date and date("%H:%M:%S")) or "00:00:00",
            gt = string.format("%.1f", (GetTime and GetTime()) or 0),
            combat = (InCombatLockdown and InCombatLockdown()) and true or false,
            lines = lines,
        }
        if tag == "PRE_COMBAT" then
            db.combatDebugPre = entry
        else
            db.combatDebugLog = db.combatDebugLog or {}
            db.combatDebugLog[#db.combatDebugLog + 1] = entry
            while #db.combatDebugLog > 8 do
                table.remove(db.combatDebugLog, 1)
            end
        end
    end

    if printToChat and FP.Print then
        for _, ln in ipairs(lines) do
            FP:Print("|cff99ddff" .. ln .. "|r")
        end
        FP:Print("|cff00ff96[NK-LOG]|r Salvato in NexusKitDB.combatDebugLog (fai |cffffff00/reload|r dopo i test per scrivere su disco).")
    end
    return lines
end

local combatUnitAuraLog = {}

function FP:RecordCombatSpellCastEvent(unit, castGUID, spellID)
    if not combatDebugState.autoEnabled or #combatUnitAuraLog >= 12 then return end
    combatUnitAuraLog[#combatUnitAuraLog + 1] = string.format("CAST(%s): sp=%s g=%s",
        tostring(unit), DebugRaw(spellID), DebugRaw(castGUID))
end

function FP:RecordCombatUnitAuraEvent(unit, updateInfo)
    if not combatDebugState.autoEnabled or #combatUnitAuraLog >= 8 then return end
    local infoDesc = DebugRaw(updateInfo)
    if type(updateInfo) == "table" then
        local okF, isFull = pcall(function() return updateInfo.isFullUpdate end)
        local okA, addTbl = pcall(function() return updateInfo.addedAuras end)
        local okU, updTbl = pcall(function() return updateInfo.updatedAuraInstanceIDs end)
        local okR, remTbl = pcall(function() return updateInfo.removedAuraInstanceIDs end)
        local addDesc = "nil"
        if okA and type(addTbl) == "table" then
            local okN, nA = pcall(function() return #addTbl end)
            if okN and type(nA) == "number" and nA > 0 and type(addTbl[1]) == "table" then
                local a1 = addTbl[1]
                local okI, ic = pcall(function() return a1.icon end)
                local okNm, nm = pcall(function() return a1.name end)
                local okId, aid = pcall(function() return a1.auraInstanceID end)
                local okD, dis = pcall(function() return a1.dispelName end)
                addDesc = string.format("n=%d[ic=%s,nm=%s,id=%s,dis=%s]", nA,
                    okI and DebugRaw(ic) or "ERR",
                    okNm and DebugRaw(nm) or "ERR",
                    okId and DebugRaw(aid) or "ERR",
                    okD and DebugRaw(dis) or "ERR")
            else
                addDesc = "tbl(n=" .. (okN and tostring(nA) or "?") .. ")"
            end
        elseif okA and addTbl ~= nil then
            addDesc = DebugRaw(addTbl)
        end
        infoDesc = string.format("full=%s add=%s upd=%s rem=%s",
            okF and DebugRaw(isFull) or "ERR",
            addDesc,
            okU and (type(updTbl) == "table" and ("n=" .. tostring(#updTbl)) or DebugRaw(updTbl)) or "ERR",
            okR and (type(remTbl) == "table" and ("n=" .. tostring(#remTbl)) or DebugRaw(remTbl)) or "ERR")
    end
    combatUnitAuraLog[#combatUnitAuraLog + 1] = string.format("UA(%s): %s", tostring(unit), infoDesc)
end

function FP:OnPartyDebugCombatStart()
    combatUnitAuraLog = {}
    if combatDebugState.autoEnabled and not combatDebugState.autoCapturedOnce then
        combatDebugState.inCombatArmed = true
        combatDebugState.phase = 0
        combatDebugState.timer = 0
    end
end

function FP:OnPartyDebugCombatEnd()
    combatDebugState.inCombatArmed = false
end

function FP:TickPartyCombatDebug(elapsed)
    if not combatDebugState.autoEnabled then return end
    local inCbt = (InCombatLockdown and InCombatLockdown()) and true or false
    if inCbt then
        if combatDebugState.inCombatArmed then
            combatDebugState.timer = combatDebugState.timer + elapsed
            if combatDebugState.phase == 0 and combatDebugState.timer >= 0.35 then
                combatDebugState.phase = 1
                pcall(FP.DumpPartyAuraDebug, FP, "AUTO_COMBAT_0.35s", false)
            elseif combatDebugState.phase == 1 and combatDebugState.timer >= 1.60 then
                combatDebugState.phase = 2
                combatDebugState.inCombatArmed = false
                combatDebugState.autoCapturedOnce = true
                pcall(FP.DumpPartyAuraDebug, FP, "AUTO_COMBAT_1.6s", false)
            end
        end
    elseif not combatDebugState.preSaved and IsClassFeaturesEnabled() then
        local inGrp = (IsInGroup and SafeBoolean(SafeCall(IsInGroup), false))
            or (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0) > 0)
            or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0) > 0)
        if inGrp or (GetSettings().gridPartyShowSolo == true) then
            combatDebugState.preTimer = combatDebugState.preTimer + elapsed
            if combatDebugState.preTimer >= 1.5 then
                combatDebugState.preSaved = true
                pcall(FP.DumpPartyAuraDebug, FP, "PRE_COMBAT", false)
            end
        end
    end
end

function FP:ClearPartyAuraDebug()
    debugSeenErrors = {}
    debugChatErrCount = 0
    combatDebugState.preSaved = false
    combatDebugState.preTimer = 0
    combatDebugState.inCombatArmed = false
    combatDebugState.phase = 0
    combatDebugState.timer = 0
    combatDebugState.autoCapturedOnce = false
    local db = GetDebugDB()
    if type(db) == "table" then
        db.combatDebugLog = nil
        db.combatDebugPre = nil
        db.combatDebugErrors = nil
    end
    if FP.Print then
        FP:Print("|cff00ff96[NK-LOG]|r Log combat azzerati e riarmati per il prossimo pull.")
    end
end

function FP:DumpPartyStatus()
    local enabled = IsClassFeaturesEnabled()
    local gridEnabled = IsGridPartyEnabled()
    local inRaidOrBG, instKind = IsInRaidOrBattleground()
    local raidGridCfg = IsGridRaidEnabled()
    local hideBlizzCfg = (GetSettings().hideBlizzardPartyFrames ~= false)
    local inGrp = (IsInGroup and SafeBoolean(SafeCall(IsInGroup), false))
        or (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0) > 0)
        or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0) > 0) or false
    local nMembers = (GetNumGroupMembers and SafeNumber(SafeCall(GetNumGroupMembers), 0))
        or (GetNumPartyMembers and SafeNumber(SafeCall(GetNumPartyMembers), 0)) or 0
    FP:Print(string.format("ClassFrames: %s | GridAttiva: %s | NascondiBlizz: %s | Raid/BG: %s(%s) | GrigliaRaid: %s | InGroup: %s | Members: %d",
        enabled and "|cff00ff00ON|r" or "|cffff0000OFF|r",
        gridEnabled and "|cff00ff96ON|r" or "|cffffaa00OFF|r",
        hideBlizzCfg and "|cff00ff00ON|r" or "|cffffaa00OFF|r",
        tostring(inRaidOrBG), tostring(instKind or "-"),
        raidGridCfg and "|cff00ff00ON|r" or "|cffaaaaaaAUTO-HIDE|r",
        tostring(inGrp), nMembers))
    for i = 1, 4 do
        local f = _G["PartyMemberFrame" .. i]
        if f then
            local u = f.unit or ("party" .. i)
            local exists = SafeUnitExists(u)
            local name = SafeUnitName(u) or "n/a"
            local _, engClass = SafeCall(UnitClass, u)
            local aurasShown = (f.nkPermanentAuras and f.nkPermanentAuras:IsShown()) and true or false
            FP:Print(string.format("  Party%d: shown=%s unit=%s exists=%s name=%s class=%s auras=%s",
                i, tostring(f:IsShown()), u, tostring(exists), name, tostring(engClass), tostring(aurasShown)))
        end
    end
end

SLASH_NKPARTY1 = "/nkparty"
SlashCmdList["NKPARTY"] = function(msg)
    msg = (msg and msg:lower():match("^%s*(.-)%s*$")) or ""
    if msg == "grid" or msg == "classic" or msg == "raid" or msg == "hideblizz" or msg == "blizz" or msg == "reset" or msg == "unlock" or msg == "lock" then
        SLASH_NKGRID1 = "/nkgrid"
        SlashCmdList["NKGRID"](msg)
    elseif msg == "log auto" then
        combatDebugState.autoEnabled = not combatDebugState.autoEnabled
        combatDebugState.preSaved = false
        combatDebugState.autoCapturedOnce = false
        FP:Print("Diagnostica combat automatica: " .. (combatDebugState.autoEnabled and "|cff00ff00ATTIVA|r" or "|cffffaa00DISATTIVA|r"))
    elseif msg == "log clear" or msg == "clearlog" then
        FP:ClearPartyAuraDebug()
    elseif msg == "log" then
        FP:DumpPartyAuraDebug("MANUAL", true)
    else
        FP:DumpPartyStatus()
        FP:Print("Comandi Party: |cff00ff96/nkgrid|r (Griglia/Classico), |cff00ff96/nkgrid raid|r (Sostituisci Raid/BG), |cff00ff96/nkgrid hideblizz|r (Nascondi/Mostra frame Blizzard), |cff00ff96/nkgrid unlock|r, |cff00ff96/nkgrid solo|r, |cff00ff96/nkparty log|r")
    end
end

SLASH_NKGRID1 = "/nkgrid"
SlashCmdList["NKGRID"] = function(msg)
    msg = (msg and msg:lower():match("^%s*(.-)%s*$")) or ""
    local s = GetSettings()
    if msg == "unlock" then
        FP:SetPartyGridLocked(false)
        FP:Print("Griglia Party: |cff00ff00SBLOCCATA|r (trascina il riquadro verde sullo schermo per spostarla)")
    elseif msg == "lock" then
        FP:SetPartyGridLocked(true)
        FP:Print("Griglia Party: |cffffaa00BLOCCATA|r")
    elseif msg == "reset" then
        FP:ResetPartyGridPos()
    elseif msg == "solo" then
        s.gridPartyShowSolo = not (s.gridPartyShowSolo == true)
        FP:Print("Griglia Party (Anteprima Solo): " .. (s.gridPartyShowSolo and "|cff00ff00ATTIVA|r" or "|cffff0000DISATTIVA|r"))
        UpdateAllPartyMembers()
    elseif msg == "raid" then
        s.useGridRaidFrames = not (s.useGridRaidFrames == true)
        FP:Print("Griglia Estesa Raid/BG (Sostituzione Blizzard): " .. (s.useGridRaidFrames and "|cff00ff00ATTIVA (1-40)|r" or "|cffffaa00DISATTIVA (Nascondi auto in Raid/BG)|r"))
        UpdateAllPartyMembers()
    elseif msg == "hideblizz" or msg == "blizz" then
        s.hideBlizzardPartyFrames = not (s.hideBlizzardPartyFrames ~= false)
        FP:Print("Griglia/Frame Party Blizzard: " .. (s.hideBlizzardPartyFrames and "|cff00ff00NASCOSTI (Sostituiti)|r" or "|cffffaa00VISIBILI|r"))
        UpdateAllPartyMembers()
        if FP.RefreshSettingsUI then FP:RefreshSettingsUI() end
    elseif msg == "log clear" then
        FP:ClearPartyAuraDebug()
    elseif msg == "log" then
        FP:DumpPartyAuraDebug("MANUAL", true)
    elseif msg == "classic" then
        s.useGridPartyFrames = false
        FP:Print("Stile Party: |cffffaa00CLASSICO BLIZZARD|r")
        UpdateAllPartyMembers()
    elseif msg == "grid" then
        s.useGridPartyFrames = true
        FP:Print("Stile Party: |cff00ff00GRIGLIA (Incursione)|r")
        UpdateAllPartyMembers()
    else
        s.useGridPartyFrames = not (s.useGridPartyFrames ~= false)
        FP:Print("Stile Party alternato a: " .. (s.useGridPartyFrames and "|cff00ff00GRIGLIA (Incursione)|r" or "|cffffaa00CLASSICO BLIZZARD|r"))
        UpdateAllPartyMembers()
    end
end
