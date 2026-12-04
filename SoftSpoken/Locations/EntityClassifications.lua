-- E5: resolve the two remaining unclassified Stories area identities.
-- Evidence: docs/ENTITY_CLASSIFICATIONS.md. Classification only: no new
-- containment, map bindings, instance entrances, or availability decisions.
setfenv(1, SpokenEnv)
local entities=assert(SoftSpokenLocationData.view.entities)
local reviewed={"quelthalas","winter_veil_vale"}
for _,id in ipairs(reviewed) do
    local entity=assert(entities[id],"missing reviewed entity: "..id)
    assert(entity.kind=="unknown","classification baseline changed: "..id)
    entity.kind="zone"
end
