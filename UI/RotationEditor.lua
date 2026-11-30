-- NexusKit - UI/RotationEditor.lua
-- Interactive per-character / per-spec Custom Rotation Priority Editor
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
    opener_crusader   = "CROCIATO",
    crusader_judge    = "GIUDIZIO",
    no_seal           = "SIGILLO",
    unsealed_3_stacks = "UNSEAL",
    target_hp_lt_20   = "ESECUZIONE",
    self_buff_missing = "BUFF",
    target_debuff_missing = "DOT",
    usable_proc       = "PROC",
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

-------------------------------------------------------------------------------
-- Main Editor Frame (NKRotationEditorFrame)
-------------------------------------------------------------------------------
local ed = CreateFrame("Frame", "NKRotationEditorFrame", UIParent, "BackdropTemplate")
ed:SetSize(480, 520)
ed:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
ed:SetClampedToScreen(true)
ed:SetMovable(true)
ed:EnableMouse(true)
ed:SetFrameStrata("DIALOG")
ed:SetFrameLevel(90)
ed:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
ed:SetBackdropColor(0.06, 0.07, 0.10, 0.96)
ed:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.9)
ed:RegisterForDrag("LeftButton")
ed:SetScript("OnDragStart", function(self) self:StartMoving() end)
ed:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
ed:Hide()

if UISpecialFrames then
    table.insert(UISpecialFrames, "NKRotationEditorFrame")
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

-- Header
local titleFs = ed:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
titleFs:SetPoint("TOPLEFT", ed, "TOPLEFT", 14, -12)
titleFs:SetTextColor(ACCENT.r, ACCENT.g, ACCENT.b, 1)
titleFs:SetText("Editor Rotazione Custom")

local specFs = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
specFs:SetPoint("TOPLEFT", titleFs, "BOTTOMLEFT", 0, -3)
specFs:SetTextColor(0.75, 0.85, 0.95, 1)

local closeBtn = CreateFrame("Button", nil, ed, "BackdropTemplate")
StyleButton(closeBtn, 22, 22)
closeBtn:SetPoint("TOPRIGHT", ed, "TOPRIGHT", -10, -10)
local closeLbl = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
closeLbl:SetPoint("CENTER")
closeLbl:SetText("X")
closeBtn:SetScript("OnClick", function() ed:Hide() end)

-- Enable Custom Mode Checkbox + Import Preset Button
local customChk = CreateFrame("CheckButton", nil, ed)
customChk:SetSize(22, 22)
customChk:SetPoint("TOPLEFT", ed, "TOPLEFT", 12, -48)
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

local presetBtn = CreateFrame("Button", nil, ed, "BackdropTemplate")
StyleButton(presetBtn, 168, 22)
presetBtn:SetPoint("TOPRIGHT", ed, "TOPRIGHT", -12, -48)
local presetLbl = presetBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
presetLbl:SetPoint("CENTER")
presetLbl:SetText("Importa Preset WoW Forever")
presetBtn._tipTitle = "Preset WoW Forever"
presetBtn._tipBody = "Sostituisce la lista attuale con le priorita consigliate e aggiornate per la tua classe/spec."
presetBtn:SetScript("OnClick", function()
    local prof, _, ctx = EnsureActiveProfile(false)
    prof.steps = CopySteps(R.BuildDefaultPresetSteps(ctx))
    prof.enabled = true
    R.UpdateUI()
    RefreshEditor()
end)

-- Scrollable Steps List
local listBg = CreateFrame("Frame", nil, ed, "BackdropTemplate")
listBg:SetPoint("TOPLEFT", ed, "TOPLEFT", 12, -78)
listBg:SetPoint("BOTTOMRIGHT", ed, "BOTTOMRIGHT", -12, 86)
listBg:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
})
listBg:SetBackdropColor(0.03, 0.04, 0.06, 0.9)
listBg:SetBackdropBorderColor(0.25, 0.27, 0.34, 0.9)

local listScroll = CreateFrame("ScrollFrame", "NKRotEdScroll", listBg, "UIPanelScrollFrameTemplate")
listScroll:SetPoint("TOPLEFT", listBg, "TOPLEFT", 4, -4)
listScroll:SetPoint("BOTTOMRIGHT", listBg, "BOTTOMRIGHT", -24, 4)

local listChild = CreateFrame("Frame", nil, listScroll)
listChild:SetSize(412, 100)
listScroll:SetScrollChild(listChild)

-- Floating Condition Picker Popup
local condMenu = CreateFrame("Frame", "NKRotCondPopup", ed, "BackdropTemplate")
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

