local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local ContractEngine = {}
SNO.ContractEngine = ContractEngine

function ContractEngine.SignContract(db, charKey, options, now)
    if type(db) ~= "table" or type(db.contract) ~= "table" then
        return false, "INVALID_DB"
    end
    if db.contract.active then
        return false, "ALREADY_ACTIVE"
    end

    local char = SNO.Database.EnsureCharacter(db, charKey, nil, now)
    if char.role == Constants.ROLES.BANK_ALT then
        return false, "IS_BANK_ALT"
    end
    if char.role == Constants.ROLES.GRADUATED then
        return false, "ALREADY_GRADUATED"
    end

    local opts = options or {}
    local targetLevel = tonumber(opts.targetLevel) or Constants.MAX_LEVEL
    if targetLevel < 1 then targetLevel = 1 end
    if targetLevel > Constants.MAX_LEVEL then targetLevel = Constants.MAX_LEVEL end

    local targetPrimarySkill = tonumber(opts.targetPrimarySkill) or Constants.MAX_PROFESSION_SKILL
    if targetPrimarySkill < 1 then targetPrimarySkill = 1 end
    if targetPrimarySkill > Constants.MAX_PROFESSION_SKILL then targetPrimarySkill = Constants.MAX_PROFESSION_SKILL end

    local requirePrimary = true
    if opts.requirePrimaryProfessions ~= nil then
        requirePrimary = opts.requirePrimaryProfessions and true or false
    end

    local allowGraduated = true
    if opts.allowGraduatedChars ~= nil then
        allowGraduated = opts.allowGraduatedChars and true or false
    end

    local reqSecondary = opts.requireSecondaryProfessions or {}

    char.role = Constants.ROLES.MAIN
    char.bankAltState = nil
    char.bankAltViolation = nil

    db.contract.active = true
    db.contract.manualBreakOverride = false
    db.contract.id = (db.contract.id or 0) + 1
    db.contract.mainKey = charKey
    db.contract.startedAt = now or 0
    db.contract.startLevel = char.level or 1
    db.contract.targetLevel = targetLevel
    db.contract.requirePrimaryProfessions = requirePrimary
    db.contract.targetPrimarySkill = targetPrimarySkill
    db.contract.requireSecondaryProfessions = {
        cooking = reqSecondary.cooking and true or false,
        firstAid = reqSecondary.firstAid and true or false,
        fishing = reqSecondary.fishing and true or false,
    }
    db.contract.allowGraduatedChars = allowGraduated
    db.contract.mainStartTimePlayed = char.totalTimePlayed or 0

    return true, db.contract
end

function ContractEngine.EvaluateAccess(db, charKey, runtimeState)
    local char = SNO.Database.EnsureCharacter(db, charKey)
    local meta = {
        justArrivedInCity = false,
        mainKey = db.contract and db.contract.mainKey or nil,
        mainChar = nil,
    }

    if meta.mainKey and db.characters then
        meta.mainChar = db.characters[meta.mainKey]
    end

    if char.role == Constants.ROLES.BANK_ALT then
        local accessCode, justArrived, graceRemaining = SNO.BankAltGuard.EvaluateBankAlt(db, charKey, runtimeState)
        meta.justArrivedInCity = justArrived
        meta.graceRemainingSeconds = graceRemaining or 0
        return accessCode, meta
    end

    if not db.contract or not db.contract.active then
        if char.role == Constants.ROLES.GRADUATED then
            return Constants.ACCESS.ALLOWED_GRADUATED, meta
        end
        return Constants.ACCESS.ALLOWED_NO_CONTRACT, meta
    end

    if charKey == db.contract.mainKey then
        return Constants.ACCESS.ALLOWED_MAIN, meta
    end

    if char.role == Constants.ROLES.GRADUATED then
        if db.contract.allowGraduatedChars then
            return Constants.ACCESS.ALLOWED_GRADUATED, meta
        end
        return Constants.ACCESS.LOCKED_GRADUATED_STRICT, meta
    end

    return Constants.ACCESS.LOCKED_UNMARKED_ALT, meta
end

