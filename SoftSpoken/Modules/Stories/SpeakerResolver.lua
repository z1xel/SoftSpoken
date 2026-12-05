setfenv(1, VoiceOver)

-- One authority for the creature, object or item that speaks a Stories line.
-- Quest stages come from the quest corpus; live dialogue can supply a real GUID.
-- This file does no rendering or network queries and does not depend on Compendium UI.
SpeakerResolver = {}
local SpeakerResolver = SpeakerResolver
local Entities=assert(_G.SSCQuestEntities,"QuestEntities must load before SpeakerResolver")
local Stages=Entities.Stages

local function PositiveID(value)
    local id = tonumber(value)
    if id and id > 0 and id == math.floor(id) then return id end
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, first, second = pcall(fn, ...)
    if ok then return first, second end
end

local function CreatureFromGUID(guid)
    if type(guid) ~= "string" or guid == "" then return nil end
    return PositiveID(SafeCall(Utils.GetCreatureIDFromGUID, Utils, guid))
end

local function GUIDKind(guid)
    if Utils and type(Utils.GetGUIDType) == "function" then
        return SafeCall(Utils.GetGUIDType, Utils, guid)
    end
end

-- The quest source is server-supplied. Ordinary gossip has no quest-dialog
-- snapshot and uses only the interaction token, never target or mouseover.
function SpeakerResolver:ReadLive(dialog)
    local guid = dialog and dialog.questGiverGUID or nil
    if not dialog then guid = Utils:GetNPCGUID() end
    local name = Utils:GetNPCName()
    local isObjectOrItem = Utils:IsNPCObjectOrItem()
    local kind, speakerID, sex
    if type(guid) == "string" and string.len(guid) == 18 and
        string.find(guid, "^0[xX]%x+$") and not string.find(guid, "^0[xX]0+$")
        and Utils.GetGUIDType then
        kind = Utils:GetGUIDType(guid)
        if not (Enums.GUID:CanHaveID(kind) or kind == Enums.GUID.Item or kind == Enums.GUID.Player) then
            kind = nil
        end
    end
    if not kind then
        if dialog then return nil, nil, false end
        return nil, name, isObjectOrItem
    end

    isObjectOrItem = kind == Enums.GUID.GameObject or kind == Enums.GUID.Item
    if Enums.GUID:IsCreature(kind) then
        speakerID = Utils:GetCreatureIDFromGUID(guid)
    elseif kind == Enums.GUID.GameObject then
        speakerID = Utils:GetIDFromGUID(guid)
    end

    -- Never label a quest source with the name of a different live unit.
    if dialog and Utils:GetNPCGUID() ~= guid then
        local originalName = name
        name = nil
        if type(UnitName) == "function" then
            local ok, value = pcall(UnitName, guid)
            if ok and type(value) == "string" and value ~= "" then name = value end
        end
        if not name and speakerID then name = DataModules:GetObjectName(kind, speakerID) end
        if not name and isObjectOrItem and not Utils:GetNPCGUID() then name = originalName end
    end
    if Enums.GUID:IsCreature(kind) then
        sex = Utils:GetSexForGUID(guid)
        if sex ~= 2 and sex ~= 3 then sex = nil end
    end
    return guid, name, isObjectOrItem, speakerID, sex, kind
end

function SpeakerResolver:StageForEvent(event)
    local spec=Stages:ForEvent(event)
    return spec and spec.key
end

-- Translate the language-independent participant kinds only at the GUID
-- boundary. The quest provider owns all imported participant fields.
local function ToGUID(kind)
    local types=Enums.GUID
    if kind=="creature" then return types.Creature end
    if kind=="gameobject" then return types.GameObject end
    if kind=="item" then return types.Item end
end
local function FromGUID(kind)
    local types=Enums and Enums.GUID
    if not types or not kind then return nil end
    if type(types.IsCreature)=="function" and types:IsCreature(kind) then return "creature" end
    if kind==types.GameObject then return "gameobject" end
    if kind==types.Item then return "item" end
end
local function Candidates(id,stage)
    local result=Entities:GetStage(id,stage,SafeCall(UnitFactionGroup,"player"))
    return result and result.participants or {}
end
-- The canonical candidate list is fully typed. Keep the legacy public
-- MultipleSpeakers return shape at this boundary for existing UI callers.
function SpeakerResolver:MultipleSpeakers(questID, stage)
    local id=PositiveID(questID)
    if not id then return nil end
    local candidates=Candidates(id,stage)
    if table.getn(candidates)<=1 then return nil end
    local result={}
    for _,p in ipairs(candidates) do
        if p.kind=="creature" then table.insert(result,p.id)
        else table.insert(result,{kind=ToGUID(p.kind),id=p.id}) end
    end
    return result
end

