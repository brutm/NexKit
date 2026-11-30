-- NexusKit - UI/RotationAdvisor.lua
-- Contextual, Spec-Aware Spell Rotation Advisor
-- Recommends the optimal next spell and upcoming sequence based on class, spec,
-- cooldowns, resource levels, and target aura/health state.
local addonName, FP = ...

local ACCENT = { r = 1.00, g = 0.82, b = 0.00 }
if FP.SyncAccentTable then FP:SyncAccentTable(ACCENT) end

local function GetSettings()
    local db = NexKitDB or NexusKitDB
    return (db and db.settings) or {}
end

local function IsRotationEnabled()
    return GetSettings().enableRotationAdvisor ~= false
end

local function IsRotationLocked()
    return GetSettings().rotationLocked ~= false
end

local function GetRotationScale()
    local s = tonumber(GetSettings().rotationScale) or 1.0
    if s < 0.6 then s = 0.6 elseif s > 1.8 then s = 1.8 end
    return s
end

local function GetRotationAlpha()
    local a = tonumber(GetSettings().rotationAlpha) or 1.0
    if a < 0.2 then a = 0.2 elseif a > 1.0 then a = 1.0 end
    return a
end

local function GetRotationMode()
    return GetSettings().rotationMode or "always"
end

local function IsQueueVisible()
    return GetSettings().rotationShowQueue == true
end

-------------------------------------------------------------------------------
-- Safe WoW API & Secret Value Compatibility Guards
-------------------------------------------------------------------------------
local function IsSecret(v)
    return (issecretvalue and issecretvalue(v)) or (issecret and issecret(v)) or false
end

local function IsAccessible(v)
    if v == nil then return false end
    if IsSecret(v) then return false end
    return true
end

local function IsSafeStr(v)
    return type(v) == "string" and not IsSecret(v) and v ~= ""
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    for i = 2, #results do
        if IsSecret(results[i]) then
            results[i] = nil
        end
    end
    return unpack(results, 2)
end

local function SafeBoolean(val, fallback)
    if val == nil or IsSecret(val) then return fallback end
    local ok, res = pcall(function()
        if val then return true else return false end
    end)
    if ok then return res end
    return fallback
end

local function SafeRegisterEvent(f, eventName)
    pcall(f.RegisterEvent, f, eventName)
end

