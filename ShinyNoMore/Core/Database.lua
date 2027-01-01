local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local Database = {}
SNO.Database = Database

local function DeepCopy(source)
    if type(source) ~= "table" then
        return source
    end
    local copy = {}
    for k, v in pairs(source) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

local function DeepMergeDefaults(target, defaults)
    for k, defaultVal in pairs(defaults) do
        local currentVal = target[k]
        if currentVal == nil then
            target[k] = DeepCopy(defaultVal)
        elseif type(defaultVal) == "table" and type(currentVal) == "table" then
            DeepMergeDefaults(currentVal, defaultVal)
        end
    end
    return target
end

function Database.GetDefaults()
    return {
        schemaVersion = Constants.SCHEMA_VERSION,
        _MANUAL_OVERRIDE_NOTE = Constants.MANUAL_OVERRIDE_NOTE,

        settings = {
            localeOverride = nil,
            maxBankAlts = Constants.DEFAULT_MAX_BANK_ALTS,
            bankAltMaxLevel = Constants.DEFAULT_BANK_ALT_MAX_LEVEL,
            bankAltCityGraceSeconds = Constants.BANK_ALT_CITY_GRACE_SECONDS,
            idleNudgeMinutes = 15,
            professionLagWarn = 20,
            professionLagCritical = 45,
            enableSounds = true,
            hudVisible = true,
            hudCollapsed = false,
            hudLocked = false,
            hudPosition = { point = "TOPRIGHT", x = -40, y = -220 },
            minimapAngle = 215,
        },

        contract = {
            active = false,
            manualBreakOverride = false,
            id = 0,
            mainKey = nil,
            startedAt = 0,
            startLevel = 1,
            targetLevel = Constants.MAX_LEVEL,
            requirePrimaryProfessions = true,
            targetPrimarySkill = Constants.MAX_PROFESSION_SKILL,
            requireSecondaryProfessions = {
                cooking = false,
                firstAid = false,
                fishing = false,
            },
            allowGraduatedChars = true,
            mainStartTimePlayed = 0,
        },

        characters = {},

        rpg = {
            focusXP = 0,
            focusRank = 1,
            streakDays = 0,
            lastProductiveDay = nil,
            temptationsResisted = 0,
            lastLockdownAltAt = 0,
            lastLockdownAltKey = nil,
            badges = {},
            dailySession = {
                dateKey = nil,
                goals = {},
            },
        },

        history = {
            completedContracts = {},
            brokenContracts = {},
        },

        meta = {
            pendingBrokenNotice = nil,
        },
    }
end

function Database.Initialize(existingDB)
    local defaults = Database.GetDefaults()
    local db
    if type(existingDB) == "table" then
        db = existingDB
    else
        db = {}
    end
    DeepMergeDefaults(db, defaults)
    db.schemaVersion = Constants.SCHEMA_VERSION
    db._MANUAL_OVERRIDE_NOTE = Constants.MANUAL_OVERRIDE_NOTE
    return db
end

