-- Run from the repo root: lua5.1 tests/audio_pack_priority_guardrails.lua
-- Tests the actual SoftSpoken/Modules/Stories/DataModules.lua with stubbed WoW APIs.
-- The data-module file builds its sound-event dispatch table at load time.
-- This harness tests pack priority, not gameplay event lookup, so stub those
-- symbolic event IDs before executing the real loader.
local soundEvent = {QuestAccept=1, QuestProgress=2, QuestComplete=3, QuestGreeting=4, Gossip=5}
Enums = {SoundEvent = soundEvent}

VoiceOver = setmetatable({
    format = string.format,
    Version = { Interface = 11200 },
    Language = {
        Normalize = function() return "enUS" end,
        ResolutionOrder = function() return { "enUS" } end,
    },
    EasterEggs = { Apply = function() end },
    Options = {
        AddDataModule = function() end,
        AddAvailableDataModule = function() end,
    },
}, { __index = _G })

-- WoW 1.12 has setfenv. This shim also permits running the test on Lua 5.2+.
if not setfenv then
    function setfenv(level, env)
        local fn = debug.getinfo(level + 1, "f").func
        local i = 1
        while true do
            local name = debug.getupvalue(fn, i)
            if not name then break end
            if name == "_ENV" then
                local function capture() return env end
                debug.upvaluejoin(fn, i, capture, 1)
                return fn
            end
            i = i + 1
        end
        return fn
    end
end

local installed = {}
local byName = {}
local function install(name, priority, files)
    local entry = { name = name, priority = priority, files = files or {} }
    table.insert(installed, entry)
    byName[name] = entry
end
function GetNumAddOns() return #installed end
function GetAddOnInfo(id)
    local entry = type(id) == "number" and installed[id] or byName[id]
    return entry and entry.name, entry and entry.name, "test", true, nil
end
function GetAddOnMetadata(id, key)
    local entry = type(id) == "number" and installed[id] or byName[id]
    if not entry then return nil end
    if key == "X-VoiceOver-DataModule-Version" then return entry.version or "1" end
    if key == "X-SpokenQuests-Language" then return entry.language end
    if key == "X-VoiceOver-DataModule-Priority" then return tostring(entry.priority) end
    if key == "Version" then return "2.2.0" end
    return nil
end
function IsAddOnLoadOnDemand() return true end
function UnitSex() return 0 end

dofile("SoftSpoken/Modules/Stories/QuestEntities.lua")
dofile("SoftSpoken/Modules/Stories/DataModules.lua")
local modules = VoiceOver.DataModules
local function reset()
    installed, byName = {}, {}
    modules.presentModules, modules.presentModulesOrdered = {}, {}
    modules.registeredModules, modules.registeredModulesOrdered = {}, {}
end
local function order(items)
    local names = {}
    for _, item in ipairs(items) do
        table.insert(names, (item.METADATA or item).AddonName)
    end
    return table.concat(names, ",")
end
local function expect(actual, wanted)
    assert(actual == wanted, "expected " .. tostring(wanted) .. "; got " .. tostring(actual))
end
local function enumerate()
    modules:EnumerateAddons(false)
    for _, entry in ipairs(installed) do
        modules:Register(entry.name, {
            SoundLengthLookupByFileName = entry.files,
            GetSoundPath = function(self, name)
                return "generated\\sounds\\quests\\" .. name .. ".mp3"
            end,
        })
    end
    expect(order(modules.presentModulesOrdered), order(modules.registeredModulesOrdered))
end
local function selected(file)
    local soundData = { fileName = file, event = 1 }
    assert(modules:ResolveSoundFile(soundData), "no pack resolved " .. file)
    return soundData.module.METADATA.AddonName
end

-- Adversarial TOC priorities: Spoken remains above SSS_VOFallback above Turtle.
-- A higher-priority Spoken acted pack still wins within its family.
reset()
install("AI_VoiceOverData_Turtle", 99999, { shared = 13, turtle_only = 4 })
install("SSS_VOFallback", -9898, { shared = 12, combined_only = 5 })
install("SpokenQuestsAudioShared", 100, { shared = 11, spoken_only = 6 })
install("SpokenQuestsAudioActed", 200, { shared = 10 })
install("UnrelatedPackLow", 1, { other_only = 6 })
install("UnrelatedPackHigh", 999999, { another_only = 6 })
enumerate()
expect(order(modules.registeredModulesOrdered),
    "SpokenQuestsAudioActed,SpokenQuestsAudioShared,SSS_VOFallback," ..
    "AI_VoiceOverData_Turtle,UnrelatedPackHigh,UnrelatedPackLow")