local function GetSpellNameCompat(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local name = SafeCall(C_Spell.GetSpellName, spellID)
        if IsAccessible(name) and name ~= "" then return name end
    end
    if GetSpellInfo then
        local name = SafeCall(GetSpellInfo, spellID)
        if IsAccessible(name) and name ~= "" then return name end
    end
    return nil
end

local function GetSpellTextureCompat(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellTexture then
        local tex = SafeCall(C_Spell.GetSpellTexture, spellID)
        if IsAccessible(tex) and tex then return tex end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = SafeCall(C_Spell.GetSpellInfo, spellID)
        if type(info) == "table" and IsAccessible(info.iconID) and info.iconID then
            return info.iconID
        end
    end
    if GetSpellTexture then
        local tex = SafeCall(GetSpellTexture, spellID)
        if IsAccessible(tex) and tex then return tex end
    end
    if GetSpellInfo then
        local _, _, tex = SafeCall(GetSpellInfo, spellID)
        if IsAccessible(tex) and tex then return tex end
    end
    return nil
end

local function IsSpellKnownCompat(spellID)
    if not spellID then return false end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local known = SafeCall(C_SpellBook.IsSpellKnown, spellID)
        if IsAccessible(known) and known then return true end
    end
    if IsPlayerSpell then
        local known = SafeCall(IsPlayerSpell, spellID)
        if IsAccessible(known) and known then return true end
    end
    if IsSpellKnown then
        local known = SafeCall(IsSpellKnown, spellID)
        if IsAccessible(known) and known then return true end
    end
    return false
end

local spellbookByName = {}
local resolvedSpellCache = {}
local spellbookLoaded = false

local function InvalidateRotationCaches()
    spellbookLoaded = false
    for k in pairs(resolvedSpellCache) do
        resolvedSpellCache[k] = nil
    end
end

local function RebuildSpellbookCache()
    for k in pairs(spellbookByName) do
        spellbookByName[k] = nil
    end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local spellType = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
        local numLines = SafeCall(C_SpellBook.GetNumSpellBookSkillLines) or 0
        for l = 1, numLines do
            local lineInfo = SafeCall(C_SpellBook.GetSpellBookSkillLineInfo, l)
            if type(lineInfo) == "table" and not lineInfo.shouldHide and (not lineInfo.offSpecID or lineInfo.offSpecID == 0) then
                local offset = lineInfo.itemIndexOffset or 0
                local numSlots = lineInfo.numSpellBookItems or 0
                for s = offset + 1, offset + numSlots do
                    local itemInfo = SafeCall(C_SpellBook.GetSpellBookItemInfo, s, bank)
                    local sid = type(itemInfo) == "table" and (itemInfo.spellID or itemInfo.actionID) or nil
                    if type(itemInfo) == "table"
                        and (itemInfo.itemType == spellType or itemInfo.itemType == "SPELL")
                        and not itemInfo.isPassive
                        and not itemInfo.isOffSpec
                        and IsAccessible(sid)
                        and IsAccessible(itemInfo.name)
                    then
                        spellbookByName[string.lower(itemInfo.name)] = sid
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        local bookType = BOOKTYPE_SPELL or "spell"
        local numTabs = SafeCall(GetNumSpellTabs) or 0
        for t = 1, numTabs do
            local _, _, offset, numSlots, _, offSpecID = SafeCall(GetSpellTabInfo, t)
            if (not offSpecID or offSpecID == 0) and offset and numSlots then
                for s = offset + 1, offset + numSlots do
                    local sName = SafeCall(GetSpellBookItemName, s, bookType)
                    local sType, sid = nil, nil
                    if GetSpellBookItemInfo then
                        sType, sid = SafeCall(GetSpellBookItemInfo, s, bookType)
                    end
                    if IsAccessible(sName) and sName ~= "" and (sType == "SPELL" or sType == nil) then
                        local key = string.lower(sName)
                        if sid and IsAccessible(sid) then
                            spellbookByName[key] = sid
                        elseif not spellbookByName[key] then
                            spellbookByName[key] = true
                        end
                    end
                end
            end
        end
    end
    spellbookLoaded = true
end

local function GetSpellCooldownCompat(spellID)
    if not spellID then return 0, 0, true, nil, false end
    if FP.GetSpellCooldown then
        return FP.GetSpellCooldown(spellID)
    end
    return 0, 0, true, nil, false
end

local function IsSpellUsableCompat(spellID)
    if not spellID then return false, false end
    if C_Spell and C_Spell.IsSpellUsable then
        local usable, noMana = SafeCall(C_Spell.IsSpellUsable, spellID)
        if IsAccessible(usable) then
            return (usable == true), (IsAccessible(noMana) and noMana == true)
        end
    elseif IsUsableSpell then
        local usable, noMana = SafeCall(IsUsableSpell, spellID)
        if IsAccessible(usable) then
            return (usable == true), (IsAccessible(noMana) and noMana == true)
        end
    end
    return true, false
end

local function IsSpellInRangeCompat(spellID, unit)
    unit = unit or "target"
    if not spellID or not SafeBoolean(UnitExists(unit), false) then return nil end
    if C_Spell and C_Spell.IsSpellInRange then
        local inRange = SafeCall(C_Spell.IsSpellInRange, spellID, unit)
        if IsAccessible(inRange) then return inRange end
    elseif IsSpellInRange then
        local inRange = SafeCall(IsSpellInRange, spellID, unit)
        if IsAccessible(inRange) then return inRange end
    end
    return nil
end

local combatSelfBuffUntil = {}
local combatTargetDebuffUntil = {}

local CAST_SELF_BUFF_DURATIONS = {
    ["battle shout"]      = { key = "battle shout", dur = 120.0 },
    ["urlo di battaglia"] = { key = "battle shout", dur = 120.0 },
    ["commanding shout"]  = { key = "battle shout", dur = 120.0 },
    ["slice and dice"]    = { key = "slice and dice", dur = 18.0 },
    ["affettamento"]      = { key = "slice and dice", dur = 18.0 },
    ["savage roar"]       = { key = "savage roar", dur = 24.0 },
    ["ruggito selvaggio"] = { key = "savage roar", dur = 24.0 },
    ["holy shield"]       = { key = "holy shield", dur = 10.0 },
    ["scudo sacro"]       = { key = "holy shield", dur = 10.0 },
    ["shield block"]      = { key = "shield block", dur = 6.0 },
    ["blocco con lo scudo"] = { key = "shield block", dur = 6.0 },
    ["ice barrier"]       = { key = "ice barrier", dur = 60.0 },
    ["barriera di ghiaccio"] = { key = "ice barrier", dur = 60.0 },
    ["lightning shield"]  = { key = "lightning shield", dur = 600.0 },
    ["scudo di fulmini"]  = { key = "lightning shield", dur = 600.0 },
}

local CAST_TARGET_DEBUFF_DURATIONS = {
    ["rend"]                     = { key = "rend", dur = 15.0 },
    ["lacerazione"]              = { key = "rend", dur = 15.0 },
    ["living bomb"]              = { key = "living bomb", dur = 12.0 },
    ["bomba vivente"]            = { key = "living bomb", dur = 12.0 },
    ["rupture"]                  = { key = "rupture", dur = 16.0 },
    ["perforazione"]             = { key = "rupture", dur = 16.0 },
    ["immolate"]                 = { key = "immolate", dur = 15.0 },
    ["immolazione"]              = { key = "immolate", dur = 15.0 },
    ["corruption"]               = { key = "corruption", dur = 18.0 },
    ["corruzione"]               = { key = "corruption", dur = 18.0 },
    ["bane of agony"]            = { key = "agony", dur = 24.0 },
    ["curse of agony"]           = { key = "agony", dur = 24.0 },
    ["maledizione dell'agonia"]  = { key = "agony", dur = 24.0 },
    ["anatema dell'agonia"]      = { key = "agony", dur = 24.0 },
    ["unstable affliction"]      = { key = "unstable affliction", dur = 15.0 },
    ["afflizione instabile"]     = { key = "unstable affliction", dur = 15.0 },
    ["haunt"]                    = { key = "haunt", dur = 12.0 },
    ["infestazione"]             = { key = "haunt", dur = 12.0 },
    ["vampiric touch"]           = { key = "vampiric touch", dur = 15.0 },
    ["tocco vampirico"]          = { key = "vampiric touch", dur = 15.0 },
    ["devouring plague"]         = { key = "devouring plague", dur = 24.0 },
    ["piaga divoratrice"]        = { key = "devouring plague", dur = 24.0 },
    ["shadow word: pain"]        = { key = "shadow word: pain", dur = 18.0 },
    ["parola d'ombra: dolore"]   = { key = "shadow word: pain", dur = 18.0 },
    ["hunter's mark"]            = { key = "hunter's mark", dur = 120.0 },
    ["marchio del cacciatore"]   = { key = "hunter's mark", dur = 120.0 },
    ["serpent sting"]            = { key = "serpent sting", dur = 15.0 },
    ["morso del serpente"]       = { key = "serpent sting", dur = 15.0 },
    ["faerie fire"]              = { key = "faerie fire", dur = 40.0 },
    ["faerie fire (feral)"]      = { key = "faerie fire", dur = 40.0 },
    ["fuoco fatato"]             = { key = "faerie fire", dur = 40.0 },
    ["lacerate"]                 = { key = "lacerate", dur = 15.0 },
    ["rake"]                     = { key = "rake", dur = 9.0 },
    ["graffio"]                  = { key = "rake", dur = 9.0 },
    ["rip"]                      = { key = "rip", dur = 12.0 },
    ["squarcio"]                 = { key = "rip", dur = 12.0 },
    ["insect swarm"]             = { key = "insect swarm", dur = 12.0 },
    ["sciame d'insetti"]         = { key = "insect swarm", dur = 12.0 },
    ["moonfire"]                 = { key = "moonfire", dur = 12.0 },
    ["fuoco lunare"]             = { key = "moonfire", dur = 12.0 },
    ["flame shock"]              = { key = "flame shock", dur = 12.0 },
    ["folgore del fuoco"]        = { key = "flame shock", dur = 12.0 },
    ["icy touch"]                = { key = "frost fever", dur = 15.0 },
    ["frost fever"]              = { key = "frost fever", dur = 15.0 },
    ["febbre del gelo"]          = { key = "frost fever", dur = 15.0 },
    ["plague strike"]            = { key = "blood plague", dur = 15.0 },
    ["blood plague"]             = { key = "blood plague", dur = 15.0 },
    ["piaga del sangue"]         = { key = "blood plague", dur = 15.0 },
    ["judgement of the crusader"] = { key = "crusader", dur = 20.0 },
    ["judgment of the crusader"]  = { key = "crusader", dur = 20.0 },
    ["giudizio del crociato"]     = { key = "crusader", dur = 20.0 },
    ["sunder armor"]              = { key = "sunder armor", dur = 30.0 },
    ["fendi armatura"]            = { key = "sunder armor", dur = 30.0 },
    ["demoralizing shout"]        = { key = "demo shout", dur = 30.0 },
    ["urlo demoralizzante"]       = { key = "demo shout", dur = 30.0 },
    ["demoralizing roar"]         = { key = "demo roar", dur = 30.0 },
    ["ruggito demoralizzante"]    = { key = "demo roar", dur = 30.0 },
    ["siphon life"]               = { key = "siphon life", dur = 30.0 },
    ["aspirazione vitale"]        = { key = "siphon life", dur = 30.0 },
    ["risucchio vitale"]          = { key = "siphon life", dur = 30.0 },
    ["holy fire"]                 = { key = "holy fire", dur = 10.0 },
    ["fuoco sacro"]               = { key = "holy fire", dur = 10.0 },
    ["winter's chill"]            = { key = "winter's chill", dur = 15.0 },
    ["freddo invernale"]          = { key = "winter's chill", dur = 15.0 },
}

local function ResolveTrackKey(spellNames, map)
    for _, v in ipairs(spellNames) do
        if type(v) == "string" then
            local rec = map[string.lower(v)]
            if rec then return rec.key end
        end
    end
    return nil
end

local function MatchesAuraTarget(name, spellId, expTime, caster, spellNames, ownOnly, minRemaining, stacks, minStacks)
    if caster and ownOnly and caster ~= "player" then
        return false
    end
    if minStacks and minStacks > 0 then
        if type(stacks) ~= "number" or stacks < minStacks then
            return false
        end
    end
    if minRemaining and minRemaining > 0 and type(expTime) == "number" and expTime > 0 then
        local now = (GetTime and SafeCall(GetTime)) or 0
        if type(now) == "number" and (expTime - now) <= minRemaining then
            return false
        end
    end
    local lowName = type(name) == "string" and string.lower(name) or nil
    for _, targetName in ipairs(spellNames) do
        if type(targetName) == "number" and spellId == targetName then
            return true
        elseif lowName and type(targetName) == "string" then
            local lowTarget = string.lower(targetName)
            if lowName == lowTarget or lowName:find(lowTarget, 1, true) then
                return true
            end
        end
    end
    return false
end

local function UnitHasAuraNamed(unit, spellNames, ownOnly, minRemaining, minStacks)
    if not unit or not SafeBoolean(UnitExists(unit), false) or not spellNames then return false end
    if type(spellNames) == "string" then spellNames = { spellNames } end

    local totalSlots = 0
    local readableSlots = 0
    local hadErr = false

    for i = 1, 40 do
        local name, spellId, expTime, caster, stacks = nil, nil, nil, nil, nil
        local rowPresent = false
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok then
                hadErr = true
                break
            end
            if not a then break end
            rowPresent = true
            totalSlots = totalSlots + 1
            if type(a) == "table" then
                local okF = pcall(function()
                    if IsAccessible(a.name) then name = a.name end
                    if IsAccessible(a.expirationTime) then expTime = a.expirationTime end
                    if IsAccessible(a.sourceUnit) then caster = a.sourceUnit end
                    if IsAccessible(a.spellId) then spellId = a.spellId end
                    if IsAccessible(a.applications) then stacks = a.applications end
                end)
                if not okF then
                    hadErr = true
                    break
                end
            end
        elseif UnitBuff then
            local ok, bName, _, _, bCount, _, bExp, bCaster, _, _, bSid = pcall(UnitBuff, unit, i)
            if not ok then
                hadErr = true
                break
            end
            if bName == nil and bSid == nil then break end
            rowPresent = true
            totalSlots = totalSlots + 1
            if IsAccessible(bName) then name = bName end
            if IsAccessible(bCount) then stacks = bCount end
            if IsAccessible(bExp) then expTime = bExp end
            if IsAccessible(bCaster) then caster = bCaster end
            if IsAccessible(bSid) then spellId = bSid end
        end

        if name or spellId then
            readableSlots = readableSlots + 1
            if MatchesAuraTarget(name, spellId, expTime, caster, spellNames, ownOnly, minRemaining, stacks, minStacks) then
                if unit == "player" then
                    local tKey = ResolveTrackKey(spellNames, CAST_SELF_BUFF_DURATIONS)
                    if tKey and type(expTime) == "number" and expTime > 0 then
                        combatSelfBuffUntil[tKey] = expTime
                    end
                end
                return true
            end
        elseif not rowPresent and i > 8 then
            break
        end
    end

    if unit == "player" and not minStacks then
        local globalSecret = (C_Secrets and C_Secrets.ShouldAurasBeSecret and SafeCall(C_Secrets.ShouldAurasBeSecret)) == true
        if globalSecret or hadErr or (totalSlots > 0 and readableSlots < totalSlots) then
            local tKey = ResolveTrackKey(spellNames, CAST_SELF_BUFF_DURATIONS)
            local now = (GetTime and SafeCall(GetTime)) or 0
            if tKey and type(now) == "number" and combatSelfBuffUntil[tKey] then
                return combatSelfBuffUntil[tKey] > (now + (minRemaining or 0))
            end
        end
    end
    return false
end

local function UnitHasDebuffNamed(unit, spellNames, ownOnly, minRemaining, minStacks)
    if not unit or not SafeBoolean(UnitExists(unit), false) or not spellNames then return false end
    if type(spellNames) == "string" then spellNames = { spellNames } end

    local totalSlots = 0
    local readableSlots = 0
    local hadErr = false
    local rawGuid = (unit == "target" and UnitGUID) and SafeCall(UnitGUID, "target") or nil
    local tgtGuid = IsSafeStr(rawGuid) and rawGuid or "target"

    for i = 1, 40 do
        local name, spellId, expTime, caster, stacks = nil, nil, nil, nil, nil
        local rowPresent = false
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
            if not ok then
                hadErr = true
                break
            end
            if not a then break end
            rowPresent = true
            totalSlots = totalSlots + 1
            if type(a) == "table" then
                local okF = pcall(function()
                    if IsAccessible(a.name) then name = a.name end
                    if IsAccessible(a.expirationTime) then expTime = a.expirationTime end
                    if IsAccessible(a.sourceUnit) then caster = a.sourceUnit end
                    if not caster and IsAccessible(a.isFromPlayerOrPlayerPet) and a.isFromPlayerOrPlayerPet == true then
                        caster = "player"
                    end
                    if IsAccessible(a.spellId) then spellId = a.spellId end
                    if IsAccessible(a.applications) then stacks = a.applications end
                end)
                if not okF then
                    hadErr = true
                    break
                end
            end
        elseif UnitDebuff then
            local ok, dName, _, dCount, _, _, dExp, dCaster, _, _, dSid = pcall(UnitDebuff, unit, i)
            if not ok then
                hadErr = true
                break
            end
            if dName == nil and dSid == nil then break end
            rowPresent = true
            totalSlots = totalSlots + 1
            if IsAccessible(dName) then name = dName end
            if IsAccessible(dCount) then stacks = dCount end
            if IsAccessible(dExp) then expTime = dExp end
            if IsAccessible(dCaster) then caster = dCaster end
            if IsAccessible(dSid) then spellId = dSid end
        end

        if name or spellId then
            readableSlots = readableSlots + 1
            if MatchesAuraTarget(name, spellId, expTime, caster, spellNames, ownOnly, minRemaining, stacks, minStacks) then
                if unit == "target" then
                    local tKey = ResolveTrackKey(spellNames, CAST_TARGET_DEBUFF_DURATIONS)
                    if tKey and type(expTime) == "number" and expTime > 0 then
                        combatTargetDebuffUntil[tgtGuid .. ":" .. tKey] = expTime
                    end
                end
                return true
            end
        elseif not rowPresent and i > 8 then
            break
        end
    end

    if unit == "target" and not minStacks then
        local globalSecret = (C_Secrets and C_Secrets.ShouldAurasBeSecret and SafeCall(C_Secrets.ShouldAurasBeSecret)) == true
        if globalSecret or hadErr or (totalSlots > 0 and readableSlots < totalSlots) then
            local tKey = ResolveTrackKey(spellNames, CAST_TARGET_DEBUFF_DURATIONS)
            local now = (GetTime and SafeCall(GetTime)) or 0
            if tKey and type(now) == "number" then
                local exp = combatTargetDebuffUntil[tgtGuid .. ":" .. tKey]
                if exp and exp > (now + (minRemaining or 0)) then
                    return true
                end
            end
        end
    end
    return false
end

-------------------------------------------------------------------------------
-- Action Bar Keybind Finder Helper (delegates to shared FP:GetSpellKeybind)
-------------------------------------------------------------------------------
local function InvalidateKeybindCache()
    if FP.InvalidateSpellKeybindCache then
        FP:InvalidateSpellKeybindCache()
    end
end

local function GetKeybindForSpell(spellID)
    if FP.GetSpellKeybind then
        return FP:GetSpellKeybind(spellID)
    end
    return nil
end

-------------------------------------------------------------------------------
-- Rotation Engine: Spec & Context Detectors
-------------------------------------------------------------------------------
local function GetPlayerCombatContext()
    local specInfo = FP.GetPlayerSpecInfo and FP:GetPlayerSpecInfo() or nil
    local classTag = (specInfo and specInfo.classTag) or select(2, SafeCall(UnitClass, "player")) or "WARRIOR"
    local rawLvl = SafeCall(UnitLevel, "player")
    local level = (IsAccessible(rawLvl) and type(rawLvl) == "number" and rawLvl) or 1
    local tabIdx = (specInfo and specInfo.tabIdx) or 1
    local tabPts = (specInfo and specInfo.tabPts) or 0
    local isShieldEquipped = (specInfo and specInfo.isShieldEquipped) or false

    if not specInfo and type(GetNumTalentTabs) == "function" and type(GetTalentTabInfo) == "function" then
        local rawNumTabs = SafeCall(GetNumTalentTabs)
        local numTabs = (IsAccessible(rawNumTabs) and tonumber(rawNumTabs)) or 0
        for t = 1, numTabs do
            local _, pointsSpent = FP.ReadTalentTabCompat and FP.ReadTalentTabCompat(t)
            if IsAccessible(pointsSpent) and type(pointsSpent) == "number" and pointsSpent > tabPts then
                tabPts = pointsSpent
                tabIdx = t
            end
        end
    end

    local inCombat = SafeBoolean(InCombatLockdown and InCombatLockdown(), false)
    local hasTarget = SafeBoolean(UnitExists and SafeCall(UnitExists, "target"), false)
    local targetHostile = hasTarget and SafeBoolean(UnitCanAttack and SafeCall(UnitCanAttack, "player", "target"), false)
    local targetDead = hasTarget and (SafeBoolean(UnitIsDead and SafeCall(UnitIsDead, "target"), false) or SafeBoolean(UnitIsGhost and SafeCall(UnitIsGhost, "target"), false))

    local targetHp = 100
    if hasTarget and not targetDead and UnitHealth and UnitHealthMax then
        local hp = SafeCall(UnitHealth, "target") or 1
        local maxHp = SafeCall(UnitHealthMax, "target") or 1
        if IsAccessible(hp) and IsAccessible(maxHp) and maxHp > 0 then
            targetHp = math.floor((hp / maxHp) * 100)
        end
    end

    local rawPt = UnitPowerType and SafeCall(UnitPowerType, "player")
    local powerType = (IsAccessible(rawPt) and type(rawPt) == "number" and rawPt) or 0
    local rawPower = SafeCall(UnitPower, "player") or 0
    local power = (IsAccessible(rawPower) and type(rawPower) == "number" and rawPower) or 0
    local rawMaxPower = (UnitPowerMax and SafeCall(UnitPowerMax, "player")) or 1
    local maxPower = (IsAccessible(rawMaxPower) and type(rawMaxPower) == "number" and rawMaxPower > 0 and rawMaxPower) or 1
    local powerPct = math.max(0, math.min(1, power / maxPower))

    local rawSelfHp = UnitHealth and SafeCall(UnitHealth, "player") or 1
    local rawSelfMaxHp = UnitHealthMax and SafeCall(UnitHealthMax, "player") or 1
    local selfHpPct = (IsAccessible(rawSelfHp) and IsAccessible(rawSelfMaxHp) and type(rawSelfMaxHp) == "number" and rawSelfMaxHp > 0)
        and (rawSelfHp / rawSelfMaxHp) or 1.0

    local mainSpeed = (UnitAttackSpeed and SafeCall(UnitAttackSpeed, "player"))
    if not IsAccessible(mainSpeed) or type(mainSpeed) ~= "number" or mainSpeed <= 0 then
        mainSpeed = 2.5
    end

    local isStealthed = (IsStealthed and SafeBoolean(SafeCall(IsStealthed), false)) or false

    local comboPoints = (GetComboPoints and SafeCall(GetComboPoints, "player", "target"))
        or (UnitPower and SafeCall(UnitPower, "player", (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4))
        or 0
    if not IsAccessible(comboPoints) or type(comboPoints) ~= "number" then
        comboPoints = 0
    end

    return {
        classTag         = classTag,
        level            = level,
        tabIdx           = tabIdx,
        tabPts           = tabPts,
        tabs             = specInfo and specInfo.tabs or nil,
        totalPts         = specInfo and specInfo.totalPts or 0,
        ptsStr           = specInfo and specInfo.ptsStr or nil,
        talents          = (specInfo and specInfo.talents) or (FP.GetPlayerTalents and FP:GetPlayerTalents()) or {},
        specID           = specInfo and specInfo.specID or nil,
        role             = specInfo and specInfo.role or "DAMAGER",
        isShieldEquipped = isShieldEquipped,
        inCombat         = inCombat,
        hasTarget        = hasTarget,
        targetHostile    = targetHostile,
        targetDead       = targetDead,
        targetHp         = targetHp,
        selfHpPct        = selfHpPct,
        powerType        = powerType,
        power            = power,
        powerPct         = powerPct,
        mainSpeed        = mainSpeed,
        isStealthed      = isStealthed,
        comboPoints      = comboPoints,
    }
end

-------------------------------------------------------------------------------
-- Class Rotation Rules
-------------------------------------------------------------------------------
local function FindBestSpellInRanks(rankList, aliases)
    if not spellbookLoaded then
        RebuildSpellbookCache()
    end
    local hasRanks = type(rankList) == "table" and #rankList > 0
    local hasAliases = type(aliases) == "table" and #aliases > 0
    if not hasRanks and not hasAliases then return nil end

    local cacheKey = (hasRanks and rankList[1]) or (hasAliases and ("alias:" .. aliases[1])) or nil
    if cacheKey and resolvedSpellCache[cacheKey] ~= nil then
        return (resolvedSpellCache[cacheKey] ~= false) and resolvedSpellCache[cacheKey] or nil
    end

    -- 1. Try direct active (non-passive) rank spell IDs
    if hasRanks then
        for i = #rankList, 1, -1 do
            local sid = rankList[i]
            if IsSpellKnownCompat(sid) and not (FP.IsSpellPassive and FP.IsSpellPassive(sid)) then
                if cacheKey then resolvedSpellCache[cacheKey] = sid end
                return sid
            end
        end

        -- 2. Try spellbook cache by name (for WoW Forever and client discrepancies)
        for i = #rankList, 1, -1 do
            local baseName = GetSpellNameCompat(rankList[i])
            if baseName then
                local found = spellbookByName[string.lower(baseName)]
                if found then
                    local castID = (type(found) == "number") and found or rankList[i]
                    if cacheKey then resolvedSpellCache[cacheKey] = castID end
                    return castID
                end
            end
        end
    end

    -- 3. Try explicit aliases (supports custom WoW Forever spells with unknown spell IDs)
    if hasAliases then
        for _, alias in ipairs(aliases) do
            local found = spellbookByName[string.lower(alias)]
            if found then
                local castID = (type(found) == "number") and found or (hasRanks and rankList[1]) or nil
                if castID then
                    if cacheKey then resolvedSpellCache[cacheKey] = castID end
                    return castID
                end
            end
        end
    end

    if cacheKey then resolvedSpellCache[cacheKey] = false end
    return nil
end

-------------------------------------------------------------------------------
-- Real-time Cast & Sequence Tracking
-------------------------------------------------------------------------------
local lastCastSpellID = nil
local lastCastTime = 0
local lastCastName = nil
local lastSentSpellID = nil
local lastSentName = nil
local lastSentTime = 0
local lastCastStartTime = 0
local lastActionPressSpellID = nil
local lastActionPressName = nil
local lastActionPressTime = 0
local activeSealGraceUntil = 0
local combatTrackedSealUntil = 0
local lastConfirmedSealUntil = 0
local observedSealDuration = 30.0
local lastKnownSealMatchedAt = 0
local lastKnownSealExp = 0
local hadLiveSealBeforeJudgement = false
local sealConsumedByJudgement = nil
local pendingJudgementVerifyAt = 0
local tocVersion = GetBuildInfo and select(4, SafeCall(GetBuildInfo)) or nil
local judgementRequiresSeal = (type(tocVersion) == "number" and tocVersion >= 20000 and tocVersion < 30000) and true or nil
local cachedPaladinSeals = nil
local cachedJudgementSpell = nil
local activeSealIsCrusader = false
local lastRecommendedSealTime = 0
local lastRecommendedSealID = nil
local trackedPaladinCDs = {}
local lastPaladinCDCount = 0

local PALADIN_SEAL_SPELLS = {
    [864] = true, [20154] = true, [21084] = true, [20287] = true, [20288] = true, [20289] = true, [20290] = true,
    [20291] = true, [20292] = true, [20293] = true, [27155] = true, -- Seal of Righteousness
    [20375] = true, [20915] = true, [20918] = true, [20919] = true, [20920] = true, [27170] = true, -- Seal of Command
    [20165] = true, [20356] = true, [20357] = true, [27166] = true, -- Seal of Wisdom
    [21082] = true, [20162] = true, [20305] = true, [20306] = true, [20307] = true, [20308] = true, [20309] = true, [27158] = true, -- Seal of the Crusader
    [20166] = true, [20332] = true, [20333] = true, [20334] = true, [27160] = true, -- Seal of Light
    [20164] = true, [10324] = true, [10325] = true, [10326] = true, -- Seal of Justice
    [31801] = true, [53736] = true, [348704] = true, -- Seal of Vengeance / Truth
    [31892] = true, [53720] = true, -- Seal of Blood / Corruption / Martyr
}

local CRUSADER_SEAL_IDS = {
    [21082] = true, [20162] = true, [20305] = true, [20306] = true,
    [20307] = true, [20308] = true, [20309] = true, [27158] = true,
}

local function IsCrusaderSeal(name, sid)
    if sid and CRUSADER_SEAL_IDS[sid] then return true end
    if type(name) == "string" and name ~= "" then
        local low = string.lower(name)
        if low:find("judgement", 1, true) or low:find("judgment", 1, true) or low:find("giudizio", 1, true)
            or low:find("strike", 1, true) or low:find("assalto", 1, true)
        then
            return false
        end
        if (low:find("seal of", 1, true) or low:find("sigillo", 1, true) or low:find("siegel", 1, true)
            or low:find("sello", 1, true) or low:find("sceau", 1, true))
            and (low:find("crusader", 1, true) or low:find("crociato", 1, true)
                or low:find("kreuzfahrer", 1, true) or low:find("cruzado", 1, true) or low:find("crois", 1, true))
        then
            return true
        end
    end
    return false
end

local function IsPaladinSealSpellOrBuff(name, sid, extraIDs, extraNames, icon, extraIcons)
    if sid == 25780 then return false end
    if type(name) == "string" and name ~= "" then
        local low = string.lower(name)
        if low:find("righteous fury", 1, true)
            or low:find("furia virtuosa", 1, true)
            or low:find("furia retta", 1, true)
            or low:find("blessing", 1, true)
            or low:find("benedizione", 1, true)
            or low:find("judgement", 1, true)
            or low:find("judgment", 1, true)
            or low:find("giudizio", 1, true)
            or low:find("sacred shield", 1, true)
            or low:find("scudo sacro", 1, true)
        then
            return false
        end
        if extraNames and extraNames[low] then
            return true
        end
        if low:find("seal of", 1, true)
            or low:find("sigillo", 1, true)
            or low:find("siegel ", 1, true)
            or low:find("sello ", 1, true)
            or low:find("sceau ", 1, true)
            or low:find("печать ", 1, true)
        then
            return true
        end
    end
    if sid and (PALADIN_SEAL_SPELLS[sid] or (extraIDs and extraIDs[sid])) then
        return true
    end
    if icon and extraIcons and extraIcons[icon] then
        return true
    end
    if type(icon) == "string" then
        local lowIcon = string.lower(icon)
        if lowIcon:find("ability_thunderbolt", 1, true)
            or lowIcon:find("righteousnessaura", 1, true)
            or lowIcon:find("sealof", 1, true)
        then
            return true
        end
    end
    return false
end

local function IsJudgementSpell(name, sid)
    if sid == 20271 or sid == 53408 or sid == 53407 or sid == 440677 or sid == 20473 then
        if sid == 20473 then return false end
        return true
    end
    if type(name) == "string" and name ~= "" then
        local low = string.lower(name)
        if low:find("judgement", 1, true) or low:find("judgment", 1, true)
            or low:find("giudizio", 1, true) or low:find("richturteil", 1, true)
            or low:find("sentencia", 1, true) or low:find("jugement", 1, true)
        then
            return true
        end
    end
    return false
end

local lastSealDebug = {}

local function IsPaladinSealActive(knownSeals)
    local now = (GetTime and SafeCall(GetTime)) or 0
    if type(now) ~= "number" then now = 0 end

    local extraIDs, extraNames, extraIcons = {}, {}, {}
    if type(knownSeals) == "table" then
        for _, sid in ipairs(knownSeals) do
            if type(sid) == "number" then
                extraIDs[sid] = true
                local sName = GetSpellNameCompat(sid)
                if sName and sName ~= "" then
                    extraNames[string.lower(sName)] = true
                end
                local sTex = GetSpellTextureCompat(sid)
                if sTex and sTex ~= "" then
                    extraIcons[sTex] = true
                end
            end
        end
    end

    local matchedLive = false
    local matchedCrusader = false
    local matchedExp = 0
    local matchedDur = 0
    local totalSlots = 0
    local readableSlots = 0
    local hadAuraError = false
    local anySealSecret = false

    -- 1. Try direct C_UnitAuras.GetPlayerAuraBySpellID first (works cleanly on modern 1.60.1)
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local checkSet = {}
        for sid in pairs(extraIDs) do checkSet[sid] = true end
        for sid in pairs(PALADIN_SEAL_SPELLS) do checkSet[sid] = true end
        for sid in pairs(checkSet) do
            local sec = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret and SafeCall(C_Secrets.ShouldSpellAuraBeSecret, sid)
            if sec == true then
                anySealSecret = true
            else
                local aura = SafeCall(C_UnitAuras.GetPlayerAuraBySpellID, sid)
                if type(aura) == "table" then
                    matchedLive = true
                    local okExp, expT, durT = pcall(function()
                        local ex = IsAccessible(aura.expirationTime) and tonumber(aura.expirationTime) or 0
                        local du = IsAccessible(aura.duration) and tonumber(aura.duration) or 0
                        return ex, du
                    end)
                    if okExp then
                        if type(expT) == "number" and expT > 0 then matchedExp = expT end
                        if type(durT) == "number" and durT > 0 then matchedDur = durT end
                    end
                    break
                end
            end
        end
    end

    -- 2. Scan player buff list via C_UnitAuras.GetAuraDataByIndex (preferred) or UnitBuff fallback
    if not matchedLive then
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            for i = 1, 40 do
                local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
                if not ok then
                    hadAuraError = true
                    break
                end
                if not aura then break end
                totalSlots = totalSlots + 1
                if type(aura) == "table" then
                    local okRead, aName, aSid, aIcon, aExp, aDur = pcall(function()
                        local n = IsAccessible(aura.name) and aura.name or nil
                        local s = IsAccessible(aura.spellId) and aura.spellId or nil
                        local ic = IsAccessible(aura.icon) and aura.icon or nil
                        local ex = IsAccessible(aura.expirationTime) and tonumber(aura.expirationTime) or 0
                        local du = IsAccessible(aura.duration) and tonumber(aura.duration) or 0
                        return n, s, ic, ex, du
                    end)
                    if not okRead then
                        hadAuraError = true
                        break
                    end
                    if aName or aSid or aIcon then
                        readableSlots = readableSlots + 1
                        if IsPaladinSealSpellOrBuff(aName, aSid, extraIDs, extraNames, aIcon, extraIcons) then
                            matchedLive = true
                            matchedCrusader = IsCrusaderSeal(aName, aSid)
                            matchedExp = (type(aExp) == "number" and aExp > 0) and aExp or 0
                            matchedDur = (type(aDur) == "number" and aDur > 0) and aDur or 0
                            break
                        end
                    end
                end
            end
        elseif UnitBuff then
            for i = 1, 40 do
                local ok, bName, _, bIcon, _, bDur, bExp, _, _, _, bSid = pcall(UnitBuff, "player", i)
                if not ok then
                    hadAuraError = true
                    break
                end
                if bName == nil and bSid == nil and bIcon == nil then
                    break
                end
                totalSlots = totalSlots + 1
                local n = IsAccessible(bName) and bName or nil
                local s = IsAccessible(bSid) and bSid or nil
                local ic = IsAccessible(bIcon) and bIcon or nil
                local ex = (IsAccessible(bExp) and tonumber(bExp)) or 0
                local du = (IsAccessible(bDur) and tonumber(bDur)) or 0
                if n or s or ic then
                    readableSlots = readableSlots + 1
                    if IsPaladinSealSpellOrBuff(n, s, extraIDs, extraNames, ic, extraIcons) then
                        matchedLive = true
                        matchedCrusader = IsCrusaderSeal(n, s)
                        matchedExp = (ex > 0) and ex or 0
                        matchedDur = (du > 0) and du or 0
                        break
                    end
                end
            end
        end
    end

    local globalSecret = (C_Secrets and C_Secrets.ShouldAurasBeSecret and SafeCall(C_Secrets.ShouldAurasBeSecret)) == true
    local aurasRestricted = (globalSecret == true) or hadAuraError or anySealSecret or (totalSlots > 0 and readableSlots < totalSlots)

    lastSealDebug.aurasRestricted = aurasRestricted
    lastSealDebug.anySealSecret = anySealSecret
    lastSealDebug.totalSlots = totalSlots
    lastSealDebug.readableSlots = readableSlots
    lastSealDebug.matchedLive = matchedLive

    if matchedLive then
        lastKnownSealMatchedAt = now
        lastKnownSealExp = matchedExp or 0
        activeSealIsCrusader = matchedCrusader
        if matchedDur >= 60 then
            observedSealDuration = matchedDur
        elseif matchedDur == 0 and matchedExp == 0 then
            observedSealDuration = math.max(observedSealDuration, 1800.0)
        elseif matchedDur > 15 then
            observedSealDuration = matchedDur
        end
        lastConfirmedSealUntil = (matchedExp > now) and matchedExp or (now + observedSealDuration)
        combatTrackedSealUntil = math.max(combatTrackedSealUntil, lastConfirmedSealUntil)
        if pendingJudgementVerifyAt > 0 and now >= pendingJudgementVerifyAt then
            -- Seal stayed active well after Judgement -> Judgement does NOT consume Seals on this build
            sealConsumedByJudgement = false
            pendingJudgementVerifyAt = 0
            hadLiveSealBeforeJudgement = false
        end
        return true, activeSealIsCrusader
    end

    -- Empirically learn whether Judgement requires an active Seal on this client (TBC/Classic = true, WotLK+ = false)
    local jSpell = cachedJudgementSpell
    if not aurasRestricted and jSpell then
        local jUsable, jNoMana = IsSpellUsableCompat(jSpell)
        if jUsable == false and not jNoMana then
            judgementRequiresSeal = true
        elseif jUsable == true and sealConsumedByJudgement ~= false then
            -- Only mark false if we aren't inside post-cast grace of a freshly cast Seal
            if activeSealGraceUntil <= now then
                judgementRequiresSeal = false
            end
        end
    end

    if aurasRestricted then
        -- In TBC/Classic combat, Blizzard's Judgement usability tells us in real time whether a Seal is active even when auras are secret
        if judgementRequiresSeal == true and jSpell then
            local jUsable, jNoMana = IsSpellUsableCompat(jSpell)
            if jUsable == true or jNoMana == true then
                combatTrackedSealUntil = math.max(combatTrackedSealUntil, now + math.min(observedSealDuration, 30.0))
                return true, activeSealIsCrusader
            elseif jUsable == false and not jNoMana and activeSealGraceUntil <= now then
                combatTrackedSealUntil = 0
                lastConfirmedSealUntil = 0
                activeSealIsCrusader = false
                return false, false
            end
        end
        local trackedActive = (combatTrackedSealUntil > now) or (lastConfirmedSealUntil > now) or (activeSealGraceUntil > now)
        if not trackedActive then
            activeSealIsCrusader = false
        end
        return trackedActive, (trackedActive and activeSealIsCrusader or false)
    end

    -- Auras are readable and no Seal buff was found:
    if pendingJudgementVerifyAt > 0 and now >= pendingJudgementVerifyAt then
        -- Only infer Judgement-consumes-Seal if the Seal wasn't already expiring naturally (< 1.5s left)
        if hadLiveSealBeforeJudgement and sealConsumedByJudgement ~= false and (lastKnownSealExp == 0 or (lastKnownSealExp - now) > 1.5) then
            sealConsumedByJudgement = true
        end
        pendingJudgementVerifyAt = 0
        hadLiveSealBeforeJudgement = false
    end
    local graceActive = (activeSealGraceUntil > now)
    if not graceActive then
        activeSealIsCrusader = false
    end
    return graceActive, (graceActive and activeSealIsCrusader or false)
end

local function ResolvePaladinSealSpells()
    local sealRighteous = FindBestSpellInRanks({ 864, 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293, 27155 }, { "Seal of Righteousness", "Sigillo dell'Integrità", "Sigillo d'Integrità", "Sigillo della Rettitudine", "Sigillo di Rettitudine" })
    local sealFury      = FindBestSpellInRanks({}, { "Seal of Fury", "Sigillo della Furia", "Sigillo di Furia" })
    local sealCommand   = FindBestSpellInRanks({ 20375, 20915, 20918, 20919, 20920, 27170 }, { "Seal of Command", "Sigillo del Comando" })
    local sealVengeance = FindBestSpellInRanks({ 31801, 53736, 348704, 31892, 53720 }, { "Seal of Vengeance", "Seal of Truth", "Seal of Corruption", "Seal of Blood", "Seal of the Martyr" })
    local sealWisdom    = FindBestSpellInRanks({ 20165, 20356, 20357, 27166 }, { "Seal of Wisdom", "Sigillo della Saggezza" })
    local sealCrusader  = FindBestSpellInRanks({ 21082, 20162, 20305, 20306, 20307, 20308, 20309, 27158 }, { "Seal of the Crusader", "Sigillo del Crociato" })
    cachedPaladinSeals = { sealRighteous, sealFury, sealCommand, sealVengeance, sealWisdom, sealCrusader }
    cachedJudgementSpell = FindBestSpellInRanks({ 20271, 53408, 53407, 440677 }, { "Judgement", "Judgement of Light", "Judgement of Wisdom", "Giudizio", "Giudizio della Luce", "Giudizio della Saggezza" })
    return sealRighteous, sealFury, sealCommand, sealVengeance, sealWisdom, sealCrusader, cachedJudgementSpell
end

local function SyncPaladinSealPassive()
    local _, pCls = UnitClass and SafeCall(UnitClass, "player")
    if pCls ~= "PALADIN" then return end
    if not cachedPaladinSeals then
        ResolvePaladinSealSpells()
    end
    IsPaladinSealActive(cachedPaladinSeals)
end

local PALADIN_JOTC_DEBUFFS = {
    "Judgement of the Crusader", "Judgment of the Crusader", "Giudizio del Crociato",
    21183, 20188, 20300, 20301, 20302, 20303, 27159,
}

local ECHO_AURA_SPELLS = {
    "Echo of Command", "Echo of Righteousness", "Echo of Fury", "Echo of Justice",
    1311703, 1311704, 1311701, 1311705,
}

local ROTATION_CONDITIONS = {
    { id = "always",                label = "Sempre (su ricarica)",            desc = "Consiglia la spell appena e pronta." },
    { id = "usable_proc",           label = "Solo su Proc / Attivabile",       desc = "Mostra solo quando la spell e usabile/proccata (Overpower, Revenge, Victory Rush, Riposte, Mongoose Bite)." },
    { id = "target_debuff_missing", label = "Se Debuff assente (Target)",      desc = "Consiglia solo se il bersaglio non ha questo DoT o debuff attivo." },
    { id = "self_buff_missing",     label = "Se Buff assente (Su di me)",      desc = "Consiglia solo se non hai questo buff attivo su di te." },
    { id = "opener_crusader",       label = "Opener Crociato (>=35% HP)",      desc = "Paladino: attiva Crociato se il target ha >=35% HP, non ha Giudizio del Crociato e Giudizio e pronto." },
    { id = "crusader_judge",        label = "Solo con Crociato attivo",        desc = "Paladino: scarica Giudizio subito finche Sigillo del Crociato e attivo e il debuff manca." },
    { id = "no_seal",               label = "Se nessun Sigillo attivo",        desc = "Paladino: attiva questo Sigillo quando non hai alcun Sigillo attivo." },
    { id = "unsealed_3_stacks",     label = "Twist a 3 Echo (Unsealed Wrath)", desc = "Paladino Retri: cambia Sigillo a 3 stack Echo per scaricare Unsealed Wrath." },
    { id = "target_hp_lt_20",       label = "Execute (Target <= 20% HP)",      desc = "Mostra solo quando il nemico ha <= 20% HP." },
    { id = "target_hp_lt_35",       label = "Target <= 35% HP",                desc = "Mostra solo quando il nemico ha <= 35% HP." },
    { id = "target_hp_gt_35",       label = "Target >= 35% HP",                desc = "Mostra solo su nemici con >= 35% HP." },
    { id = "self_hp_lt_65",         label = "Difesa / Cura (Mia HP < 65%)",    desc = "Mostra solo quando la tua salute scende sotto il 65%." },
    { id = "cp_gte_4",              label = "Finisher (>= 4 Punti Combo)",     desc = "Mostra con almeno 4 Punti Combo (o >=2 se target <=20% HP)." },
    { id = "cp_gte_1",              label = "Almeno 1 Punto Combo",            desc = "Mostra con almeno 1 Punto Combo (Slice and Dice, Savage Roar)." },
    { id = "power_gt_50",           label = "Scarica Risorsa (>= 50)",         desc = "Mostra solo con almeno 50 Rabbia/Energia." },
    { id = "mana_gt_25",            label = "Solo se Mana >= 25%",             desc = "Consiglia solo se il mana e almeno al 25%." },
    { id = "demon_undead",          label = "Solo vs Non Morti / Demoni",      desc = "Mostra solo contro bersagli Non Morti o Demoni (Exorcism)." },
    { id = "in_combat",             label = "Solo in Combattimento",           desc = "Consiglia appena sei in combat (anche senza target)." },
}

local function HasTalentForCtx(ctx, ...)
    if FP.HasPlayerTalent then
        return FP:HasPlayerTalent(...) ~= false
    end
    local t = ctx and ctx.talents
    if type(t) ~= "table" then return false end
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        if type(name) == "string" and name ~= "" then
            local low = string.lower(name)
            if t[low] and t[low] > 0 then return true end
            for k, r in pairs(t) do
                if r > 0 and k:find(low, 1, true) then return true end
            end
        end
    end
    return false
end

local function DetectSpecProfile(ctx)
    local cls = ctx.classTag
    local p = { classTag = cls, sub = "DEFAULT", label = cls or "Class" }
    if cls == "PALADIN" then
        local protPts = (ctx.tabs and ctx.tabs[2]) or 0
        local retPts  = (ctx.tabs and ctx.tabs[3]) or 0
        local hasProtTalent = HasTalentForCtx(ctx, "holy shield", "ardent defender", "improved righteous fury", "shieldsworn", "iron creed", "avenger's shield", "avengers shield", "hammer of the righteous", "shield of righteousness", "blessing of sanctuary")
        local isRetLean = (ctx.tabIdx == 3) or (retPts > protPts and ctx.role ~= "TANK" and not hasProtTalent)
        local isProt = (ctx.role == "TANK") or (ctx.tabIdx == 2) or hasProtTalent or (ctx.isShieldEquipped == true and not isRetLean)
        local isRet  = (not isProt) and ((ctx.tabIdx == 3) or isRetLean or HasTalentForCtx(ctx, "seal of command", "unsealed wrath", "sacred arbiter", "crusader strike", "divine storm", "vengeance", "conviction"))
        local isHoly = (not isProt) and (not isRet) and ((ctx.tabIdx == 1) or HasTalentForCtx(ctx, "holy shock", "light's vigil", "oath of light", "illumination", "divine favor"))
        p.isProt, p.isRet, p.isHoly = isProt, isRet, isHoly
        p.sub = isProt and "PROT" or (isRet and "RET" or (isHoly and "HOLY" or "RET"))
    elseif cls == "WARRIOR" then
        local protPts = (ctx.tabs and ctx.tabs[3]) or 0
        local armsPts = (ctx.tabs and ctx.tabs[1]) or 0
        local isProt = (ctx.role == "TANK") or (ctx.tabIdx == 3) or HasTalentForCtx(ctx, "shield slam", "vanguard", "bastion", "devastate", "shockwave", "vigilance") or (ctx.isShieldEquipped and protPts >= armsPts)
        local isFury = (not isProt) and ((ctx.tabIdx == 2) or HasTalentForCtx(ctx, "bloodthirst", "bloodsurge", "titan's grip", "death wish"))
        p.isProt, p.isFury, p.isArms = isProt, isFury, (not isProt and not isFury)
        p.hasSlamTalent = HasTalentForCtx(ctx, "improved slam", "bloodsurge")
        p.sub = isProt and "PROT" or (isFury and "FURY" or "ARMS")
    elseif cls == "MAGE" then
        local isArcane = ((ctx.tabIdx == 1) or HasTalentForCtx(ctx, "arcane blast", "arcane wrath", "arcane power", "missile barrage"))
        local isFire   = (not isArcane) and ((ctx.tabIdx == 2) or HasTalentForCtx(ctx, "pyroblast", "hot streak", "heating up", "living bomb", "ignite", "combustion", "improved scorch"))
        p.isArcane, p.isFire, p.isFrost = isArcane, isFire, (not isArcane and not isFire)
        p.sub = isArcane and "ARCANE" or (isFire and "FIRE" or "FROST")
    elseif cls == "ROGUE" then
        local isAssassination = (ctx.tabIdx == 1) or HasTalentForCtx(ctx, "mutilate", "venom", "cut to the chase")
        local isSubtlety      = (not isAssassination) and ((ctx.tabIdx == 3) or HasTalentForCtx(ctx, "death mark", "hemorrhage", "boot knife", "premeditation"))
        p.isAssassination, p.isSubtlety, p.isCombat = isAssassination, isSubtlety, (not isAssassination and not isSubtlety)
        p.sub = isAssassination and "ASSASSINATION" or (isSubtlety and "SUBTLETY" or "COMBAT")
    elseif cls == "WARLOCK" then
        local isDestro = (ctx.tabIdx == 3) or HasTalentForCtx(ctx, "conflagrate", "chaos bolt", "shadowburn", "ruin", "backlash")
        local isDemo   = (not isDestro) and ((ctx.tabIdx == 2) or HasTalentForCtx(ctx, "soul link", "felguard", "demonic sacrifice"))
        p.isDestro, p.isDemo, p.isAff = isDestro, isDemo, (not isDestro and not isDemo)
        p.sub = isDestro and "DESTRO" or (isDemo and "DEMO" or "AFF")
    elseif cls == "PRIEST" then
        local isShadow = (ctx.tabIdx == 3) or HasTalentForCtx(ctx, "shadowform", "mind flay", "vampiric touch", "devouring contagion") or UnitHasAuraNamed("player", { "Shadowform", "Forma d'Ombra" })
        local isDisc   = (not isShadow) and ((ctx.tabIdx == 1) or HasTalentForCtx(ctx, "penance", "power infusion", "inner focus"))
        p.isShadow, p.isDisc, p.isHoly = isShadow, isDisc, (not isShadow and not isDisc)
        p.sub = isShadow and "SHADOW" or (isDisc and "DISC" or "HOLY")
    elseif cls == "HUNTER" then
        local isSurvival = (ctx.tabIdx == 3) or HasTalentForCtx(ctx, "lacerate", "lacerating strikes", "expose prey", "strider kick", "wyvern sting", "savage strikes")
        local isMM       = (not isSurvival) and ((ctx.tabIdx == 2) or HasTalentForCtx(ctx, "sniper shot", "lone wolf", "trueshot aura", "chimera shot"))
        p.isSurvival, p.isMM, p.isBM = isSurvival, isMM, (not isSurvival and not isMM)
        p.sub = isSurvival and "SURVIVAL" or (isMM and "MM" or "BM")
    elseif cls == "DRUID" then
        local isFeral   = (ctx.tabIdx == 2) or HasTalentForCtx(ctx, "primal bite", "feral charge", "shifting power", "leader of the pack", "mangle")
        local isBalance = (not isFeral) and ((ctx.tabIdx == 1) or HasTalentForCtx(ctx, "moonkin form", "eclipse", "insect swarm", "starfall"))
        p.isFeral, p.isBalance, p.isResto = isFeral, isBalance, (not isFeral and not isBalance)
        p.sub = isFeral and "FERAL" or (isBalance and "BALANCE" or "RESTO")
    elseif cls == "SHAMAN" then
        local isEnh = (ctx.tabIdx == 2) or ((ctx.tabs and (ctx.tabs[2] or 0) >= 11)) or HasTalentForCtx(ctx, "flurry", "thundering strikes", "stormstrike", "maelstrom weapon", "dual wield")
        p.isEnhancement, p.isEle = isEnh, (not isEnh)
        p.sub = isEnh and "ENH" or "ELE"
    end
    return p
end

local function GetCustomRotationsDB()
    if type(NexKitCharDB) ~= "table" then NexKitCharDB = {} end
    if type(NexKitCharDB.customRotations) ~= "table" then
        NexKitCharDB.customRotations = {}
    end
    return NexKitCharDB.customRotations
end

local function GetSpecProfileKey(ctx)
    ctx = ctx or GetPlayerCombatContext()
    return (ctx.classTag or "UNKNOWN") .. "_" .. tostring(ctx.tabIdx or 1)
end

local function GetSpecDisplayName(ctx)
    ctx = ctx or GetPlayerCombatContext()
    local specProfile = DetectSpecProfile(ctx)
    local tabName = nil
    if FP.ReadTalentTabCompat then
        tabName = FP.ReadTalentTabCompat(ctx.tabIdx or 1)
    elseif GetTalentTabInfo then
        tabName = SafeCall(GetTalentTabInfo, ctx.tabIdx or 1)
    end
    local pts = ctx.ptsStr and (" (" .. ctx.ptsStr .. ")") or ""
    if IsAccessible(tabName) and tabName ~= "" then
        return tostring(ctx.classTag) .. " - " .. tostring(tabName) .. pts
    end
    return tostring(ctx.classTag) .. " - " .. tostring(specProfile.sub) .. pts
end

local function ResolveStepSpellID(step)
    if type(step) ~= "table" then return nil end
    if not spellbookLoaded then RebuildSpellbookCache() end
    local sName = step.spellName
    if type(sName) == "string" and sName ~= "" then
        local low = string.lower(sName)
        local found = spellbookByName[low]
        if type(found) == "number" then
            return found
        end
        if found == true and step.spellID then
            return step.spellID
        end
        local subFound = FindBestSpellInRanks({}, { sName })
        if subFound then return subFound end
    end
    if type(step.spellID) == "number" then
        if IsSpellKnownCompat(step.spellID) then
            return step.spellID
        end
        local idName = GetSpellNameCompat(step.spellID)
        if idName and idName ~= "" then
            local found = spellbookByName[string.lower(idName)]
            if type(found) == "number" then return found end
        end
    end
    return nil
end

local function GetKnownActiveSpells()
    if not spellbookLoaded then RebuildSpellbookCache() end
    local out, seen = {}, {}
    for _, sid in pairs(spellbookByName) do
        if type(sid) == "number" and not seen[sid] and not (FP.IsSpellPassive and FP.IsSpellPassive(sid)) then
            seen[sid] = true
            local name = GetSpellNameCompat(sid)
            if name and name ~= "" then
                out[#out + 1] = {
                    spellID = sid,
                    name    = name,
                    icon    = GetSpellTextureCompat(sid) or "Interface\\Icons\\INV_Misc_QuestionMark",
                }
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function EvaluateCustomRotation(profile, ctx, canAttack, AddCandidate)
    local isPaladin = (ctx.classTag == "PALADIN")
    local activeSeal, isCrusaderSeal, hasJotC, jRem, hasEcho3, addedSealThisPass = false, false, false, 99, false, false
    if isPaladin then
        local _, _, _, _, _, _, judgement = ResolvePaladinSealSpells()
        activeSeal, isCrusaderSeal = IsPaladinSealActive(cachedPaladinSeals)
        hasJotC = canAttack and UnitHasDebuffNamed("target", PALADIN_JOTC_DEBUFFS)
        if judgement then
            local rawJRem, _, jReady = GetSpellCooldownCompat(judgement)
            jRem = (type(rawJRem) == "number" and rawJRem > 0) and rawJRem or ((jReady == false) and 8.0 or 0)
        end
        hasEcho3 = canAttack and UnitHasAuraNamed("player", ECHO_AURA_SPELLS, false, nil, 3)
    end

    local cType = canAttack and UnitCreatureType and SafeCall(UnitCreatureType, "target") or nil
    local isDemonOrUndead = IsAccessible(cType) and (cType == "Undead" or cType == "Non Morto" or cType == "Demon" or cType == "Demone")

    for _, step in ipairs(profile.steps or {}) do
        if step.enabled ~= false then
            local sid = ResolveStepSpellID(step)
            if sid then
                local cond = step.condition or "always"
                local sName = step.spellName or GetSpellNameCompat(sid) or "Spell"
                local pass, opts, badge = false, {}, step.badge or "CUSTOM"

                if cond == "always" then
                    pass = canAttack
                elseif cond == "usable_proc" then
                    pass = canAttack
                    opts.requireUsable = true
                elseif cond == "target_debuff_missing" then
                    pass = canAttack and not UnitHasDebuffNamed("target", { sName, sid }, true, 1.5)
                elseif cond == "self_buff_missing" then
                    pass = (ctx.inCombat or canAttack) and not UnitHasAuraNamed("player", { sName, sid }, false, 1.5)
                    opts.noRangeCheck = true
                elseif cond == "opener_crusader" then
                    if not addedSealThisPass and not activeSeal and canAttack and not hasJotC and ctx.targetHp >= 35 and jRem <= 2.5 then
                        pass = true
                        opts.noRangeCheck = true
                        badge = "CROCIATO"
                        addedSealThisPass = true
                    end
                elseif cond == "crusader_judge" then
                    if canAttack and activeSeal and isCrusaderSeal and not hasJotC then
                        pass = true
                        badge = "GIUDIZIO"
                    end
                elseif cond == "no_seal" then
                    if not addedSealThisPass and ((not activeSeal) or (isCrusaderSeal and canAttack and (hasJotC or jRem > 2.5) and not IsCrusaderSeal(sName, sid))) then
                        pass = true
                        opts.noRangeCheck = true
                        badge = "SIGILLO"
                        addedSealThisPass = true
                    end
                elseif cond == "unsealed_3_stacks" then
                    if not addedSealThisPass and canAttack and activeSeal and not isCrusaderSeal and hasEcho3 then
                        pass = true
                        opts.noRangeCheck = true
                        badge = "UNSEAL"
                        addedSealThisPass = true
                    end
                elseif cond == "target_hp_lt_20" then
                    pass = canAttack and (ctx.targetHp <= 20)
                elseif cond == "target_hp_lt_35" then
                    pass = canAttack and (ctx.targetHp <= 35)
                elseif cond == "target_hp_gt_35" then
                    pass = canAttack and (ctx.targetHp >= 35)
                elseif cond == "self_hp_lt_65" then
                    pass = (ctx.inCombat or canAttack) and (ctx.selfHpPct < 0.65)
                    opts.noRangeCheck = true
                elseif cond == "cp_gte_4" then
                    pass = canAttack and (ctx.comboPoints >= 4 or (ctx.targetHp <= 20 and ctx.comboPoints >= 2))
                elseif cond == "cp_gte_1" then
                    pass = canAttack and (ctx.comboPoints >= 1) and not UnitHasAuraNamed("player", { sName, sid }, false, 1.5)
                    opts.noRangeCheck = true
                elseif cond == "power_gt_50" then
                    pass = canAttack and (ctx.power >= 50)
                elseif cond == "mana_gt_25" then
                    pass = canAttack and (ctx.powerPct >= 0.25)
                elseif cond == "demon_undead" then
                    pass = canAttack and isDemonOrUndead
                elseif cond == "in_combat" then
                    pass = ctx.inCombat or canAttack
                    opts.noRangeCheck = true
                end

                if pass then
                    AddCandidate(sid, badge, step.desc or sName, opts)
                end
            end
        end
    end
end

local BuildDefaultPresetSteps -- forward declaration

local function BuildRotation(ctx)
    local list = {}
    local cls = ctx.classTag

    local function AddCandidate(spellID, badge, reason, opts)
        if not spellID then return end
        opts = opts or {}
        local remaining, dur, isReady, durationObj, cdIsSecret = GetSpellCooldownCompat(spellID)
        local usable, noMana = IsSpellUsableCompat(spellID)
        if opts.requireUsable and (not usable or noMana) then
            return
        end
        local inRange = opts.noRangeCheck and 1 or IsSpellInRangeCompat(spellID, "target")
        local keybind = GetKeybindForSpell(spellID)
        local name = GetSpellNameCompat(spellID) or "Spell"
        local icon = GetSpellTextureCompat(spellID) or "Interface\\Icons\\INV_Misc_QuestionMark"

        -- Brief 0.65s post-cast bridge while cooldown/aura updates settle cleanly
        local now = (GetTime and SafeCall(GetTime)) or 0
        local wasJustCast = false
        if isReady and type(now) == "number" and (now - lastCastTime) < 0.65 then
            if lastCastSpellID and lastCastSpellID == spellID then
                wasJustCast = true
            elseif lastCastName and name and (string.lower(lastCastName) == string.lower(name)) then
                wasJustCast = true
            end
        end

        local effReady = isReady and not wasJustCast
        local effRem = wasJustCast and math.max(remaining or 0, math.max(0.2, 0.65 - (now - lastCastTime))) or (remaining or 0)
        local effDur = wasJustCast and math.max(dur or 0, 1.5) or (dur or 0)

        list[#list + 1] = {
            spellID     = spellID,
            name        = name,
            icon        = icon,
            isReady     = effReady,
            remaining   = effRem,
            duration    = effDur,
            durationObj = durationObj,
            cdIsSecret  = cdIsSecret and true or false,
            usable      = usable,
            noMana      = noMana,
            inRange     = inRange,
            keybind     = keybind,
            badge       = badge or "NEXT",
            reason      = reason or "",
            wasJustCast = wasJustCast,
            order       = #list + 1,
        }
    end

    local canAttack = ctx.hasTarget and ctx.targetHostile and not ctx.targetDead
    local function HasTalent(...)
        return HasTalentForCtx(ctx, ...)
    end

    local customDB = GetCustomRotationsDB()
    local profileKey = GetSpecProfileKey(ctx)
    local customProfile = customDB[profileKey]
    if customProfile and customProfile.enabled == true and type(customProfile.steps) == "table" and #customProfile.steps > 0 then
        EvaluateCustomRotation(customProfile, ctx, canAttack, AddCandidate)
        -- Sort candidates using identical scoring below
        cls = "__CUSTOM_DONE__"
    end

    ---------------------------------------------------------------------------
    -- 1. PALADIN ROTATION (WoW Forever 1.60.1 + Classic/TBC/WotLK)
    ---------------------------------------------------------------------------
    if cls == "PALADIN" then
        local sp = DetectSpecProfile(ctx)
        local isProt, isRet, isHoly = sp.isProt, sp.isRet, sp.isHoly

        local sealRighteous, sealFury, sealCommand, sealVengeance, sealWisdom, sealCrusader, judgement = ResolvePaladinSealSpells()
        local activeSeal, isCrusaderSeal = IsPaladinSealActive(cachedPaladinSeals)

        local holyStrike       = FindBestSpellInRanks({ 680, 10332 }, { "Holy Strike", "Colpo Sacro", "Assalto Sacro" })
        local holyShield       = FindBestSpellInRanks({ 20925, 20927, 20928, 27179, 48952 }, { "Holy Shield", "Scudo Sacro" })
        local shieldRighteous  = FindBestSpellInRanks({ 53600, 61411 }, { "Shield of Righteousness", "Shield of the Righteous", "Scudo del Giusto" })
        local hammerRighteous  = FindBestSpellInRanks({ 53595 }, { "Hammer of the Righteous", "Martello del Giusto" })
        local avengersShield   = FindBestSpellInRanks({ 31935, 31589, 32699, 32700, 48827 }, { "Avenger's Shield", "Scudo del Vendicatore" })
        local crusaderStrike   = FindBestSpellInRanks({ 35395 }, { "Crusader Strike", "Assalto del Crociato" })
        local divineStorm      = FindBestSpellInRanks({ 53385 }, { "Divine Storm", "Tempesta Divina" })
        local consecrate       = FindBestSpellInRanks({ 26573, 20116, 20922, 20923, 20924, 27173, 48819 }, { "Consecration", "Consacrazione" })
        local hammerOfWrath    = FindBestSpellInRanks({ 24275, 24274, 24239, 27180, 48806 }, { "Hammer of Wrath", "Martello dell'Ira" })
        local exorcism         = FindBestSpellInRanks({ 879, 5614, 5615, 10312, 10313, 10314, 27138, 48801 }, { "Exorcism", "Esorcismo" })
        local hammerOfJustice  = FindBestSpellInRanks({ 853, 5588, 5589, 10308 }, { "Hammer of Justice", "Martello della Giustizia" })

        trackedPaladinCDs = {
            holyStrike, holyShield, shieldRighteous, hammerRighteous, avengersShield,
            crusaderStrike, divineStorm, judgement, consecrate, hammerOfWrath, exorcism, hammerOfJustice,
        }

        local preferredSeal = nil
        if isHoly then
            preferredSeal = (ctx.powerPct < 0.65 and sealWisdom) or sealRighteous or sealWisdom
        elseif isProt then
            preferredSeal = (ctx.role == "TANK" and sealFury) or sealRighteous or sealFury or sealVengeance or sealWisdom
        elseif isRet then
            if sealCommand and ctx.mainSpeed >= 2.9 then
                preferredSeal = sealCommand
            else
                preferredSeal = sealRighteous or sealCommand or sealVengeance or sealFury
            end
        else
            preferredSeal = sealRighteous or sealCommand or sealCrusader or sealFury
        end

        local hasJotC = canAttack and UnitHasDebuffNamed("target", PALADIN_JOTC_DEBUFFS)
        local jRem = 99
        if judgement then
            local rawJRem, _, jReady = GetSpellCooldownCompat(judgement)
            jRem = (type(rawJRem) == "number" and rawJRem > 0) and rawJRem or ((jReady == false) and 8.0 or 0)
        end

        local wantCrusaderOpener = (sealCrusader ~= nil) and (judgement ~= nil) and canAttack
            and (not hasJotC) and (ctx.targetHp >= 35)
            and (ctx.role ~= "TANK" or not isProt)
            and (not isHoly or ctx.role ~= "HEALER")
            and (jRem <= 2.5)

        if not activeSeal then
            if wantCrusaderOpener then
                AddCandidate(sealCrusader, "CROCIATO", "Sigillo del Crociato: giudica prima (+danno sacro)", { noRangeCheck = true })
            elseif preferredSeal then
                AddCandidate(preferredSeal, "SIGILLO", "Attiva il Sigillo per il combattimento", { noRangeCheck = true })
            end
        elseif isCrusaderSeal and canAttack and (hasJotC or jRem > 2.5) and preferredSeal and not IsCrusaderSeal(GetSpellNameCompat(preferredSeal), preferredSeal) then
            AddCandidate(preferredSeal, "SIGILLO", "Sostituisci Crociato con il Sigillo principale", { noRangeCheck = true })
        elseif not isCrusaderSeal and canAttack and isRet and (HasTalent("unsealed wrath") or UnitHasAuraNamed("player", ECHO_AURA_SPELLS)) then
            -- WoW Forever Unsealed Wrath: at 3 Echo stacks, swap to a different Seal to unleash all stored Echoes
            if UnitHasAuraNamed("player", ECHO_AURA_SPELLS, false, nil, 3) then
                local onCmd = UnitHasAuraNamed("player", { "Echo of Command", 1311703 }, false, nil, 1)
                local twistSeal = onCmd and (sealRighteous or sealFury) or (sealCommand or sealFury or sealRighteous)
                if twistSeal and twistSeal ~= activeSeal then
                    AddCandidate(twistSeal, "UNSEAL", "Unsealed Wrath (3 Echo!): cambia Sigillo per esplodere!", { noRangeCheck = true })
                end
            end
        end

        local judgementAdded = false
        local function AddJudgement(reason)
            if judgementAdded or not judgement or not canAttack then return end
            local jUsable = IsSpellUsableCompat(judgement)
            if activeSeal or jUsable then
                judgementAdded = true
                AddCandidate(judgement, "GIUDIZIO", reason)
            end
        end

        local hasArtOfWar = UnitHasAuraNamed("player", { "The Art of War", "L'Arte della Guerra" })
        local cType = canAttack and UnitCreatureType and SafeCall(UnitCreatureType, "target") or nil
        local isDemonOrUndead = IsAccessible(cType) and (cType == "Undead" or cType == "Non Morto" or cType == "Demon" or cType == "Demone")

        if isProt then
            if holyShield and ctx.isShieldEquipped and not UnitHasAuraNamed("player", { "Holy Shield", "Scudo Sacro", 20925, 20927, 20928, 27179, 48952 }) then
                AddCandidate(holyShield, "DIFESA", "Holy Shield: Parata & minaccia sacra", { noRangeCheck = true })
            end
            if activeSeal and isCrusaderSeal and not hasJotC then
                AddJudgement("Giudizio del Crociato: applica +danno sacro prima degli attacchi")
            end
            if avengersShield and canAttack then
                AddCandidate(avengersShield, "PULL/BURST", "Scudo del Vendicatore: Danno sacro a rimbalzo")
            end
            if hammerOfWrath and canAttack and ctx.targetHp <= 20 then
                AddCandidate(hammerOfWrath, "ESECUZIONE", "Hammer of Wrath: Bersaglio < 20% salute")
            end
            if shieldRighteous and canAttack and ctx.isShieldEquipped then
                AddCandidate(shieldRighteous, "MINACCIA", "Shield of Righteousness: Danno/Minaccia con scudo")
            end
            AddJudgement("Judgement: Scarica il sigillo sul bersaglio")
            if holyStrike and canAttack then
                AddCandidate(holyStrike, "STRIKE", "Holy Strike: Colpo sacro principale (Shieldsworn / Iron Creed)")
            end
            if crusaderStrike and canAttack then
                AddCandidate(crusaderStrike, "STRIKE", "Crusader Strike: Colpo fisico/sacro")
            end
            if hammerRighteous and canAttack then
                AddCandidate(hammerRighteous, "AOE", "Hammer of the Righteous: Colpo multiplo tank")
            end
            if consecrate and (ctx.inCombat or canAttack) and ctx.powerPct >= 0.25 then
                AddCandidate(consecrate, "AOE", "Consacrazione: Minaccia ad area sul terreno", { noRangeCheck = true })
            end
            if exorcism and canAttack and (isDemonOrUndead or hasArtOfWar) then
                AddCandidate(exorcism, "BURST", "Esorcismo: Danno sacro istantaneo")
            end
            if hammerOfJustice and canAttack then
                AddCandidate(hammerOfJustice, "STUN", "Martello della Giustizia")
            end
        elseif isRet then
            if hammerOfWrath and canAttack and ctx.targetHp <= 20 then
                AddCandidate(hammerOfWrath, "ESECUZIONE", "Hammer of Wrath: Esecuzione < 20%")
            end
            if activeSeal and isCrusaderSeal and not hasJotC then
                AddJudgement("Giudizio del Crociato: applica +danno sacro prima degli attacchi")
            end
            -- WoW Forever: Judgement does NOT consume Seals & deals strong burst; Holy Strike refreshes Judgement debuffs (Sacred Arbiter)
            AddJudgement("Judgement sul bersaglio")
            if holyStrike and canAttack then
                AddCandidate(holyStrike, "STRIKE", "Holy Strike: Colpo sacro & rinnova Giudizi")
            end
            if crusaderStrike and canAttack then
                AddCandidate(crusaderStrike, "STRIKE", "Crusader Strike su ricarica")
            end
            if divineStorm and canAttack then
                AddCandidate(divineStorm, "AOE", "Divine Storm: Danno sacro ad area")
            end
            if exorcism and canAttack and (isDemonOrUndead or hasArtOfWar) then
                AddCandidate(exorcism, "PROC", "Esorcismo")
            end
            if consecrate and (ctx.inCombat or canAttack) and ctx.powerPct >= 0.25 then
                AddCandidate(consecrate, "AOE", "Consacrazione", { noRangeCheck = true })
            end
            if hammerOfJustice and canAttack then
                AddCandidate(hammerOfJustice, "STUN", "Martello della Giustizia")
            end
        else
            local holyShock = FindBestSpellInRanks({ 20473, 20929, 20930, 27174, 48825 }, { "Holy Shock", "Folgore Sacra" })
            if activeSeal and isCrusaderSeal and not hasJotC then
                AddJudgement("Giudizio del Crociato: applica +danno sacro prima degli attacchi")
            end
            if holyShock and canAttack then AddCandidate(holyShock, "SHOCK", "Holy Shock istantaneo") end
            if holyStrike and canAttack then AddCandidate(holyStrike, "STRIKE", "Holy Strike: Colpo sacro") end
            AddJudgement("Giudizio")
            if consecrate and canAttack and ctx.powerPct >= 0.25 then AddCandidate(consecrate, "AOE", "Consacrazione", { noRangeCheck = true }) end
            if exorcism and canAttack and isDemonOrUndead then AddCandidate(exorcism, "BURST", "Esorcismo") end
        end

    ---------------------------------------------------------------------------
    -- 2. WARRIOR ROTATION (WoW Forever: Arms + Bloodthrill/Slam, Fury, Prot Sunderx5)
    ---------------------------------------------------------------------------
    elseif cls == "WARRIOR" then
        local sp = DetectSpecProfile(ctx)
        local isProt, isFury, hasSlamTalent = sp.isProt, sp.isFury, sp.hasSlamTalent

        local battleShout    = FindBestSpellInRanks({ 6673, 5242, 6192, 11549, 11550, 11551, 25289, 2048, 47436 }, { "Battle Shout", "Urlo di Battaglia" })
        local execute        = FindBestSpellInRanks({ 5308, 20658, 20660, 20661, 20662, 25236, 47471 }, { "Execute", "Esecuzione" })
        local shieldSlam     = FindBestSpellInRanks({ 23922, 23923, 23924, 23925, 25258, 47488 }, { "Shield Slam", "Colpo di Scudo" })
        local revenge        = FindBestSpellInRanks({ 6572, 6574, 7379, 11600, 11601, 25288, 57823 }, { "Revenge", "Rivincita" })
        local devastate      = FindBestSpellInRanks({ 20243, 30016, 30022, 47498 }, { "Devastate", "Devastazione" })
        local shockwave      = FindBestSpellInRanks({ 46968, 12809 }, { "Shockwave", "Onda d'Urto", "Concussion Blow", "Colpo Stordente" })
        local thunderClap    = FindBestSpellInRanks({ 6343, 8198, 8204, 8205, 11580, 11581, 25264, 47502 }, { "Thunder Clap", "Tuono" })
        local demoShout      = FindBestSpellInRanks({ 1160, 6190, 11554, 11555, 11556, 25202, 25203, 47437 }, { "Demoralizing Shout", "Urlo Demoralizzante" })
        local shieldBlock    = FindBestSpellInRanks({ 2565 }, { "Shield Block", "Blocco con lo Scudo" })
        local sunder         = FindBestSpellInRanks({ 7386, 7405, 8380, 11596, 11597, 25225 }, { "Sunder Armor", "Fendi Armatura" })
        local mortalStrike   = FindBestSpellInRanks({ 12294, 21551, 21552, 21553, 25248, 30330, 47486 }, { "Mortal Strike", "Assalto Mortale" })
        local spearingStrike = FindBestSpellInRanks({}, { "Spearing Strike", "Colpo Perforante" })
        local overpower      = FindBestSpellInRanks({ 7384, 7887, 11584, 11585 }, { "Overpower", "Sopraffazione" })
        local bloodthirst    = FindBestSpellInRanks({ 23881, 23892, 23893, 23894, 25251, 30335 }, { "Bloodthirst", "Sete di Sangue" })
        local whirlwind      = FindBestSpellInRanks({ 1680 }, { "Whirlwind", "Turbine" })
        local victoryRush    = FindBestSpellInRanks({ 34428 }, { "Victory Rush", "Frenesia della Vittoria" })
        local rend           = FindBestSpellInRanks({ 772, 6546, 6547, 6548, 11572, 11573, 11574, 25208, 47465 }, { "Rend", "Lacerazione" })
        local slam           = FindBestSpellInRanks({ 1464, 8820, 11604, 11605, 25241, 25242, 47475 }, { "Slam", "Contusione" })
        local heroicStrike   = FindBestSpellInRanks({ 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286, 47450 }, { "Heroic Strike", "Assalto Eroico" })

        local cType = canAttack and UnitCreatureType and SafeCall(UnitCreatureType, "target") or nil
        local isSpearBonus = IsAccessible(cType) and (cType == "Giant" or cType == "Gigante" or cType == "Dragonkin" or cType == "Dragoide")

        if battleShout and ctx.inCombat and ctx.power >= 10 and not UnitHasAuraNamed("player", { "Battle Shout", "Commanding Shout", "Urlo di Battaglia" }) then
            AddCandidate(battleShout, "BUFF", "Battle Shout: +Attack Power", { noRangeCheck = true })
        end

        if canAttack and ctx.targetHp <= 20 and execute then
            AddCandidate(execute, "EXECUTE", "Execute: Bersaglio sotto al 20% salute!", { requireUsable = true })
        end

        if canAttack and victoryRush then
            AddCandidate(victoryRush, "PROC", "Victory Rush: Cura e danno gratuito", { requireUsable = true })
        end

        if isProt then
            if shieldBlock and ctx.inCombat and ctx.isShieldEquipped and not UnitHasAuraNamed("player", { "Shield Block", "Blocco con lo Scudo" }) then
                AddCandidate(shieldBlock, "DIFESA", "Shield Block: Attiva blocco garantito", { noRangeCheck = true })
            end
            if canAttack and shieldSlam and ctx.isShieldEquipped then
                AddCandidate(shieldSlam, "MINACCIA", "Shield Slam: Massima generazione minaccia")
            end
            if canAttack and revenge then
                AddCandidate(revenge, "PROC", "Revenge: Contrattacco ad alta minaccia", { requireUsable = true })
            end
            if canAttack and devastate then
                AddCandidate(devastate, "MINACCIA", "Devastate: Danno e Sunder Armor")
            elseif canAttack and sunder and not UnitHasDebuffNamed("target", { "Sunder Armor", "Fendi Armatura" }, false, 3.0, 5) then
                AddCandidate(sunder, "SUNDER", "Sunder Armor (fino a 5 stack): armatura & minaccia")
            end
            if canAttack and thunderClap then
                AddCandidate(thunderClap, "AOE", "Thunder Clap: Minaccia AoE & rallenta attacchi", { noRangeCheck = true })
            end
            if canAttack and demoShout and ctx.power >= 10 and ctx.targetHp >= 35 and not UnitHasDebuffNamed("target", { "Demoralizing Shout", "Urlo Demoralizzante" }, false, 3.0) then
                AddCandidate(demoShout, "MITIGAZIONE", "Demoralizing Shout: Riduci danno fisico nemico", { noRangeCheck = true })
            end
            if canAttack and shockwave then
                AddCandidate(shockwave, "STUN", "Stordimento / Controllo tank", { noRangeCheck = true })
            end
            if canAttack and spearingStrike then
                AddCandidate(spearingStrike, isSpearBonus and "SPEAR +" or "STRIKE", "Spearing Strike", { requireUsable = true })
            end
        elseif canAttack and isFury then
            if bloodthirst then AddCandidate(bloodthirst, "BURST", "Bloodthirst su ricarica") end
            if whirlwind then AddCandidate(whirlwind, "AOE", "Whirlwind su ricarica", { noRangeCheck = true, requireUsable = true }) end
            if overpower then AddCandidate(overpower, "PROC", "Overpower prima che scada", { requireUsable = true }) end
            if spearingStrike then AddCandidate(spearingStrike, isSpearBonus and "SPEAR +" or "STRIKE", "Spearing Strike", { requireUsable = true }) end
            if slam and UnitHasAuraNamed("player", { "Bloodsurge", "Slam!", "Ondata di Sangue" }) then
                AddCandidate(slam, "PROC", "Slam istantaneo (Bloodsurge)!")
            end
        elseif canAttack then
            if overpower then
                AddCandidate(overpower, "PROC", "Overpower: Schivata o proc Bloodthrill!", { requireUsable = true })
            end
            if mortalStrike then AddCandidate(mortalStrike, "BURST", "Mortal Strike su ricarica") end
            if rend and ctx.targetHp >= 30 and not UnitHasDebuffNamed("target", { "Rend", "Lacerazione" }, true, 0.5) then
                AddCandidate(rend, "DOT", "Rend: Sanguinamento & attiva Bloodthrill")
            end
            if spearingStrike and isSpearBonus then
                AddCandidate(spearingStrike, "SPEAR x2", "Spearing Strike bonus su Giganti/Dragoidi!", { requireUsable = true })
            elseif spearingStrike then
                AddCandidate(spearingStrike, "STRIKE", "Spearing Strike", { requireUsable = true })
            end
            if slam and (hasSlamTalent or UnitHasAuraNamed("player", { "Bloodsurge", "Slam!", "Ondata di Sangue" })) then
                AddCandidate(slam, "FILLER", "Slam (no swing reset con Improved Slam)")
            end
            if whirlwind then AddCandidate(whirlwind, "AOE", "Whirlwind", { noRangeCheck = true, requireUsable = true }) end
        end

        if canAttack and ctx.power >= 55 and heroicStrike then
            AddCandidate(heroicStrike, "RABBIA", "Heroic Strike: Scarica rabbia in eccesso")
        end

    ---------------------------------------------------------------------------
    -- 3. MAGE ROTATION (WoW Forever: Arcane Wrath + Heating Up, Winter's Chill x5 + CoC, Fire)
    ---------------------------------------------------------------------------
    elseif cls == "MAGE" then
        local sp = DetectSpecProfile(ctx)
        local isArcane, isFire = sp.isArcane, sp.isFire

        local arcaneBlast    = FindBestSpellInRanks({ 30451, 42894, 42896, 42897 }, { "Arcane Blast", "Detonazione Arcana" })
        local arcaneWrath    = FindBestSpellInRanks({}, { "Arcane Wrath", "Ira Arcana" })
        local arcaneBarrage  = FindBestSpellInRanks({ 44425, 44780, 44781 }, { "Arcane Barrage", "Sbarramento Arcano" })
        local arcaneMissiles = FindBestSpellInRanks({ 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345, 42846 }, { "Arcane Missiles", "Dardi Arcani" })
        local livingBomb     = FindBestSpellInRanks({ 44457, 55359, 55360 }, { "Living Bomb", "Bomba Vivente" })
        local pyroblast      = FindBestSpellInRanks({ 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809, 27132, 33938, 42891 }, { "Pyroblast", "Pirosfera" })
        local scorch         = FindBestSpellInRanks({ 2948, 8444, 8445, 8446, 10205, 10206, 10207, 27074, 42859 }, { "Scorch", "Bruciatura" })
        local frostfireBolt  = FindBestSpellInRanks({ 44614, 47610 }, { "Frostfire Bolt", "Dardo di Fuocogelo" })
        local fireball       = FindBestSpellInRanks({ 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306, 42833 }, { "Fireball", "Palla di Fuoco" })
        local fireBlast      = FindBestSpellInRanks({ 2136, 2137, 2138, 8412, 8413, 10197, 10199, 10200, 27079, 42873 }, { "Fire Blast", "Detonazione di Fuoco" })
        local iceBarrier     = FindBestSpellInRanks({ 11426, 13031, 13032, 13033, 27134, 43039 }, { "Ice Barrier", "Barriera di Ghiaccio" })
        local coneOfCold     = FindBestSpellInRanks({ 120, 8492, 10159, 10160, 10161, 27087, 42931 }, { "Cone of Cold", "Cono di Freddo" })
        local deepFreeze     = FindBestSpellInRanks({ 44572 }, { "Deep Freeze", "Congelamento Profondo" })
        local iceLance       = FindBestSpellInRanks({ 30455, 42913, 42914 }, { "Ice Lance", "Lancia di Ghiaccio" })
        local frostbolt      = FindBestSpellInRanks({ 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304, 42842 }, { "Frostbolt", "Dardo di Gelo" })

        if canAttack then
            if isArcane and (arcaneBlast or arcaneWrath) then
                if UnitHasAuraNamed("player", { "Missile Barrage", "Sbarramento di Dardi" }) and arcaneMissiles then
                    AddCandidate(arcaneMissiles, "PROC", "Arcane Missiles su Missile Barrage!")
                end
                if pyroblast and (UnitHasAuraNamed("player", { "Heating Up", "Riscaldamento" }, false, nil, 3) or UnitHasAuraNamed("player", { "Hot Streak", "Serie Positiva" })) then
                    AddCandidate(pyroblast, "PROC", "Pyroblast rapido (3x Heating Up)!")
                end
                if arcaneWrath and UnitHasAuraNamed("player", { "Arcane Blast", "Detonazione Arcana" }, false, nil, 3) then
                    AddCandidate(arcaneWrath, "BURST", "Arcane Wrath con stack Arcane Blast!")
                end
                if ctx.targetHp <= 18 and fireBlast then
                    AddCandidate(fireBlast, "FINISHER", "Fire Blast: Colpo istantaneo finale")
                end
                if arcaneBlast then AddCandidate(arcaneBlast, "NUKE", "Arcane Blast: accumula stack") end
                if arcaneWrath then AddCandidate(arcaneWrath, "BURST", "Arcane Wrath") end
                if arcaneBarrage then AddCandidate(arcaneBarrage, "INSTANT", "Arcane Barrage") end
                if fireball then AddCandidate(fireball, "FILLER", "Fireball") end
            elseif isFire and (fireball or frostfireBolt) then
                if (UnitHasAuraNamed("player", { "Hot Streak", "Serie Positiva" }) or UnitHasAuraNamed("player", { "Heating Up", "Riscaldamento" }, false, nil, 3)) and pyroblast then
                    AddCandidate(pyroblast, "PROC", "Pyroblast su Heating Up / Hot Streak!")
                end
                if ctx.targetHp <= 18 and fireBlast then
                    AddCandidate(fireBlast, "FINISHER", "Fire Blast: Colpo istantaneo finale")
                end
                if livingBomb and not UnitHasDebuffNamed("target", { "Living Bomb", "Bomba Vivente" }, true) then
                    AddCandidate(livingBomb, "DOT", "Living Bomb")
                end
                if scorch and HasTalent("improved scorch") and not UnitHasDebuffNamed("target", { "Improved Scorch", "Scorch", "Bruciatura" }, false, 3.0) then
                    AddCandidate(scorch, "DEBUFF", "Scorch: +Critico Fuoco")
                end
                if fireBlast then AddCandidate(fireBlast, "INSTANT", "Fire Blast") end
                if frostfireBolt and not fireball then
                    AddCandidate(frostfireBolt, "NUKE", "Frostfire Bolt")
                else
                    if frostfireBolt and UnitHasAuraNamed("player", { "Brain Freeze", "Congelamento Cerebrale" }) then
                        AddCandidate(frostfireBolt, "PROC", "Frostfire Bolt istantaneo!")
                    end
                    if fireball then AddCandidate(fireball, "NUKE", "Fireball") end
                end
            else
                if iceBarrier and not UnitHasAuraNamed("player", { "Ice Barrier", "Barriera di Ghiaccio" }) then
                    AddCandidate(iceBarrier, "BUFF", "Ice Barrier: +15% Danno Gelo", { noRangeCheck = true })
                end
                if deepFreeze then
                    AddCandidate(deepFreeze, "STUN", "Deep Freeze", { requireUsable = true })
                end
                if coneOfCold and UnitHasDebuffNamed("target", { "Winter's Chill", "Freddo Invernale" }, false, nil, 5) then
                    AddCandidate(coneOfCold, "SHATTER", "Cone of Cold x5 Winter's Chill (+100% dmg)!")
                end
                if frostfireBolt and UnitHasAuraNamed("player", { "Brain Freeze", "Congelamento Cerebrale" }) then
                    AddCandidate(frostfireBolt, "PROC", "Frostfire Bolt (Brain Freeze)!")
                end
                if iceLance and (UnitHasAuraNamed("player", { "Fingers of Frost", "Dita di Gelo" }) or UnitHasDebuffNamed("target", { "Frost Nova", "Freeze", "Frostbite" })) then
                    AddCandidate(iceLance, "CRIT", "Ice Lance su bersaglio congelato!")
                end
                if ctx.targetHp <= 18 and fireBlast then
                    AddCandidate(fireBlast, "FINISHER", "Fire Blast istantaneo finale")
                end
                if frostbolt then
                    AddCandidate(frostbolt, "NUKE", "Frostbolt: Danno & accumula Winter's Chill")
                elseif frostfireBolt then
                    AddCandidate(frostfireBolt, "NUKE", "Frostfire Bolt")
                elseif fireball then
                    AddCandidate(fireball, "NUKE", "Fireball")
                end
                if fireBlast then AddCandidate(fireBlast, "INSTANT", "Fire Blast istantaneo") end
            end
        end

    ---------------------------------------------------------------------------
    -- 4. ROGUE ROTATION (WoW Forever: Shank + Boot Knife, Death Mark, Mutilate)
    ---------------------------------------------------------------------------
    elseif cls == "ROGUE" then
        local sp = DetectSpecProfile(ctx)
        local isAssassination, isSubtlety = sp.isAssassination, sp.isSubtlety

        local ambush       = FindBestSpellInRanks({ 8676, 8724, 8725, 11267, 11268, 11269, 27441, 48691 }, { "Ambush", "Agguato" })
        local garrote      = FindBestSpellInRanks({ 703, 8631, 8632, 8633, 11289, 11290, 26839, 26884, 48676 }, { "Garrote", "Garrota" })
        local cheapShot    = FindBestSpellInRanks({ 1833 }, { "Cheap Shot", "Colpo Basso" })
        local sliceAndDice = FindBestSpellInRanks({ 5171, 6774 }, { "Slice and Dice", "Affettamento" })
        local deathMark    = FindBestSpellInRanks({}, { "Death Mark", "Marchio della Morte" })
        local ghostlyStrike = FindBestSpellInRanks({ 14278 }, { "Ghostly Strike", "Colpo Spettrale" })
        local mutilate     = FindBestSpellInRanks({ 1329, 34411, 34412, 34413, 48663, 48666 }, { "Mutilate", "Mutilazione" })
        local envenom      = FindBestSpellInRanks({ 32645, 32684, 57992, 57993 }, { "Envenom", "Avvelenamento" })
        local rupture      = FindBestSpellInRanks({ 1943, 8639, 8640, 11273, 11274, 11275, 26867, 48672 }, { "Rupture", "Perforazione" })
        local eviscerate   = FindBestSpellInRanks({ 2098, 6747, 8623, 8624, 11299, 11300, 11301, 26865, 48668 }, { "Eviscerate", "Sventramento" })
        local hemorrhage   = FindBestSpellInRanks({ 16511, 17347, 17348, 26864, 48660 }, { "Hemorrhage", "Emorragia" })
        local backstab     = FindBestSpellInRanks({ 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300, 48657 }, { "Backstab", "Pugnalata alle Spalle" })
        local shank        = FindBestSpellInRanks({}, { "Shank" })
        local sinister     = FindBestSpellInRanks({ 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294, 26861, 48638 }, { "Sinister Strike", "Assalto Funesto" })
        local riposte      = FindBestSpellInRanks({ 14251 }, { "Riposte", "Risposta" })

        if canAttack then
            if ctx.isStealthed then
                if isSubtlety and garrote then AddCandidate(garrote, "STEALTH", "Garrote: Sanguinamento potenziato", { requireUsable = true }) end
                if ambush then AddCandidate(ambush, "STEALTH", "Ambush da Furtività!", { requireUsable = true }) end
                if garrote then AddCandidate(garrote, "STEALTH", "Garrote: Sanguinamento da Furtività", { requireUsable = true }) end
                if cheapShot then AddCandidate(cheapShot, "STUN", "Cheap Shot: Apri con stordimento") end
            end
            local hasSnD = UnitHasAuraNamed("player", { "Slice and Dice", "Affettamento" }, false, 1.5)
            if riposte then
                AddCandidate(riposte, "PROC", "Riposte: Disarma il nemico", { requireUsable = true })
            end
            if ctx.comboPoints >= 1 and not hasSnD and sliceAndDice then
                AddCandidate(sliceAndDice, "BUFF", "Slice and Dice: +Velocità d'attacco", { noRangeCheck = true })
            end
            if shank and (ctx.comboPoints < 5 or isAssassination) then
                AddCandidate(shank, "VENOM", "Shank: 5 Energia + Venom / Boot Knife", { requireUsable = true })
            end
            if (ctx.comboPoints >= 4 or (ctx.targetHp <= 20 and ctx.comboPoints >= 2)) then
                if isSubtlety and deathMark and ctx.targetHp >= 25 then
                    AddCandidate(deathMark, "BURST", "Death Mark: Accumula & detona i danni!", { requireUsable = true })
                end
                if isAssassination and envenom then
                    AddCandidate(envenom, "FINISHER", "Envenom: Consuma combo con veleno")
                elseif rupture and ctx.targetHp > 30 and not UnitHasDebuffNamed("target", { "Rupture", "Perforazione" }, true, 2.0) then
                    AddCandidate(rupture, "DOT", "Rupture: Sanguinamento ad alto danno")
                elseif eviscerate then
                    AddCandidate(eviscerate, "FINISHER", "Eviscerate: Consuma i punti combo")
                end
            end
            if isAssassination and mutilate then
                AddCandidate(mutilate, "BUILDER", "Mutilate: Genera 2 punti combo")
            elseif isSubtlety and hemorrhage then
                AddCandidate(hemorrhage, "BUILDER", "Hemorrhage: Debuff & combo")
            elseif isSubtlety and ghostlyStrike then
                AddCandidate(ghostlyStrike, "BUILDER", "Ghostly Strike")
            elseif hemorrhage and HasTalent("hemorrhage") then
                AddCandidate(hemorrhage, "BUILDER", "Hemorrhage: Debuff & combo")
            elseif sinister then
                AddCandidate(sinister, "BUILDER", "Sinister Strike: Genera punti combo")
            elseif backstab then
                AddCandidate(backstab, "BUILDER", "Backstab", { requireUsable = true })
            end
        end

    ---------------------------------------------------------------------------
    -- 5. WARLOCK ROTATION (WoW Forever: Affliction Wrack + Banes, Destro, Demo)
    ---------------------------------------------------------------------------
    elseif cls == "WARLOCK" then
        local sp = DetectSpecProfile(ctx)
        local isDestro = sp.isDestro

        local haunt      = FindBestSpellInRanks({ 48181, 59161, 59163, 59164 }, { "Haunt", "Infestazione" })
        local ua         = FindBestSpellInRanks({ 30108, 30404, 30405, 47841, 47843 }, { "Unstable Affliction", "Afflizione Instabile" })
        local agony      = FindBestSpellInRanks({ 980, 1014, 6217, 11711, 11712, 11713, 27218, 47864 }, { "Bane of Agony", "Curse of Agony", "Maledizione dell'Agonia", "Anatema dell'Agonia" })
        local corruption = FindBestSpellInRanks({ 172, 6222, 6223, 7648, 11671, 11672, 25311, 27216, 47813 }, { "Corruption", "Corruzione" })
        local siphonLife = FindBestSpellInRanks({ 18265, 18879, 18880, 18881, 27264, 30911 }, { "Siphon Life", "Aspirazione Vitale", "Risucchio Vitale" })
        local immolate   = FindBestSpellInRanks({ 348, 707, 1094, 2941, 11665, 11667, 11668, 27215, 47811 }, { "Immolate", "Immolazione" })
        local wrack      = FindBestSpellInRanks({}, { "Wrack", "Strazio" })
        local conflag    = FindBestSpellInRanks({ 17962 }, { "Conflagrate", "Conflagrazione" })
        local chaosBolt  = FindBestSpellInRanks({ 50796, 59170, 59171, 59172 }, { "Chaos Bolt", "Dardo del Caos" })
        local incinerate = FindBestSpellInRanks({ 29722, 32231, 47837, 47838 }, { "Incinerate", "Incenerimento" })
        local shadowburn = FindBestSpellInRanks({ 17877, 18867, 18868, 18869, 18870, 18871, 27263, 30546, 47827 }, { "Shadowburn", "Bruciatura dell'Ombra" })
        local shadowbolt = FindBestSpellInRanks({ 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307, 27209, 47809 }, { "Shadow Bolt", "Dardo d'Ombra" })
        local drainHope  = FindBestSpellInRanks({}, { "Drain Hope" })
        local drainSoul  = FindBestSpellInRanks({ 1120, 8288, 8289, 11675, 27217, 47855 }, { "Drain Soul", "Risucchio d'Anima" })

        if canAttack then
            if drainSoul and (ctx.targetHp <= 15 or (not isDestro and ctx.targetHp <= 20)) then
                AddCandidate(drainSoul, "SHARD", "Drain Soul: Frammento / Esecuzione < 20%")
            end
            if isDestro then
                if UnitHasAuraNamed("player", { "Backlash", "Ritorno di Fiamma" }) then
                    if incinerate then AddCandidate(incinerate, "PROC", "Incinerate istantaneo (Backlash)!")
                    elseif shadowbolt then AddCandidate(shadowbolt, "PROC", "Shadow Bolt istantaneo (Backlash)!") end
                end
                if immolate and not UnitHasDebuffNamed("target", { "Immolate", "Immolazione" }, true, 1.5) then
                    AddCandidate(immolate, "DOT", "Immolate: Prepara Conflagrate")
                end
                if conflag and UnitHasDebuffNamed("target", { "Immolate", "Immolazione" }, true) then
                    AddCandidate(conflag, "BURST", "Conflagrate su Immolate!", { requireUsable = true })
                end
                if chaosBolt then AddCandidate(chaosBolt, "NUKE", "Chaos Bolt") end
                if ctx.targetHp <= 25 and shadowburn then
                    AddCandidate(shadowburn, "FINISHER", "Shadowburn")
                end
                if agony and ctx.targetHp >= 45 and not UnitHasDebuffNamed("target", { "Bane of Agony", "Curse of Agony", "Maledizione dell'Agonia", "Anatema dell'Agonia" }, true, 1.5) then
                    AddCandidate(agony, "DOT", "Bane of Agony")
                end
                if incinerate then AddCandidate(incinerate, "NUKE", "Incinerate")
                elseif shadowbolt then AddCandidate(shadowbolt, "NUKE", "Shadow Bolt") end
            else
                if shadowbolt and UnitHasAuraNamed("player", { "Shadow Trance", "Trance d'Ombra" }) then
                    AddCandidate(shadowbolt, "PROC", "Shadow Bolt istantaneo (Nightfall)!")
                end
                if haunt and not UnitHasDebuffNamed("target", { "Haunt", "Infestazione" }, true, 1.5) then
                    AddCandidate(haunt, "DOT", "Haunt: Potenzia i DoT")
                end
                if ua and not UnitHasDebuffNamed("target", { "Unstable Affliction", "Afflizione Instabile" }, true, 1.5) then
                    AddCandidate(ua, "DOT", "Unstable Affliction")
                end
                if agony and not UnitHasDebuffNamed("target", { "Bane of Agony", "Curse of Agony", "Maledizione dell'Agonia", "Anatema dell'Agonia" }, true, 1.5) then
                    AddCandidate(agony, "DOT", "Bane of Agony")
                end
                if corruption and not UnitHasDebuffNamed("target", { "Corruption", "Corruzione" }, true, 1.5) then
                    AddCandidate(corruption, "DOT", "Corruption")
                end
                if siphonLife and not UnitHasDebuffNamed("target", { "Siphon Life", "Aspirazione Vitale", "Risucchio Vitale" }, true, 1.5) then
                    AddCandidate(siphonLife, "DOT", "Siphon Life")
                end
                if immolate and not ua and not wrack and not UnitHasDebuffNamed("target", { "Immolate", "Immolazione" }, true, 1.5) then
                    AddCandidate(immolate, "DOT", "Immolate")
                end
                if wrack then AddCandidate(wrack, "WRACK", "Wrack: accelera tutti i tuoi DoT 2x!") end
                if drainHope then AddCandidate(drainHope, "DRAIN", "Drain Hope", { requireUsable = true }) end
                if shadowbolt then AddCandidate(shadowbolt, "NUKE", "Shadow Bolt") end
            end
        end

    ---------------------------------------------------------------------------
    -- 6. PRIEST ROTATION (WoW Forever: Shadow + Dark Inspiration, Disc Penance, Holy)
    ---------------------------------------------------------------------------
    elseif cls == "PRIEST" then
        local sp = DetectSpecProfile(ctx)
        local isShadow = sp.isShadow

        local vt         = FindBestSpellInRanks({ 34914, 34916, 34917, 48160 }, { "Vampiric Touch", "Tocco Vampirico" })
        local devPlague  = FindBestSpellInRanks({ 2944, 19276, 19277, 19278, 19279, 19280, 25467, 48300 }, { "Devouring Plague", "Piaga Divoratrice" })
        local swp        = FindBestSpellInRanks({ 589, 594, 970, 992, 2767, 10892, 10893, 10894, 25368, 48125 }, { "Shadow Word: Pain", "Parola d'Ombra: Dolore" })
        local mindBlast  = FindBestSpellInRanks({ 8092, 8102, 8103, 8104, 10945, 10946, 10947, 25375, 48127 }, { "Mind Blast", "Detonazione Mentale" })
        local swd        = FindBestSpellInRanks({ 32379, 32996, 48158 }, { "Shadow Word: Death", "Parola d'Ombra: Morte" })
        local mindFlay   = FindBestSpellInRanks({ 15407, 17311, 17312, 17313, 17314, 18807, 25387, 48156 }, { "Mind Flay", "Tortura Mentale" })
        local holyFire   = FindBestSpellInRanks({ 14914, 15262, 15263, 15264, 15265, 15266, 15267, 25384, 48135 }, { "Holy Fire", "Fuoco Sacro" })
        local chastise   = FindBestSpellInRanks({ 44041, 44043, 44044, 44045, 44046, 44047 }, { "Chastise", "Holy Word: Chastise", "Castigo" })
        local penance    = FindBestSpellInRanks({ 47540, 53005, 53006, 53007 }, { "Penance", "Penitenza" })
        local smite      = FindBestSpellInRanks({ 585, 591, 598, 984, 1004, 6060, 10933, 10934, 25364, 48123 }, { "Smite", "Punizione" })

        if canAttack then
            if swd and ctx.targetHp <= 25 then AddCandidate(swd, "ESECUZIONE", "Shadow Word: Death < 25%") end
            if smite and UnitHasAuraNamed("player", { "Surge of Light", "Onda di Luce" }) then
                AddCandidate(smite, "PROC", "Smite istantaneo (Surge of Light)!")
            end
            if isShadow or mindFlay then
                if vt and not UnitHasDebuffNamed("target", { "Vampiric Touch", "Tocco Vampirico" }, true, 1.5) then
                    AddCandidate(vt, "DOT", "Vampiric Touch")
                end
                if swp and not UnitHasDebuffNamed("target", { "Shadow Word: Pain", "Parola d'Ombra: Dolore" }, true, 1.5) then
                    AddCandidate(swp, "DOT", "Shadow Word: Pain (DoT critico)")
                end
                if devPlague and ctx.targetHp >= 25 and not UnitHasDebuffNamed("target", { "Devouring Plague", "Piaga Divoratrice" }, true, 1.5) then
                    AddCandidate(devPlague, "DOT", "Devouring Plague")
                end
                if chastise then AddCandidate(chastise, "BURST", "Chastise") end
                if mindBlast then AddCandidate(mindBlast, "BURST", "Mind Blast su ricarica") end
                if mindFlay then AddCandidate(mindFlay, "CHANNEL", "Mind Flay: completa il channel") elseif smite then AddCandidate(smite, "NUKE", "Smite") end
            else
                if holyFire and not UnitHasDebuffNamed("target", { "Holy Fire", "Fuoco Sacro" }, true, 1.5) then
                    AddCandidate(holyFire, "DOT", "Holy Fire")
                end
                if chastise then AddCandidate(chastise, "BURST", "Chastise") end
                if swp and not UnitHasDebuffNamed("target", { "Shadow Word: Pain", "Parola d'Ombra: Dolore" }, true, 1.5) then
                    AddCandidate(swp, "DOT", "Shadow Word: Pain")
                end
                if penance then AddCandidate(penance, "CHANNEL", "Penance") end
                if smite then AddCandidate(smite, "NUKE", "Smite") end
                if mindBlast then AddCandidate(mindBlast, "BURST", "Mind Blast") end
            end
        end

    ---------------------------------------------------------------------------
    -- 7. HUNTER ROTATION (WoW Forever: BM Summon Hawk, MM Sniper Shot, Survival Melee)
    ---------------------------------------------------------------------------
    elseif cls == "HUNTER" then
        local sp = DetectSpecProfile(ctx)
        local isSurvival = sp.isSurvival

        local killShot     = FindBestSpellInRanks({ 53351, 61005, 61006 }, { "Kill Shot", "Tiro Mortale" })
        local killCmd      = FindBestSpellInRanks({ 34026 }, { "Kill Command", "Ordine di Morte" })
        local summonHawk   = FindBestSpellInRanks({}, { "Summon Hawk", "Evoca Falco" })
        local mark         = FindBestSpellInRanks({ 1130, 14323, 14324, 14325, 53338 }, { "Hunter's Mark", "Marchio del Cacciatore" })
        local sting        = FindBestSpellInRanks({ 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, 27016, 49001 }, { "Serpent Sting", "Morso del Serpente" })
        local chimera      = FindBestSpellInRanks({ 53209 }, { "Chimera Shot", "Tiro della Chimera" })
        local explosive    = FindBestSpellInRanks({ 53301, 60051, 60052, 60053 }, { "Explosive Shot", "Tiro Esplosivo" })
        local sniperShot   = FindBestSpellInRanks({}, { "Sniper Shot", "Tiro da Cecchino" })
        local blackArrow   = FindBestSpellInRanks({ 3674, 63668, 63669, 63670 }, { "Black Arrow", "Freccia Nera" })
        local aimed        = FindBestSpellInRanks({ 19434, 20900, 20901, 20902, 20903, 20904, 27065, 49050 }, { "Aimed Shot", "Tiro Mirato" })
        local multi        = FindBestSpellInRanks({ 2643, 14288, 14289, 14290, 25294, 27021, 49048 }, { "Multi-Shot", "Tiro Multiplo" })
        local arcane       = FindBestSpellInRanks({ 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287, 27019, 49045 }, { "Arcane Shot", "Tiro Arcano" })
        local steady       = FindBestSpellInRanks({ 34120, 49051, 49052 }, { "Steady Shot", "Tiro Stabilizzato" })
        local striderKick  = FindBestSpellInRanks({}, { "Strider Kick" })
        local counterattack = FindBestSpellInRanks({ 19306, 20909, 20910, 27067, 48999 }, { "Counterattack", "Contrattacco" })
        local mongooseBite = FindBestSpellInRanks({ 1495, 14269, 14270, 14271, 36916, 53339 }, { "Mongoose Bite", "Morso della Mangusta" })
        local raptorStrike = FindBestSpellInRanks({ 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266, 27014, 48996 }, { "Raptor Strike", "Assalto del Rapace" })

        if canAttack then
            if killShot and ctx.targetHp <= 20 then AddCandidate(killShot, "ESECUZIONE", "Kill Shot < 20%!") end
            if mark and not UnitHasDebuffNamed("target", { "Hunter's Mark", "Marchio del Cacciatore" }) then
                AddCandidate(mark, "MARK", "Hunter's Mark: +Danno & abilita Expose Prey")
            end
            if sting and ctx.targetHp >= 30 and not UnitHasDebuffNamed("target", { "Serpent Sting", "Morso del Serpente" }, true, 1.5) then
                AddCandidate(sting, "DOT", "Serpent Sting: Veleno continuativo")
            end

            local inMelee = raptorStrike and (IsSpellInRangeCompat(raptorStrike, "target") == 1)
            if isSurvival and inMelee then
                -- Survival Melee / Melee-weaving priority in WoW Forever
                if mongooseBite then AddCandidate(mongooseBite, "MELEE", "Mongoose Bite (+Lacerate bleed!)", { requireUsable = true }) end
                if counterattack then AddCandidate(counterattack, "MELEE", "Counterattack", { requireUsable = true }) end
                if raptorStrike then AddCandidate(raptorStrike, "MELEE", "Raptor Strike (fuori GCD)") end
                if striderKick then AddCandidate(striderKick, "MELEE", "Strider Kick (+30% speed exit)") end
            end

            if summonHawk then
                AddCandidate(summonHawk, "HAWK", "Summon Hawk: Falco da combattimento", { noRangeCheck = true })
            end
            if killCmd and SafeBoolean(UnitExists and SafeCall(UnitExists, "pet"), false) then
                AddCandidate(killCmd, "PET", "Kill Command", { noRangeCheck = true, requireUsable = true })
            end
            if sniperShot then AddCandidate(sniperShot, "BURST", "Sniper Shot (+10 yd gittata)") end
            if explosive then AddCandidate(explosive, "BURST", "Explosive Shot") end
            if chimera then AddCandidate(chimera, "BURST", "Chimera Shot") end
            if blackArrow then AddCandidate(blackArrow, "DOT", "Black Arrow") end
            if aimed then AddCandidate(aimed, "BURST", "Aimed Shot su ricarica") end
            if multi then AddCandidate(multi, "BURST", "Multi-Shot") end
            if arcane then AddCandidate(arcane, "INSTANT", "Arcane Shot") end
            if steady then AddCandidate(steady, "FILLER", "Steady Shot") end
            if counterattack then AddCandidate(counterattack, "MELEE", "Counterattack", { requireUsable = true }) end
            if mongooseBite then AddCandidate(mongooseBite, "MELEE", "Mongoose Bite", { requireUsable = true }) end
            if striderKick then AddCandidate(striderKick, "MELEE", "Strider Kick") end
            if raptorStrike then AddCandidate(raptorStrike, "MELEE", "Raptor Strike") end
        end

    ---------------------------------------------------------------------------
    -- 8. DRUID ROTATION (WoW Forever: Bear Primal Bite + Lacerate x5, Cat Shifting Power, Balance Eclipse)
    ---------------------------------------------------------------------------
    elseif cls == "DRUID" then
        local faerieFire  = FindBestSpellInRanks({ 770, 778, 9749, 9907, 16857, 17390, 17391, 17392, 26993 }, { "Faerie Fire", "Faerie Fire (Feral)", "Fuoco Fatato" })
        local primalBite  = FindBestSpellInRanks({}, { "Primal Bite", "Morso Primordiale" })
        local mangleBear  = FindBestSpellInRanks({ 33878, 33986, 33987, 48564 }, { "Mangle (Bear)", "Lacerazione (Orso)" })
        local demoRoar    = FindBestSpellInRanks({ 99, 1735, 9490, 9747, 9898, 26998, 48560 }, { "Demoralizing Roar", "Ruggito Demoralizzante" })
        local lacerate    = FindBestSpellInRanks({ 33745, 48567, 48568 }, { "Lacerate", "Lacerazione" })
        local swipe       = FindBestSpellInRanks({ 779, 780, 769, 9754, 9908, 26997, 48562 }, { "Swipe", "Swipe (Bear)", "Spazzata" })
        local maul        = FindBestSpellInRanks({ 6807, 6808, 6809, 6810, 9745, 9880, 9881, 26996, 48480 }, { "Maul", "Zampata" })

        local shiftingPower = FindBestSpellInRanks({}, { "Shifting Power", "Potere Mutevole", "Potere Trasformante" })
        local mangleCat   = FindBestSpellInRanks({ 33876, 33982, 33983, 48566 }, { "Mangle (Cat)", "Lacerazione (Felino)" })
        local rake        = FindBestSpellInRanks({ 1822, 1823, 1824, 9904, 27003, 48574 }, { "Rake", "Graffio" })
        local savageRoar  = FindBestSpellInRanks({ 52610 }, { "Savage Roar", "Ruggito Selvaggio" })
        local claw        = FindBestSpellInRanks({ 1082, 3029, 5201, 9849, 9850, 27000, 48570 }, { "Claw", "Artiglio" })
        local shred       = FindBestSpellInRanks({ 5221, 6800, 8992, 9829, 9830, 27002, 48572 }, { "Shred", "Dilaniamento" })
        local rip         = FindBestSpellInRanks({ 1079, 9492, 9493, 9752, 9894, 9896, 27008, 49800 }, { "Rip", "Squarcio" })
        local ferocious   = FindBestSpellInRanks({ 22568, 22827, 22828, 22829, 31018, 24248, 48577 }, { "Ferocious Bite", "Morso Feroce" })

        local insectSwarm = FindBestSpellInRanks({ 5570, 24974, 24975, 24976, 24977, 27013, 48468 }, { "Insect Swarm", "Sciame d'Insetti" })
        local moonfire    = FindBestSpellInRanks({ 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835, 26988, 48463 }, { "Moonfire", "Fuoco Lunare" })
        local starsurge   = FindBestSpellInRanks({ 78674 }, { "Starsurge", "Cometa Arcana" })
        local starfire    = FindBestSpellInRanks({ 2912, 8949, 8950, 8951, 9875, 9876, 25298, 26986, 48465 }, { "Starfire", "Fuoco Stellare" })
        local wrath       = FindBestSpellInRanks({ 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912, 26985, 48461 }, { "Wrath", "Ira" })

        if canAttack then
            if ctx.powerType == 1 then -- Bear Tank (WoW Forever)
                if primalBite then
                    AddCandidate(primalBite, "THREAT", "Primal Bite: Massima minaccia su ricarica")
                elseif mangleBear then
                    AddCandidate(mangleBear, "THREAT", "Mangle (Bear): Danno & Minaccia")
                end
                if demoRoar and ctx.power >= 10 and ctx.targetHp >= 35 and not UnitHasDebuffNamed("target", { "Demoralizing Roar", "Ruggito Demoralizzante" }, false, 3.0) then
                    AddCandidate(demoRoar, "MITIGAZIONE", "Demoralizing Roar: -Danno fisico nemico", { noRangeCheck = true })
                end
                if faerieFire and not UnitHasDebuffNamed("target", { "Faerie Fire", "Fuoco Fatato" }) then
                    AddCandidate(faerieFire, "DEBUFF", "Faerie Fire: Riduci armatura")
                end
                if lacerate and not UnitHasDebuffNamed("target", { "Lacerate", "Lacerazione" }, true, 2.5, 5) then
                    AddCandidate(lacerate, "DOT", "Lacerate (fino a 5 stack): Sanguinamento & Threat")
                end
                if swipe then AddCandidate(swipe, "AOE", "Swipe: Minaccia ad area", { noRangeCheck = true }) end
                if maul and ctx.power >= 35 then AddCandidate(maul, "RAGE", "Maul: Scarica rabbia") end
            elseif ctx.powerType == 3 then -- Cat DPS (WoW Forever)
                if shiftingPower and ctx.power < 40 then
                    AddCandidate(shiftingPower, "ENERGY", "Shifting Power: +40 Energia dal mana!", { noRangeCheck = true })
                end
                if savageRoar and ctx.comboPoints >= 1 and not UnitHasAuraNamed("player", { "Savage Roar", "Ruggito Selvaggio" }, false, 1.5) then
                    AddCandidate(savageRoar, "BUFF", "Savage Roar: +30% danni fisici", { noRangeCheck = true })
                end
                if shred and UnitHasAuraNamed("player", { "Clearcasting", "Lancio Limpido" }) then
                    AddCandidate(shred, "PROC", "Shred gratuito (Omen of Clarity)!", { requireUsable = true })
                end
                if faerieFire and not UnitHasDebuffNamed("target", { "Faerie Fire", "Fuoco Fatato" }) then
                    AddCandidate(faerieFire, "DEBUFF", "Faerie Fire: Riduci armatura")
                end
                if rake and not UnitHasDebuffNamed("target", { "Rake", "Graffio" }, true, 1.5) then
                    AddCandidate(rake, "DOT", "Rake: Sanguinamento")
                end
                if ctx.comboPoints >= 4 then
                    if rip and ctx.targetHp > 25 and not UnitHasDebuffNamed("target", { "Rip", "Squarcio" }, true, 1.5) then
                        AddCandidate(rip, "FINISHER", "Rip: Sanguinamento ad alto danno")
                    elseif ferocious then
                        AddCandidate(ferocious, "FINISHER", "Ferocious Bite")
                    end
                end
                if primalBite then AddCandidate(primalBite, "BUILDER", "Primal Bite")
                elseif mangleCat then AddCandidate(mangleCat, "BUILDER", "Mangle (Cat)")
                elseif shred and ctx.isStealthed then AddCandidate(shred, "STEALTH", "Shred", { requireUsable = true })
                elseif claw then AddCandidate(claw, "BUILDER", "Claw: Accumula combo")
                elseif shred then AddCandidate(shred, "BUILDER", "Shred", { requireUsable = true }) end
            else -- Balance / Caster (WoW Forever 1 Wrath -> 2 Starfire Eclipse loop)
                if starsurge then AddCandidate(starsurge, "BURST", "Starsurge") end
                if insectSwarm and not UnitHasDebuffNamed("target", { "Insect Swarm", "Sciame d'Insetti" }, true, 1.5) then
                    AddCandidate(insectSwarm, "DOT", "Insect Swarm")
                end
                if moonfire and not UnitHasDebuffNamed("target", { "Moonfire", "Fuoco Lunare" }, true, 1.5) then
                    AddCandidate(moonfire, "DOT", "Moonfire")
                end
                if UnitHasAuraNamed("player", { "Eclipse (Solar)", "Eclissi (Solare)" }) and wrath then
                    AddCandidate(wrath, "ECLIPSE", "Wrath su Eclissi Solare!")
                elseif UnitHasAuraNamed("player", { "Eclipse", "Eclipse (Lunar)", "Eclissi", "Eclissi (Lunare)" }) and starfire then
                    AddCandidate(starfire, "ECLIPSE", "Starfire potenziato da Eclipse!")
                else
                    if wrath then AddCandidate(wrath, "NUKE", "Wrath (carica Eclipse)") end
                    if starfire then AddCandidate(starfire, "NUKE", "Starfire") end
                end
            end
        end

    ---------------------------------------------------------------------------
    -- 9. SHAMAN ROTATION (WoW Forever: Ele Lightning Spam + Overload, Enh Maelstrom x5 + Stormstrike)
    ---------------------------------------------------------------------------
    elseif cls == "SHAMAN" then
        local sp = DetectSpecProfile(ctx)
        local isEnhancement = sp.isEnhancement

        local lightShield = FindBestSpellInRanks({ 324, 325, 905, 945, 8134, 10431, 10432, 25469, 25472, 49281 }, { "Lightning Shield", "Scudo di Fulmini" })
        local flameShock  = FindBestSpellInRanks({ 8050, 8052, 8053, 10447, 10448, 29228, 25457, 49233 }, { "Flame Shock", "Folgore del Fuoco" })
        local earthShock  = FindBestSpellInRanks({ 8042, 8044, 8045, 8046, 10412, 10413, 10414, 25454, 49231 }, { "Earth Shock", "Folgore della Terra" })
        local fireNova    = FindBestSpellInRanks({ 1535, 8498, 8499, 11314, 11315, 25546, 25547, 61649, 61657 }, { "Fire Nova", "Nova di Fuoco", "Esplosione di Fuoco" })
        local lavaBurst   = FindBestSpellInRanks({ 51505, 60043 }, { "Lava Burst", "Getto di Lava" })
        local chainLight  = FindBestSpellInRanks({ 421, 930, 2860, 10605, 25442, 49271 }, { "Chain Lightning", "Catena di Fulmini" })
        local lightning   = FindBestSpellInRanks({ 403, 529, 548, 915, 943, 6041, 10391, 10392, 25449, 49238 }, { "Lightning Bolt", "Dardo Fulminante" })
        local stormstrike = FindBestSpellInRanks({ 17364 }, { "Stormstrike", "Assalto della Tempesta" })
        local lavaLash    = FindBestSpellInRanks({ 60103 }, { "Lava Lash", "Frustata di Lava" })

        if lightShield and (ctx.inCombat or canAttack) and not UnitHasAuraNamed("player", { "Lightning Shield", "Scudo di Fulmini", "Water Shield", "Scudo d'Acqua" }) then
            AddCandidate(lightShield, "BUFF", "Lightning Shield attivo", { noRangeCheck = true })
        end

        if canAttack then
            if isEnhancement then
                local hasMaelstrom = UnitHasAuraNamed("player", { "Maelstrom Weapon", "Arma del Maelstrom" }, false, nil, 5)
                if hasMaelstrom and lightning then
                    AddCandidate(lightning, "PROC", "Lightning Bolt istantaneo (5x Maelstrom)!")
                end
                if stormstrike then AddCandidate(stormstrike, "BURST", "Stormstrike: +Danno Natura & doppio colpo") end
                if flameShock and ctx.targetHp >= 30 and not UnitHasDebuffNamed("target", { "Flame Shock", "Folgore del Fuoco" }, true, 1.5) then
                    AddCandidate(flameShock, "DOT", "Flame Shock")
                end
                if earthShock then AddCandidate(earthShock, "SHOCK", "Earth Shock (+danno con Stormstrike)") end
                if lavaLash then AddCandidate(lavaLash, "OFFHAND", "Lava Lash") end
                if fireNova then AddCandidate(fireNova, "AOE", "Fire Nova (Totem Fuoco)", { noRangeCheck = true, requireUsable = true }) end
                -- Only suggest cast-time Lightning Bolt in Enhancement if low level (pre-Stormstrike) or out of shock/melee range
                if lightning and (not stormstrike or (stormstrike and IsSpellInRangeCompat(stormstrike, "target") == 0)) then
                    AddCandidate(lightning, "NUKE", "Lightning Bolt")
                end
            else -- Elemental (WoW Forever removed Lava Burst -> pure Flame Shock + Chain Lightning + Lightning Bolt Overload)
                if flameShock and ctx.targetHp >= 30 and not UnitHasDebuffNamed("target", { "Flame Shock", "Folgore del Fuoco" }, true, 1.5) then
                    AddCandidate(flameShock, "DOT", "Flame Shock")
                end
                if lavaBurst and UnitHasDebuffNamed("target", { "Flame Shock", "Folgore del Fuoco" }, true) then
                    AddCandidate(lavaBurst, "CRIT", "Lava Burst garantito critico su Flame Shock!")
                end
                if chainLight and ctx.powerPct >= 0.30 then AddCandidate(chainLight, "BURST", "Chain Lightning") end
                if lightning then AddCandidate(lightning, "NUKE", "Lightning Bolt (+80% / Lightning Overload)") end
                if earthShock then AddCandidate(earthShock, "SHOCK", "Earth Shock") end
                if fireNova then AddCandidate(fireNova, "AOE", "Fire Nova", { noRangeCheck = true, requireUsable = true }) end
            end
        end

    ---------------------------------------------------------------------------
    -- 10. DEATH KNIGHT ROTATION (Blood, Frost, Unholy - WotLK+ fallback)
    ---------------------------------------------------------------------------
    elseif cls == "DEATHKNIGHT" then
        local icyTouch     = FindBestSpellInRanks({ 45477, 49896, 49903, 49904, 49909 }, { "Icy Touch", "Tocco Ghiacciato" })
        local plagueStrike = FindBestSpellInRanks({ 45462, 49917, 49918, 49919, 49920, 49921 }, { "Plague Strike", "Assalto della Piaga" })
        local deathStrike  = FindBestSpellInRanks({ 49998, 49999, 45463, 49923, 49924 }, { "Death Strike", "Assalto della Morte" })
        local scourgeStrike = FindBestSpellInRanks({ 55090, 55265, 55270, 55271 }, { "Scourge Strike", "Assalto del Flagello" })
        local howlingBlast = FindBestSpellInRanks({ 49184, 51409, 51410, 51411 }, { "Howling Blast", "Rafficata Ululante" })
        local heartStrike  = FindBestSpellInRanks({ 55050, 55258, 55259, 55260, 55261, 55262 }, { "Heart Strike", "Assalto al Cuore" })
        local bloodStrike  = FindBestSpellInRanks({ 45902, 49926, 49927, 49928, 49929, 49930 }, { "Blood Strike", "Assalto del Sangue" })
        local obliterate   = FindBestSpellInRanks({ 49020, 51423, 51424, 51425 }, { "Obliterate", "Disintegrazione" })
        local frostStrike  = FindBestSpellInRanks({ 49143, 51416, 51417, 51418, 51419, 55268 }, { "Frost Strike", "Assalto del Gelo" })
        local deathCoil    = FindBestSpellInRanks({ 47541, 49892, 49893, 49894, 49895 }, { "Death Coil", "Spira Mortale" })

        if canAttack then
            if (ctx.role == "TANK" or ctx.selfHpPct < 0.65) and deathStrike then
                AddCandidate(deathStrike, "SURVIVE", "Death Strike: Cura & Runic")
            end
            if icyTouch and not UnitHasDebuffNamed("target", { "Frost Fever", "Febbre del Gelo" }, true, 1.5) then
                AddCandidate(icyTouch, "DISEASE", "Icy Touch: Applica Febbre del Gelo")
            end
            if plagueStrike and not UnitHasDebuffNamed("target", { "Blood Plague", "Piaga del Sangue" }, true, 1.5) then
                AddCandidate(plagueStrike, "DISEASE", "Plague Strike: Applica Piaga del Sangue")
            end
            if ctx.tabIdx == 3 and scourgeStrike then
                AddCandidate(scourgeStrike, "BURST", "Scourge Strike")
            elseif ctx.tabIdx == 2 and howlingBlast and UnitHasAuraNamed("player", { "Freezing Fog", "Nebbia Gelida" }) then
                AddCandidate(howlingBlast, "PROC", "Howling Blast gratuito!")
            elseif obliterate then
                AddCandidate(obliterate, "BURST", "Obliterate")
            end
            if heartStrike then
                AddCandidate(heartStrike, "CLEAVE", "Heart Strike")
            elseif bloodStrike then
                AddCandidate(bloodStrike, "RUNE", "Blood Strike")
            end
            if frostStrike and ctx.power >= 40 then
                AddCandidate(frostStrike, "DUMP", "Frost Strike")
            elseif deathCoil and ctx.power >= 40 then
                AddCandidate(deathCoil, "DUMP", "Death Coil")
            end
        end
    end

    -- Sort candidates cleanly:
    -- 1. Ready, usable, enough resource, AND in range (ordered by spec priority)
    -- 2. Ready, usable, enough resource, out of range (if melee waiting to close distance)
    -- 3. On cooldown (usable & in range), ordered by SHORTEST remaining timer (shows live timer!)
    -- 4. Ready or waiting but out of resource/range
    table.sort(list, function(a, b)
        local aInRange = (a.inRange ~= 0 and a.inRange ~= false)
        local bInRange = (b.inRange ~= 0 and b.inRange ~= false)
        local aPlayable = a.isReady and a.usable and not a.noMana and aInRange
        local bPlayable = b.isReady and b.usable and not b.noMana and bInRange

        if aPlayable and not bPlayable then return true end
        if not aPlayable and bPlayable then return false end
        if aPlayable and bPlayable then return a.order < b.order end

        local aWaitingCD = (not a.isReady) and a.usable and not a.noMana and aInRange
        local bWaitingCD = (not b.isReady) and b.usable and not b.noMana and bInRange
        if aWaitingCD and not bWaitingCD then return true end
        if not aWaitingCD and bWaitingCD then return false end
        if aWaitingCD and bWaitingCD then
            if math.abs((a.remaining or 0) - (b.remaining or 0)) > 0.15 then
                return (a.remaining or 0) < (b.remaining or 0)
            end
            return a.order < b.order
        end

        if a.isReady and not b.isReady then return true end
        if not a.isReady and b.isReady then return false end

        if math.abs((a.remaining or 0) - (b.remaining or 0)) > 0.15 then
            return (a.remaining or 0) < (b.remaining or 0)
        end

        return a.order < b.order
    end)

    return list
end

-------------------------------------------------------------------------------
-- UI Frame Construction (Draggable, customizable HUD)
-------------------------------------------------------------------------------
local rootFrame = CreateFrame("Frame", "NKRotationFrame", UIParent, "BackdropTemplate")
rootFrame:SetSize(96, 62)
rootFrame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
rootFrame:SetClampedToScreen(true)
rootFrame:SetMovable(true)
rootFrame:EnableMouse(false)
rootFrame:SetFrameStrata("HIGH")
rootFrame:SetFrameLevel(50)

rootFrame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 12,
    insets = { left = 2, right = 2, top = 2, bottom = 2 }
})
rootFrame:SetBackdropColor(0, 0, 0, 0)
rootFrame:SetBackdropBorderColor(0, 0, 0, 0)

rootFrame:RegisterForDrag("LeftButton")
rootFrame:SetScript("OnDragStart", function(self)
    if not IsRotationLocked() then
        self:StartMoving()
    end
end)
rootFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    local s = GetSettings()
    s.rotationPos = { point = point, relPoint = relPoint, x = x, y = y }
end)
rootFrame:SetScript("OnMouseUp", function(_, btn)
    if btn == "RightButton" and not IsRotationLocked() and FP.ToggleRotationEditor then
        FP:ToggleRotationEditor()
    end
end)
rootFrame:SetScript("OnEnter", function(self)
    if not IsRotationLocked() and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("NexKit Rotation Advisor", ACCENT.r, ACCENT.g, ACCENT.b)
        GameTooltip:AddLine("Trascina con tasto sinistro per spostare.", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Tasto destro per aprire l'Editor Custom.", 0.3, 1.0, 0.6)
        GameTooltip:Show()
    end
end)
rootFrame:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
end)

-- Main / Primary Action Slot (Large 46x46)
local mainSlot = CreateFrame("Frame", nil, rootFrame, "BackdropTemplate")
mainSlot:SetSize(46, 46)
mainSlot:SetPoint("LEFT", rootFrame, "LEFT", 4, 4)
mainSlot:EnableMouse(false)
mainSlot:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, tileSize = 16, edgeSize = 2,
    insets = { left = 2, right = 2, top = 2, bottom = 2 }
})
mainSlot:SetBackdropColor(0.04, 0.05, 0.08, 0.95)
mainSlot:SetBackdropBorderColor(1.0, 0.82, 0.0, 1.0)

