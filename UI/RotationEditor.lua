-- NexusKit - UI/RotationEditor.lua
-- Per-character / per-spec Custom Rotation Priority Editor embedded inside Settings -> Advisor Rotazione
local addonName, FP = ...

local R = FP._Rot
if not R then return end

local ACCENT = R.ACCENT or { r = 1.00, g = 0.82, b = 0.00 }
local CONDITIONS = R.ROTATION_CONDITIONS or {}

local COND_BY_ID = {}
for idx, c in ipairs(CONDITIONS) do
    COND_BY_ID[c.id] = { idx = idx, label = c.label, desc = c.desc }
end

local BADGE_BY_COND = {
    opener_crusader       = "CROCIATO",
    crusader_judge        = "GIUDIZIO",
    no_seal               = "SIGILLO",
    unsealed_3_stacks     = "UNSEAL",
    target_hp_lt_20       = "ESECUZIONE",
    self_buff_missing     = "BUFF",
    target_debuff_missing = "DOT",
    usable_proc           = "PROC",
}

local function GetBadgeForCondition(condId)
    return BADGE_BY_COND[condId] or "CUSTOM"
end

local function CopySteps(src)
    local out = {}
    for _, st in ipairs(src or {}) do
        out[#out + 1] = {
            spellID   = st.spellID,
            spellName = st.spellName,
            badge     = st.badge,
            condition = st.condition or "always",
            desc      = st.desc,
            enabled   = (st.enabled ~= false),
        }
    end
    return out
end

local function EnsureActiveProfile(seedIfEmpty)
    local ctx = R.GetPlayerCombatContext()
    local db = R.GetCustomRotationsDB()
    local key = R.GetSpecProfileKey(ctx)
    local prof = db[key]
    if type(prof) ~= "table" then
        prof = { enabled = false, steps = {} }
        db[key] = prof
    end
    if type(prof.steps) ~= "table" then
        prof.steps = {}
    end
    if seedIfEmpty and #prof.steps == 0 then
        prof.steps = CopySteps(R.BuildDefaultPresetSteps(ctx))
    end
    return prof, key, ctx
end

local function StyleButton(btn, w, h)
    btn:SetSize(w, h)
    btn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(0.14, 0.15, 0.20, 0.95)
    btn:SetBackdropBorderColor(0.38, 0.40, 0.48, 0.9)
    btn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.22, 0.24, 0.30, 1.0)
        self:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 1.0)
        if self._tipTitle and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self._tipTitle, ACCENT.r, ACCENT.g, ACCENT.b)
            if self._tipBody then GameTooltip:AddLine(self._tipBody, 1, 1, 1, true) end
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.14, 0.15, 0.20, 0.95)
        self:SetBackdropBorderColor(0.38, 0.40, 0.48, 0.9)
        if GameTooltip then GameTooltip:Hide() end
    end)
end

-------------------------------------------------------------------------------
-- Embedded Container inside Settings -> "Advisor Rotazione" tab
-------------------------------------------------------------------------------
local hostPanel, baseY, settingsWindow = nil, 0, nil
if FP.GetSettingsRotationSlot then
    hostPanel, baseY, settingsWindow = FP:GetSettingsRotationSlot()
end

if not hostPanel then
    -- Safety fallback should Settings not be created yet
    return
end

local secOffset = (baseY or 240) + 6
local root = CreateFrame("Frame", "NKRotationCustomSection", hostPanel)
root:SetPoint("TOPLEFT", hostPanel, "TOPLEFT", 12, -secOffset)
root:SetPoint("TOPRIGHT", hostPanel, "TOPRIGHT", -12, -secOffset)
root:SetHeight(320)

-- Subtle horizontal divider
local divider = root:CreateTexture(nil, "ARTWORK")
divider:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
divider:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
divider:SetHeight(1)
divider:SetColorTexture(ACCENT.r, ACCENT.g, ACCENT.b, 0.45)

-- Section Header
local titleFs = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
titleFs:SetPoint("TOPLEFT", root, "TOPLEFT", 2, -10)
titleFs:SetTextColor(ACCENT.r, ACCENT.g, ACCENT.b, 1)
titleFs:SetText("Personalizzazione Rotazione Custom")

local specFs = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
specFs:SetPoint("TOPLEFT", titleFs, "BOTTOMLEFT", 0, -3)
specFs:SetTextColor(0.72, 0.84, 0.96, 1)

-- Enable Custom Mode Checkbox + Import Preset Button
local customChk = CreateFrame("CheckButton", nil, root)
customChk:SetSize(22, 22)
customChk:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -44)
customChk:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
customChk:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
customChk:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
customChk:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")