expect(selected("shared"), "SpokenQuestsAudioActed")
expect(selected("spoken_only"), "SpokenQuestsAudioShared")
expect(selected("combined_only"), "SSS_VOFallback")
expect(selected("turtle_only"), "AI_VoiceOverData_Turtle")
expect(selected("another_only"), "UnrelatedPackHigh")

-- If Spoken lacks a clip, SSS_VOFallback wins; Turtle still supplies unique lines.
reset()
install("AI_VoiceOverData_Turtle", 101, { shared = 2, turtle_only = 2 })
install("SSS_VOFallback", -9898, { shared = 2 })
enumerate()
expect(selected("shared"), "SSS_VOFallback")
expect(selected("turtle_only"), "AI_VoiceOverData_Turtle")

-- A Turtle-only install remains playable without editing the pack.
reset()
install("AI_VoiceOverData_Turtle", 101, { shared = 2 })
enumerate()
expect(selected("shared"), "AI_VoiceOverData_Turtle")
-- Load the REAL fallback registration module under its installed folder name,
-- then verify that both original lookup-table aliases merge into the module.
reset()
install("SSS_VOFallback", -9899, {})
modules:EnumerateAddons(false)
soundEvent.IsQuestEvent = function(self, event) return event == soundEvent.QuestAccept end
soundEvent.IsGossipEvent = function(self, event) return event == soundEvent.Gossip end
dofile("Data_Packs/SSS_VOFallback/Module.lua")
local fallback = assert(modules:GetModule("SSS_VOFallback"), "fallback did not register")
AI_VoiceOverData_Vanilla.SoundLengthLookupByFileName = { quest_clip = 8 }
AI_VoiceOverData_VanillaExtra.SoundLengthLookupByFileName = { gossip_clip = 9 }
assert(fallback.SoundLengthLookupByFileName.quest_clip == 8, "Vanilla alias lost")
assert(fallback.SoundLengthLookupByFileName.gossip_clip == 9, "Extra alias lost")
local addonRoot = "Interface\\AddOns\\" .. fallback.METADATA.AddonName .. "\\"
expect(addonRoot .. fallback:GetSoundPath("quest_clip", soundEvent.QuestAccept),
    "Interface\\AddOns\\SSS_VOFallback\\generated\\sounds\\quests\\quest_clip.mp3")
expect(addonRoot .. fallback:GetSoundPath("gossip_clip", soundEvent.Gossip),
    "Interface\\AddOns\\SSS_VOFallback\\generated\\sounds\\gossip\\gossip_clip.mp3")
print("PASS: Spoken > SSS_VOFallback > Turtle, fallback registration, aliases and paths")

-- Native v2 packs are resolved directly, without recreating legacy tables.
reset()
install("SpokenQuestsAudio", 100, {})
byName.SpokenQuestsAudio.version = "2"
install("SSS_VOFallback", 10, {})
byName.SSS_VOFallback.language = "deDE"
VoiceOver.Language.Normalize = function(_, value) return value or "enUS" end
VoiceOver.Language.GetClientLanguage = function() return "enUS" end
VoiceOver.Language.ResolutionOrder = function() return {"enUS", "deDE"} end
function GetLocale() return "enUS" end
function UnitSex() return 2 end
VoiceOver.Debug = {}
Enums.GUID = {
    Creature = 1, GameObject = 2, Item = 3,
    IsCreature = function(_, kind) return kind == 1 end,
}
VoiceOver.Utils = {
    GetGUIDType = function() return Enums.GUID.Creature end,
    GetIDFromGUID = function() return 4947 end,
    GetCreatureIDFromGUID = function(_, guid) if guid then return 4947 end end,
    GetSexForGUID = function() return 3 end,
}
VoiceOver.FuzzySearchBestKeys = function(text, entries)
    if entries[text] then return {value=entries[text]} end