function SpeakerResolver:ForQuest(questID, stage)
    local id=PositiveID(questID)
    if not id or not Stages:Get(stage) then return nil end
    local candidates=Candidates(id,stage)
    if table.getn(candidates)>1 then return nil end
    local participant=candidates[1]
    if participant then return ToGUID(participant.kind),participant.id end

    -- Legacy quests with no corpus starter still use the pack's giver lookup.
    -- The same pack fallback remains in place for absent ender metadata.
    local data = DataModules
    -- Do not use "data and SafeCall(...)": Lua truncates the second return.
    local kind, speaker
    if data then kind, speaker = SafeCall(data.GetQuestLogQuestGiverTypeAndID, data, id) end
    speaker = PositiveID(speaker)
    if kind and speaker then return kind, speaker end
end

function SpeakerResolver:Name(kind, id, fallback, locale)
    local data = DataModules
    local name,language
    if kind and id and data then name,language=SafeCall(data.GetObjectName,data,kind,id,locale) end
    if type(name)=="string" and name~="" then return name,language end
    -- A source-backed name may fill gaps in installed voice pack metadata.
    -- Pack-provided names always take precedence for NPCs, objects and items.
    local participant=Entities:GetParticipant(FromGUID(kind),id)
    if participant and participant.baseName and participant.baseName~="" then
        return participant.baseName,participant.baseLocale
    end
    return fallback
end

-- Resolve one offline SoundData from the eligible stage participants. A
-- probe never queues audio; it asks the same language-aware file resolver
-- used at playback. Unknown sex stays unknown (template-based portraits).
function SpeakerResolver:ResolveQuest(request)
    local stage = self:StageForEvent(request.event)
    local id = PositiveID(request.questID)
    local candidates = id and stage and Candidates(id, stage) or {}
    local function Copy()
        local data = {}
        for key, value in pairs(request) do data[key] = value end
        return data
    end
    local languages = {}
    if Language then
        for index, language in ipairs(Language:ResolutionOrder()) do languages[language] = index end
    end
    local best, bestLanguage, bestMatch, bestVoiced
    local function Consider(kind, speaker)
        local data = Copy()
        data.speakerResolved = true
        data.speakerKind, data.speakerID = kind, speaker
        data.unitGUID, data.npcSex = nil, nil
        data.unitIsObjectOrItem = kind ~= nil and not Enums.GUID:IsCreature(kind)
        data.name = self:Name(kind, speaker, request.title)
        local probe = {}
        for key, value in pairs(data) do probe[key] = value end
        local voiced, _, match = DataModules:PrepareSound(probe)
        local language = voiced and (languages[probe.language] or 100) or 1000
        match = voiced and (match or 0) or 0
        if not best or language < bestLanguage or
           (language == bestLanguage and match > bestMatch) then
            best, bestLanguage, bestMatch, bestVoiced = data, language, match, voiced
        end
    end
    for _, participant in ipairs(candidates) do
        Consider(ToGUID(participant.kind), participant.id)
    end
    if not best then
        -- The inherited giver is only a fallback for incomplete stage metadata;
        -- never substitute it for one of the explicit eligible participants.
        local kind, speaker
        -- Do not select an opposite-faction participant from the old giver
        -- table when the corpus explicitly excludes every stage candidate.
        local faction = SafeCall(UnitFactionGroup,"player")
        local all = id and Entities:GetParticipants(id) or {}
        local excluded = false
        for _, participant in ipairs(all) do
            if participant.faction and participant.faction ~= faction then excluded = true end
        end
        if not excluded then kind, speaker = self:ForQuest(id, stage) end
        Consider(kind, speaker)
    end
    return best, bestVoiced and true or false
end

-- Captured identity wins. Offline clips may still carry a static GUID
-- or use the quest's indexed speaker. Never identify a queued line by name.
function SpeakerResolver:ForSound(soundData)
    if type(soundData) ~= "table" then return nil end

    -- A live interaction already resolved its speaker for audio. Use that
    -- exact snapshot, even if the NPC is now out of view or a different unit
    -- occupies the interaction token. A captured non-creature stays faceless.
    if soundData.speakerResolved or soundData.speakerKind ~= nil then
        return soundData.speakerKind, PositiveID(soundData.speakerID)
    end

    local stage = self:StageForEvent(soundData.event)
    local indexedKind, indexedID
    if stage then indexedKind, indexedID = self:ForQuest(soundData.questID, stage) end

    if soundData.unitIsObjectOrItem then
        if indexedKind and not Enums.GUID:IsCreature(indexedKind) then
            return indexedKind, indexedID
        end
        return nil
    end

    local guid = soundData.unitGUID
    if type(guid) == "string" and guid ~= "" then
        local kind = GUIDKind(guid)
        if kind == Enums.GUID.Item or kind == Enums.GUID.GameObject then return kind, nil end
        local creatureID = CreatureFromGUID(guid)
        if creatureID then return Enums.GUID.Creature, creatureID end
    end
    if indexedKind then return indexedKind, indexedID end

end
