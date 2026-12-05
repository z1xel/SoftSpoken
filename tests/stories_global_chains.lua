-- S6: full corpus graph plus real QuestsTab adapter with a mock list/page.
local function eq(a,b,label) assert(a==b,(label or "value")..": "..tostring(a).." ~= "..tostring(b)) end
local P="SoftSpoken/Modules/Stories/"
local seen,completed,settings,voice={},{},{foundOnly=false,voicedOnly=false,unlock=false},{}
local race,class
UnitRace=function() return race or "Unknown",race end
UnitClass=function() return class or "Unknown",class end
GetLocale=function() return "enUS" end
SSCQuestState={revision=0,SeenIDs=function() return seen end,
    Title=function(_,id,title) return title or tostring(id) end,
    IsSeen=function(_,id) return seen[id] end,IsCompleted=function(_,id) return completed[id] end,
    IsActive=function() return false end,SeedActive=function() end,ReadLog=function() end,
    Setting=function(_,key,value) if value~=nil then settings[key]=value end;return settings[key] end}
dofile(P.."Data/Compendium.lua")
dofile(P.."QuestEntities.lua")
dofile(P.."Compendium/QuestCatalog.lua")
local C=SSCQuestCatalog
local quests=SpokenQuestsCompendium.quests
local checked,edges,missing,cycles,groups={ },0,0,0,0
for id,q in pairs(quests) do
    local chain=C:GetQuestChain(id)
    if q.prev then
        assert(chain,"lost predecessor reference "..id)
        if quests[q.prev] then
            edges=edges+1
            eq(C:GetQuestChain(q.prev).id,chain.id)
        else missing=missing+1 end
    end
    if chain and not checked[chain.id] then
        checked[chain.id]=true;groups=groups+1
        if chain.cycle then cycles=cycles+1 end
        local byID={}
        for i,m in ipairs(chain.members) do
            assert(not byID[m.id],"repeated chain member")
            byID[m.id]=m
            eq(C:GetQuestChain(m.id).id,chain.id)
            if m.previousID then
                assert(byID[m.previousID],"predecessor must precede descendant")
                eq(m.depth,byID[m.previousID].depth+1)
                eq(quests[m.id].prev,m.previousID)
            elseif m.missingPreviousID then
                eq(quests[m.id].prev,m.missingPreviousID)
                eq(quests[m.missingPreviousID],nil)
            end
        end
    end
end
eq(edges,3392);eq(missing,3);eq(cycles,0)
eq(C:GetQuestChain(17).id,C:GetQuestChain(2500).id)
local first=C:GetQuestChain(17)
first.members[1].id=-1
assert(C:GetQuestChain(17).members[1].id~=-1)
-- Cross-zone, branched, filtered and malformed fixtures. Unknown geography
-- is deliberate: this graph must not depend on registry availability.
SpokenQuestsCompendium={quests={
    [10]={"Root",zones={1429}},
    [20]={"Branch A",zones={1436},prev=10},
    [30]={"Branch B",turtleArea=2717,prev=10},
    [21]={"A followup",zones={1436},prev=20},
    [31]={"Restricted branch",zones={1429},prev=30,classes=2},
    [40]={"Missing parent A",prev=999},
    [41]={"Missing parent B",prev=999},
    [50]={"Cycle A",prev=51},[51]={"Cycle B",prev=50},
    [52]={"Cycle child",prev=51},[60]={"Standalone"},
},sorts={}}
race="Human";class="WARRIOR"
local chain=C:GetQuestChain(30)
eq(chain.id,10)
eq(table.getn(chain.members),5)
eq(chain.members[1].id,10);eq(chain.members[1].branchCount,2)
eq(chain.members[2].id,20);eq(chain.members[3].id,21)
eq(chain.members[4].id,30);eq(chain.members[5].id,31)
eq(C:GetQuestChain(40).members[1].missingPreviousID,999)
assert(C:GetQuestChain(40).id~=C:GetQuestChain(41).id)
eq(C:GetQuestChain(52).id,50);eq(C:GetQuestChain(51).cycle,true)
eq(table.getn(C:GetQuestChain(50).members),3)
eq(C:GetQuestChain(60),nil)
local tree=C:BuildTree()
eq(tree.total,10);eq(tree.idSet[31],nil)
-- Exercise actual adapter, subtitle click, filters and guarded selection.
local def,listOpts,pageEntry
local list={inset={},Render=function(self) self.items=listOpts.build() end,
    ClearSearch=function() end,ScrollToSelection=function() end,ScrollTo=function() end}