end
local stem = "a63f0a77a472eab18caf48ea8320d27e"
local native = {
    NativeKnowledge = {
        schemaVersion=2, lookupLocale="enUS", locales={enUS=true},
        quests={
            [1220]={
                titles={enUS={["Captain Vimes"]={accept={{}}}}},
                participants={{kind="creature",id=4947,role="legacyGiver"}},
                stages={accept={}},
            },
        },
        names={creature={[4947]={enUS="Lieutenant"}},gameobject={},item={}},
        castingReference={creatureBodies={[4947]={"human-male","human-female"}},modelBodies={}},
        gossip={[stem]={matches={{locale="enUS",kind="creature",speakers={4947},text="t:1"}}}},
        textPool={enUS={["t:1"]="Hello there."}},
        gossipNameExceptions={{kind="creature",locale="enUS",name="Alias",text="t:1",line=stem}},
    },
    NativeAudio={
        schemaVersion=2,language="enUS",
        quests={[1220]={accept={
            default="1220-accept",
            variants={{recording="1220-accept-female",speakers={{kind="creature",id=4947,bodies={"human-female"}}}}},
        }}},
        gossip={[stem]={default=stem}},
        followup={[1851]={variants={{recording="1851-human-female-standard",speakers={{kind="creature",id=4947,default=true}}}}}},
        voicedSexExceptions={},
        recordings={
            ["1220-accept"]={duration=10},
            ["1220-accept-female"]={duration=11},
            ["m-1220-accept-female"]={duration=12},
            [stem]={duration=3},
            ["1851-human-female-standard"]={duration=2},
        },
    },
    GetSoundPath = function(_, file, event)
        local folder = event == soundEvent.Gossip and "gossip" or "quests"
        return "generated\\sounds\\"..folder.."\\"..file..".ogg"
    end,
}
modules:EnumerateAddons(false)
modules:Register("SpokenQuestsAudio", native)
modules:Register("SSS_VOFallback",{SoundLengthLookupByFileName={["1220-accept-female"]=20,legacy_only=4}})
assert(modules:GetQuestID("accept","Captain Vimes","Lieutenant","") == 1220)
local kind,id=modules:GetQuestLogQuestGiverTypeAndID(1220)
assert(kind==Enums.GUID.Creature and id==4947)
assert(modules:GetObjectName(kind,id,"enUS")=="Lieutenant")
assert(modules:GetNPCGossipTextHash({unitGUID="guid",text="Hello there."})==stem)
assert(modules:GetNPCGossipTextHash({name="Lieutenant",text="Hello there."})==stem)
assert(modules:GetNPCGossipTextHash({name="Alias",text="Hello there."})==stem)
local quest={event=soundEvent.QuestAccept,questID=1220,unitGUID="guid"}
assert(modules:PrepareSound(quest))
assert(quest.fileName=="m-1220-accept-female" and quest.length==12 and quest.module==native)
assert(quest.filePath=="Interface\\AddOns\\SpokenQuestsAudio\\generated\\sounds\\quests\\m-1220-accept-female.ogg")
local gossip={event=soundEvent.Gossip,unitGUID="guid",text="Hello there."}
assert(modules:PrepareSound(gossip))
assert(gossip.fileName==stem and gossip.length==3)
assert(modules:HasGossipFor({unitGUID="guid"}))
assert(modules:GetNativeFollowupFile(native,1851,4947,3)=="1851-human-female-standard")
assert(selected("legacy_only")=="SSS_VOFallback")
VoiceOver.Language.ResolutionOrder=function() return {"deDE","enUS"} end
local german={event=soundEvent.QuestAccept,fileName="1220-accept-female"}
assert(modules:ResolveSoundFile(german))
assert(german.language=="deDE" and german.length==20)
assert(native.QuestIDLookup==nil and native.SoundLengthLookupByFileName==nil)
print("PASS: native v2 registration, title/giver/gossip resolution, body and player-gender selection, follow-up, legacy and language fallback")


-- C1: exercise the real quest runtime against the native ClassicAPI contract.
-- Count legacy identity calls explicitly, and exercise captured speaker context.
local dialog, nativeCalls, legacyCalls, noted, fuzzyCalls = nil, 0, 0, 0, 0
local legacyID, nativeError = 777, false
VoiceOver.C_QuestLog = {
    GetQuestDialogInfo = function()
        nativeCalls = nativeCalls + 1
        if nativeError then error("native accessor unavailable") end
        return dialog
    end,
}
VoiceOver.GetTitleText = function() return "Legacy title" end
VoiceOver.GetQuestID = function()
    legacyCalls = legacyCalls + 1
    return legacyID
