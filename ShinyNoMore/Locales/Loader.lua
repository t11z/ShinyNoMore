local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

SNO.Locales = SNO.Locales or {
    enUS = {},
    deDE = {},
    frFR = {},
    esES = {},
}

local SUPPORTED_LOCALES = {
    enUS = "enUS",
    enGB = "enUS",
    deDE = "deDE",
    frFR = "frFR",
    esES = "esES",
    esMX = "esES",
}

local SLASH_LOCALE_ALIASES = {
    en = "enUS",
    enus = "enUS",
    engb = "enUS",
    de = "deDE",
    dede = "deDE",
    fr = "frFR",
    frfr = "frFR",
    es = "esES",
    eses = "esES",
    esmx = "esES",
}

function SNO.NormalizeLocale(code)
    if type(code) ~= "string" then
        return "enUS"
    end
    return SUPPORTED_LOCALES[code] or "enUS"
end

function SNO.ResolveLocaleAlias(alias)
    if type(alias) ~= "string" then
        return nil
    end
    local lowered = string.lower(alias)
    if lowered == "auto" then
        return "AUTO"
    end
    return SLASH_LOCALE_ALIASES[lowered]
end

function SNO.GetActiveLocaleCode()
    local db = _G.ShinyNoMoreDB
    if type(db) == "table" and type(db.settings) == "table" and type(db.settings.localeOverride) == "string" then
        return SNO.NormalizeLocale(db.settings.localeOverride)
    end
    if type(GetLocale) == "function" then
        return SNO.NormalizeLocale(GetLocale())
    end
    return "enUS"
end

function SNO.GetLocaleTable(localeCode)
    local normalized = SNO.NormalizeLocale(localeCode)
    return SNO.Locales[normalized] or SNO.Locales.enUS
end

SNO.L = setmetatable({}, {
    __index = function(_, key)
        local activeCode = SNO.GetActiveLocaleCode()
        local activeTable = SNO.Locales[activeCode]
        if activeTable and activeTable[key] ~= nil then
            return activeTable[key]
        end
        local fallback = SNO.Locales.enUS
        if fallback and fallback[key] ~= nil then
            return fallback[key]
        end
        return key
    end,
})

function SNO.Format(key, ...)
    local template = SNO.L[key]
    if type(template) ~= "string" then
        return tostring(key)
    end
    local ok, formatted = pcall(string.format, template, ...)
    if ok then
        return formatted
    end
    return template
end

function SNO.GetQuip(poolKey, index, ...)
    local pool = SNO.L[poolKey]
    if type(pool) ~= "table" or #pool == 0 then
        return tostring(poolKey)
    end
    local chosenIndex = index
    if type(chosenIndex) ~= "number" or chosenIndex < 1 or chosenIndex > #pool then
        chosenIndex = math.random(#pool)
    end
    local template = pool[chosenIndex]
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, template, ...)
        if ok then
            return formatted
        end
    end
    return template
end
