-- LastCast
-- Litany of Light: "When you cast a healing spell, gain Mana equal to 10% of the
-- base cost of the spell if your previous heal was a different spell."
-- Remembers your last heal, warns you before repeating it, lights up your
-- other heals in an icon row, and tracks your alternation streak.

local TALENT_NAME = "Litany of Light"
local LOGO = "Interface\\AddOns\\LastCast\\Media\\Logo"

-- Healing spells that count for Litany. Compared by name, so all ranks of a
-- spell count as the same spell. Add more with: /lastcast add <Spell Name>
local DEFAULT_HEALS = {
    ["Lesser Heal"] = true,
    ["Heal"] = true,
    ["Greater Heal"] = true,
    ["Flash Heal"] = true,
    ["Renew"] = true,
    ["Prayer of Healing"] = true,
    ["Holy Nova"] = true,
    ["Desperate Prayer"] = true,
    ["Prayer of Mending"] = true,
}

-- Every heal that differs from your previous heal is a "verse". Unbroken
-- verses climb through these ranks (colour = frame border and streak number).
local RANKS = {
    { at = 0,  name = nil,             color = { 0.6, 0.6, 0.6 } },
    { at = 5,  name = "Chant",         color = { 1.0, 1.0, 1.0 } }, -- visual only, no sound
    { at = 10, name = "Psalm",         color = { 0.12, 1.0, 0.0 },  sound = "LFG_REWARDS" },
    { at = 20, name = "Hymn",          color = { 0.25, 0.6, 1.0 },  sound = "LFG_REWARDS" },
    { at = 35, name = "Choir",         color = { 0.75, 0.35, 1.0 }, sound = "LFG_REWARDS" },
    { at = 50, name = "Litany Master", color = { 1.0, 0.5, 0.0 },   sound = "UI_70_CHALLENGE_MODE_KEYSTONE_UPGRADE" },
}
local MASTER_MILESTONE = 25 -- past Litany Master, celebrate every 25 verses
local BREAK_SOUND = "IG_PLAYER_INVITE_DECLINE"
local FLAWLESS_SOUND = "UI_70_CHALLENGE_MODE_COMPLETE_NO_UPGRADE"

-- End-of-fight summary. Grade = share of heals that were a different spell.
local SUMMARY_MIN_HEALS = 3     -- shorter fights don't count at all
local SUMMARY_LONG_SECONDS = 30 -- "long fight" for the long/boss-only summary option
local SUMMARY_SECONDS = 5
local GRADES = {
    { min = 1.00, letter = "S", color = { 1.0, 0.5, 0.0 } },
    { min = 0.90, letter = "A", color = { 0.75, 0.35, 1.0 } },
    { min = 0.75, letter = "B", color = { 0.25, 0.6, 1.0 } },
    { min = 0.60, letter = "C", color = { 0.12, 1.0, 0.0 } },
    { min = 0,    letter = "D", color = { 0.6, 0.6, 0.6 } },
}

-- Icons shown under the frame on first use. Change in game by dragging spells
-- from your spellbook onto the frame, or with /lastcast icons add|remove.
local DEFAULT_ICONS = {
    "Flash Heal", "Heal", "Greater Heal", "Renew", "Prayer of Mending", "Holy Nova",
}
local ICON_SIZE, ICON_GAP = 32, 4

-- Achievements (per character), shown per category in the Achievements tab.
--   progress = function(c) return current, goal end  -> unlocks when current >= goal
--   secret   = true -> shown as "???" until unlocked
-- The others are unlocked by checks in the tracking code further down.
local ACH_CATEGORIES = {
    { key = "streak",   label = "Streaks" },
    { key = "fight",    label = "Fights" },
    { key = "lifetime", label = "Lifetime" },
    { key = "dungeon",  label = "Dungeons" },
    { key = "fun",      label = "Fun" },
}

local function Best(goal)  return function(c) return c.best, goal end end
local function Total(goal) return function(c) return c.totalVerses, goal end end
local function Flaw(goal)  return function(c) return c.flawless, goal end end
local function Row(goal)   return function(c) return c.bestFlawlessRow, goal end end

local ACHIEVEMENTS = {
    -- Streaks: verses in a row (best ever)
    { cat = "streak", id = "chant",    pts = 5,  name = "First Verse",    icon = "Spell_Holy_Heal",              desc = "5 verses in a row (Chant)", progress = Best(5) },
    { cat = "streak", id = "psalm",    pts = 5,  name = "Psalmist",       icon = "Spell_Holy_FlashHeal",         desc = "10 verses in a row (Psalm)", progress = Best(10) },
    { cat = "streak", id = "cantor",   pts = 10, name = "Cantor",         icon = "Spell_Holy_LesserHeal",        desc = "15 verses in a row", progress = Best(15) },
    { cat = "streak", id = "hymn",     pts = 10, name = "Hymnal",         icon = "Spell_Holy_Renew",             desc = "20 verses in a row (Hymn)", progress = Best(20) },
    { cat = "streak", id = "precentor",pts = 10, name = "Precentor",      icon = "Spell_Holy_HolyBolt",          desc = "25 verses in a row", progress = Best(25) },
    { cat = "streak", id = "choir",    pts = 15, name = "Choirmaster",    icon = "Spell_Holy_PrayerOfHealing02", desc = "35 verses in a row (Choir)", progress = Best(35) },
    { cat = "streak", id = "master",   pts = 25, name = "Litany Master",  icon = "Spell_Holy_GreaterHeal",       desc = "50 verses in a row (Litany Master)", progress = Best(50) },
    { cat = "streak", id = "grand",    pts = 25, name = "Grand Litany",   icon = "Spell_Holy_Restoration",       desc = "75 verses in a row", progress = Best(75) },
    { cat = "streak", id = "endless",  pts = 50, name = "Endless Litany", icon = "Spell_Holy_DivineSpirit",      desc = "100 verses in a row", progress = Best(100) },
    { cat = "streak", id = "eternal",  pts = 50, name = "Eternal Litany", icon = "Spell_Holy_PrayerOfSpirit",    desc = "150 verses in a row", progress = Best(150) },

    -- Fights
    { cat = "fight", id = "flawless",   pts = 10, name = "Flawless",       icon = "Spell_Holy_PowerWordShield", desc = "A fight of 10+ heals without a repeat" },
    { cat = "fight", id = "marathon",   pts = 15, name = "Marathon",       icon = "Spell_Holy_InnerFire",       desc = "A fight of 30+ heals without a repeat" },
    { cat = "fight", id = "ultra",      pts = 25, name = "Ultramarathon",  icon = "Spell_Holy_SealOfSacrifice", desc = "A fight of 60+ heals without a repeat" },
    { cat = "fight", id = "sermon",     pts = 15, name = "Long Sermon",    icon = "INV_Misc_Book_09",           desc = "A flawless fight lasting 3+ minutes" },
    { cat = "fight", id = "blessed",    pts = 10, name = "Blessed Kill",   icon = "Spell_Holy_SearingLight",    desc = "A boss fight without a repeat" },
    { cat = "fight", id = "holychoir",  pts = 25, name = "Holy Choir",     icon = "Spell_Holy_HolySmite",       desc = "10 boss fights without a repeat",
      progress = function(c) return c.flawlessBoss, 10 end },
    { cat = "fight", id = "hattrick",   pts = 10, name = "Hat Trick",      icon = "Spell_Holy_MagicalSentry",   desc = "3 flawless fights in a row", progress = Row(3) },
    { cat = "fight", id = "fivefold",   pts = 15, name = "Fivefold",       icon = "Spell_Holy_Heal02",    desc = "5 flawless fights in a row", progress = Row(5) },
    { cat = "fight", id = "unbroken",   pts = 25, name = "Unbroken Faith", icon = "Spell_Holy_BlessingOfProtection", desc = "10 flawless fights in a row", progress = Row(10) },
    { cat = "fight", id = "spotless",   pts = 10, name = "Spotless",       icon = "Spell_Holy_SealOfMight",    desc = "10 flawless fights", progress = Flaw(10) },
    { cat = "fight", id = "pristine",   pts = 15, name = "Pristine",       icon = "Spell_Holy_PureOfHeart",     desc = "25 flawless fights", progress = Flaw(25) },
    { cat = "fight", id = "immaculate", pts = 25, name = "Immaculate",     icon = "Spell_Holy_AuraOfLight",     desc = "50 flawless fights", progress = Flaw(50) },
    { cat = "fight", id = "sanctified", pts = 50, name = "Sanctified",     icon = "Spell_Holy_Excorcism",       desc = "100 flawless fights", progress = Flaw(100) },
    { cat = "fight", id = "rep5",       pts = 10, name = "Repertoire",     icon = "Spell_Holy_HolyNova",        desc = "Use 5 different heals in one fight" },
    { cat = "fight", id = "rep7",       pts = 15, name = "Full Hymnbook",  icon = "INV_Misc_Book_07",           desc = "Use 7 different heals in one fight" },

    -- Lifetime verses
    { cat = "lifetime", id = "devoted",  pts = 5,  name = "Devoted",       icon = "Spell_Holy_Restoration",      desc = "100 verses in total",    progress = Total(100) },
    { cat = "lifetime", id = "faithful", pts = 5,  name = "Faithful",      icon = "Spell_Holy_Renew",            desc = "250 verses in total",    progress = Total(250) },
    { cat = "lifetime", id = "pious",    pts = 10, name = "Pious",         icon = "Spell_Holy_HolyBolt",         desc = "500 verses in total",    progress = Total(500) },
    { cat = "lifetime", id = "zealot",   pts = 10, name = "Zealot",        icon = "Spell_Holy_PrayerOfSpirit",   desc = "1,000 verses in total",  progress = Total(1000) },
    { cat = "lifetime", id = "reverent", pts = 15, name = "Reverent",      icon = "Spell_Holy_DivineSpirit",     desc = "2,500 verses in total",  progress = Total(2500) },
    { cat = "lifetime", id = "exalted",  pts = 25, name = "Exalted",       icon = "Spell_Holy_InnerFire",        desc = "5,000 verses in total",  progress = Total(5000) },
    { cat = "lifetime", id = "saint",    pts = 50, name = "Saint",         icon = "Spell_Holy_Resurrection",     desc = "10,000 verses in total", progress = Total(10000) },
    { cat = "lifetime", id = "legend",   pts = 50, name = "Living Legend", icon = "Spell_Holy_LayOnHands",   desc = "25,000 verses in total", progress = Total(25000) },

    -- Dungeons & raids (a "run" = entering until leaving the instance)
    { cat = "dungeon", id = "cleanrun",   pts = 10, name = "Clean Run",           icon = "Spell_Holy_PrayerOfHealing", desc = "Any dungeon without a repeat (40+ heals)" },
    { cat = "dungeon", id = "d_brd",      pts = 15, name = "Depths of Devotion",  icon = "Spell_Fire_LavaSpawn",       desc = "Clean run: Blackrock Depths" },
    { cat = "dungeon", id = "d_brs",      pts = 15, name = "Spire Psalms",        icon = "Spell_Fire_FireArmor",       desc = "Clean run: Blackrock Spire (Lower or Upper)" },
    { cat = "dungeon", id = "d_scholo",   pts = 15, name = "Top of the Class",    icon = "INV_Misc_Book_06",           desc = "Clean run: Scholomance" },
    { cat = "dungeon", id = "d_strat",    pts = 15, name = "Light in Stratholme", icon = "Spell_Holy_SenseUndead",     desc = "Clean run: Stratholme (Living or Undead)" },
    { cat = "dungeon", id = "d_dm",       pts = 15, name = "Maul Hymns",          icon = "INV_Misc_Head_Dragon_Green", desc = "Clean run: Dire Maul (any wing)" },
    { cat = "dungeon", id = "d_blackmaw", pts = 15, name = "Into the Maw",        icon = "Spell_Shadow_ShadowWordPain",desc = "Clean run: Blackmaw Hold" },
    { cat = "dungeon", id = "d_shaper",   pts = 15, name = "Shaped by Light",     icon = "Spell_Nature_EarthBindTotem",desc = "Clean run: Shaper's Terrace" },
    { cat = "dungeon", id = "cleansweep", pts = 50, name = "Clean Sweep",         icon = "INV_Crown_01",         desc = "Clean runs in all 7 endgame dungeons",
      progress = function(c)
          local n = 0
          for _, id in ipairs({ "d_brd", "d_brs", "d_scholo", "d_strat", "d_dm", "d_blackmaw", "d_shaper" }) do
              if c.ach[id] then n = n + 1 end
          end
          return n, 7
      end },
    { cat = "dungeon", id = "r_barrow",   pts = 25, name = "Barrow Benediction",  icon = "Spell_Shadow_RaiseDead",     desc = "Barrow Deeps run: 100+ heals, 90%+ different" },
    { cat = "dungeon", id = "r_hyjal",    pts = 25, name = "Hymns of Hyjal",      icon = "Spell_Nature_Tranquility",   desc = "Hyjal Summit run: 100+ heals, 90%+ different" },
    { cat = "dungeon", id = "r_onyxia",   pts = 25, name = "Deep Breath",         icon = "INV_Misc_Head_Dragon_01",    desc = "Onyxia's Lair run: 100+ heals, 90%+ different" },

    -- Fun (some are secret until you find them)
    { cat = "fun", id = "rainbow",     pts = 10, name = "Rainbow",           icon = "Spell_Holy_HolyNova",       desc = "5 different heals in a row" },
    { cat = "fun", id = "speed",       pts = 10, name = "Speed Prayer",      icon = "Spell_Holy_FlashHeal",      desc = "10 verses within 20 seconds" },
    { cat = "fun", id = "encore",      pts = 25, name = "Encore!",           icon = "Spell_Holy_GreaterHeal",    desc = "Reach Litany Master twice in one session" },
    { cat = "fun", id = "pingpong",    pts = 10, name = "Ping Pong",         icon = "Spell_Holy_MindVision",          desc = "Alternate the same two heals 20 times in a row", secret = true },
    { cat = "fun", id = "record",      pts = 5,  name = "Broken Record",     icon = "INV_Misc_Note_01",          desc = "Cast the same heal 5 times in a row", secret = true },
    { cat = "fun", id = "soclose",     pts = 10, name = "So Close",          icon = "Spell_Shadow_SacrificialShield", desc = "Break a streak at exactly 49", secret = true },
    { cat = "fun", id = "heartbreak",  pts = 5,  name = "Heartbreaker",      icon = "INV_Misc_Bone_HumanSkull_01", desc = "Break a streak of 25 or more", secret = true },
    { cat = "fun", id = "comeback",    pts = 15, name = "Back in Tune",      icon = "Spell_Holy_Resurrection",   desc = "Break a 20+ streak, then reach Psalm again in the same fight", secret = true },
    { cat = "fun", id = "nightshift",  pts = 10, name = "Night Shift",       icon = "Spell_Shadow_Twilight",     desc = "Earn a verse between midnight and 5 AM", secret = true },
    { cat = "fun", id = "sunday",      pts = 15, name = "Sunday Service",    icon = "Spell_Holy_HolySmite",      desc = "A flawless boss fight on a Sunday", secret = true },
    { cat = "fun", id = "overachiever",pts = 25, name = "Overachiever",      icon = "Spell_Holy_SealOfWisdom",        desc = "Unlock 25 achievements",
      progress = function(c) local n = 0 for _ in pairs(c.ach) do n = n + 1 end return n, 25 end },
    { cat = "fun", id = "complete",    pts = 50, name = "Completionist",     icon = "Spell_Holy_DivineIntervention",        desc = "Unlock every achievement that isn't secret" },
}

