-- Chat: fades away when idle, short channel tags, name alerts, spam filter,
-- quiet public channels during combat (replayed afterwards), clickable links.
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("chat")

local db
local myName
local inCombat = false

local AddFilter = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
local GOLD = "|c" .. S.Hex(S.c.gold)

local function EachChatFrame(fn)
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf then fn(cf, i) end
    end
end

---------------------------------------------------------------------------
-- Short channel tags
---------------------------------------------------------------------------
local NUMBERED = {
    General = "Gen", Trade = "T", LocalDefense = "Def", LookingForGroup = "LFG",
    WorldDefense = "WD", GuildRecruitment = "GR", Services = "Svc", NewcomerChat = "New",
}
local NAMED = {
    Guild = "G", Officer = "O", Party = "P", ["Party Leader"] = "PL", Raid = "R",
    ["Raid Leader"] = "RL", ["Raid Warning"] = "RW", Instance = "I", ["Instance Leader"] = "IL",
}

local function ShortLabel(label)
    local num, name = label:match("^(%d+)%.%s*(.+)$")
    if name then
        local base = name:match("^([^%s%-]+)") or name
        return NUMBERED[base] or num
    end
    return NAMED[label]
end
M.ShortLabel = ShortLabel

local function Shorten(text)
    return (text:gsub("|Hchannel:([^|]-)|h%[(.-)%]|h", function(link, label)
        local short = ShortLabel(label)
        if not short then return nil end
        return "|Hchannel:" .. link .. "|h[" .. short .. "]|h"
    end))
end

---------------------------------------------------------------------------
-- Clickable / copyable links
---------------------------------------------------------------------------
local URL_PATTERNS = {
    "(https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+)",
    "(www%.[%w%-]+%.[%a][%w%-%./%?#=&_%%]*)",
}

local function Linkify(text)
    if text:find("|Haddon:AurellianUI:url:", 1, true) then return text end
    for _, pat in ipairs(URL_PATTERNS) do
        local found = false
        text = text:gsub(pat, function(url)
            found = true
            return "|cff4fb3ff|Haddon:AurellianUI:url:" .. url .. "|h[" .. url .. "]|h|r"
        end)
        if found then break end
    end
    return text
end

M.Shorten, M.Linkify = Shorten, Linkify

local copyBox
function M:ShowCopy(url)
    if not copyBox then
        copyBox = CreateFrame("Frame", "AurellianUICopyBox", UIParent)
        copyBox:SetSize(460, 78)
        copyBox:SetPoint("CENTER", 0, 160)
        copyBox:SetFrameStrata("DIALOG")
        S.Plate(copyBox, true, S.c.gold)
        local title = S.Text(copyBox, "title", 11, S.c.gold)
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText("COPY LINK   -   CTRL+C, THEN ESC")
        local eb = CreateFrame("EditBox", nil, copyBox)
        eb:SetPoint("TOPLEFT", 12, -32); eb:SetPoint("BOTTOMRIGHT", -12, 12)
        eb:SetAutoFocus(true)
        S.Font(eb, "body", 14)
        eb:SetTextColor(unpack(S.c.ink))
        eb:SetScript("OnEscapePressed", function() copyBox:Hide() end)
        eb:SetScript("OnEnterPressed", function() copyBox:Hide() end)
        eb:SetScript("OnTextChanged", function(self, user)
            if user then self:SetText(copyBox.url); self:HighlightText() end
        end)
        eb:SetScript("OnKeyDown", function(_, key)
            if key == "C" and IsControlKeyDown() then
                C_Timer.After(0.1, function() copyBox:Hide() end)
            end
        end)
        copyBox.eb = eb
        tinsert(UISpecialFrames, "AurellianUICopyBox")
    end
    copyBox.url = url
    copyBox:Show()
    copyBox.eb:SetText(url)
    copyBox.eb:SetFocus()
    copyBox.eb:HighlightText()
end

local lastLink, lastLinkTime = nil, 0
local function HandleLink(link)
    if type(link) ~= "string" then return end
    local url = link:match("^addon:AurellianUI:url:(.+)$")
    if not url then return end
    if url == lastLink and GetTime() - lastLinkTime < 0.3 then return end
    lastLink, lastLinkTime = url, GetTime()
    M:ShowCopy(url)
end

