-- Inventory (experimental): extends Baganator through its public API.
--   * Aurellian restyle via Baganator's skin listener (rarity-glow tiles, Aeternum frame)
--   * Gear score badge on equipment (New World style) from class stat weights
--   * Upgrade plugin: green arrow when an item outscores what you wear in that slot
--   * Header strip: free slots and junk value
--   * Side-by-side compare tooltips
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("inventory")

local db
local B -- Baganator API root

---------------------------------------------------------------------------
-- Gear score
---------------------------------------------------------------------------
-- Stat weights per class. Values are rough "how much is one point worth"; the score is
-- the weighted sum, so it only means something when comparing items for one character.
local PHYS = {
    ITEM_MOD_STRENGTH_SHORT = 2.2, ITEM_MOD_AGILITY_SHORT = 1.4, ITEM_MOD_STAMINA_SHORT = 1.0,
    ITEM_MOD_ATTACK_POWER_SHORT = 1.0, ITEM_MOD_CRIT_RATING_SHORT = 1.4, ITEM_MOD_HIT_RATING_SHORT = 1.6,
    ITEM_MOD_HASTE_RATING_SHORT = 1.2, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 0.8,
    ITEM_MOD_PARRY_RATING_SHORT = 0.7, ITEM_MOD_DODGE_RATING_SHORT = 0.7, ITEM_MOD_BLOCK_RATING_SHORT = 0.4,
    ITEM_MOD_BLOCK_VALUE_SHORT = 0.3, RESISTANCE0_NAME = 0.04, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3.2,
}
local AGI = {
    ITEM_MOD_AGILITY_SHORT = 2.2, ITEM_MOD_STRENGTH_SHORT = 0.8, ITEM_MOD_STAMINA_SHORT = 0.9,
    ITEM_MOD_ATTACK_POWER_SHORT = 1.0, ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 0.9, ITEM_MOD_CRIT_RATING_SHORT = 1.4,
    ITEM_MOD_HIT_RATING_SHORT = 1.6, ITEM_MOD_HASTE_RATING_SHORT = 1.2, RESISTANCE0_NAME = 0.03,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3.0,
}
local CASTER = {
    ITEM_MOD_INTELLECT_SHORT = 2.0, ITEM_MOD_SPIRIT_SHORT = 1.0, ITEM_MOD_STAMINA_SHORT = 0.8,
    ITEM_MOD_SPELL_POWER_SHORT = 1.4, ITEM_MOD_CRIT_RATING_SHORT = 1.0, ITEM_MOD_HIT_RATING_SHORT = 1.2,
    ITEM_MOD_HASTE_RATING_SHORT = 1.0, ITEM_MOD_MANA_REGENERATION_SHORT = 1.5, RESISTANCE0_NAME = 0.02,
}
local HYBRID = {
    ITEM_MOD_STRENGTH_SHORT = 1.2, ITEM_MOD_AGILITY_SHORT = 1.2, ITEM_MOD_INTELLECT_SHORT = 1.2,
    ITEM_MOD_STAMINA_SHORT = 1.0, ITEM_MOD_SPIRIT_SHORT = 0.6, ITEM_MOD_ATTACK_POWER_SHORT = 0.8,
    ITEM_MOD_SPELL_POWER_SHORT = 1.0, ITEM_MOD_CRIT_RATING_SHORT = 1.0, RESISTANCE0_NAME = 0.03,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 2.0,
}
local CLASS_WEIGHTS = {
    WARRIOR = PHYS, PALADIN = PHYS, DEATHKNIGHT = PHYS,
    ROGUE = AGI, HUNTER = AGI,
    MAGE = CASTER, PRIEST = CASTER, WARLOCK = CASTER,
    DRUID = HYBRID, SHAMAN = HYBRID, MONK = HYBRID, DEMONHUNTER = AGI, EVOKER = CASTER,
}

