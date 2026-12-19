-- Feature hub: replaces the Escape menu with a full-screen tile menu (New World style)
-- and retires the micro-menu and bag bar.
--
-- Each tile calls the same toggle function its Blizzard micro button calls (taken from
-- the Forever branch of Blizzard_MicroMenu). Secure "click" delegation is not used: in
-- Forever it silently refuses to press buttons that reject scripted input.
-- The hub never opens in combat; the stock menu shows instead.
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("hub")

local db, hub
local Build -- defined below, used by M:Open
local bypass = false

local function Call(fnName, ...)
    local f = _G[fnName]
    if type(f) == "function" then f(...) return true end
end

local function CanCall(fnName)
    return type(_G[fnName]) == "function"
end

local function OpenGroupFinder()
    local style = C_LFGList and C_LFGList.GetPremadeGroupFinderStyle and C_LFGList.GetPremadeGroupFinderStyle()
    local styles = Enum.PremadeGroupFinderStyle or {}
    if style ~= nil and style == styles.Disabled then
        ns.Print("the Group Finder is turned off in this game mode")
        return
    end
    if style ~= nil and style == styles.Vanilla and C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_GroupFinder_VanillaStyle") then
        pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
        if not C_AddOns.IsAddOnLoaded("Blizzard_GroupFinder_VanillaStyle") then
            ns.Print(("the Group Finder couldn't load (style %s); report this to Claude"):format(tostring(style)))
            return
        end
    end
    Call("ToggleGroupFinderFrame")
end

local function SpellsTab(tabKey)
    return function()
        local tabs = PlayerSpellsUtil and PlayerSpellsUtil.FrameTabs
        PlayerSpellsUtil.TogglePlayerSpellsFrame(tabs and tabs[tabKey])
    end
end

-- { label, icon, micro button (mirrors Forever's menu bar: hidden = no tile,
--   disabled = greyed tile), open() }
local TILES = {
    { "Character", "Interface\\Icons\\INV_Helmet_03", "CharacterMicroButton",
        function() Call("ToggleCharacter", "PaperDollFrame") end },
    { "Inventory", "Interface\\Icons\\INV_Misc_Bag_08", nil, function() Call("ToggleAllBags") end },
    { "World Map", "Interface\\Icons\\INV_Misc_Map_01", nil, function() Call("ToggleWorldMap") end },
    { "Quests", "Interface\\Icons\\INV_Misc_Book_08", "QuestLogMicroButton", function() Call("ToggleQuestLog") end },
    { "Spellbook", "Interface\\Icons\\INV_Misc_Book_07", "SpellbookMicroButton", SpellsTab("SpellBook") },
    { "Talents", "Interface\\Icons\\Ability_Warrior_BattleShout", "TalentMicroButton", SpellsTab("ClassTalents") },
    { "Professions", "Interface\\Icons\\Trade_BlackSmithing", "ProfessionMicroButton", function() Call("ToggleProfessionsBook") end },
    { "Social", "Interface\\Icons\\INV_Letter_15", nil, function() Call("ToggleFriendsFrame") end },
    { "Guild", "Interface\\Icons\\INV_Shirt_GuildTabard_01", "GuildMicroButton", function() Call("ToggleGuildFrame") end },
    { "Group Finder", "Interface\\Icons\\INV_Misc_GroupNeedMore", "LFDMicroButton", OpenGroupFinder },
    { "Collections", "Interface\\Icons\\Ability_Mount_RidingHorse", "CollectionsMicroButton",
        function() Call("ToggleCollectionsJournal") end },
    { "Adventure Guide", "Interface\\Icons\\INV_Misc_Book_09", "EJMicroButton", function() Call("ToggleEncounterJournal") end },
    { "Legacy", "Interface\\Icons\\INV_Misc_Rune_01", "LegacyMicroButton", function() Call("ToggleLegacySystemUI") end },
    { "Housing", "Interface\\Icons\\INV_Misc_Key_03", "HousingMicroButton", function()
        if HousingFramesUtil and HousingFramesUtil.ToggleHousingDashboard then
            HousingFramesUtil.ToggleHousingDashboard()
        end
    end },
}
local tileButtons = {}