---------------------------------------------------------------------------
-- Name alerts, spam filter, combat quiet (message filters)
---------------------------------------------------------------------------
local namePatterns = {}
local function CaseInsensitive(word)
    return (word:gsub("%a", function(c) return "[" .. c:lower() .. c:upper() .. "]" end))
end

local function BuildNamePatterns()
    wipe(namePatterns)
    local names = { myName }
    for n in (db.extraNames or ""):gmatch("[^,]+") do
        n = strtrim(n)
        if #n >= 3 then names[#names + 1] = n end
    end
    for _, n in ipairs(names) do
        local escaped = n:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        namePatterns[#namePatterns + 1] = "%f[%w]" .. CaseInsensitive(escaped) .. "%f[^%w]"
    end
end

local lastAlert = 0
local function Alert(frame)
    if db.alertSound and GetTime() - lastAlert > 2 then
        lastAlert = GetTime()
        PlaySound(SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081, "Master")
    end
    if FCF_StartAlertFlash and frame then
        pcall(FCF_StartAlertFlash, frame)
    end
end

local SPAM_WORDS = {
    "gold", "boost", "cheap", "discount", "delivery", "instock", "in stock", "coupon", "usd",
    "%$", "price", "sale", "powerlevel", "carry", "account", "safe", "fast", "24/7",
}
local URLISH = { "www", "http", "%.com", "%.net", "%.org", "%.gg", "%.cc", "d ?o ?t ?c ?o ?m", "dot com" }
local recent = {}

local function IsSpam(event, msg, author)
    local n = msg:lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local hits = 0
    for _, w in ipairs(SPAM_WORDS) do
        if n:find(w) then hits = hits + 1 end
    end
    local urlish = false
    for _, u in ipairs(URLISH) do
        if n:find(u) then urlish = true break end
    end
    if (urlish and hits >= 1) or hits >= 4 then return true end
    -- the same public message repeated within 90 seconds
    if event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" then
        local key = (author or "") .. "\0" .. n
        local now = GetTime()
        if recent[key] and now - recent[key] < 90 then
            recent[key] = now
            return true
        end
        recent[key] = now
    end
    return false
end

-- Combat quiet: public channel lines are held and printed after the fight.
local held = {}
local function Hold(frame, msg, author, channelString, channelIndex)
    if #held >= 60 then return end
    local short = ShortLabel(channelString or "") or "?"
    local who = Ambiguate(author or "?", "short")
    local info = ChatTypeInfo and ChatTypeInfo["CHANNEL" .. (channelIndex or "")] or { r = 1, g = 0.8, b = 0.6 }
    held[#held + 1] = {
        frame = frame,
        text = ("[%s] |Hplayer:%s|h[%s]|h: %s"):format(short, author or who, who, msg),
        r = info.r, g = info.g, b = info.b,
    }
end

local function ReleaseHeld()
    if #held == 0 then return end
    local frames = {}
    for _, h in ipairs(held) do
        if not frames[h.frame] then
            frames[h.frame] = true
            h.frame:AddMessage(("|cff8a8577-- %d channel message%s during combat --|r"):format(#held, #held == 1 and "" or "s"))
        end
        h.frame:AddMessage(h.text, h.r, h.g, h.b)
    end
    wipe(held)
end

-- A message reaches every chat frame that shows it, so decide once per line.
local decided = {}
local decidedCount = 0

local function Decide(event, msg, author, lineID)
    local d = lineID and decided[lineID]
    if d then return d end
    d = { hide = false, msg = msg, alert = false }
    local short = author and Ambiguate(author, "none") or ""
    local mine = short == myName

    if not mine and db.spamFilter and event ~= "CHAT_MSG_GUILD" and event ~= "CHAT_MSG_PARTY"
        and event ~= "CHAT_MSG_PARTY_LEADER" and event ~= "CHAT_MSG_RAID" and event ~= "CHAT_MSG_RAID_LEADER"
        and event ~= "CHAT_MSG_OFFICER" and IsSpam(event, msg, author) then
        d.hide = true
        M.spamCount = (M.spamCount or 0) + 1
    elseif not mine and db.nameAlerts and event ~= "CHAT_MSG_WHISPER" then
        for _, p in ipairs(namePatterns) do
            if msg:find(p) then
                d.alert = true
                if not msg:find("|H", 1, true) then
                    d.msg = msg:gsub(p, GOLD .. "%0|r")
                end
                break
            end
        end
    end

    if lineID then
        decided[lineID] = d
        decidedCount = decidedCount + 1
        if decidedCount > 400 then wipe(decided); decidedCount = 0 end
    end
    return d, true
end

local function Filter(frame, event, msg, author, ...)
    if ns.IsSecret(msg) or ns.IsSecret(author) or type(msg) ~= "string" then
        return false, msg, author, ...
    end
    local lineID = select(9, ...)
    if ns.IsSecret(lineID) then lineID = nil end
    local d, fresh = Decide(event, msg, author, lineID)
    if d.hide then return true end

    if db.combatQuiet and inCombat and event == "CHAT_MSG_CHANNEL" then
        local channelString, _, _, _, channelIndex = select(2, ...)
        Hold(frame, d.msg, author, channelString, channelIndex)
        return true
    end
    if d.alert and fresh then Alert(frame) end
    return false, d.msg, author, ...
end

local FILTER_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_EMOTE",
}

---------------------------------------------------------------------------
-- Look: fading, hidden buttons and tabs, styled edit box
---------------------------------------------------------------------------
local function KeepHidden(frame)
    if not frame or frame.__auiHidden then return end
    frame.__auiHidden = true
    frame:Hide()
    hooksecurefunc(frame, "Show", function(self) self:Hide() end)
end

local function StyleEditBox(cf)
    local eb = cf.editBox or _G[cf:GetName() .. "EditBox"]
    if not eb or eb.__aui then return end
    eb.__aui = true
    for _, r in ipairs({ eb:GetRegions() }) do
        if r:GetObjectType() == "Texture" and r:GetDrawLayer() ~= "OVERLAY" then
            r:SetAlpha(0)
        end
    end
    local plate = CreateFrame("Frame", nil, eb)
    plate:SetPoint("TOPLEFT", 2, -4); plate:SetPoint("BOTTOMRIGHT", -2, 4)
    plate:SetFrameLevel(math.max(eb:GetFrameLevel() - 1, 0))
    S.Plate(plate, true, S.c.goldDim)
    -- only visible while typing
    plate:SetShown(eb:HasFocus())
    eb:HookScript("OnEditFocusGained", function() plate:Show() end)
    eb:HookScript("OnEditFocusLost", function() plate:Hide() end)
end

local function HookAddMessage(cf, i)
    if i == 2 or cf.__auiHooked then return end -- 2 is the combat log
    cf.__auiHooked = true
    local orig = cf.AddMessage
    cf.AddMessage = function(self, text, ...)
        if type(text) == "string" and not ns.IsSecret(text) then
            if db.shortChannels then text = Shorten(text) end
            if db.urlCopy then text = Linkify(text) end
        end
        return orig(self, text, ...)
    end
end

function M:ApplyLook()
    EachChatFrame(function(cf, i)
        if db.fade then
            cf:SetFading(true)
            cf:SetTimeVisible(db.fadeAfter or 15)
            if cf.SetFadeDuration then cf:SetFadeDuration(2) end
        end
        if db.hideButtons then
            KeepHidden(cf.buttonFrame or _G["ChatFrame" .. i .. "ButtonFrame"])
        end
        if db.styleEditBox then StyleEditBox(cf) end
        HookAddMessage(cf, i)
    end)
    if db.hideButtons then
        for _, name in ipairs({ "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
            "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }) do
            KeepHidden(_G[name])
        end
    end
    if db.hideTabs then
        -- tabs only appear while the mouse is over the chat
        CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA = 0
        CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA = 0
    end
end

---------------------------------------------------------------------------
function M:Init(cfg)
    db = cfg
    if not db.enabled then return end
    myName = ns.PlayerName()
    BuildNamePatterns()
    M.Rebuild = BuildNamePatterns

    self:ApplyLook()
    -- temporary chat windows (whisper tabs) get the same treatment
    if FCF_OpenTemporaryWindow then
        hooksecurefunc("FCF_OpenTemporaryWindow", function() M:ApplyLook() end)
    end

    if AddFilter then
        for _, e in ipairs(FILTER_EVENTS) do AddFilter(e, Filter) end
    end

    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link) HandleLink(link) end, M)
    end
    if SetItemRef then
        hooksecurefunc("SetItemRef", function(link) HandleLink(link) end)
    end

    ns.On("PLAYER_REGEN_DISABLED", function() inCombat = true end)
    ns.On("PLAYER_REGEN_ENABLED", function()
        inCombat = false
        C_Timer.After(1, ReleaseHeld)
    end)
end
