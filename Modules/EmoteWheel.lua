-- Emote wheel: hold the bound key, point at an emote, release to perform it.
local _, ns = ...
local S = ns.Style
local M = ns.NewModule("emote")

local db, wheel
local RADIUS, SLOT_W, SLOT_H = 120, 96, 34
local LABELS = {
    WAVE = "Wave", CHEER = "Cheer", ROAR = "Roar", DANCE = "Dance", LAUGH = "Laugh",
    BOW = "Bow", THANK = "Thank", FLEX = "Flex", SALUTE = "Salute", POINT = "Point",
}

local function Pick()
    if not wheel then return nil end
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    x, y = x / scale - wheel.cx, y / scale - wheel.cy
    if (x * x + y * y) < 40 * 40 then return nil end
    local angle = math.atan2(y, x)
    local n = #wheel.slots
    local step = 2 * math.pi / n
    -- slot 1 sits at the top (90 degrees), going clockwise
    local idx = math.floor(((math.pi / 2 - angle) % (2 * math.pi)) / step + 0.5) % n + 1
    return wheel.slots[idx]
end

local function Build()
    wheel = CreateFrame("Frame", "AurellianUIEmoteWheel", UIParent)
    wheel:SetSize(RADIUS * 2 + SLOT_W, RADIUS * 2 + SLOT_H)
    wheel:SetFrameStrata("DIALOG")
    wheel:Hide()
    local hub = CreateFrame("Frame", nil, wheel)
    hub:SetSize(70, 70); hub:SetPoint("CENTER")
    S.Plate(hub, true, S.c.goldDim)
    local t = S.Text(hub, "title", 11, S.c.gold); t:SetPoint("CENTER"); t:SetText("EMOTE")
    wheel.slots = {}
    local list = db.list
    for i, token in ipairs(list) do
        local a = math.pi / 2 - (i - 1) * (2 * math.pi / #list)
        local b = S.Button(wheel, SLOT_W, SLOT_H, LABELS[token] or token:lower())
        b:SetPoint("CENTER", math.cos(a) * RADIUS, math.sin(a) * RADIUS)
        b.token = token
        b:SetScript("OnClick", function() DoEmote(token); wheel:Hide() end)
        wheel.slots[i] = b
    end
    wheel:SetScript("OnUpdate", function()
        local pick = Pick()
        for _, b in ipairs(wheel.slots) do
            local on = b == pick
            S.SetBorderColor(b, on and S.c.gold or S.c.line)
            b.text:SetTextColor(unpack(on and S.c.gold or S.c.ink))
        end
    end)
end

function M:Open()
    if not wheel then Build() end
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    wheel.cx, wheel.cy = x / scale, y / scale
    wheel:ClearAllPoints()
    wheel:SetPoint("CENTER", UIParent, "BOTTOMLEFT", wheel.cx, wheel.cy)
    wheel:Show()
end

function M:Release()
    if not wheel or not wheel:IsShown() then return end
    local pick = Pick()
    wheel:Hide()
    if pick then DoEmote(pick.token) end
end

function M:Init(cfg)
    db = cfg
    _G.AurellianUI_EmoteWheel = function(keystate)
        if keystate == "down" then M:Open() else M:Release() end
    end
end
