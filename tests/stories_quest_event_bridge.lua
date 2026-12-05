-- Run the real Stories event bridge with minimal Vanilla 1.12 globals.
-- Catch regressions in event-time ID context, queuing, and Read After Close.
local now, current = 100, { id = 101, title = "First Quest", npc = "Quest Giver" }
local clips, scheduled = {}, {}
local panelType = 1
local greetingOn, greetingStarts = false, 0
local packLoads, packNotifications, earlyHooks, lateHooks = 0, 0, 0, 0
local function eq(got, want, label)
    assert(got == want, (label or "value") .. ": got " .. tostring(got) ..
        ", expected " .. tostring(want))
end
local function total() return table.getn(clips) end
_G.GetTime = function() return now end
_G.GetTitleText = function() return current.title end
_G.GetQuestText = function() return "Offer " .. current.title end
_G.GetProgressText = function() return "Progress " .. current.title end
_G.GetRewardText = function() return "Reward " .. current.title end
_G.GetQuestID = function() error("obsolete quest ID accessor called") end
_G.UnitName = function(unit) return unit == "npc" and current.npc end
local liveGUID = "0xF130000309000001"
_G.UnitGUID = function(unit) return unit == "npc" and liveGUID end
_G.C_QuestLog = {GetQuestDialogInfo=function()
    if panelType == nil then return nil end
    local prefix = ({[1]="Offer ",[2]="Progress ",[3]="Reward "})[panelType]
    return {panelType=panelType,questID=current.id,title=current.title,
        text=prefix .. current.title,questGiverGUID=liveGUID}
end}
_G.StaticPopupDialogs, _G.OKAY = {}, "OK"
_G.format = string.format -- WoW exposes these global aliases; stock Lua 5.1 does not.
_G.getn = table.getn
_G.C_Timer = {After=function(delay,fn) table.insert(scheduled,{fn,delay}) end}
_G.C_GossipInfo = {GetOptions=function() return {} end,SelectOption=function() end,
    SelectOptionByIndex=function() end}
_G.hooksecurefunc = function() end

local function frame()
    local f = { registered = {}, scripts = {} }
    function f:RegisterEvent(event) self.registered[event] = true end
    function f:UnregisterEvent(event) self.registered[event] = nil end
    function f:SetScript(script, fn) self.scripts[script] = fn end
    return f
end
_G.CreateFrame = frame

local ace = {}
function ace:GetAddon() return nil end
function ace:NewAddon()
    return {
        RegisterEvent = function() end,
        ScheduleTimer = function(self, fn, seconds)
            scheduled[table.getn(scheduled) + 1] = { fn, seconds }
        end,
        ScheduleRepeatingTimer = function()
            error("unreachable modern polling watcher installed")
        end,
    }
end
_G.LibStub = function(name)
    if name == "AceAddon-3.0" then return ace end
    error("unexpected LibStub request: " .. tostring(name))
end

