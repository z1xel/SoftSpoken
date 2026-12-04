-- S7: independent character-mask, membership and unique-subtree audit.
-- The fixed registry loads in the exact addon manifest order.
local P="SoftSpoken/Modules/Stories/"
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function equal(a,b,label)
    for id in pairs(a) do assert(b[id],label.." missing "..id) end
    for id in pairs(b) do assert(a[id],label.." unexpected "..id) end
end
SpokenEnv=setmetatable({}, {__index=_G})
local r=dofile("tests/load_location_registry.lua")()
local raceToken,raceID,classToken,classID
UnitRace=function() return raceToken or "Unknown",raceToken,raceID end
UnitClass=function() return classToken or "Unknown",classToken,classID end
GetLocale=function() return "enUS" end
SSCQuestState={SeenIDs=function() return {[99999999]=true} end,
    IsSeen=function(_,id) return id==99999999 end,
    Title=function(_,id,title) return title or tostring(id) end}
dofile(P.."Data/Compendium.lua")
dofile(P.."QuestEntities.lua")
dofile(P.."Compendium/QuestCatalog.lua")
local C=SSCQuestCatalog
local quests=SpokenQuestsCompendium.quests
assert(count(quests)==6646)
local races={{"Human",1},{"Orc",2},{"Dwarf",3},{"NightElf",4},
    {"Scourge",5},{"Tauren",6},{"Gnome",7},{"Troll",8},{"Custom95",95},{"Custom96",96}}
local classes={{"WARRIOR",1},{"PALADIN",2},{"HUNTER",3},{"ROGUE",4},{"PRIEST",5},
    {"SHAMAN",7},{"MAGE",8},{"WARLOCK",9},{"DRUID",11}}
local function bit(mask,position)
    if not mask or not position then return true end
    return math.mod(math.floor(mask/(2^position)),2)==1
end
local function rawLocations(q)
    local out={}
    local function add(ns,value,scope)
        out[assert(r:ResolveContentIdentifier(ns,value,scope))]=true
    end
    if type(q.zones)=="table" and table.getn(q.zones)>0 then
        if q.dungeon then add("instanceMap",q.dungeon,"vanilla_instance_catalog")
        else for _,value in ipairs(q.zones) do add("upstreamUiMap",value,"spoken_classic") end end
    elseif type(q.turtleArea)=="number" and q.turtleArea>0 then
        add("areaTable",q.turtleArea,"tortoise_snapshot")
    end
    return out
end
local assignment={}
for id,q in pairs(quests) do assignment[id]=rawLocations(q) end
local profiles=0
local function audit(race,class,numeric)
    raceToken=race and race[1]
    raceID=race and (numeric or race[2]>90) and race[2] or nil
    classToken=class and class[1]
    classID=class and numeric and class[2] or nil
    local rb=race and (race[2]==95 and 32 or race[2]==96 and 33 or race[2]-1)
    local cb=class and class[2]-1
    local label=(raceToken or "all races").."/"..(classToken or "all classes")
    local expected,locations={[99999999]=true},{}
    for id,q in pairs(quests) do
        if bit(q.races,rb) and bit(q.classes,cb) then
            expected[id]=true
            for loc in pairs(assignment[id]) do
                locations[loc]=locations[loc] or {};locations[loc][id]=true
            end
        end
    end
    local tree=C:BuildTree()
    equal(expected,tree.idSet,label.." roster")
    local direct,unique={},{}
    local function visit(node,owner)
        if node.locationID then
            assert(not unique[node.locationID],label.." duplicate location "..node.locationID)
            unique[node.locationID]=true
            owner=node.locationID
            local entity=assert(r:Get(owner))
            assert(node.label==r:GetName(owner,"enUS"))
            assert(node.entityKind==entity.kind)
        end
        local ids={}
        if node.leaf then
            ids[node.id]=true
            if owner then
                direct[owner]=direct[owner] or {}
                assert(not direct[owner][node.id],label.." duplicate direct quest")
                direct[owner][node.id]=true
            end
        end
        for _,child in ipairs(node.children) do
            for id in pairs(visit(child,owner)) do ids[id]=true end
        end
        equal(ids,node.idSet,label.." subtree "..node.key)
        assert(node.total==count(ids),label.." bad unique count")
        return ids
    end
    visit(tree,nil)
    for loc,ids in pairs(locations) do equal(ids,assert(direct[loc],loc),label.." "..loc) end
    for loc,ids in pairs(direct) do equal(ids,assert(locations[loc],loc),label.." "..loc) end
    profiles=profiles+1
    collectgarbage("collect")
end
audit(nil,nil)
for _,race in ipairs(races) do audit(race,nil) end
for _,class in ipairs(classes) do audit(nil,class) end
-- Combined restrictions and the numeric API path, including high race bits.
audit(races[1],classes[2],true)
audit(races[8],classes[6],true)
audit(races[9],classes[3],true)
audit(races[10],classes[9],true)
assert(profiles==24)
-- Unknown registry still keeps the same total; unavailable refs stay scoped.
raceToken=nil;raceID=nil;classToken=nil;classID=nil
SpokenEnv.Locations=nil
assert(C:BuildTree().total==6647)
SpokenEnv.Locations=r
assert(C:BuildTree().total==6647)
print("PASS: "..profiles.." character profiles, exact raw source memberships, unique subtree counts and registry recovery")
