-- E5: effective classification and identity preservation.
SpokenEnv=setmetatable({}, {__index=_G})
local r,data=dofile("tests/load_location_registry.lua")()
for _,row in ipairs({
    {"quelthalas",2037,102037},
    {"winter_veil_vale",5130,105130},
}) do
    local id,area,map=unpack(row)
    assert(r:Get(id).kind=="zone")
    assert(r:ByAreaID(area)==id)
    assert(r:ResolveContentIdentifier("areaTable",area,"tortoise_snapshot")==id)
    assert(r:ByUiMapID(map)==id)
    assert(r:ResolveLegacyPlace(map,"")==id)
    assert(table.getn(r:GetRelations(id,"entranceIn"))==0)
    assert(table.getn(r:GetRelations(id,"hasExterior"))==0)
end
assert(r:GetParent("quelthalas")=="eastern_kingdoms")
assert(r:GetParent("winter_veil_vale")==nil)
assert(not r:IsWithin("winter_veil_vale","dun_morogh"))
assert(r:GetMapSubject("worldMap",813,"octo_20261126")=="winter_veil_vale")
assert(r:ByNativeMapID(5130)=="winter_veil_vale")
assert(r:GetParent("icepaw_village")=="winter_veil_vale")
assert(r:Get("alahthalas")~=r:Get("quelthalas"))
assert(r:Get("thalassian_highlands")~=r:Get("quelthalas"))
print("PASS: Quel'Thalas and Winter Veil Vale are zones; native and content identities preserved")
