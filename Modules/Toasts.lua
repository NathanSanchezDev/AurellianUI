-- Toasts: whisper cards with reply, party roll cards, level-up banner.
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("toasts")

local db

---------------------------------------------------------------------------
-- Whisper cards
---------------------------------------------------------------------------
local CARD_W, CARD_H = 330, 66
local cards, cardPool = {}, {}
local cardAnchor

local function Reply(name, isBN)
    if isBN and ChatFrame_SendBNetTell then
        ChatFrame_SendBNetTell(name)
        return
    end
    local tell = ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
    if tell then
        tell(name)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. name .. " ")
    end
end

local function LayoutCards()
    for i, c in ipairs(cards) do
        c:ClearAllPoints()
        c:SetPoint("BOTTOMLEFT", cardAnchor, "BOTTOMLEFT", 0, (i - 1) * (CARD_H + 6))
    end
end

local function RemoveCard(card)
    card:Hide()
    for i, c in ipairs(cards) do
        if c == card then table.remove(cards, i) break end
    end
    cardPool[#cardPool + 1] = card
    LayoutCards()
end

local function CreateCard()
    local c = CreateFrame("Button", nil, UIParent)
    c:SetSize(CARD_W, CARD_H)
    c:SetFrameStrata("HIGH")
    S.Plate(c, true)
    c.accent = c:CreateTexture(nil, "ARTWORK")
    c.accent:SetPoint("TOPLEFT"); c.accent:SetPoint("BOTTOMLEFT"); c.accent:SetWidth(2)
    c.accent:SetColorTexture(S.c.gold[1], S.c.gold[2], S.c.gold[3], 1)

    c.label = S.Text(c, "label", 11, S.c.gold)
    c.label:SetPoint("TOPLEFT", 12, -8)
    c.name = S.Text(c, "title", 12, S.c.ink)
    c.name:SetPoint("LEFT", c.label, "RIGHT", 6, 0)
    c.body = S.Text(c, "body", 14, S.c.ink)
    c.body:SetPoint("TOPLEFT", 12, -26); c.body:SetPoint("RIGHT", -70, 0)
    c.body:SetJustifyH("LEFT"); c.body:SetJustifyV("TOP")
    c.body:SetWordWrap(true); c.body:SetMaxLines(2)

    c.reply = S.Button(c, 56, 22, "Reply")
    c.reply:SetPoint("RIGHT", -10, -6)
    c.reply:SetScript("OnClick", function() Reply(c.sender, c.isBN); RemoveCard(c) end)

    c.close = CreateFrame("Button", nil, c)
    c.close:SetSize(16, 16); c.close:SetPoint("TOPRIGHT", -6, -6)
    c.close.t = S.Text(c.close, "title", 11, S.c.inkDim); c.close.t:SetPoint("CENTER"); c.close.t:SetText("x")
    c.close:SetScript("OnClick", function() RemoveCard(c) end)

    c:SetScript("OnClick", function() Reply(c.sender, c.isBN); RemoveCard(c) end)
    c:SetScript("OnEnter", function(self) self.hovered = true; S.SetBorderColor(self, S.c.gold) end)
    c:SetScript("OnLeave", function(self) self.hovered = false; S.SetBorderColor(self, S.c.line) end)
    c:SetScript("OnUpdate", function(self)
        if not self.hovered and GetTime() > self.expire then RemoveCard(self) end
    end)

    c.anim = c:CreateAnimationGroup()
    local a = c.anim:CreateAnimation("Alpha"); a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.2)
    return c
end

function M:Whisper(sender, msg, guid, isBN)
    if not db.whispers then return end
    -- same sender: refresh their card instead of stacking
    for _, c in ipairs(cards) do
        if not ns.IsSecret(sender) and not ns.IsSecret(c.sender) and c.sender == sender then
            c.body:SetText(msg)
            c.expire = GetTime() + (db.whisperDuration or 8)
            return
        end
    end
    local c = table.remove(cardPool) or CreateCard()
    c.sender, c.isBN = sender, isBN
    c.label:SetText(isBN and "FRIEND" or "WHISPER")
    local display = sender
    if not isBN and not ns.IsSecret(sender) then
        display = ns.ClassColorName(Ambiguate(sender, "short"), guid)
    end
    c.name:SetText(display)
    c.body:SetText(msg)
    c.expire = GetTime() + (db.whisperDuration or 8)
    table.insert(cards, 1, c)
    while #cards > 3 do RemoveCard(cards[#cards]) end
    LayoutCards()
    c:Show()
    c.anim:Play()
end

---------------------------------------------------------------------------
-- Roll cards
---------------------------------------------------------------------------
local ROLL_PATTERN = RANDOM_ROLL_RESULT and ns.FormatToPattern(RANDOM_ROLL_RESULT)
local rollCard, session

