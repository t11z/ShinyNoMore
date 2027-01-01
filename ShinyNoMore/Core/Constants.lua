local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

SNO.Constants = {
    ADDON_NAME = "ShinyNoMore",
    SCHEMA_VERSION = 1,
    MAX_LEVEL = 60,
    MAX_PROFESSION_SKILL = 300,
    DEFAULT_MAX_BANK_ALTS = 2,
    DEFAULT_BANK_ALT_MAX_LEVEL = 10,
    BANK_ALT_CITY_GRACE_SECONDS = 15,
    HEARTHSTONE_ITEM_ID = 6948,
    TIME_PLAYED_SKEW_GRACE_SECONDS = 60,
    TIME_PLAYED_FILTER_TIMEOUT_SECONDS = 5,

    LEGACY_POINT_THRESHOLDS = { 150, 225, 300 },

    -- Classic / WoW Forever 1-60 XP required to advance from level N to N+1.
    XP_TO_NEXT_LEVEL = {
        [1] = 400,
        [2] = 900,
        [3] = 1400,
        [4] = 2100,
        [5] = 2800,
        [6] = 3600,
        [7] = 4500,
        [8] = 5400,
        [9] = 6500,
        [10] = 7600,
        [11] = 8800,
        [12] = 10100,
        [13] = 11400,
        [14] = 12900,
        [15] = 14400,
        [16] = 16000,
        [17] = 17700,
        [18] = 19400,
        [19] = 21300,
        [20] = 23200,
        [21] = 25200,
        [22] = 27300,
        [23] = 29400,
        [24] = 31700,
        [25] = 34000,
        [26] = 36400,
        [27] = 38900,
        [28] = 41400,
        [29] = 44300,
        [30] = 47400,
        [31] = 50800,
        [32] = 54500,
        [33] = 58600,
        [34] = 62800,
        [35] = 67100,
        [36] = 71600,
        [37] = 76100,
        [38] = 80800,
        [39] = 85700,
        [40] = 90700,
        [41] = 95800,
        [42] = 101000,
        [43] = 106300,
        [44] = 111800,
        [45] = 117500,
        [46] = 123200,
        [47] = 129100,
        [48] = 135100,
        [49] = 141200,
        [50] = 147500,
        [51] = 153900,
        [52] = 160400,
        [53] = 167100,
        [54] = 173900,
        [55] = 180800,
        [56] = 187900,
        [57] = 195000,
        [58] = 202300,
        [59] = 209800,
    },

    CRAFTING_SKILL_LINES = {
        [171] = true, -- Alchemy
        [164] = true, -- Blacksmithing
        [333] = true, -- Enchanting
        [202] = true, -- Engineering
        [165] = true, -- Leatherworking
        [197] = true, -- Tailoring
        [755] = true, -- Jewelcrafting
        [773] = true, -- Inscription
    },

    GATHERING_SKILL_LINES = {
        [182] = true, -- Herbalism
        [186] = true, -- Mining
        [393] = true, -- Skinning
    },

    SECONDARY_SKILL_LINES = {
        cooking = 185,
        firstAid = 129,
        fishing = 356,
    },

    SECONDARY_BY_SKILL_LINE = {
        [185] = "cooking",
        [129] = "firstAid",
        [356] = "fishing",
    },

    ROLES = {
        MAIN = "MAIN",
        BANK_ALT = "BANK_ALT",
        GRADUATED = "GRADUATED",
        ALT = "ALT",
    },

    BANK_STATES = {
        IN_TRANSIT = "IN_TRANSIT",
        CITY_LOCKED = "CITY_LOCKED",
    },

    ACCESS = {
        ALLOWED_NO_CONTRACT = "ALLOWED_NO_CONTRACT",
        ALLOWED_MAIN = "ALLOWED_MAIN",
        ALLOWED_GRADUATED = "ALLOWED_GRADUATED",
        ALLOWED_BANK_TRANSIT = "ALLOWED_BANK_TRANSIT",
        ALLOWED_BANK_CITY = "ALLOWED_BANK_CITY",
        ALLOWED_BANK_CITY_GRACE = "ALLOWED_BANK_CITY_GRACE",
        LOCKED_UNMARKED_ALT = "LOCKED_UNMARKED_ALT",
        LOCKED_BANK_LEFT_CITY = "LOCKED_BANK_LEFT_CITY",
        LOCKED_BANK_LEVEL_EXCEEDED = "LOCKED_BANK_LEVEL_EXCEEDED",
        LOCKED_GRADUATED_STRICT = "LOCKED_GRADUATED_STRICT",
    },

    MANUAL_OVERRIDE_NOTE = "EMERGENCY CONTRACT BREAK: Close WoW completely, set contract.manualBreakOverride = true, save this file, and restart WoW.",
}