local mainIcon = mainSlot:CreateTexture(nil, "ARTWORK")
mainIcon:SetPoint("TOPLEFT", mainSlot, "TOPLEFT", 2, -2)
mainIcon:SetPoint("BOTTOMRIGHT", mainSlot, "BOTTOMRIGHT", -2, 2)
mainIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
mainSlot.icon = mainIcon

local mainCooldown = CreateFrame("Cooldown", nil, mainSlot, "CooldownFrameTemplate")
mainCooldown:SetPoint("TOPLEFT", mainSlot, "TOPLEFT", 2, -2)
mainCooldown:SetPoint("BOTTOMRIGHT", mainSlot, "BOTTOMRIGHT", -2, 2)
if mainCooldown.SetDrawEdge then mainCooldown:SetDrawEdge(true) end
if mainCooldown.SetSwipeColor then mainCooldown:SetSwipeColor(0, 0, 0, 0.72) end
if mainCooldown.SetHideCountdownNumbers then mainCooldown:SetHideCountdownNumbers(true) end
mainSlot.cooldown = mainCooldown

local function CreateKeybindCap(overlayFrame, slotFrame, fontSize, minW, capH, offX, offY, textColor, borderColor)
    local cap = CreateFrame("Frame", nil, overlayFrame, "BackdropTemplate")
    cap:SetPoint("TOPRIGHT", slotFrame, "TOPRIGHT", offX, offY)
    cap:SetSize(minW, capH)
    cap:EnableMouse(false)
    cap:SetFrameLevel(overlayFrame:GetFrameLevel() + 4)
    cap:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile = false, tileSize = 8, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    cap:SetBackdropColor(0.03, 0.04, 0.07, 0.94)
    cap:SetBackdropBorderColor(borderColor[1], borderColor[2], borderColor[3], 0.95)
    cap._minW = minW
    cap._capH = capH

    local fs = cap:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
    fs:SetPoint("CENTER", cap, "CENTER", 0, 0)
    local fPath = fs:GetFont()
    if fPath then
        fs:SetFont(fPath, fontSize, "THICKOUTLINE")
    end
    fs:SetTextColor(textColor[1], textColor[2], textColor[3], 1.0)
    cap.text = fs
    cap:Hide()
    return cap, fs