-- Endgame dungeons by instance ID (from ForeverDungeonJournal), with English
-- instance names as a fallback. Wings share one instance, so one achievement each.
local DUNGEON_BY_INSTANCE = {
    [230] = "d_brd", [229] = "d_brs", [289] = "d_scholo", [329] = "d_strat",
    [429] = "d_dm", [2974] = "d_blackmaw", [3001] = "d_shaper",
}
local DUNGEON_BY_NAME = {
    ["blackrock depths"] = "d_brd", ["blackrock spire"] = "d_brs",
    ["lower blackrock spire"] = "d_brs", ["upper blackrock spire"] = "d_brs",
    ["scholomance"] = "d_scholo", ["stratholme"] = "d_strat", ["dire maul"] = "d_dm",
    ["blackmaw hold"] = "d_blackmaw", ["shaper's terrace"] = "d_shaper",
}
local RAID_BY_NAME = {
    ["barrow deeps"] = "r_barrow", ["hyjal summit"] = "r_hyjal", ["onyxia's lair"] = "r_onyxia",
}

local CLEAN_RUN_MIN_HEALS = 40
local RAID_MIN_HEALS = 100
local RAID_MIN_ACCURACY = 0.90
local ACH_SOUND = "LFG_REWARDS"
local TOAST_SECONDS = 4

local COLOR_GOOD    = { 0.2, 1.0, 0.2 }
local COLOR_BAD     = { 1.0, 0.15, 0.15 }

local db, cdb               -- account settings, per-character stats
local isPriest = false
local talentRank, talentMax -- nil = talent not found in the talent tree
local talentSource          -- where the talent was found (for /lastcast status)
local active = false

local lastHeal, lastIcon
local currentCastGUID
local streak = 0
local newBestPending = false
local fight -- stats for the current fight, nil out of combat
local encounterName -- name of the boss encounter in progress, if any

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100LastCast:|r " .. msg)
end

local function Hex(c)
    return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

-- Returns the index and entry of the rank for a streak.
local function GetRank(n)
    local idx = 1
    for i, r in ipairs(RANKS) do
        if n >= r.at then idx = i end
    end
    return idx, RANKS[idx]
end

local function GetGrade(accuracy)
    for _, g in ipairs(GRADES) do
        if accuracy >= g.min - 1e-9 then return g end
    end
    return GRADES[#GRADES]
end

-- Midnight engine: some values are "secret" in combat and can't be compared,
-- used as table keys or added up. We skip those instead of erroring.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

local function GetNameAndIcon(spellID)
    if not spellID or IsSecret(spellID) then return end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info then return info.name, info.iconID end
    elseif GetSpellInfo then
        local name, _, icon = GetSpellInfo(spellID)
        return name, icon
    end
end

local function IsHeal(name)
    if not name or IsSecret(name) then return false end
    if DEFAULT_HEALS[name] then return true end
    if db then
        if db.extraHeals[name] then return true end
        -- anything you put in your icon row counts as a heal too
        for _, n in ipairs(db.icons) do
            if n == name then return true end
        end
    end
    return false
end

local function PlaySoundKey(key)
    if db.sound and SOUNDKIT and SOUNDKIT[key] then
        PlaySound(SOUNDKIT[key])
    end
end

-- Forever 1.60 keeps talents in the Traits system (one tree per class, every
-- talent a node), not in the classic talent tabs. Same approach as ForeverAuras.
local function GetTraitConfigID()
    if C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup
        and C_SpecializationInfo.GetActiveSpecGroup then
        local id = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
        if id then return id end
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        return C_ClassTalents.GetActiveConfigID()
    end
end

local function GetSpellNameByID(spellID)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
    return (GetNameAndIcon(spellID))
end

-- Returns rank, maxRank if Litany of Light is in the trait tree, nil otherwise.
-- Errors (e.g. secret values in combat) are caught by the pcall in ScanTalent.
local function ScanTraitTree()
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo
        and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo) then return end
    local configID = GetTraitConfigID()
    if not configID then return end
    local config = C_Traits.GetConfigInfo(configID)
    if not config or not config.treeIDs then return end

    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local node = C_Traits.GetNodeInfo(configID, nodeID)
            if node and node.ID and node.ID ~= 0 and node.entryIDs then
                for _, entryID in ipairs(node.entryIDs) do
                    local entry = C_Traits.GetEntryInfo(configID, entryID)
                    local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
                    if def and def.spellID and GetSpellNameByID(def.spellID) == TALENT_NAME then
                        -- Forever reports points in several fields; take the highest.
                        local rank = math.max(node.ranksPurchased or 0, node.currentRank or 0, node.activeRank or 0)
                        return rank, node.maxRanks or 2
                    end
                end
            end
        end
    end
end

-- Classic talent tabs (fallback for other clients).
local function ScanClassicTalents()
    if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return end
    for tab = 1, GetNumTalentTabs() do
        for i = 1, GetNumTalents(tab) do
            local name, _, _, _, r, m = GetTalentInfo(tab, i)
            if name == TALENT_NAME then return r or 0, m or 2 end
        end
    end
end

-- Returns ok, rank, maxRank, source. ok = false means "couldn't read right now"
-- (keep the previous answer); rank = nil means the talent wasn't found.
local function ScanTalent()
    local okT, rank, maxRank = pcall(ScanTraitTree)
    if okT and rank then return true, rank, maxRank, "talent tree" end
    local okC, cRank, cMax = pcall(ScanClassicTalents)
    if okC and cRank then return true, cRank, cMax, "classic talents" end
    if not okT and not okC then return false end
    return true, nil, nil, nil
end

---------------------------------------------------------------------------
-- Style: flat, dark and minimal (Battle.net launcher palette, Inter font)
---------------------------------------------------------------------------

local FONT_DIR = "Interface\\AddOns\\LastCast\\Fonts\\"
local FONTS = {
    regular = FONT_DIR .. "Inter-Regular.ttf",
    medium  = FONT_DIR .. "Inter-Medium.ttf",
    bold    = FONT_DIR .. "Inter-SemiBold.ttf",
}
local WHITE = "Interface\\Buttons\\WHITE8X8"

local T = {
    bg        = { 0.086, 0.090, 0.110, 0.96 }, -- window background
    surface   = { 0.125, 0.133, 0.157, 1 },    -- cards, buttons
    surfaceHi = { 0.170, 0.180, 0.212, 1 },    -- hover
    border    = { 0.200, 0.212, 0.247, 1 },    -- 1px lines
    accent    = { 0.145, 0.470, 0.957, 1 },    -- Battle.net blue
    accentHi  = { 0.250, 0.560, 1.000, 1 },
    text      = { 0.950, 0.960, 0.980, 1 },
    muted     = { 0.550, 0.580, 0.630, 1 },
    faint     = { 0.360, 0.380, 0.420, 1 },
    good      = { 0.300, 0.850, 0.450, 1 },
    bad       = { 0.950, 0.320, 0.320, 1 },
    gold      = { 1.000, 0.800, 0.300, 1 },
}

local function C(c, a) return c[1], c[2], c[3], a or c[4] or 1 end

-- 1px flat backdrop (frame must be created with "BackdropTemplate").
local function Flat(f, bg, border)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(C(bg or T.surface))
    f:SetBackdropBorderColor(C(border or T.border))
end

-- Font string in Inter. weight = "regular" (default), "medium" or "bold".
-- Falls back to the game font if the font file can't be loaded.
local function Text(parent, size, color, weight, flags, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFontObject(GameFontHighlight)
    fs:SetFont(FONTS[weight or "regular"], size, flags or "")
    fs:SetTextColor(C(color or T.text))
    fs:SetWordWrap(false)
    return fs
end

-- Thin coloured bar on the left edge of a card.
local function AccentBar(f, color)
    local bar = f:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    bar:SetWidth(3)
    bar:SetColorTexture(C(color or T.accent))
    return bar
end

-- Flat button. style "ghost" (dark) or "primary" (blue).
-- :SetSelected(true) paints it blue (used for segments and category pills).
local function FlatButton(parent, label, w, h, onClick, style)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, h or 24)
    Flat(b)
    b.style = style or "ghost"
    b.label = Text(b, 11, T.text, "medium")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    function b:Paint()
        if self.style == "danger" then -- red text, dark red on hover
            self:SetBackdropColor(C(self.hover and { 0.30, 0.10, 0.11, 1 } or T.surface))
            self:SetBackdropBorderColor(C(self.hover and T.bad or T.border))
            self.label:SetTextColor(C(T.bad))
            return
        end
        local blue = self.style == "primary" or self.selected
        local bg = blue and (self.hover and T.accentHi or T.accent) or (self.hover and T.surfaceHi or T.surface)
        self:SetBackdropColor(C(bg))
        self:SetBackdropBorderColor(C(blue and bg or T.border))
        self.label:SetTextColor(C((blue or self.hover) and T.text or { 0.82, 0.84, 0.88 }))
    end
    function b:SetSelected(v) self.selected = v and true or false; self:Paint() end
    b.SetChecked = b.SetSelected
    b.LockHighlight = function(self) self:SetSelected(true) end
    b.UnlockHighlight = function(self) self:SetSelected(false) end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnMouseDown", function(self) self.label:SetPoint("CENTER", 0, -1) end)
    b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER", 0, 0) end)
    b:SetScript("OnClick", onClick)
    b:Paint()
    return b
