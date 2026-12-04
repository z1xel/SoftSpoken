-- E3: physical regional/continental closure without altering navigation parents.
SpokenEnv=setmetatable({}, {__index=_G})
local r,data=dofile("tests/load_location_registry.lua")()
local expected={
    ["blackrock_mountain"]={"burning_steppes","searing_gorge"},
    ["bulwark"]={"tirisfal_glades","western_plaguelands"},
    ["caverns_of_time.exterior"]={"tanaris"},
    ["darrowmere_lake"]={"eastern_plaguelands","western_plaguelands"},
    ["dun_algaz"]={"loch_modan","wetlands"},
    ["great_lift"]={"barrens","thousand_needles"},
    ["grim_reaches"]={"eastern_kingdoms"},
    ["lordamere_lake"]={"alterac_mountains","silverpine_forest"},
    ["north_gate_pass"]={"dun_morogh","loch_modan"},
    ["silverpine_forest.greymane_wall"]={"gilneas","silverpine_forest"},
    ["south_gate_pass"]={"dun_morogh","loch_modan"},
    ["southfury_river"]={"ashenvale","azshara","barrens","durotar"},
    ["talondeep_path"]={"ashenvale","stonetalon_mountains"},
    ["thandol_span"]={"arathi_highlands","wetlands"},
    ["thondroril_river"]={"eastern_plaguelands","western_plaguelands"},
    ["thoradins_wall"]={"arathi_highlands","hillsbrad_foothills"},
}
local function equal(actual,wanted,label)
    table.sort(wanted)
    assert(table.getn(actual)==table.getn(wanted),label.." count")
    for i,v in ipairs(wanted) do assert(actual[i]==v,label..": "..v) end
end
local function has(list,value)
    for _,v in ipairs(list) do if v==value then return true end end
    return false
end
local count,edges=0,0
for id,regions in pairs(expected) do
    count=count+1
    assert(r:GetParent(id)==nil,"primary parent changed: "..id)
    equal(r:GetAncestors(id),{},id.." primary ancestry")
    equal(r:GetRelations(id,"within"),regions,id.." within")
    for _,region in ipairs(regions) do
        edges=edges+1
        assert(r:IsWithin(id,region))
        assert(has(r:GetRelations(id,"associatedWith"),region),"association lost")
    end
    local continents=r:GetContinents(id)
    assert(table.getn(continents)==1,"unresolved continent: "..id)
    assert(has(r:GetContainingLocations(id),continents[1]))
end
assert(count==16 and edges==32)
equal(r:GetContinents("blackrock_mountain"),{"eastern_kingdoms"},"Blackrock")
equal(r:GetContainingLocations("blackrock_mountain"),
    {"azeroth","burning_steppes","eastern_kingdoms","searing_gorge"},"Blackrock closure")
equal(r:GetContinents("blackrock_mountain.molten_span"),{"eastern_kingdoms"},"mountain child")
equal(r:GetContinents("caverns_of_time.exterior"),{"kalimdor"},"outdoor cavern")
equal(r:GetContinents("grim_reaches"),{"eastern_kingdoms"},"Grim Reaches")
equal(r:GetContinents("grim_batol_memorial"),{"eastern_kingdoms"},"memorial")
equal(r:GetContinents("timbermaw_hold.exterior"),{"kalimdor"},"existing G5 within")
equal(r:GetContinents("kalimdor"),{"kalimdor"},"continent self")
equal(r:GetContinents("azeroth"),{},"world")
equal(r:GetContainingLocations("nonexistent_location"),{},"unknown")
equal(r:GetContinents("nonexistent_location"),{},"unknown continent")
equal(r:GetContinents("molten_core"),{},"entrance is not containment")
equal(r:GetContinents("caverns_of_time"),{},"instance distinct from exterior")
equal(r:GetContinents("great_sea"),{},"sea association not containment")
assert(not r:IsWithin("molten_core","blackrock_mountain"))
assert(not r:IsWithin("old_hillsbrad.thoradins_wall","hillsbrad_foothills"))
assert(not r:IsWithin("thoradins_wall","old_hillsbrad_foothills"))
assert(r:ByAreaID(25)=="blackrock_mountain")
assert(r:ByAreaID(1941)=="caverns_of_time.exterior")
assert(r:ByAreaID(5602)=="grim_reaches")
print("PASS: "..count.." reviewed places, "..edges.." regional containment edges")
