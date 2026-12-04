-- Reviewed instance access geography for the effective Octo registry.
-- Evidence and scope: docs/INSTANCE_ENTRANCES.md. Not a live availability claim.
-- Load after G5 and before Registry; no containment or content binding changes.
setfenv(1, SpokenEnv)
local view=assert(SoftSpokenLocationData.view)
local entrances={
    ["ahnqiraj_temple"]={"silithus"},
    ["blackfathom_deeps"]={"blackfathom_deeps.exterior"},
    ["blackrock_depths"]={"blackrock_mountain"},
    ["blackrock_spire"]={"blackrock_mountain"},
    ["blackwing_lair"]={"blackrock_mountain","blackrock_spire"},
    ["caverns_of_time"]={"caverns_of_time.exterior"},
    ["crescent_grove"]={"ashenvale"},
    ["deadmines"]={"deadmines.exterior"},
    ["dire_maul"]={"dire_maul.exterior"},
    ["dragonmaw_retreat"]={"dragonmaw_retreat.exterior"},
    ["emerald_sanctum"]={"emerald_gateway"},
    ["frostmane_hollow"]={"frostmane_hollow.exterior"},
    ["gilneas_city"]={"gilneas_city.exterior"},
    ["gnomeregan"]={"gnomeregan.exterior"},
    ["hateforge_quarry"]={"hateforge_quarry.exterior"},
    ["karazhan_crypt"]={"karazhan_crypt.exterior"},
    ["lower_karazhan_halls"]={"deadwind_pass.karazhan"},
    ["maraudon"]={"maraudon.exterior"},
    ["molten_core"]={"blackrock_depths","blackrock_mountain"},
    ["naxxramas"]={"eastern_plaguelands"},
    ["onyxias_lair"]={"onyxias_lair.exterior"},
    ["ragefire_chasm"]={"orgrimmar"},
    ["razorfen_downs"]={"razorfen_downs.exterior"},
    ["razorfen_kraul"]={"razorfen_kraul.exterior"},
    ["ruins_of_ahnqiraj"]={"ruins_of_ahnqiraj.exterior"},
    ["scarlet_monastery"]={"scarlet_monastery.exterior"},
    ["scholomance"]={"scholomance.exterior"},
    ["shadowfang_keep"]={"shadowfang_keep.exterior"},
    ["stormwind_stockade"]={"stormwind_stockade.exterior"},
    ["stormwind_vault"]={"mirror_lake","stormwind_city"},
    ["stormwrought_ruins"]={"stormwrought_castle","treacherous_crags"},
    ["stratholme"]={"stratholme.exterior"},
    ["sunken_temple"]={"sunken_temple.exterior"},
    ["timbermaw_hold"]={"timbermaw_hold.exterior"},
    ["tower_of_karazhan"]={"deadwind_pass.karazhan"},
    ["uldaman"]={"uldaman.exterior"},
    ["wailing_caverns"]={"wailing_caverns.exterior"},
    ["windhorn_canyon"]={"thousand_needles"},
    ["zulfarrak"]={"zulfarrak.exterior"},
    ["zulgurub"]={"zulgurub.exterior"},
}
local ids={}
for id in pairs(entrances) do table.insert(ids,id) end
table.sort(ids)
for _,id in ipairs(ids) do
    local entity=assert(view.entities[id],"missing entrance source: "..id)
    assert(entity.kind=="dungeon" or entity.kind=="raid","not an instance: "..id)
    local seen={}
    for _,target in ipairs(entrances[id]) do
        assert(view.entities[target] and target~=id and not seen[target],"invalid entrance target: "..target)
        seen[target]=true
        table.insert(view.relations,{from=id,relation="entranceIn",to=target})
    end
end