local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18, 16 },
    INVTYPE_RANGEDRIGHT = { 18, 16 }, INVTYPE_THROWN = { 18, 16 }, INVTYPE_RELIC = { 18 },
}

local weights
local scoreCache, usableCache, equippedCache = {}, {}, {}

local GetStats = (C_Item and C_Item.GetItemStats) or GetItemStats

local function EquipLoc(link)
    local _, _, _, loc = C_Item.GetItemInfoInstant(link)
    return loc
end

local function IsGear(link)
    local loc = link and EquipLoc(link)
    return loc and SLOTS[loc] ~= nil
end

function M.Score(link)
    if not link or not weights then return nil end
    local cached = scoreCache[link]
    if cached ~= nil then return cached or nil end
    local stats = GetStats and GetStats(link)
    if not stats then return nil end -- item data not loaded yet; try again later
    local score = 0
    for stat, value in pairs(stats) do
        local w = weights[stat]
        if w then score = score + w * value end
    end
    -- every slot is worth something even with no stats, scaled by item level
    local ilvl = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link) or 0
    score = score + (ilvl or 0) * 0.5
    score = math.floor(score + 0.5)
    scoreCache[link] = score
    return score
end

-- Red tooltip lines mean the character can't use it (wrong armor/weapon type, level, ...)
local function CanUse(link)
    local cached = usableCache[link]
    if cached ~= nil then return cached end
    local ok = true
    local info = C_TooltipInfo and C_TooltipInfo.GetHyperlink(link)
    if info and info.lines then
        for _, line in ipairs(info.lines) do
            for _, side in ipairs({ line.leftColor, line.rightColor }) do
                if side and side.r and side.r > 0.95 and side.g < 0.2 and side.b < 0.2 then
                    ok = false
                end
            end
        end
    else
        return true -- unknown yet; don't cache
    end
    usableCache[link] = ok
    return ok
end

local function EquippedScore(slot)
    local cached = equippedCache[slot]
    if cached ~= nil then return cached end
    local link = GetInventoryItemLink("player", slot)
    local score = link and M.Score(link) or 0
    equippedCache[slot] = score
    return score
end

--- Returns the improvement over the weakest matching equipped slot, or nil.
function M.Upgrade(link)
    if not IsGear(link) then return nil end
    local mine = M.Score(link)
    if not mine then return nil end
    local slots = SLOTS[EquipLoc(link)]
    local worst
    for _, slot in ipairs(slots) do
        local s = EquippedScore(slot)
        if not worst or s < worst then worst = s end
    end
    return mine - (worst or 0)
end

local function ResetEquipped()
    wipe(equippedCache)
end

---------------------------------------------------------------------------
-- Baganator restyle (skin listener)
---------------------------------------------------------------------------
local FRAME_TEXTURES = {
    "BotLeftCorner", "BotRightCorner", "BottomBorder", "LeftBorder", "RightBorder",
    "TopRightCorner", "TopLeftCorner", "TopBorder", "TitleBg", "Bg", "TopTileStreaks",
}

local function Strip(frame)
    for _, key in ipairs(FRAME_TEXTURES) do
        if frame[key] and frame[key].SetAlpha then frame[key]:SetAlpha(0) end
    end
    if frame.NineSlice then
        for _, r in ipairs({ frame.NineSlice:GetRegions() }) do r:SetAlpha(0) end
    end
    if frame.Inset and frame.Inset.NineSlice then
        for _, r in ipairs({ frame.Inset.NineSlice:GetRegions() }) do r:SetAlpha(0) end
        if frame.Inset.Bg then frame.Inset.Bg:SetAlpha(0) end
    end
end

local function QualityColor(q)
    if q == nil then return nil end
    return S.Rarity(q)
end