local customLbl = customChk:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
customLbl:SetPoint("LEFT", customChk, "RIGHT", 4, 0)
customLbl:SetText("Usa rotazione custom per questa spec")

local RefreshEditor -- forward decl

customChk:SetScript("OnClick", function(self)
    local prof = EnsureActiveProfile(true)
    prof.enabled = self:GetChecked() and true or false
    R.UpdateUI()
    RefreshEditor()
end)

local presetBtn = CreateFrame("Button", nil, root, "BackdropTemplate")
StyleButton(presetBtn, 166, 22)
presetBtn:SetPoint("TOPRIGHT", root, "TOPRIGHT", -2, -44)
local presetLbl = presetBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
presetLbl:SetPoint("CENTER")
presetLbl:SetText("Importa Preset WoW Forever")
presetBtn._tipTitle = "Preset WoW Forever"
presetBtn._tipBody = "Carica le priorita consigliate e aggiornate per la tua classe/spec."
presetBtn:SetScript("OnClick", function()
    local prof, _, ctx = EnsureActiveProfile(false)
    prof.steps = CopySteps(R.BuildDefaultPresetSteps(ctx))
    prof.enabled = true
    R.UpdateUI()
    RefreshEditor()
end)

-- Add Spell Bar + Spellbook Toggle + Preview directly below top controls
local addBox = CreateFrame("EditBox", nil, root, "BackdropTemplate")
addBox:SetSize(188, 22)
addBox:SetPoint("TOPLEFT", root, "TOPLEFT", 2, -74)
addBox:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
})
addBox:SetBackdropColor(0.03, 0.04, 0.06, 0.95)
addBox:SetBackdropBorderColor(0.35, 0.37, 0.45, 0.9)
addBox:SetFontObject("GameFontHighlightSmall")
addBox:SetTextInsets(6, 6, 0, 0)
addBox:SetAutoFocus(false)
addBox:SetMaxLetters(80)

local addHint = addBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
addHint:SetPoint("LEFT", 6, 0)
addHint:SetText("Nome spell o ID...")
addBox:SetScript("OnTextChanged", function(self)
    if (self:GetText() or "") == "" then
        addHint:Show()
    else
        addHint:Hide()
    end
end)
addBox:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
end)

local function AddManualSpell()
    local raw = (addBox:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if raw == "" then return end
    local num = tonumber(raw)
    local sid, sName
    if num then
        sid = num
        sName = R.GetSpellNameCompat(num) or ("Spell #" .. num)
    else
        sName = raw
        sid = R.ResolveStepSpellID({ spellName = raw })
        if sid then sName = R.GetSpellNameCompat(sid) or raw end
    end
    local prof = EnsureActiveProfile(true)
    prof.enabled = true
    prof.steps[#prof.steps + 1] = {
        spellID   = sid,
        spellName = sName,
        badge     = "CUSTOM",
        condition = "always",
        desc      = sName,
        enabled   = true,
    }
    addBox:SetText("")
    addBox:ClearFocus()
    R.UpdateUI()
    RefreshEditor()
end
addBox:SetScript("OnEnterPressed", AddManualSpell)

local addBtn = CreateFrame("Button", nil, root, "BackdropTemplate")
StyleButton(addBtn, 74, 22)
addBtn:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
local addLbl = addBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
addLbl:SetPoint("CENTER")
addLbl:SetText("Aggiungi")
addBtn:SetScript("OnClick", AddManualSpell)

-- Spellbook Drawer attached cleanly beside NexusKitSettingsFrame
local drawerAnchor = settingsWindow or UIParent
local sbDrawer = CreateFrame("Frame", "NKRotSpellbookDrawer", drawerAnchor, "BackdropTemplate")
sbDrawer:SetSize(238, 520)
sbDrawer:SetPoint("TOPLEFT", drawerAnchor, "TOPRIGHT", 6, 0)
sbDrawer:SetFrameStrata("DIALOG")
sbDrawer:SetFrameLevel(95)
sbDrawer:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
sbDrawer:SetBackdropColor(0.06, 0.07, 0.10, 0.96)
sbDrawer:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.85)
sbDrawer:Hide()

local sbTitle = sbDrawer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sbTitle:SetPoint("TOPLEFT", 12, -12)
sbTitle:SetTextColor(ACCENT.r, ACCENT.g, ACCENT.b, 1)
sbTitle:SetText("Spellbook (Clicca per aggiungere)")

local sbCloseBtn = CreateFrame("Button", nil, sbDrawer, "BackdropTemplate")
StyleButton(sbCloseBtn, 20, 20)
sbCloseBtn:SetPoint("TOPRIGHT", -8, -8)
local sbCloseLbl = sbCloseBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
sbCloseLbl:SetPoint("CENTER")
sbCloseLbl:SetText("X")