end

local function UpdateKeybindCap(cap, key)
    if key and key ~= "" then
        cap.text:SetText(key)
        local w = math.max(cap._minW, math.ceil((cap.text:GetStringWidth() or 10) + 10))
        cap:SetSize(w, cap._capH)
        cap:Show()
    else
        cap.text:SetText("")
        cap:Hide()
    end
end

local mainTextOverlay = CreateFrame("Frame", nil, mainSlot)
mainTextOverlay:SetAllPoints(mainSlot)
mainTextOverlay:SetFrameLevel(mainCooldown:GetFrameLevel() + 8)

local mainKeyCap, mainKeybind = CreateKeybindCap(mainTextOverlay, mainSlot, 15, 22, 20, 4, 4, { 1.0, 0.95, 0.35 }, { 1.0, 0.85, 0.15 })
mainSlot.keybind = mainKeybind
mainSlot.keyCap = mainKeyCap

local mainTimerText = mainTextOverlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
mainTimerText:SetPoint("CENTER", mainTextOverlay, "CENTER", 0, 0)
local tFont = mainTimerText:GetFont()
if tFont then
    mainTimerText:SetFont(tFont, 15, "OUTLINE")
end
mainTimerText:SetTextColor(1.0, 0.95, 0.2, 1.0)
mainTimerText:Hide()
mainSlot.timerText = mainTimerText

