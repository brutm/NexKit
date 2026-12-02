-- NexusKit - UI/TodoList.lua
-- In-game player personal To-Do list, goals, and reminders module.
-- Allows players to create, organize, check off, reopen from archive, and track tasks on screen.
local addonName, FP = ...

local ACCENT = { r = 0, g = 1, b = 0.59 }
if FP.SyncAccentTable then FP:SyncAccentTable(ACCENT) end

local currentScope = "char" -- "char" or "global"
local currentFilter = "all" -- "all", "active", "done"

local TODO_MIN_W, TODO_MIN_H = 270, 200
local TODO_MAX_W, TODO_MAX_H = 760, 820
local TODO_DEFAULT_W, TODO_DEFAULT_H = 430, 500
local TODO_COLLAPSED_H = 36

local HUD_MIN_W, HUD_MIN_H = 145, 47
local HUD_MAX_W, HUD_MAX_H = 440, 320
local HUD_DEFAULT_W = 236
local HUD_COLLAPSED_H = 22

local function IsSafeNum(v)
    return type(v) == "number"
end

local function ClampNum(val, lo, hi, fallback)
    if not IsSafeNum(val) then return fallback end
    if val < lo then return lo end
    if val > hi then return hi end
    return val
end

local function PinFrameTopLeft(f)
    if not f or not f.GetLeft then return end
    local left, top = f:GetLeft(), f:GetTop()
    if IsSafeNum(left) and IsSafeNum(top) then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
end

local function SaveScaledFramePos(f, settingsKey)
    if not f or not (NexusKitDB and NexusKitDB.settings) then return end
    local s = (f.GetScale and f:GetScale()) or 1
    if not IsSafeNum(s) or s <= 0 then s = 1 end
    local ux, uy = UIParent:GetCenter()
    local fx, fy = f:GetCenter()
    local left, top = f:GetLeft(), f:GetTop()
    if IsSafeNum(left) and IsSafeNum(top) then
        NexusKitDB.settings[settingsKey] = {
            left = left * s,
            top  = top * s,
            x    = (IsSafeNum(ux) and IsSafeNum(fy) and IsSafeNum(fx)) and (fx * s - ux) or nil,
            y    = (IsSafeNum(uy) and IsSafeNum(fy)) and (fy * s - uy) or nil,
        }
    end
end

local function RestoreScaledFramePos(f, settingsKey)
    if not f or not (NexusKitDB and NexusKitDB.settings) then return false end
    local pos = NexusKitDB.settings[settingsKey]
    if type(pos) ~= "table" then return false end
    local s = (f.GetScale and f:GetScale()) or 1
    if not IsSafeNum(s) or s <= 0 then s = 1 end
    if IsSafeNum(pos.left) and IsSafeNum(pos.top) then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left / s, pos.top / s)
        return true
    elseif IsSafeNum(pos.x) and IsSafeNum(pos.y) then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", pos.x / s, pos.y / s)
        return true
    end
    return false
end

local function ApplyResizeBoundsCompat(f, minW, minH, maxW, maxH)
    if f.SetResizeBounds then
        f:SetResizeBounds(minW, minH, maxW, maxH)
    elseif f.SetMinResize then
        f:SetMinResize(minW, minH)
        if f.SetMaxResize then
            f:SetMaxResize(maxW, maxH)
        end
    end
end

local function UpdateCollapseBtnTextures(btn, isCollapsed)
    if not btn then return end
    if isCollapsed then
        btn:SetNormalTexture("Interface\\Buttons\\UI-Panel-ExpandButton-Up")
        btn:SetPushedTexture("Interface\\Buttons\\UI-Panel-ExpandButton-Down")
    else
        btn:SetNormalTexture("Interface\\Buttons\\UI-Panel-CollapseButton-Up")
        btn:SetPushedTexture("Interface\\Buttons\\UI-Panel-CollapseButton-Down")
    end
    if FP.CropButtonTextures then FP:CropButtonTextures(btn, 0.15) end
end

local function CreateResizeGrip(parentFrame, size, onMouseDown, onMouseUp)
    local grip = CreateFrame("Button", nil, parentFrame)
    grip:SetSize(size, size)
    grip:SetFrameLevel((parentFrame:GetFrameLevel() or 5) + 12)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", onMouseDown)
    grip:SetScript("OnMouseUp", onMouseUp)
    return grip
end

local function CreateTitleToggleButton(parentFrame, leftOff, topOff, height, rightControl, onDragStart, onDragStop, onToggle, getIsMinimized)
    local btn = CreateFrame("Button", nil, parentFrame)
    btn:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", leftOff, topOff)
    btn:SetPoint("RIGHT", rightControl, "LEFT", -3, 0)
    btn:SetHeight(height)
    btn:SetFrameLevel((parentFrame:GetFrameLevel() or 5) + 4)
    btn:RegisterForClicks("LeftButtonUp")
    btn:RegisterForDrag("LeftButton")

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\WHITE8x8")
    hl:SetVertexColor(1, 1, 1, 0.08)
    hl:SetAllPoints()

    local function ShowTip(self)
        local L = FP.L or {}
        local isMin = getIsMinimized and getIsMinimized()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(isMin and (L["UI_EXPAND_BTN"] or "Espandi finestra") or (L["UI_MINIMIZE_BTN"] or "Rimpicciolisci finestra"), ACCENT.r, ACCENT.g, ACCENT.b)
        GameTooltip:AddLine(L["UI_TITLE_TOGGLE_TIP"] or "Clicca sul titolo per aprire/chiudere (Trascina per spostare).", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end

    btn:SetScript("OnDragStart", onDragStart)
    btn:SetScript("OnDragStop", onDragStop)
    btn:SetScript("OnEnter", ShowTip)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:SetScript("OnClick", function(self)
        local now = (GetTime and GetTime()) or 0
        if parentFrame.isDragging or (parentFrame.lastDragStopAt and (now - parentFrame.lastDragStopAt) < 0.15) then
            return
        end
        onToggle()
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
            ShowTip(self)
        end
    end)
    return btn
end

-------------------------------------------------------------------------------
-- DB Helpers
-------------------------------------------------------------------------------
local function EnsureTodoTables()
    if type(NexusKitCharDB) ~= "table" then
        _G.NexusKitCharDB = _G.NexusKitCharDB or {}
    end
    if type(NexusKitCharDB.todoList) ~= "table" then
        NexusKitCharDB.todoList = {}
    end

    if type(NexusKitDB) ~= "table" then
        _G.NexusKitDB = _G.NexusKitDB or {}
    end
    if type(NexusKitDB.todoListGlobal) ~= "table" then
        NexusKitDB.todoListGlobal = {}
    end
    if type(NexusKitDB.settings) ~= "table" then
        NexusKitDB.settings = {}
    end
end

local function GetTodoList(scope)
    EnsureTodoTables()
    if scope == "global" then
        return NexusKitDB.todoListGlobal
    end
    return NexusKitCharDB.todoList
end

local function GetSettings()
    return (NexusKitDB and NexusKitDB.settings) or {}
end

-------------------------------------------------------------------------------
-- Main UI Frame
-------------------------------------------------------------------------------
local todoFrame = CreateFrame("Frame", "NexusKitTodoFrame", UIParent, "BackdropTemplate")
todoFrame:SetSize(TODO_DEFAULT_W, TODO_DEFAULT_H)
todoFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
todoFrame:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
})
todoFrame:SetBackdropColor(0.06, 0.08, 0.12, 0.96)
todoFrame:SetBackdropBorderColor(0.22, 0.25, 0.30, 1)
todoFrame:SetFrameStrata("HIGH")
todoFrame:SetMovable(true)
todoFrame:SetResizable(true)
ApplyResizeBoundsCompat(todoFrame, TODO_MIN_W, TODO_MIN_H, TODO_MAX_W, TODO_MAX_H)
todoFrame:EnableMouse(true)
todoFrame:EnableMouseWheel(true)
todoFrame:SetClampedToScreen(true)
todoFrame:RegisterForDrag("LeftButton")
local function StartTodoFrameDrag()
    todoFrame.isDragging = true
    todoFrame:StartMoving()