local sbScroll = CreateFrame("ScrollFrame", "NKRotEdSpellbookScroll", sbDrawer, "UIPanelScrollFrameTemplate")
sbScroll:SetPoint("TOPLEFT", sbDrawer, "TOPLEFT", 8, -36)
sbScroll:SetPoint("BOTTOMRIGHT", sbDrawer, "BOTTOMRIGHT", -26, 10)

local sbChild = CreateFrame("Frame", nil, sbScroll)
sbChild:SetSize(194, 100)
sbScroll:SetScrollChild(sbChild)

local sbBtnPool = {}
local function RefreshSpellbookDrawer()
    local spells = R.GetKnownActiveSpells()
    for _, b in ipairs(sbBtnPool) do b:Hide() end
    local y = -2
    for i, sp in ipairs(spells) do
        local b = sbBtnPool[i]
        if not b then
            b = CreateFrame("Button", nil, sbChild, "BackdropTemplate")
            StyleButton(b, 194, 24)
            local ic = b:CreateTexture(nil, "ARTWORK")
            ic:SetSize(18, 18)
            ic:SetPoint("LEFT", 4, 0)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.icon = ic
            local tx = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            tx:SetPoint("LEFT", ic, "RIGHT", 6, 0)
            tx:SetPoint("RIGHT", -4, 0)
            tx:SetJustifyH("LEFT")
            tx:SetWordWrap(false)
            b.label = tx
            sbBtnPool[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", sbChild, "TOPLEFT", 0, y)
        b.icon:SetTexture(sp.icon)
        b.label:SetText(sp.name)
        b._spell = sp
        b:SetScript("OnClick", function(self)
            local prof = EnsureActiveProfile(true)
            prof.enabled = true
            prof.steps[#prof.steps + 1] = {
                spellID   = self._spell.spellID,
                spellName = self._spell.name,
                badge     = "CUSTOM",
                condition = "always",
                desc      = self._spell.name,
                enabled   = true,
            }
            R.UpdateUI()
            RefreshEditor()
        end)
        b:Show()
        y = y - 26
    end
    sbChild:SetHeight(math.max(40, math.abs(y) + 8))
end

local sbToggleBtn = CreateFrame("Button", nil, root, "BackdropTemplate")
StyleButton(sbToggleBtn, 118, 22)
sbToggleBtn:SetPoint("LEFT", addBtn, "RIGHT", 6, 0)
local sbToggleLbl = sbToggleBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
sbToggleLbl:SetPoint("CENTER")
sbToggleLbl:SetText("Spellbook >>")
sbToggleBtn:SetScript("OnClick", function()
    if sbDrawer:IsShown() then
        sbDrawer:Hide()
        sbToggleLbl:SetText("Spellbook >>")
    else
        RefreshSpellbookDrawer()
        sbDrawer:Show()
        sbToggleLbl:SetText("<< Spellbook")
    end
end)
sbCloseBtn:SetScript("OnClick", function()
    sbDrawer:Hide()
    sbToggleLbl:SetText("Spellbook >>")
end)

local previewFs = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
previewFs:SetPoint("TOPLEFT", root, "TOPLEFT", 2, -104)
previewFs:SetPoint("TOPRIGHT", root, "TOPRIGHT", -2, -104)
previewFs:SetJustifyH("LEFT")
previewFs:SetWordWrap(false)

-- Floating Condition Picker Popup
local condMenu = CreateFrame("Frame", "NKRotCondPopup", root, "BackdropTemplate")
condMenu:SetSize(230, 100)
condMenu:SetFrameStrata("FULLSCREEN_DIALOG")
condMenu:SetFrameLevel(120)
condMenu:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 12,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
})
condMenu:SetBackdropColor(0.08, 0.09, 0.12, 0.98)
condMenu:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.95)
condMenu:Hide()

local condTargetStep = nil
do
    local y = -6
    for _, c in ipairs(CONDITIONS) do
        local b = CreateFrame("Button", nil, condMenu, "BackdropTemplate")
        b:SetSize(218, 19)
        b:SetPoint("TOPLEFT", condMenu, "TOPLEFT", 6, y)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        b:SetBackdropColor(0, 0, 0, 0)
        local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t:SetPoint("LEFT", 4, 0)
        t:SetPoint("RIGHT", -4, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        t:SetText(c.label)
        b._cond = c
        b:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.24, 0.26, 0.34, 0.95)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self._cond.label, ACCENT.r, ACCENT.g, ACCENT.b)
                GameTooltip:AddLine(self._cond.desc, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0, 0, 0, 0)
            if GameTooltip then GameTooltip:Hide() end
        end)
        b:SetScript("OnClick", function(self)
            if condTargetStep then
                condTargetStep.condition = self._cond.id
                condTargetStep.badge = GetBadgeForCondition(self._cond.id)
                R.UpdateUI()
                RefreshEditor()
            end
            condMenu:Hide()
        end)
        y = y - 20
    end
    condMenu:SetHeight(math.abs(y) + 6)