local mainBadge = rootFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
mainBadge:SetPoint("TOP", mainSlot, "BOTTOM", 0, -2)
mainBadge:SetTextColor(1.0, 0.85, 0.2, 1.0)

-- Secondary / Queue Action Slot (Smaller 32x32)
local queueSlot = CreateFrame("Frame", nil, rootFrame, "BackdropTemplate")
queueSlot:SetSize(32, 32)
queueSlot:SetPoint("LEFT", mainSlot, "RIGHT", 8, 0)
queueSlot:EnableMouse(false)
queueSlot:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, tileSize = 16, edgeSize = 1.5,
    insets = { left = 1.5, right = 1.5, top = 1.5, bottom = 1.5 }
})
queueSlot:SetBackdropColor(0.04, 0.05, 0.08, 0.95)
queueSlot:SetBackdropBorderColor(0.45, 0.45, 0.5, 0.85)

local queueIcon = queueSlot:CreateTexture(nil, "ARTWORK")
queueIcon:SetPoint("TOPLEFT", queueSlot, "TOPLEFT", 1.5, -1.5)
queueIcon:SetPoint("BOTTOMRIGHT", queueSlot, "BOTTOMRIGHT", -1.5, 1.5)
queueIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
queueSlot.icon = queueIcon

local queueCooldown = CreateFrame("Cooldown", nil, queueSlot, "CooldownFrameTemplate")
queueCooldown:SetPoint("TOPLEFT", queueSlot, "TOPLEFT", 1.5, -1.5)
queueCooldown:SetPoint("BOTTOMRIGHT", queueSlot, "BOTTOMRIGHT", -1.5, 1.5)
if queueCooldown.SetDrawEdge then queueCooldown:SetDrawEdge(true) end
if queueCooldown.SetSwipeColor then queueCooldown:SetSwipeColor(0, 0, 0, 0.72) end
if queueCooldown.SetHideCountdownNumbers then queueCooldown:SetHideCountdownNumbers(true) end
queueSlot.cooldown = queueCooldown