end
VoiceOver.NotSecret = function(value) return value end
VoiceOver.LibStub = function()
    return {
        GetAddon = function() end,
        NewAddon = function() return {} end,
    }
end
Enums.GossipFrequency = {OncePerNPC = 1}
Enums.GUID.Player = 4
Enums.GUID.CanHaveID = function(_, kind)
    return kind == Enums.GUID.Creature or kind == Enums.GUID.GameObject
end
local npcGUID = "0xF130000001000001"
local questGUID = "0xF130000002000002"
local objectGUID = "0xF11000002A000001"
local itemGUID = "0x4000000000000001"
local playerGUID = "0x0000000000000001"
local liveGUID, liveSex = npcGUID, 3
VoiceOver.Utils.GetGUIDType = function(_, guid)
    if guid == objectGUID then return Enums.GUID.GameObject end
    if guid == itemGUID then return Enums.GUID.Item end
    if guid == playerGUID then return Enums.GUID.Player end
    return Enums.GUID.Creature
end
VoiceOver.Utils.GetIDFromGUID = function(_, guid)
    if guid == objectGUID then return 42 end
    return 2 -- deliberately differs from the live creature template
end
VoiceOver.Utils.GetCreatureIDFromGUID = function(_, guid)
    return VoiceOver.C_CreatureInfo.GetCreatureID(guid)
end
VoiceOver.C_CreatureInfo = {GetCreatureID = function(guid)
    if guid == npcGUID or guid == questGUID then return 4947 end
end}
VoiceOver.Utils.GetNPCName = function() return "Other NPC" end
VoiceOver.Utils.GetNPCGUID = function() return liveGUID end
VoiceOver.Utils.IsNPCObjectOrItem = function() return false end
VoiceOver.Utils.GetSexForGUID = function(_, guid)
    if guid == questGUID or guid == npcGUID then return liveSex end
end
function UnitName(unit)
    if unit == questGUID then return "Lieutenant" end
    if unit == playerGUID then return "Sharing player" end
    if unit == objectGUID then return "Quest object" end
    if unit == itemGUID then return "Quest item" end
    if unit == "npc" then return "Other NPC" end
end
function UnitGUID(unit) if unit == "npc" then return liveGUID end end
function GetGreetingText() return "Legacy greeting" end
function GetGossipText() return "Hello there." end
VoiceOver.Debug = {Record = function() end}
local queued
VoiceOver.StoriesNarrator = {Enqueue = function(_, data) queued = data end}
local originalGetQuestID, originalPrepareSound = modules.GetQuestID, modules.PrepareSound
modules.GetQuestID = function()
    fuzzyCalls = fuzzyCalls + 1
    return 888
end
modules.PrepareSound = function() return true end
GetQuestText = function() return "Legacy details" end
GetProgressText = function() return "Legacy progress" end
GetRewardText = function() return "Legacy reward" end

dofile("SoftSpoken/Modules/Stories/SpeakerResolver.lua")
dofile("SoftSpoken/Modules/Stories/QuestRuntime.lua")
local stories = VoiceOver.StoriesAddon
stories.NoteLegacyQuestEvent = function(_, stage, text)
    noted = noted + 1
    assert(type(stage) == "string" and type(text) == "string")
end
stories.db = {profile = {Audio = {ReadAfterClose = false}}}

for _, case in ipairs({
    {event="QUEST_DETAIL", panel=1, id=1220},
    {event="QUEST_PROGRESS", panel=2, id=13},
    {event="QUEST_COMPLETE", panel=3, id=14},
}) do
    dialog = {questID=case.id, panelType=case.panel,
        title="Repeated title", text="Native dialogue", questGiverGUID=questGUID}
    nativeCalls = 0
    expect(stories:DialogQuestID(case.event), case.id)
    expect(nativeCalls, 1)
    nativeCalls = 0
    stories[case.event](stories, case.event, true)
    expect(nativeCalls, 1)
    expect(queued.questID, case.id)
    expect(queued.title, "Repeated title")
    expect(queued.text, "Native dialogue")
    expect(queued.unitGUID, questGUID)
    expect(queued.name, "Lieutenant")
    expect(queued.speakerID, 4947)
    expect(queued.speakerKind, Enums.GUID.Creature)
    assert(queued.portraitGUID == nil, "live quest carries a redundant portrait GUID")
    expect(queued.npcSex, 3)
    local probe, event = stories:GetVisibleLine(case.event)
    expect(probe.questID, case.id)
    expect(probe.unitGUID, questGUID)
    expect(probe.speakerID, 4947)
    expect(probe.speakerKind, queued.speakerKind)
    expect(event, case.event)
