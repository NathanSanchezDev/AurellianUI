-- Hotbar: one solid dock at the bottom of the screen.
--
--   ┌──────────────────────────────────────────────────────────┐  <- gold rule
--   │ [st] │ [1][2][3][4][5][6][7][8][9][0][-][=]               │
--   │ ══════════════════════ XP ══════════════════════════════ │
--   └──────────────────────────────────────────────────────────┘
--
-- Bartender4 owns the secure buttons; this module sizes and places its bars, skins
-- the buttons (square icons, hairline frames, keybind badges) and draws the dock and
-- XP bar. Only textures, fonts, alpha and our own frames are touched on secure
-- buttons; bars are only moved out of combat.
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("hotbar")

local LAYOUT_VERSION = 4
local db
local skinned = {}

-- Dock geometry, in UIParent units.
local G = {
    mainSize = 48, mainGap = 5,          -- main bar buttons
    stanceSize = 36, stanceGap = 4,      -- stance buttons
    stanceSpace = 22,                    -- stance group -> main bar (divider sits in the middle)
    extraSize = 40, extraGap = 4,        -- optional extra rows (bars 5/6, only if they hold abilities)
    rowGap = 8,
    pad = 8,                             -- dock inner padding
    bottom = 8,                          -- dock distance from the screen bottom
    xpHeight = 6, xpGap = 6,             -- XP bar and its gap to the buttons
}
-- Forever's native button sizes (Bartender reads action buttons' size from the buttons)
local ACTION_BASE, STANCE_BASE = 45, 30

---------------------------------------------------------------------------
-- Keybind badge
---------------------------------------------------------------------------
local KEY_SHORT = {
    { "SHIFT%-", "S" }, { "CTRL%-", "C" }, { "ALT%-", "A" }, { "META%-", "M" },
    { "MOUSE ?WHEEL ?UP", "WU" }, { "MOUSE ?WHEEL ?DOWN", "WD" },
    { "MIDDLE MOUSE", "M3" }, { "MOUSE ?BUTTON ?", "M" }, { "^BUTTON", "M" },
    { "NUM ?PAD ?", "N" }, { "SPACEBAR", "SPC" }, { "SPACE", "SPC" },
    { "BACKSPACE", "BS" }, { "CAPSLOCK", "CAP" }, { "PAGEUP", "PU" }, { "PAGEDOWN", "PD" },
    { "INSERT", "INS" }, { "DELETE", "DEL" }, { "HOME", "HM" },
}

local function ShortKey(text)
    if not text or text == "" or text == RANGE_INDICATOR then return nil end
    text = text:upper()
    for _, r in ipairs(KEY_SHORT) do text = text:gsub(r[1], r[2]) end
    -- collapse modifier prefixes: "C-S-E" -> "CSE"
    for _ = 1, 3 do text = text:gsub("^([SCAM]+)%-(.)", "%1%2") end
    return text
end

local function BindingFor(btn)
    if btn.GetHotkey then -- Bartender / LibActionButton buttons know their own binding
        local ok, key = pcall(btn.GetHotkey, btn)
        if ok then return ShortKey(key) end
    end
    local cmd = btn.commandName or btn.bindingAction
    if not cmd and btn:GetName() then cmd = "CLICK " .. btn:GetName() .. ":LeftButton" end
    local key = cmd and GetBindingKey(cmd)
    return key and ShortKey(GetBindingText(key, true)) or nil
end

local function HasActionOn(btn)
    if btn.HasAction then
        local ok, v = pcall(btn.HasAction, btn)
        if ok then return v and true or false end
    elseif btn.action then
        return HasAction(btn.action)
    end
    return true
end

local function CreateBadge(btn)
    local badge = CreateFrame("Frame", nil, btn)
    badge:SetSize(16, 14)
    badge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    badge:SetFrameLevel(btn:GetFrameLevel() + 4)
    local bg = badge:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.02, 0.022, 0.03, 0.85)
    local line = badge:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
    line:SetColorTexture(S.c.goldDim[1], S.c.goldDim[2], S.c.goldDim[3], 0.9)
    badge.text = badge:CreateFontString(nil, "OVERLAY")
    S.Font(badge.text, "title", 10)
    badge.text:SetPoint("CENTER", 0, 0)
    badge.text:SetTextColor(unpack(S.c.ink))
    btn.__auiBadge = badge