end

-- Text tab with a blue underline when selected (like the launcher's top bar).
local function Tab(parent, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.label = Text(b, 11, T.muted, "bold")
    b.label:SetPoint("CENTER", 0, 1)
    b.label:SetText(label:upper())
    b:SetSize(b.label:GetStringWidth() + 24, 28)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetColorTexture(C(T.accent))
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT")
    b.line:SetPoint("BOTTOMRIGHT")
    function b:Paint()
        self.line:SetShown(self.selected)
        self.label:SetTextColor(C((self.selected or self.hover) and T.text or T.muted))
    end
    function b:SetSelected(v) self.selected = v and true or false; self:Paint() end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnClick", onClick)
    b:SetSelected(false)
    return b
end

-- Flat checkbox with a label: blue square with a white tick when on.
-- Has :SetChecked(v); calls onChange(newValue) when clicked.
local function Checkbox(parent, label, onChange)
    local b = CreateFrame("Button", nil, parent)
    b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.box:SetSize(14, 14)
    b.box:SetPoint("LEFT")
    Flat(b.box, T.surface, T.border)
    b.tick = Text(b.box, 11, { 1, 1, 1, 1 }, "bold")
    b.tick:SetPoint("CENTER", 0, 0)
    b.tick:SetText("✓")
    b.label = Text(b, 11, T.text)
    b.label:SetPoint("LEFT", b.box, "RIGHT", 8, 0)
    b.label:SetText(label)
    b:SetSize(14 + 8 + b.label:GetStringWidth() + 4, 20)
    function b:Paint()
        local on = self.checked
        self.box:SetBackdropColor(C(on and T.accent or T.surface))
        self.box:SetBackdropBorderColor(C(on and T.accent or (self.hover and T.accentHi or T.border)))
        self.tick:SetShown(on)
        self.label:SetTextColor(C(self.hover and T.text or { 0.86, 0.88, 0.91 }))
    end
    function b:SetChecked(v) self.checked = v and true or false; self:Paint() end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        onChange(self.checked)
    end)
    b:SetChecked(false)
    return b
end

-- Small uppercase grey section title.
local function SectionTitle(parent, text, x, y)
    local fs = Text(parent, 10, T.muted, "bold")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text:upper())
    return fs
end

-- Flat single-line text input with a grey placeholder.
local function Input(parent, w, h, placeholder)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(w, h or 24)
    Flat(e, T.surface, T.border)
    e:SetFontObject(GameFontHighlight)
    e:SetFont(FONTS.regular, 11, "")
    e:SetTextColor(C(T.text))
    e:SetTextInsets(8, 8, 0, 0)
    e:SetAutoFocus(false)
    if placeholder then
        e.hint = Text(e, 11, T.faint)
        e.hint:SetPoint("LEFT", 8, 0)
        e.hint:SetText(placeholder)
        e:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
    end
    e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(C(T.accent)) end)
    e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(C(T.border)) end)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

-- Flat tooltip in the same style (replaces GameTooltip for LastCast frames).
-- Same calls as GameTooltip: Tip:SetOwner(owner, anchor), Tip:AddLine(text,
-- color or r, g, b, wrap), Tip:Show(), Tip:Hide(). The first line is the title.
local Tip = CreateFrame("Frame", "LastCastTooltip", UIParent, "BackdropTemplate")
do
    local TIP_PAD, TIP_MAX_W = 10, 240
    local frameShow = Tip.Show
    Tip:SetFrameStrata("TOOLTIP")
    Tip:SetClampedToScreen(true)
    Flat(Tip, { 0.105, 0.112, 0.135, 0.98 }, T.border)
    Tip:Hide()
    Tip.lines, Tip.n = {}, 0

    function Tip:SetOwner(owner, anchor)
        self.owner, self.anchor, self.n = owner, anchor or "ANCHOR_TOP", 0
        for _, fs in ipairs(self.lines) do fs:Hide() end
    end

    function Tip:AddLine(text, r, g, b, wrap)
        self.n = self.n + 1
        local fs = self.lines[self.n]
        if not fs then
            fs = Text(self, 11, T.text)
            fs:SetJustifyH("LEFT")
            self.lines[self.n] = fs
        end
        local first = self.n == 1
        fs:SetFont(FONTS[first and "bold" or "regular"], first and 12 or 11, "")
        if type(r) == "table" then
            fs:SetTextColor(C(r))
        elseif r then
            fs:SetTextColor(r, g, b)
        else
            fs:SetTextColor(C(T.text))
        end
        fs:SetWordWrap(wrap and true or false)
        fs:SetWidth(0)
        fs:SetText(text)
        fs:Show()
    end

    function Tip:Show()
        if self.n == 0 or not self.owner then return end
        local w = 0
        for i = 1, self.n do
            local fs = self.lines[i]
            local sw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
            w = math.max(w, math.min(sw, TIP_MAX_W))
        end
        w = math.ceil(w)
        local y = -TIP_PAD
        for i = 1, self.n do
            local fs = self.lines[i]
            fs:ClearAllPoints()
            fs:SetWidth(w)
            fs:SetPoint("TOPLEFT", TIP_PAD, y)
            y = y - fs:GetStringHeight() - (i == 1 and 5 or 3)
        end
        self:SetSize(w + TIP_PAD * 2, -y - 3 + TIP_PAD)

        local o = self.owner
        self:ClearAllPoints()
        if self.anchor == "ANCHOR_RIGHT" then
            self:SetPoint("TOPLEFT", o, "TOPRIGHT", 6, 0)
        elseif self.anchor == "ANCHOR_SMART" then -- away from the screen edge (minimap button)
            local x = o:GetCenter() or 0
            if x > UIParent:GetWidth() / 2 then
                self:SetPoint("TOPRIGHT", o, "BOTTOMLEFT", -2, -2)
            else
                self:SetPoint("TOPLEFT", o, "BOTTOMRIGHT", 2, -2)
            end
        else
            self:SetPoint("BOTTOM", o, "TOP", 0, 6)
        end
        frameShow(self)
    end

    -- Never leave a tooltip behind when its owner disappears.
    Tip:SetScript("OnUpdate", function(self)
        if not (self.owner and self.owner:IsVisible()) then self:Hide() end
    end)
end

-- Small flat dialog with a link to copy (addons can't open a browser).
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local VERSION = (GetMeta and GetMeta("LastCast", "Version")) or ""
local REPO_URL = "https://github.com/shadowtje1990/LastCast"
local ISSUES_URL = REPO_URL .. "/issues"
local linkBox

local function ShowLink(heading, url)
    if not linkBox then
        local f = CreateFrame("Frame", "LastCastLink", UIParent, "BackdropTemplate")
        f:SetSize(380, 132)
        f:SetPoint("CENTER", 0, 140)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetFrameLevel(200)
        f:SetToplevel(true)
        Flat(f, { T.bg[1], T.bg[2], T.bg[3], 1 }, T.border)
        f:EnableMouse(true)
        tinsert(UISpecialFrames, "LastCastLink")

        f.title = Text(f, 13, T.text, "bold")
        f.title:SetPoint("TOPLEFT", 16, -14)
        f.hint = Text(f, 11, T.muted)
        f.hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
        f.hint:SetText("Press Ctrl+C to copy, then paste it in your browser.")

        f.edit = Input(f, 348, 24)
        f.edit:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", 0, -10)
        -- read-only: typing puts the link back
        f.edit:SetScript("OnTextChanged", function(self, user)
            if user and self:GetText() ~= f.url then
                self:SetText(f.url)
                self:HighlightText()
            end
        end)
        f.edit:SetScript("OnEditFocusGained", function(self)
            self:SetBackdropBorderColor(C(T.accent))
            self:HighlightText()
        end)
        f.edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
        f.edit:SetScript("OnEscapePressed", function() f:Hide() end)
        f.edit:SetScript("OnEnterPressed", function() f:Hide() end)
        f.edit:SetScript("OnKeyDown", function(_, key)
            if key == "C" and IsControlKeyDown() then
                C_Timer.After(0.1, function()
                    f:Hide()
                    Print("link copied.")
                end)
            end
        end)

        local close = FlatButton(f, "Close", 72, 24, function() f:Hide() end)
        close:SetPoint("BOTTOMRIGHT", -16, 14)
        linkBox = f
    end
    linkBox.url = url
    linkBox.title:SetText(heading)
    linkBox.edit:SetText(url)
    linkBox:Show()
    linkBox.edit:SetFocus()
    linkBox.edit:HighlightText()
end
---------------------------------------------------------------------------
-- Main frame
---------------------------------------------------------------------------

local frame = CreateFrame("Frame", "LastCastFrame", UIParent, "BackdropTemplate")
frame:SetSize(236, 48)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
Flat(frame, { 0.086, 0.090, 0.110, 0.92 }, T.border)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()

-- Left accent bar: rank colour, or green/red while casting.
local stateBar = AccentBar(frame, T.faint)

local icon = frame:CreateTexture(nil, "ARTWORK")
icon:SetSize(32, 32)
icon:SetPoint("LEFT", 12, 0)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")

-- Big streak number on the right, in its own frame so it can "pop".
local numFrame = CreateFrame("Frame", nil, frame)
numFrame:SetSize(44, 30)
numFrame:SetPoint("RIGHT", -12, 0)
local numText = Text(numFrame, 22, T.text, "bold")
numText:SetPoint("RIGHT")
numText:SetJustifyH("RIGHT")

-- Copy of the old number that shakes and drops away when a streak breaks.
local brokenFrame = CreateFrame("Frame", nil, frame)
brokenFrame:SetSize(44, 30)
brokenFrame:SetPoint("RIGHT", -12, 0)
brokenFrame:Hide()
local brokenText = Text(brokenFrame, 22, T.bad, "bold")
brokenText:SetPoint("RIGHT")

local nameText = Text(frame, 12, T.text, "bold")
nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
nameText:SetPoint("RIGHT", numFrame, "LEFT", -6, 0)
nameText:SetJustifyH("LEFT")

local rankText = Text(frame, 10, T.muted)
rankText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 1)
rankText:SetPoint("RIGHT", numFrame, "LEFT", -6, 0)
rankText:SetJustifyH("LEFT")

-- Soft flash over the frame on rank up (coloured per rank).
local flash = frame:CreateTexture(nil, "OVERLAY")
flash:SetPoint("TOPLEFT", 1, -1)
flash:SetPoint("BOTTOMRIGHT", -1, 1)
flash:SetColorTexture(1, 1, 1)
flash:SetBlendMode("ADD")
flash:SetAlpha(0)

-- Floating text above the frame ("Psalm!", "Hymn broken").
local floatFrame = CreateFrame("Frame", nil, frame)
floatFrame:SetSize(236, 24)
floatFrame:SetPoint("BOTTOM", frame, "TOP", 0, 2)
floatFrame:Hide()
local floatText = Text(floatFrame, 14, T.text, "bold", "OUTLINE")
floatText:SetPoint("CENTER")

-- Animations --------------------------------------------------------------

local popAnim = numFrame:CreateAnimationGroup()
do
    local grow = popAnim:CreateAnimation("Scale")
    grow:SetScale(1.5, 1.5)
    grow:SetOrigin("CENTER", 0, 0)
    grow:SetDuration(0.08)
    grow:SetOrder(1)
    local shrink = popAnim:CreateAnimation("Scale")
    shrink:SetScale(1 / 1.5, 1 / 1.5)
    shrink:SetOrigin("CENTER", 0, 0)
    shrink:SetDuration(0.15)
    shrink:SetOrder(2)
end