end
expect(legacyCalls, 0)
expect(noted, 0)
expect(fuzzyCalls, 0)

-- A hidden stock frame can still be a live native quest dialog.
dialog = {questID=14, panelType=3, title="Native reward", text="Reward"}
local probe, visibleEvent = stories:GetVisibleLine()
expect(probe.questID, 14)
expect(visibleEvent, "QUEST_COMPLETE")

-- Native source types must not be replaced by an unrelated target or a
-- fabricated questgiver. An item GUID is an instance, not a template ID.
for _, case in ipairs({
    {guid=objectGUID, object=true, id=42},
    {guid=itemGUID, object=true},
    {guid=playerGUID, object=false},
}) do
    dialog = {questID=1220,panelType=1,title="Native quest",text="Details",questGiverGUID=case.guid}
    stories:QUEST_DETAIL("QUEST_DETAIL", true)
    expect(queued.unitGUID, case.guid)
    expect(tostring(queued.speakerID), tostring(case.id))
    expect(tostring(queued.unitIsObjectOrItem), tostring(case.object))
end
dialog = {panelType=0, questGiverGUID=questGUID, text="Native greeting"}
stories:QUEST_GREETING("QUEST_GREETING", true)
expect(queued.unitGUID, questGUID)
expect(queued.text, "Native greeting")
expect(queued.speakerID, 4947)
stories:GOSSIP_SHOW("GOSSIP_SHOW", true)
expect(queued.unitGUID, npcGUID)
expect(queued.text, "Hello there.")
expect(queued.speakerID, 4947)
expect(queued.speakerKind, Enums.GUID.Creature)
assert(queued.portraitGUID == nil, "live gossip carries a redundant portrait GUID")
-- Deferred audio retains the template and sex captured before closing.
dialog = {questID=1220,panelType=1,title="Native quest",text="Details",questGiverGUID=questGUID}
stories.db.profile.Audio.ReadAfterClose = true
stories:QUEST_DETAIL("QUEST_DETAIL", false)
liveSex, liveGUID, dialog = nil, nil, nil
stories:QUEST_FINISHED()
expect(queued.unitGUID, questGUID)
expect(queued.speakerID, 4947)
expect(queued.npcSex, 3)
expect(queued.speakerKind, Enums.GUID.Creature)
dofile("SoftSpoken/Modules/Stories/SpeakerResolver.lua")
local capturedKind, capturedID = VoiceOver.SpeakerResolver:ForSound(queued)
expect(capturedKind, queued.speakerKind)
expect(capturedID, queued.speakerID)
stories.db.profile.Audio.ReadAfterClose = false
modules.PrepareSound = originalPrepareSound
VoiceOver.Language.ResolutionOrder = function() return {"enUS","deDE"} end
assert(modules:PrepareSound(queued))
assert(queued.fileName == "m-1220-accept-female", "captured template/sex did not select its recording")
-- Neither consumer may resolve a missing captured template from a stale GUID.
local unresolved = {event=soundEvent.QuestAccept,questID=1220,unitGUID=questGUID,
    speakerKind=Enums.GUID.Creature,npcSex=3}
local kind, id = VoiceOver.SpeakerResolver:ForSound(unresolved)
expect(kind, Enums.GUID.Creature)
assert(id == nil)
assert(modules:GetFileForSex(unresolved, "1220-accept") == nil)
-- The sex may have been unavailable when captured; do not acquire a later one.
local unknownSex = {event=soundEvent.QuestAccept,questID=1220,unitGUID=questGUID,
    speakerKind=Enums.GUID.Creature,speakerID=4947}
