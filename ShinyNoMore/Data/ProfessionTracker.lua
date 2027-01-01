local addonName, SNO = ...
if type(SNO) ~= "table" then
    SNO = _G.ShinyNoMoreNamespace or {}
    _G.ShinyNoMoreNamespace = SNO
end

local Constants = SNO.Constants
local ProfessionTracker = {}
SNO.ProfessionTracker = ProfessionTracker

function ProfessionTracker.ClassifySkillLine(skillLine)
    local isCrafting = Constants.CRAFTING_SKILL_LINES[skillLine] and true or false
    local isGathering = Constants.GATHERING_SKILL_LINES[skillLine] and true or false
    local secondaryKey = Constants.SECONDARY_BY_SKILL_LINE[skillLine]
    return isCrafting, isGathering, secondaryKey
end

function ProfessionTracker.NormalizeProfessionsList(primaryEntries, secondaryEntries)
    local normalized = {
        primary = {},
        secondary = {},
    }

    if type(primaryEntries) == "table" then
        for i = 1, #primaryEntries do
            local entry = primaryEntries[i]
            if type(entry) == "table" and entry.skillLine then
                local isCrafting, isGathering = ProfessionTracker.ClassifySkillLine(entry.skillLine)
                table.insert(normalized.primary, {
                    skillLine = entry.skillLine,
                    name = entry.name or "",
                    skill = entry.skill or 0,
                    maxSkill = entry.maxSkill or 0,
                    icon = entry.icon,
                    isCrafting = isCrafting,
                    isGathering = isGathering,
                })
            end
        end
    end

    if type(secondaryEntries) == "table" then
        for i = 1, #secondaryEntries do
            local entry = secondaryEntries[i]
            if type(entry) == "table" and entry.skillLine then
                local _, _, secondaryKey = ProfessionTracker.ClassifySkillLine(entry.skillLine)
                if secondaryKey then
                    normalized.secondary[secondaryKey] = {
                        skillLine = entry.skillLine,
                        name = entry.name or "",
                        skill = entry.skill or 0,
                        maxSkill = entry.maxSkill or 0,
                        icon = entry.icon,
                    }
                end
            end
        end
    end

    return normalized
end

local function ReadProfessionSlot(profIndex)
    if not profIndex or type(GetProfessionInfo) ~= "function" then
        return nil
    end
    local name, icon, skillLevel, maxSkillLevel, _, _, skillLine = GetProfessionInfo(profIndex)
    if not name or not skillLine then
        return nil
    end
    return {
        skillLine = skillLine,
        name = name,
        skill = skillLevel or 0,
        maxSkill = maxSkillLevel or 0,
        icon = icon,
    }
end

function ProfessionTracker.CaptureCurrentProfessions()
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return { primary = {}, secondary = {} }
    end

    local prof1, prof2, _, fishing, cooking, firstAid = GetProfessions()
    local primaryRaw = {}
    local p1 = ReadProfessionSlot(prof1)
    if p1 then table.insert(primaryRaw, p1) end
    local p2 = ReadProfessionSlot(prof2)
    if p2 then table.insert(primaryRaw, p2) end

    local secondaryRaw = {}
    local sCook = ReadProfessionSlot(cooking)
    if sCook then table.insert(secondaryRaw, sCook) end
    local sAid = ReadProfessionSlot(firstAid)
    if sAid then table.insert(secondaryRaw, sAid) end
    local sFish = ReadProfessionSlot(fishing)
    if sFish then table.insert(secondaryRaw, sFish) end

    return ProfessionTracker.NormalizeProfessionsList(primaryRaw, secondaryRaw)
end
