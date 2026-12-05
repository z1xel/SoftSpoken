-- Full shipped quest corpus and real fixed Octo Locations registry.
-- No native zone-name guessing, quest mutation, or live client dependency.
local function eq(a,b,label) assert(a==b,(label or "value")..": "..tostring(a).." ~= "..tostring(b)) end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function setEqual(a,b,label)
    for k in pairs(a) do assert(b[k],label..": missing "..tostring(k)) end
    for k in pairs(b) do assert(a[k],label..": unexpected "..tostring(k)) end
end
local P="SoftSpoken/Modules/Stories/"
SpokenEnv=setmetatable({Persistence={character={Stories={journal={titles={},seen={},completed={}}}}}},{__index=_G})
dofile("tests/load_location_registry.lua")()
local r=SpokenEnv.Locations
assert(r:IsReady(),r:GetError())
SpokenCompendium={CITY_IN={[1453]=1429,[1454]=1411,[1455]=1426,[1456]=1412,[1457]=1438,[1458]=1420}}
-- Run the existing presentation hierarchy rather than inventing a new one.
local file=assert(io.open("SoftSpoken/Compendium/UI/Compendium.lua","r"))
local source=file:read("*a");file:close()
local hierarchy=assert(string.match(source,"(Compendium%.WORLD = 947.-end)%s+local NAME ="))
local chunk=assert(loadstring(hierarchy))
setfenv(chunk,setmetatable({Compendium=SpokenCompendium},{__index=_G}));chunk()
dofile("SoftSpoken/Compendium/UI/MapNames.lua")
dofile("SoftSpoken/Compendium/UI/DungeonNames.lua")
dofile(P.."Data/Compendium.lua")
assert(SSCTurtleAreaMeta==nil,"legacy area metadata must not load")
-- No class/race filtering for the full-corpus comparison.
UnitRace=function() return "Unknown" end
UnitClass=function() return "Unknown" end
GetLocale=function() return "enUS" end
GetTime=function() return 0 end
C_QuestLog={GetTitleForQuestID=function() return nil end,RequestLoadQuestByID=function() return true end}
CreateFrame=function() return {RegisterEvent=function() end,SetScript=function() end} end
local nativeMapCalls=0
C_Map={GetMapInfo=function() nativeMapCalls=nativeMapCalls+1;return {name="WRONG NATIVE NAME"} end}
dofile(P.."QuestEntities.lua")
dofile(P.."Compendium/QuestState.lua")
dofile(P.."Compendium/QuestCatalog.lua")
local C=SSCQuestCatalog
local quests=SpokenQuestsCompendium.quests
local journal=SpokenEnv.Persistence.character.Stories.journal
-- Existing completed-only quests absent from the static corpus must survive.
local unknown=9999999
journal.completed[unknown]=true
local function Index(tree)
    local nodes,parents={},{}
    local function visit(node,parent)
        if not node.leaf then
            assert(not nodes[node.key],"duplicate group "..node.key)
            nodes[node.key]=node;parents[node.key]=parent and parent.key
        end
        for _,child in ipairs(node.children) do visit(child,node) end
    end
    visit(tree,nil)
    return nodes,parents
end
-- Registry-unavailable mode retains every quest in explicit scoped groups.
SpokenEnv.Locations=nil
local old=C:BuildTree()
local oldNodes,oldParents=Index(old)
SpokenEnv.Locations=r
local tree=C:BuildTree()
local nodes,parents=Index(tree)
eq(count(quests),6646,"quest corpus")
eq(tree.total,6647,"all quests and discovered unknown")
setEqual(tree.idSet,old.idSet,"entire roster")
-- S4 intentionally changes geographic group keys and parents. Preserve
-- nongeographic groups and compare every DIRECT canonical quest assignment
-- rather than requiring the obsolete source hierarchy to remain identical.
for key,node in pairs(oldNodes) do
    if string.find(key,"^section:") or string.find(key,"^sort:") or key=="unknown" then
        local replacement=assert(nodes[key],"lost nongeographic category "..key)
        setEqual(node.idSet,replacement.idSet,"category "..key)
    end
