-- The registry is the sole classification authority. Without it, keep
-- scoped source groups and quest counts but do not guess PvP or raid types.
local function eq(actual,expected,label)
    assert(actual==expected,(label or "value")..": expected "..tostring(expected)..", got "..tostring(actual))
end
SSCQuestState={
    SeenIDs=function() return {} end,
    Title=function(_,id,title) return title or tostring(id) end,
}
UnitRace=function() return "Human","Human" end
UnitClass=function() return "Warrior","WARRIOR" end
GetLocale=function() return "enUS" end
SpokenQuestsCompendium={quests={
    [1]={"AV",zones={1459}},
    [2]={"WSG",zones={1460}},
    [3]={"AB",zones={1461}},
    [4]={"Ordinary zone",zones={1434}},
    [5]={"Blood Ring",turtleArea=4014},
    [6]={"Sunnyglade Valley",turtleArea=5023},
    [7]={"Other Turtle area",turtleArea=5024},
},sorts={}}
dofile("SoftSpoken/Modules/Stories/QuestEntities.lua")
dofile("SoftSpoken/Modules/Stories/Compendium/QuestCatalog.lua")
local tree=SSCQuestCatalog:BuildTree()
eq(tree.total,7)
local found={}
local function visit(node)
    found[node.key]=node
    for _,child in ipairs(node.children) do visit(child) end
end
visit(tree)
for _,key in ipairs({"upstreamUiMap:spoken_classic:1459","upstreamUiMap:spoken_classic:1460",
    "upstreamUiMap:spoken_classic:1461","upstreamUiMap:spoken_classic:1434",
    "areaTable:tortoise_snapshot:4014","areaTable:tortoise_snapshot:5023",
    "areaTable:tortoise_snapshot:5024"}) do
    local node=assert(found["held:"..key])
    eq(node.iconType,nil)
    eq(node.locationID,nil)
    eq(node.resolutionStatus,"unavailable")
    eq(node.total,1)
end
print("PASS: registry-unavailable groups retain all quests without guessed classifications")