function Database.EnsureCharacter(db, charKey, info, now)
    if type(db.characters) ~= "table" then
        db.characters = {}
    end
    local timestamp = now or 0
    local char = db.characters[charKey]
    if type(char) ~= "table" then
        char = {
            name = (info and info.name) or charKey,
            realm = (info and info.realm) or "",
            guid = info and info.guid or nil,
            classFile = (info and info.classFile) or "UNKNOWN",
            className = (info and info.className) or "",
            role = Constants.ROLES.ALT,
            welcomeSeen = false,
            bankAltState = nil,
            bankAltViolation = nil,
            leftCityAt = nil,
            level = (info and info.level) or 1,
            xp = (info and info.xp) or 0,
            xpMax = (info and info.xpMax) or 1,
            totalTimePlayed = 0,
            levelTimePlayed = 0,
            timePlayedAtLastCheck = nil,
            expectedTotalAtLastLogout = nil,
            lastTimePlayedSyncAt = nil,
            untrackedPlaySeconds = 0,
            wastedIdleSeconds = 0,
            lockdownTriggers = 0,
            firstSeenAt = timestamp,
            lastSeenAt = timestamp,
            lastZone = (info and info.lastZone) or "",
            professions = {
                primary = {},
                secondary = {},
            },
            paceSamples = {
                activePlaySeconds = 0,
                earnedXP = 0,
                earnedProfPoints = 0,
                profActiveSeconds = 0,
            },
            milestones = {},
        }
        db.characters[charKey] = char
    end

    if type(info) == "table" then
        if info.name ~= nil then char.name = info.name end
        if info.realm ~= nil then char.realm = info.realm end
        if info.guid ~= nil then char.guid = info.guid end
        if info.classFile ~= nil then char.classFile = info.classFile end
        if info.className ~= nil then char.className = info.className end
        if info.level ~= nil then char.level = info.level end
        if info.xp ~= nil then char.xp = info.xp end
        if info.xpMax ~= nil then char.xpMax = info.xpMax end
        if info.lastZone ~= nil and info.lastZone ~= "" then char.lastZone = info.lastZone end
        if type(info.professions) == "table" then
            char.professions = info.professions
        end
    end

    if type(char.professions) ~= "table" then
        char.professions = { primary = {}, secondary = {} }
    end
    if type(char.professions.primary) ~= "table" then
        char.professions.primary = {}
    end
    if type(char.professions.secondary) ~= "table" then
        char.professions.secondary = {}
    end
    if type(char.paceSamples) ~= "table" then
        char.paceSamples = {
            activePlaySeconds = 0,
            earnedXP = 0,
            earnedProfPoints = 0,
            profActiveSeconds = 0,
        }
    end
    if type(char.milestones) ~= "table" then
        char.milestones = {}
    end
    if char.welcomeSeen == nil then
        char.welcomeSeen = false
    end

    if timestamp > 0 then
        if not char.firstSeenAt or char.firstSeenAt == 0 then
            char.firstSeenAt = timestamp
        end
        char.lastSeenAt = timestamp
    end

    return char
end

function Database.ProcessManualBreakOverride(db, now)
    if type(db) ~= "table" or type(db.contract) ~= "table" then
        return false, nil
    end
    if not (db.contract.active and db.contract.manualBreakOverride == true) then
        return false, nil
    end

    local timestamp = now or 0
    local oldMainKey = db.contract.mainKey
    local oldMain = oldMainKey and db.characters and db.characters[oldMainKey] or nil
    local oldMainName = (oldMain and oldMain.name) or oldMainKey or "Unknown"

    local record = {
        id = db.contract.id,
        mainKey = oldMainKey,
        mainName = oldMainName,
        startedAt = db.contract.startedAt,
        brokenAt = timestamp,
        startLevel = db.contract.startLevel,
        reachedLevel = (oldMain and oldMain.level) or db.contract.startLevel or 1,
        targetLevel = db.contract.targetLevel,
        reason = "MANUAL_SAVEDVARIABLES_OVERRIDE",
    }

    if type(db.history) ~= "table" then
        db.history = { completedContracts = {}, brokenContracts = {} }
    end
    if type(db.history.brokenContracts) ~= "table" then
        db.history.brokenContracts = {}
    end
    table.insert(db.history.brokenContracts, record)

    if oldMain and oldMain.role == Constants.ROLES.MAIN then
        oldMain.role = Constants.ROLES.ALT
    end

    db.contract.active = false
    db.contract.manualBreakOverride = false
    db.contract.mainKey = nil
    db.contract.startedAt = 0
    db.contract.mainStartTimePlayed = 0

    if type(db.rpg) == "table" then
        db.rpg.streakDays = 0
    end

    if type(db.meta) ~= "table" then
        db.meta = {}
    end
    db.meta.pendingBrokenNotice = {
        mainKey = oldMainKey,
        mainName = oldMainName,
        brokenAt = timestamp,
    }

    return true, record
end

function Database.GetTotalWastedAltSeconds(db)
    if type(db) ~= "table" or type(db.characters) ~= "table" then
        return 0
    end
    local total = 0
    for _, char in pairs(db.characters) do
        local isAlt = (char.role == Constants.ROLES.ALT)
        local isViolatedBank = (char.role == Constants.ROLES.BANK_ALT and char.bankAltViolation ~= nil)
        if isAlt or isViolatedBank then
            total = total + (char.totalTimePlayed or 0)
        end
    end
    return total
end

function Database.GetTotalUntrackedSeconds(db)
    if type(db) ~= "table" or type(db.characters) ~= "table" then
        return 0
    end
    local total = 0
    for _, char in pairs(db.characters) do
        total = total + (char.untrackedPlaySeconds or 0)
    end
    return total
end