local function PaintItem(btn, quality)
    local c = QualityColor(quality)
    if btn.IconBorder then btn.IconBorder:SetAlpha(0) end
    if c and quality and quality >= 2 then
        S.SetBorderColor(btn.__auiEdge, { c[1], c[2], c[3], 0.95 })
        btn.__auiGlow:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0.55), CreateColor(c[1], c[2], c[3], 0))
        btn.__auiGlow:Show()
    elseif c then
        S.SetBorderColor(btn.__auiEdge, { c[1], c[2], c[3], 0.45 })
        btn.__auiGlow:Hide()
    else
        S.SetBorderColor(btn.__auiEdge, { S.c.line[1], S.c.line[2], S.c.line[3], 0.25 })
        btn.__auiGlow:Hide()
    end
end

local function SkinItemButton(btn)
    if btn.__auiInv then return end
    btn.__auiInv = true
    local icon = btn.icon or btn.Icon
    if icon then
        local mask = icon.GetMaskTexture and icon:GetMaskTexture(1)
        if mask then icon:RemoveMaskTexture(mask) end
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if btn.ClearNormalTexture then btn:ClearNormalTexture() end
    if btn.SlotBackground then
        btn.SlotBackground:SetColorTexture(S.c.plateDeep[1], S.c.plateDeep[2], S.c.plateDeep[3], 0.9)
        btn.SlotBackground:SetAllPoints()
    end
    -- rarity glow rising from the bottom of the tile, over the icon
    local glow = btn:CreateTexture(nil, "ARTWORK", nil, 7)
    glow:SetPoint("BOTTOMLEFT"); glow:SetPoint("BOTTOMRIGHT")
    glow:SetPoint("TOP", btn, "CENTER", 0, 4)
    glow:SetColorTexture(1, 1, 1, 1)
    glow:SetBlendMode("ADD")
    glow:Hide()
    btn.__auiGlow = glow
    local edge = CreateFrame("Frame", nil, btn)
    edge:SetAllPoints()
    edge:SetFrameLevel(btn:GetFrameLevel() + 2)
    S.Border(edge, S.c.line)
    btn.__auiEdge = edge
    if btn.Count then S.Font(btn.Count, "title", 12, "OUTLINE") end
    if btn.SetItemButtonQuality then
        hooksecurefunc(btn, "SetItemButtonQuality", function(self, quality) PaintItem(self, quality) end)
    end
    PaintItem(btn, nil)
end

local function SkinButton(btn)
    if btn.__auiInv then return end
    btn.__auiInv = true
    for _, k in ipairs({ "Left", "Right", "Middle" }) do
        if btn[k] then btn[k]:SetAlpha(0) end
    end
    if btn.ClearHighlightTexture then btn:ClearHighlightTexture() end
    local holder = CreateFrame("Frame", nil, btn)
    holder:SetAllPoints()
    holder:SetFrameLevel(math.max(btn:GetFrameLevel() - 1, 0))
    S.Plate(holder, false)
    btn:HookScript("OnEnter", function() S.SetBorderColor(holder, S.c.gold) end)
    btn:HookScript("OnLeave", function() S.SetBorderColor(holder, S.c.line) end)
    local fs = btn.GetFontString and btn:GetFontString()
    if fs then S.Font(fs, "title", 11) end
end

local function SkinFrame(frame)
    if frame.__auiInv then return end
    frame.__auiInv = true
    Strip(frame)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetAllPoints()
    holder:SetFrameLevel(math.max(frame:GetFrameLevel() - 1, 0))
    S.Plate(holder, true)
    -- gold rule under the title bar
    local rule = S.Rule(holder, 260)
    rule:SetPoint("TOP", 0, -24)
    local title = (frame.TitleContainer and frame.TitleContainer.TitleText) or (frame.GetTitleText and frame:GetTitleText())
    if title then
        S.Font(title, "title", 13)
        title:SetTextColor(unpack(S.c.gold))
    end
end