end

-- Pooled Steps List (flows inside Advisor Rotazione outer scroll, zero trapped scrollbars)
local rowPool = {}
local function AcquireRow(i)
    if rowPool[i] then return rowPool[i] end
    local row = CreateFrame("Frame", nil, root, "BackdropTemplate")
    row:SetHeight(38)
    row:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.10, 0.11, 0.15, 0.92)
    row:SetBackdropBorderColor(0.22, 0.24, 0.30, 0.8)

    local idxFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    idxFs:SetPoint("LEFT", 6, 0)
    idxFs:SetWidth(20)
    idxFs:SetJustifyH("LEFT")
    row.idxFs = idxFs

    local chk = CreateFrame("CheckButton", nil, row)
    chk:SetSize(20, 20)
    chk:SetPoint("LEFT", idxFs, "RIGHT", 2, 0)
    chk:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    chk:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    chk:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    chk:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.chk = chk

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", chk, "RIGHT", 4, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local delBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleButton(delBtn, 22, 22)
    delBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    local delLbl = delBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    delLbl:SetPoint("CENTER")
    delLbl:SetTextColor(1.0, 0.45, 0.45, 1)
    delLbl:SetText("X")
    row.delBtn = delBtn

    local dnBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleButton(dnBtn, 22, 22)
    dnBtn:SetPoint("RIGHT", delBtn, "LEFT", -4, 0)
    local dnLbl = dnBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dnLbl:SetPoint("CENTER")
    dnLbl:SetText("v")
    dnBtn.label = dnLbl
    row.dnBtn = dnBtn

    local upBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleButton(upBtn, 22, 22)
    upBtn:SetPoint("RIGHT", dnBtn, "LEFT", -4, 0)
    local upLbl = upBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    upLbl:SetPoint("CENTER")
    upLbl:SetText("^")
    upBtn.label = upLbl
    row.upBtn = upBtn

    local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFs:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 0)
    nameFs:SetPoint("RIGHT", upBtn, "LEFT", -6, 0)
    nameFs:SetJustifyH("LEFT")
    nameFs:SetWordWrap(false)
    row.nameFs = nameFs

    local condBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleButton(condBtn, 196, 16)
    condBtn:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, -2)
    condBtn:SetPoint("RIGHT", upBtn, "LEFT", -6, -2)
    condBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local condLbl = condBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    condLbl:SetPoint("LEFT", 4, 0)
    condLbl:SetPoint("RIGHT", -4, 0)
    condLbl:SetJustifyH("LEFT")
    condLbl:SetWordWrap(false)
    condLbl:SetTextColor(0.75, 0.92, 1.0, 1)
    condBtn.label = condLbl
    row.condBtn = condBtn

    rowPool[i] = row
    return row
end