end

local function StopTodoFrameDrag()
    todoFrame.isDragging = false
    todoFrame.lastDragStopAt = (GetTime and GetTime()) or 0
    todoFrame:StopMovingOrSizing()
    PinFrameTopLeft(todoFrame)
    SaveScaledFramePos(todoFrame, "todoFramePos")
end

todoFrame:SetScript("OnDragStart", StartTodoFrameDrag)
todoFrame:SetScript("OnDragStop", StopTodoFrameDrag)
todoFrame:Hide()

_G["NexusKitTodoFrame"] = todoFrame
if type(UISpecialFrames) == "table" then
    local found = false
    for _, name in ipairs(UISpecialFrames) do
        if name == "NexusKitTodoFrame" then found = true break end
    end
    if not found then table.insert(UISpecialFrames, "NexusKitTodoFrame") end
end

-- Header Background
local headerBg = todoFrame:CreateTexture(nil, "BACKGROUND", nil, 1)
headerBg:SetPoint("TOPLEFT", 4, -4)
headerBg:SetPoint("TOPRIGHT", -4, -4)
headerBg:SetHeight(28)
headerBg:SetColorTexture(ACCENT.r * 0.18, ACCENT.g * 0.18, ACCENT.b * 0.18, 0.55)

local headerDiv = todoFrame:CreateTexture(nil, "ARTWORK")
headerDiv:SetPoint("TOPLEFT", 4, -32)
headerDiv:SetPoint("TOPRIGHT", -4, -32)
headerDiv:SetHeight(1)
headerDiv:SetColorTexture(ACCENT.r, ACCENT.g, ACCENT.b, 0.40)

local closeBtn = CreateFrame("Button", nil, todoFrame, "UIPanelCloseButton")
closeBtn:SetSize(22, 22)
closeBtn:SetPoint("TOPRIGHT", -5, -6)
closeBtn:SetScript("OnClick", function() todoFrame:Hide() end)

local todoMinimizeBtn = CreateFrame("Button", nil, todoFrame)
todoMinimizeBtn:SetSize(20, 20)
todoMinimizeBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
todoMinimizeBtn:SetHighlightTexture("Interface\\Buttons\\UI-Panel-CollapseButton-Highlight")
UpdateCollapseBtnTextures(todoMinimizeBtn, false)

local titleFs = todoFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
titleFs:SetPoint("TOPLEFT", 12, -10)
titleFs:SetPoint("RIGHT", todoMinimizeBtn, "LEFT", -6, 0)
titleFs:SetJustifyH("LEFT")
titleFs:SetWordWrap(false)
titleFs:SetText("|cff00ff96NexusKit|r — " .. ((FP.L and FP.L["TODO_TITLE"]) or "To-Do List & Goals"))
titleFs:SetTextColor(1, 1, 1, 1)

-------------------------------------------------------------------------------
-- Scope Tabs (Personaggio vs Account)
-------------------------------------------------------------------------------
local tabChar = CreateFrame("Button", nil, todoFrame, "BackdropTemplate")
local tabGlobal = CreateFrame("Button", nil, todoFrame, "BackdropTemplate")

local function StyleScopeTab(btn, label, active)
    btn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    if active then
        btn:SetBackdropColor(ACCENT.r * 0.25, ACCENT.g * 0.25, ACCENT.b * 0.25, 0.90)
        btn:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.90)
        btn.text:SetTextColor(1, 1, 1, 1)
    else
        btn:SetBackdropColor(0.10, 0.12, 0.16, 0.80)
        btn:SetBackdropBorderColor(0.25, 0.28, 0.35, 0.70)
        btn.text:SetTextColor(0.70, 0.75, 0.80, 1)
    end
end

local function CreateScopeTab(btn, text, isFirst)
    btn:SetSize(110, 22)
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    btn.text = fs
    btn:SetScript("OnEnter", function(self)
        if (self == tabChar and currentScope ~= "char") or (self == tabGlobal and currentScope ~= "global") then
            self:SetBackdropBorderColor(ACCENT.r * 0.7, ACCENT.g * 0.7, ACCENT.b * 0.7, 0.8)
            self.text:SetTextColor(1, 1, 1, 1)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        local isAct = (self == tabChar and currentScope == "char") or (self == tabGlobal and currentScope == "global")
        StyleScopeTab(self, text, isAct)
    end)
end

CreateScopeTab(tabChar, (FP.L and FP.L["TODO_TAB_CHAR"]) or "Character", true)
tabChar:SetPoint("TOPLEFT", 12, -40)
tabChar:SetScript("OnClick", function()
    currentScope = "char"
    FP:RefreshTodoListUI()
end)

CreateScopeTab(tabGlobal, (FP.L and FP.L["TODO_TAB_GLOBAL"]) or "Account", false)
tabGlobal:SetPoint("LEFT", tabChar, "RIGHT", 6, 0)
tabGlobal:SetScript("OnClick", function()
    currentScope = "global"
    FP:RefreshTodoListUI()
end)

-------------------------------------------------------------------------------
-- Filter Buttons (Tutte | Attive | Archivio / Fatte)
-------------------------------------------------------------------------------
local filterBtns = {}
local function CreateFilterBtn(key, label, pointTo, xOff)
    local btn = CreateFrame("Button", nil, todoFrame, "BackdropTemplate")
    btn:SetSize(56, 20)
    btn:SetPoint("LEFT", pointTo, "RIGHT", xOff or 4, 0)
    btn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(label)
    btn.text = fs
    btn:SetScript("OnClick", function()
        currentFilter = key
        FP:RefreshTodoListUI()
    end)
    filterBtns[key] = btn
    return btn
end

local fAll = CreateFilterBtn("all", (FP.L and FP.L["TODO_FILTER_ALL"]) or "All", tabGlobal, 12)
local fActive = CreateFilterBtn("active", (FP.L and FP.L["TODO_FILTER_ACTIVE"]) or "To-Do", fAll, 4)
local fDone = CreateFilterBtn("done", (FP.L and FP.L["TODO_FILTER_DONE"]) or "Archive", fActive, 4)

local function UpdateFilterButtonsVisual()
    for k, btn in pairs(filterBtns) do
        local active = (currentFilter == k)
        if active then
            btn:SetBackdropColor(0.18, 0.28, 0.35, 0.90)
            btn:SetBackdropBorderColor(0.40, 0.85, 1.0, 0.95)
            btn.text:SetTextColor(0.40, 0.85, 1.0, 1)
        else
            btn:SetBackdropColor(0.08, 0.10, 0.14, 0.70)
            btn:SetBackdropBorderColor(0.20, 0.24, 0.30, 0.60)
            btn.text:SetTextColor(0.65, 0.70, 0.75, 0.9)
        end
    end
end

-------------------------------------------------------------------------------
-- Add Task Input Bar
-------------------------------------------------------------------------------
local inputBar = CreateFrame("Frame", nil, todoFrame, "BackdropTemplate")
inputBar:SetHeight(28)
inputBar:SetPoint("TOPLEFT", 12, -68)
inputBar:SetPoint("TOPRIGHT", -12, -68)
inputBar:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
})
inputBar:SetBackdropColor(0.04, 0.05, 0.07, 0.95)
inputBar:SetBackdropBorderColor(0.22, 0.25, 0.32, 0.85)

local addBtn = CreateFrame("Button", nil, inputBar, "BackdropTemplate")
addBtn:SetSize(72, 22)
addBtn:SetPoint("RIGHT", -3, 0)
addBtn:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
})
addBtn:SetBackdropColor(ACCENT.r * 0.22, ACCENT.g * 0.22, ACCENT.b * 0.22, 0.95)
addBtn:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.85)

local addBtnTxt = addBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
addBtnTxt:SetPoint("CENTER", 0, 0)
addBtnTxt:SetText("+ " .. ((FP.L and FP.L["TODO_ADD"]) or "Add"))
addBtnTxt:SetTextColor(1, 1, 1, 1)