local function RenderRolls()
    if not rollCard then
        rollCard = CreateFrame("Frame", nil, UIParent)
        rollCard:SetSize(240, 40)
        rollCard:SetPoint("TOP", UIParent, "TOP", 0, -190)
        rollCard:SetFrameStrata("HIGH")
        S.Plate(rollCard, true)
        rollCard.title = S.Text(rollCard, "title", 12, S.c.gold)
        rollCard.title:SetPoint("TOP", 0, -10)
        rollCard.lines = {}
        rollCard:SetScript("OnUpdate", function(self)
            if session and GetTime() > session.expire then
                S.Fade(self, 0, 0.6)
                C_Timer.After(0.65, function()
                    if session and GetTime() > session.expire then self:Hide(); session = nil end
                end)
                session.expire = math.huge
            end
        end)
    end
    table.sort(session.rolls, function(a, b) return a.roll > b.roll end)
    rollCard.title:SetText(("ROLL  %d - %d"):format(session.min, session.max))
    local shown = math.min(#session.rolls, 6)
    for i = 1, shown do
        local line = rollCard.lines[i]
        if not line then
            line = { name = S.Text(rollCard, "body", 14), roll = S.Text(rollCard, "title", 14) }
            line.name:SetPoint("TOPLEFT", 14, -30 - (i - 1) * 20)
            line.roll:SetPoint("TOPRIGHT", -14, -30 - (i - 1) * 20)
            rollCard.lines[i] = line
        end
        local r = session.rolls[i]
        local color = i == 1 and S.c.gold or S.c.ink
        line.name:SetText((i == 1 and "> " or "") .. r.name)
        line.name:SetTextColor(color[1], color[2], color[3])
        line.roll:SetText(r.roll)
        line.roll:SetTextColor(color[1], color[2], color[3])
        line.name:Show(); line.roll:Show()
    end
    for i = shown + 1, #rollCard.lines do
        rollCard.lines[i].name:Hide(); rollCard.lines[i].roll:Hide()
    end
    rollCard:SetHeight(40 + shown * 20)
    rollCard:SetAlpha(1)
    rollCard:Show()
end

function M:Roll(name, roll, min, max)
    if not db.rolls then return end
    if not session or session.min ~= min or session.max ~= max or GetTime() > session.expire then
        session = { min = min, max = max, rolls = {} }
    end
    table.insert(session.rolls, { name = name, roll = roll })
    session.expire = GetTime() + 15
    RenderRolls()
end

---------------------------------------------------------------------------
-- Level-up banner
---------------------------------------------------------------------------
local banner
function M:LevelUp(level)
    if not db.levelup then return end
    if not banner then
        banner = CreateFrame("Frame", nil, UIParent)
        banner:SetSize(520, 110)
        banner:SetPoint("TOP", 0, -130)
        banner:SetFrameStrata("HIGH")
        local glow = banner:CreateTexture(nil, "BACKGROUND")
        glow:SetAllPoints()
        glow:SetColorTexture(1, 1, 1, 1)
        if glow.SetGradient and CreateColor then
            glow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.55))
        else
            glow:SetVertexColor(0, 0, 0, 0.35)
        end
        banner.label = S.Text(banner, "label", 14, S.c.gold)
        banner.label:SetPoint("TOP", 0, -8)
        banner.label:SetText("LEVEL REACHED")
        banner.level = S.Text(banner, "title", 52, S.c.ink)
        banner.level:SetPoint("CENTER", 0, -4)
        local top = S.Rule(banner, 360); top:SetPoint("TOP", 0, -30)
        local bottom = S.Rule(banner, 360); bottom:SetPoint("BOTTOM", 0, 10)

        banner.anim = banner:CreateAnimationGroup()
        local fin = banner.anim:CreateAnimation("Alpha"); fin:SetFromAlpha(0); fin:SetToAlpha(1); fin:SetDuration(0.35); fin:SetOrder(1)
        local sc = banner.anim:CreateAnimation("Scale"); sc:SetScaleFrom(1.25, 1.25); sc:SetScaleTo(1, 1); sc:SetDuration(0.35); sc:SetOrder(1)
        local hold = banner.anim:CreateAnimation("Alpha"); hold:SetFromAlpha(1); hold:SetToAlpha(1); hold:SetDuration(3); hold:SetOrder(2)
        local fout = banner.anim:CreateAnimation("Alpha"); fout:SetFromAlpha(1); fout:SetToAlpha(0); fout:SetDuration(0.8); fout:SetOrder(3)
        banner.anim:SetScript("OnFinished", function() banner:Hide() end)
    end
    banner.level:SetText(level)
    banner:SetAlpha(1)
    banner:Show()
    banner.anim:Stop()
    banner.anim:Play()
end

---------------------------------------------------------------------------
function M:Test()
    self:Whisper("Thrall", "Lok'tar! Want to run Deadmines with us tonight?", nil, false)
    self:Roll(ns.PlayerName(), 87, 1, 100)
    self:Roll("Thrall", 42, 1, 100)
    self:Roll("Jaina", 93, 1, 100)
    if db.levelup then self:LevelUp(UnitLevel("player")) end
end

function M:Init(cfg)
    db = cfg
    -- 2026-12-11: our banner overlapped Blizzard's; off for everyone once (can be re-enabled)
    if not db.levelupMigrated then
        db.levelup = false
        db.levelupMigrated = true
    end
    cardAnchor = CreateFrame("Frame", nil, UIParent)
    cardAnchor:SetSize(CARD_W, CARD_H)
    if ChatFrame1 then
        cardAnchor:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", -4, 40)
    else
        cardAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 20, 260)
    end

    ns.On("CHAT_MSG_WHISPER", function(_, msg, author, _, _, _, _, _, _, _, _, _, guid)
        M:Whisper(author, msg, guid, false)
    end)
    ns.On("CHAT_MSG_BN_WHISPER", function(_, msg, author)
        M:Whisper(author, msg, nil, true)
    end)
    ns.On("CHAT_MSG_SYSTEM", function(_, msg)
        if not ROLL_PATTERN or ns.IsSecret(msg) then return end
        local name, roll, min, max = msg:match(ROLL_PATTERN)
        if name then M:Roll(name, tonumber(roll), tonumber(min), tonumber(max)) end
    end)
    ns.On("PLAYER_LEVEL_UP", function(_, level) M:LevelUp(level) end)
end
