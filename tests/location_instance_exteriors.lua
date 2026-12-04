-- E2: effective exterior coverage and explicit dispositions for all instances.
SpokenEnv=setmetatable({}, {__index=_G})
local r,data=dofile("tests/load_location_registry.lua")()
-- Keep an explicit list of instances where a distinct outdoor identity is
-- not justified by the current evidence, rather than forcing one per raid.
local without={
    ahnqiraj_temple=true,blackrock_depths=true,blackrock_spire=true,
    blackwing_lair=true,crescent_grove=true,emerald_sanctum=true,
    molten_core=true,naxxramas=true,ragefire_chasm=true,
    stormwind_vault=true,windhorn_canyon=true,
}
local function has(list,value)
    for _,v in ipairs(list) do if v==value then return true end end
    return false
end
local instances,covered,edges,held=0,0,0,0
for id,e in pairs(data.view.entities) do
    if e.kind=="dungeon" or e.kind=="raid" then
        instances=instances+1
        local ext=r:GetRelations(id,"hasExterior")
        if without[id] then
            held=held+1
            assert(table.getn(ext)==0,"review the exterior disposition: "..id)
        else
            assert(table.getn(ext)>0,"missing exterior decision: "..id)
            covered=covered+1
        end
        for _,outside in ipairs(ext) do
            edges=edges+1
            local entity=assert(r:Get(outside))
            assert(entity.kind~="dungeon" and entity.kind~="raid")
            assert(has(r:GetRelations(outside,"exteriorOf"),id),"missing forward relation")
            assert(not r:IsWithin(outside,id),"exterior is inside instance: "..id)
            assert(not r:IsWithin(id,outside),"exterior relationship implies containment: "..id)
        end
    end
end
assert(instances==40 and covered==29 and edges==29 and held==11,"update E2 review ledger")
local function only(id,outside)
    local ext=r:GetRelations(id,"hasExterior")
    assert(table.getn(ext)==1 and ext[1]==outside,id.." exterior")
end
only("tower_of_karazhan","deadwind_pass.karazhan")
only("lower_karazhan_halls","deadwind_pass.karazhan")
only("stormwrought_ruins","stormwrought_castle")
only("stormwind_stockade","stormwind_stockade.exterior")
local stock="stormwind_stockade.exterior"
assert(r:IsWithin(stock,"stormwind_city.canals"))
assert(r:IsWithin(stock,"stormwind_city"))
assert(r:ResolveName("Stormwind Stockade")=="stormwind_stockade")
assert(table.getn(r:GetIdentifiers(stock))==0)
assert(table.getn(r:GetContentBindings(stock))==0)
assert(table.getn(r:GetMaps(stock))==0)
assert(r:ByAreaID(717)=="stormwind_stockade")
assert(r:ByInstanceMapID(34)=="stormwind_stockade")
assert(r:ByAreaID(2562)=="deadwind_pass.karazhan")
assert(r:ByAreaID(5570)=="stormwrought_castle")
assert(r:ByAreaID(5641)=="windhorn_canyon")
assert(r:ByAreaID(5731)=="windhorn_caverns")
assert(r:GetParent("stormwrought_ruins.stormwrought_castle")=="stormwrought_ruins")
assert(has(r:GetRelations("stormwind_stockade","entranceIn"),stock))
assert(has(r:GetRelations("stormwind_vault","entranceIn"),"mirror_lake"))
assert(has(r:GetRelations("stormwrought_ruins","entranceIn"),"treacherous_crags"))
print("PASS: "..covered.." instances with exterior identities; "..held.." explicit no-allocation dispositions")