addBtn:SetScript("OnEnter", function(self)
    self:SetBackdropColor(ACCENT.r * 0.35, ACCENT.g * 0.35, ACCENT.b * 0.35, 1)
    addBtnTxt:SetTextColor(ACCENT.r, ACCENT.g, ACCENT.b, 1)
end)
addBtn:SetScript("OnLeave", function(self)
    self:SetBackdropColor(ACCENT.r * 0.22, ACCENT.g * 0.22, ACCENT.b * 0.22, 0.95)
    addBtnTxt:SetTextColor(1, 1, 1, 1)
end)

local editBox = CreateFrame("EditBox", nil, inputBar)
editBox:SetFontObject("GameFontHighlightSmall")
editBox:SetPoint("LEFT", 8, 0)
editBox:SetPoint("RIGHT", addBtn, "LEFT", -6, 0)
editBox:SetHeight(20)
editBox:SetAutoFocus(false)
editBox:SetMaxLetters(120)

local placeholder = editBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
placeholder:SetPoint("LEFT", editBox, "LEFT", 0, 0)
placeholder:SetText((FP.L and FP.L["TODO_INPUT_HINT"]) or "Type a task or note and press Enter...")
placeholder:SetTextColor(0.50, 0.55, 0.60, 0.85)

editBox:SetScript("OnTextChanged", function(self)
    local txt = self:GetText() or ""
    if txt == "" then
        placeholder:Show()
    else
        placeholder:Hide()
    end
end)

local function SubmitNewTask()
    local raw = editBox:GetText() or ""
    local txt = raw:match("^%s*(.-)%s*$")
    if not txt or txt == "" then return end

    FP:AddTodoTask(txt, currentScope)
    editBox:SetText("")
    editBox:ClearFocus()
end

editBox:SetScript("OnEnterPressed", SubmitNewTask)
editBox:SetScript("OnEscapePressed", function(self)
    self:SetText("")
    self:ClearFocus()
end)
addBtn:SetScript("OnClick", SubmitNewTask)

