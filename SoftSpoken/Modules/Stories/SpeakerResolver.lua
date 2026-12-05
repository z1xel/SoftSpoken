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

-- Resolve only the selected participant, not a complete hypothetical
-- narration request for every eligible speaker.
function SpeakerResolver:ResolveQuest(request, identityOnly, availabilityOnly)
    local spec = Stages:ForEvent(request.event)
    local stage = spec and spec.key
    local id = PositiveID(request.questID)
    local candidates = id and stage and Candidates(id, stage) or {}
    local participant = DataModules:SelectQuestSpeaker(id, request.event, candidates)
    local kind, speaker
    if participant then
        kind, speaker = ToGUID(participant.kind), participant.id
    elseif id and stage and table.getn(candidates) == 0 then
        -- Legacy giver metadata is only a fallback for incomplete stage
        -- knowledge, never a substitute for an excluded faction participant.
        local faction = SafeCall(UnitFactionGroup,"player")
        local excluded = false
        for _, p in ipairs(id and Entities:GetParticipants(id) or {}) do
            if p.faction and p.faction ~= faction then excluded = true end
        end
        if not excluded then
            kind, speaker = DataModules:GetQuestLogQuestGiverTypeAndID(id)
            speaker = PositiveID(speaker)
            if not speaker then kind = nil end
        end
    end
    request.speakerResolved = true
    request.speakerKind, request.speakerID = kind, speaker
    request.unitGUID, request.npcSex = nil, nil
    request.unitIsObjectOrItem = kind ~= nil and not Enums.GUID:IsCreature(kind)
    if identityOnly then return request end
    if not availabilityOnly then request.name = self:Name(kind, speaker, request.title) end
    local voiced = DataModules:PrepareSound(request)
    return request, voiced and true or false
end