local env = {}
env = {
    _G = _G, NotSecret = function(v) return v end,
    IsLoggedIn = function() return true end,
    IsAddOnLoaded = function(name) return name == "EarlyIntegration" end,
    Version = { IsAnyLegacy = true, IsLegacyVanilla = true,
        IsBelowLegacyVersion = function() return true end },
    Enums = { SoundEvent = { QuestAccept = 1, QuestProgress = 2, QuestComplete = 3 },
        GossipFrequency = { OncePerNPC = 1, Never = 0 }, GUID = {
            Item = 4000, Creature = 8, GameObject = 11, Player = 2,
            CanHaveID = function(_, kind) return kind == 8 or kind == 11 end,
            IsCreature = function(_, kind) return kind == 8 end } },
    Utils = { GetNPCName = function() return current.npc end,
        GetNPCGUID = function() return liveGUID end,
        GetGUIDType = function() return 8 end,
        GetIDFromGUID = function() return 777 end,
        GetCreatureIDFromGUID = function() return 777 end,
        GetSexForGUID = function() return 3 end,
        IsNPCObjectOrItem = function() return false end },
    Debug = { runtime = {}, Record = function(self, name, msg)
        self.runtime.stage, self.runtime.message = name, msg
    end, Note = function() end },
    StoriesNarrator = { source = {}, Setup = function() end, Origin = function() return "test" end,
        Enqueue = function(self, data, manual)
            clips[total() + 1] = { data = data, manual = manual }
            env.Debug:Record("queued", "queued by test player")
            return true
        end, Remove = function() end },
    DataModules = {
        EnumerateAddons = function() end,
        HasRegisteredModules = function() return true end,
        HasPendingModules = function() return true end,
        LoadPresentModules = function() packLoads = packLoads + 1 end,
        GetLoadSummary = function() return { failed = 0, detected = 1, loaded = 1 } end,
        GetQuestID = function() error("fuzzy identification is obsolete") end,
        GetQuestLogQuestGiverTypeAndID = function() return nil end },
    Options = { Initialize = function() end },
    GreetingFirst = { Setup = function() end,
        IsOn = function() return greetingOn end,
        Open = function() greetingStarts = greetingStarts + 1 end },
    Followup = { Setup = function() end },
    ReportButton = { Initialize = function() end },
    ContributeButton = { Setup = function() end },
    DialogPlayButton = { Setup = function() end },
}
VoiceOver = setmetatable(env, { __index = _G })
dofile("SoftSpoken/Modules/Stories/QuestEntities.lua")
dofile("SoftSpoken/Modules/Stories/SpeakerResolver.lua")
assert(loadfile("SoftSpoken/Modules/Stories/QuestRuntime.lua"))()
local namespace = {profile=VoiceOver.StoriesProfileDefaults,RegisterCallback=function() end}
SpokenEnv={Persistence={ModuleDB=function(_,name) assert(name=="Stories"); return namespace end,
    character={Stories={hasSeenGossipForNPC={},RecentQuestTitleToID={}}}}}
local addon = VoiceOver.StoriesAddon
eq(VoiceOver.Addon, addon, "legacy Stories controller alias")
addon.OnAddonLoad.EarlyIntegration = function() earlyHooks = earlyHooks + 1 end
addon.OnAddonLoad.LateIntegration = function() lateHooks = lateHooks + 1 end
addon:Initialize()
assert(addon.db==namespace and addon.character==SpokenEnv.Persistence.character.Stories)
local recorder, direct = addon.questEventRecorderFrame, addon.directEventFrame
addon:Initialize()
eq(addon.questEventRecorderFrame, recorder, "recorder initialized once")
eq(addon.directEventFrame, direct, "direct frame initialized once")
assert(addon.questEventRecorderFrame and addon.directEventFrame, "event frames missing")
for _, e in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
    assert(addon.directEventFrame.registered[e], e .. " not directly registered")
    assert(addon.questEventRecorderFrame.registered[e], e .. " not recorded")
end
assert(not addon.autoQuestState and not addon.autoQuestTicker, "watcher state remains")
eq(table.getn(scheduled), 0, "no timers before world entry")
eq(packLoads, 0, "pack load deferred until after world entry")
eq(addon.dataModulesPending, true, "pack load pending")
eq(earlyHooks, 1, "already-loaded integration installed")
eq(lateHooks, 0, "late integration not yet installed")
addon:ADDON_LOADED("ADDON_LOADED", "EarlyIntegration")
addon:ADDON_LOADED("ADDON_LOADED", "LateIntegration")
addon:ADDON_LOADED("ADDON_LOADED", "LateIntegration")
eq(earlyHooks, 1, "early integration installed only once")
eq(lateHooks, 1, "late integration installed only once")

