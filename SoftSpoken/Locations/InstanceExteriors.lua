-- E2: reviewed missing exterior relationships; load after G5, before E1.
-- See docs/INSTANCE_EXTERIORS.md for evidence and explicit holds.
-- An exterior is a distinct place, not an arbitrary entrance, shared terrain
-- model, or quest filing region. Do not allocate native IDs without evidence.
setfenv(1, SpokenEnv)
local data=assert(SoftSpokenLocationData)
local view=assert(data.view)
local id="stormwind_stockade.exterior"
assert(not view.entities[id] and not (data.retired or {})[id])
assert(view.entities["stormwind_city.canals"])
-- Descriptive qualified display label preserves the unqualified dungeon
-- name lookup. No AreaTable, POI, map, lore or automatic discovery binding.
view.entities[id]={name="Stormwind Stockade (exterior)",kind="landmark",parent="stormwind_city.canals"}

local edges={
    {from="deadwind_pass.karazhan",to="lower_karazhan_halls"},
    {from="deadwind_pass.karazhan",to="tower_of_karazhan"},
    {from="stormwind_stockade.exterior",to="stormwind_stockade"},
    {from="stormwrought_castle",to="stormwrought_ruins"},
}
for _,edge in ipairs(edges) do
    local exterior=assert(view.entities[edge.from])
    local instance=assert(view.entities[edge.to])
    assert(exterior.kind~="dungeon" and exterior.kind~="raid")
    assert(instance.kind=="dungeon" or instance.kind=="raid")
    assert(edge.from~=edge.to)
    for _,prior in ipairs(view.relations) do
        assert(not (prior.from==edge.from and prior.to==edge.to and prior.relation=="exteriorOf"),
            "duplicate reviewed exterior relation")
    end
    table.insert(view.relations,{from=edge.from,to=edge.to,relation="exteriorOf"})
end
