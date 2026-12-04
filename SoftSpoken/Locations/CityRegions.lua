-- E4: reviewed capital-city regional navigation contexts.
-- Source: existing Compendium CITY_IN filing, reconciled to canonical IDs.
-- Preserve native city maps, continent parents and physical containment.
-- See docs/CITY_REGIONS.md.
setfenv(1, SpokenEnv)
local view=assert(SoftSpokenLocationData.view)
local rows={
    {"darnassus","teldrassil","kalimdor"},
    {"ironforge","dun_morogh","eastern_kingdoms"},
    {"orgrimmar","durotar","kalimdor"},
    {"stormwind_city","elwynn_forest","eastern_kingdoms"},
    {"thunder_bluff","mulgore","kalimdor"},
    {"undercity","tirisfal_glades","eastern_kingdoms"},
}
for _,row in ipairs(rows) do
    local city,region,continent=row[1],row[2],row[3]
    local a,b=assert(view.entities[city]),assert(view.entities[region])
    assert(a.kind=="city" and b.kind=="zone","invalid reviewed city region")
    assert(a.parent==continent and b.parent==continent,"city context continent mismatch")
    table.insert(view.relations,{from=city,relation="cityRegion",to=region})
end