end
local function Direct(tree,unavailable)
    local direct={}
    local function visit(node,owner)
        if not node.leaf and node.kind~="chain" then
            if unavailable and string.find(node.key,"^held:") then owner=node.key
            elseif node.locationID then owner=node.locationID end
        end
        if node.leaf and owner then
            direct[owner]=direct[owner] or {}
            assert(not direct[owner][node.id],"duplicate leaf in "..owner)
            direct[owner][node.id]=true
        end
        for _,child in ipairs(node.children) do visit(child,owner) end
    end
    visit(tree,nil)
    return direct
end
local direct=Direct(tree,false)
local heldDirect=Direct(old,true)
local expected,expectedHeld={},{}
for id,entry in pairs(quests) do
    local function Add(namespace,value,scope)
        local location=assert(r:ResolveContentIdentifier(namespace,value,scope),"unmapped source "..id)
        expected[location]=expected[location] or {}
        expected[location][id]=true
        local key="held:"..namespace..":"..scope..":"..value
        expectedHeld[key]=expectedHeld[key] or {}
        expectedHeld[key][id]=true
    end
    if type(entry.zones)=="table" and table.getn(entry.zones)>0 then
        if entry.dungeon then Add("instanceMap",entry.dungeon,"vanilla_instance_catalog")
        else for _,map in ipairs(entry.zones) do Add("upstreamUiMap",map,"spoken_classic") end end
    elseif type(entry.turtleArea)=="number" and entry.turtleArea>0 then
        Add("areaTable",entry.turtleArea,"tortoise_snapshot")
    end
end
for key,ids in pairs(expected) do setEqual(ids,assert(direct[key],key),"direct "..key) end
for key,ids in pairs(direct) do setEqual(ids,assert(expected[key],key),"direct "..key) end
for key,ids in pairs(expectedHeld) do
    setEqual(ids,assert(heldDirect[key],key),"unavailable "..key)
    eq(oldNodes[key].resolutionStatus,"unavailable")
    eq(oldParents[key],"zones:other")
end
for key,ids in pairs(heldDirect) do setEqual(ids,assert(expectedHeld[key],key),"unavailable "..key) end
local unique={}
for key,node in pairs(nodes) do
    if node.locationID then
        assert(not unique[node.locationID],"duplicate canonical placement "..node.locationID)
        unique[node.locationID]=key
    end
end
-- Rebuilding must preserve exact child ordering and keys.
local function Signature(node,out)
    table.insert(out,node.key)
    for _,child in ipairs(node.children) do Signature(child,out) end
    table.insert(out,"/")
    return out
end
eq(table.concat(Signature(tree,{}),"|"),table.concat(Signature(C:BuildTree(),{}),"|"),
    "deterministic tree order")