liveSex = 3
assert(modules:GetFileForSex(unknownSex, "1220-accept") == nil)
liveSex = nil
-- A known ID wins, but a legacy name-only entry remains available if the ID
-- has no match. This fixture has a distinct alias absent from the ID map.
assert(modules:GetNPCGossipTextHash({unitGUID=npcGUID,speakerID=9999,name="Alias",text="Hello there."})==stem)
assert(modules:HasGossipFor({unitGUID=npcGUID,speakerID=9999,name="Alias"}))
modules.PrepareSound = function() return true end

-- Invalid/mismatched snapshots must never supply the current quest's ID.
for _, invalid in ipairs({
    {panelType=0}, {panelType=2, questID=13}, {panelType=1, questID=0},
    {panelType=1, questID=-4}, {panelType=1, questID=1.5},
    {panelType=1, questID="1220"}, {panelType=99, questID=1220},
}) do
    dialog = invalid
    expect(stories:DialogQuestID("QUEST_DETAIL"), 0)
end
dialog = nil
expect(stories:DialogQuestID("QUEST_DETAIL"), 0)
nativeError = true
expect(stories:DialogQuestID("QUEST_DETAIL"), 0)
nativeError = false
VoiceOver.C_QuestLog = nil
expect(stories:DialogQuestID("QUEST_DETAIL"), 0)
expect(legacyCalls, 0)
expect(noted, 0)
expect(fuzzyCalls, 0)
modules.GetQuestID, modules.PrepareSound = originalGetQuestID, originalPrepareSound
print("PASS: native quest identity, live speaker template and sex, source types, gossip and deferred playback, no legacy inference")

-- C4: casting assignments may differ by language and by pack build.
-- Each language tries its own sex variant, then giver, then base line.
local other = modules:GetModule("SSS_VOFallback")
other.QuestFileLookupByNPCSex = {["1220-accept"]={[4947]={[3]="german-female"}}}
other.QuestFileLookupByNPCID = {["1220-accept"]={[4947]="german-giver"}}
other.SoundLengthLookupByFileName["german-female"] = 21
other.SoundLengthLookupByFileName["german-giver"] = 22
other.SoundLengthLookupByFileName["1220-accept"] = 23
VoiceOver.Language.ResolutionOrder = function() return {"deDE","enUS"} end
local function Cast(sex)
    local data = {event=soundEvent.QuestAccept,questID=1220,unitGUID=questGUID,
        speakerKind=Enums.GUID.Creature,speakerID=4947,npcSex=sex}
    assert(modules:PrepareSound(data))
    return data
end
local choice = Cast(3)
expect(choice.fileName,"german-female")
expect(choice.language,"deDE")
expect(choice.fallbacks[1].fileName,"german-giver")
other.SoundLengthLookupByFileName["german-female"] = nil
expect(Cast(3).fileName,"german-giver")
expect(Cast(nil).fileName,"german-giver")
other.SoundLengthLookupByFileName["german-giver"] = nil
expect(Cast(3).fileName,"1220-accept")
other.SoundLengthLookupByFileName["1220-accept"] = nil
expect(Cast(3).fileName,"m-1220-accept-female")
expect(Cast(3).language,"enUS")
-- The native schema's explicit default is recording metadata, not a guess.
native.NativeAudio.quests[1220].accept.default = "explicit-default"
native.NativeAudio.recordings["explicit-default"] = {duration=15}
VoiceOver.Language.ResolutionOrder = function() return {"enUS","deDE"} end
expect(Cast(nil).fileName,"explicit-default")
native.NativeAudio.quests[1220].accept.default = "1220-accept"
native.NativeAudio.recordings["explicit-default"] = nil
assert(modules:GetNativeFollowupFile(native,1851,4947,3,true)==nil)
assert(modules:GetNativeFollowupFile(native,1851,4947,nil)=="1851-human-female-standard")
-- A known creature without a resolved template can still use its name.
assert(modules:GetNPCGossipTextHash({unitGUID=questGUID,speakerKind=Enums.GUID.Creature,name="Alias",text="Hello there."})==stem)
assert(modules:GetNPCGossipTextHash({unitGUID=playerGUID,speakerKind=Enums.GUID.Player,name="Alias",text="Hello there."})==nil)
print("PASS: language-local casting, ordered alternatives, explicit defaults and unresolved gossip fallback")