local COLS, TILE_W, TILE_H, TILE_GAP = 5, 156, 108, 10

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
function M:Close()
    if GameMenuFrame and GameMenuFrame:IsShown() then
        HideUIPanel(GameMenuFrame)
    end
    if hub and not InCombatLockdown() then hub:Hide() end
end

function M:Open()
    if InCombatLockdown() then
        ns.Print("the hub opens after combat")
        return
    end
    if GameMenuFrame and not GameMenuFrame:IsShown() then
        ShowUIPanel(GameMenuFrame)
    else
        if not hub then Build() end
        hub:Show()
    end
end

local function RefreshHeader()
    local name = ns.PlayerName()
    local level = UnitLevel("player")
    local className = UnitClass("player")
    hub.name:SetText(name)
    hub.sub:SetText(("LEVEL %d %s   -   %s"):format(level, (className or ""):upper(), (GetZoneText() or ""):upper()))
    local money = GetMoney()
    hub.money:SetText(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString and C_CurrencyInfo.GetCoinTextureString(money)
        or GetMoneyString(money))
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function StyleTile(tile, label, icon)
    S.Plate(tile, false)
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetSize(44, 44)
    tile.icon:SetPoint("TOP", 0, -18)
    tile.icon:SetTexture(icon)
    tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tile.icon:SetDesaturated(true)
    tile.icon:SetVertexColor(0.85, 0.76, 0.52)
    local frame = CreateFrame("Frame", nil, tile)
    frame:SetPoint("TOPLEFT", tile.icon, -1, 1); frame:SetPoint("BOTTOMRIGHT", tile.icon, 1, -1)
    S.Border(frame, S.c.goldDim)
    tile.iconFrame = frame

    tile.label = S.Text(tile, "title", 12, S.c.ink)
    tile.label:SetPoint("BOTTOM", 0, 16)
    tile.label:SetText(label:upper())

    local glow = tile:CreateTexture(nil, "BACKGROUND", nil, -7)
    glow:SetAllPoints()
    glow:SetColorTexture(1, 1, 1, 1)
    if glow.SetGradient and CreateColor then
        glow:SetGradient("VERTICAL", CreateColor(0.85, 0.71, 0.35, 0.16), CreateColor(0.85, 0.71, 0.35, 0))
    else
        glow:SetVertexColor(0.85, 0.71, 0.35, 0.1)
    end
    glow:Hide()
    tile.glow = glow

    tile:HookScript("OnEnter", function(self)
        S.SetBorderColor(self, S.c.gold)
        S.SetBorderColor(self.iconFrame, S.c.gold)
        self.icon:SetDesaturated(false)
        self.icon:SetVertexColor(1, 1, 1)
        self.label:SetTextColor(unpack(S.c.gold))
        self.glow:Show()
    end)
    tile:HookScript("OnLeave", function(self)
        S.SetBorderColor(self, S.c.line)
        S.SetBorderColor(self.iconFrame, S.c.goldDim)
        self.icon:SetDesaturated(true)
        self.icon:SetVertexColor(0.85, 0.76, 0.52)
        self.label:SetTextColor(unpack(S.c.ink))
        self.glow:Hide()
    end)
end

-- Blizzard disables every micro button while the Escape menu is open, so IsEnabled()
-- can't tell us anything here. Only buttons with their own IsActive() rule (e.g.
-- Group Finder's level/faction check) can be genuinely locked.
local function IsLocked(micro)
    if not micro or type(micro.IsActive) ~= "function" then return false end
    local ok, active = pcall(micro.IsActive, micro)
    return ok and active == false
end