SpokenCompendium={
    Register=function(_,_,d) def=d end,Tab=function() end,
    NewList=function(_,opts) listOpts=opts;return list end,
    CreatePagePane=function() return {},{frame={},Show=function(_,entry) pageEntry=entry end} end,
}
SSCLorePage={CreateLorePage=function() end}
VoiceOver={SpeakerResolver={ResolveQuest=function(_,req) return req,voice[req.questID] end},
    Enums={SoundEvent={QuestAccept=1,QuestProgress=2,QuestComplete=3}}}
dofile(P.."Compendium/QuestsTab.lua")
def.build({})
local T=SSCQuestsTab
seen[20]=true;seen[10]=true;completed[10]=true
T:Select({leaf=true,id=20})
eq(pageEntry.title,"Branch A");assert(pageEntry.onSubtitle)
pageEntry.onSubtitle()
local function Rows()
    local result={}
    for _,row in ipairs(T:BuildRows()) do if row.leaf then result[row.id]=row end end
    return result
end
local rows=Rows()
eq(rows[31],nil);assert(rows[10] and rows[20] and rows[21] and rows[30])
eq(rows[30].locked,true);eq(rows[10].locked,false)
eq(rows[20].depth,2);eq(rows[30].depth,2)
eq(rows[21].depth,2)
-- Reject forged cross-chain selections even if the quest exists and is unlocked.
settings.unlock=true
T:Select({leaf=true,id=40});eq(pageEntry.title,"Branch A")
settings.unlock=false
T:Select({leaf=true,id=30});eq(pageEntry.title,"Branch A")
settings.unlock=true
T:Select({leaf=true,id=30});eq(pageEntry.title,"Branch B")
T:Select({leaf=true,id=31});eq(pageEntry.title,"Branch B")
settings.foundOnly=true
rows=Rows();assert(rows[10] and rows[20]);eq(rows[21],nil);eq(rows[30],nil)
eq(rows[20].depth,1,"hidden branches must not influence indentation")
settings.voicedOnly=true;voice[20]=true
rows=Rows();assert(rows[20]);eq(rows[10],nil)
settings.foundOnly=false;settings.voicedOnly=false
settings.unlock=false;T:Refresh()
eq(pageEntry.title,"Stories")
T:Select({leaf=true,id=20})
pageEntry.onSubtitle()
local back=T:BuildRows()[1];eq(back.chainBack,true)
T:Select(back);eq(T:BuildRows()[1].chainBack,nil)
eq(C:BuildTree().total,10)
-- No journal revision change: recover canonical navigation on registry
-- readiness, and invalidate the tree on character or corpus changes.
local function HasGroup(key)
    for _,row in ipairs(T:BuildRows()) do if row.key==key then return true end end
end
eq(HasGroup("location:eastern_kingdoms"),nil)
SpokenEnv=setmetatable({}, {__index=_G})
local registry=dofile("tests/load_location_registry.lua")()
eq(HasGroup("location:eastern_kingdoms"),true)
SpokenEnv.Locations=nil
eq(HasGroup("location:eastern_kingdoms"),nil)
SpokenEnv.Locations=registry
settings.unlock=true
class="PALADIN"
T:Select({leaf=true,id=31})
eq(pageEntry.title,"Restricted branch")
class="WARRIOR"
T:Refresh();eq(pageEntry.title,"Stories")
T:Select({leaf=true,id=20})
eq(pageEntry.title,"Branch A")
SpokenQuestsCompendium={quests={[100]={"Replacement",zones={1429}}},sorts={}}
T:Refresh();eq(pageEntry.title,"Stories")
T:Select({leaf=true,id=100});eq(pageEntry.title,"Replacement")
SpokenQuestsCompendium=nil
T:Refresh();eq(pageEntry.subtitle,"Missing companion data")
eq(table.getn(T:BuildRows()),0)
print("PASS: "..groups.." global chains, "..edges.." known links, "..missing.." missing predecessors; cross-zone chain navigation, branching and access guards")