-- S1-S4: use the real resolver and pack reader, not a mock ranking routine.
local R=VoiceOver.SpeakerResolver
SpokenQuestsCompendium=SpokenQuestsCompendium or {}
SpokenQuestsCompendium.quests=SpokenQuestsCompendium.quests or {}
SpokenQuestsCompendium.quests[1220]={starters={1111,4947},ender=4947}
local record=native.NativeAudio.quests[1220].accept
local originalVariants=record.variants
record.variants={
    {recording="1220-accept-specific",speakers={{kind="creature",id=4947,default=true}}},
}
native.NativeAudio.recordings["1220-accept-specific"]={duration=17}
-- Selection traverses assignments and prepares only the winning request.
local calls, names = 0, 0
local originalPrepare, originalName = modules.PrepareSound, R.Name
modules.PrepareSound=function(self,data)
    calls=calls+1
    return originalPrepare(self,data)
end
R.Name=function(self,...)
    names=names+1
    return originalName(self,...)
end
record.variants[2]={recording="ineligible-specific",speakers={{kind="creature",id=9999,default=true}}}
native.NativeAudio.recordings["ineligible-specific"]={duration=19}
record.variants[3]={recording="unknown-sex-specific",speakers={{kind="creature",id=1111,bodies={"human-female"}}}}
native.NativeAudio.recordings["unknown-sex-specific"]={duration=20}
local request,voiced=R:ResolveQuest({questID=1220,event=soundEvent.QuestAccept,title="Quest 1220"})
assert(voiced)
expect(request.speakerID,4947)
expect(request.unitGUID,nil)
expect(request.npcSex,nil)
expect(request.speakerResolved,true)
expect(calls,1)
expect(names,1)
expect(request.fileName,"1220-accept-specific")
modules.PrepareSound=originalPrepare
R.Name=originalName
local found,_,match=modules:PrepareSound(request)
assert(found)
expect(match,1)
expect(request.fileName,"1220-accept-specific")
-- Preferred language outranks a speaker-specific take in fallback language.
other.SoundLengthLookupByFileName["1220-accept"]=23
VoiceOver.Language.ResolutionOrder=function() return {"deDE","enUS"} end
request,voiced=R:ResolveQuest({questID=1220,event=soundEvent.QuestAccept,title="Quest 1220"})
assert(voiced)
expect(request.speakerID,1111)
assert(modules:PrepareSound(request))
expect(request.language,"deDE")
-- A generic match is not a speaker assignment. Ties retain corpus order.
other.SoundLengthLookupByFileName["1220-accept"]=nil
native.NativeAudio.recordings["1220-accept-specific"]=nil
VoiceOver.Language.ResolutionOrder=function() return {"enUS","deDE"} end
request,voiced=R:ResolveQuest({questID=1220,event=soundEvent.QuestAccept,title="Quest 1220"})
assert(voiced)
expect(request.speakerID,1111)
local _,_,generic=modules:PrepareSound(request)
expect(generic,0)
-- Legacy assignments remain eligible for offline selection.
other.QuestFileLookupByNPCID["1220-accept"]={[4947]="german-giver"}
other.SoundLengthLookupByFileName["german-giver"]=22
VoiceOver.Language.ResolutionOrder=function() return {"deDE","enUS"} end
request,voiced=R:ResolveQuest({questID=1220,event=soundEvent.QuestAccept,title="Quest 1220"})
assert(voiced)
expect(request.speakerID,4947)
expect(request.fileName,"german-giver")
expect(request.language,"deDE")
-- An indexed assignment with an invalid path must not choose the speaker.
record.variants[1].recording="../invalid"
native.NativeAudio.recordings["../invalid"]={duration=12}
VoiceOver.Language.ResolutionOrder=function() return {"enUS","deDE"} end
request,voiced=R:ResolveQuest({questID=1220,event=soundEvent.QuestAccept,title="Quest 1220"})
assert(voiced)
expect(request.speakerID,1111)
expect(request.fileName,"1220-accept")
native.NativeAudio.recordings["../invalid"]=nil
native.NativeAudio.recordings["ineligible-specific"]=nil
native.NativeAudio.recordings["unknown-sex-specific"]=nil
record.variants=originalVariants
local unknown={questID=1220,event=soundEvent.QuestAccept,speakerResolved=true}
local k,i=R:ForSound(unknown)
expect(k,nil)
expect(i,nil)
print("PASS: representative speaker selection, real pack match grading, language priority and unknown live speaker")