local condMenuBtns = {}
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
        b.label = t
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
        condMenuBtns[#condMenuBtns + 1] = b
        y = y - 20
    end
    condMenu:SetHeight(math.abs(y) + 6)
end

local rowPool = {}
local function AcquireRow(i)
    if rowPool[i] then return rowPool[i] end
    local row = CreateFrame("Frame", nil, listChild, "BackdropTemplate")
    row:SetSize(410, 38)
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

    local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFs:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 0)
    nameFs:SetWidth(190)
    nameFs:SetJustifyH("LEFT")
    nameFs:SetWordWrap(false)
    row.nameFs = nameFs

    local condBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleButton(condBtn, 190, 16)
    condBtn:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, -2)
    condBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local condLbl = condBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    condLbl:SetPoint("LEFT", 4, 0)
    condLbl:SetPoint("RIGHT", -4, 0)
    condLbl:SetJustifyH("LEFT")
    condLbl:SetWordWrap(false)
    condLbl:SetTextColor(0.75, 0.92, 1.0, 1)
    condBtn.label = condLbl
    row.condBtn = condBtn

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

    rowPool[i] = row
    return row
end

-- Spellbook Quick-Picker Side Drawer
local sbDrawer = CreateFrame("Frame", nil, ed, "BackdropTemplate")
sbDrawer:SetSize(240, 520)
sbDrawer:SetPoint("TOPLEFT", ed, "TOPRIGHT", 6, 0)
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

local sbScroll = CreateFrame("ScrollFrame", "NKRotEdSpellbookScroll", sbDrawer, "UIPanelScrollFrameTemplate")
sbScroll:SetPoint("TOPLEFT", sbDrawer, "TOPLEFT", 8, -36)
sbScroll:SetPoint("BOTTOMRIGHT", sbDrawer, "BOTTOMRIGHT", -26, 10)

local sbChild = CreateFrame("Frame", nil, sbScroll)
sbChild:SetSize(196, 100)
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
            StyleButton(b, 196, 24)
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

-- Bottom Add Controls & Preview
local addBox = CreateFrame("EditBox", nil, ed, "BackdropTemplate")
addBox:SetSize(226, 22)
addBox:SetPoint("BOTTOMLEFT", ed, "BOTTOMLEFT", 14, 48)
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

local addBtn = CreateFrame("Button", nil, ed, "BackdropTemplate")
StyleButton(addBtn, 82, 22)
addBtn:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
local addLbl = addBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
addLbl:SetPoint("CENTER")
addLbl:SetText("Aggiungi")
addBtn:SetScript("OnClick", AddManualSpell)

local sbToggleBtn = CreateFrame("Button", nil, ed, "BackdropTemplate")
StyleButton(sbToggleBtn, 126, 22)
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

local previewFs = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
previewFs:SetPoint("BOTTOMLEFT", ed, "BOTTOMLEFT", 14, 16)
previewFs:SetPoint("BOTTOMRIGHT", ed, "BOTTOMRIGHT", -14, 16)
previewFs:SetJustifyH("LEFT")
previewFs:SetWordWrap(false)

RefreshEditor = function()
    local prof, _, ctx = EnsureActiveProfile(true)
    specFs:SetText("Spec attiva: " .. R.GetSpecDisplayName(ctx))
    customChk:SetChecked(prof.enabled == true)

    for _, row in ipairs(rowPool) do row:Hide() end

    local y = -4
    for i, step in ipairs(prof.steps) do
        local row = AcquireRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", listChild, "TOPLEFT", 2, y)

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
        row.upBtn:SetEnabled(idx > 1)
        row.upBtn.label:SetAlpha((idx > 1) and 1.0 or 0.35)
        row.upBtn:SetScript("OnClick", function()
            if idx > 1 then
                prof.steps[idx], prof.steps[idx - 1] = prof.steps[idx - 1], prof.steps[idx]
                R.UpdateUI()
                RefreshEditor()
            end
        end)
        row.dnBtn:SetEnabled(idx < #prof.steps)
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
    listChild:SetHeight(math.max(40, math.abs(y) + 8))

    local cands = R.BuildRotation(ctx)
    local nextSpell = cands and cands[1]
    if nextSpell then
        previewFs:SetText(string.format("|cffffd100Prossima consigliata:|r %s [%s]", tostring(nextSpell.name), tostring(nextSpell.badge)))
    else
        previewFs:SetText("|cff999999Prossima consigliata: nessuna (prendi un nemico in target o aggiungi buff)|r")
    end
end

ed:SetScript("OnHide", function()
    condMenu:Hide()
end)

function FP:ToggleRotationEditor()
    if ed:IsShown() then
        ed:Hide()
    else
        RefreshEditor()
        ed:Show()
    end
end

SLASH_NKROTED1 = "/nkrot"
SlashCmdList["NKROTED"] = function()
    FP:ToggleRotationEditor()
end
