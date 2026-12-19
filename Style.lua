-- AurellianUI style: the Aeternum palette, fonts and frame building blocks.
local _, ns = ...
local S = {}
ns.Style = S

local MEDIA = "Interface\\AddOns\\AurellianUI\\Media\\"
S.fonts = {
    title = MEDIA .. "Cinzel.ttf",
    body = MEDIA .. "Alegreya.ttf",
    label = MEDIA .. "AlegreyaSC-Regular.ttf",
}

-- Palette from aurellian-client Tools/ui/theme_default.json
S.c = {
    ink        = { 0.91, 0.88, 0.82, 1.0 },
    inkDim     = { 0.60, 0.58, 0.53, 1.0 },
    gold       = { 0.85, 0.71, 0.35, 1.0 },
    goldDim    = { 0.56, 0.48, 0.25, 1.0 },
    line       = { 0.71, 0.68, 0.61, 0.55 },
    lineStrong = { 0.71, 0.68, 0.61, 0.9 },
    plate      = { 0.04, 0.045, 0.055, 0.78 },
    plateDeep  = { 0.02, 0.022, 0.03, 0.92 },
    plateLight = { 0.55, 0.55, 0.52, 0.12 },
    dim        = { 0.0, 0.0, 0.0, 0.6 },
    copper     = { 0.54, 0.32, 0.19, 1.0 },
    health     = { 0.78, 0.17, 0.17, 1.0 },
    goldGlow   = { 0.85, 0.71, 0.35, 0.18 },
}

S.rarity = {
    [0] = { 0.62, 0.62, 0.62 },  -- poor
    [1] = { 0.72, 0.70, 0.66 },  -- common
    [2] = { 0.25, 0.80, 0.35 },  -- uncommon
    [3] = { 0.25, 0.55, 0.95 },  -- rare
    [4] = { 0.62, 0.30, 0.85 },  -- epic
    [5] = { 0.95, 0.55, 0.15 },  -- legendary
    [6] = { 0.90, 0.80, 0.50 },  -- artifact
    [7] = { 0.31, 0.78, 0.95 },  -- heirloom
}

function S.Rarity(q)
    return S.rarity[q or 1] or S.rarity[1]
end

function S.Hex(c)
    return ("ff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

--- Sets a font, falling back to the game font if ours fails to load.
function S.Font(fs, kind, size, flags)
    local ok = fs:SetFont(S.fonts[kind] or S.fonts.body, size or 13, flags or "")
    if not ok then
        fs:SetFont(STANDARD_TEXT_FONT, size or 13, flags or "")
    end
    fs:SetShadowColor(0, 0, 0, 0.9)
    fs:SetShadowOffset(1, -1)
end

function S.Text(parent, kind, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    S.Font(fs, kind, size)
    local c = color or S.c.ink
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fs:SetWordWrap(false)
    return fs
end

local function Edge(parent, layer)
    local t = parent:CreateTexture(nil, layer or "BORDER")
    t:SetColorTexture(1, 1, 1, 1)
    return t
end

--- Draws a 1px hairline border around a frame. Returns the edge table.
function S.Border(frame, color, inset)
    inset = inset or 0
    local c = color or S.c.line
    local e = frame.__auiEdges
    if not e then
        e = { Edge(frame), Edge(frame), Edge(frame), Edge(frame) }
        frame.__auiEdges = e
        local px = PixelUtil and PixelUtil.GetNearestPixelSize(1, frame:GetEffectiveScale(), 1) or 1
        e[1]:SetPoint("TOPLEFT", inset, -inset); e[1]:SetPoint("TOPRIGHT", -inset, -inset); e[1]:SetHeight(px)
        e[2]:SetPoint("BOTTOMLEFT", inset, inset); e[2]:SetPoint("BOTTOMRIGHT", -inset, inset); e[2]:SetHeight(px)
        e[3]:SetPoint("TOPLEFT", inset, -inset); e[3]:SetPoint("BOTTOMLEFT", inset, inset); e[3]:SetWidth(px)
        e[4]:SetPoint("TOPRIGHT", -inset, -inset); e[4]:SetPoint("BOTTOMRIGHT", -inset, inset); e[4]:SetWidth(px)
    end
    for i = 1, 4 do
        e[i]:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    end
    return e
end

function S.SetBorderColor(frame, c)
    if frame.__auiEdges then
        for i = 1, 4 do
            frame.__auiEdges[i]:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        end
    end
end

--- Dark translucent plate with a soft vertical gradient and hairline border.
function S.Plate(frame, deep, borderColor)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    local c = deep and S.c.plateDeep or S.c.plate
    bg:SetColorTexture(1, 1, 1, 1)
    if bg.SetGradient and CreateColor then
        bg:SetGradient("VERTICAL",
            CreateColor(c[1], c[2], c[3], c[4]),
            CreateColor(c[1] + 0.03, c[2] + 0.03, c[3] + 0.035, c[4]))
    else
        bg:SetVertexColor(c[1], c[2], c[3], c[4])
    end
    frame.__auiBg = bg
    S.Border(frame, borderColor)
    return bg
end

--- Short gold rule with faded ends, used under titles.
function S.Rule(parent, width)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width or 200, 1)
    local mid = holder:CreateTexture(nil, "ARTWORK")
    mid:SetColorTexture(1, 1, 1, 1)
    mid:SetAllPoints()
    if mid.SetGradient and CreateColor then
        local g = S.c.gold
        -- two halves fading out from the center
        mid:ClearAllPoints()
        mid:SetPoint("LEFT"); mid:SetPoint("RIGHT", holder, "CENTER")
        mid:SetGradient("HORIZONTAL", CreateColor(g[1], g[2], g[3], 0), CreateColor(g[1], g[2], g[3], 0.9))
        local right = holder:CreateTexture(nil, "ARTWORK")
        right:SetColorTexture(1, 1, 1, 1)
        right:SetPoint("LEFT", holder, "CENTER"); right:SetPoint("RIGHT")
        right:SetHeight(1)
        right:SetGradient("HORIZONTAL", CreateColor(g[1], g[2], g[3], 0.9), CreateColor(g[1], g[2], g[3], 0))
        mid:SetHeight(1)
    else
        mid:SetVertexColor(unpack(S.c.goldDim))
    end
    return holder
end

--- Flat themed button with gold hover state.
function S.Button(parent, w, h, label, template)
    local b = CreateFrame("Button", nil, parent, template)
    b:SetSize(w, h)
    S.Plate(b, false)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(S.c.goldGlow[1], S.c.goldGlow[2], S.c.goldGlow[3], S.c.goldGlow[4])
    b.text = S.Text(b, "title", 11, S.c.ink)
    b.text:SetPoint("CENTER")
    b.text:SetText(label and label:upper() or "")
    b:HookScript("OnEnter", function(self)
        S.SetBorderColor(self, S.c.gold)
        self.text:SetTextColor(unpack(S.c.gold))
    end)
    b:HookScript("OnLeave", function(self)
        S.SetBorderColor(self, S.c.line)
        self.text:SetTextColor(unpack(S.c.ink))
    end)
    return b
end

--- Fade a frame in or out (alpha only; safe on protected frames).
function S.Fade(frame, to, duration)
    if UIFrameFadeIn and to > frame:GetAlpha() then
        UIFrameFadeIn(frame, duration or 0.2, frame:GetAlpha(), to)
    elseif UIFrameFadeOut then
        UIFrameFadeOut(frame, duration or 0.2, frame:GetAlpha(), to)
    else
        frame:SetAlpha(to)
    end
end