end

local function UpdateBadge(btn)
    local badge = btn.__auiBadge
    if not badge then return end
    local key = HasActionOn(btn) and BindingFor(btn) or nil -- no key labels on empty slots
    if key then
        badge.text:SetText(key)
        badge:SetWidth(math.max(16, math.ceil(badge.text:GetStringWidth()) + 8))
        badge:Show()
    else
        badge:Hide()
    end
end

---------------------------------------------------------------------------
-- Button skin
---------------------------------------------------------------------------
local function HideTex(t)
    if t then t:SetAlpha(0) end
end

local function KeepNormalHidden(btn)
    HideTex(btn:GetNormalTexture())
end

-- Everything that writes into the button's corners (hotkey, rank, macro name) gives way
-- to our badge; only the stack count stays.
local function SilenceStrayText(btn)
    for _, r in ipairs({ btn:GetRegions() }) do
        if r:GetObjectType() == "FontString" and r ~= btn.Count then
            r:SetAlpha(0)
        end
    end
end

local function UpdateEmpty(btn)
    local has = HasActionOn(btn)
    local on = btn.GetChecked and btn:GetChecked()
    if btn.__auiEdge then
        S.SetBorderColor(btn.__auiEdge, on and S.c.gold
            or (has and S.c.line or { S.c.line[1], S.c.line[2], S.c.line[3], 0.2 }))
    end
    if btn.__auiBg then btn.__auiBg:SetAlpha(has and 1 or 0.5) end
end

local function Skin(btn)
    if not btn or btn.__auiSkin then return end
    btn.__auiSkin = true
    skinned[#skinned + 1] = btn

    local icon = btn.icon or btn.Icon or (btn:GetName() and _G[btn:GetName() .. "Icon"])
    if icon then
        if btn.IconMask and icon.RemoveMaskTexture then
            pcall(icon.RemoveMaskTexture, icon, btn.IconMask)
        end
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    KeepNormalHidden(btn)
    hooksecurefunc(btn, "SetNormalTexture", KeepNormalHidden)
    if btn.SetNormalAtlas then hooksecurefunc(btn, "SetNormalAtlas", KeepNormalHidden) end
    HideTex(btn.SlotBackground)
    HideTex(btn.SlotArt)
    HideTex(btn.FloatingBG)

    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetPoint("TOPLEFT", -1, 1); bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0.015, 0.016, 0.02, 0.95)
    btn.__auiBg = bg
    local edge = CreateFrame("Frame", nil, btn)
    edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetFrameLevel(btn:GetFrameLevel() + 3)
    S.Border(edge, S.c.line)
    btn.__auiEdge = edge

    local g = S.c.gold
    local hl = btn:GetHighlightTexture()
    if hl then hl:SetColorTexture(1, 1, 1, 0.12); if icon then hl:SetAllPoints(icon) end end
    local pushed = btn.GetPushedTexture and btn:GetPushedTexture()
    if pushed then pushed:SetColorTexture(g[1], g[2], g[3], 0.25); if icon then pushed:SetAllPoints(icon) end end
    local checked = btn.GetCheckedTexture and btn:GetCheckedTexture()
    if checked then checked:SetColorTexture(g[1], g[2], g[3], 0.30); if icon then checked:SetAllPoints(icon) end end

    if btn.Count then S.Font(btn.Count, "title", 12, "OUTLINE") end
    SilenceStrayText(btn)
    CreateBadge(btn)
    UpdateBadge(btn)
    UpdateEmpty(btn)

    local cd = btn.cooldown or btn.Cooldown
    if cd then
        if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.75) end
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
        if fs then S.Font(fs, "title", 16, "OUTLINE") end
    end

    if btn.SetChecked then
        hooksecurefunc(btn, "SetChecked", function(self) UpdateEmpty(self) end)
    end
    btn:HookScript("OnEnter", function(self) S.SetBorderColor(self.__auiEdge, S.c.gold) end)
    btn:HookScript("OnLeave", function(self) UpdateEmpty(self) end)
end

local BLIZZARD_BARS = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}

