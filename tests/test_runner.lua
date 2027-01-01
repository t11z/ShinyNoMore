-- Zero-dependency Lua 5.1 test runner for ShinyNoMore

local T = {
    passed = 0,
    failed = 0,
    failures = {},
}

function T.assertEqual(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "assertEqual", tostring(expected), tostring(actual)), 2)
    end
end

function T.assertTrue(value, msg)
    if not value then
        error((msg or "assertTrue") .. ": expected truthy value, got " .. tostring(value), 2)
    end
end

function T.assertFalse(value, msg)
    if value then
        error((msg or "assertFalse") .. ": expected falsy value, got " .. tostring(value), 2)
    end
end

function T.assertNil(value, msg)
    if value ~= nil then
        error((msg or "assertNil") .. ": expected nil, got " .. tostring(value), 2)
    end
end

function T.assertNotNil(value, msg)
    if value == nil then
        error((msg or "assertNotNil") .. ": expected non-nil value", 2)
    end
end

function T.loadAddonFile(relPath, namespace)
    local chunk, err = loadfile(relPath)
    if not chunk then
        error("Failed to load " .. relPath .. ": " .. tostring(err), 2)
    end
    chunk("ShinyNoMore", namespace)
end

function T.newNamespace()
    local SNO = {}
    _G.ShinyNoMoreNamespace = SNO
    return SNO
end

function T.test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        T.passed = T.passed + 1
        print("  [PASS] " .. name)
    else
        T.failed = T.failed + 1
        table.insert(T.failures, { name = name, err = tostring(err) })
        print("  [FAIL] " .. name .. " -> " .. tostring(err))
    end
end

local suites = {
    "tests/test_locales.lua",
    "tests/test_contract_and_bank.lua",
    "tests/test_opportunity_cost.lua",
    "tests/test_profession_and_idle.lua",
    "tests/test_focus_rpg.lua",
}

print("=== ShinyNoMore Lua 5.1 Test Suite ===")
for i = 1, #suites do
    local path = suites[i]
    print("\nSuite: " .. path)
    local suiteFn, loadErr = loadfile(path)
    if not suiteFn then
        T.failed = T.failed + 1
        table.insert(T.failures, { name = path, err = tostring(loadErr) })
        print("  [FAIL] Could not load suite: " .. tostring(loadErr))
    else
        suiteFn(T)
    end
end

print(string.format("\nSummary: %d passed, %d failed", T.passed, T.failed))
if T.failed > 0 then
    print("\nFailures:")
    for i = 1, #T.failures do
        print(" - " .. T.failures[i].name .. ": " .. T.failures[i].err)
    end
    os.exit(1)
end
os.exit(0)
