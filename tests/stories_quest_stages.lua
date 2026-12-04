-- Q3: shared quest stage contract, public event IDs and source independence.
local P="SoftSpoken/Modules/Stories/"
local function eq(a,b,label)
    assert(a==b,(label or "value")..": "..tostring(a).." ~= "..tostring(b))
end
VoiceOver=setmetatable({}, {__index=_G})
dofile(P.."QuestEntities.lua")
dofile(P.."Enums.lua")
local E=SSCQuestEntities
local S=E.Stages
local events=VoiceOver.Enums.SoundEvent
local expected={
    {"accept","QuestAccept","QUEST_DETAIL","GetQuestText","Description","quest-accept"},
    {"progress","QuestProgress","QUEST_PROGRESS","GetProgressText","Progress","quest-progress"},
    {"complete","QuestComplete","QUEST_COMPLETE","GetRewardText","Completion","quest-complete"},
}
local keys=S:Keys()
eq(table.getn(keys),3)
for i,row in ipairs(expected) do
    local key=row[1]
    local spec=S:Get(key)
    eq(keys[i],key);eq(spec.key,key);eq(spec.event,i)
    eq(spec.event,events[row[2]]);eq(spec.dialogEvent,row[3])
    eq(spec.textGetter,row[4]);eq(spec.label,row[5]);eq(spec.bullet,row[6])
    eq(S:ForEvent(spec.event).key,key)
    eq(S:ForDialogEvent(spec.dialogEvent).key,key)
    eq(S:Event(key),i)
    eq(events:IsQuestEvent(spec.event),true)
    local ref=E:GetStage(7487,key)
    eq(ref.catalogued,false);eq(ref.questID,7487);eq(ref.stage,key)
    eq(ref.audioKey,"7487-"..key);eq(ref.reportTarget,"quest/7487/"..key)
    eq(table.getn(ref.participants),0)
    spec.key="mutated";eq(S:Get(key).key,key)
end
keys[1]="mutated";eq(S:Keys()[1],"accept")
for _,event in ipairs({events.QuestGreeting,events.Gossip,events.QuestFollowup,99}) do
    eq(S:ForEvent(event),nil);eq(events:IsQuestEvent(event),false)
end
eq(S:ForDialogEvent("QUEST_FINISHED"),nil)
eq(S:Reference(0,"accept"),nil);eq(S:Reference(-1,"accept"),nil)
eq(S:Reference(1.5,"accept"),nil);eq(S:Reference(nil,"accept"),nil)
eq(S:Reference(7487,"gossip"),nil)
eq(E:GetStage(7487,"gossip"),nil)
dofile(P.."Data/Compendium.lua")
local count=0
for id in E:Each() do
    for _,key in ipairs(S:Keys()) do
        local stage=E:GetStage(id,key,"Alliance")
        eq(stage.catalogued,true);eq(stage.questID,id);eq(stage.stage,key)
        eq(stage.audioKey,string.format("%d-%s",id,key))
        eq(stage.reportTarget,string.format("quest/%d/%s",id,key))
        local candidates=E:GetSpeakerCandidates(id,key,"Alliance")
        eq(table.getn(stage.participants),table.getn(candidates))
        for i,p in ipairs(candidates) do eq(stage.participants[i].key,p.key) end
        count=count+1
    end
end
eq(count,6646*3)
local accept=E:GetStage(2954,"accept")
local complete=E:GetStage(2954,"complete")
eq(accept.participants[1].key,"creature:7918")
eq(table.getn(complete.participants),2)
eq(complete.participants[2].key,"gameobject:142343")
SpokenQuestsCompendium=nil
eq(E:GetStage(2954,"complete").catalogued,false)
eq(E:GetStage(2954,"complete").audioKey,"2954-complete")
print("PASS: "..count.." quest-stage references, public event/filename/report parity, typed candidates, unknown quests and stage isolation")