eq(nativeMapCalls,0,"upstream map names must never query native C_Map")
eq(SSCQuestState:MapName(1429),"Elwynn Forest")
local geographic,refs,sorts=0,0,0
for id,entry in pairs(quests) do
    local assignments=C:GetLocationAssignments(id)
    for _,a in ipairs(assignments) do
        eq(a.status,"resolved","source status "..id)
        local location=assert(a.location,"missing canonical description "..id)
        local entity=assert(r:Get(a.locationID))
        eq(location.id,a.locationID)
        eq(location.name,r:GetName(a.locationID,"enUS"))
        eq(location.kind,entity.kind)
        eq(location.instanceType,(entity.kind=="raid" or entity.kind=="dungeon") and entity.kind or nil)
        eq(location.iconType,(entity.kind=="arena" or entity.kind=="battleground") and "pvp" or nil)
        local continents=r:GetContinents(a.locationID)
        eq(table.getn(location.continents),table.getn(continents))
        for j,continent in ipairs(continents) do eq(location.continents[j],continent) end
        if a.contextLocationID then
            eq(a.contextLocation.id,a.contextLocationID)
            eq(a.contextLocation.kind,r:Get(a.contextLocationID).kind)
        else eq(a.contextLocation,nil) end
        local src=a.source
        local namespaces={zones={"upstreamUiMap","spoken_classic"},
            dungeon={"instanceMap","vanilla_instance_catalog"},
            turtleArea={"areaTable","tortoise_snapshot"}}
        local scope=assert(namespaces[src.field])
        eq(src.namespace,scope[1]);eq(src.scope,scope[2])
        eq(a.locationID,r:ResolveContentIdentifier(scope[1],src.value,scope[2]))
        eq(a.contextLocationID,a.context and a.context.locationID)
        assert(table.getn(a.provenance)>0)
        if a.context then
            local context=a.context
            local spec=assert(namespaces[context.field])
            eq(context.namespace,spec[1]);eq(context.scope,spec[2])
            eq(context.locationID,r:ResolveContentIdentifier(spec[1],context.value,spec[2]))
            eq(context.status,"resolved","context status "..id)
        end
        for _,evidence in ipairs(a.provenance) do
            eq(evidence.source.locationID,a.locationID)
            eq(evidence.context and evidence.context.locationID,a.contextLocationID)
            if evidence.source.field=="zones" then
                local found=false
                for _,v in ipairs(entry.zones) do if v==evidence.source.value then found=true end end
                assert(found,"unrecorded zone source")
            elseif evidence.source.field=="dungeon" then
                eq(evidence.source.value,entry.dungeon)
                local found=false
                for _,v in ipairs(entry.zones) do if v==evidence.context.value then found=true end end
                assert(found,"unrecorded instance filing")
            else
                eq(evidence.source.value,entry.turtleArea)
            end
        end
    end
    if type(entry.zones)=="table" and table.getn(entry.zones)>0 or
        type(entry.turtleArea)=="number" and entry.turtleArea>0 then
        geographic=geographic+1
        assert(table.getn(assignments)>0,"lost quest geography "..id)
        for _,a in ipairs(assignments) do
            refs=refs+1
            assert(a.locationID and r:Get(a.locationID),"unmapped quest category "..id)
            if a.source.field=="turtleArea" then eq(a.context,nil) end
        end
        assert(C:GeographyLabel(id)~="Place unknown (Turtle/uncatalogued quest)")
    elseif entry.sort then
        sorts=sorts+1
        eq(table.getn(assignments),0,"sort must not resolve to a location")
    end
end
eq(nodes["location:alterac_valley"].iconType,"pvp")
eq(nodes["location:blood_ring"].locationID,"blood_ring")
eq(nodes["location:sunnyglade_valley"].iconType,"pvp")
eq(nodes["location:hyjal"].locationID,"hyjal")
-- Geographic kind is independent of seasonal availability and old filing.
eq(nodes["location:quelthalas"].locationID,"quelthalas")
eq(nodes["location:quelthalas"].kind,"zone")
eq(nodes["location:quelthalas"].idSet[80370],true)
eq(nodes["location:winter_veil_vale"].locationID,"winter_veil_vale")
eq(nodes["location:winter_veil_vale"].kind,"zone")
eq(nodes["location:winter_veil_vale"].instanceType,nil)
eq(nodes["location:winter_veil_vale"].legacySeasonal,nil)
eq(nodes["location:winter_veil_vale"].entityKind,"zone")
eq(nodes["location:winter_veil_vale"].idSet[40743],true)
eq(r:Get("quelthalas").kind,"zone")
eq(r:Get("winter_veil_vale").kind,"zone")
-- Places has separate map keys for these locations, but Stories must retain
-- the original reviewed quest categories and their canonical identities.
eq(r:ByUiMapID(102717),"molten_core","expanded Places Molten Core map")
eq(r:ByUiMapID(100616),"hyjal","expanded Places Hyjal map")
eq(nodes["location:molten_core"].idSet[7487],true,"attunement retains raid filing")
eq(nodes["zone:102717"],nil,"Places raid map does not create a quest zone")
eq(nodes["zone:100616"],nil,"Places region map does not replace quest area")
local assignment=C:GetLocationAssignments(7487)[1]
eq(assignment.locationID,"molten_core")
eq(assignment.source.field,"turtleArea")
eq(assignment.source.value,2717)
eq(assignment.contextLocationID,nil)
eq(assignment.context,nil)
eq(assignment.status,"resolved")
eq(assignment.location.kind,"raid")
eq(assignment.location.instanceType,"raid")
eq(table.getn(assignment.location.continents),0,"raid access does not imply containment")
eq(assignment.contextLocation,nil)
eq(C:GeographyLabel(7487),r:GetName("molten_core","enUS"))
eq(nodes["location:blackrock_mountain"].locationID,"blackrock_mountain")
eq(nodes["location:hateforge_quarry"].locationID,"hateforge_quarry")
eq(nodes["location:hateforge_quarry"].instanceType,"dungeon")
eq(nodes["location:tower_of_karazhan"].instanceType,"raid")
eq(nodes["location:shadowfang_keep"].locationID,"shadowfang_keep")
eq(nodes["location:zulfarrak"].locationID,"zulfarrak")
eq(r:ByAreaID(209),"shadowfang_keep")
eq(r:ByInstanceMapID(209),"zulfarrak")
-- All Blackrock instances share the mountain rather than choosing one zone.
for _,id in ipairs({"blackrock_depths","blackrock_spire","molten_core","blackwing_lair"}) do
    eq(parents["location:"..id],"location:blackrock_mountain")