RefreshEditor = function()
    local prof, _, ctx = EnsureActiveProfile(true)
    specFs:SetText("Spec attiva: " .. R.GetSpecDisplayName(ctx))
    customChk:SetChecked(prof.enabled == true)

    for _, row in ipairs(rowPool) do row:Hide() end

    local y = -126
    for i, step in ipairs(prof.steps) do
        local row = AcquireRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, y)

        local resolvedID = R.ResolveStepSpellID(step)
        local displayID = resolvedID or step.spellID
        local tex = (displayID and R.GetSpellTextureCompat(displayID)) or "Interface\\Icons\\INV_Misc_QuestionMark"
        local condInfo = COND_BY_ID[step.condition or "always"] or COND_BY_ID["always"]

        row.idxFs:SetText("#" .. i)
        row.chk:SetChecked(step.enabled ~= false)
        row.icon:SetTexture(tex)
        row.icon:SetDesaturated(not resolvedID or step.enabled == false)

        local title = step.spellName or (displayID and R.GetSpellNameCompat(displayID)) or "Spell"
        if not resolvedID then
            row.nameFs:SetText("|cff888888" .. title .. " (non imparata)|r")
        elseif step.enabled == false then
            row.nameFs:SetText("|cff777777" .. title .. "|r")
        else
            row.nameFs:SetText("|cffffffff" .. title .. "|r")
        end

        row.condBtn.label:SetText(condInfo and condInfo.label or "Sempre")
        row.condBtn._tipTitle = condInfo and condInfo.label or nil
        row.condBtn._tipBody = condInfo and ((condInfo.desc or "") .. "\n(Click: scorri | Tasto destro: scegli)") or nil

        local idx = i
        row.chk:SetScript("OnClick", function(self)
            step.enabled = self:GetChecked() and true or false
            R.UpdateUI()
            RefreshEditor()
        end)
        row.condBtn:SetScript("OnClick", function(self, mouseBtn)
            if mouseBtn == "RightButton" then
                if condMenu:IsShown() and condTargetStep == step then
                    condMenu:Hide()
                    return
                end
                condTargetStep = step
                condMenu:ClearAllPoints()
                condMenu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
                condMenu:Show()
                return
            end
            condMenu:Hide()
            local curIdx = (COND_BY_ID[step.condition or "always"] and COND_BY_ID[step.condition or "always"].idx) or 1
            local nextIdx = (curIdx % #CONDITIONS) + 1
            local nextCond = CONDITIONS[nextIdx]
            if nextCond then
                step.condition = nextCond.id
                step.badge = GetBadgeForCondition(nextCond.id)
                R.UpdateUI()
                RefreshEditor()
            end
        end)
        if idx > 1 then row.upBtn:Enable() else row.upBtn:Disable() end
        row.upBtn.label:SetAlpha((idx > 1) and 1.0 or 0.35)
        row.upBtn:SetScript("OnClick", function()
            if idx > 1 then
                prof.steps[idx], prof.steps[idx - 1] = prof.steps[idx - 1], prof.steps[idx]
                R.UpdateUI()
                RefreshEditor()
            end
        end)
        if idx < #prof.steps then row.dnBtn:Enable() else row.dnBtn:Disable() end
        row.dnBtn.label:SetAlpha((idx < #prof.steps) and 1.0 or 0.35)
        row.dnBtn:SetScript("OnClick", function()
            if idx < #prof.steps then
                prof.steps[idx], prof.steps[idx + 1] = prof.steps[idx + 1], prof.steps[idx]
                R.UpdateUI()
                RefreshEditor()
            end
        end)
        row.delBtn:SetScript("OnClick", function()
            table.remove(prof.steps, idx)
            condMenu:Hide()
            R.UpdateUI()
            RefreshEditor()
        end)

        row:Show()
        y = y - 41
    end

    local secH = math.max(150, math.abs(y) + 12)
    root:SetHeight(secH)
    if FP.SetSettingsTabHeight then
        FP:SetSettingsTabHeight("rotation", secOffset + secH)
    end

    local cands = R.BuildRotation(ctx)
    local nextSpell = cands and cands[1]
    if nextSpell then
        previewFs:SetText(string.format("|cffffd100Prossima consigliata:|r %s [%s]", tostring(nextSpell.name), tostring(nextSpell.badge)))
    else
        previewFs:SetText("|cff999999Prossima consigliata: nessuna (prendi un nemico in target o aggiungi buff)|r")
    end
end

hostPanel:SetScript("OnShow", function()
    RefreshEditor()
end)
hostPanel:SetScript("OnHide", function()
    condMenu:Hide()
    sbDrawer:Hide()
    sbToggleLbl:SetText("Spellbook >>")
end)

function FP:OnSettingsTabSelected(tabId)
    if tabId == "rotation" then
        RefreshEditor()
    else
        condMenu:Hide()
        sbDrawer:Hide()
        sbToggleLbl:SetText("Spellbook >>")
    end
end

if settingsWindow then
    settingsWindow:HookScript("OnShow", function()
        RefreshEditor()
    end)
    settingsWindow:HookScript("OnHide", function()
        condMenu:Hide()
        sbDrawer:Hide()
        sbToggleLbl:SetText("Spellbook >>")
    end)
end

-- Opening Rotation Editor opens Impostazioni NexKit directly on the "Advisor Rotazione" tab
function FP:ToggleRotationEditor()
    local _, _, sWin, curTab = nil, nil, nil, nil
    if FP.GetSettingsRotationSlot then
        _, _, sWin, curTab = FP:GetSettingsRotationSlot()
    end
    if sWin and sWin:IsShown() and curTab == "rotation" then
        sWin:Hide()
    elseif FP.ToggleSettingsFrame then
        FP:ToggleSettingsFrame("rotation")
    end
end

SLASH_NKROTED1 = "/nkrot"
SlashCmdList["NKROTED"] = function()
    FP:ToggleRotationEditor()
end