function M:SkinAll()
    if not db.skin then return end
    for i = 1, 180 do Skin(_G["BT4Button" .. i]) end
    for i = 1, 10 do
        Skin(_G["BT4StanceButton" .. i]); Skin(_G["BT4PetButton" .. i])
        Skin(_G["StanceButton" .. i]); Skin(_G["PetActionButton" .. i])
    end
    for _, prefix in ipairs(BLIZZARD_BARS) do
        for i = 1, 12 do Skin(_G[prefix .. i]) end
    end
end

local function RefreshAll()
    for _, btn in ipairs(skinned) do
        SilenceStrayText(btn)
        UpdateBadge(btn)
        UpdateEmpty(btn)
    end
end

---------------------------------------------------------------------------
-- XP bar (inside the dock)
---------------------------------------------------------------------------
local dock

local function WatchedFaction()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local d = C_Reputation.GetWatchedFactionData()
        if d and d.name and d.name ~= "" then
            return d.name, d.currentReactionThreshold or 0, d.nextReactionThreshold or 1, d.currentStanding or 0
        end
    end
    if GetWatchedFactionInfo then
        local name, _, min, max, value = GetWatchedFactionInfo()
        if name then return name, min, max, value end
    end
end

local function AtMaxLevel()
    if IsPlayerAtEffectiveMaxLevel then return IsPlayerAtEffectiveMaxLevel() end
    return GetMaxPlayerLevel and UnitLevel("player") >= GetMaxPlayerLevel()
end

local function UpdateXP()
    if not dock then return end
    local xp = dock.xp
    local w = xp:GetWidth()
    if AtMaxLevel() then
        local name, min, max, value = WatchedFaction()
        if not name then xp:Hide() return end
        xp.mode = "rep"
        xp:SetMinMaxValues(0, math.max(max - min, 1))
        xp:SetValue(value - min)
        xp.fill:SetGradient("HORIZONTAL", CreateColor(0.18, 0.45, 0.3, 1), CreateColor(0.35, 0.75, 0.5, 1))
        xp.rested:Hide()
        xp:Show()
        return
    end
    xp.mode = "xp"
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if not max or max <= 0 then max = 1 end
    xp:SetMinMaxValues(0, max)
    xp:SetValue(cur)
    local g, gd = S.c.gold, S.c.goldDim
    xp.fill:SetGradient("HORIZONTAL", CreateColor(gd[1], gd[2], gd[3], 1), CreateColor(g[1], g[2], g[3], 1))
    local rest = GetXPExhaustion and GetXPExhaustion() or 0
    if rest and rest > 0 and w and w > 0 then
        xp.rested:SetWidth(math.max(1, math.min(cur + rest, max) / max * w))
        xp.rested:Show()
    else
        xp.rested:Hide()
    end
    xp:Show()
end

local function XPTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local fmt = BreakUpLargeNumbers or tostring
    if self.mode == "rep" then
        local name, min, max, value = WatchedFaction()
        if name then
            GameTooltip:SetText(name, 1, 1, 1)
            GameTooltip:AddLine(("%s / %s"):format(fmt(value - min), fmt(max - min)), unpack(S.c.ink))
        end
    else
        local cur, max = UnitXP("player"), math.max(UnitXPMax("player"), 1)
        local rest = GetXPExhaustion and GetXPExhaustion() or 0
        GameTooltip:SetText(("Level %d"):format(UnitLevel("player")), 1, 1, 1)
        GameTooltip:AddLine(("%s / %s XP   (%.1f%%)"):format(fmt(cur), fmt(max), cur / max * 100), unpack(S.c.ink))
        GameTooltip:AddLine(("%s to the next level"):format(fmt(max - cur)), unpack(S.c.inkDim))
        if rest and rest > 0 then
            GameTooltip:AddLine(("Rested: %s   (%.0f%%)"):format(fmt(rest), rest / max * 100), 0.45, 0.65, 1)
        end
    end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Dock
