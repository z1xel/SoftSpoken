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
    local api = C_CreatureInfo
    local id = api and PositiveID(SafeCall(api.GetCreatureID, guid))
    if id then return id end
    if Utils and type(Utils.GetCreatureIDFromGUID) == "function" then
        return PositiveID(SafeCall(Utils.GetCreatureIDFromGUID, Utils, guid))
    end
end

local function GUIDKind(guid)
    if Utils and type(Utils.GetGUIDType) == "function" then
        return SafeCall(Utils.GetGUIDType, Utils, guid)
    end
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

-- Resolve a clip with an actual speaker GUID before the quest's indexed speaker.
-- An explicit object/item always remains faceless. The name-only fallback is
-- limited to the interacting "npc" unit, never an unrelated "target".
function SpeakerResolver:ForSound(soundData)
    if type(soundData) ~= "table" then return nil end

    -- A live interaction already resolved its speaker for audio. Use that
    -- exact snapshot, even if the NPC is now out of view or a different unit
    -- occupies the interaction token. A captured non-creature stays faceless.
    if soundData.speakerKind ~= nil then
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

    -- Compatibility for older clips and non-live producers. New live clips
    -- use the captured speaker above and do not carry a portrait-only GUID.
    for _, guid in ipairs({ soundData.portraitGUID or false, soundData.unitGUID or false }) do
        if type(guid) == "string" and guid ~= "" then
            local kind = GUIDKind(guid)
            if kind == Enums.GUID.Item or kind == Enums.GUID.GameObject then
                return kind, nil
            end
            local creatureID = CreatureFromGUID(guid)
            if creatureID then return Enums.GUID.Creature, creatureID end
        end
    end

    if indexedKind then return indexedKind, indexedID end

    if type(soundData.name) ~= "string" or soundData.name == "" or
       type(UnitName) ~= "function" or type(UnitGUID) ~= "function" then return nil end
    local name = SafeCall(UnitName, "npc")
    if name ~= soundData.name then return nil end
    local liveGUID = SafeCall(UnitGUID, "npc")
    local creatureID = CreatureFromGUID(liveGUID)
    if creatureID then return Enums.GUID.Creature, creatureID end
end