local queueTextOverlay = CreateFrame("Frame", nil, queueSlot)
queueTextOverlay:SetAllPoints(queueSlot)
queueTextOverlay:SetFrameLevel(queueCooldown:GetFrameLevel() + 8)

local queueKeyCap, queueKeybind = CreateKeybindCap(queueTextOverlay, queueSlot, 11, 16, 15, 3, 3, { 0.95, 0.95, 0.95 }, { 0.55, 0.58, 0.65 })
queueSlot.keybind = queueKeybind
queueSlot.keyCap = queueKeyCap

local queueTimerText = queueTextOverlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
queueTimerText:SetPoint("CENTER", queueTextOverlay, "CENTER", 0, 0)
queueTimerText:SetTextColor(1.0, 0.95, 0.2, 1.0)
queueTimerText:Hide()
queueSlot.timerText = queueTimerText

-------------------------------------------------------------------------------
-- Update Loop
-------------------------------------------------------------------------------
local lastUiScale, lastUiAlpha, lastUiLocked, lastUiQueueMode = nil, nil, nil, nil

local function FormatCooldownTimer(rem)
    if not rem or rem <= 0.15 then return "" end
    if rem >= 60 then
        return string.format("%dm", math.ceil(rem / 60))
    elseif rem >= 10 then
        return string.format("%ds", math.ceil(rem))
    else
        return string.format("%.1fs", rem)
    end
end

local function ApplyCooldownOrStateVisual(iconTex, cdFrame, timerFs, slotFrame, entry, isSecondary)
    if not entry.isReady and entry.remaining and entry.remaining > 0.15 then
        if cdFrame.SetHideCountdownNumbers then
            cdFrame:SetHideCountdownNumbers(true)
        end
        local dur = math.max(entry.duration or 0, entry.remaining, 1.5)
        local now = (GetTime and SafeCall(GetTime)) or 0
        local start = (now + entry.remaining) - dur
        if start > 0 and dur > 0 then
            cdFrame:SetCooldown(start, dur)
        else
            cdFrame:Clear()
        end
        iconTex:SetVertexColor(0.55, 0.55, 0.55)
        slotFrame:SetBackdropBorderColor(0.95, 0.55, 0.15, 0.95)
        timerFs:SetText(FormatCooldownTimer(entry.remaining))
        timerFs:Show()
    elseif not entry.isReady and entry.durationObj and cdFrame.SetCooldownFromDurationObject then
        if cdFrame.SetHideCountdownNumbers then
            pcall(cdFrame.SetHideCountdownNumbers, cdFrame, false)
        end
        local okObj = pcall(cdFrame.SetCooldownFromDurationObject, cdFrame, entry.durationObj)
        if not okObj then cdFrame:Clear() end
        iconTex:SetVertexColor(0.55, 0.55, 0.55)
        slotFrame:SetBackdropBorderColor(0.95, 0.55, 0.15, 0.95)
        timerFs:SetText("")
        timerFs:Hide()
    elseif not entry.isReady then
        if cdFrame.SetHideCountdownNumbers then
            cdFrame:SetHideCountdownNumbers(true)
        end
        cdFrame:Clear()
        iconTex:SetVertexColor(0.55, 0.55, 0.55)
        slotFrame:SetBackdropBorderColor(0.95, 0.55, 0.15, 0.95)
        timerFs:SetText("CD")
        timerFs:Show()
    else
        timerFs:SetText("")
        timerFs:Hide()
        if entry.durationObj and cdFrame.SetCooldownFromDurationObject and entry.cdIsSecret then
            -- Render Blizzard's C++ cooldown spiral + countdown numbers natively in secret combat
            if cdFrame.SetHideCountdownNumbers then
                pcall(cdFrame.SetHideCountdownNumbers, cdFrame, false)
            end
            local okObj = pcall(cdFrame.SetCooldownFromDurationObject, cdFrame, entry.durationObj)
            if not okObj then cdFrame:Clear() end
        else
            if cdFrame.SetHideCountdownNumbers then
                cdFrame:SetHideCountdownNumbers(true)
            end
            cdFrame:Clear()
        end
        if entry.inRange == 0 or entry.inRange == false then
            iconTex:SetVertexColor(1.0, 0.4, 0.4)
            slotFrame:SetBackdropBorderColor(1.0, 0.25, 0.25, 1.0)
        elseif entry.noMana then
            iconTex:SetVertexColor(0.4, 0.6, 1.0)
            slotFrame:SetBackdropBorderColor(0.3, 0.6, 1.0, 0.95)
        else
            iconTex:SetVertexColor(1.0, 1.0, 1.0)
            if isSecondary then
                slotFrame:SetBackdropBorderColor(0.45, 0.45, 0.5, 0.85)
            else
                slotFrame:SetBackdropBorderColor(1.0, 0.82, 0.0, 1.0)
            end
        end
    end