local breakAnim = brokenFrame:CreateAnimationGroup()
do
    local shakes = { 6, -12, 12, -6 }
    for i, dx in ipairs(shakes) do
        local t = breakAnim:CreateAnimation("Translation")
        t:SetOffset(dx, 0)
        t:SetDuration(0.04)
        t:SetOrder(i)
    end
    local drop = breakAnim:CreateAnimation("Translation")
    drop:SetOffset(0, -14)
    drop:SetDuration(0.5)
    drop:SetOrder(#shakes + 1)
    local fade = breakAnim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.5)
    fade:SetOrder(#shakes + 1)
    breakAnim:SetScript("OnFinished", function() brokenFrame:Hide() end)
end

local flashAnim = flash:CreateAnimationGroup()
do
    local fadeIn = flashAnim:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(0.3)
    fadeIn:SetDuration(0.1)
    fadeIn:SetOrder(1)
    local fadeOut = flashAnim:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(0.3)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(0.5)
    fadeOut:SetOrder(2)
end

local floatAnim = floatFrame:CreateAnimationGroup()
do
    local rise = floatAnim:CreateAnimation("Translation")
    rise:SetOffset(0, 24)
    rise:SetDuration(1.5)
    local fade = floatAnim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(0.7)
    fade:SetDuration(0.8)
    floatAnim:SetScript("OnFinished", function() floatFrame:Hide() end)
end

-- Accent bar shows the state; while casting the 1px border lights up too.
local function SetBorder(c, edge)
    stateBar:SetColorTexture(c[1], c[2], c[3], 1)
    if edge then
        frame:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    else
        frame:SetBackdropBorderColor(C(T.border))
    end
end

local function UpdateDisplay()
    nameText:SetText(lastHeal or "No heal yet")
    nameText:SetTextColor(C(lastHeal and T.text or T.muted))
    icon:SetTexture(lastIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
    icon:SetDesaturated(lastHeal == nil)

    local idx, rank = GetRank(streak)
    numText:SetText(streak)
    numText:SetTextColor(rank.color[1], rank.color[2], rank.color[3])
    local muted = Hex(T.muted)
    if rank.name then
        rankText:SetText(string.format("|cff%s%s|r |cff%s· best %d|r", Hex(rank.color), rank.name, muted, cdb.best))
    else
        local nextRank = RANKS[idx + 1]
        rankText:SetText(string.format("|cff%s%d to %s · best %d|r", muted, nextRank.at - streak, nextRank.name, cdb.best))
    end
end

local function SetCastState(state)
    if state == "good" then
        SetBorder(T.good, true)
    elseif state == "bad" then
        SetBorder(T.bad, true)
        rankText:SetText("|cff" .. Hex(T.bad) .. "Same heal · no mana|r")
        return
    else
        local _, rank = GetRank(streak)
        SetBorder(rank.color)
    end
    UpdateDisplay()
end

-- Sound + floating text + flash. Visuals respect the "Animations" setting.
local function Celebrate(text, color, sound, withFlash)
    PlaySoundKey(sound)
    if not db.animations then return end
    floatText:SetText(text)
    floatText:SetTextColor(color[1], color[2], color[3])
    floatAnim:Stop()
    floatFrame:Show()
    floatAnim:Play()
    if withFlash then
        flash:SetColorTexture(color[1], color[2], color[3])
        flashAnim:Stop()
        flashAnim:Play()
    end
end

---------------------------------------------------------------------------
-- End-of-fight summary banner
---------------------------------------------------------------------------

local summary = CreateFrame("Frame", "LastCastSummary", UIParent, "BackdropTemplate")
summary:SetSize(290, 62)
summary:SetPoint("BOTTOM", frame, "TOP", 0, 34)
summary:SetFrameStrata("HIGH")
summary:SetClampedToScreen(true)
Flat(summary, T.bg, T.border)
summary:EnableMouse(true)
summary:SetScript("OnMouseUp", function(self) self:Hide() end) -- click to dismiss
summary:Hide()

local sumBar = AccentBar(summary, T.accent) -- coloured by grade
local sumGrade = Text(summary, 26, T.text, "bold")
sumGrade:SetPoint("CENTER", summary, "LEFT", 30, 0)
local sumTitle = Text(summary, 12, T.text, "bold")
sumTitle:SetPoint("TOPLEFT", 56, -10)
local sumLine = Text(summary, 10, T.muted)
sumLine:SetPoint("TOPLEFT", sumTitle, "BOTTOMLEFT", 0, -4)
local sumExtra = Text(summary, 10, T.muted)
sumExtra:SetPoint("TOPLEFT", sumLine, "BOTTOMLEFT", 0, -3)

local summaryAnim = summary:CreateAnimationGroup()
do
    local fadeIn = summaryAnim:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.25)
    fadeIn:SetOrder(1)
    local fadeOut = summaryAnim:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetStartDelay(SUMMARY_SECONDS)
    fadeOut:SetDuration(0.6)
    fadeOut:SetOrder(2)
    summaryAnim:SetScript("OnFinished", function() summary:Hide() end)
end

summary:SetScript("OnEnter", function(self)
    Tip:SetOwner(self, "ANCHOR_TOP")
    Tip:AddLine("Fight summary")
    Tip:AddLine("Left-click: dismiss", T.muted)
    Tip:AddLine("Right-click: stop showing fight summaries", T.muted)
    Tip:Show()
end)
summary:SetScript("OnLeave", function() Tip:Hide() end)

local function ShowSummary(f, newBest)
    local transitions = f.verses + f.repeats
    local accuracy = f.verses / transitions
    local grade = GetGrade(accuracy)
    local flawless = f.repeats == 0

    sumGrade:SetText(grade.letter)
    sumGrade:SetTextColor(grade.color[1], grade.color[2], grade.color[3])
    sumBar:SetColorTexture(grade.color[1], grade.color[2], grade.color[3], 1)
    local title = f.boss or "Fight over"
    if flawless then title = title .. "  |cff" .. Hex(RANKS[#RANKS].color) .. "Flawless|r" end
    sumTitle:SetText(title)
    local secs = math.floor(f.duration or 0)
    sumLine:SetText(string.format("%d heals  ·  %d repeat%s  ·  best run %d  ·  %d:%02d",
        f.heals, f.repeats, f.repeats == 1 and "" or "s", f.longest, math.floor(secs / 60), secs % 60))

    if flawless then PlaySoundKey(FLAWLESS_SOUND) end
    if newBest then
        sumExtra:SetText(string.format("|cff%sNew best streak: %d|r", Hex(T.good), cdb.best))
    elseif flawless then
        sumExtra:SetText(string.format("Flawless fights: %d", cdb.flawless))
    else
        sumExtra:SetText(string.format("%d%% different heals", math.floor(accuracy * 100 + 0.5)))
    end

    summaryAnim:Stop()
    summary:Show()
    summaryAnim:Play()
end

frame:SetScript("OnDragStart", function(self)
    if not db.locked then self:StartMoving() end
end)

frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.point = { point, relPoint, x, y }
end)

---------------------------------------------------------------------------
-- Icon row: your chosen heals under the frame. The last heal is dimmed red,
-- the others glow green (casting one of those gives Litany mana).
---------------------------------------------------------------------------

local iconButtons = {}
local UpdateIcons, RefreshOptions, OpenOptions -- defined below

local function GetTextureByName(name)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(name) end
    if GetSpellTexture then return GetSpellTexture(name) end
end

local function FindIcon(name)
    local lower = name:lower()
    for i, n in ipairs(db.icons) do
        if n:lower() == lower then return i end
    end
end

local function AddIcon(name)
    name = GetNameAndIcon(name) or name -- fixes capitalisation for spells you know
    if FindIcon(name) then
        Print(name .. " is already in your icons.")
        return
    end
    table.insert(db.icons, name)
    UpdateIcons()
    RefreshOptions()
    Print("added " .. name .. " to your icons.")
end

local function RemoveIcon(name)
    local i = FindIcon(name)
    if not i then
        Print(name .. " is not in your icons.")
        return
    end
    Print("removed " .. db.icons[i] .. " from your icons.")
    table.remove(db.icons, i)
    UpdateIcons()
    RefreshOptions()
end

-- Drop a spell from your spellbook onto the frame or an icon to add it.
local function HandleCursorDrop()
    local kind, index, bookType, spellID = GetCursorInfo()
    if kind ~= "spell" then return end
    local name = spellID and GetNameAndIcon(spellID)
    if not name and index and GetSpellBookItemName then
        name = GetSpellBookItemName(index, bookType)
    end
    ClearCursor()
    if name then AddIcon(name) end
end

local function GetIconButton(i)
    local b = iconButtons[i]
    if b then return b end

    b = CreateFrame("Button", nil, frame, "BackdropTemplate")
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b:RegisterForClicks("RightButtonUp")
    -- 2px flat border: green = gives Litany mana, red = your last heal
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    b:SetBackdropColor(C(T.bg))
    b:SetBackdropBorderColor(C(T.border))

    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 2, -2)
    b.tex:SetPoint("BOTTOMRIGHT", -2, 2)
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.tint = b:CreateTexture(nil, "OVERLAY")
    b.tint:SetAllPoints(b.tex)
    b.tint:SetColorTexture(T.bad[1], T.bad[2], T.bad[3], 0.30)

    b:SetScript("OnClick", function(self)
        if IsShiftKeyDown() then
            RemoveIcon(self.spellName)
        else
            OpenOptions()
        end
    end)
    b:SetScript("OnReceiveDrag", HandleCursorDrop)
    b:SetScript("OnEnter", function(self)
        Tip:SetOwner(self, "ANCHOR_TOP")
        Tip:AddLine(self.spellName)
        Tip:AddLine("Right-click for settings", T.muted)
        Tip:AddLine("Shift + right-click to remove", T.muted)
        Tip:Show()
    end)
    b:SetScript("OnLeave", function() Tip:Hide() end)

    iconButtons[i] = b
    return b
end

function UpdateIcons()
    if not db then return end
    local shown = 0
    if db.showIcons then
        for _, name in ipairs(db.icons) do
            local tex = GetTextureByName(name)
            if tex then -- skip spells you haven't learned
                shown = shown + 1
                local b = GetIconButton(shown)
                b.spellName = name
                b.tex:SetTexture(tex)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", (shown - 1) * (ICON_SIZE + ICON_GAP), -4)

                local isLast = (lastHeal ~= nil and name == lastHeal)
                local lit = lastHeal ~= nil and not isLast
                b.tex:SetDesaturated(isLast)
                b.tex:SetAlpha(isLast and 0.6 or 1)
                b.tint:SetShown(isLast)
                b:SetBackdropBorderColor(C(isLast and T.bad or (lit and T.good or T.border)))
                b:Show()
            end
        end
    end
    for i = shown + 1, #iconButtons do iconButtons[i]:Hide() end
end

frame:SetScript("OnReceiveDrag", HandleCursorDrop)
frame:SetScript("OnMouseUp", function(_, button)
    if GetCursorInfo() then
        HandleCursorDrop()
    elseif button == "RightButton" then
        OpenOptions()
    end
end)
frame:SetScript("OnEnter", function(self)
    Tip:SetOwner(self, "ANCHOR_TOP")
    Tip:AddLine("LastCast")
    Tip:AddLine("Right-click for settings", T.muted)
    if not db.locked then Tip:AddLine("Drag to move", T.muted) end
    Tip:Show()
end)
frame:SetScript("OnLeave", function() Tip:Hide() end)

---------------------------------------------------------------------------
-- On / off / auto
---------------------------------------------------------------------------

local function ComputeActive()
    if not isPriest then return false end
    if db.mode == "on" then return true end
    if db.mode == "off" then return false end
    -- auto: show if you have the talent (or if we couldn't find it at all)
    return talentRank == nil or talentRank > 0
end

local function RefreshActive()
    local ok, rank, maxRank, source = ScanTalent()
    if ok then -- otherwise keep the last answer (data not readable right now)
        talentRank, talentMax, talentSource = rank, maxRank, source
    end
    active = ComputeActive()
    if active then
        SetCastState("neutral")
        frame:Show()
    else
        frame:Hide()
        currentCastGUID = nil
    end
    UpdateIcons()
    RefreshOptions()
end

---------------------------------------------------------------------------
-- Achievements: unlocking and pop-up toasts
---------------------------------------------------------------------------

local ACH_BY_ID = {}
for _, a in ipairs(ACHIEVEMENTS) do ACH_BY_ID[a.id] = a end

local toast = CreateFrame("Frame", "LastCastToast", UIParent, "BackdropTemplate")
toast:SetSize(310, 60)
toast:SetPoint("TOP", UIParent, "TOP", 0, -150)
toast:SetFrameStrata("HIGH")
Flat(toast, T.bg, T.border)
toast:EnableMouse(true)
toast:Hide()

AccentBar(toast, T.gold)
local toastIcon = toast:CreateTexture(nil, "ARTWORK")
toastIcon:SetSize(38, 38)
toastIcon:SetPoint("LEFT", 14, 0)
toastIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local toastTitle = Text(toast, 9, T.gold, "bold")
toastTitle:SetPoint("TOPLEFT", toastIcon, "TOPRIGHT", 12, 1)
local toastName = Text(toast, 13, T.text, "bold")
toastName:SetPoint("TOPLEFT", toastTitle, "BOTTOMLEFT", 0, -3)
local toastDesc = Text(toast, 10, T.muted)
toastDesc:SetPoint("TOPLEFT", toastName, "BOTTOMLEFT", 0, -3)

local toastQueue = {}
local ShowNextToast

local toastAnim = toast:CreateAnimationGroup()
do
    local fadeIn = toastAnim:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.25)
    fadeIn:SetOrder(1)
    local fadeOut = toastAnim:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetStartDelay(TOAST_SECONDS)
    fadeOut:SetDuration(0.6)
    fadeOut:SetOrder(2)
    toastAnim:SetScript("OnFinished", function()
        toast:Hide()
        ShowNextToast()
    end)
end

toast:SetScript("OnMouseUp", function()
    toastAnim:Stop()
    toast:Hide()
    ShowNextToast()
end)

function ShowNextToast()
    local a = table.remove(toastQueue, 1)
    if not a then return end
    toastIcon:SetTexture("Interface\\Icons\\" .. a.icon)
    toastTitle:SetText(string.format("%sACHIEVEMENT UNLOCKED  ·  +%d",
        a.secret and "SECRET " or "", a.pts))
    toastName:SetText(a.name)
    toastDesc:SetText(a.desc)
    PlaySoundKey(ACH_SOUND)
    toast:Show()
    toastAnim:Play()
end

local function CountUnlocked()
    local n, pts = 0, 0
    for _, a in ipairs(ACHIEVEMENTS) do
        if cdb.ach[a.id] then
            n = n + 1
            pts = pts + a.pts
        end
    end
    return n, pts
end

local CheckMeta -- defined below (needs Unlock)

-- silent = unlock without a pop-up (used at login for progress you already had)
local function Unlock(id, silent)
    if cdb.ach[id] or not ACH_BY_ID[id] then return end
    cdb.ach[id] = time()
    if not silent and db.toasts then
        table.insert(toastQueue, ACH_BY_ID[id])
        if not toast:IsShown() then ShowNextToast() end
    end
    CheckMeta(silent)
    RefreshOptions()
end

local function CheckProgress(silent)
    for _, a in ipairs(ACHIEVEMENTS) do
        if a.progress and not cdb.ach[a.id] then
            local cur, goal = a.progress(cdb)
            if cur >= goal then Unlock(a.id, silent) end
        end
    end
end

-- Completionist: every non-secret achievement except itself.
function CheckMeta(silent)
    if cdb.ach.complete then return end
    for _, a in ipairs(ACHIEVEMENTS) do
        if not a.secret and a.id ~= "complete" and not cdb.ach[a.id] then return end
    end
    Unlock("complete", silent)
end

-- Session-only state for the fun achievements.
local fun = {
    recent = {},      -- last 5 heal names (Rainbow)
    same = 1,         -- same heal cast in a row (Broken Record)
    prevHeal = nil,   -- the heal before lastHeal (Ping Pong)
    pingpong = 0,     -- verses alternating between the same two heals
    verseTimes = {},  -- times of the last 10 verses (Speed Prayer)
    masters = 0,      -- times Litany Master was reached this session (Encore!)
}

-- Called at combat end. Returns true if the fight was long enough to count.
local function EvaluateFight(f)
    if f.heals < SUMMARY_MIN_HEALS or (f.verses + f.repeats) == 0 then return false end
    local flawless = f.repeats == 0
    local duration = GetTime() - f.start
    if flawless then
        cdb.flawless = cdb.flawless + 1
        cdb.flawlessRow = cdb.flawlessRow + 1
        if cdb.flawlessRow > cdb.bestFlawlessRow then cdb.bestFlawlessRow = cdb.flawlessRow end
        if f.heals >= 10 then Unlock("flawless") end
        if f.heals >= 30 then Unlock("marathon") end
        if f.heals >= 60 then Unlock("ultra") end
        if duration >= 180 and f.heals >= 10 then Unlock("sermon") end
        if f.boss then
            cdb.flawlessBoss = cdb.flawlessBoss + 1
            Unlock("blessed")
            if date("*t").wday == 1 then Unlock("sunday") end
        end
    else
        cdb.flawlessRow = 0
    end
    local distinct = 0
    for _ in pairs(f.spells) do distinct = distinct + 1 end
    if distinct >= 5 then Unlock("rep5") end
    if distinct >= 7 then Unlock("rep7") end
    CheckProgress()
    return true
end

-- Runs: from entering a dungeon or raid until you leave it. Saved per
-- character, so a /reload or disconnect doesn't reset it.
local function NormalizeName(name)
    if type(name) ~= "string" then return nil end
    return (name:lower():gsub("\226\128\153", "'")) -- curly apostrophe -> '
end

local function FinishRun(run)
    local transitions = (run.verses or 0) + run.repeats
    if run.raid then
        local id = RAID_BY_NAME[run.name or ""]
        if id and run.heals >= RAID_MIN_HEALS and transitions > 0
            and (run.verses or 0) / transitions >= RAID_MIN_ACCURACY then
            Unlock(id)
        end
    elseif run.heals >= CLEAN_RUN_MIN_HEALS and run.repeats == 0 then
        Unlock("cleanrun")
        local id = DUNGEON_BY_INSTANCE[run.id] or DUNGEON_BY_NAME[run.name or ""]
        if id then Unlock(id) end
        CheckProgress() -- Clean Sweep
    end
end

local function CheckInstanceRun()
    local inInstance, instanceType = IsInInstance()
    local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    if IsSecret(inInstance) or IsSecret(instanceType) or IsSecret(instanceID) or IsSecret(name) then return end
    local run = cdb.run
    if inInstance and (instanceType == "party" or instanceType == "raid") then
        if run and run.id == instanceID then return end -- same run
        if run then FinishRun(run) end
        cdb.run = { id = instanceID, name = NormalizeName(name), raid = (instanceType == "raid"),
                    heals = 0, verses = 0, repeats = 0 }
    elseif run then
        FinishRun(run)
        cdb.run = nil
    end
end

---------------------------------------------------------------------------
-- Tracking
---------------------------------------------------------------------------

local function OnVerse(name)
    local oldIdx = GetRank(streak)
    streak = streak + 1
    cdb.totalVerses = cdb.totalVerses + 1
    if fight then
        fight.verses = fight.verses + 1
        fight.run = fight.run + 1
        if fight.run > fight.longest then fight.longest = fight.run end
        if fight.heartbroken and streak >= 10 then Unlock("comeback") end
    end
    if cdb.run then cdb.run.verses = (cdb.run.verses or 0) + 1 end
    if streak > cdb.best then
        cdb.best = streak
        newBestPending = true
    end

    -- fun checks
    local hour = date("*t").hour
    if hour < 5 then Unlock("nightshift") end

    if name == fun.prevHeal then
        fun.pingpong = fun.pingpong + 1
        if fun.pingpong >= 20 then Unlock("pingpong") end
    else
        fun.pingpong = 1
    end

    local now = GetTime()
    table.insert(fun.verseTimes, now)
    if #fun.verseTimes > 10 then table.remove(fun.verseTimes, 1) end
    if #fun.verseTimes == 10 and now - fun.verseTimes[1] <= 20 then Unlock("speed") end

    if streak == 50 then
        fun.masters = fun.masters + 1
        if fun.masters >= 2 then Unlock("encore") end
    end

    CheckProgress()

    local newIdx, rank = GetRank(streak)
    if newIdx > oldIdx then
        Celebrate(rank.name .. "!", rank.color, rank.sound, true)
    elseif newIdx == #RANKS and streak > rank.at and (streak - rank.at) % MASTER_MILESTONE == 0 then
        Celebrate(streak .. " verses!", rank.color, rank.sound, true)
    end
    if db.animations then
        popAnim:Stop()
        popAnim:Play()
    end
end

local function OnRepeat()
    if fight then
        fight.repeats = fight.repeats + 1
        fight.run = 0
        if streak >= 20 then fight.heartbroken = true end
    end
    if cdb.run then cdb.run.repeats = cdb.run.repeats + 1 end
    if streak == 49 then Unlock("soclose") end
    if streak >= 25 then Unlock("heartbreak") end
    fun.pingpong = 0

    local _, rank = GetRank(streak)
    if streak > 0 and db.animations then
        brokenText:SetText(streak)
        breakAnim:Stop()
        brokenFrame:Show()
        breakAnim:Play()
    end
    if rank.name then
        Celebrate(rank.name .. " broken", COLOR_BAD, BREAK_SOUND, false)
    end
    streak = 0
end

local function OnHealSucceeded(name, iconID)
    if fight then
        fight.heals = fight.heals + 1
        fight.spells[name] = true
    end
    if cdb.run then cdb.run.heals = cdb.run.heals + 1 end

    -- Broken Record: same heal again and again
    if name == lastHeal then
        fun.same = fun.same + 1
        if fun.same >= 5 then Unlock("record") end
    else
        fun.same = 1
    end

    -- Rainbow: the last 5 heals are all different spells
    table.insert(fun.recent, name)
    if #fun.recent > 5 then table.remove(fun.recent, 1) end
    if #fun.recent == 5 then
        local seen, distinct = {}, 0
        for _, n in ipairs(fun.recent) do
            if not seen[n] then seen[n] = true; distinct = distinct + 1 end
        end
        if distinct == 5 then Unlock("rainbow") end
    end

    if lastHeal then
        if name ~= lastHeal then OnVerse(name) else OnRepeat() end
    end
    fun.prevHeal = lastHeal
    lastHeal, lastIcon = name, iconID
    UpdateDisplay()
    UpdateIcons()
    RefreshOptions()
end

---------------------------------------------------------------------------
-- Settings actions (shared by the settings window and slash commands)
---------------------------------------------------------------------------

local function SetMode(mode)
    db.mode = mode
    RefreshActive()
end

local function SetShowIcons(v)
    db.showIcons = v
    UpdateIcons()
    RefreshOptions()
end

local function SetSound(v)
    db.sound = v
    RefreshOptions()
end

local function SetLocked(v)
    db.locked = v
    RefreshOptions()
end

local function SetAnimations(v)
    db.animations = v
    RefreshOptions()
end

local function SetSummary(v)
    db.summary = v
    if not v then summary:Hide() end
    RefreshOptions()
end

local function SetSummaryLongOnly(v)
    db.summaryLongOnly = v
    RefreshOptions()
end

local function SetToasts(v)
    db.toasts = v
    if not v then
        wipe(toastQueue)
        toastAnim:Stop()
        toast:Hide()
    end
    RefreshOptions()
end

-- Right-click on the fight summary turns summaries off.
summary:SetScript("OnMouseUp", function(self, button)
    self:Hide()
    if button == "RightButton" then
        SetSummary(false)
        Print("fight summaries turned off. Turn them back on with /lastcast summary on or in the settings.")
    end
end)

local function ResetIconRow(toDefault)
    wipe(db.icons)
    if toDefault then
        for i, n in ipairs(DEFAULT_ICONS) do db.icons[i] = n end
    end
    UpdateIcons()
    RefreshOptions()
end

local function ResetStats(all)
    streak = 0
    lastHeal, lastIcon = nil, nil
    if all then cdb.best, cdb.flawless, cdb.flawlessRow = 0, 0, 0 end
    UpdateDisplay()
    UpdateIcons()
    RefreshOptions()
end

-- All progress for this character: stats, records and every achievement.
local function ResetProgress()
    streak = 0
    lastHeal, lastIcon = nil, nil
    cdb.best, cdb.flawless, cdb.flawlessRow, cdb.bestFlawlessRow = 0, 0, 0, 0
    cdb.totalVerses, cdb.flawlessBoss = 0, 0
    wipe(cdb.ach)
    cdb.run = nil
    fun.recent, fun.verseTimes = {}, {}
    fun.same, fun.pingpong, fun.masters, fun.prevHeal = 1, 0, 0, nil
    wipe(toastQueue)
    toastAnim:Stop()
    toast:Hide()
    summary:Hide()
    UpdateDisplay()
    UpdateIcons()
    RefreshOptions()
end

-- Everything: progress plus all settings (account-wide). Fresh defaults are
-- created when the UI reloads.
local function ResetEverything()
    LastCastDB = nil
    LastCastCharDB = nil
    ReloadUI()
end

StaticPopupDialogs["LASTCAST_RESET"] = {
    text = "What do you want to reset?\n\n|cffffd100Progress|r: best streak, stats and all achievements for this character.\n\n|cffffd100Everything|r: progress plus all LastCast settings, icon row and frame position (reloads your UI).",
    button1 = "Progress",
    button3 = "Everything",
    button2 = CANCEL,
    OnAccept = function()
        ResetProgress()
        Print("progress and achievements reset.")
    end,
    OnAlt = function() ResetEverything() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function TalentText()
    if talentRank == nil then
        return "Litany of Light: not found (treated as learned)"
    end
    return string.format("Litany of Light: rank %d/%d", talentRank, talentMax or 0)
end

local LDBIcon -- minimap button library, set up in SetupMinimap

local function SetShowMinimap(v)
    db.minimap.hide = not v
    if LDBIcon then
        if v then LDBIcon:Show("LastCast") else LDBIcon:Hide("LastCast") end
    end
    RefreshOptions()
end

local function MoveIcon(from, to)
    if not from or not to or from == to then return end
    local name = table.remove(db.icons, from)
    table.insert(db.icons, to, name)
    UpdateIcons()
    RefreshOptions()
end

---------------------------------------------------------------------------
-- Settings window (/lastcast, or right-click the frame)
---------------------------------------------------------------------------

local opt
local W = { iconBtns = {} }

-- Blizzard-style button, only used on the Options > AddOns entry.
local function Btn(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local PAD = 16           -- inner padding of the window
local WIN_W = 420
local CONTENT_W = WIN_W - PAD * 2
local HEADER_H = 65      -- title + tabs
local ICON_STEP = 36     -- icon size + gap in the icon box
W.iconsPerRow = math.floor((CONTENT_W - 10) / ICON_STEP)

-- Drag-to-reorder: a ghost icon follows the cursor while you drag.
local dragGhost, dragFromIndex

local function GetDragGhost()
    if dragGhost then return dragGhost end
    dragGhost = CreateFrame("Frame", nil, UIParent)
    dragGhost:SetSize(32, 32)
    dragGhost:SetFrameStrata("TOOLTIP")
    dragGhost:SetAlpha(0.8)
    dragGhost.tex = dragGhost:CreateTexture(nil, "ARTWORK")
    dragGhost.tex:SetAllPoints()
    dragGhost.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    dragGhost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end)
    dragGhost:Hide()
    return dragGhost
end

local function GetOptIcon(i)
    local b = W.iconBtns[i]
    if b then return b end
    b = CreateFrame("Button", nil, W.drop, "BackdropTemplate")
    b:SetSize(34, 34)
    Flat(b, T.surface, T.border)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 1, -1)
    b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(self, button)
        if GetCursorInfo() then
            HandleCursorDrop()
        elseif button == "RightButton" then
            RemoveIcon(self.spellName)
        end
    end)
    b:SetScript("OnDragStart", function(self)
        if GetCursorInfo() then return end
        dragFromIndex = self.index
        local g = GetDragGhost()
        g.tex:SetTexture(self.tex:GetTexture())
        g:Show()
        self:SetAlpha(0.3)
        Tip:Hide()
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetAlpha(1)
        if dragGhost then dragGhost:Hide() end
        local target
        for idx, other in ipairs(W.iconBtns) do
            if other:IsShown() and other:IsMouseOver() then
                target = idx
                break
            end
        end
        -- dropped on empty space in the box: move to the end
        if not target and W.drop:IsMouseOver() then target = #db.icons end
        MoveIcon(dragFromIndex, target)
        dragFromIndex = nil
    end)
    b:SetScript("OnReceiveDrag", HandleCursorDrop)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(C(T.accent))
        if dragFromIndex then return end
        Tip:SetOwner(self, "ANCHOR_TOP")
        Tip:AddLine(self.spellName)
        if not self.known then Tip:AddLine("Not learned yet - hidden from the row", T.bad) end
        Tip:AddLine("Drag to change the order", T.muted)
        Tip:AddLine("Right-click to remove", T.muted)
        Tip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(C(T.border))
        Tip:Hide()
    end)
    W.iconBtns[i] = b
    return b
