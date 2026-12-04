-- Q2: all shipped participant relationships and stage outcomes against the
-- pre-Q2 source-selection rules. No pack or UI dependency for entity queries.
local P="SoftSpoken/Modules/Stories/"
local function eq(a,b,label)
    assert(a==b,(label or "value")..": "..tostring(a).." ~= "..tostring(b))
end
dofile(P.."QuestEntities.lua")
local E=SSCQuestEntities
eq(table.getn(E:GetParticipants(7487)),0)
dofile(P.."Data/Compendium.lua")
local quests=SpokenQuestsCompendium.quests
local fields={
    starter={"starter","creature"},starterObject={"starter","gameobject"},
    starterItem={"starter","item"},starterAlliance={"starter","creature","Alliance"},
    starterHorde={"starter","creature","Horde"},starters={"starter","creature",nil,true},
    ender={"ender","creature"},enderObject={"ender","gameobject"},
    enders={"ender","creature",nil,true},enderObjects={"ender","gameobject",nil,true},
}
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function Key(field,id) return field..":"..id end
local function Positive(value)
    local id=tonumber(value)
    return id and id>0 and id==math.floor(id) and id or nil
end
-- Independent oracle matching shipped pre-Q2 speaker behavior, including
-- the alternative-list and same-giver fallbacks; no changes to source data.
local function Old(q,stage,faction)
    local multiple
    if stage=="accept" then multiple=q.starters
    else
        if type(q.enderObjects)=="table" then
            multiple={}
            for _,id in ipairs(q.enders or {}) do table.insert(multiple,id) end
            for _,id in ipairs(q.enderObjects) do table.insert(multiple,{kind="gameobject",id=id}) end
        else multiple=q.enders end
        if not multiple and not q.ender and not q.enderObject then multiple=q.starters end
    end
    if type(multiple)=="table" and table.getn(multiple)>1 then
        local result={}
        for _,p in ipairs(multiple) do
            table.insert(result,type(p)=="table" and p.kind..":"..p.id or "creature:"..p)
        end
        return table.concat(result,",")
    end
    if stage~="accept" then
        if Positive(q.ender) then return "creature:"..q.ender end
        if Positive(q.enderObject) then return "gameobject:"..q.enderObject end
    end
    if faction=="Alliance" and Positive(q.starterAlliance) then return "creature:"..q.starterAlliance end
    if faction=="Horde" and Positive(q.starterHorde) then return "creature:"..q.starterHorde end
    if Positive(q.starter) then return "creature:"..q.starter end
    if Positive(q.starterObject) then return "gameobject:"..q.starterObject end
    if Positive(q.starterItem) then return "item:"..q.starterItem end
    return ""
end
local identities,relationships,records,without,checks={},0,0,0,0
for id,q in pairs(quests) do
    records=records+1
    local expected={}
    for field,spec in pairs(fields) do
        local values=spec[4] and (q[field] or {}) or {q[field]}
        for _,value in ipairs(values) do
            local p=Positive(value)
            if p then expected[Key(field,p)]=(expected[Key(field,p)] or 0)+1 end
        end
    end
    local list=E:GetParticipants(id)
    eq(table.getn(E:Get(id).participants),table.getn(list))
    if table.getn(list)==0 then without=without+1 end
    for _,p in ipairs(list) do
        relationships=relationships+1;identities[p.key]=true
        local spec=assert(fields[p.sourceField])
        eq(p.role,spec[1]);eq(p.kind,spec[2]);eq(p.faction,spec[3])
        eq(p.alternative,spec[4] or false);eq(p.key,p.kind..":"..p.id)
        local key=Key(p.sourceField,p.id)
        assert(expected[key] and expected[key]>0,"invented participant "..id..":"..key)
        expected[key]=expected[key]-1
        local identity=E:GetParticipant(p.kind,p.id)
        eq(identity.key,p.key);eq(identity.role,nil);eq(identity.faction,nil)
    end
    for key,n in pairs(expected) do eq(n,0,"missing "..id..":"..key) end
    for _,faction in ipairs({"Alliance","Horde","Unknown"}) do
        for _,stage in ipairs({"accept","progress","complete"}) do
            local keys={}
            for _,p in ipairs(E:GetSpeakerCandidates(id,stage,faction)) do table.insert(keys,p.key) end
            eq(table.concat(keys,","),Old(q,stage,faction),id..":"..stage..":"..faction)
            checks=checks+1
        end
    end
end
eq(records,6646);eq(without,1906);eq(count(identities),2321)
eq(checks,6646*9)
-- Synthetic typed collisions, single alternative, duplicates and faction
-- fallback cannot confuse object/item/creature namespaces.
SpokenQuestsCompendium={quests={
    [1]={starter=77,enderObject=77},
    [2]={starterItem=77},
    [3]={starters={77}},
    [4]={starters={77,77}},
    [5]={starterAlliance=77,starterHorde=88},
    [6]={starters={77,88},enders={77},enderObjects={77}},
    [7]={starter=-1,ender=99},
},npcNames={[77]="NPC"},objectNames={[77]="Object"},itemNames={[77]="Item"}}
eq(E:GetParticipant("creature",77).baseName,"NPC")
eq(E:GetParticipant("gameobject",77).baseName,"Object")
eq(E:GetParticipant("item",77).baseName,"Item")
eq(E:GetParticipant("invalid",77),nil)
eq(E:GetParticipant("creature",-1),nil)
eq(E:GetSpeakerCandidates(1,"accept")[1].key,"creature:77")
eq(E:GetSpeakerCandidates(1,"complete")[1].key,"gameobject:77")
eq(E:GetSpeakerCandidates(2,"accept")[1].key,"item:77")
eq(E:GetSpeakerCandidates(3,"accept")[1].key,"creature:77")
eq(table.getn(E:GetSpeakerCandidates(4,"accept")),1)
eq(table.getn(E:GetParticipants(4)),2)
eq(table.getn(E:GetSpeakerCandidates(5,"accept")),0)
eq(E:GetSpeakerCandidates(5,"complete","Horde")[1].key,"creature:88")
local mixed=E:GetSpeakerCandidates(6,"complete")
eq(table.getn(mixed),2);eq(mixed[1].key,"creature:77");eq(mixed[2].key,"gameobject:77")
eq(table.getn(E:GetSpeakerCandidates(7,"accept")),0)
eq(E:GetSpeakerCandidates(7,"complete")[1].key,"creature:99")
local p=E:GetParticipants(1);p[1].id=500
eq(E:GetParticipants(1)[1].id,77)
local name=E:GetParticipant("creature",77);name.baseName="changed"
eq(E:GetParticipant("creature",77).baseName,"NPC")
SpokenQuestsCompendium=nil
eq(table.getn(E:GetParticipants(1)),0)
eq(table.getn(E:GetSpeakerCandidates(1,"accept")),0)
eq(E:GetParticipant("creature",77).baseName,nil)
print("PASS: "..records.." quests, "..relationships.." source relationships, "..count(identities).." typed participants, "..without.." unassigned quests, "..checks.." legacy stage/faction outcomes")
