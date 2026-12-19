-- Loot feed: New World-style stacked notifications for items, gold, XP, reputation, currency.
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("lootfeed")

local ROW_W, ROW_H, GAP = 280, 38, 4
local ICON_MONEY = "Interface\\Icons\\INV_Misc_Coin_01"
local ICON_XP = "Interface\\Icons\\Spell_Holy_HolyBolt"
local ICON_REP = "Interface\\Icons\\INV_Scroll_03"

local container, mover
local pool, active, order = {}, {}, {}
local db

---------------------------------------------------------------------------
-- Message patterns (built from the client's own localized strings)
---------------------------------------------------------------------------
local function Patterns(names)
    local out = {}
    for _, n in ipairs(names) do
        local fmt = _G[n]
        if type(fmt) == "string" then
            out[#out + 1] = ns.FormatToPattern(fmt)
        end
    end
    return out
end

local LOOT_SELF = Patterns({
    "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
    "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", "LOOT_ITEM_REFUND_MULTIPLE",
    "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF",
    "LOOT_ITEM_BONUS_ROLL_SELF", "LOOT_ITEM_REFUND",
})
local CURRENCY_SELF = Patterns({ "CURRENCY_GAINED_MULTIPLE_BONUS", "CURRENCY_GAINED_MULTIPLE", "CURRENCY_GAINED" })
local REP_UP = Patterns({ "FACTION_STANDING_INCREASED", "FACTION_STANDING_INCREASED_GENERIC" })
local REP_DOWN = Patterns({ "FACTION_STANDING_DECREASED", "FACTION_STANDING_DECREASED_GENERIC" })

local function MatchAny(msg, list)
    for _, p in ipairs(list) do
        local a, b = msg:match(p)
        if a then return a, b end
    end
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function Layout()
    for i, row in ipairs(order) do
        row:ClearAllPoints()
        row:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -(i - 1) * (ROW_H + GAP))
    end
end

local function Release(row)
    row:Hide()
    row.anim:Stop()
    row.fadeOut:Stop()
    active[row.key] = nil
    for i, r in ipairs(order) do
        if r == row then table.remove(order, i) break end
    end
    pool[#pool + 1] = row
    Layout()
end

local function CreateRow()
    local row = CreateFrame("Frame", nil, container)
    row:SetSize(ROW_W, ROW_H)
    S.Plate(row, false)

    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("TOPLEFT"); row.bar:SetPoint("BOTTOMLEFT")
    row.bar:SetWidth(2)
    row.bar:SetColorTexture(1, 1, 1, 1)

    local iconHolder = CreateFrame("Frame", nil, row)
    iconHolder:SetSize(28, 28)
    iconHolder:SetPoint("LEFT", 8, 0)
    S.Border(iconHolder, S.c.line)
    row.iconHolder = iconHolder
    row.icon = iconHolder:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", 1, -1); row.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.count = S.Text(row, "title", 13, S.c.ink)
    row.count:SetPoint("RIGHT", -10, 0)
    row.count:SetJustifyH("RIGHT")

    row.name = S.Text(row, "body", 14, S.c.ink)
    row.name:SetPoint("LEFT", iconHolder, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")

    -- slide in from the right
    row.anim = row:CreateAnimationGroup()
    local jump = row.anim:CreateAnimation("Translation")
    jump:SetOffset(40, 0); jump:SetDuration(0); jump:SetOrder(1)
    local move = row.anim:CreateAnimation("Translation")
    move:SetOffset(-40, 0); move:SetDuration(0.22); move:SetSmoothing("OUT"); move:SetOrder(2)
    local fade = row.anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(0); fade:SetToAlpha(1); fade:SetDuration(0.22); fade:SetOrder(2)
    row.anim:SetScript("OnPlay", function() row:SetAlpha(1) end)

    row.fadeOut = row:CreateAnimationGroup()
    local out = row.fadeOut:CreateAnimation("Alpha")
    out:SetFromAlpha(1); out:SetToAlpha(0); out:SetDuration(0.45)
    row.fadeOut:SetScript("OnFinished", function() Release(row) end)

    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        self.hovered = true
        if self.link then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink(self.link)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hovered = false
        GameTooltip:Hide()
    end)
    return row
end

local function FormatCount(kind, amount)
    if kind == "money" then
        return C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString and C_CurrencyInfo.GetCoinTextureString(amount)
            or GetMoneyString(amount)
    elseif kind == "xp" then
        return ("+%s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(amount) or amount)
    elseif kind == "rep" then
        return (amount >= 0 and "+%d" or "%d"):format(amount)
    end
    return amount > 1 and ("x%d"):format(amount) or ""
end

--- Adds or merges an entry. data = { key, kind, name, icon, quality, amount, link }
function M:Push(data)
    if not container then return end
    local row = active[data.key]
    if row then
        row.amount = row.amount + (data.amount or 1)
        row.fadeOut:Stop()
        row:SetAlpha(1)
    else
        row = table.remove(pool) or CreateRow()
        row.key, row.kind, row.amount, row.link = data.key, data.kind, data.amount or 1, data.link
        local rc = S.Rarity(data.quality)
        if data.kind == "money" then rc = S.c.gold elseif data.kind == "xp" then rc = { 0.62, 0.45, 0.95 }
        elseif data.kind == "rep" then rc = { 0.35, 0.75, 0.55 } end
        row.bar:SetVertexColor(rc[1], rc[2], rc[3], 1)
        S.SetBorderColor(row.iconHolder, { rc[1], rc[2], rc[3], 0.8 })
        row.name:SetText(data.name or "")
        row.name:SetTextColor(rc[1], rc[2], rc[3], 1)
        row.icon:SetTexture(data.icon or 134400)
        active[data.key] = row
        table.insert(order, 1, row)
        -- drop the oldest when over the limit
        while #order > (db.maxRows or 7) do
            Release(order[#order])
        end
        Layout()
        row:Show()
        row.anim:Play()
    end
    row.count:SetText(FormatCount(row.kind, row.amount))
    row.expire = GetTime() + (db.duration or 5)
end

local function OnUpdate()
    local now = GetTime()
    for i = #order, 1, -1 do
        local row = order[i]
        if row.expire and now > row.expire and not row.hovered and not row.fadeOut:IsPlaying() then
            row.fadeOut:Play()
        end
    end
end

---------------------------------------------------------------------------
-- Sources
---------------------------------------------------------------------------
local function PushItemObject(item, amount, link)
    if not item or item:IsItemEmpty() then return end
    item:ContinueOnItemLoad(function()
        local quality = item:GetItemQuality() or 1
        if quality < (db.minQuality or 0) then return end
        M:Push({
            key = "item:" .. (item:GetItemID() or link or "?"),
            kind = "item",
            name = item:GetItemName(),
            icon = item:GetItemIcon(),
            quality = quality,
            amount = amount,
            link = link or item:GetItemLink(),
        })
    end)
end

local function PushItem(link, amount)
    if not Item then return end
    PushItemObject(Item:CreateFromItemLink(link), amount, link)
end

local function OnLoot(_, msg)
    if ns.IsSecret(msg) then return end
    local link, count = MatchAny(msg, LOOT_SELF)
    if not link then return end
    PushItem(link, tonumber(count) or 1)
end

local function OnCurrency(_, msg)
    if not db.showCurrency or ns.IsSecret(msg) then return end
    local link, count = MatchAny(msg, CURRENCY_SELF)
    if not link then return end
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfoFromLink and C_CurrencyInfo.GetCurrencyInfoFromLink(link)
    if not info then return end
    M:Push({
        key = "cur:" .. (info.name or link), kind = "item", name = info.name, icon = info.iconFileID,
        quality = info.quality or 1, amount = tonumber(count) or 1, link = link,
    })
end

local lastMoney
local function OnMoney()
    local now = GetMoney()
    if lastMoney and db.showMoney and now > lastMoney then
        M:Push({ key = "money", kind = "money", name = "Gold", icon = ICON_MONEY, amount = now - lastMoney })
    end
    lastMoney = now
end

local lastXP, lastMax
local function OnXP()
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if lastXP and db.showXP then
        local delta = cur >= lastXP and (cur - lastXP) or ((lastMax or max) - lastXP + cur)
        if delta > 0 then
            M:Push({ key = "xp", kind = "xp", name = "Experience", icon = ICON_XP, amount = delta })
        end
    end
    lastXP, lastMax = cur, max
end

local function OnRep(_, msg)
    if not db.showRep or ns.IsSecret(msg) then return end
    local faction, amount = MatchAny(msg, REP_UP)
    local sign = 1
    if not faction then
        faction, amount = MatchAny(msg, REP_DOWN)
        sign = -1
    end
    if not faction then return end
    M:Push({ key = "rep:" .. faction, kind = "rep", name = faction, icon = ICON_REP, amount = sign * (tonumber(amount) or 0) })
end

---------------------------------------------------------------------------
-- Hide our own loot lines from chat
---------------------------------------------------------------------------
local function InstallChatFilters()
    local add = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
    if not add then return end
    local function hide(test)
        return function(_, _, msg, ...)
            if not db.enabled or not db.hideFromChat or ns.IsSecret(msg) then return false, msg, ... end
            if test(msg) then return true end
            return false, msg, ...
        end
    end
    add("CHAT_MSG_LOOT", hide(function(msg) return MatchAny(msg, LOOT_SELF) ~= nil end))
    add("CHAT_MSG_CURRENCY", hide(function(msg) return db.showCurrency and MatchAny(msg, CURRENCY_SELF) ~= nil end))
    add("CHAT_MSG_MONEY", hide(function() return db.showMoney end))
    add("CHAT_MSG_COMBAT_XP_GAIN", hide(function() return db.showXP end))
    add("CHAT_MSG_COMBAT_FACTION_CHANGE", hide(function(msg)
        return db.showRep and (MatchAny(msg, REP_UP) ~= nil or MatchAny(msg, REP_DOWN) ~= nil)
    end))
end

---------------------------------------------------------------------------
-- Mover + test
---------------------------------------------------------------------------
function M:ToggleMover()
    if not container then return end
    if not mover then
        mover = CreateFrame("Frame", nil, container)
        mover:SetAllPoints()
        S.Plate(mover, true, S.c.gold)
        local t = S.Text(mover, "title", 12, S.c.gold)
        t:SetPoint("CENTER")
        t:SetText("LOOT FEED  -  DRAG ME  -  /AUI LOCK")
        mover:EnableMouse(true)
        mover:RegisterForDrag("LeftButton")
        mover:SetScript("OnDragStart", function() container:StartMoving() end)
        mover:SetScript("OnDragStop", function()
            container:StopMovingOrSizing()
            local point, _, rel, x, y = container:GetPoint(1)
            db.point = { point, rel, x, y }
        end)
        mover:Hide()
    end
    mover:SetShown(not mover:IsShown())
    ns.Print(mover:IsShown() and "loot feed unlocked: drag it, then /aui lock" or "loot feed locked")
end

function M:Test()
    if not container then return end
    if Item then
        PushItemObject(Item:CreateFromItemID(2589), 4)   -- Linen Cloth
        PushItemObject(Item:CreateFromItemID(6948), 1)   -- Hearthstone
        PushItemObject(Item:CreateFromItemID(19019), 1)  -- Thunderfury
    end
    M:Push({ key = "money", kind = "money", name = "Gold", icon = ICON_MONEY, amount = 12345 })
    M:Push({ key = "xp", kind = "xp", name = "Experience", icon = ICON_XP, amount = 340 })
    M:Push({ key = "rep:Stormwind", kind = "rep", name = "Stormwind", icon = ICON_REP, amount = 25 })
end

---------------------------------------------------------------------------
function M:Init(cfg)
    db = cfg
    if not db.enabled then return end
    container = CreateFrame("Frame", "AurellianUILootFeed", UIParent)
    container:SetSize(ROW_W, (ROW_H + GAP) * (db.maxRows or 7))
    local p = db.point
    container:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    container:SetMovable(true)
    container:SetClampedToScreen(true)
    container:SetFrameStrata("MEDIUM")
    container:SetScript("OnUpdate", OnUpdate)

    lastMoney = GetMoney()
    lastXP, lastMax = UnitXP("player"), UnitXPMax("player")

    ns.On("CHAT_MSG_LOOT", OnLoot)
    ns.On("CHAT_MSG_CURRENCY", OnCurrency)
    ns.On("PLAYER_MONEY", OnMoney)
    ns.On("PLAYER_XP_UPDATE", OnXP)
    ns.On("CHAT_MSG_COMBAT_FACTION_CHANGE", OnRep)
    InstallChatFilters()
end