end
eq(parents["location:blackrock_mountain"],"location:eastern_kingdoms")
eq(parents["location:tower_of_karazhan"],"location:deadwind_pass.karazhan")
eq(parents["location:deadwind_pass.karazhan"],"location:deadwind_pass")
eq(parents["location:stormwrought_ruins"],"location:balor")
eq(parents["location:stormwind_vault"],"location:elwynn_forest")
eq(parents["location:stormwind_stockade"],"location:stormwind_city")
eq(parents["location:stormwind_city"],"location:elwynn_forest")
eq(parents["location:timbermaw_hold"],"location:timbermaw_hold.exterior")
eq(parents["location:timbermaw_hold.exterior"],"location:kalimdor")
eq(parents["location:winter_veil_vale"],"zones:other")
eq(parents["location:caverns_of_time.exterior"],"location:tanaris")
eq(parents["location:grim_reaches"],"location:eastern_kingdoms")
-- The place identity is independent of the source filing context.
eq(nodes["location:molten_core"].contextLocationID,"blackrock_mountain")
assert(not r:IsWithin("molten_core","blackrock_mountain"))
eq(nodes["location:molten_core"].idSet[7487],true)
eq(nodes["dungeon:1427:409"],nil)

-- Every resolved presentation node gets its classification from the entity,
-- not from its old numeric category type or source metadata.
for key,node in pairs(nodes) do
    if node.locationID then
        local entity=assert(r:Get(node.locationID))
        eq(node.entityKind,entity.kind,key.." entity kind")
        eq(node.label,r:GetName(node.locationID,"enUS"),key.." name")
        eq(node.instanceType,(entity.kind=="raid" or entity.kind=="dungeon") and entity.kind or nil,key.." instance")
        eq(node.iconType,(entity.kind=="arena" or entity.kind=="battleground") and "pvp" or nil,key.." PvP")
    end
