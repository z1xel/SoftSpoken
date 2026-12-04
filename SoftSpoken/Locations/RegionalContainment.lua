-- E3: regional containment for previously reviewed native cross-zone places.
-- Source decisions and limits: docs/REGIONAL_CONTAINMENT.md.
-- Do not turn general associatedWith or entranceIn relations into containment.
-- Preserve all existing primary parents and existing identifier/content bindings.
setfenv(1, SpokenEnv)
local view=assert(SoftSpokenLocationData.view)
local regions={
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
local ids={}
for id in pairs(regions) do table.insert(ids,id) end
table.sort(ids)
for _,id in ipairs(ids) do
    assert(view.entities[id] and not view.entities[id].parent,"review primary containment: "..id)
    for _,region in ipairs(regions[id]) do
        local target=assert(view.entities[region],"missing region: "..region)
        assert(target.kind=="zone" or target.kind=="continent","invalid region: "..region)
        assert(region~=id)
        local associated=false
        for _,edge in ipairs(view.relations) do
            assert(not (edge.from==id and edge.to==region and edge.relation=="within"),
                "duplicate reviewed containment edge")
            if edge.relation=="associatedWith" and
                ((edge.from==id and edge.to==region) or (edge.from==region and edge.to==id)) then
                associated=true
            end
        end
        assert(associated,"missing prior reviewed context: "..id.." / "..region)
        table.insert(view.relations,{from=id,relation="within",to=region})
    end
end