end


local function BuildOptions()
    opt = CreateFrame("Frame", "LastCastOptions", UIParent, "BackdropTemplate")
    opt:SetSize(WIN_W, 440)
    opt:SetPoint("CENTER")
    opt:SetFrameStrata("FULLSCREEN_DIALOG")
    Flat(opt, { T.bg[1], T.bg[2], T.bg[3], 1 }, T.border) -- opaque: no nameplates showing through
    opt:SetClampedToScreen(true)
    opt:SetMovable(true)
    opt:EnableMouse(true)
    opt:RegisterForDrag("LeftButton")
    opt:SetScript("OnDragStart", opt.StartMoving)
    opt:SetScript("OnDragStop", opt.StopMovingOrSizing)
    opt:SetScript("OnShow", function() RefreshOptions() end)
    opt:Hide()
    tinsert(UISpecialFrames, "LastCastOptions") -- Esc closes it

    -- Header: icon, name, subtitle, close
    local logo = opt:CreateTexture(nil, "ARTWORK")
    logo:SetSize(24, 24)
    logo:SetPoint("TOPLEFT", PAD - 2, -9)
    logo:SetTexture(LOGO)

    local title = Text(opt, 14, T.text, "bold")
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    title:SetText("LastCast")
    local sub = Text(opt, 10, T.muted)
    sub:SetPoint("LEFT", title, "RIGHT", 8, -1)
    sub:SetText("Litany of Light helper")
    if VERSION ~= "" then
        local ver = Text(opt, 10, T.faint)
        ver:SetPoint("LEFT", sub, "RIGHT", 8, 0)
        ver:SetText("v" .. VERSION)
    end

    local close = CreateFrame("Button", nil, opt)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    close.label = Text(close, 16, T.muted, "medium")
    close.label:SetPoint("CENTER")
    close.label:SetText("×")
    close:SetScript("OnEnter", function(self) self.label:SetTextColor(C(T.text)) end)
    close:SetScript("OnLeave", function(self) self.label:SetTextColor(C(T.muted)) end)
    close:SetScript("OnClick", function() opt:Hide() end)

    -- Tabs with a divider line underneath
    local pages, tabs = {}, {}
    local function SelectTab(key)
        for k, p in pairs(pages) do p:SetShown(k == key) end
        for k, t in pairs(tabs) do t:SetSelected(k == key) end
        W.tab = key
        RefreshOptions()
    end
    tabs.settings = Tab(opt, "Settings", function() SelectTab("settings") end)
    tabs.settings:SetPoint("TOPLEFT", PAD - 12, -36)
    tabs.ach = Tab(opt, "Achievements", function() SelectTab("ach") end)
    tabs.ach:SetPoint("LEFT", tabs.settings, "RIGHT", 0, 0)

    local divider = opt:CreateTexture(nil, "BORDER")
    divider:SetColorTexture(C(T.border))
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 1, -(HEADER_H - 1))
    divider:SetPoint("TOPRIGHT", -1, -(HEADER_H - 1))

    for _, key in ipairs({ "settings", "ach" }) do
        local p = CreateFrame("Frame", nil, opt)
        p:SetPoint("TOPLEFT", 0, -HEADER_H)
        p:SetPoint("BOTTOMRIGHT")
        pages[key] = p
    end

    ---------------------------------------------------------------- Settings
    local P = pages.settings
    local COL2 = PAD + math.floor(CONTENT_W / 2)

    SectionTitle(P, "When to show", PAD, -14)
    local segW = math.floor(CONTENT_W / 3)
    W.modeAuto = FlatButton(P, "Auto (with talent)", segW + 1, 24, function() SetMode("auto") end)
    W.modeAuto:SetPoint("TOPLEFT", PAD, -30)
    W.modeOn = FlatButton(P, "Always", segW + 1, 24, function() SetMode("on") end)
    W.modeOn:SetPoint("LEFT", W.modeAuto, "RIGHT", -1, 0)
    W.modeOff = FlatButton(P, "Never", CONTENT_W - segW * 2, 24, function() SetMode("off") end)
    W.modeOff:SetPoint("LEFT", W.modeOn, "RIGHT", -1, 0)
    W.talent = Text(P, 10, T.muted)
    W.talent:SetPoint("TOPLEFT", PAD, -62)

    SectionTitle(P, "Display", PAD, -84)
    local function Place(widget, col, rowIdx)
        widget:SetPoint("TOPLEFT", col == 1 and PAD or COL2, -100 - (rowIdx - 1) * 22)
        return widget
    end
    W.icons       = Place(Checkbox(P, "Icon row", SetShowIcons), 1, 1)
    W.sound       = Place(Checkbox(P, "Sounds", SetSound), 2, 1)
    W.anim        = Place(Checkbox(P, "Animations", SetAnimations), 1, 2)
    W.summary     = Place(Checkbox(P, "Fight summary", SetSummary), 2, 2)
    W.lock        = Place(Checkbox(P, "Lock frame", SetLocked), 1, 3)
    W.summaryLong = Place(Checkbox(P, "Only long / boss fights", SetSummaryLongOnly), 2, 3)
    W.minimap     = Place(Checkbox(P, "Minimap button", SetShowMinimap), 1, 4)
    W.toasts      = Place(Checkbox(P, "Achievement pop-ups", SetToasts), 2, 4)

    SectionTitle(P, "Icon row", PAD, -196)
    local hint = Text(P, 10, T.faint)
    hint:SetPoint("TOPRIGHT", -PAD, -196)
    hint:SetText("Drag in from spellbook  ·  drag to reorder  ·  right-click to remove")

    W.drop = CreateFrame("Frame", nil, P, "BackdropTemplate")
    W.drop:SetSize(CONTENT_W, ICON_STEP + 10)
    W.drop:SetPoint("TOPLEFT", PAD, -212)
    Flat(W.drop, { 0.07, 0.074, 0.09, 1 }, T.border)
    W.drop:EnableMouse(true)
    W.drop:SetScript("OnReceiveDrag", HandleCursorDrop)
    W.drop:SetScript("OnMouseUp", function()
        if GetCursorInfo() then HandleCursorDrop() end
    end)
    W.dropEmpty = Text(W.drop, 11, T.faint)
    W.dropEmpty:SetPoint("CENTER")
    W.dropEmpty:SetText("Drop spells here")

    W.edit = Input(P, 170, 24, "Spell name")
    W.edit:SetPoint("TOPLEFT", W.drop, "BOTTOMLEFT", 0, -8)
    local function AddFromEdit()
        local text = W.edit:GetText():match("^%s*(.-)%s*$")
        if text ~= "" then AddIcon(text) end
        W.edit:SetText("")
        W.edit:ClearFocus()
    end
    W.edit:SetScript("OnEnterPressed", AddFromEdit)

    local addBtn = FlatButton(P, "Add", 56, 24, AddFromEdit, "primary")
    addBtn:SetPoint("LEFT", W.edit, "RIGHT", 6, 0)
    local clearBtn = FlatButton(P, "Clear", 64, 24, function() ResetIconRow(false) end)
    clearBtn:SetPoint("TOPRIGHT", W.drop, "BOTTOMRIGHT", 0, -8)
    local defBtn = FlatButton(P, "Default", 76, 24, function() ResetIconRow(true) end)
    defBtn:SetPoint("RIGHT", clearBtn, "LEFT", -6, 0)

    local statsTitle = SectionTitle(P, "Stats", PAD, 0)
    statsTitle:ClearAllPoints()
    statsTitle:SetPoint("TOPLEFT", W.edit, "BOTTOMLEFT", 0, -18)

    local statsRow = CreateFrame("Frame", nil, P)
    statsRow:SetSize(CONTENT_W, 24)
    statsRow:SetPoint("TOPLEFT", statsTitle, "BOTTOMLEFT", 0, -6)
    W.stats = Text(statsRow, 11, T.text)
    W.stats:SetPoint("LEFT")
    W.stats:SetJustifyH("LEFT")
    local resetAll = FlatButton(statsRow, "Reset…", 84, 24, function() StaticPopup_Show("LASTCAST_RESET") end, "danger")
    resetAll:SetPoint("RIGHT")
    local resetSession = FlatButton(statsRow, "Reset streak", 92, 24, function() ResetStats(false) end)
    resetSession:SetPoint("RIGHT", resetAll, "LEFT", -6, 0)

    -- Footer: links to the GitHub page and the issue tracker
    local footLine = P:CreateTexture(nil, "BORDER")
    footLine:SetColorTexture(C(T.border))
    footLine:SetHeight(1)
    footLine:SetPoint("TOPLEFT", statsRow, "BOTTOMLEFT", 0, -14)
    footLine:SetPoint("TOPRIGHT", statsRow, "BOTTOMRIGHT", 0, -14)

    local function FootLink(label, onClick, tip)
        local b = CreateFrame("Button", nil, P)
        b.label = Text(b, 11, T.muted, "medium")
        b.label:SetPoint("LEFT")
        b.label:SetText(label)
        b:SetSize(b.label:GetStringWidth() + 2, 18)
        b:SetScript("OnEnter", function(self)
            self.label:SetTextColor(C(T.accentHi))
            Tip:SetOwner(self, "ANCHOR_TOP")
            Tip:AddLine(label)
            Tip:AddLine(tip, T.muted)
            Tip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            self.label:SetTextColor(C(T.muted))
            Tip:Hide()
        end)
        b:SetScript("OnClick", onClick)
        return b
    end
    local issueLink = FootLink("Report an issue", function() ShowLink("Report an issue", ISSUES_URL) end,
        "Found a bug or have an idea? Get the link to the issue tracker.")
    issueLink:SetPoint("TOPRIGHT", footLine, "BOTTOMRIGHT", 0, -9)
    local repoLink = FootLink("GitHub", function() ShowLink("LastCast on GitHub", REPO_URL) end,
        "Get the link to the LastCast page: downloads, updates and source.")
    repoLink:SetPoint("RIGHT", issueLink, "LEFT", -16, 0)

    -- settings page height: everything above + footer + 12px bottom padding
    W.settingsH = HEADER_H + 212 + (ICON_STEP + 10) + 8 + 24 + 18 + 10 + 6 + 24 + 14 + 1 + 9 + 18 + 12

    ------------------------------------------------------------ Achievements
    local A = pages.ach

    -- category pills
    W.achCat = W.achCat or "streak"
    W.catBtns = {}
    local pillW = math.floor((CONTENT_W - 4 * 6) / #ACH_CATEGORIES)
    for i, c in ipairs(ACH_CATEGORIES) do
        local b = FlatButton(A, c.label, pillW, 24, function()
            W.achCat = c.key
            RefreshOptions()
        end)
        b:SetPoint("TOPLEFT", PAD + (i - 1) * (pillW + 6), -12)
        W.catBtns[c.key] = b
    end

    W.achCount = Text(A, 12, T.text, "bold")
    W.achCount:SetPoint("TOPLEFT", PAD, -46)
    W.achTotal = Text(A, 10, T.muted)
    W.achTotal:SetPoint("TOPRIGHT", -PAD, -47)

    -- rows (reused for every category; the biggest has 15)
    local maxRows = 0
    for _, c in ipairs(ACH_CATEGORIES) do
        local n = 0
        for _, a in ipairs(ACHIEVEMENTS) do if a.cat == c.key then n = n + 1 end end
        if n > maxRows then maxRows = n end
    end

    local ROW_H, ROW_STEP, ROWS_TOP = 22, 24, 64
    W.achRows = {}
    for i = 1, maxRows do
        local row = CreateFrame("Frame", nil, A, "BackdropTemplate")
        row:SetSize(CONTENT_W, ROW_H)
        row:SetPoint("TOPLEFT", PAD, -ROWS_TOP - (i - 1) * ROW_STEP)
        Flat(row, T.surface, T.surface)
        row:EnableMouse(true)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", 3, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        row.right = Text(row, 10, T.muted)
        row.right:SetPoint("RIGHT", -8, 0)
        row.right:SetJustifyH("RIGHT")

        row.name = Text(row, 11, T.text, "medium")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)

        row.desc = Text(row, 10, T.muted)
        row.desc:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
        row.desc:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
        row.desc:SetJustifyH("LEFT")

        -- thin progress line along the bottom
        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetPoint("BOTTOMLEFT", 1, 1)
        row.bar:SetHeight(2)
        row.bar:SetColorTexture(C(T.accent))

        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(C(T.surfaceHi))
            self:SetBackdropBorderColor(C(T.surfaceHi))
            local a = self.ach
            if not a then return end
            local when = cdb.ach[a.id]
            Tip:SetOwner(self, "ANCHOR_RIGHT")
            if a.secret and not when then
                Tip:AddLine("Secret achievement")
                Tip:AddLine("Keep healing to discover it.", T.muted, nil, nil, true)
            else
                Tip:AddLine(a.name)
                Tip:AddLine(a.desc, T.muted, nil, nil, true)
            end
            Tip:AddLine(a.pts .. " points", T.gold)
            if when then
                Tip:AddLine("Unlocked " .. date("%d %b %Y", when), T.good)
            elseif a.progress and not a.secret then
                local cur, goal = a.progress(cdb)
                Tip:AddLine(string.format("Progress: %d / %d", math.min(cur, goal), goal), T.muted)
            end
            Tip:Show()
        end)
        row:SetScript("OnLeave", function(self)
            self:SetBackdropColor(C(T.surface))
            self:SetBackdropBorderColor(C(T.surface))
            Tip:Hide()
        end)
        W.achRows[i] = row
    end
    W.achH = HEADER_H + ROWS_TOP + (maxRows - 1) * ROW_STEP + ROW_H + 14

    W.selectTab = SelectTab
    SelectTab("settings")