end
-- No runtime dependence on old metadata or shared UI name tables.
local savedCompendium=SpokenCompendium
local savedMap=SSCQuestState.MapName
SpokenCompendium=nil
SSCQuestState.MapName=function() error("legacy map name called") end
local authoritative=Index(C:BuildTree())
eq(authoritative["location:hateforge_quarry"].label,r:GetName("hateforge_quarry","enUS"))
eq(authoritative["location:hateforge_quarry"].instanceType,"dungeon")
eq(C:GeographyLabel(7487),r:GetName("molten_core","enUS"))
SpokenCompendium=savedCompendium
SSCQuestState.MapName=savedMap
eq(nodes["unknown"].idSet[unknown],true)
eq(journal.completed[unknown],true)
eq(count(journal.seen),0);eq(count(journal.titles),0)
-- New corpus data with unknown keys must be held, never translated using
-- a numerically equal native AreaTable or instanceMap ID.
quests[unknown+1]={"held snapshot area",turtleArea=87}
quests[unknown+2]={"non-geographic sort",sort=209}
quests[unknown+3]={"held upstream map",zones={616}}
quests[unknown+4]={"same quest repeated",zones={1429,1429}}
quests[unknown+5]={"multi-zone quest",zones={1429,1436}}
local held=C:GetLocationAssignments(unknown+1)[1]
eq(held.status,"unknown");eq(held.locationID,nil);eq(held.location,nil)
eq(held.source.scope,"tortoise_snapshot");eq(held.source.value,87)
eq(table.getn(C:GetLocationAssignments(unknown+2)),0)
local heldMap=C:GetLocationAssignments(unknown+3)[1]
eq(heldMap.status,"unknown");eq(heldMap.locationID,nil)
eq(heldMap.source.scope,"spoken_classic")
local duplicate=C:GetLocationAssignments(unknown+4)
eq(table.getn(duplicate),1);eq(table.getn(duplicate[1].provenance),2)
eq(duplicate[1].locationID,"elwynn_forest")
eq(table.getn(C:GetLocationAssignments(unknown+5)),2)
-- No native fallback, no persistence, no stale result after registry changes.
SpokenEnv.Locations=nil
local unavailable=C:GetLocationAssignments(7487)[1]
eq(unavailable.status,"unavailable");eq(unavailable.locationID,nil);eq(unavailable.location,nil)
eq(unavailable.context,nil)
SpokenEnv.Locations=r
eq(C:GetLocationAssignments(7487)[1].status,"resolved")
local fresh=C:GetLocationAssignments(7487)
fresh[1].source.value=0
fresh[1].location.name="changed"
eq(C:GetLocationAssignments(7487)[1].location.name,r:GetName("molten_core","enUS"))
eq(C:GetLocationAssignments(7487)[1].source.value,2717)
eq(quests[7487].turtleArea,2717)
local updated=C:BuildTree()
eq(updated.total,6652)
local n=Index(updated)
eq(n["held:areaTable:tortoise_snapshot:87"].locationID,nil)
eq(n["held:areaTable:tortoise_snapshot:87"].resolutionStatus,"unknown")
eq(n["sort:209"].locationID,nil)
eq(n["held:upstreamUiMap:spoken_classic:616"].locationID,nil)
eq(n["location:elwynn_forest"].idSet[unknown+5],true)
eq(n["location:westfall"].idSet[unknown+5],true)
eq(updated.idSet[unknown+5],true)
-- Registry-unavailable and unknown data have the same explicit groups.
SpokenEnv.Locations=nil
local unavailableTree=C:BuildTree()
local unavailableNodes,unavailableParents=Index(unavailableTree)
eq(unavailableTree.total,6652)
eq(unavailableNodes["held:areaTable:tortoise_snapshot:87"].resolutionStatus,"unavailable")
eq(unavailableParents["held:areaTable:tortoise_snapshot:87"],"zones:other")
eq(unavailableNodes["held:areaTable:tortoise_snapshot:2717"].idSet[7487],true)
SpokenEnv.Locations=r
-- Raw zone context still survives where the quest actually provides it.
local contextQuest=unknown+6
quests[contextQuest]={"instance with two source contexts",zones={1427,1428},dungeon=409}
local a=C:GetLocationAssignments(contextQuest)
eq(table.getn(a),2)
eq(a[1].locationID,"molten_core");eq(a[1].contextLocationID,"searing_gorge")
eq(a[2].locationID,"molten_core");eq(a[2].contextLocationID,"burning_steppes")
local merged=C:BuildTree()
eq(merged.total,6653)
eq(Direct(merged,false).molten_core[contextQuest],true)
print("PASS: Stories canonical navigation, "..geographic.." geographical quests, "..refs.." category memberships, "..sorts.." sort-only quests; all canonical direct memberships, nongeographic rosters and unknown history retained")