local function SkinSearch(box)
    if box.__auiInv then return end
    box.__auiInv = true
    for _, k in ipairs({ "Left", "Right", "Middle", "Mid" }) do
        if box[k] then box[k]:SetAlpha(0) end
    end
    local holder = CreateFrame("Frame", nil, box)
    holder:SetPoint("TOPLEFT", -4, 0); holder:SetPoint("BOTTOMRIGHT", 0, 0)
    holder:SetFrameLevel(math.max(box:GetFrameLevel() - 1, 0))
    S.Plate(holder, true, S.c.goldDim)
    S.Font(box, "body", 14)
end

local SKINNERS = {
    ItemButton = SkinItemButton,
    Button = SkinButton,
    IconButton = SkinButton,
    ButtonFrame = SkinFrame,
    SearchBox = SkinSearch,
}

local function OnSkin(details)
    if not db.restyle then return end
    if B.Skins.GetCurrentSkin and B.Skins.GetCurrentSkin() ~= "blizzard" then return end
    local fn = SKINNERS[details.regionType]
    if fn then fn(details.region) end
end

---------------------------------------------------------------------------
-- Header strip: free slots and junk value
---------------------------------------------------------------------------
local strip
local function UpdateStrip()
    if not strip then return end
    local free, total, junk = 0, 0, 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        total = total + n
        free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and info.itemID and not info.hasNoValue then
                local price = select(11, C_Item.GetItemInfo(info.itemID))
                if price then junk = junk + price * (info.stackCount or 1) end
            end
        end
    end
    local used = total - free
    local color = free <= 4 and "|cffe05a4a" or "|c" .. S.Hex(S.c.ink)
    local text = ("%s%d|r|c%s / %d|r"):format(color, used, S.Hex(S.c.inkDim), total)
    if junk > 0 then
        local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString and C_CurrencyInfo.GetCoinTextureString(junk)
            or GetMoneyString(junk)
        text = text .. ("    |c%sJUNK|r %s"):format(S.Hex(S.c.inkDim), coins)
    end
    strip.text:SetText(text)
    local w = math.ceil(strip.text:GetStringWidth()) + 8
    if math.abs(w - strip:GetWidth()) > 1 then
        strip:SetWidth(w)
        if B.RequestLayoutUpdate then B.RequestLayoutUpdate() end
    end
end

local function CreateStrip()
    if not B.RegisterRegion then return end
    strip = CreateFrame("Frame", nil, UIParent)
    strip:SetSize(120, 20)
    strip.text = S.Text(strip, "title", 12, S.c.ink)
    strip.text:SetPoint("LEFT", 4, 0)
    pcall(B.RegisterRegion, "Aurellian: slots & junk", "aurellian_strip", "backpack", "bottom_left", strip)
    ns.On("BAG_UPDATE_DELAYED", UpdateStrip)
    UpdateStrip()
end

---------------------------------------------------------------------------
-- Gear score badge + upgrade plugin
---------------------------------------------------------------------------
local function RegisterWidgets()
    if db.gearScore and B.RegisterCornerWidget then
        pcall(B.RegisterCornerWidget, "Aurellian Gear Score", "aurellian_score",
            function(text, details)
                if not details.itemLink or not IsGear(details.itemLink) then return false end
                local score = M.Score(details.itemLink)
                if not score or score <= 0 then return false end
                text:SetText(score)
                local up = M.Upgrade(details.itemLink)
                if up and up > 0 and CanUse(details.itemLink) then
                    text:SetTextColor(0.45, 0.95, 0.45)
                else
                    text:SetTextColor(S.c.ink[1], S.c.ink[2], S.c.ink[3])
                end
                return true
            end,
            function(itemButton)
                local fs = itemButton:CreateFontString(nil, "OVERLAY")
                S.Font(fs, "title", 11, "OUTLINE")
                fs.sizeFont = true
                return fs
            end,
            { corner = "top_left", priority = 1 })
    end
    if db.upgrades and B.RegisterUpgradePlugin then
        pcall(B.RegisterUpgradePlugin, "Aurellian (gear score)", "aurellian", function(link)
            if not IsGear(link) then return nil end
            local up = M.Upgrade(link)
            if up == nil then return nil end
            return up > 0 and CanUse(link)
        end)
    end