---------------------------------------------------------------------------
local function BuildDock()
    if dock then return dock end
    dock = CreateFrame("Frame", "AurellianUIDock", UIParent)
    dock:SetFrameStrata("BACKGROUND")
    S.Plate(dock, true)
    local rule = S.Rule(dock, 10)
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", dock, "TOPLEFT", 1, -1)
    rule:SetPoint("TOPRIGHT", dock, "TOPRIGHT", -1, -1)

    dock.divider = dock:CreateTexture(nil, "ARTWORK")
    dock.divider:SetWidth(1)
    dock.divider:SetColorTexture(S.c.goldDim[1], S.c.goldDim[2], S.c.goldDim[3], 0.7)

    local xp = CreateFrame("StatusBar", nil, dock)
    xp:SetHeight(G.xpHeight)
    xp:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", G.pad, G.pad)
    xp:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", -G.pad, G.pad)
    xp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    xp.fill = xp:GetStatusBarTexture()
    local track = xp:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(1, 1, 1, 0.06)
    xp.rested = xp:CreateTexture(nil, "BORDER")
    xp.rested:SetPoint("TOPLEFT"); xp.rested:SetPoint("BOTTOMLEFT")
    xp.rested:SetColorTexture(0.35, 0.55, 0.95, 0.35)
    -- tenths, like WoW's segmented bar but quiet
    xp.ticks = {}
    for i = 1, 9 do
        local t = xp:CreateTexture(nil, "OVERLAY")
        t:SetWidth(1)
        t:SetColorTexture(0, 0, 0, 0.55)
        xp.ticks[i] = t
    end
    xp:SetScript("OnSizeChanged", function(self, w)
        for i, t in ipairs(self.ticks) do
            t:ClearAllPoints()
            t:SetPoint("TOP", self, "TOPLEFT", w * i / 10, 0)
            t:SetPoint("BOTTOM", self, "BOTTOMLEFT", w * i / 10, 0)
        end
        UpdateXP()
    end)
    S.Border(xp, { S.c.line[1], S.c.line[2], S.c.line[3], 0.35 })
    xp:EnableMouse(true)
    xp:SetScript("OnEnter", XPTooltip)
    xp:SetScript("OnLeave", function() GameTooltip:Hide() end)
    dock.xp = xp
    return dock
end

---------------------------------------------------------------------------
-- Bar placement
---------------------------------------------------------------------------
local function Bartender() return _G.Bartender4 end

local function ActionBarsModule()
    local bt = Bartender()
    return bt and bt:GetModule("ActionBars", true)
end

local function BarHasActions(id)
    local first = (id - 1) * 12
    for slot = first + 1, first + 12 do
        if HasAction(slot) then return true end
    end
    return false
end

local function Span(n, size, gap)
    if n <= 0 then return 0 end
    return n * size + (n - 1) * gap
end

-- UIParent-unit rect (left, bottom, right, top) of a bar's visible buttons.
local function ButtonsRect(bar)
    local ui = UIParent:GetEffectiveScale()
    local l, b, r, t
    for _, btn in ipairs(bar.buttons or {}) do
        if btn:IsShown() then
            local x, y, w, h = btn:GetRect()
            if x then
                local k = btn:GetEffectiveScale() / ui
                local x1, y1, x2, y2 = x * k, y * k, (x + w) * k, (y + h) * k
                l = l and math.min(l, x1) or x1
                b = b and math.min(b, y1) or y1
                r = r and math.max(r, x2) or x2
                t = t and math.max(t, y2) or y2
            end
        end
    end
    return l, b, r, t
end

-- Puts the top-left corner of a Bartender bar's first button at (left, top): left is
-- measured from the screen's horizontal center, top from the screen bottom.
-- Bartender (LibWindow) stores positions in UIParent units and lays the first button
-- out 5 units right and 3 down from the bar's 1px anchor, in bar units. The second
-- pass measures the real buttons and removes any residual.
local function PlaceBar(bar, left, top)
    local pos = bar.config and bar.config.position
    if not pos then return end
    local s = pos.scale or 1
    pos.point, pos.x, pos.y = "BOTTOM", left - 5 * s, top + 3 * s
    bar:LoadPosition()
    local l, _, _, t = ButtonsRect(bar)
    if l then
        local dx = (UIParent:GetWidth() / 2 + left) - l
        local dy = top - t
        if math.abs(dx) > 0.5 or math.abs(dy) > 0.5 then
            pos.x, pos.y = pos.x + dx, pos.y + dy
            bar:LoadPosition()
        end
    end
end

local function Round(v) return v and math.floor(v * 10 + 0.5) / 10 end

