-- E4: all six canonical contexts, inverse lookups and legacy projection.
SpokenEnv=setmetatable({}, {__index=_G})
local r,data=dofile("tests/load_location_registry.lua")()
local expected={
    {"darnassus","teldrassil","kalimdor",1457,1438,1657},
    {"ironforge","dun_morogh","eastern_kingdoms",1455,1426,1537},
    {"orgrimmar","durotar","kalimdor",1454,1411,1637},
    {"stormwind_city","elwynn_forest","eastern_kingdoms",1453,1429,1519},
    {"thunder_bluff","mulgore","kalimdor",1456,1412,1638},
    {"undercity","tirisfal_glades","eastern_kingdoms",1458,1420,1497},
}
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function has(t,v) for _,x in ipairs(t) do if x==v then return true end end return false end
assert(count(r:GetCityRegions())==6)
for _,row in ipairs(expected) do
    local city,region,continent,cm,rm,native=unpack(row)
    assert(r:GetCityRegions()[city]==region)
    local targets=r:GetRelations(city,"cityRegion")
    assert(table.getn(targets)==1 and targets[1]==region)
    assert(has(r:GetRelations(region,"regionalCity"),city))
    assert(r:GetParent(city)==continent)
    assert(r:GetParent(region)==continent)
    assert(not r:IsWithin(city,region),"presentation relation leaked into containment")
    assert(not has(r:GetContainingLocations(city),region))
    assert(r:ByUiMapID(cm)==city and r:ByUiMapID(rm)==region)
    assert(r:GetMapSubject("nativeUiMap",native,"octo_20261126")==city)
    assert(r:ByNativeMapID(native)==city)
end
assert(not r:GetCityRegions()["gilneas_city"],"instanced city is not a capital city")
assert(not r:GetCityRegions()["unknown_location"])
-- Extract the actual shared hierarchy initializer without creating UI frames.
local file=assert(io.open("SoftSpoken/Compendium/UI/Compendium.lua","r"))
local source=file:read("*a");file:close()
local hierarchy=assert(string.match(source,"(Compendium%.WORLD = 947.-end)%s+local NAME ="))
local function project(registry)
    local comp={}
    SpokenEnv.Locations=registry
    local chunk=assert(loadstring(hierarchy))
    setfenv(chunk,setmetatable({Compendium=comp},{__index=_G}))
    chunk()
    return comp.CITY_IN
end
local projected=project(r)
local fallback=project(nil)
for _,row in ipairs(expected) do
    assert(projected[row[4]]==row[5] and fallback[row[4]]==row[5],"city grouping changed")
end
assert(count(projected)==6 and count(fallback)==6)
-- A ready registry with no cityRegion rows must not silently use old values.
local empty={IsReady=function() return true end,GetCityRegions=function() return {} end}
assert(count(project(empty))==0)
SpokenEnv.Locations=r
-- Runtime validation rejects conflicting or wrongly typed city regions.
local function invalid(from,to)
    local bad={schemaVersion=1,world="octo",scope="octo_20261126",
        view={entities={city={name="City",kind="city"},zone={name="Zone",kind="zone"},
            other={name="Other",kind="zone"}},relations={
                {from="city",relation="cityRegion",to="zone"},
                {from=from,relation="cityRegion",to=to}}}}
    SpokenEnv=setmetatable({SoftSpokenLocationData=bad,SoftSpokenLocationContentBindings={}},
        {__index=_G})
    dofile("SoftSpoken/Locations/Registry.lua")
    assert(not SpokenEnv.Locations:IsReady())
    assert(string.find(SpokenEnv.Locations:GetError(),"city region"))
end
invalid("city","other")
invalid("zone","other")
print("PASS: six canonical capital city regions; independent native maps and unchanged presentation")