end

local function UpdateRotationUI()
    if not IsRotationEnabled() then
        if rootFrame:IsShown() then rootFrame:Hide() end
        return
    end

    local s = GetSettings()
    if s.rotationPos and not rootFrame.posLoaded then
        rootFrame.posLoaded = true
        rootFrame:ClearAllPoints()
        rootFrame:SetPoint(s.rotationPos.point, UIParent, s.rotationPos.relPoint, s.rotationPos.x, s.rotationPos.y)
    end

    local isLocked = IsRotationLocked()
    if isLocked ~= lastUiLocked then
        lastUiLocked = isLocked
        if isLocked then
            rootFrame:EnableMouse(false)
            rootFrame:SetBackdropColor(0, 0, 0, 0)
            rootFrame:SetBackdropBorderColor(0, 0, 0, 0)
        else
            rootFrame:EnableMouse(true)
            rootFrame:SetBackdropColor(0.08, 0.08, 0.12, 0.75)
            rootFrame:SetBackdropBorderColor(1.0, 0.82, 0.0, 0.9)
        end
    end

    local scale = GetRotationScale()
    if scale ~= lastUiScale then
        lastUiScale = scale
        rootFrame:SetScale(scale)
    end
    local alpha = GetRotationAlpha()
    if alpha ~= lastUiAlpha then
        lastUiAlpha = alpha
        rootFrame:SetAlpha(alpha)
    end

    local ctx = GetPlayerCombatContext()
    local mode = GetRotationMode()

    local shouldShow = false
    if not isLocked then
        shouldShow = true -- Always show while moving/configuring
    elseif mode == "always" then
        shouldShow = true
    elseif mode == "target" then
        shouldShow = ctx.hasTarget and not ctx.targetDead
    else -- "combat" (default)
        shouldShow = ctx.inCombat or (ctx.hasTarget and ctx.targetHostile and not ctx.targetDead)
    end

    if not shouldShow then
        SyncPaladinSealPassive()
        if rootFrame:IsShown() then rootFrame:Hide() end
        return
    end

    local candidates = BuildRotation(ctx)
    local first = candidates[1]
    local second = candidates[2]

    local uiNow = (GetTime and SafeCall(GetTime)) or 0
    if type(uiNow) == "number" then
        if first and (first.badge == "SIGILLO" or first.badge == "CROCIATO" or first.badge == "UNSEAL") then
            lastRecommendedSealTime = uiNow
            lastRecommendedSealID = first.spellID
        end
        local cdCnt = 0
        for _, sid in pairs(trackedPaladinCDs) do
            if type(sid) == "number" then
                local _, _, rdy = GetSpellCooldownCompat(sid)
                if rdy == false then
                    cdCnt = cdCnt + 1
                end
            end
        end
        lastPaladinCDCount = cdCnt
    end

    if first then
        if not rootFrame:IsShown() then
            rootFrame:Show()
        end
        local tex = first.icon
        if not tex or tex == "" or tex == 0 then
            tex = "Interface\\Icons\\INV_Misc_QuestionMark"
        end
        mainIcon:SetTexture(tex)
        mainIcon:Show()
        mainBadge:SetText(first.badge or "")

        UpdateKeybindCap(mainKeyCap, first.keybind)

        -- Cooldown / Waiting Timer indicator (always show timer if waiting on cooldown!)
        ApplyCooldownOrStateVisual(mainIcon, mainCooldown, mainTimerText, mainSlot, first, false)
        mainSlot:Show()
    elseif not isLocked then
        if not rootFrame:IsShown() then
            rootFrame:Show()
        end
        mainIcon:SetTexture("Interface\\Icons\\INV_Sword_04")
        mainIcon:SetVertexColor(0.9, 0.9, 0.9)
        mainSlot:SetBackdropBorderColor(1.0, 0.82, 0.0, 0.9)
        mainBadge:SetText("")
        UpdateKeybindCap(mainKeyCap, nil)
        mainCooldown:Clear()
        mainTimerText:SetText("")
        mainTimerText:Hide()
        mainSlot:Show()
    else
        mainCooldown:Clear()
        mainTimerText:SetText("")
        mainTimerText:Hide()
        mainSlot:Hide()
        queueSlot:Hide()
        if rootFrame:IsShown() then
            rootFrame:Hide()
        end
        return
    end

    -- Queue slot (2nd upcoming spell)
    local showQueueNow = IsQueueVisible() and second ~= nil
    if showQueueNow then
        if lastUiQueueMode ~= true then
            lastUiQueueMode = true
            mainSlot:ClearAllPoints()
            mainSlot:SetPoint("LEFT", rootFrame, "LEFT", 4, 4)
            queueSlot:Show()
            rootFrame:SetWidth(96)
        end
        queueIcon:SetTexture(second.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        UpdateKeybindCap(queueKeyCap, second.keybind)
        ApplyCooldownOrStateVisual(queueIcon, queueCooldown, queueTimerText, queueSlot, second, true)
    else
        if lastUiQueueMode ~= false then
            lastUiQueueMode = false
            mainSlot:ClearAllPoints()
            mainSlot:SetPoint("CENTER", rootFrame, "CENTER", 0, 4)
            queueSlot:Hide()
            rootFrame:SetWidth(56)
        end
    end
end

-------------------------------------------------------------------------------
-- Event Wiring & Throttled OnUpdate Ticker
-------------------------------------------------------------------------------
local evFrame = CreateFrame("Frame")
SafeRegisterEvent(evFrame, "PLAYER_LOGIN")
SafeRegisterEvent(evFrame, "PLAYER_TARGET_CHANGED")
SafeRegisterEvent(evFrame, "PLAYER_REGEN_DISABLED")
SafeRegisterEvent(evFrame, "PLAYER_REGEN_ENABLED")
SafeRegisterEvent(evFrame, "UNIT_POWER_UPDATE")
SafeRegisterEvent(evFrame, "ACTIONBAR_SLOT_CHANGED")
SafeRegisterEvent(evFrame, "UPDATE_BINDINGS")
SafeRegisterEvent(evFrame, "SPELL_UPDATE_COOLDOWN")
SafeRegisterEvent(evFrame, "SPELL_UPDATE_USABLE")
SafeRegisterEvent(evFrame, "SPELLS_CHANGED")
SafeRegisterEvent(evFrame, "LEARNED_SPELL_IN_TAB")
SafeRegisterEvent(evFrame, "CHARACTER_POINTS_CHANGED")
SafeRegisterEvent(evFrame, "PLAYER_TALENT_UPDATE")
SafeRegisterEvent(evFrame, "UNIT_SPELLCAST_SENT")
SafeRegisterEvent(evFrame, "UNIT_SPELLCAST_SUCCEEDED")
SafeRegisterEvent(evFrame, "UNIT_SPELLCAST_START")
SafeRegisterEvent(evFrame, "UNIT_AURA")

-- Read-only action bar correlation so combat Secret Values on UNIT_SPELLCAST_* never blind Seal/CD tracking
local function RecordActionPress(spellID, spellName)
    local now = (GetTime and SafeCall(GetTime)) or 0
    if type(now) ~= "number" then now = 0 end
    if spellID and not spellName then
        spellName = GetSpellNameCompat(spellID)
    end
    if spellID or spellName then
        lastActionPressSpellID = spellID
        lastActionPressName = spellName
        lastActionPressTime = now
    end
end

local function RecordActionSlotPress(slot)
    if type(slot) ~= "number" or not GetActionInfo then return end
    local aType, aID, aSubType = SafeCall(GetActionInfo, slot)
    if aSubType == "assistedcombat" or aID == "assistedcombat" then return end
    if aType == "spell" and type(aID) == "number" then
        RecordActionPress(aID, GetSpellNameCompat(aID))
    elseif aType == "macro" and type(aID) == "number" and GetMacroSpell then
        local mSpell = SafeCall(GetMacroSpell, aID)
        if type(mSpell) == "number" then
            RecordActionPress(mSpell, GetSpellNameCompat(mSpell))
        elseif type(mSpell) == "string" and mSpell ~= "" then
            RecordActionPress(spellbookByName[string.lower(mSpell)], mSpell)
        end
    end
end

if hooksecurefunc then
    if type(UseAction) == "function" then
        pcall(hooksecurefunc, "UseAction", function(slot)
            RecordActionSlotPress(slot)
        end)
    end
    if type(ActionButtonDown) == "function" then
        pcall(hooksecurefunc, "ActionButtonDown", function(id)
            if type(id) ~= "number" then return end
            local btn = _G["ActionButton" .. id]
            local slot = (btn and type(btn.action) == "number" and btn.action)
                or (ActionButton_GetPagedID and btn and SafeCall(ActionButton_GetPagedID, btn))
                or (((GetActionBarPage and SafeCall(GetActionBarPage) or 1) - 1) * 12 + id)
            RecordActionSlotPress(slot)
        end)
    end
    if type(MultiActionBarButtonDown) == "function" then
        pcall(hooksecurefunc, "MultiActionBarButtonDown", function(bar, id)
            if type(bar) ~= "string" or type(id) ~= "number" then return end
            local btn = _G[bar .. "Button" .. id]
            local slot = btn and btn.action
            if type(slot) == "number" then
                RecordActionSlotPress(slot)
            end
        end)
    end
    if type(CastSpellByID) == "function" then
        pcall(hooksecurefunc, "CastSpellByID", function(spellID)
            if IsAccessible(spellID) and type(spellID) == "number" then
                RecordActionPress(spellID, GetSpellNameCompat(spellID))
            end
        end)
    end
    if type(CastSpellByName) == "function" then
        pcall(hooksecurefunc, "CastSpellByName", function(spellName)
            if IsAccessible(spellName) and type(spellName) == "string" and spellName ~= "" then
                local clean = spellName:gsub("%(.*%)", ""):gsub("^%s+", ""):gsub("%s+$", "")
                if clean ~= "" then
                    local sid = spellbookByName[string.lower(clean)]
                    RecordActionPress((type(sid) == "number") and sid or nil, clean)
                end
            end
        end)
    end
end

evFrame:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4, arg5)
    local now = (GetTime and SafeCall(GetTime)) or 0
    if type(now) ~= "number" then now = 0 end

    if event == "UNIT_SPELLCAST_SENT" and IsAccessible(arg1) and arg1 == "player" then
        -- Blizzard signature: UNIT_SPELLCAST_SENT(unit, target, castGUID, spellID) - never read arg2 target as spell name
        local sentID = (IsAccessible(arg4) and type(arg4) == "number" and arg4)
            or (IsAccessible(arg3) and type(arg3) == "number" and arg3)
            or nil
        local sentName = sentID and GetSpellNameCompat(sentID) or nil
        if not sentID and (now - lastActionPressTime) < 1.8 then
            sentID = lastActionPressSpellID
            sentName = lastActionPressName
        end
        if sentID or (sentName and sentName ~= "") then
            lastSentSpellID = sentID
            lastSentName = sentName
            lastSentTime = now
            if IsPaladinSealSpellOrBuff(sentName, sentID) then
                activeSealGraceUntil = math.max(activeSealGraceUntil, now + 3.0)
                combatTrackedSealUntil = math.max(combatTrackedSealUntil, now + observedSealDuration)
                activeSealIsCrusader = IsCrusaderSeal(sentName, sentID)
            end
        end
    elseif event == "UNIT_SPELLCAST_START" and IsAccessible(arg1) and arg1 == "player" then
        lastCastStartTime = now
        local stID = (IsAccessible(arg3) and type(arg3) == "number" and arg3)
            or (IsAccessible(arg5) and type(arg5) == "number" and arg5)
            or nil
        local stName = stID and GetSpellNameCompat(stID)
            or (IsAccessible(arg2) and type(arg2) == "string" and not arg2:match("^Cast%-") and arg2 ~= "" and arg2)
            or nil
        if stID or stName then
            lastSentSpellID = stID
            lastSentName = stName
            lastSentTime = now
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and IsAccessible(arg1) and arg1 == "player" then
        local spellName, spellID = nil, nil
        if IsAccessible(arg3) and type(arg3) == "number" then
            -- Modern Retail / 1.60.1 signature: arg1="player", arg2=castGUID, arg3=spellID
            spellID = arg3
            spellName = GetSpellNameCompat(spellID)
        elseif IsAccessible(arg2) and type(arg2) == "string" and not arg2:match("^Cast%-") and arg2 ~= "" and (type(arg3) ~= "number") then
            -- Legacy 3.3.5 / Classic signature: arg1="player", arg2=spellName, arg3=spellRank, arg4=lineID, arg5=spellID
            spellName = arg2
            if IsAccessible(arg5) and type(arg5) == "number" then
                spellID = arg5
            elseif IsAccessible(arg4) and type(arg4) == "number" then
                spellID = arg4
            end
        elseif IsAccessible(arg2) and type(arg2) == "number" then
            spellID = arg2
            spellName = GetSpellNameCompat(spellID)
        end

        if not spellID and lastSentSpellID and (now - lastSentTime) < 2.0 then
            spellID = lastSentSpellID
        end
        if (not spellName or spellName == "") and lastSentName and lastSentName ~= "" and (now - lastSentTime) < 2.0 then
            spellName = lastSentName
        end
        if not spellID and (not spellName or spellName == "") and (now - lastActionPressTime) < 2.0 then
            spellID = lastActionPressSpellID
            spellName = lastActionPressName
        end
        if (not spellName or spellName == "") and spellID then
            spellName = GetSpellNameCompat(spellID)
        end

        -- Secret-combat fallback: if Blizzard masked spellID in UNIT_SPELLCAST_* on an instant GCD cast
        -- right after recommending SIGILLO and no cooldown spell just triggered, treat it as the Seal
        if not spellID and (not spellName or spellName == "") and (now - lastCastStartTime) > 0.35 and (now - lastRecommendedSealTime) < 2.5 then
            local cdCntNow = 0
            for _, sid in pairs(trackedPaladinCDs) do
                if type(sid) == "number" then
                    local _, _, rdy = GetSpellCooldownCompat(sid)
                    if rdy == false then cdCntNow = cdCntNow + 1 end
                end
            end
            if cdCntNow <= lastPaladinCDCount then
                spellID = lastRecommendedSealID
                spellName = spellID and GetSpellNameCompat(spellID) or "Seal"
            end
        end

        if spellID then lastCastSpellID = spellID end
        lastCastTime = now
        if spellName and spellName ~= "" then lastCastName = spellName end
        if (spellID or (spellName and spellName ~= "")) and FP.RecordSpellCastCooldown then
            FP.RecordSpellCastCooldown(spellID, spellName)
        end

        -- Populate combat-secret aura/DoT trackers across ALL classes on cast completion
        local lowCastName = (type(spellName) == "string" and spellName ~= "") and string.lower(spellName) or nil
        if lowCastName then
            local selfInfo = CAST_SELF_BUFF_DURATIONS[lowCastName]
            if selfInfo then
                combatSelfBuffUntil[selfInfo.key] = now + selfInfo.dur
            end
            local debuffInfo = CAST_TARGET_DEBUFF_DURATIONS[lowCastName]
            if debuffInfo and UnitExists and SafeBoolean(SafeCall(UnitExists, "target"), false) then
                local rawG = UnitGUID and SafeCall(UnitGUID, "target")
                local tgtG = IsSafeStr(rawG) and rawG or "target"
                combatTargetDebuffUntil[tgtG .. ":" .. debuffInfo.key] = now + debuffInfo.dur
            end
        end

        if IsJudgementSpell(spellName, spellID) then
            activeSealGraceUntil = 0
            if activeSealIsCrusader and UnitExists and SafeBoolean(SafeCall(UnitExists, "target"), false) then
                local rawG = UnitGUID and SafeCall(UnitGUID, "target")
                local tgtG = IsSafeStr(rawG) and rawG or "target"
                combatTargetDebuffUntil[tgtG .. ":crusader"] = now + 20.0
            end
            hadLiveSealBeforeJudgement = (lastKnownSealMatchedAt > 0 and (now - lastKnownSealMatchedAt) < 1.5)
            pendingJudgementVerifyAt = hadLiveSealBeforeJudgement and (now + 0.45) or 0
            if sealConsumedByJudgement == true or judgementRequiresSeal == true then
                combatTrackedSealUntil = 0
                lastConfirmedSealUntil = 0
                activeSealIsCrusader = false
            end
        elseif IsPaladinSealSpellOrBuff(spellName, spellID) then
            activeSealGraceUntil = now + 3.0
            combatTrackedSealUntil = now + observedSealDuration
            activeSealIsCrusader = IsCrusaderSeal(spellName, spellID)
        end
    end

    if event == "PLAYER_TARGET_CHANGED" then
        for k in pairs(combatTargetDebuffUntil) do
            if type(k) == "string" and k:sub(1, 7) == "target:" then
                combatTargetDebuffUntil[k] = nil
            end
        end
    end

    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        local s = GetSettings()
        if not s.rotationSingleIconV3 then
            s.rotationSingleIconV3 = true
            s.rotationShowQueue = false
        end
        activeSealGraceUntil = 0
        combatTrackedSealUntil = 0
        lastConfirmedSealUntil = 0
        activeSealIsCrusader = false
    end

    if event == "ACTIONBAR_SLOT_CHANGED" or event == "UPDATE_BINDINGS" then
        InvalidateKeybindCache()
    end

    if event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB" or event == "PLAYER_TALENT_UPDATE" or event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        InvalidateRotationCaches()
        InvalidateKeybindCache()
        cachedPaladinSeals = nil
        cachedJudgementSpell = nil
    end
    if event == "UNIT_AURA" and IsAccessible(arg1) and arg1 == "player" then
        SyncPaladinSealPassive()
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_ENTERING_WORLD" then
        SyncPaladinSealPassive()
    end
    pcall(UpdateRotationUI)
end)

local elapsedSum = 0
evFrame:SetScript("OnUpdate", function(self, elapsed)
    elapsedSum = elapsedSum + (elapsed or 0)
    if elapsedSum >= 0.1 then -- Responsive 10 FPS rotation check
        elapsedSum = 0
        pcall(UpdateRotationUI)
    end
end)

-------------------------------------------------------------------------------
-- Public API & Commands
-------------------------------------------------------------------------------
function FP:ToggleRotationAdvisor(forceState)
    local s = GetSettings()
    if forceState ~= nil then
        s.enableRotationAdvisor = forceState
    else
        s.enableRotationAdvisor = not (s.enableRotationAdvisor ~= false)
    end
    UpdateRotationUI()
    local st = s.enableRotationAdvisor and "|cff00ff00ATTIVATO|r" or "|cffff0000DISATTIVATO|r"
    FP:Print("Consigliere Rotazione Spell: " .. st)
end

function FP:SetRotationAdvisorLocked(isLocked)
    local s = GetSettings()
    s.rotationLocked = isLocked
    UpdateRotationUI()
    local st = s.rotationLocked and "|cff00ff00BLOCCATO|r" or "|cffffd100SBLOCCATO|r"
    FP:Print("Rotazione Spell: " .. st)
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function FP:ResetRotationAdvisorPos()
    local s = GetSettings()
    s.rotationPos = nil
    rootFrame.posLoaded = false
    rootFrame:ClearAllPoints()
    rootFrame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    UpdateRotationUI()
    FP:Print("Posizione Rotazione Spell reimpostata al centro.")
end

function FP:RefreshRotationAdvisor()
    UpdateRotationUI()
end