function M:Arrange()
    if not db.dock then
        if dock then dock:Hide() end
        return
    end
    local AB = ActionBarsModule()
    local main = AB and AB.actionbars and AB.actionbars[1]
    if not main or not main.config then return end
    if InCombatLockdown() then
        ns.OutOfCombat(function() M:Arrange() end)
        return
    end

    local bt = Bartender()
    local stanceMod = bt:GetModule("StanceBar", true)
    local stance = stanceMod and stanceMod:IsEnabled() and stanceMod.bar
    local nStance = stance and (stance.numbuttons or 0) or 0

    local mainW = Span(12, G.mainSize, G.mainGap)
    local stanceW = Span(nStance, G.stanceSize, G.stanceGap)
    local lead = nStance > 0 and (stanceW + G.stanceSpace) or 0
    local groupW = lead + mainW
    local groupLeft = -groupW / 2
    local mainLeft = groupLeft + lead

    local xpBottom = G.bottom + G.pad
    local mainBottom = xpBottom + G.xpHeight + G.xpGap
    local mainTop = mainBottom + G.mainSize
    PlaceBar(main, mainLeft, mainTop)

    if nStance > 0 then
        PlaceBar(stance, groupLeft, mainBottom + (G.mainSize + G.stanceSize) / 2)
    end

    local top = mainTop
    for _, id in ipairs({ 6, 5 }) do
        local bar = AB.actionbars[id]
        if bar and bar.config and bar.config.enabled then
            local w = Span(12, G.extraSize, G.extraGap)
            top = top + G.rowGap + G.extraSize
            PlaceBar(bar, mainLeft + (mainW - w) / 2, top)
        end
    end

    BuildDock()
    local left = groupLeft - G.pad
    dock:ClearAllPoints()
    dock:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", left, G.bottom)
    dock:SetSize(groupW + 2 * G.pad, (top + G.pad) - G.bottom)
    dock.divider:ClearAllPoints()
    dock.divider:SetPoint("BOTTOM", UIParent, "BOTTOM", mainLeft - G.stanceSpace / 2, mainBottom + 6)
    dock.divider:SetHeight(G.mainSize - 12)
    dock.divider:SetShown(nStance > 0)

    -- the dock follows the main bar (hidden in vehicles / pet battles, faded with it)
    if not dock.__linked then
        dock.__linked = true
        main:HookScript("OnShow", function() dock:Show() end)
        main:HookScript("OnHide", function() dock:Hide() end)
        hooksecurefunc(main, "SetAlpha", function(_, a) dock:SetAlpha(a) end)
    end
    dock:SetShown(main:IsShown())
    dock:SetAlpha(main:GetAlpha())
    UpdateXP()

    -- what actually landed where, saved for troubleshooting (/reload writes it to disk)
    local function R(bar)
        if not bar then return nil end
        local l, b, r, t = ButtonsRect(bar)
        local cx = UIParent:GetWidth() / 2
        return { Round(l and l - cx), Round(b), Round(r and r - cx), Round(t) }
    end
    db.diag = {
        ui = { Round(UIParent:GetWidth()), Round(UIParent:GetHeight()), Round(UIParent:GetEffectiveScale()) },
        main = R(main), stance = nStance > 0 and R(stance) or nil, stanceCount = nStance,
        want = { mainLeft = Round(mainLeft), mainTop = Round(mainTop) },
    }
end

