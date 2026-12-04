-- E1: effective registry instance entrance coverage and semantic isolation.
SpokenEnv=setmetatable({}, {__index=_G})
local r,data=dofile("tests/load_location_registry.lua")()
local instances,edges=0,0
for id,e in pairs(data.view.entities) do
    local targets=r:GetRelations(id,"entranceIn")
    if e.kind=="dungeon" or e.kind=="raid" then
        instances=instances+1
        assert(table.getn(targets)>0,"missing entrance context: "..id)
    else
        assert(table.getn(targets)==0,"unexpected entrance source: "..id)
    end
    local seen={}
    for _,target in ipairs(targets) do
        edges=edges+1
        assert(r:Get(target) and target~=id and not seen[target],"invalid entrance: "..id)
        assert(not r:IsWithin(target,id),"entrance target inside its own instance: "..id)
        seen[target]=true
    end
end
assert(instances==40 and edges==44,"reviewed coverage changed; update entrance ledger")
local function expect(id,...)
    local actual=r:GetRelations(id,"entranceIn")
    local wanted={...}
    table.sort(wanted)
    assert(table.getn(actual)==table.getn(wanted),id.." entrance count")
    for i,v in ipairs(wanted) do assert(actual[i]==v,id.." entrance target") end
end
expect("molten_core","blackrock_depths","blackrock_mountain")
expect("blackwing_lair","blackrock_mountain","blackrock_spire")
expect("stormwind_vault","mirror_lake","stormwind_city")
expect("stormwrought_ruins","stormwrought_castle","treacherous_crags")
expect("emerald_sanctum","emerald_gateway")
expect("timbermaw_hold","timbermaw_hold.exterior")
expect("sunken_temple","sunken_temple.exterior")
expect("onyxias_lair","onyxias_lair.exterior")
expect("stormwind_stockade","stormwind_stockade.exterior")
expect("winter_veil_vale")
assert(not r:IsWithin("molten_core","blackrock_depths"))
assert(not r:IsWithin("molten_core","blackrock_mountain"))
assert(not r:IsWithin("blackwing_lair","blackrock_spire"))
assert(not r:IsWithin("stormwind_vault","stormwind_city"))
assert(r:GetParent("molten_core")==nil)
assert(r:IsWithin("timbermaw_hold.exterior","azshara"))
assert(r:IsWithin("timbermaw_hold.exterior","moonwhisper_coast"))
assert(r:ByInstanceMapID(409)=="molten_core")
assert(r:ByAreaID(1477)=="sunken_temple.exterior")
assert(r:ByInstanceMapID(109)=="sunken_temple")
print("PASS: "..instances.." dungeon/raid entities, "..edges.." directional entrance edges")