-------------------------------------------------------------------------------
-- Scrollable Task List
-------------------------------------------------------------------------------
local scrollFrame = CreateFrame("ScrollFrame", "NexusKitTodoScrollFrame", todoFrame, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", 12, -104)
scrollFrame:SetPoint("BOTTOMRIGHT", -32, 42)

local scrollChild = CreateFrame("Frame", nil, scrollFrame)
scrollChild:SetSize(scrollFrame:GetWidth() or 386, 1)
scrollFrame:SetScrollChild(scrollChild)

local emptyFs = scrollFrame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
emptyFs:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
emptyFs:SetText((FP.L and FP.L["TODO_EMPTY"]) or "No tasks yet.\nType a task above to get started!")
emptyFs:SetJustifyH("CENTER")
emptyFs:Hide()

local taskRows = {}
local currentlyEditingRow = nil

local function CancelEditingRow(row)
    if not row or not row.isEditing then return end
    row.isEditing = false
    if currentlyEditingRow == row then
        currentlyEditingRow = nil
    end
    if row.inlineEditBox then
        row.inlineEditBox:Hide()
    end
    if row.textFs then
        row.textFs:Show()
    end
    if row.task and row.task.done and row.strikeLine then
        row.strikeLine:Show()
    end
    FP:RefreshTodoListUI()
end

local function SaveAndStopEditingRow(row)
    if not row or not row.isEditing then return end
    row.isEditing = false
    if currentlyEditingRow == row then
        currentlyEditingRow = nil
    end
    local newText = row.inlineEditBox and row.inlineEditBox:GetText()
    if row.inlineEditBox then
        row.inlineEditBox:Hide()
    end
    if row.textFs then
        row.textFs:Show()
    end
    if row.task and newText and newText:match("%S") then
        FP:EditTodoTask(row.task.id, currentScope, newText)
    else
        FP:RefreshTodoListUI()
    end
end

local function StartEditingRow(row)
    if not row or not row.task then return end
    if currentlyEditingRow and currentlyEditingRow ~= row then
        SaveAndStopEditingRow(currentlyEditingRow)
    end
    currentlyEditingRow = row
    row.isEditing = true
    if row.textFs then row.textFs:Hide() end
    if row.strikeLine then row.strikeLine:Hide() end
    if row.inlineEditBox then
        row.inlineEditBox:SetText(row.task.text or "")
        row.inlineEditBox:Show()
        row.inlineEditBox:SetFocus()
        row.inlineEditBox:HighlightText()
    end
end

local function GetOrCreateTaskRow(index)
    local row = taskRows[index]
    if row then return row end

    row = CreateFrame("Button", nil, scrollChild, "BackdropTemplate")
    row:SetHeight(26)
    row:SetPoint("TOPLEFT", 0, -((index - 1) * 28))
    row:SetPoint("RIGHT", scrollChild, "RIGHT", 0, 0)
    row:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.09, 0.11, 0.15, 0.85)
    row:SetBackdropBorderColor(0.18, 0.22, 0.28, 0.70)
    row:EnableMouse(true)

    -- Checkbox Button
    local checkBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    checkBtn:SetSize(16, 16)
    checkBtn:SetPoint("LEFT", 6, 0)
    checkBtn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    checkBtn:SetBackdropColor(0.04, 0.05, 0.08, 0.95)
    checkBtn:SetBackdropBorderColor(0.35, 0.40, 0.50, 0.85)

    -- Native Blizzard Glowing Checkmark texture
    local checkMark = checkBtn:CreateTexture(nil, "OVERLAY")
    checkMark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    checkMark:SetSize(18, 18)
    checkMark:SetPoint("CENTER", 0, 0)
    checkMark:Hide()
    row.checkMark = checkMark
    row.checkBtn = checkBtn

    local function StyleRowControlBtn(btn, borderR, borderG, borderB)
        btn:SetSize(20, 20)
        btn:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        btn:SetBackdropColor(0.06, 0.08, 0.12, 0.90)
        btn:SetBackdropBorderColor(borderR or 0.30, borderG or 0.35, borderB or 0.45, 0.75)
    end

    -- Delete ("X") button
    local delBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleRowControlBtn(delBtn, 0.45, 0.22, 0.24)
    delBtn:SetPoint("RIGHT", -4, 0)
    local delTxt = delBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    delTxt:SetPoint("CENTER", 0, 0)
    delTxt:SetText("X")
    delTxt:SetTextColor(0.90, 0.40, 0.42, 1)
    delBtn.txt = delTxt
    delBtn:SetScript("OnEnter", function(self)
        delTxt:SetTextColor(1, 0.25, 0.25, 1)
        delBtn:SetBackdropBorderColor(1, 0.3, 0.3, 0.95)
        row:SetBackdropColor(0.16, 0.08, 0.10, 0.90)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText((FP.L and FP.L["TODO_DEL_TIP"]) or "Elimina promemoria")
        GameTooltip:Show()
    end)
    delBtn:SetScript("OnLeave", function()
        delTxt:SetTextColor(0.90, 0.40, 0.42, 1)
        delBtn:SetBackdropBorderColor(0.45, 0.22, 0.24, 0.75)
        if row.task and row.task.done then
            row:SetBackdropColor(0.06, 0.08, 0.07, 0.75)
        else
            row:SetBackdropColor(0.09, 0.11, 0.15, 0.85)
        end
        GameTooltip:Hide()
    end)
    delBtn:SetScript("OnClick", function()
        if row.task then
            FP:DeleteTodoTask(row.task.id, currentScope)
        end
    end)
    row.delBtn = delBtn

    -- Move Up Button ("^")
    local upBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleRowControlBtn(upBtn)
    upBtn:SetPoint("RIGHT", delBtn, "LEFT", -3, 0)
    local upTxt = upBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    upTxt:SetPoint("CENTER", 0, -1)
    upTxt:SetText("^")
    upTxt:SetTextColor(0.85, 0.90, 0.98, 1)
    upBtn:SetScript("OnEnter", function(self)
        upTxt:SetTextColor(0, 1, 0.59, 1)
        upBtn:SetBackdropBorderColor(0, 1, 0.59, 0.9)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText((FP.L and FP.L["TODO_MOVE_UP"]) or "Sposta su (Priorita piu alta)")
        GameTooltip:Show()
    end)
    upBtn:SetScript("OnLeave", function()
        upTxt:SetTextColor(0.85, 0.90, 0.98, 1)
        upBtn:SetBackdropBorderColor(0.30, 0.35, 0.45, 0.75)
        GameTooltip:Hide()
    end)
    upBtn:SetScript("OnClick", function()
        if row.task then
            FP:MoveTodoTask(row.task.id, currentScope, -1)
        end
    end)
    row.upBtn = upBtn

    -- Move Down Button ("v")
    local dnBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleRowControlBtn(dnBtn)
    dnBtn:SetPoint("RIGHT", upBtn, "LEFT", -3, 0)
    local dnTxt = dnBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dnTxt:SetPoint("CENTER", 0, 1)
    dnTxt:SetText("v")
    dnTxt:SetTextColor(0.85, 0.90, 0.98, 1)
    dnBtn:SetScript("OnEnter", function(self)
        dnTxt:SetTextColor(0, 1, 0.59, 1)
        dnBtn:SetBackdropBorderColor(0, 1, 0.59, 0.9)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText((FP.L and FP.L["TODO_MOVE_DOWN"]) or "Sposta giu")
        GameTooltip:Show()
    end)
    dnBtn:SetScript("OnLeave", function()
        dnTxt:SetTextColor(0.85, 0.90, 0.98, 1)
        dnBtn:SetBackdropBorderColor(0.30, 0.35, 0.45, 0.75)
        GameTooltip:Hide()
    end)
    dnBtn:SetScript("OnClick", function()
        if row.task then
            FP:MoveTodoTask(row.task.id, currentScope, 1)
        end
    end)
    row.dnBtn = dnBtn

    -- Edit Button (Blizzard Guild Public Note quill/pen icon)
    local editBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
    StyleRowControlBtn(editBtn)
    editBtn:SetPoint("RIGHT", dnBtn, "LEFT", -3, 0)
    local editIcon = editBtn:CreateTexture(nil, "ARTWORK")
    editIcon:SetSize(14, 14)
    editIcon:SetPoint("CENTER", 0, 0)
    editIcon:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
    editBtn:SetScript("OnEnter", function(self)
        editBtn:SetBackdropBorderColor(1, 0.82, 0, 0.95)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText((FP.L and FP.L["TODO_EDIT_TIP"]) or "Modifica nota (oppure tasto destro)")
        GameTooltip:Show()
    end)
    editBtn:SetScript("OnLeave", function()
        editBtn:SetBackdropBorderColor(0.30, 0.35, 0.45, 0.75)
        GameTooltip:Hide()
    end)
    editBtn:SetScript("OnClick", function()
        StartEditingRow(row)
    end)
    row.editBtn = editBtn

    -- Task text (wraps cleanly across multiple lines for long notes)
    local textFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    textFs:SetPoint("LEFT", checkBtn, "RIGHT", 8, 0)
    textFs:SetPoint("RIGHT", editBtn, "LEFT", -4, 0)
    textFs:SetJustifyH("LEFT")
    textFs:SetJustifyV("MIDDLE")
    textFs:SetWordWrap(true)
    row.textFs = textFs

    -- Inline EditBox
    local inlineEditBox = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    inlineEditBox:SetPoint("LEFT", checkBtn, "RIGHT", 6, 0)
    inlineEditBox:SetPoint("RIGHT", editBtn, "LEFT", -4, 0)
    inlineEditBox:SetHeight(18)
    inlineEditBox:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    inlineEditBox:SetBackdropColor(0.04, 0.06, 0.09, 0.98)
    inlineEditBox:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.95)
    inlineEditBox:SetFontObject("GameFontHighlightSmall")
    inlineEditBox:SetAutoFocus(false)
    inlineEditBox:SetTextInsets(4, 4, 0, 0)
    inlineEditBox:SetMaxLetters(140)
    inlineEditBox:Hide()

    inlineEditBox:SetScript("OnEnterPressed", function()
        SaveAndStopEditingRow(row)
    end)
    inlineEditBox:SetScript("OnEscapePressed", function()
        CancelEditingRow(row)
    end)
    inlineEditBox:SetScript("OnEditFocusLost", function()
        if row.isEditing then
            SaveAndStopEditingRow(row)
        end
    end)
    row.inlineEditBox = inlineEditBox

    -- Strikethrough horizontal line across completed tasks
    local strikeLine = row:CreateTexture(nil, "OVERLAY", nil, 3)
    strikeLine:SetHeight(1)
    strikeLine:SetColorTexture(0.55, 0.60, 0.65, 0.90)
    strikeLine:Hide()
    row.strikeLine = strikeLine

    local function ToggleDone()
        if row.task then
            FP:ToggleTodoTaskDone(row.task.id, currentScope)
        end
    end
    checkBtn:SetScript("OnClick", ToggleDone)

    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            StartEditingRow(self)
        else
            ToggleDone()
        end
    end)

    row:SetScript("OnEnter", function(self)
        if self.task and self.task.done then
            self:SetBackdropColor(0.09, 0.16, 0.12, 0.95)
        else
            self:SetBackdropColor(0.14, 0.18, 0.25, 0.95)
        end
        if self.task and self.task.created then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.task.text or "Promemoria", 1, 1, 1, 1, true)
            GameTooltip:AddLine(string.format("Creato: %s", self.task.created), 0.65, 0.65, 0.65)
            if self.task.edited then
                GameTooltip:AddLine(string.format("Modificato: %s", self.task.edited), 0.55, 0.55, 0.55)
            end
            if self.task.done then
                GameTooltip:AddLine("Stato: |cff00ff00Completato (Tagliato)|r", 0.7, 0.7, 0.7)
                GameTooltip:AddLine("|cff40e0ffClick sinistro|r: riprendi promemoria.", 0.5, 0.8, 0.9)
            else
                GameTooltip:AddLine("Stato: |cff40e0ffIn corso (Da fare)|r", 0.7, 0.7, 0.7)
                GameTooltip:AddLine("|cff40e0ffClick sinistro|r: completa promemoria.", 0.5, 0.8, 0.9)
            end
            GameTooltip:AddLine("|cffffff00Click destro o icona nota|r: modifica testo.", 0.9, 0.85, 0.4)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        if self.task and self.task.done then
            self:SetBackdropColor(0.06, 0.08, 0.07, 0.75)
        else
            self:SetBackdropColor(0.09, 0.11, 0.15, 0.85)
        end
        if GameTooltip and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)

    taskRows[index] = row
    return row
end

-------------------------------------------------------------------------------
-- Bottom Toolbar
-------------------------------------------------------------------------------
local bottomDiv = todoFrame:CreateTexture(nil, "ARTWORK")
bottomDiv:SetPoint("BOTTOMLEFT", 4, 38)
bottomDiv:SetPoint("BOTTOMRIGHT", -4, 38)
bottomDiv:SetHeight(1)
bottomDiv:SetColorTexture(0.20, 0.24, 0.30, 0.70)

local statusFs = todoFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
statusFs:SetPoint("BOTTOMLEFT", 12, 14)
statusFs:SetText("0 attive, 0 completate")

local hudCheckBtn = CreateFrame("CheckButton", nil, todoFrame, "UICheckButtonTemplate")
hudCheckBtn:SetSize(20, 20)
hudCheckBtn:SetPoint("LEFT", statusFs, "RIGHT", 14, 0)
local hudCheckLbl = hudCheckBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hudCheckLbl:SetPoint("LEFT", hudCheckBtn, "RIGHT", 2, 0)
hudCheckLbl:SetText((FP.L and FP.L["TODO_SHOW_HUD"]) or "On-screen HUD")

hudCheckBtn:SetScript("OnClick", function(self)
    local s = GetSettings()
    s.showTodoHud = self:GetChecked() and true or false
    if FP.RefreshTodoHUD then FP:RefreshTodoHUD() end
end)