local function CreateTile(parent, def)
    local label, icon, microName, open = def[1], def[2], def[3], def[4]
    local micro = microName and _G[microName]
    if microName and (not micro or not micro:IsShown()) then
        return nil -- Forever's menu bar doesn't offer this feature
    end
    local tile = CreateFrame("Button", nil, parent)
    tile:RegisterForClicks("AnyUp")
    tile.micro = micro
    tile:SetScript("OnClick", function(self)
        if IsLocked(self.micro) then return end
        M:Close()
        local ok, err = pcall(open)
        if not ok then geterrorhandler()(err) end
    end)
    tile:SetSize(TILE_W, TILE_H)
    StyleTile(tile, label, icon)
    -- Blizzard's tooltip explains why a feature is locked ("Requires level 10", etc.)
    tile:HookScript("OnEnter", function(self)
        if IsLocked(self.micro) then
            local why = self.micro.disabledTooltip or self.micro.newbieText or self.micro.tooltipText
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(label, 1, 1, 1)
            if type(why) == "string" then GameTooltip:AddLine(why, 1, 0.3, 0.3, true) end
            GameTooltip:AddLine("Locked for now", 0.6, 0.58, 0.53)
            GameTooltip:Show()
        end
    end)
    tile:HookScript("OnLeave", function() GameTooltip:Hide() end)
    tileButtons[#tileButtons + 1] = tile
    return tile
end

local function RefreshTiles()
    for _, t in ipairs(tileButtons) do
        local locked = IsLocked(t.micro)
        t:SetAlpha(locked and 0.4 or 1)
    end
end

local function SystemButton(parent, label, fn, w)
    local b = S.Button(parent, w or 120, 30, label)
    b:SetScript("OnClick", fn)
    return b
end

function Build()
    hub = CreateFrame("Frame", "AurellianUIHub", UIParent)
    hub:SetAllPoints(UIParent)
    hub:SetFrameStrata("FULLSCREEN_DIALOG")
    hub:EnableMouse(true)
    hub:Hide()

    local dim = hub:CreateTexture(nil, "BACKGROUND", nil, -8)
    dim:SetAllPoints()
    dim:SetColorTexture(1, 1, 1, 1)
    if dim.SetGradient and CreateColor then
        dim:SetGradient("VERTICAL", CreateColor(0.01, 0.012, 0.016, 0.92), CreateColor(0.02, 0.022, 0.03, 0.72))
    else
        dim:SetVertexColor(0, 0, 0, 0.8)
    end

    local gridW = COLS * TILE_W + (COLS - 1) * TILE_GAP
    local panel = CreateFrame("Frame", nil, hub)
    panel:SetSize(gridW, 1)
    panel:SetPoint("CENTER", 0, 30)

    hub.name = S.Text(hub, "title", 34, S.c.ink)
    hub.name:SetPoint("BOTTOM", panel, "TOP", 0, 74)
    hub.sub = S.Text(hub, "label", 13, S.c.inkDim)
    hub.sub:SetPoint("TOP", hub.name, "BOTTOM", 0, -6)
    local rule = S.Rule(hub, gridW)
    rule:SetPoint("BOTTOM", panel, "TOP", 0, 24)
    hub.money = S.Text(hub, "title", 13, S.c.gold)
    hub.money:SetPoint("BOTTOMRIGHT", rule, "TOPRIGHT", 0, 8)

    -- tile grid
    local i = 0
    for _, def in ipairs(TILES) do
        local tile = CreateTile(hub, def)
        if tile then
            local col, row = i % COLS, math.floor(i / COLS)
            tile:SetPoint("TOPLEFT", panel, "TOPLEFT", col * (TILE_W + TILE_GAP), -row * (TILE_H + TILE_GAP))
            i = i + 1
        end
    end
    local rows = math.ceil(i / COLS)
    panel:SetHeight(rows * TILE_H + (rows - 1) * TILE_GAP)

    -- system bar
    local bar = CreateFrame("Frame", nil, hub)
    bar:SetSize(gridW, 30)
    bar:SetPoint("TOP", panel, "BOTTOM", 0, -30)
    local left = {
        SystemButton(bar, "Settings", function()
            M:Close()
            if SettingsPanel then
                if SettingsPanel.Open then SettingsPanel:Open() else ShowUIPanel(SettingsPanel) end
            end
        end),
        SystemButton(bar, "Edit Mode", function()
            M:Close()
            if EditModeManagerFrame then ShowUIPanel(EditModeManagerFrame) end
        end),
        SystemButton(bar, "AddOns", function()
            M:Close()
            if AddonList then ShowUIPanel(AddonList) end
        end),
        SystemButton(bar, "Macros", function()
            M:Close()
            if ShowMacroFrame then ShowMacroFrame() end
        end),
        SystemButton(bar, "Aurellian", function()
            M:Close()
            if ns.Options then ns.Options:Toggle() end
        end),
        SystemButton(bar, "Classic Menu", function()
            -- show Blizzard's own menu for anything the hub doesn't cover
            bypass = true
            hub:Hide()
            if GameMenuFrame then GameMenuFrame:SetAlpha(1) end
        end),
    }
    for idx, b in ipairs(left) do
        b:SetWidth((gridW - 5 * 8) / 6)
        b:SetPoint("LEFT", bar, "LEFT", (idx - 1) * (b:GetWidth() + 8), 0)
    end

    local bottom = CreateFrame("Frame", nil, hub)
    bottom:SetSize(gridW, 34)
    bottom:SetPoint("TOP", bar, "BOTTOM", 0, -18)
    local resume = S.Button(bottom, 220, 34, "Resume")
    resume:SetPoint("CENTER")
    resume:SetScript("OnClick", function() M:Close() end)
    local logout = SystemButton(bottom, "Log Out", function() M:Close(); Logout() end, 130)
    logout:SetPoint("LEFT")
    local quit = SystemButton(bottom, "Exit Game", function() M:Close(); Quit() end, 130)
    quit:SetPoint("RIGHT")

    local hint = S.Text(hub, "label", 11, S.c.inkDim)
    hint:SetPoint("TOP", bottom, "BOTTOM", 0, -14)
    hint:SetText("ESC TO RESUME")

    hub:SetScript("OnShow", function() RefreshHeader(); RefreshTiles() end)
end

---------------------------------------------------------------------------
-- Escape menu takeover
---------------------------------------------------------------------------
local function HookGameMenu()
    if not GameMenuFrame then return end
    GameMenuFrame:HookScript("OnShow", function(self)
        if bypass or InCombatLockdown() or not db.enabled then
            self:SetAlpha(1)
            return
        end
        if not hub then Build() end
        self:SetAlpha(0)
        hub:Show()
    end)
    GameMenuFrame:HookScript("OnHide", function(self)
        self:SetAlpha(1)
        bypass = false
        if hub and not InCombatLockdown() then hub:Hide() end
    end)
    -- if a fight starts while the hub is open, fall back to the stock menu
    ns.On("PLAYER_REGEN_DISABLED", function()
        if hub and hub:IsShown() then
            hub:Hide()
            GameMenuFrame:SetAlpha(1)
        end
    end)
end

---------------------------------------------------------------------------
-- Retire micro-menu and bag bar (still clickable through the hub)
---------------------------------------------------------------------------
local function Ghost(frame)
    if not frame then return end
    frame:SetAlpha(0)
    if not frame:IsProtected() and frame.EnableMouse then frame:EnableMouse(false) end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.EnableMouse and not child:IsProtected() then child:EnableMouse(false) end
    end
end

local function RetireBars()
    if not db.hideMicroAndBags then return end
    ns.OutOfCombat(function()
        for _, name in ipairs({ "MicroMenuContainer", "MicroMenu", "BagsBar", "MicroButtonAndBagsBar",
            "BT4BarMicroMenu", "BT4BarBagBar" }) do
            Ghost(_G[name])
        end
    end)
end

---------------------------------------------------------------------------
function M:Init(cfg)
    db = cfg
    if not db.enabled then return end
    HookGameMenu()
    RetireBars()
    -- Bartender builds its bars late; retire again once the world is up
    ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, RetireBars) end)
    ns.On("PLAYER_MONEY", function() if hub and hub:IsShown() then RefreshHeader() end end)
    _G.AurellianUI_OpenHub = function() M:Open() end
end
