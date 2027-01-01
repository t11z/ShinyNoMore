local T = ...

local function ExtractFormatSpecifiers(str)
    local specs = {}
    -- Replace escaped %% so it isn't mistaken for a specifier
    local cleaned = str:gsub("%%%%", "")
    for spec in cleaned:gmatch("%%[%-%+ #0]*%d*%.?%d*[cdiouxXeEfgGs]") do
        table.insert(specs, spec)
    end
    return table.concat(specs, ",")
end

local function LoadAllLocales()
    local SNO = T.newNamespace()
    _G.ShinyNoMoreDB = nil
    _G.GetLocale = function() return "enUS" end
    T.loadAddonFile("ShinyNoMore/Locales/Loader.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Locales/enUS.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Locales/deDE.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Locales/frFR.lua", SNO)
    T.loadAddonFile("ShinyNoMore/Locales/esES.lua", SNO)
    return SNO
end

local LOCALES = { "enUS", "deDE", "frFR", "esES" }

T.test("All 4 locales have 100% key parity with enUS", function()
    local SNO = LoadAllLocales()
    local master = SNO.Locales.enUS

    for _, code in ipairs(LOCALES) do
        local tbl = SNO.Locales[code]
        T.assertNotNil(tbl, "Missing locale table " .. code)
        for key, masterVal in pairs(master) do
            T.assertNotNil(tbl[key], code .. " is missing key: " .. key)
            T.assertEqual(type(tbl[key]), type(masterVal), code .. " type mismatch for key: " .. key)
        end
        for key, _ in pairs(tbl) do
            T.assertNotNil(master[key], code .. " has extra key not in enUS: " .. key)
        end
    end
end)

T.test("All 4 locales have matching string.format specifiers", function()
    local SNO = LoadAllLocales()
    local master = SNO.Locales.enUS

    for _, code in ipairs(LOCALES) do
        local tbl = SNO.Locales[code]
        for key, masterVal in pairs(master) do
            if type(masterVal) == "string" then
                local expectedSpecs = ExtractFormatSpecifiers(masterVal)
                local actualSpecs = ExtractFormatSpecifiers(tbl[key])
                T.assertEqual(actualSpecs, expectedSpecs, code .. "." .. key .. " format mismatch")
            elseif type(masterVal) == "table" then
                T.assertTrue(#tbl[key] >= 3, code .. "." .. key .. " pool must have >= 3 entries")
                local expectedPoolSpecs = ExtractFormatSpecifiers(masterVal[1])
                for idx = 1, #tbl[key] do
                    local actualPoolSpecs = ExtractFormatSpecifiers(tbl[key][idx])
                    T.assertEqual(
                        actualPoolSpecs,
                        expectedPoolSpecs,
                        code .. "." .. key .. "[" .. idx .. "] format mismatch"
                    )
                end
            end
        end
    end
end)

T.test("Quip pools format cleanly with sample args in every locale", function()
    local SNO = LoadAllLocales()
    for _, code in ipairs(LOCALES) do
        _G.ShinyNoMoreDB = { settings = { localeOverride = code } }
        for i = 1, #SNO.Locales[code].LOCKDOWN_QUIPS do
            local q = SNO.GetQuip("LOCKDOWN_QUIPS", i, "Warriorking", 26)
            T.assertTrue(q:find("Warriorking") ~= nil, code .. " LOCKDOWN_QUIPS[" .. i .. "] missing name")
            T.assertTrue(q:find("26") ~= nil, code .. " LOCKDOWN_QUIPS[" .. i .. "] missing level")
        end
        for i = 1, #SNO.Locales[code].BANK_LEFT_CITY_QUIPS do
            local q = SNO.GetQuip("BANK_LEFT_CITY_QUIPS", i, "Bankmule")
            T.assertTrue(q:find("Bankmule") ~= nil, code .. " BANK_LEFT_CITY_QUIPS[" .. i .. "] missing name")
        end
        for i = 1, #SNO.Locales[code].BANK_LEVEL_QUIPS do
            local q = SNO.GetQuip("BANK_LEVEL_QUIPS", i, "Bankmule", 10)
            T.assertTrue(q:find("Bankmule") ~= nil, code .. " BANK_LEVEL_QUIPS[" .. i .. "] missing name")
            T.assertTrue(q:find("10") ~= nil, code .. " BANK_LEVEL_QUIPS[" .. i .. "] missing max level")
        end
        for i = 1, #SNO.Locales[code].MANUAL_BREAK_QUIPS do
            local q = SNO.GetQuip("MANUAL_BREAK_QUIPS", i, "Warriorking")
            T.assertTrue(q:find("Warriorking") ~= nil, code .. " MANUAL_BREAK_QUIPS[" .. i .. "] missing name")
        end
    end
    _G.ShinyNoMoreDB = nil
end)

T.test("NormalizeLocale maps variants and falls back cleanly", function()
    local SNO = LoadAllLocales()
    T.assertEqual(SNO.NormalizeLocale("enGB"), "enUS", "enGB -> enUS")
    T.assertEqual(SNO.NormalizeLocale("esMX"), "esES", "esMX -> esES")
    T.assertEqual(SNO.NormalizeLocale("deDE"), "deDE", "deDE -> deDE")
    T.assertEqual(SNO.NormalizeLocale("frFR"), "frFR", "frFR -> frFR")
    T.assertEqual(SNO.NormalizeLocale("ruRU"), "enUS", "unknown -> enUS")
    T.assertEqual(SNO.ResolveLocaleAlias("de"), "deDE", "alias de")
    T.assertEqual(SNO.ResolveLocaleAlias("EN"), "enUS", "alias EN")
    T.assertEqual(SNO.ResolveLocaleAlias("auto"), "AUTO", "alias auto")
    T.assertNil(SNO.ResolveLocaleAlias("xx"), "invalid alias -> nil")
end)

T.test("Proxy table falls back to enUS and raw key when missing", function()
    local SNO = LoadAllLocales()
    _G.ShinyNoMoreDB = { settings = { localeOverride = "deDE" } }
    local saved = SNO.Locales.deDE.ADDON_TAGLINE
    SNO.Locales.deDE.ADDON_TAGLINE = nil
    T.assertEqual(SNO.L.ADDON_TAGLINE, SNO.Locales.enUS.ADDON_TAGLINE, "Missing DE key should fall back to enUS")
    SNO.Locales.deDE.ADDON_TAGLINE = saved
    T.assertEqual(SNO.L.COMPLETELY_UNKNOWN_KEY, "COMPLETELY_UNKNOWN_KEY", "Unknown key returns key name")
    _G.ShinyNoMoreDB = nil
end)