---------------------------------------------------------------------------
-- One-time Bartender setup (re-run when LAYOUT_VERSION changes)
---------------------------------------------------------------------------
function M:ApplyCleanLayout(silent)
    local bt = Bartender()
    if not bt then
        if not silent then ns.Print("Bartender4 isn't loaded; use Edit Mode to arrange Blizzard's bars.") end
        return
    end
    ns.OutOfCombat(function()
        local presets = bt:GetModule("Presets", true)
        if not presets or not presets.ResetProfile then return end
        presets:ResetProfile("SINGLE_CLASSIC")

        local function Toggle(name, on)
            local m = bt:GetModule(name, true)
            if m and m.ToggleModule then m:ToggleModule(nil, on) end
        end
        Toggle("BlizzardArt", false)
        Toggle("StatusTrackingBar", not db.dock) -- the dock draws its own XP bar
        Toggle("StanceBar", true)
        bt.db.profile.outofrange = "button" -- range and power show on the icon itself

        local AB = ActionBarsModule()
        local bars = bt.db:GetNamespace("ActionBars").profile.actionbars
        local base = (AB and AB.actionbars and AB.actionbars[1] and AB.actionbars[1].button_width) or ACTION_BASE
        local function Size(cfg, size, gap)
            local s = size / base
            cfg.position = cfg.position or {}
            cfg.position.scale = s
            cfg.padding = gap / s
        end

        Size(bars[1], G.mainSize, G.mainGap)
        bars[1].showgrid = true
        bars[1].rows = 1
        -- bar 2 is the main bar's second page; 7-9 are a warrior's stance pages of the
        -- main bar in Forever; the rest only stay if they actually hold abilities
        for _, id in ipairs({ 2, 7, 8, 9, 10, 13, 14, 15 }) do
            if bars[id] then bars[id].enabled = false end
        end
        for _, id in ipairs({ 3, 4, 5, 6 }) do
            if bars[id] then
                local has = BarHasActions(id)
                bars[id].enabled = has
                if has and (id == 5 or id == 6) then
                    Size(bars[id], G.extraSize, G.extraGap)
                    bars[id].showgrid = false
                    bars[id].rows = 1
                end
            end
        end

        local st = bt.db:GetNamespace("StanceBar").profile
        st.position = st.position or {}
        st.position.scale = G.stanceSize / STANCE_BASE
        st.padding = G.stanceGap / st.position.scale

        bt:UpdateModuleConfigs()
        db.layoutApplied = true
        db.layoutVersion = LAYOUT_VERSION
        C_Timer.After(0.3, function()
            M:SkinAll()
            M:Arrange()
            RefreshAll()
        end)
        if not silent then ns.Print("bar layout applied") end
    end)
end

---------------------------------------------------------------------------
-- Optional fade out of combat
---------------------------------------------------------------------------
local function BarFrames()
    local list = {}
    for i = 1, 10 do
        local f = _G["BT4Bar" .. i]
        if f then list[#list + 1] = f end
    end
    if _G.BT4BarStanceBar then list[#list + 1] = _G.BT4BarStanceBar end
    if #list == 0 then
        for _, n in ipairs({ "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight" }) do
            if _G[n] then list[#list + 1] = _G[n] end
        end
    end
    return list
end

local function SetBarAlpha(a)
    for _, f in ipairs(BarFrames()) do S.Fade(f, a, 0.25) end
end

---------------------------------------------------------------------------
function M:Init(cfg)
    db = cfg
    if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "countdownForCooldowns", "1") end

    ns.On("PLAYER_ENTERING_WORLD", function()
        C_Timer.After(1.5, function()
            if Bartender() and (db.layoutVersion or 0) < LAYOUT_VERSION then
                M:ApplyCleanLayout(true)
                return
            end
            M:SkinAll()
            M:Arrange()
            RefreshAll()
            if db.fadeOutOfCombat and not InCombatLockdown() then SetBarAlpha(db.fadeAlpha) end
        end)
    end)
    local function Rearrange()
        C_Timer.After(0.3, function()
            M:SkinAll()
            M:Arrange()
            RefreshAll()
        end)
    end
    ns.On("UPDATE_SHAPESHIFT_FORMS", Rearrange)
    ns.On("UI_SCALE_CHANGED", Rearrange)
    ns.On("DISPLAY_SIZE_CHANGED", Rearrange)
    ns.On("UPDATE_BINDINGS", function() C_Timer.After(0.1, RefreshAll) end)
    ns.On("ACTIONBAR_SLOT_CHANGED", function() C_Timer.After(0.1, RefreshAll) end)
    for _, e in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "UPDATE_FACTION" }) do
        ns.On(e, function() UpdateXP() end)
    end
    ns.On("PLAYER_REGEN_DISABLED", function() if db.fadeOutOfCombat then SetBarAlpha(1) end end)
    ns.On("PLAYER_REGEN_ENABLED", function()
        if db.fadeOutOfCombat then C_Timer.After(2, function() SetBarAlpha(db.fadeAlpha) end) end
    end)
end