local clearDoneBtn = CreateFrame("Button", nil, todoFrame, "BackdropTemplate")
clearDoneBtn:SetSize(120, 20)
clearDoneBtn:SetPoint("BOTTOMRIGHT", -18, 10)
clearDoneBtn:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
})
clearDoneBtn:SetBackdropColor(0.14, 0.08, 0.10, 0.85)
clearDoneBtn:SetBackdropBorderColor(0.50, 0.30, 0.35, 0.80)
local clearDoneTxt = clearDoneBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
clearDoneTxt:SetPoint("CENTER", 0, 0)
clearDoneTxt:SetText((FP.L and FP.L["TODO_CLEAR_DONE"]) or "Svuota archivio")
clearDoneTxt:SetTextColor(0.9, 0.8, 0.85, 1)

clearDoneBtn:SetScript("OnEnter", function(self)
    self:SetBackdropColor(0.25, 0.10, 0.12, 0.95)
    clearDoneTxt:SetTextColor(1, 1, 1, 1)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText((FP.L and FP.L["TODO_CLEAR_DONE_TIP"]) or "Elimina definitivamente i promemoria completati dall'archivio.")
    GameTooltip:Show()
end)
clearDoneBtn:SetScript("OnLeave", function(self)
    self:SetBackdropColor(0.14, 0.08, 0.10, 0.85)
    clearDoneTxt:SetTextColor(0.9, 0.8, 0.85, 1)
    GameTooltip:Hide()
end)
clearDoneBtn:SetScript("OnClick", function()
    FP:ClearDoneTodoTasks(currentScope)
end)

local todoBodyRegions = {
    headerDiv, tabChar, tabGlobal, fAll, fActive, fDone,
    inputBar, scrollFrame, bottomDiv, statusFs, hudCheckBtn, clearDoneBtn,
}

local todoResizer
local LayoutTodoFrameControls

local function UpdateTodoStatusText(w)
    local a = statusFs.activeCount or 0
    local d = statusFs.doneCount or 0
    local compact = (w or 430) < 380
    if compact then
        statusFs:SetText(string.format("%d/%d", a, a + d))
        hudCheckLbl:SetText("HUD")
    else
        statusFs:SetText(string.format("%d attive, %d completate", a, d))
        hudCheckLbl:SetText((FP.L and FP.L["TODO_SHOW_HUD"]) or "On-screen HUD")
    end
end

LayoutTodoFrameControls = function()
    local s = GetSettings()
    if s.todoFrameMinimized == true then return end

    local w = todoFrame:GetWidth() or TODO_DEFAULT_W
    if w < TODO_MIN_W then w = TODO_MIN_W end
    local innerW = w - 24
    local compact = w < 420

    tabChar:ClearAllPoints()
    tabGlobal:ClearAllPoints()
    fAll:ClearAllPoints()
    fActive:ClearAllPoints()
    fDone:ClearAllPoints()
    inputBar:ClearAllPoints()
    scrollFrame:ClearAllPoints()

    if compact then
        local tabW = math.max(96, math.floor((innerW - 6) * 0.5))
        tabChar:SetSize(tabW, 20)
        tabChar:SetPoint("TOPLEFT", 12, -38)
        tabGlobal:SetSize(tabW, 20)
        tabGlobal:SetPoint("LEFT", tabChar, "RIGHT", 6, 0)

        local fW = math.max(58, math.floor((innerW - 8) / 3))
        fAll:SetSize(fW, 18)
        fAll:SetPoint("TOPLEFT", 12, -62)
        fActive:SetSize(fW, 18)
        fActive:SetPoint("LEFT", fAll, "RIGHT", 4, 0)
        fDone:SetSize(fW, 18)
        fDone:SetPoint("LEFT", fActive, "RIGHT", 4, 0)

        inputBar:SetPoint("TOPLEFT", 12, -85)
        inputBar:SetPoint("TOPRIGHT", -12, -85)
        addBtn:SetWidth(w < 340 and 54 or 66)

        scrollFrame:SetPoint("TOPLEFT", 12, -118)
        scrollFrame:SetPoint("BOTTOMRIGHT", -30, 42)
    else
        tabChar:SetSize(110, 22)
        tabChar:SetPoint("TOPLEFT", 12, -40)
        tabGlobal:SetSize(110, 22)
        tabGlobal:SetPoint("LEFT", tabChar, "RIGHT", 6, 0)

        fAll:SetSize(56, 20)
        fAll:SetPoint("LEFT", tabGlobal, "RIGHT", 12, 0)
        fActive:SetSize(56, 20)
        fActive:SetPoint("LEFT", fAll, "RIGHT", 4, 0)
        fDone:SetSize(56, 20)
        fDone:SetPoint("LEFT", fActive, "RIGHT", 4, 0)

        inputBar:SetPoint("TOPLEFT", 12, -68)
        inputBar:SetPoint("TOPRIGHT", -12, -68)
        addBtn:SetWidth(72)

        scrollFrame:SetPoint("TOPLEFT", 12, -104)
        scrollFrame:SetPoint("BOTTOMRIGHT", -32, 42)
    end

    UpdateTodoStatusText(w)
    hudCheckBtn:ClearAllPoints()
    hudCheckBtn:SetPoint("LEFT", statusFs, "RIGHT", compact and 8 or 14, 0)
    local clearW = compact and math.max(82, math.min(112, math.floor(w * 0.28))) or 120
    clearDoneBtn:SetSize(clearW, 20)

    local sfW = scrollFrame:GetWidth()
    local childW = (IsSafeNum(sfW) and sfW > 80) and (sfW - 2) or (w - 44)
    scrollChild:SetWidth(math.max(160, childW))
    if emptyFs then
        emptyFs:SetWidth(math.max(150, childW - 12))
    end
end

local function ApplyTodoFrameMinimized(collapse, skipSave)
    local s = GetSettings()
    local isMin = collapse and true or false
    if not skipSave and NexusKitDB and NexusKitDB.settings then
        NexusKitDB.settings.todoFrameMinimized = isMin
    end

    UpdateCollapseBtnTextures(todoMinimizeBtn, isMin)

    if isMin then
        for _, reg in ipairs(todoBodyRegions) do
            if reg and reg.Hide then reg:Hide() end
        end
        if todoResizer then todoResizer:Hide() end
        ApplyResizeBoundsCompat(todoFrame, TODO_MIN_W, TODO_COLLAPSED_H, TODO_MAX_W, TODO_COLLAPSED_H)
        PinFrameTopLeft(todoFrame)
        todoFrame:SetHeight(TODO_COLLAPSED_H)
    else
        ApplyResizeBoundsCompat(todoFrame, TODO_MIN_W, TODO_MIN_H, TODO_MAX_W, TODO_MAX_H)
        local targetH = ClampNum(s.todoFrameHeight, TODO_MIN_H, TODO_MAX_H, TODO_DEFAULT_H)
        PinFrameTopLeft(todoFrame)
        todoFrame:SetHeight(targetH)
        for _, reg in ipairs(todoBodyRegions) do
            if reg and reg.Show then reg:Show() end
        end
        if todoResizer then todoResizer:Show() end
        LayoutTodoFrameControls()
    end

    if not skipSave then
        SaveScaledFramePos(todoFrame, "todoFramePos")
    end
end

todoResizer = CreateResizeGrip(todoFrame, 16, function()
    local s = GetSettings()
    if s.todoFrameMinimized == true then return end
    todoFrame.isResizing = true
    PinFrameTopLeft(todoFrame)
    todoFrame:StartSizing("BOTTOMRIGHT")
end, function()
    todoFrame.isResizing = false
    todoFrame:StopMovingOrSizing()
    PinFrameTopLeft(todoFrame)
    if NexusKitDB and NexusKitDB.settings then
        NexusKitDB.settings.todoFrameWidth = ClampNum(todoFrame:GetWidth(), TODO_MIN_W, TODO_MAX_W, TODO_DEFAULT_W)
        if NexusKitDB.settings.todoFrameMinimized ~= true then
            NexusKitDB.settings.todoFrameHeight = ClampNum(todoFrame:GetHeight(), TODO_MIN_H, TODO_MAX_H, TODO_DEFAULT_H)
        end
        SaveScaledFramePos(todoFrame, "todoFramePos")
    end
    LayoutTodoFrameControls()
    if todoFrame:IsShown() then
        FP:RefreshTodoListUI()
    end
end)
todoResizer:SetPoint("BOTTOMRIGHT", -3, 3)

