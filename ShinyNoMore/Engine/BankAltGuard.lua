local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local BankAltGuard = {}
SNO.BankAltGuard = BankAltGuard

function BankAltGuard.CountBankAlts(db)
    if type(db) ~= "table" or type(db.characters) ~= "table" then
        return 0
    end
    local count = 0
    for _, char in pairs(db.characters) do
        if char.role == Constants.ROLES.BANK_ALT then
            count = count + 1
        end
    end
    return count
end

function BankAltGuard.GetLimits(db)
    local settings = (db and db.settings) or {}
    return settings.maxBankAlts or Constants.DEFAULT_MAX_BANK_ALTS,
        settings.bankAltMaxLevel or Constants.DEFAULT_BANK_ALT_MAX_LEVEL
end

function BankAltGuard.CanRegisterBankAlt(db, charKey, charLevel)
    local maxAlts, maxLevel = BankAltGuard.GetLimits(db)
    local char = db and db.characters and db.characters[charKey] or nil
    local level = charLevel
    if level == nil then
        level = (char and char.level) or 1
    end

    if char then
        if char.role == Constants.ROLES.MAIN then
            return false, "MAIN"
        end
        if char.role == Constants.ROLES.GRADUATED then
            return false, "GRADUATED"
        end
        if char.role == Constants.ROLES.BANK_ALT then
            if char.bankAltViolation ~= nil then
                return false, "VIOLATED"
            end
            return false, "ALREADY"
        end
        if char.bankAltViolation ~= nil then
            return false, "VIOLATED"
        end
    end

    if BankAltGuard.CountBankAlts(db) >= maxAlts then
        return false, "MAX"
    end

    if level > maxLevel then
        return false, "LEVEL"
    end

    return true, nil
end

function BankAltGuard.RegisterBankAlt(db, charKey, isResting, charLevel)
    local ok, reason = BankAltGuard.CanRegisterBankAlt(db, charKey, charLevel)
    if not ok then
        return false, reason
    end

    local char = SNO.Database.EnsureCharacter(db, charKey, { level = charLevel })
    char.role = Constants.ROLES.BANK_ALT
    char.bankAltViolation = nil
    if isResting then
        char.bankAltState = Constants.BANK_STATES.CITY_LOCKED
    else
        char.bankAltState = Constants.BANK_STATES.IN_TRANSIT
    end
    return true, char.bankAltState
end

function BankAltGuard.EvaluateBankAlt(db, charKey, runtimeState)
    local char = db and db.characters and db.characters[charKey] or nil
    if not char or char.role ~= Constants.ROLES.BANK_ALT then
        return Constants.ACCESS.LOCKED_UNMARKED_ALT, false, 0
    end

    local _, maxLevel = BankAltGuard.GetLimits(db)
    local level = (runtimeState and runtimeState.level) or char.level or 1
    local isResting = (runtimeState and runtimeState.isResting) and true or false
    local now = runtimeState and runtimeState.now
    local graceSeconds = (db.settings and db.settings.bankAltCityGraceSeconds)
    if graceSeconds == nil then
        graceSeconds = Constants.BANK_ALT_CITY_GRACE_SECONDS
    end

    -- If already permanently violated due to overleveling, stay locked with no grace.
    if char.bankAltViolation == "LEVEL_EXCEEDED" or level > maxLevel then
        char.bankAltViolation = "LEVEL_EXCEEDED"
        return Constants.ACCESS.LOCKED_BANK_LEVEL_EXCEEDED, false, 0
    end

    if not char.bankAltState then
        char.bankAltState = isResting and Constants.BANK_STATES.CITY_LOCKED or Constants.BANK_STATES.IN_TRANSIT
    end

    if char.bankAltState == Constants.BANK_STATES.IN_TRANSIT then
        if isResting then
            char.bankAltState = Constants.BANK_STATES.CITY_LOCKED
            char.leftCityAt = nil
            return Constants.ACCESS.ALLOWED_BANK_CITY, true, 0
        end
        return Constants.ACCESS.ALLOWED_BANK_TRANSIT, false, 0
    end

    -- CITY_LOCKED: permanent resting-zone restriction with return grace period.
    if isResting then
        char.leftCityAt = nil
        return Constants.ACCESS.ALLOWED_BANK_CITY, false, 0
    end

    if type(now) == "number" and graceSeconds > 0 then
        if char.leftCityAt == nil then
            char.leftCityAt = now
        end
        local remaining = graceSeconds - (now - char.leftCityAt)
        if remaining > 0 then
            return Constants.ACCESS.ALLOWED_BANK_CITY_GRACE, false, remaining
        end
    end

    return Constants.ACCESS.LOCKED_BANK_LEFT_CITY, false, 0
end