function ContractEngine.IsAccessLocked(accessCode)
    return accessCode == Constants.ACCESS.LOCKED_UNMARKED_ALT
        or accessCode == Constants.ACCESS.LOCKED_BANK_LEFT_CITY
        or accessCode == Constants.ACCESS.LOCKED_BANK_LEVEL_EXCEEDED
        or accessCode == Constants.ACCESS.LOCKED_GRADUATED_STRICT
end

function ContractEngine.GetContractProgress(db)
    local contract = db and db.contract
    if not contract or not contract.active or not contract.mainKey then
        return nil
    end

    local main = db.characters and db.characters[contract.mainKey]
    if not main then
        return nil
    end

    local targetLevel = contract.targetLevel or Constants.MAX_LEVEL
    local currentLevel = main.level or 1
    local levelMet = currentLevel >= targetLevel

    local primaryList = (main.professions and main.professions.primary) or {}
    local targetSkill = contract.targetPrimarySkill or Constants.MAX_PROFESSION_SKILL
    local primaryMetCount = 0
    for i = 1, #primaryList do
        if (primaryList[i].skill or 0) >= targetSkill then
            primaryMetCount = primaryMetCount + 1
        end
    end
    local primaryMet = true
    if contract.requirePrimaryProfessions then
        primaryMet = (primaryMetCount >= 2)
    end

    local reqSecondary = contract.requireSecondaryProfessions or {}
    local secondaryMap = (main.professions and main.professions.secondary) or {}
    local secondaryStatus = {}
    local secondaryAllMet = true
    local secondaryKeys = { "cooking", "firstAid", "fishing" }
    for i = 1, #secondaryKeys do
        local key = secondaryKeys[i]
        if reqSecondary[key] then
            local entry = secondaryMap[key]
            local skill = entry and entry.skill or 0
            local met = skill >= Constants.MAX_PROFESSION_SKILL
            secondaryStatus[key] = { skill = skill, target = Constants.MAX_PROFESSION_SKILL, met = met }
            if not met then
                secondaryAllMet = false
            end
        end
    end

    return {
        mainKey = contract.mainKey,
        mainName = main.name or contract.mainKey,
        currentLevel = currentLevel,
        targetLevel = targetLevel,
        levelMet = levelMet,
        requirePrimaryProfessions = contract.requirePrimaryProfessions and true or false,
        targetPrimarySkill = targetSkill,
        primaryCount = #primaryList,
        primaryMetCount = primaryMetCount,
        primaryMet = primaryMet,
        secondaryStatus = secondaryStatus,
        secondaryAllMet = secondaryAllMet,
        allMet = levelMet and primaryMet and secondaryAllMet,
    }
end

function ContractEngine.CheckContractCompletion(db, charKey, now)
    if not db or not db.contract or not db.contract.active then
        return false, nil
    end
    if charKey and charKey ~= db.contract.mainKey then
        return false, nil
    end

    local progress = ContractEngine.GetContractProgress(db)
    if not progress or not progress.allMet then
        return false, nil
    end

    local main = db.characters[db.contract.mainKey]
    local timestamp = now or 0
    local archive = {
        id = db.contract.id,
        mainKey = db.contract.mainKey,
        mainName = main.name or db.contract.mainKey,
        startedAt = db.contract.startedAt,
        completedAt = timestamp,
        startLevel = db.contract.startLevel,
        targetLevel = db.contract.targetLevel,
        requirePrimaryProfessions = db.contract.requirePrimaryProfessions,
        targetPrimarySkill = db.contract.targetPrimarySkill,
        totalTimePlayed = main.totalTimePlayed or 0,
    }

    if type(db.history) ~= "table" then
        db.history = { completedContracts = {}, brokenContracts = {} }
    end
    if type(db.history.completedContracts) ~= "table" then
        db.history.completedContracts = {}
    end
    table.insert(db.history.completedContracts, archive)

    main.role = Constants.ROLES.GRADUATED

    db.contract.active = false
    db.contract.manualBreakOverride = false
    db.contract.mainKey = nil
    db.contract.startedAt = 0
    db.contract.mainStartTimePlayed = 0

    return true, archive
end

function ContractEngine.CountGraduated(db)
    if type(db) ~= "table" or type(db.characters) ~= "table" then
        return 0
    end
    local count = 0
    for _, char in pairs(db.characters) do
        if char.role == Constants.ROLES.GRADUATED then
            count = count + 1
        end
    end
    return count
end