todoFrame:SetScript("OnSizeChanged", function(self)
    if self.isResizing then
        LayoutTodoFrameControls()
    end
end)

local function ToggleTodoFrameMinimized()
    local cur = GetSettings().todoFrameMinimized == true
    ApplyTodoFrameMinimized(not cur, false)
    if not (GetSettings().todoFrameMinimized == true) then
        FP:RefreshTodoListUI()
    end
end

todoMinimizeBtn:SetScript("OnClick", ToggleTodoFrameMinimized)
CreateTitleToggleButton(todoFrame, 6, -4, 28, todoMinimizeBtn, StartTodoFrameDrag, StopTodoFrameDrag, ToggleTodoFrameMinimized, function()
    return GetSettings().todoFrameMinimized == true
end)
todoMinimizeBtn:SetScript("OnEnter", function(self)
    local L = FP.L or {}
    local isMin = GetSettings().todoFrameMinimized == true
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(isMin and (L["UI_EXPAND_BTN"] or "Espandi finestra") or (L["UI_MINIMIZE_BTN"] or "Rimpicciolisci finestra"), 0, 1, 0.59)
    GameTooltip:AddLine(L["UI_RESIZE_SCALE_TIP"] or "Puoi anche trascinare l'angolo in basso a destra o usare Ctrl + Rotellina per ridimensionare.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
end)
todoMinimizeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

todoFrame:SetScript("OnMouseWheel", function(self, delta)
    if not (IsControlKeyDown and IsControlKeyDown()) then return end
    EnsureTodoTables()
    local cur = ClampNum(GetSettings().todoFrameScale, 0.60, 1.40, 1.0)
    local nextVal = ClampNum(math.floor((cur + (delta > 0 and 0.05 or -0.05)) * 100 + 0.5) / 100, 0.60, 1.40, 1.0)
    NexusKitDB.settings.todoFrameScale = nextVal
    if FP.ApplyTodoScale then FP:ApplyTodoScale() end
end)

-------------------------------------------------------------------------------
-- Floating Mini-HUD (Promemoria a Schermo / To-Do Notes)
-------------------------------------------------------------------------------
local todoHud = CreateFrame("Frame", "NexusKitTodoHUD", UIParent, "BackdropTemplate")
todoHud:SetSize(HUD_DEFAULT_W, 48)
todoHud:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 18, -320)
if todoHud.SetDontSavePosition then todoHud:SetDontSavePosition(true) end
todoHud:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
})
todoHud:SetBackdropColor(0.05, 0.07, 0.10, 0.92)
todoHud:SetBackdropBorderColor(ACCENT.r, ACCENT.g, ACCENT.b, 0.70)
todoHud:SetMovable(true)
todoHud:SetResizable(true)
ApplyResizeBoundsCompat(todoHud, HUD_MIN_W, HUD_MIN_H, HUD_MAX_W, HUD_MAX_H)
todoHud:EnableMouse(true)
todoHud:EnableMouseWheel(true)
todoHud:SetClampedToScreen(true)

local function SaveHudPosition()
    SaveScaledFramePos(todoHud, "todoHudPos")
end

todoHud:RegisterForDrag("LeftButton")
local function StartTodoHudDrag()
    local s = GetSettings()
    if s.todoHudLocked == true then return end
    todoHud.isDragging = true
    todoHud:StartMoving()
end

local function StopTodoHudDrag()
    todoHud.isDragging = false
    todoHud.lastDragStopAt = (GetTime and GetTime()) or 0
    todoHud:StopMovingOrSizing()
    PinFrameTopLeft(todoHud)
    SaveHudPosition()
end

todoHud:SetScript("OnDragStart", StartTodoHudDrag)
todoHud:SetScript("OnDragStop", StopTodoHudDrag)
todoHud:Hide()

todoHud.headerBg = todoHud:CreateTexture(nil, "BACKGROUND", nil, 1)
todoHud.headerBg:SetPoint("TOPLEFT", 1, -1)
todoHud.headerBg:SetPoint("TOPRIGHT", -1, -1)
todoHud.headerBg:SetHeight(20)
todoHud.headerBg:SetColorTexture(ACCENT.r * 0.18, ACCENT.g * 0.18, ACCENT.b * 0.18, 0.55)

-- Options Button (Native Blizzard UI-OptionsButton cog)
local hudOpenBtn = CreateFrame("Button", nil, todoHud)
hudOpenBtn:SetSize(14, 14)
hudOpenBtn:SetPoint("TOPRIGHT", -4, -3)
hudOpenBtn:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
hudOpenBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
hudOpenBtn:SetScript("OnClick", function()
    FP:ToggleTodoList()
end)
hudOpenBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Apri To-Do List")
    GameTooltip:Show()
end)
hudOpenBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Lock/Unlock Padlock Button
local hudLockBtn = CreateFrame("Button", nil, todoHud)
hudLockBtn:SetSize(14, 14)
hudLockBtn:SetPoint("TOPRIGHT", hudOpenBtn, "TOPLEFT", -2, 0)
hudLockBtn:SetHighlightTexture("Interface\\Buttons\\LockButton-Highlight")
if FP.CropButtonTextures then FP:CropButtonTextures(hudLockBtn, 0.15) end

-- Minimize/Collapse Button
local hudCollapseBtn = CreateFrame("Button", nil, todoHud)
hudCollapseBtn:SetSize(14, 14)
hudCollapseBtn:SetPoint("TOPRIGHT", hudLockBtn, "TOPLEFT", -2, 0)
hudCollapseBtn:SetHighlightTexture("Interface\\Buttons\\UI-Panel-CollapseButton-Highlight")
UpdateCollapseBtnTextures(hudCollapseBtn, false)

local hudTitle = todoHud:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hudTitle:SetPoint("TOPLEFT", 8, -4)
hudTitle:SetPoint("RIGHT", hudCollapseBtn, "LEFT", -3, 0)
hudTitle:SetJustifyH("LEFT")
hudTitle:SetWordWrap(false)
hudTitle:SetText((FP.L and FP.L["TODO_HUD_TITLE"]) or "To-Do Notes")
hudTitle:SetTextColor(ACCENT.r, ACCENT.g, ACCENT.b, 1)

local function UpdateHudLockVisual()
    local s = GetSettings()
    local locked = s.todoHudLocked == true
    if locked then
        hudLockBtn:SetNormalTexture("Interface\\Buttons\\LockButton-Locked-Up")
    else
        hudLockBtn:SetNormalTexture("Interface\\Buttons\\LockButton-Unlocked-Up")
    end
end

local todoHudResizer = CreateResizeGrip(todoHud, 12, function()
    local s = GetSettings()
    if s.todoHudLocked == true or s.todoHudMinimized == true then return end
    todoHud.isResizing = true
    ApplyResizeBoundsCompat(todoHud, HUD_MIN_W, HUD_MIN_H, HUD_MAX_W, HUD_MAX_H)
    PinFrameTopLeft(todoHud)
    todoHud:StartSizing("BOTTOMRIGHT")
end, function()
    todoHud.isResizing = false
    todoHud:StopMovingOrSizing()
    PinFrameTopLeft(todoHud)
    if NexusKitDB and NexusKitDB.settings then
        local w = ClampNum(todoHud:GetWidth(), HUD_MIN_W, HUD_MAX_W, HUD_DEFAULT_W)
        local h = todoHud:GetHeight() or 48
        NexusKitDB.settings.todoHudWidth = w
        local autoCount = math.min(todoHud.activeTaskCount or 6, 6)
        local fullH = 28 + (autoCount * 19)
        if (todoHud.activeTaskCount or 0) > 1 and h < fullH - 8 then
            NexusKitDB.settings.todoHudMaxRows = math.max(1, math.floor((h - 28) / 19))
        else
            NexusKitDB.settings.todoHudMaxRows = nil
        end
        SaveHudPosition()
    end
    FP:RefreshTodoHUD()
end)
todoHudResizer:SetPoint("BOTTOMRIGHT", -1, 1)

