-- Q1: complete source-adapter contract; no UI, packs or persistence.
local P="SoftSpoken/Modules/Stories/"
local function eq(a,b,label)
    assert(a==b,(label or "value")..": "..tostring(a).." ~= "..tostring(b))
end
SpokenEnv=setmetatable({}, {__index=_G})
local r=dofile("tests/load_location_registry.lua")()
dofile(P.."QuestEntities.lua")
local E=SSCQuestEntities
eq(E:SourceToken(),nil)
eq(E:Get(7487),nil)
dofile(P.."Data/Compendium.lua")
local raw=SpokenQuestsCompendium.quests
local count=0
for id,entity in E:Each() do
    local source=assert(raw[id])
    count=count+1
    eq(entity.id,id);eq(entity.baseTitle,source[1]);eq(E:BaseTitle(id),source[1])
    eq(entity.catalogue.sortID,source.sort)
    eq(entity.eligibility.raceMask,source.races);eq(entity.eligibility.classMask,source.classes)
    eq(entity.previousID,source.prev);eq(entity.noText,source.notext)
    if type(source.name)=="number" then eq(entity.chainLabel.questID,source.name)
    elseif type(source.name)=="table" then
        for k,v in pairs(source.name) do eq(entity.chainLabel.names[k],v) end
    else eq(entity.chainLabel,nil) end
    local refs=entity.catalogue.references
    local expected=0
    if type(source.zones)=="table" and table.getn(source.zones)>0 then
        expected=table.getn(source.zones)
        for i,zone in ipairs(source.zones) do
            local ref=refs[i]
            if source.dungeon then
                eq(ref.source.value,source.dungeon);eq(ref.source.namespace,"instanceMap")
                eq(ref.source.scope,"vanilla_instance_catalog")
                eq(ref.context.value,zone);eq(ref.context.namespace,"upstreamUiMap")
                eq(ref.context.scope,"spoken_classic")
            else
                eq(ref.source.value,zone);eq(ref.source.namespace,"upstreamUiMap")
                eq(ref.source.scope,"spoken_classic");eq(ref.context,nil)
            end
        end
    elseif type(source.turtleArea)=="number" and source.turtleArea>0 then
        expected=1
        eq(refs[1].source.value,source.turtleArea);eq(refs[1].source.namespace,"areaTable")
        eq(refs[1].source.scope,"tortoise_snapshot");eq(refs[1].context,nil)
    end
    eq(table.getn(refs),expected)
    for _,a in ipairs(E:GetLocationAssignments(id)) do
        eq(a.status,"resolved")
        eq(a.locationID,r:ResolveContentIdentifier(a.source.namespace,a.source.value,a.source.scope))
    end
end
eq(count,6646)
local q=E:Get(7487)
eq(q.id,7487)
eq(E:GetLocationAssignments(7487)[1].locationID,"molten_core")
q.catalogue.references[1].source.value=0
q.eligibility.raceMask=-1
eq(E:Get(7487).catalogue.references[1].source.value,2717)
eq(raw[7487].turtleArea,2717)
SpokenEnv.Locations=nil
eq(E:GetLocationAssignments(7487)[1].status,"unavailable")
SpokenEnv.Locations=r
eq(E:GetLocationAssignments(7487)[1].status,"resolved")
local old=E:SourceToken()
SpokenQuestsCompendium={quests={[7487]={"Replacement",zones={1429,1429},name={enUS="Chain"}}},sorts={}}
assert(E:SourceToken()~=old);eq(E:Get(7487).baseTitle,"Replacement")
local replacement=E:GetLocationAssignments(7487)
eq(table.getn(replacement),1);eq(table.getn(replacement[1].provenance),2)
eq(replacement[1].locationID,"elwynn_forest")
local entry=E:Get(7487)
entry.chainLabel.names.enUS="mutated"
eq(E:Get(7487).chainLabel.names.enUS,"Chain")
eq(E:Get(17),nil)
SpokenQuestsCompendium=nil
eq(E:SourceToken(),nil);eq(E:Get(7487),nil)
local iterate=E:Each();eq(iterate(),nil);eq(iterate(),nil)
print("PASS: "..count.." normalized quest entities, source references, independent lifecycle and source non-mutation")