local loader = assert(addon.dataLoaderFrame, "missing world-entry loader")
assert(loader.registered.PLAYER_ENTERING_WORLD, "world-entry event missing")
-- Original Vanilla delivers event arguments through globals rather than self.
loader.scripts.OnEvent()
assert(not loader.registered.PLAYER_ENTERING_WORLD, "world-entry listener retained")
eq(packLoads, 0, "no synchronous world-entry pack load")
eq(table.getn(scheduled), 1, "one deferred pack timer")
eq(scheduled[1][2], 1, "one-second deferred delay")
local timer = table.remove(scheduled, 1)
env.Spoken = { NotifyVoicePacksChanged = function() packNotifications = packNotifications + 1 end }
timer[1]()
eq(packLoads, 1, "packs loaded once after world entry")
eq(packNotifications, 1, "pack change notification")
eq(addon.dataModulesPending, nil, "pending state cleared")
timer[1]()
eq(packLoads, 1, "duplicate deferred callback ignored")
eq(packNotifications, 1, "duplicate callback does not notify")
env.Spoken = nil
eq(table.getn(scheduled), 0, "watcher timers")
local function fire(event)
    panelType = ({QUEST_DETAIL=1,QUEST_PROGRESS=2,QUEST_COMPLETE=3})[event]
    local recorder, direct = addon.questEventRecorderFrame, addon.directEventFrame
    if recorder.registered[event] then recorder.scripts.OnEvent(recorder, event) end
    if direct.registered[event] then direct.scripts.OnEvent(direct, event) end
end

fire("QUEST_DETAIL")
eq(clips[1].data.text, "Offer First Quest", "native offer text")
eq(total(), 1, "offer narration")
eq(clips[1].data.questID, 101, "offer quest ID")
eq(clips[1].data.unitGUID, liveGUID, "shared live GUID")
eq(clips[1].data.speakerKind, 8, "captured speaker kind")
eq(clips[1].data.speakerID, 777, "captured speaker template")
eq(clips[1].data.npcSex, 3, "captured sex")
eq(clips[1].data.portraitGUID, nil, "no separate portrait identity")
fire("QUEST_DETAIL")
eq(total(), 1, "duplicate suppression")

now = now + 1
fire("QUEST_PROGRESS")
eq(clips[2].data.event, 2, "progress sound")
eq(clips[2].data.text, "Progress First Quest", "progress text")

now = now + 1
fire("QUEST_COMPLETE")
eq(clips[3].data.event, 3, "completion sound")
eq(clips[3].data.text, "Reward First Quest", "completion text")

now = now + 1
current = { id = 0, title = "Fallback Quest", npc = "Quest Giver" }
fire("QUEST_DETAIL")
eq(total(), 3, "missing native ID must not guess")
current.id = 202
fire("QUEST_DETAIL")
eq(clips[4].data.questID, 202, "native retry after missing ID")

-- The last automatic stage wins while deferred; closing queues it once.
now = now + 1
current = { id = 303, title = "Deferred Quest", npc = "Quest Giver" }
addon.db.profile.Audio.ReadAfterClose = true
fire("QUEST_DETAIL")
eq(total(), 4, "offer held")
now = now + 1
fire("QUEST_COMPLETE")
eq(total(), 4, "completion held")
fire("QUEST_FINISHED")
eq(total(), 5, "close enqueues last stage")
eq(clips[5].data.event, 3, "last stage wins")
eq(clips[5].data.questID, 303, "deferred ID")
now = now + 1
panelType=1
addon:InvokeQuestHandler("QUEST_DETAIL", "manual", true)
eq(total(), 6, "manual bypasses close hold")
eq(clips[6].manual, true, "manual flag")

addon.db.profile.Audio.ReadAfterClose = false
addon.db.profile.Audio.Autoplay = false
now = now + 1
current = { id = 404, title = "Manual Quest", npc = "Quest Giver" }
fire("QUEST_DETAIL")
eq(total(), 6, "autoplay off")
panelType=1
addon:InvokeQuestHandler("QUEST_DETAIL", "manual", true)
eq(total(), 7, "manual works with autoplay off")

addon.db.profile.Audio.Autoplay = true
greetingOn = true
now = now + 1
current = { id = 505, title = "Greeting Quest", npc = "Quest Giver" }
fire("QUEST_DETAIL")
assert(greetingStarts > 0, "greeting wait must still arm")

