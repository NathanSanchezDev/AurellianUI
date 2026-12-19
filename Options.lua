-- Settings window in the Aurellian style. Opened with /aui or from the hub.
local _, ns = ...
local S = ns.Style
local O = {}
ns.Options = O

local SECTIONS = {
    { "Loot Feed", "lootfeed", {
        { "enabled", "Show loot feed" },
        { "showMoney", "Gold" },
        { "showXP", "Experience" },
        { "showRep", "Reputation" },
        { "showCurrency", "Currency" },
        { "hideFromChat", "Remove these lines from chat" },
    } },
    { "Chat", "chat", {
        { "enabled", "Aurellian chat" },
        { "fade", "Fade when idle" },
        { "hideButtons", "Hide chat buttons" },
        { "hideTabs", "Tabs only on mouseover" },
        { "shortChannels", "Short channel tags" },
        { "nameAlerts", "Highlight my name" },
        { "alertSound", "Sound on name alert" },
        { "spamFilter", "Filter gold and boost spam" },
        { "combatQuiet", "Hold public channels in combat" },
        { "urlCopy", "Clickable links" },
        { "styleEditBox", "Styled input box" },
    } },
    { "Toasts", "toasts", {
        { "whispers", "Whisper cards" },
        { "rolls", "Roll cards" },
        { "levelup", "Level-up banner" },
    } },
    { "Feature Hub", "hub", {
        { "enabled", "Replace the Escape menu" },
        { "hideMicroAndBags", "Hide micro-menu and bag bar" },
    } },
    { "Inventory (experimental)", "inventory", {
        { "enabled", "Baganator extras" },
        { "restyle", "Aurellian bag look" },
        { "gearScore", "Gear score badges" },
        { "upgrades", "Upgrade arrows" },
        { "autoCompare", "Always compare tooltips" },
    } },
    { "Hotbar", "hotbar", {
        { "skin", "Clean button skin" },
        { "dock", "Bottom dock with XP bar" },
        { "hideMacroText", "Hide macro names" },
        { "fadeOutOfCombat", "Fade bars out of combat" },
    } },
}

local frame
local checks = {}

local function Checkbox(parent, label, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(260, 22)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(14, 14); box:SetPoint("LEFT")
    S.Plate(box, true)
    local mark = box:CreateTexture(nil, "OVERLAY")
    mark:SetPoint("TOPLEFT", 3, -3); mark:SetPoint("BOTTOMRIGHT", -3, 3)
    mark:SetColorTexture(unpack(S.c.gold))
    local text = S.Text(b, "body", 14, S.c.ink)
    text:SetPoint("LEFT", box, "RIGHT", 8, 0)
    text:SetText(label)
    b.Refresh = function() mark:SetShown(get() and true or false) end
    b:SetScript("OnClick", function()
        set(not get())
        b.Refresh()
        frame.reload:Show()
    end)
    b:SetScript("OnEnter", function() S.SetBorderColor(box, S.c.gold) end)
    b:SetScript("OnLeave", function() S.SetBorderColor(box, S.c.line) end)
    b.Refresh()
    return b
end

local function Build()
    frame = CreateFrame("Frame", "AurellianUIOptions", UIParent)
    frame:SetSize(900, 640)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    S.Plate(frame, true)
    tinsert(UISpecialFrames, "AurellianUIOptions")

    local title = S.Text(frame, "title", 22, S.c.ink)
    title:SetPoint("TOPLEFT", 24, -20)
    title:SetText("AURELLIAN UI")
    local ver = S.Text(frame, "label", 12, S.c.inkDim)
    ver:SetPoint("LEFT", title, "RIGHT", 12, -2)
    ver:SetText("v" .. tostring(ns.version))
    local rule = S.Rule(frame, 852); rule:SetPoint("TOP", 0, -56)

    local close = S.Button(frame, 28, 28, "x")
    close:SetPoint("TOPRIGHT", -14, -14)
    close:SetScript("OnClick", function() frame:Hide() end)

    -- three columns of sections
    local colX = { 24, 324, 624 }
    local colY = { -76, -76, -76 }
    local placement = { 1, 2, 3, 3, 3, 1 } -- column for each section
    for i, sec in ipairs(SECTIONS) do
        local name, key, opts = sec[1], sec[2], sec[3]
        local col = placement[i]
        local head = S.Text(frame, "title", 13, S.c.gold)
        head:SetPoint("TOPLEFT", colX[col], colY[col])
        head:SetText(name:upper())
        colY[col] = colY[col] - 24
        for _, o in ipairs(opts) do
            local field = o[1]
            local cb = Checkbox(frame, o[2],
                function() return ns.db[key][field] end,
                function(v) ns.db[key][field] = v end)
            cb:SetPoint("TOPLEFT", colX[col], colY[col])
            checks[#checks + 1] = cb
            colY[col] = colY[col] - 24
        end
        colY[col] = colY[col] - 14
    end

    -- nicknames for name alerts
    local nickLabel = S.Text(frame, "label", 12, S.c.inkDim)
    nickLabel:SetPoint("TOPLEFT", colX[2], colY[2] - 4)
    nickLabel:SetText("ALSO ALERT ON (COMMA SEPARATED)")
    local nick = CreateFrame("EditBox", nil, frame)
    nick:SetSize(260, 26)
    nick:SetPoint("TOPLEFT", nickLabel, "BOTTOMLEFT", 0, -6)
    nick:SetAutoFocus(false)
    nick:SetTextInsets(8, 8, 0, 0)
    S.Font(nick, "body", 14)
    nick:SetTextColor(unpack(S.c.ink))
    S.Plate(nick, true)
    nick:SetScript("OnShow", function(self) self:SetText(ns.db.chat.extraNames or "") end)
    nick:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    nick:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    nick:SetScript("OnEditFocusLost", function(self)
        ns.db.chat.extraNames = self:GetText()
        if ns.modules.chat.Rebuild then ns.modules.chat.Rebuild() end
    end)

    -- actions
    local actions = {
        { "Preview", function() SlashCmdList.AURELLIANUI("test") end },
        { "Move Loot Feed", function() SlashCmdList.AURELLIANUI("unlock") end },
        { "Clean Bar Layout", function() ns.modules.hotbar:ApplyCleanLayout() end },
        { "Open Hub", function() frame:Hide(); ns.modules.hub:Open() end },
    }
    for i, a in ipairs(actions) do
        local b = S.Button(frame, 160, 30, a[1])
        b:SetPoint("BOTTOMLEFT", 24 + (i - 1) * 170, 22)
        b:SetScript("OnClick", a[2])
    end
    frame.reload = S.Button(frame, 160, 30, "Reload to apply")
    frame.reload:SetPoint("BOTTOMRIGHT", -24, 22)
    frame.reload:SetScript("OnClick", ReloadUI)
    S.SetBorderColor(frame.reload, S.c.gold)
    frame.reload:Hide()
end

function O:Toggle()
    if not frame then Build() end
    if frame:IsShown() then
        frame:Hide()
    else
        for _, cb in ipairs(checks) do cb.Refresh() end
        frame:Show()
    end
end