end

-- One-time New World sizing: bigger tiles, fewer columns, our badge instead of item level.
local function ApplySizing()
    if not db.restyle or db.sized or type(BAGANATOR_CONFIG) ~= "table" then return end
    local prof = BAGANATOR_CONFIG.Profiles and BAGANATOR_CONFIG.Profiles[BAGANATOR_CURRENT_PROFILE or "DEFAULT"]
    if not prof then return end
    prof.bag_icon_size = db.iconSize or 44
    prof.bag_view_width = db.columns or 10
    local tl = prof.icon_top_left_corner_array
    if type(tl) == "table" and db.gearScore then
        for i = #tl, 1, -1 do
            if tl[i] == "item_level" then table.remove(tl, i) end
        end
    end
    db.sized = true
    if B.RequestLayoutUpdate then B.RequestLayoutUpdate() end
end

---------------------------------------------------------------------------
function M:Init(cfg)
    db = cfg
    if not db.enabled then return end
    B = Baganator and Baganator.API
    if not B then return end

    local _, class = UnitClass("player")
    weights = CLASS_WEIGHTS[class] or HYBRID

    if db.autoCompare and C_CVar then pcall(C_CVar.SetCVar, "alwaysCompareItems", "1") end

    if B.Skins and B.Skins.RegisterListener then
        B.Skins.RegisterListener(OnSkin)
        for _, details in ipairs(B.Skins.GetAllFrames() or {}) do OnSkin(details) end
    end
    -- 2026-12-11: the restyle was rejected; put Baganator back the way it was, once.
    if not db.revertedLook then
        db.restyle, db.gearScore, db.sized = false, false, false
        local prof = type(BAGANATOR_CONFIG) == "table" and BAGANATOR_CONFIG.Profiles
            and BAGANATOR_CONFIG.Profiles[BAGANATOR_CURRENT_PROFILE or "DEFAULT"]
        if prof then
            prof.bag_icon_size = 37
            prof.bag_view_width = 12
            for _, key in ipairs({ "icon_top_left_corner_array", "icon_top_right_corner_array",
                "icon_bottom_left_corner_array", "icon_bottom_right_corner_array" }) do
                local arr = prof[key]
                if type(arr) == "table" then
                    for i = #arr, 1, -1 do
                        if arr[i] == "aurellian_score" then table.remove(arr, i) end
                    end
                end
            end
            local tl = prof.icon_top_left_corner_array
            if type(tl) == "table" and not tContains(tl, "item_level") then
                table.insert(tl, 1, "item_level")
            end
            if B.RequestLayoutUpdate then B.RequestLayoutUpdate() end
        end
        db.revertedLook = true
    end
    if db.restyle then CreateStrip() end
    ApplySizing()

    local function Refresh()
        ResetEquipped()
        if B.RequestItemButtonsRefresh then B.RequestItemButtonsRefresh() end
    end
    ns.On("PLAYER_EQUIPMENT_CHANGED", Refresh)
    ns.On("PLAYER_LEVEL_UP", function() wipe(usableCache); Refresh() end)
    ns.On("GET_ITEM_INFO_RECEIVED", function() ResetEquipped() end)
end

-- Plugins must exist before Baganator finishes loading so they auto-activate;
-- register at file load (Baganator is an optional dependency, so it loads first).
if Baganator and Baganator.API then
    B = Baganator.API
    db = (AurellianUIDB and AurellianUIDB.inventory) or ns.defaults.inventory
    local _, class = UnitClass("player")
    weights = CLASS_WEIGHTS[class] or HYBRID
    RegisterWidgets()
end