end

local function RefreshAchievements()
    for key, b in pairs(W.catBtns) do b:SetSelected(key == W.achCat) end

    local shown, catDone, catTotal, catLabel = 0, 0, 0, ""
    for _, c in ipairs(ACH_CATEGORIES) do
        if c.key == W.achCat then catLabel = c.label end
    end

    for _, a in ipairs(ACHIEVEMENTS) do
        if a.cat == W.achCat then
            shown = shown + 1
            catTotal = catTotal + 1
            local row = W.achRows[shown]
            local when = cdb.ach[a.id]
            local hidden = a.secret and not when
            row.ach = a
            if when then catDone = catDone + 1 end

            row.icon:SetTexture(hidden and "Interface\\Icons\\INV_Misc_QuestionMark" or ("Interface\\Icons\\" .. a.icon))
            row.icon:SetDesaturated(not when)
            row.icon:SetAlpha(when and 1 or 0.45)
            row.name:SetText(hidden and "???" or a.name)
            row.name:SetTextColor(C(when and T.text or T.muted))
            row.desc:SetText(hidden and "Secret achievement" or a.desc)
            row.desc:SetTextColor(C(when and T.muted or T.faint))

            local progress = 0
            if when then
                row.right:SetText(string.format("|cff%s%d|r  %s", Hex(T.gold), a.pts, date("%d %b", when)))
            elseif a.progress and not hidden then
                local cur, goal = a.progress(cdb)
                row.right:SetText(string.format("%d / %d", math.min(cur, goal), goal))
                progress = math.min(cur / goal, 1)
            else
                row.right:SetText(string.format("%d pts", a.pts))
            end
            row.bar:SetShown(progress > 0)
            row.bar:SetWidth(math.max(1, (CONTENT_W - 2) * progress))
            row:Show()
        end
    end
    for i = shown + 1, #W.achRows do
        W.achRows[i].ach = nil
        W.achRows[i]:Hide()
    end

    local total, pts = CountUnlocked()
    W.achCount:SetText(string.format("%s  |cff%s%d / %d|r", catLabel, Hex(T.muted), catDone, catTotal))
    W.achTotal:SetText(string.format("%d / %d unlocked   |cff%s%d points|r", total, #ACHIEVEMENTS, Hex(T.gold), pts))
end

function RefreshOptions()
    if not opt or not opt:IsShown() then return end

    W.modeAuto:SetChecked(db.mode == "auto")
    W.modeOn:SetChecked(db.mode == "on")
    W.modeOff:SetChecked(db.mode == "off")
    W.talent:SetText(TalentText() .. (active and ("  ·  |cff" .. Hex(T.good) .. "showing|r")
        or ("  ·  |cff" .. Hex(T.bad) .. "hidden|r")))

    W.icons:SetChecked(db.showIcons)
    W.sound:SetChecked(db.sound)
    W.anim:SetChecked(db.animations)
    W.summary:SetChecked(db.summary)
    W.toasts:SetChecked(db.toasts)
    W.lock:SetChecked(db.locked and true or false)
    W.minimap:SetChecked(not db.minimap.hide)
    W.summaryLong:SetChecked(db.summaryLongOnly)

    for i, name in ipairs(db.icons) do
        local b = GetOptIcon(i)
        local tex = GetTextureByName(name)
        b.index = i
        b.spellName = name
        b.known = tex ~= nil
        b.tex:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.tex:SetDesaturated(tex == nil)
        local col = (i - 1) % W.iconsPerRow
        local row = math.floor((i - 1) / W.iconsPerRow)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 6 + col * 36, -6 - row * 36)
        b:Show()
    end
    for i = #db.icons + 1, #W.iconBtns do W.iconBtns[i]:Hide() end
    W.dropEmpty:SetShown(#db.icons == 0)

    -- The icon box grows a row when needed; the window fits the active tab.
    local iconRows = math.max(1, math.ceil(#db.icons / W.iconsPerRow))
    W.drop:SetHeight(iconRows * 36 + 10)
    opt:SetHeight(W.tab == "ach" and W.achH or (W.settingsH + (iconRows - 1) * 36))

    local _, rank = GetRank(streak)
    local muted = Hex(T.muted)
    W.stats:SetText(string.format("|cff%sStreak|r %d%s   |cff%sBest|r %d   |cff%sFlawless|r %d",
        muted, streak, rank.name and (" " .. rank.name) or "", muted, cdb.best, muted, cdb.flawless))

    if W.tab == "ach" then RefreshAchievements() end
end

-- tab = "settings" or "ach" opens that tab; no tab toggles the window.
function OpenOptions(tab)
    if not isPriest then return end
    if not opt then BuildOptions() end
    if tab then
        opt:Show()
        W.selectTab(tab)
    elseif opt:IsShown() then
        opt:Hide()
    else
        opt:Show()
    end
end

-- Minimap button (LibDBIcon, same as most addons, so button collectors work too)
local function SetupMinimap()
    if not LibStub then return end
    local LDB = LibStub("LibDataBroker-1.1", true)
    LDBIcon = LibStub("LibDBIcon-1.0", true)
    if not (LDB and LDBIcon) then return end

    local launcher = LDB:NewDataObject("LastCast", {
        type = "launcher",
        text = "LastCast",
        icon = LOGO,
        OnClick = function(_, button)
            if button == "RightButton" then
                SetLocked(not db.locked)
                Print(db.locked and "frame locked." or "frame unlocked - drag it to move.")
            elseif IsShiftKeyDown() then
                OpenOptions("ach")
            else
                OpenOptions()
            end
        end,
        OnEnter = function(self)
            Tip:SetOwner(self, "ANCHOR_SMART")
            Tip:AddLine("LastCast")
            Tip:AddLine(TalentText())
            Tip:AddLine(string.format("Streak %d  ·  best %d", streak, cdb.best))
            Tip:AddLine("Left-click: settings", T.muted)
            Tip:AddLine("Shift + left-click: achievements", T.muted)
            Tip:AddLine("Right-click: lock / unlock frame", T.muted)
            Tip:Show()
        end,
        OnLeave = function() Tip:Hide() end,
    })
    LDBIcon:Register("LastCast", launcher, db.minimap)
end

-- Also list LastCast under Options > AddOns, with a button that opens the window.
local function RegisterSettingsEntry()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
        return
    end
    local panel = CreateFrame("Frame")
    local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("LastCast")
    local b = Btn(panel, "Open LastCast settings", 200, function()
        if not opt then BuildOptions() end
        opt:Show()
    end)
    b:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -12)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "LastCast")
    Settings.RegisterAddOnCategory(category)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
local handlers = {}

local function SafeRegister(event)
    pcall(events.RegisterEvent, events, event)
end

function handlers.PLAYER_LOGIN()
    LastCastDB = LastCastDB or {}
    db = LastCastDB
    db.extraHeals = db.extraHeals or {}
    db.mode = db.mode or "auto"
    if db.sound == nil then db.sound = true end
    if db.showIcons == nil then db.showIcons = true end
    if db.animations == nil then db.animations = true end
    if db.summary == nil then db.summary = true end
    if db.toasts == nil then db.toasts = true end
    if db.summaryLongOnly == nil then db.summaryLongOnly = true end
    db.minimap = db.minimap or { hide = false } -- LibDBIcon stores its position here
    if db.icons == nil then
        db.icons = {}
        for i, n in ipairs(DEFAULT_ICONS) do db.icons[i] = n end
    end
    db.hidden = nil -- replaced by db.mode
    db.bars = nil   -- action bar tint is blocked in Forever, replaced by icons

    LastCastCharDB = LastCastCharDB or {}
    cdb = LastCastCharDB
    cdb.best = cdb.best or 0
    cdb.flawless = cdb.flawless or 0
    cdb.flawlessRow = cdb.flawlessRow or 0
    cdb.bestFlawlessRow = cdb.bestFlawlessRow or 0
    cdb.totalVerses = cdb.totalVerses or 0
    cdb.flawlessBoss = cdb.flawlessBoss or 0
    cdb.ach = cdb.ach or {}
    for id in pairs(cdb.ach) do -- drop ids that no longer exist
        if not ACH_BY_ID[id] then cdb.ach[id] = nil end
    end
    CheckProgress(true) -- quietly unlock what you already earned before achievements existed
    CheckMeta(true)
    cdb.totalEst, cdb.totalExact, cdb.exactSeen = nil, nil, nil -- old mana stats

    local _, class = UnitClass("player")
    isPriest = (class == "PRIEST")
    if not isPriest then return end

    if db.point then
        frame:ClearAllPoints()
        frame:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    end

    events:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("SPELLS_CHANGED") -- new spells/ranks learned
    -- Talent changes (names differ between client versions, so register safely)
    SafeRegister("CHARACTER_POINTS_CHANGED")
    SafeRegister("PLAYER_TALENT_UPDATE")
    SafeRegister("ACTIVE_TALENT_GROUP_CHANGED")
    SafeRegister("TRAIT_CONFIG_UPDATED")
    SafeRegister("ACTIVE_COMBAT_CONFIG_CHANGED")
    SafeRegister("PLAYER_SPECIALIZATION_CHANGED")
    SafeRegister("ENCOUNTER_START")
    SafeRegister("ENCOUNTER_END")

    RegisterSettingsEntry()
    SetupMinimap()
    RefreshActive()
end

function handlers.PLAYER_ENTERING_WORLD()
    CheckInstanceRun()
    RefreshActive()
    -- talent data can arrive a moment after login; check again shortly
    C_Timer.After(3, RefreshActive)
end
handlers.TRAIT_CONFIG_UPDATED = RefreshActive
handlers.ACTIVE_COMBAT_CONFIG_CHANGED = RefreshActive
handlers.PLAYER_SPECIALIZATION_CHANGED = RefreshActive
handlers.CHARACTER_POINTS_CHANGED = RefreshActive
handlers.PLAYER_TALENT_UPDATE = RefreshActive
handlers.ACTIVE_TALENT_GROUP_CHANGED = RefreshActive
handlers.SPELLS_CHANGED = function() UpdateIcons() end

function handlers.PLAYER_REGEN_DISABLED()
    fight = { heals = 0, verses = 0, repeats = 0, run = 0, longest = 0, spells = {},
              start = GetTime(), boss = encounterName }
end

-- Boss fights: remember the encounter so the summary can show it, and so
-- "only long or boss fights" lets boss summaries through.
function handlers.ENCOUNTER_START(_, name)
    encounterName = (name and not IsSecret(name)) and name or "Boss fight"
    if fight then fight.boss = encounterName end
end

function handlers.ENCOUNTER_END()
    encounterName = nil
end

function handlers.PLAYER_REGEN_ENABLED()
    local f = fight
    fight = nil
    local newBest = newBestPending
    newBestPending = false
    if not active or not f then return end

    local counted = EvaluateFight(f) -- stats and achievements, even with summaries off
    f.duration = GetTime() - f.start
    local worthy = not db.summaryLongOnly or f.boss or f.duration >= SUMMARY_LONG_SECONDS
    if db.summary and worthy then
        if counted then
            ShowSummary(f, newBest)
        elseif newBest then
            Print("new best streak: |cff33ff33" .. cdb.best .. "|r!")
        end
    end
    RefreshOptions()
end

function handlers.UNIT_SPELLCAST_START(_, castGUID, spellID)
    if not active then return end
    local name = GetNameAndIcon(spellID)
    if not IsHeal(name) then return end
    currentCastGUID = (not IsSecret(castGUID)) and castGUID or nil
    SetCastState((lastHeal and name == lastHeal) and "bad" or "good")
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
    if not active then return end
    local name, iconID = GetNameAndIcon(spellID)
    if IsHeal(name) then OnHealSucceeded(name, iconID) end
end

-- STOP / INTERRUPTED / FAILED: only reset for the cast we're tracking
-- (FAILED also fires for buttons pressed while another cast is in progress).
local function OnCastEnded(_, castGUID)
    if castGUID and not IsSecret(castGUID) and castGUID == currentCastGUID then
        currentCastGUID = nil
        if active then SetCastState("neutral") end
    end
end
handlers.UNIT_SPELLCAST_STOP = OnCastEnded
handlers.UNIT_SPELLCAST_INTERRUPTED = OnCastEnded
handlers.UNIT_SPELLCAST_FAILED = OnCastEnded

events:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then h(...) end
end)
events:RegisterEvent("PLAYER_LOGIN")

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function OnOff(v) return v and "|cff33ff33on|r" or "|cffff4444off|r" end

local function PrintStatus()
    local talent
    if talentRank == nil then
        talent = "not found in talent tree (treating as learned)"
    else
        talent = string.format("rank %d/%d (from %s)", talentRank, talentMax or 0, talentSource or "?")
    end
    Print(string.format("mode |cffffffff%s|r (%s), talent %s, icons %s, sound %s. Streak %d, best %d.",
        db.mode, active and "active" or "inactive", talent, OnOff(db.showIcons), OnOff(db.sound),
        streak, cdb.best))
end

-- Note: "|" is an escape character in WoW chat, so "/" is used between options.
local HELP = {
    "|cffffffff/lastcast|r - open the settings window (or right-click the frame)",
    "|cffffffff/lastcast on / off / auto|r - always show, never show, or only with the talent (default)",
    "|cffffffff/lastcast icons|r - list your icon row (or drag spells from your spellbook onto the frame)",
    "|cffffffff/lastcast icons add / remove <spell>|r - add or remove an icon (or shift + right-click it)",
    "|cffffffff/lastcast icons on / off / clear / default|r - show, hide, empty, or restore the icon row",
    "|cffffffff/lastcast sound on / off|r - streak sounds",
    "|cffffffff/lastcast minimap on / off|r - minimap button",
    "|cffffffff/lastcast animations on / off|r - number pop, rank-up flash, floating text",
    "|cffffffff/lastcast summary on / off|r - fight summary after combat (or right-click the summary)",
    "|cffffffff/lastcast summary long / all|r - summary only after long (30s+) or boss fights, or after every fight",
    "|cffffffff/lastcast popups on / off|r - achievement pop-ups",
    "|cffffffff/lastcast achievements|r - open the achievements tab",
    "|cffffffff/lastcast lock / unlock|r - lock or move the frame",
    "|cffffffff/lastcast status|r - current settings and talent detection",
    "|cffffffff/lastcast issue|r - link to report a bug or idea (|cffffffff/lastcast github|r for the project page)",
    "|cffffffff/lastcast reset|r - reset streak (|cffffffffreset all|r asks: progress & achievements, or everything)",
    "|cffffffff/lastcast list / add <spell> / remove <spell>|r - tracked heals",
}

SLASH_LASTCAST1 = "/lastcast"
SLASH_LASTCAST2 = "/litany"
SlashCmdList["LASTCAST"] = function(msg)
    if not isPriest then
        Print("only works on priests.")
        return
    end

    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    local argLower = arg:lower()

    if cmd == "" or cmd == "config" or cmd == "options" then
        OpenOptions()
    elseif cmd == "on" or cmd == "off" or cmd == "auto" then
        SetMode(cmd)
        PrintStatus()
    elseif cmd == "show" then
        SetMode("on"); PrintStatus()
    elseif cmd == "hide" then
        SetMode("off"); PrintStatus()
    elseif cmd == "icons" then
        local sub, rest = arg:match("^(%S*)%s*(.-)$")
        sub = sub:lower()
        if sub == "on" or sub == "off" then
            SetShowIcons(sub == "on")
            Print("icon row " .. OnOff(db.showIcons))
        elseif sub == "add" and rest ~= "" then
            AddIcon(rest)
        elseif sub == "remove" and rest ~= "" then
            RemoveIcon(rest)
        elseif sub == "clear" then
            ResetIconRow(false)
            Print("icon row cleared. Drag spells from your spellbook onto the frame to add them.")
        elseif sub == "default" then
            ResetIconRow(true)
            Print("icon row restored to: " .. table.concat(db.icons, ", "))
        else
            Print("icons: " .. (#db.icons > 0 and table.concat(db.icons, ", ") or "(none)"))
        end
    elseif cmd == "sound" and (argLower == "on" or argLower == "off") then
        SetSound(argLower == "on")
        Print("sounds " .. OnOff(db.sound))
    elseif cmd == "animations" and (argLower == "on" or argLower == "off") then
        SetAnimations(argLower == "on")
        Print("animations " .. OnOff(db.animations))
    elseif cmd == "summary" and (argLower == "long" or argLower == "all") then
        SetSummaryLongOnly(argLower == "long")
        Print(db.summaryLongOnly and "fight summary only after long (30s+) or boss fights."
            or "fight summary after every fight.")
    elseif cmd == "summary" and (argLower == "on" or argLower == "off") then
        SetSummary(argLower == "on")
        Print("fight summary " .. OnOff(db.summary))
    elseif cmd == "popups" and (argLower == "on" or argLower == "off") then
        SetToasts(argLower == "on")
        Print("achievement pop-ups " .. OnOff(db.toasts))
    elseif cmd == "issue" or cmd == "bug" or cmd == "github" then
        if cmd == "github" then ShowLink("LastCast on GitHub", REPO_URL) else ShowLink("Report an issue", ISSUES_URL) end
    elseif cmd == "achievements" or cmd == "ach" then
        OpenOptions("ach")
    elseif cmd == "minimap" and (argLower == "on" or argLower == "off") then
        SetShowMinimap(argLower == "on")
        Print("minimap button " .. OnOff(not db.minimap.hide))
    elseif cmd == "lock" then
        SetLocked(true)
        Print("frame locked.")
    elseif cmd == "unlock" then
        SetLocked(false)
        Print("frame unlocked - drag it to move.")
    elseif cmd == "status" or cmd == "stats" then
        PrintStatus()
    elseif cmd == "reset" and (argLower == "all" or argLower == "everything" or argLower == "progress") then
        StaticPopup_Show("LASTCAST_RESET") -- always confirm big resets
    elseif cmd == "reset" then
        ResetStats(false)
        Print("streak reset.")
    elseif cmd == "add" and arg ~= "" then
        db.extraHeals[arg] = true
        Print("now tracking '" .. arg .. "'.")
    elseif cmd == "remove" and arg ~= "" then
        db.extraHeals[arg] = nil
        Print("stopped tracking '" .. arg .. "'.")
    elseif cmd == "list" then
        local names = {}
        for n in pairs(DEFAULT_HEALS) do names[#names + 1] = n end
        for n in pairs(db.extraHeals) do names[#names + 1] = n .. " (custom)" end
        table.sort(names)
        Print("tracked heals: " .. table.concat(names, ", "))
    else
        Print("commands:")
        for _, line in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage("  " .. line) end
    end
end