local fp = assert(io.open("SoftSpoken/Modules/Stories/QuestRuntime.lua", "r"))
local code = fp:read("*a")
fp:close()
for _, dead in ipairs({ "PollAutomaticQuest", "AUTO_POLL_INTERVAL",
    "questSnapshot", "autoQuestState", "autoQuestTicker" }) do
    assert(not string.find(code, dead, 1, true), "obsolete watcher reference: " .. dead)
end
assert(string.find(code, "Stages:ReadDialog(event)", 1, true),
    "missing native event-time quest identity")
assert(not string.find(code, "pcall(QuestIDFor, event)", 1, true),
    "obsolete event-time ID workaround remains")
-- A4: native removal is ID-based, never title-based, and does not
-- interrupt reward narration. Removing a clip mutates the queue.
local queue = {
    {questID=101,event=1,title="Same title"},
    {questID=101,event=2,title="Same title"},
    {questID=101,event=3,title="Same title"},
    {questID=202,event=1,title="Same title"},
    {questID=101,event=6,title="Same title"},
}
env.Enums.SoundEvent.IsQuestEvent = function(_, event) return event >= 1 and event <= 3 end
env.StoriesNarrator.Queued = function() return queue end
env.StoriesNarrator.Remove = function(_, clip)
    for i, item in ipairs(queue) do
        if item == clip then table.remove(queue, i); return end
    end
end
local removal = assert(addon.classicQuestRemovedFrame)
assert(removal.registered.QUEST_REMOVED)
removal.scripts.OnEvent(removal,"QUEST_REMOVED",0)
eq(#queue,5,"invalid removal has no effect")
removal.scripts.OnEvent(removal,"QUEST_REMOVED",101)
eq(#queue,3,"remove only matching non-reward quest stages")
eq(queue[1].event,3,"reward survives removal")
eq(queue[2].questID,202,"same title on another quest survives")
eq(queue[3].event,6,"follow-up survives removal")

-- Exercise the real follow-up registration and payload routing.
local hooks = 0
env.hooksecurefunc = function() hooks=hooks+1 end
C_QuestLog.GetTitleForQuestID = function(id) return "Quest "..id end
dofile("SoftSpoken/Modules/Stories/Followup.lua")
local followup = env.Followup
local arms, chats = {}, {}
function followup:Arm(kind,id,title)
    arms[#arms+1]={kind=kind,id=id,title=title}
end
function followup:OnChat(event,message,sender,guid)
    chats[#chats+1]={event,message,sender,guid}
end
followup:Setup()
local f=assert(followup.frame)
assert(f.registered.QUEST_ACCEPTED and f.registered.QUEST_TURNED_IN)
eq(hooks,0,"no acceptance or reward button hooks")
followup:Setup()
eq(followup.frame,f,"follow-up registration is idempotent")
f.scripts.OnEvent(f,"QUEST_ACCEPTED",2,101)
eq(arms[1].kind,"start")
eq(arms[1].id,101,"quest ID, not log index")
eq(arms[1].title,"Quest 101")
f.scripts.OnEvent(f,"QUEST_ACCEPTED",2,nil)
eq(#arms,1,"missing quest ID never guesses from log index")
f.scripts.OnEvent(f,"QUEST_TURNED_IN",101,250,30)
eq(arms[2].kind,"end")
eq(arms[2].id,101)
f.scripts.OnEvent(f,"QUEST_TURNED_IN",-1,250,30)
eq(#arms,2,"invalid turn-in ignored")
_G.arg1,_G.arg2=3,303
f.scripts.OnEvent(f,"QUEST_ACCEPTED")
_G.arg1,_G.arg2=nil,nil
eq(arms[3].id,303,"Vanilla global event payload retained")
f.scripts.OnEvent(f,"CHAT_MSG_MONSTER_SAY","A line","NPC",nil,nil,nil,nil,nil,nil,nil,nil,nil,"npc-guid")
eq(#chats,1,"NPC chat still reaches matcher")
eq(chats[1][4],"npc-guid","chat sender GUID retained")
assert(not string.find(code,'hooksecurefunc, "AbandonQuest"',1,true),"obsolete abandonment hook")
print("PASS: Vanilla quest events, native lifecycle payloads, reward preservation, dedup, portrait, defer, manual and greeting without watcher")
