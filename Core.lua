-- AurellianUI core: namespace, saved settings, events, module registry, helpers.
local ADDON, ns = ...
_G.AurellianUI = ns

ns.name = ADDON
ns.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "dev"

---------------------------------------------------------------------------
-- Defaults
---------------------------------------------------------------------------
ns.defaults = {
    lootfeed = {
        enabled = true,
        point = { "RIGHT", "RIGHT", -60, -40 },
        duration = 5,          -- seconds a row stays before fading
        maxRows = 7,
        showMoney = true,
        showXP = true,
        showRep = true,
        showCurrency = true,
        minQuality = 0,        -- 0 = poor and above
        hideFromChat = true,   -- remove own loot/xp/money/rep lines from chat
    },
    chat = {
        enabled = true,
        fade = true,
        fadeAfter = 15,
        hideButtons = true,
        hideTabs = true,
        shortChannels = true,
        nameAlerts = true,
        alertSound = true,
        extraNames = "",       -- comma separated nicknames to also alert on
        spamFilter = true,
        combatQuiet = true,
        urlCopy = true,
        styleEditBox = true,
    },
    toasts = {
        whispers = true,
        rolls = true,
        levelup = false,     -- WoW Forever shows its own level-up banner
        whisperDuration = 8,
    },
    hub = {
        enabled = true,
        hideMicroAndBags = true,
    },
    hotbar = {
        skin = true,
        dock = true,         -- one panel with stances, main bar and XP bar
        hideMacroText = true,
        fadeOutOfCombat = false,
        fadeAlpha = 0.3,
    },
    inventory = {
        enabled = true,
        restyle = false,
        gearScore = false,
        upgrades = true,
        autoCompare = true,
        iconSize = 44,
        columns = 10,
    },
    emote = {
        list = { "WAVE", "CHEER", "ROAR", "DANCE", "LAUGH", "BOW", "THANK", "FLEX" },
    },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function CopyDefaults(src, dst)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            -- list-like defaults (emote list, points) are only copied when missing
            if dst[k] == nil then
                dst[k] = CopyDefaults(v, {})
            elseif type(dst[k]) == "table" and #v == 0 then
                dst[k] = CopyDefaults(v, dst[k])
            end
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

--- True when a value is a Midnight-era "secret" that addons may display but not inspect.
function ns.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

--- Converts a Blizzard format string ("You receive loot: %s.") into a Lua pattern.
function ns.FormatToPattern(fmt)
    if not fmt then return nil end
    local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    -- after escaping, "%s" reads "%%s" and "%1$s" reads "%%1%$s"
    p = p:gsub("%%%%%d?%%?%$?s", "(.+)")
    p = p:gsub("%%%%%d?%%?%$?d", "(%%d+)")
    return "^" .. p .. "$"
end

function ns.Print(...)
    local msg = strjoin(" ", tostringall(...))
    DEFAULT_CHAT_FRAME:AddMessage("|cffd9b559Aurellian|r " .. msg)
end

function ns.PlayerName()
    return (UnitName("player"))
end

function ns.ClassColorName(name, guid)
    if guid and not ns.IsSecret(guid) and GetPlayerInfoByGUID then
        local _, class = GetPlayerInfoByGUID(guid)
        local c = class and (C_ClassColor and C_ClassColor.GetClassColor(class) or RAID_CLASS_COLORS[class])
        if c then
            return c:WrapTextInColorCode(name)
        end
    end
    return name
end

-- Runs fn now if out of combat, otherwise as soon as combat ends.
local afterCombat = {}
function ns.OutOfCombat(fn)
    if InCombatLockdown() then
        afterCombat[#afterCombat + 1] = fn
    else
        fn()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], event, ...)
        if not ok then
            geterrorhandler()(err)
        end
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    local queued = afterCombat
    afterCombat = {}
    for _, fn in ipairs(queued) do
        fn()
    end
end)

---------------------------------------------------------------------------
-- Modules
---------------------------------------------------------------------------
ns.modules = {}
ns.moduleOrder = {}

function ns.NewModule(key)
    local m = { key = key }
    ns.modules[key] = m
    table.insert(ns.moduleOrder, key)
    return m
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    AurellianUIDB = CopyDefaults(ns.defaults, AurellianUIDB)
    ns.db = AurellianUIDB
end)

ns.On("PLAYER_LOGIN", function()
    for _, key in ipairs(ns.moduleOrder) do
        local m = ns.modules[key]
        if m.Init then
            local ok, err = pcall(m.Init, m, ns.db[key] or {})
            if not ok then
                geterrorhandler()(("AurellianUI module %s failed: %s"):format(key, tostring(err)))
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_AURELLIANUI1 = "/aui"
SLASH_AURELLIANUI2 = "/aurellian"
SlashCmdList.AURELLIANUI = function(input)
    local cmd = strtrim((input or ""):lower())
    if cmd == "" or cmd == "config" or cmd == "options" then
        if ns.Options then ns.Options:Toggle() end
    elseif cmd == "hub" then
        if ns.modules.hub.Open then ns.modules.hub:Open() end
    elseif cmd == "test" then
        if ns.modules.lootfeed.Test then ns.modules.lootfeed:Test() end
        if ns.modules.toasts.Test then ns.modules.toasts:Test() end
    elseif cmd == "unlock" or cmd == "lock" then
        if ns.modules.lootfeed.ToggleMover then ns.modules.lootfeed:ToggleMover() end
    elseif cmd == "reset" then
        AurellianUIDB = nil
        ReloadUI()
    else
        ns.Print("commands: /aui (settings), /aui hub, /aui test, /aui unlock, /aui reset")
    end
end

-- Key binding labels (Bindings.xml)
BINDING_HEADER_AURELLIANUI = "Aurellian UI"
BINDING_NAME_AURELLIANUI_HUB = "Open Feature Hub"
BINDING_NAME_AURELLIANUI_EMOTES = "Emote Wheel (hold)"