function FP:DumpRotationDebug()
    local ctx = GetPlayerCombatContext()
    local cands = BuildRotation(ctx)
    local now = (GetTime and SafeCall(GetTime)) or 0
    local talentCount = 0
    if type(ctx.talents) == "table" then
        for _ in pairs(ctx.talents) do talentCount = talentCount + 1 end
    end
    FP:Print(string.format("|cffffd100[Rotation Debug]|r class=%s tab=%s (%s, %d talenti) role=%s shield=%s combat=%s speed=%.2f",
        tostring(ctx.classTag), tostring(ctx.tabIdx), tostring(ctx.ptsStr or "-"), talentCount, tostring(ctx.role), tostring(ctx.isShieldEquipped), tostring(ctx.inCombat), ctx.mainSpeed or 0))
    FP:Print(string.format("  sealRestricted=%s anySec=%s slots=%s/%s live=%s combatTrack=%.1fs obsDur=%.0fs grace=%.1fs consumed=%s",
        tostring(lastSealDebug.aurasRestricted), tostring(lastSealDebug.anySealSecret), tostring(lastSealDebug.readableSlots), tostring(lastSealDebug.totalSlots),
        tostring(lastSealDebug.matchedLive), math.max(0, combatTrackedSealUntil - now), observedSealDuration, math.max(0, activeSealGraceUntil - now), tostring(sealConsumedByJudgement)))
    FP:Print(string.format("  lastCast=%s(%s) lastAction=%s(%s) spellbook: hs=%s sr=%s sf=%s",
        tostring(lastCastName), tostring(lastCastSpellID),
        tostring(lastActionPressName), tostring(lastActionPressSpellID),
        tostring(spellbookByName["holy strike"] or spellbookByName["colpo sacro"]),
        tostring(spellbookByName["seal of righteousness"] or spellbookByName["sigillo della rettitudine"] or spellbookByName["sigillo dell'integrità"]),
        tostring(spellbookByName["seal of fury"] or spellbookByName["sigillo della furia"])))
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local summary = {}
        for i = 1, 8 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or type(a) ~= "table" then break end
            local okR, label = pcall(function()
                local n = IsAccessible(a.name) and a.name or "[SECRET]"
                local sid = IsAccessible(a.spellId) and tostring(a.spellId) or "?"
                return tostring(n) .. "(" .. sid .. ")"
            end)
            summary[#summary + 1] = okR and label or "[ERR]"
        end
        FP:Print("  playerBuffs: " .. (#summary > 0 and table.concat(summary, ", ") or "(none)"))
    end
    for i = 1, math.min(4, #cands) do
        local c = cands[i]
        FP:Print(string.format("  #%d: %s (%s) ready=%s rem=%.1f dur=%.1f durObj=%s usable=%s noMana=%s range=%s",
            i, tostring(c.name), tostring(c.spellID), tostring(c.isReady), c.remaining or 0, c.duration or 0,
            tostring(c.durationObj ~= nil), tostring(c.usable), tostring(c.noMana), tostring(c.inRange)))
    end
end

BuildDefaultPresetSteps = function(ctx)
    ctx = ctx or GetPlayerCombatContext()
    local sp = DetectSpecProfile(ctx)
    local cls = ctx.classTag
    local steps = {}

    local function Push(sid, badge, condition, desc)
        if not sid then return end
        local sName = GetSpellNameCompat(sid)
        if not sName or sName == "" then return end
        steps[#steps + 1] = {
            spellID   = sid,
            spellName = sName,
            badge     = badge or "NEXT",
            condition = condition or "always",
            desc      = desc or sName,
            enabled   = true,
        }
    end

    if cls == "PALADIN" then
        local sealRighteous, sealFury, sealCommand, sealVengeance, sealWisdom, sealCrusader, judgement = ResolvePaladinSealSpells()
        local holyStrike      = FindBestSpellInRanks({ 680, 10332 }, { "Holy Strike", "Colpo Sacro", "Assalto Sacro" })
        local holyShield      = FindBestSpellInRanks({ 20925, 20927, 20928, 27179, 48952 }, { "Holy Shield", "Scudo Sacro" })
        local crusaderStrike  = FindBestSpellInRanks({ 35395 }, { "Crusader Strike", "Assalto del Crociato" })
        local consecrate      = FindBestSpellInRanks({ 26573, 20116, 20922, 20923, 20924, 27173, 48819 }, { "Consecration", "Consacrazione" })
        local hammerOfWrath   = FindBestSpellInRanks({ 24275, 24274, 24239, 27180, 48806 }, { "Hammer of Wrath", "Martello dell'Ira" })
        local exorcism        = FindBestSpellInRanks({ 879, 5614, 5615, 10312, 10313, 10314, 27138, 48801 }, { "Exorcism", "Esorcismo" })

        if sp.isProt then
            Push(holyShield, "DIFESA", "self_buff_missing", "Holy Shield")
            Push((ctx.role == "TANK" and sealFury) or sealRighteous or sealFury, "SIGILLO", "no_seal", "Sigillo Principale")
            Push(judgement, "GIUDIZIO", "always", "Judgement")
            Push(holyStrike, "STRIKE", "always", "Holy Strike")
            Push(hammerOfWrath, "ESECUZIONE", "target_hp_lt_20", "Hammer of Wrath")
            Push(consecrate, "AOE", "mana_gt_25", "Consacrazione")
            Push(exorcism, "BURST", "demon_undead", "Esorcismo")
        else
            local mainSeal = (sp.isRet and sealCommand and ctx.mainSpeed >= 2.9) and sealCommand or (sealRighteous or sealCommand or sealFury)
            local altSeal = (mainSeal == sealCommand) and (sealRighteous or sealFury) or (sealCommand or sealFury)
            Push(sealCrusader, "CROCIATO", "opener_crusader", "Opener Crociato")
            Push(judgement, "GIUDIZIO", "crusader_judge", "Giudica Crociato")
            Push(mainSeal, "SIGILLO", "no_seal", "Sigillo da Danno")
            Push(altSeal, "UNSEAL", "unsealed_3_stacks", "Unsealed Wrath (3 Echo)")
            Push(hammerOfWrath, "ESECUZIONE", "target_hp_lt_20", "Hammer of Wrath")
            Push(judgement, "GIUDIZIO", "always", "Judgement")
            Push(holyStrike, "STRIKE", "always", "Holy Strike")
            Push(crusaderStrike, "STRIKE", "always", "Crusader Strike")
            Push(exorcism, "PROC", "demon_undead", "Esorcismo")
            Push(consecrate, "AOE", "mana_gt_25", "Consacrazione")
        end
    elseif cls == "WARRIOR" then
        local battleShout    = FindBestSpellInRanks({ 6673, 5242, 6192, 11549, 11550, 11551, 25289, 2048, 47436 }, { "Battle Shout", "Urlo di Battaglia" })
        local execute        = FindBestSpellInRanks({ 5308, 20658, 20660, 20661, 20662, 25236, 47471 }, { "Execute", "Esecuzione" })
        local shieldSlam     = FindBestSpellInRanks({ 23922, 23923, 23924, 23925, 25258, 47488 }, { "Shield Slam", "Colpo di Scudo" })
        local revenge        = FindBestSpellInRanks({ 6572, 6574, 7379, 11600, 11601, 25288, 57823 }, { "Revenge", "Rivincita" })
        local shieldBlock    = FindBestSpellInRanks({ 2565 }, { "Shield Block", "Blocco con lo Scudo" })
        local sunder         = FindBestSpellInRanks({ 7386, 7405, 8380, 11596, 11597, 25225 }, { "Sunder Armor", "Fendi Armatura" })
        local thunderClap    = FindBestSpellInRanks({ 6343, 8198, 8204, 8205, 11580, 11581, 25264, 47502 }, { "Thunder Clap", "Tuono" })
        local mortalStrike   = FindBestSpellInRanks({ 12294, 21551, 21552, 21553, 25248, 30330, 47486 }, { "Mortal Strike", "Assalto Mortale" })
        local spearingStrike = FindBestSpellInRanks({}, { "Spearing Strike", "Colpo Perforante" })
        local overpower      = FindBestSpellInRanks({ 7384, 7887, 11584, 11585 }, { "Overpower", "Sopraffazione" })
        local bloodthirst    = FindBestSpellInRanks({ 23881, 23892, 23893, 23894, 25251, 30335 }, { "Bloodthirst", "Sete di Sangue" })
        local whirlwind      = FindBestSpellInRanks({ 1680 }, { "Whirlwind", "Turbine" })
        local victoryRush    = FindBestSpellInRanks({ 34428 }, { "Victory Rush", "Frenesia della Vittoria" })
        local rend           = FindBestSpellInRanks({ 772, 6546, 6547, 6548, 11572, 11573, 11574, 25208, 47465 }, { "Rend", "Lacerazione" })
        local slam           = FindBestSpellInRanks({ 1464, 8820, 11604, 11605, 25241, 25242, 47475 }, { "Slam", "Contusione" })
        local heroicStrike   = FindBestSpellInRanks({ 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286, 47450 }, { "Heroic Strike", "Assalto Eroico" })

        Push(battleShout, "BUFF", "self_buff_missing")
        Push(execute, "EXECUTE", "target_hp_lt_20")
        Push(victoryRush, "PROC", "usable_proc")
        if sp.isProt then
            Push(shieldBlock, "DIFESA", "self_buff_missing")
            Push(shieldSlam, "MINACCIA", "always")
            Push(revenge, "PROC", "usable_proc")
            Push(sunder, "SUNDER", "target_debuff_missing")
            Push(thunderClap, "AOE", "always")
        elseif sp.isFury then
            Push(bloodthirst, "BURST", "always")
            Push(whirlwind, "AOE", "usable_proc")
            Push(overpower, "PROC", "usable_proc")
            Push(spearingStrike, "STRIKE", "usable_proc")
        else
            Push(overpower, "PROC", "usable_proc")
            Push(mortalStrike, "BURST", "always")
            Push(rend, "DOT", "target_debuff_missing")
            Push(spearingStrike, "STRIKE", "usable_proc")
            Push(slam, "FILLER", sp.hasSlamTalent and "always" or "usable_proc")
            Push(whirlwind, "AOE", "usable_proc")
        end
        Push(heroicStrike, "RABBIA", "power_gt_50")
    elseif cls == "MAGE" then
        local arcaneBlast    = FindBestSpellInRanks({ 30451, 42894, 42896, 42897 }, { "Arcane Blast", "Detonazione Arcana" })
        local arcaneWrath    = FindBestSpellInRanks({}, { "Arcane Wrath", "Ira Arcana" })
        local arcaneMissiles = FindBestSpellInRanks({ 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345, 42846 }, { "Arcane Missiles", "Dardi Arcani" })
        local pyroblast      = FindBestSpellInRanks({ 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809, 27132, 33938, 42891 }, { "Pyroblast", "Pirosfera" })
        local scorch         = FindBestSpellInRanks({ 2948, 8444, 8445, 8446, 10205, 10206, 10207, 27074, 42859 }, { "Scorch", "Bruciatura" })
        local fireball       = FindBestSpellInRanks({ 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306, 42833 }, { "Fireball", "Palla di Fuoco" })
        local fireBlast      = FindBestSpellInRanks({ 2136, 2137, 2138, 8412, 8413, 10197, 10199, 10200, 27079, 42873 }, { "Fire Blast", "Detonazione di Fuoco" })
        local iceBarrier     = FindBestSpellInRanks({ 11426, 13031, 13032, 13033, 27134, 43039 }, { "Ice Barrier", "Barriera di Ghiaccio" })
        local coneOfCold     = FindBestSpellInRanks({ 120, 8492, 10159, 10160, 10161, 27087, 42931 }, { "Cone of Cold", "Cono di Freddo" })
        local iceLance       = FindBestSpellInRanks({ 30455, 42913, 42914 }, { "Ice Lance", "Lancia di Ghiaccio" })
        local frostbolt      = FindBestSpellInRanks({ 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304, 42842 }, { "Frostbolt", "Dardo di Gelo" })

        if sp.isArcane and (arcaneBlast or arcaneWrath) then
            Push(arcaneBlast, "NUKE", "always")
            Push(arcaneWrath, "BURST", "always")
            Push(arcaneMissiles, "PROC", "always")
            Push(fireBlast, "FINISHER", "target_hp_lt_20")
        elseif sp.isFire then
            Push(pyroblast, "PROC", "target_hp_gt_35")
            Push(scorch, "DEBUFF", "target_debuff_missing")
            Push(fireBlast, "INSTANT", "always")
            Push(fireball, "NUKE", "always")
        else
            Push(iceBarrier, "BUFF", "self_buff_missing")
            Push(coneOfCold, "SHATTER", "always")
            Push(iceLance, "CRIT", "always")
            Push(frostbolt, "NUKE", "always")
            Push(fireBlast, "INSTANT", "target_hp_lt_20")
        end
    elseif cls == "ROGUE" then
        local sliceAndDice = FindBestSpellInRanks({ 5171, 6774 }, { "Slice and Dice", "Affettamento" })
        local deathMark    = FindBestSpellInRanks({}, { "Death Mark", "Marchio della Morte" })
        local mutilate     = FindBestSpellInRanks({ 1329, 34411, 34412, 34413, 48663, 48666 }, { "Mutilate", "Mutilazione" })
        local envenom      = FindBestSpellInRanks({ 32645, 32684, 57992, 57993 }, { "Envenom", "Avvelenamento" })
        local rupture      = FindBestSpellInRanks({ 1943, 8639, 8640, 11273, 11274, 11275, 26867, 48672 }, { "Rupture", "Perforazione" })
        local eviscerate   = FindBestSpellInRanks({ 2098, 6747, 8623, 8624, 11299, 11300, 11301, 26865, 48668 }, { "Eviscerate", "Sventramento" })
        local hemorrhage   = FindBestSpellInRanks({ 16511, 17347, 17348, 26864, 48660 }, { "Hemorrhage", "Emorragia" })
        local shank        = FindBestSpellInRanks({}, { "Shank" })
        local sinister     = FindBestSpellInRanks({ 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294, 26861, 48638 }, { "Sinister Strike", "Assalto Funesto" })
        local riposte      = FindBestSpellInRanks({ 14251 }, { "Riposte", "Risposta" })

        Push(riposte, "PROC", "usable_proc")
        Push(sliceAndDice, "BUFF", "cp_gte_1")
        Push(shank, "VENOM", "usable_proc")
        if sp.isSubtlety then
            Push(deathMark, "BURST", "cp_gte_4")
            Push(rupture, "DOT", "cp_gte_4")
            Push(eviscerate, "FINISHER", "cp_gte_4")
            Push(hemorrhage, "BUILDER", "always")
        elseif sp.isAssassination then
            Push(envenom, "FINISHER", "cp_gte_4")
            Push(eviscerate, "FINISHER", "cp_gte_4")
            Push(mutilate, "BUILDER", "always")
        else
            Push(eviscerate, "FINISHER", "cp_gte_4")
            Push(sinister, "BUILDER", "always")
        end
    elseif cls == "WARLOCK" then
        local agony      = FindBestSpellInRanks({ 980, 1014, 6217, 11711, 11712, 11713, 27218, 47864 }, { "Bane of Agony", "Curse of Agony", "Maledizione dell'Agonia", "Anatema dell'Agonia" })
        local corruption = FindBestSpellInRanks({ 172, 6222, 6223, 7648, 11671, 11672, 25311, 27216, 47813 }, { "Corruption", "Corruzione" })
        local siphonLife = FindBestSpellInRanks({ 18265, 18879, 18880, 18881, 27264, 30911 }, { "Siphon Life", "Aspirazione Vitale", "Risucchio Vitale" })
        local immolate   = FindBestSpellInRanks({ 348, 707, 1094, 2941, 11665, 11667, 11668, 27215, 47811 }, { "Immolate", "Immolazione" })
        local wrack      = FindBestSpellInRanks({}, { "Wrack", "Strazio" })
        local conflag    = FindBestSpellInRanks({ 17962 }, { "Conflagrate", "Conflagrazione" })
        local incinerate = FindBestSpellInRanks({ 29722, 32231, 47837, 47838 }, { "Incinerate", "Incenerimento" })
        local shadowburn = FindBestSpellInRanks({ 17877, 18867, 18868, 18869, 18870, 18871, 27263, 30546, 47827 }, { "Shadowburn", "Bruciatura dell'Ombra" })
        local shadowbolt = FindBestSpellInRanks({ 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307, 27209, 47809 }, { "Shadow Bolt", "Dardo d'Ombra" })
        local drainSoul  = FindBestSpellInRanks({ 1120, 8288, 8289, 11675, 27217, 47855 }, { "Drain Soul", "Risucchio d'Anima" })

        Push(drainSoul, "SHARD", "target_hp_lt_20")
        if sp.isDestro then
            Push(immolate, "DOT", "target_debuff_missing")
            Push(conflag, "BURST", "usable_proc")
            Push(shadowburn, "FINISHER", "target_hp_lt_35")
            Push(incinerate or shadowbolt, "NUKE", "always")
        else
            Push(agony, "DOT", "target_debuff_missing")
            Push(corruption, "DOT", "target_debuff_missing")
            Push(siphonLife, "DOT", "target_debuff_missing")
            Push(wrack, "WRACK", "always")
            Push(shadowbolt, "NUKE", "always")
        end
    elseif cls == "PRIEST" then
        local swp        = FindBestSpellInRanks({ 589, 594, 970, 992, 2767, 10892, 10893, 10894, 25368, 48125 }, { "Shadow Word: Pain", "Parola d'Ombra: Dolore" })
        local devPlague  = FindBestSpellInRanks({ 2944, 19276, 19277, 19278, 19279, 19280, 25467, 48300 }, { "Devouring Plague", "Piaga Divoratrice" })
        local mindBlast  = FindBestSpellInRanks({ 8092, 8102, 8103, 8104, 10945, 10946, 10947, 25375, 48127 }, { "Mind Blast", "Detonazione Mentale" })
        local swd        = FindBestSpellInRanks({ 32379, 32996, 48158 }, { "Shadow Word: Death", "Parola d'Ombra: Morte" })
        local mindFlay   = FindBestSpellInRanks({ 15407, 17311, 17312, 17313, 17314, 18807, 25387, 48156 }, { "Mind Flay", "Tortura Mentale" })
        local holyFire   = FindBestSpellInRanks({ 14914, 15262, 15263, 15264, 15265, 15266, 15267, 25384, 48135 }, { "Holy Fire", "Fuoco Sacro" })
        local penance    = FindBestSpellInRanks({ 47540, 53005, 53006, 53007 }, { "Penance", "Penitenza" })
        local smite      = FindBestSpellInRanks({ 585, 591, 598, 984, 1004, 6060, 10933, 10934, 25364, 48123 }, { "Smite", "Punizione" })

        Push(swd, "ESECUZIONE", "target_hp_lt_20")
        if sp.isShadow or mindFlay then
            Push(swp, "DOT", "target_debuff_missing")
            Push(devPlague, "DOT", "target_debuff_missing")
            Push(mindBlast, "BURST", "always")
            Push(mindFlay or smite, "CHANNEL", "always")
        else
            Push(holyFire, "DOT", "target_debuff_missing")
            Push(swp, "DOT", "target_debuff_missing")
            Push(penance, "CHANNEL", "always")
            Push(smite, "NUKE", "always")
            Push(mindBlast, "BURST", "always")
        end
    elseif cls == "HUNTER" then
        local summonHawk   = FindBestSpellInRanks({}, { "Summon Hawk", "Evoca Falco" })
        local mark         = FindBestSpellInRanks({ 1130, 14323, 14324, 14325, 53338 }, { "Hunter's Mark", "Marchio del Cacciatore" })
        local sting        = FindBestSpellInRanks({ 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, 27016, 49001 }, { "Serpent Sting", "Morso del Serpente" })
        local sniperShot   = FindBestSpellInRanks({}, { "Sniper Shot", "Tiro da Cecchino" })
        local aimed        = FindBestSpellInRanks({ 19434, 20900, 20901, 20902, 20903, 20904, 27065, 49050 }, { "Aimed Shot", "Tiro Mirato" })
        local multi        = FindBestSpellInRanks({ 2643, 14288, 14289, 14290, 25294, 27021, 49048 }, { "Multi-Shot", "Tiro Multiplo" })
        local arcane       = FindBestSpellInRanks({ 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287, 27019, 49045 }, { "Arcane Shot", "Tiro Arcano" })
        local striderKick  = FindBestSpellInRanks({}, { "Strider Kick" })
        local mongooseBite = FindBestSpellInRanks({ 1495, 14269, 14270, 14271, 36916, 53339 }, { "Mongoose Bite", "Morso della Mangusta" })
        local raptorStrike = FindBestSpellInRanks({ 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266, 27014, 48996 }, { "Raptor Strike", "Assalto del Rapace" })

        Push(mark, "MARK", "target_debuff_missing")
        Push(sting, "DOT", "target_debuff_missing")
        Push(summonHawk, "HAWK", "always")
        if sp.isSurvival then
            Push(mongooseBite, "MELEE", "usable_proc")
            Push(raptorStrike, "MELEE", "always")
            Push(striderKick, "MELEE", "always")
        end
        Push(sniperShot, "BURST", "always")
        Push(aimed, "BURST", "always")
        Push(multi, "BURST", "always")
        Push(arcane, "INSTANT", "always")
    elseif cls == "DRUID" then
        local faerieFire    = FindBestSpellInRanks({ 770, 778, 9749, 9907, 16857, 17390, 17391, 17392, 26993 }, { "Faerie Fire", "Faerie Fire (Feral)", "Fuoco Fatato" })
        local primalBite    = FindBestSpellInRanks({}, { "Primal Bite", "Morso Primordiale" })
        local lacerate      = FindBestSpellInRanks({ 33745, 48567, 48568 }, { "Lacerate", "Lacerazione" })
        local swipe         = FindBestSpellInRanks({ 779, 780, 769, 9754, 9908, 26997, 48562 }, { "Swipe", "Swipe (Bear)", "Spazzata" })
        local maul          = FindBestSpellInRanks({ 6807, 6808, 6809, 6810, 9745, 9880, 9881, 26996, 48480 }, { "Maul", "Zampata" })
        local shiftingPower = FindBestSpellInRanks({}, { "Shifting Power", "Potere Mutevole", "Potere Trasformante" })
        local rake          = FindBestSpellInRanks({ 1822, 1823, 1824, 9904, 27003, 48574 }, { "Rake", "Graffio" })
        local rip           = FindBestSpellInRanks({ 1079, 9492, 9493, 9752, 9894, 9896, 27008, 49800 }, { "Rip", "Squarcio" })
        local ferocious     = FindBestSpellInRanks({ 22568, 22827, 22828, 22829, 31018, 24248, 48577 }, { "Ferocious Bite", "Morso Feroce" })
        local claw          = FindBestSpellInRanks({ 1082, 3029, 5201, 9849, 9850, 27000, 48570 }, { "Claw", "Artiglio" })
        local insectSwarm   = FindBestSpellInRanks({ 5570, 24974, 24975, 24976, 24977, 27013, 48468 }, { "Insect Swarm", "Sciame d'Insetti" })
        local moonfire      = FindBestSpellInRanks({ 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835, 26988, 48463 }, { "Moonfire", "Fuoco Lunare" })
        local wrath         = FindBestSpellInRanks({ 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912, 26985, 48461 }, { "Wrath", "Ira" })
        local starfire      = FindBestSpellInRanks({ 2912, 8949, 8950, 8951, 9875, 9876, 25298, 26986, 48465 }, { "Starfire", "Fuoco Stellare" })

        if ctx.powerType == 1 then
            Push(primalBite, "THREAT", "always")
            Push(faerieFire, "DEBUFF", "target_debuff_missing")
            Push(lacerate, "DOT", "target_debuff_missing")
            Push(swipe, "AOE", "always")
            Push(maul, "RAGE", "power_gt_50")
        elseif sp.isFeral then
            Push(shiftingPower, "ENERGY", "always")
            Push(faerieFire, "DEBUFF", "target_debuff_missing")
            Push(rake, "DOT", "target_debuff_missing")
            Push(rip, "FINISHER", "cp_gte_4")
            Push(ferocious, "FINISHER", "cp_gte_4")
            Push(primalBite or claw, "BUILDER", "always")
        else
            Push(insectSwarm, "DOT", "target_debuff_missing")
            Push(moonfire, "DOT", "target_debuff_missing")
            Push(wrath, "NUKE", "always")
            Push(starfire, "ECLIPSE", "always")
        end
    elseif cls == "SHAMAN" then
        local lightShield = FindBestSpellInRanks({ 324, 325, 905, 945, 8134, 10431, 10432, 25469, 25472, 49281 }, { "Lightning Shield", "Scudo di Fulmini" })
        local flameShock  = FindBestSpellInRanks({ 8050, 8052, 8053, 10447, 10448, 29228, 25457, 49233 }, { "Flame Shock", "Folgore del Fuoco" })
        local earthShock  = FindBestSpellInRanks({ 8042, 8044, 8045, 8046, 10412, 10413, 10414, 25454, 49231 }, { "Earth Shock", "Folgore della Terra" })
        local fireNova    = FindBestSpellInRanks({ 1535, 8498, 8499, 11314, 11315, 25546, 25547, 61649, 61657 }, { "Fire Nova", "Nova di Fuoco", "Esplosione di Fuoco" })
        local chainLight  = FindBestSpellInRanks({ 421, 930, 2860, 10605, 25442, 49271 }, { "Chain Lightning", "Catena di Fulmini" })
        local lightning   = FindBestSpellInRanks({ 403, 529, 548, 915, 943, 6041, 10391, 10392, 25449, 49238 }, { "Lightning Bolt", "Dardo Fulminante" })
        local stormstrike = FindBestSpellInRanks({ 17364 }, { "Stormstrike", "Assalto della Tempesta" })

        Push(lightShield, "BUFF", "self_buff_missing")
        if sp.isEnhancement then
            Push(stormstrike, "BURST", "always")
            Push(flameShock, "DOT", "target_debuff_missing")
            Push(earthShock, "SHOCK", "always")
            Push(fireNova, "AOE", "usable_proc")
        else
            Push(flameShock, "DOT", "target_debuff_missing")
            Push(chainLight, "BURST", "mana_gt_25")
            Push(lightning, "NUKE", "always")
            Push(earthShock, "SHOCK", "always")
        end
    end

    return steps
end

FP._Rot = {
    ACCENT                 = ACCENT,
    ROTATION_CONDITIONS    = ROTATION_CONDITIONS,
    GetSettings            = GetSettings,
    GetPlayerCombatContext = GetPlayerCombatContext,
    GetCustomRotationsDB   = GetCustomRotationsDB,
    GetSpecProfileKey      = GetSpecProfileKey,
    GetSpecDisplayName     = GetSpecDisplayName,
    BuildDefaultPresetSteps = BuildDefaultPresetSteps,
    BuildRotation          = BuildRotation,
    ResolveStepSpellID     = ResolveStepSpellID,
    GetKnownActiveSpells   = GetKnownActiveSpells,
    GetSpellNameCompat     = GetSpellNameCompat,
    GetSpellTextureCompat  = GetSpellTextureCompat,
    UpdateUI               = UpdateRotationUI,
}

SLASH_NKROTDEBUG1 = "/nkrotdebug"
SlashCmdList["NKROTDEBUG"] = function()
    FP:DumpRotationDebug()
end