local function ToggleTodoHudMinimized()
    EnsureTodoTables()
    local cur = GetSettings().todoHudMinimized == true
    NexusKitDB.settings.todoHudMinimized = not cur
    PinFrameTopLeft(todoHud)
    SaveHudPosition()
    FP:RefreshTodoHUD()
end

hudCollapseBtn:SetScript("OnClick", ToggleTodoHudMinimized)
CreateTitleToggleButton(todoHud, 4, -1, 20, hudCollapseBtn, StartTodoHudDrag, StopTodoHudDrag, ToggleTodoHudMinimized, function()
    return GetSettings().todoHudMinimized == true
end)
hudCollapseBtn:SetScript("OnEnter", function(self)
    local L = FP.L or {}
    local isMin = GetSettings().todoHudMinimized == true
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(isMin and (L["UI_EXPAND_BTN"] or "Espandi finestra") or (L["UI_MINIMIZE_BTN"] or "Rimpicciolisci finestra"), 0, 1, 0.59)
    GameTooltip:AddLine(L["UI_RESIZE_SCALE_TIP"] or "Trascina l'angolo in basso a destra o usa Ctrl + Rotellina per ridimensionare.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
end)
hudCollapseBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

todoHud:SetScript("OnMouseWheel", function(_, delta)
    if not (IsControlKeyDown and IsControlKeyDown()) then return end
    EnsureTodoTables()
    local cur = ClampNum(GetSettings().todoHudScale, 0.60, 1.40, 1.0)
    local nextVal = ClampNum(math.floor((cur + (delta > 0 and 0.05 or -0.05)) * 100 + 0.5) / 100, 0.60, 1.40, 1.0)
    NexusKitDB.settings.todoHudScale = nextVal
    if FP.ApplyTodoScale then FP:ApplyTodoScale() end
end)

hudLockBtn:SetScript("OnClick", function()
    local s = GetSettings()
    s.todoHudLocked = not (s.todoHudLocked == true)
    UpdateHudLockVisual()
    FP:RefreshTodoHUD()
    if s.todoHudLocked then
        FP:Print("NexusKit: Finestra Promemoria To-Do bloccata.")
    else
        FP:Print("NexusKit: Finestra Promemoria To-Do sbloccata (trascinala con il tasto sinistro per spostarla).")
    end
end)
hudLockBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local s = GetSettings()
    if s.todoHudLocked == true then
        GameTooltip:SetText("Finestra To-Do Notes: Bloccata", 1, 0.82, 0)
        GameTooltip:AddLine("Clicca per sbloccare, spostare o ridimensionare.", 0.85, 0.85, 0.85, true)
    else
        GameTooltip:SetText("Finestra To-Do Notes: Sbloccata", 0.4, 0.9, 1)
        GameTooltip:AddLine("Trascina per spostare o l'angolo per ridimensionare.\nCtrl + Rotellina: cambia scala. Clicca per bloccare.", 0.85, 0.85, 0.85, true)
    end
    GameTooltip:Show()
end)
hudLockBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local hudRows = {}
local function GetOrCreateHudRow(idx)
    local r = hudRows[idx]
    if r then return r end

    r = CreateFrame("Button", nil, todoHud)
    r:SetHeight(18)
    r:SetPoint("TOPLEFT", 6, -24 - ((idx - 1) * 19))
    r:SetPoint("TOPRIGHT", -6, -24 - ((idx - 1) * 19))
    r:EnableMouse(true)
    r:RegisterForDrag("LeftButton")

    -- Drag support on rows so user can move the HUD by clicking and dragging anywhere
    r:SetScript("OnDragStart", function()
        local s = GetSettings()
        if s.todoHudLocked == true then return end
        todoHud.isDragging = true
        todoHud:StartMoving()
    end)
    r:SetScript("OnDragStop", function()
        todoHud.isDragging = false
        todoHud:StopMovingOrSizing()
        SaveHudPosition()
    end)

    -- Bullet as a solid colored 4x4 square dot
    local bullet = r:CreateTexture(nil, "ARTWORK")
    bullet:SetSize(4, 4)
    bullet:SetPoint("LEFT", 3, 0)
    bullet:SetColorTexture(ACCENT.r, ACCENT.g, ACCENT.b, 0.95)
    r.bullet = bullet

    local txt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", bullet, "RIGHT", 6, 0)
    txt:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    txt:SetJustifyH("LEFT")
    txt:SetWordWrap(false)
    r.txt = txt

    r:SetScript("OnClick", function(self)
        FP:ToggleTodoList(true)
    end)
    r:SetScript("OnEnter", function(self)
        if self.task then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.task.text or "Promemoria", 1, 1, 1, 1, true)
            GameTooltip:AddLine("Clicca per aprire la finestra To-Do List.", 0, 1, 0.59)
            GameTooltip:AddLine("Trascina per spostare la finestra.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)

    hudRows[idx] = r
    return r
end

function FP:ApplyTodoScale()
    local s = GetSettings()
    local frameScale = ClampNum(s.todoFrameScale, 0.60, 1.40, 1.0)
    local hudScale = ClampNum(s.todoHudScale, 0.60, 1.40, 1.0)
    todoFrame:SetScale(frameScale)
    RestoreScaledFramePos(todoFrame, "todoFramePos")
    todoHud:SetScale(hudScale)
    RestoreScaledFramePos(todoHud, "todoHudPos")
end

function FP:RefreshTodoHUD()
    UpdateHudLockVisual()
    local s = GetSettings()
    local hudScale = ClampNum(s.todoHudScale, 0.60, 1.40, 1.0)
    todoHud:SetScale(hudScale)
    if not todoHud.isDragging and not todoHud.isResizing then
        RestoreScaledFramePos(todoHud, "todoHudPos")
    end

    local show = s.showTodoHud == true
    if not show then
        todoHud:Hide()
        return
    end

    EnsureTodoTables()
    local activeTasks = {}
    for _, t in ipairs(NexusKitCharDB.todoList or {}) do
        if not t.done then
            activeTasks[#activeTasks + 1] = { id = t.id, text = t.text, scope = "char" }
        end
    end
    for _, t in ipairs(NexusKitDB.todoListGlobal or {}) do
        if not t.done then
            activeTasks[#activeTasks + 1] = { id = t.id, text = "[Acc] " .. t.text, scope = "global" }
        end
    end

    if #activeTasks == 0 then
        todoHud:Hide()
        return
    end

    todoHud.activeTaskCount = #activeTasks
    local hudW = ClampNum(s.todoHudWidth, HUD_MIN_W, HUD_MAX_W, HUD_DEFAULT_W)
    todoHud:SetWidth(hudW)

    local isMin = s.todoHudMinimized == true
    local locked = s.todoHudLocked == true
    UpdateCollapseBtnTextures(hudCollapseBtn, isMin)

    local baseTitle = (FP.L and FP.L["TODO_HUD_TITLE"]) or "To-Do Notes"

    if isMin then
        for _, r in ipairs(hudRows) do
            r.task = nil
            r:Hide()
        end
        if todoHudResizer then todoHudResizer:Hide() end
        hudTitle:SetText(string.format("%s (%d)", baseTitle, #activeTasks))
        ApplyResizeBoundsCompat(todoHud, HUD_MIN_W, HUD_COLLAPSED_H, HUD_MAX_W, HUD_COLLAPSED_H)
        todoHud:SetHeight(HUD_COLLAPSED_H)
        todoHud:Show()
        return
    end

    local capRows = IsSafeNum(s.todoHudMaxRows) and s.todoHudMaxRows or 6
    local maxRows = math.min(#activeTasks, math.max(1, math.min(capRows, 12)))
    for i = 1, maxRows do
        local r = GetOrCreateHudRow(i)
        r.task = activeTasks[i]
        r.txt:SetText(activeTasks[i].text or "")
        r:Show()
    end
    for i = maxRows + 1, #hudRows do
        hudRows[i].task = nil
        hudRows[i]:Hide()
    end

    if maxRows < #activeTasks then
        hudTitle:SetText(string.format("%s (%d/%d)", baseTitle, maxRows, #activeTasks))
    else
        hudTitle:SetText(baseTitle)
    end

    ApplyResizeBoundsCompat(todoHud, HUD_MIN_W, HUD_MIN_H, HUD_MAX_W, HUD_MAX_H)
    todoHud:SetHeight(28 + (maxRows * 19))
    if todoHudResizer then
        if locked then todoHudResizer:Hide() else todoHudResizer:Show() end
    end
    todoHud:Show()
end

-------------------------------------------------------------------------------
-- Refresh UI Function
-------------------------------------------------------------------------------
function FP:RefreshTodoListUI()
    EnsureTodoTables()
    StyleScopeTab(tabChar, (self.L and self.L["TODO_TAB_CHAR"]) or "Character", currentScope == "char")
    StyleScopeTab(tabGlobal, (self.L and self.L["TODO_TAB_GLOBAL"]) or "Account", currentScope == "global")
    UpdateFilterButtonsVisual()

    local s = GetSettings()
    hudCheckBtn:SetChecked(s.showTodoHud == true)

    local frameScale = ClampNum(s.todoFrameScale, 0.60, 1.40, 1.0)
    todoFrame:SetScale(frameScale)
    if not todoFrame.isDragging and not todoFrame.isResizing then
        RestoreScaledFramePos(todoFrame, "todoFramePos")
        local w = ClampNum(s.todoFrameWidth, TODO_MIN_W, TODO_MAX_W, TODO_DEFAULT_W)
        todoFrame:SetWidth(w)
        ApplyTodoFrameMinimized(s.todoFrameMinimized == true, true)
    else
        LayoutTodoFrameControls()
    end

    local list = GetTodoList(currentScope)
    local filtered = {}
    local activeCount = 0
    local doneCount = 0

    for _, t in ipairs(list) do
        if t.done then
            doneCount = doneCount + 1
        else
            activeCount = activeCount + 1
        end

        local match = false
        if currentFilter == "all" then
            match = true
        elseif currentFilter == "active" and not t.done then
            match = true
        elseif currentFilter == "done" and t.done then
            match = true
        end

        if match then
            filtered[#filtered + 1] = t
        end
    end

    statusFs.activeCount = activeCount
    statusFs.doneCount = doneCount
    UpdateTodoStatusText(todoFrame:GetWidth() or TODO_DEFAULT_W)

    if #filtered == 0 then
        emptyFs:Show()
    else
        emptyFs:Hide()
    end

    local yOffset = 0
    for i, t in ipairs(filtered) do
        local row = GetOrCreateTaskRow(i)
        row.task = t
        if row.isEditing then
            row.isEditing = false
            if row.inlineEditBox then row.inlineEditBox:Hide() end
            row.textFs:Show()
        end
        row.textFs:SetText(t.text or "?")

        local textH = row.textFs:GetStringHeight() or 14
        local rowH = math.max(26, math.ceil(textH) + 10)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -yOffset)
        row:SetPoint("RIGHT", scrollChild, "RIGHT", 0, 0)
        row:SetHeight(rowH)
        yOffset = yOffset + rowH + 2

        if t.done then
            row.checkMark:Show()
            row.checkBtn:SetBackdropBorderColor(0, 1, 0.59, 1)
            row.checkBtn:SetBackdropColor(0, 0.35, 0.18, 0.9)
            row.textFs:SetTextColor(0.55, 0.58, 0.62, 0.85)
            row:SetBackdropColor(0.06, 0.08, 0.07, 0.75)

            -- Strikethrough horizontal line across completed task
            row.strikeLine:ClearAllPoints()
            row.strikeLine:SetPoint("LEFT", row.textFs, "LEFT", 0, 0)
            local strWidth = row.textFs:GetStringWidth() or 0
            local maxW = (row.textFs:GetWidth() or 200)
            local w = math.min(strWidth, maxW)
            if w > 0 then
                row.strikeLine:SetWidth(w)
                row.strikeLine:Show()
            else
                row.strikeLine:Hide()
            end
        else
            row.checkMark:Hide()
            row.checkBtn:SetBackdropBorderColor(0.35, 0.40, 0.50, 0.85)
            row.checkBtn:SetBackdropColor(0.04, 0.05, 0.08, 0.95)
            row.textFs:SetTextColor(0.95, 0.96, 0.98, 1)
            row:SetBackdropColor(0.09, 0.11, 0.15, 0.85)
            row.strikeLine:Hide()
        end
        row:Show()
    end

    for i = #filtered + 1, #taskRows do
        taskRows[i].task = nil
        taskRows[i]:Hide()
    end

    local totalHeight = math.max(1, yOffset)
    scrollChild:SetHeight(totalHeight)

    self:RefreshTodoHUD()
end

-------------------------------------------------------------------------------
-- Controller Actions
-------------------------------------------------------------------------------
function FP:ToggleTodoList(show)
    if show == nil then
        if todoFrame:IsShown() then
            todoFrame:Hide()
        else
            todoFrame:Show()
            self:RefreshTodoListUI()
        end
    elseif show then
        todoFrame:Show()
        self:RefreshTodoListUI()
    else
        todoFrame:Hide()
    end
end

function FP:AddTodoTask(text, scope)
    if not text or text == "" then return end
    EnsureTodoTables()
    local list = GetTodoList(scope or currentScope)
    local newId = (GetTime and math.floor(GetTime() * 1000)) or (#list + 1)
    local curTime = (date and date("%d/%m %H:%M")) or "Oggi"

    local task = {
        id      = newId,
        text    = text,
        done    = false,
        created = curTime,
    }
    table.insert(list, 1, task)

    pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, "Master")
    self:RefreshTodoListUI()
end

function FP:EditTodoTask(id, scope, newText)
    EnsureTodoTables()
    if not id or not newText then return end
    newText = newText:match("^%s*(.-)%s*$") or ""
    if newText == "" then return end

    local list = GetTodoList(scope or currentScope)
    for _, t in ipairs(list) do
        if t.id == id then
            t.text = newText
            t.edited = (date and date("%d/%m %H:%M")) or "Adesso"
            pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, "Master")
            break
        end
    end
    self:RefreshTodoListUI()
    self:RefreshTodoHUD()
end

function FP:ToggleTodoTaskDone(id, scope)
    EnsureTodoTables()
    local list = GetTodoList(scope or currentScope)
    for _, t in ipairs(list) do
        if t.id == id then
            t.done = not t.done
            if t.done then
                pcall(PlaySound, SOUNDKIT.UI_QUEST_COMPLETE or 878, "Master")
            else
                pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or 857, "Master")
            end
            break
        end
    end
    self:RefreshTodoListUI()
end

function FP:DeleteTodoTask(id, scope)
    EnsureTodoTables()
    local list = GetTodoList(scope or currentScope)
    for i, t in ipairs(list) do
        if t.id == id then
            table.remove(list, i)
            pcall(PlaySound, 856, "Master")
            break
        end
    end
    self:RefreshTodoListUI()
end

function FP:MoveTodoTask(id, scope, direction)
    EnsureTodoTables()
    local list = GetTodoList(scope or currentScope)
    local idx = nil
    for i, t in ipairs(list) do
        if t.id == id then idx = i break end
    end
    if not idx then return end

    local targetIdx = idx + direction
    if targetIdx >= 1 and targetIdx <= #list then
        local item = table.remove(list, idx)
        table.insert(list, targetIdx, item)
        self:RefreshTodoListUI()
    end
end

function FP:ClearDoneTodoTasks(scope)
    EnsureTodoTables()
    local list = GetTodoList(scope or currentScope)
    for i = #list, 1, -1 do
        if list[i].done then
            table.remove(list, i)
        end
    end
    pcall(PlaySound, 856, "Master")
    self:RefreshTodoListUI()
end

-------------------------------------------------------------------------------
-- Event Registration & Auto-Login Initialization
-------------------------------------------------------------------------------
local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
evFrame:SetScript("OnEvent", function(self, event)
    EnsureTodoTables()
    if FP.ApplyTodoScale then
        FP:ApplyTodoScale()
    end
    if FP.RefreshTodoHUD then
        FP:RefreshTodoHUD()
    end
end)
