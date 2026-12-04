-- Index and chain algorithms adapted from Spoken Quests 3.4.0 QuestsTab.lua.
-- No UI frames or audio code. Works on Lua 5.0 (WoW 1.12).
SSCQuestCatalog = SSCQuestCatalog or {}
local QuestCatalog=SSCQuestCatalog
local QuestState=SSCQuestState
local sections={
    {key="classes",label="Classes",sorts={[61]=true,[81]=true,[82]=true,[141]=true,[161]=true,[162]=true,[261]=true,[262]=true,[263]=true}},
    {key="professions",label="Professions",sorts={[24]=true,[101]=true,[121]=true,[181]=true,[182]=true,[201]=true,[264]=true,[304]=true,[324]=true,[371]=true}},
    {key="events",label="Holidays and Events",sorts={[22]=true,[284]=true,[364]=true,[365]=true,[366]=true,[368]=true,[369]=true,winterveil=true,hallowsend=true,loveisintheair=true,harvestfestival=true}},
    {key="other",label="Other"},
}
local specialNames={winterveil="Winter Veil",hallowsend="Hallow's End",loveisintheair="Love is in the Air",harvestfestival="Harvest Festival",argentdawn="Argent Dawn",library="Library",[284]="Children's Week",[367]="Commendations",[368]="Scourge Invasion",
    [22]="Seasonal",[371]="Jewelcrafting",
    -- Turtle reuses retired sort IDs for unrelated quests; do NOT display
    -- misleading old Vanilla dungeon labels for these nonmatching categories.
    [21]="Legacy category 21",[241]="Legacy category 241",[374]="Turtle category 374"}
local raceBits={[95]=32,[96]=33}
-- Stock 1.12 UnitRace/UnitClass commonly return only localized/token names;
-- modern ClassicAPI may provide numeric IDs. Handle either without guessing
-- IDs for Turtle-exclusive races that this client does not report numerically.
local raceIDs={Human=1,Orc=2,Dwarf=3,NightElf=4,Scourge=5,Undead=5,
    Tauren=6,Gnome=7,Troll=8}
local classIDs={WARRIOR=1,PALADIN=2,HUNTER=3,ROGUE=4,PRIEST=5,
    SHAMAN=7,MAGE=8,WARLOCK=9,DRUID=11}
-- Legacy compatibility only when the shared registry is not ready.
local pvpZones={ [1459]=true,[1460]=true,[1461]=true } -- AV, WSG, AB
local pvpAreas={ [4014]=true,[5023]=true } -- Blood Ring arena, Sunnyglade Valley battleground
-- Upstream's arithmetic race/class-mask check (avoids 32-bit bitwise truncation).
local function Has(mask,id,bits)
    if not id or id<1 then return true end
    return math.floor(mask / (2 ^ (bits and bits[id] or id-1))) % 2 == 1
end
local function Allowed(quest)
    if quest.races then
        local _,raceToken,race=UnitRace("player")
        race=race or raceIDs[raceToken]
        if not Has(quest.races,race,raceBits) then return false end
    end
    if quest.classes then
        local _,classToken,class=UnitClass("player")
        class=class or classIDs[classToken]
        if not Has(quest.classes,class) then return false end
    end
    return true
end
local function SectionOf(sort)
    for _,section in ipairs(sections) do
        if section.sorts and section.sorts[sort] then return section.key end
    end
    return "other"
end
local function Raw()
    return _G.SpokenQuestsCompendium or {quests={},sorts={}}
end
local function SortName(sort)
    if specialNames[sort] then return specialNames[sort] end
    local raw=Raw().sorts and Raw().sorts[sort]
    if raw then return raw[GetLocale and GetLocale() or "enUS"] or raw[1] end
    return tostring(sort)
end
function QuestCatalog:Entry(id)
    return Raw().quests and Raw().quests[id] or nil
end
function QuestCatalog:Title(id,request)
    local entry=self:Entry(id)
    return QuestState:Title(id,entry and entry[1],request or (not entry and QuestState:IsSeen(id)))
end
function QuestCatalog:SortName(sort) return SortName(sort) end
local following,firstOf,stepsOf
local function Prev(id)
    local quest=Raw().quests[id]
    local prev=quest and quest.prev
    return prev and Raw().quests[prev] and prev or nil
end
local function Following(id)
    if not following then
        following={}
        for after,quest in pairs(Raw().quests) do
            if quest.prev then
                following[quest.prev]=following[quest.prev] or {}
                table.insert(following[quest.prev],after)
            end
        end
        for _,ids in pairs(following) do table.sort(ids) end
    end
    return following[id]
end
local function First(id)
    if not firstOf then firstOf,stepsOf={},{} end
    if firstOf[id] then return firstOf[id],stepsOf[id] end
    local at,steps,seen=id,0,{[id]=true}
    while Prev(at) and not seen[Prev(at)] do
        at=Prev(at);seen[at]=true;steps=steps+1
    end
    firstOf[id],stepsOf[id]=at,steps
    return at,steps
end
local function InOrder(ids)
    table.sort(ids,function(a,b)
        local _,sa=First(a)
        local _,sb=First(b)
        if sa~=sb then return sa<sb end
        return a<b
    end)
    return ids
end
local function ChainName(first)
    local entry=Raw().quests[first]
    local name=entry and entry.name
    if type(name)=="number" and Raw().quests[name] then return QuestCatalog:Title(name) end
    if type(name)=="table" then return name[GetLocale and GetLocale() or "enUS"] or name[1] end
    return QuestCatalog:Title(first)
end
local function Node(key,label,kind)
    return {key=key,label=label,kind=kind,children={},ids={},leaf=false}
end
local function Attach(parent,node)
    table.insert(parent.children,node)
    return node
end
-- Preserve upstream grouping and 'prev' chain relationships. Nodes remain
-- data-only; SpokenCompendium's virtualized row pool renders them later.
local function MakeLeaves(group,ids)
    local chains,singles={},{}
    for _,id in ipairs(ids) do
        if Prev(id) or Following(id) then
            local first=First(id)
            chains[first]=chains[first] or {}
            table.insert(chains[first],id)
        else
            table.insert(singles,id)
        end
    end
    for first,members in pairs(chains) do
        if table.getn(members)>1 then
            local chain=Attach(group,Node(group.key..":chain:"..first,ChainName(first),"chain"))
            chain.ids=InOrder(members)
            for _,id in ipairs(chain.ids) do
                local leaf=Attach(chain,Node("q:"..id,QuestCatalog:Title(id),"quest"))
                leaf.id=id;leaf.leaf=true
            end
        else
            table.insert(singles,members[1])
        end
    end
    table.sort(group.children,function(a,b)
        if a.label==b.label then return a.key<b.key end
        return a.label<b.label
    end)
    table.sort(singles,function(a,b)
        local ta,tb=QuestCatalog:Title(a),QuestCatalog:Title(b)
        if ta==tb then return a<b end
        return ta<tb
    end)
    for _,id in ipairs(singles) do
        local leaf=Attach(group,Node("q:"..id,QuestCatalog:Title(id),"quest"))
        leaf.id=id;leaf.leaf=true
    end
end
local function AddTo(t,k,id)
    if not t[k] then t[k]={} end
    table.insert(t[k],id)
end
local function SortedKeys(t, names)
    local keys={}
    for k in pairs(t) do table.insert(keys,k) end
    table.sort(keys,function(a,b)
        local an,bn=names(a),names(b)
        if an==bn then return tostring(a)<tostring(b) end
        return an<bn
    end)
    return keys
end
-- The three quest geography fields belong to three pinned CONTENT scopes.
-- A Tortoise snapshot AreaTable number is not automatically an Octo AreaTable
-- number; a quest sort is never geographical. Keep original entrance/city
-- filing as a presentation projection, not a containment assertion.
local function Registry()
    local r=SpokenEnv and SpokenEnv.Locations
    if r and r:IsReady() then return r end
end
local function Locale() return GetLocale and GetLocale() or "enUS" end
-- Source namespaces are fixed by the imported field, never inferred from
-- the numeric value. Keep unresolved references explicit and retryable.
local sourceTypes={
    zones={namespace="upstreamUiMap",scope="spoken_classic"},
    dungeon={namespace="instanceMap",scope="vanilla_instance_catalog"},
    turtleArea={namespace="areaTable",scope="tortoise_snapshot"},
}
local function ResolveReference(r,field,value)
    local source=sourceTypes[field]
    local id,status
    if type(value)~="number" then status="unknown"
    elseif not r then status="unavailable"
    else id,status=r:ResolveContentIdentifier(source.namespace,value,source.scope) end
    return {field=field,namespace=source.namespace,scope=source.scope,value=value,
            locationID=id,status=id and "resolved" or status or "unknown"}
end
local function MapLocation(r,value)
    return ResolveReference(r,"zones",value).locationID
end
local function InstanceLocation(r,value)
    return ResolveReference(r,"dungeon",value).locationID
end
local function AreaLocation(r,value)
    return ResolveReference(r,"turtleArea",value).locationID
end
-- One description of an entity, regardless of its imported source.
-- A ready registry is authoritative, including unknown classifications.
-- Cache only inside a tree build; public assignment results stay fresh.
local function DescribeLocation(r,id,cache)
    if not r or not id then return nil end
    if cache and cache[id] then return cache[id] end
    local entity=r:Get(id)
    if not entity then return nil end
    local kind=entity.kind
    local description={id=id,name=r:GetName(id,Locale()),kind=kind,
        continents=r:GetContinents(id)}
    if kind=="dungeon" or kind=="raid" then description.instanceType=kind end
    if kind=="arena" or kind=="battleground" then description.iconType="pvp" end
    if cache then cache[id]=description end
    return description
end
local function LocationName(r,id)
    return id and r and r:GetName(id,Locale())
end
local function ContentValues(r,id,namespace,scope)
    local result={}
    if id and r then
        for _,b in ipairs(r:GetContentBindings(id)) do
            if b.namespace==namespace and b.sourceScope==scope then
                table.insert(result,b.value)
            end
        end
    end
    table.sort(result)
    return result
end
local function UniqueValue(r,id,namespace,scope)
    local values=ContentValues(r,id,namespace,scope)
    if table.getn(values)==1 then return values[1] end
end
local function UpstreamMap(r,id)
    return UniqueValue(r,id,"upstreamUiMap","spoken_classic")
end
local function Continent(r,id,cache)
    local location=DescribeLocation(r,id,cache)
    -- Do not pick a continent from ambiguous or absent physical ancestry.
    -- Translate only at the existing numeric tree's compatibility boundary.
    if location and table.getn(location.continents)==1 then
        return UpstreamMap(r,location.continents[1])
    end
end
local function ApplyClassification(node,r,location,legacyInstance,legacyPvP)
    if location then
        node.entityKind=location.kind
        node.instanceType=location.instanceType
        node.iconType=location.iconType
    elseif not r then
        if legacyInstance=="dungeon" or legacyInstance=="raid" then
            node.instanceType=legacyInstance
        end
        if legacyPvP then node.iconType="pvp" end
    end
end
local function Zone(r,value)
    local id=MapLocation(r,value)
    return {locationID=id,mapID=UpstreamMap(r,id) or value,
            sourceMapID=value,kind="zone"}
end
-- Canonical assignment model, independent of the legacy category keys.
-- 'source' identifies the quest's catalogued place. 'context' is only a
-- source filing reference; it is NOT an objective, containment or entrance
-- assertion. 'provenance' preserves repeated and aliased source references.
-- A missing registry or unknown scoped ID never triggers native ID guessing.
local function ReferenceKey(ref)
    if not ref then return "" end
    return ref.locationID or (ref.namespace..":"..ref.scope..":"..tostring(ref.value))
end
local function ResolveAssignments(entry,r,areaMeta,cache)
    local result,byKey={},{}
    if not entry then return result end
    local function Add(source,context)
        local key=ReferenceKey(source).."|"..ReferenceKey(context)
        local evidence={source=source,context=context}
        local prior=byKey[key]
        if prior then
            table.insert(prior.provenance,evidence)
            return
        end
        local item={locationID=source.locationID,status=source.status,
            contextLocationID=context and context.locationID,
            source=source,context=context,provenance={evidence},
            location=DescribeLocation(r,source.locationID,cache),
            contextLocation=DescribeLocation(r,context and context.locationID,cache)}
        byKey[key]=item
        table.insert(result,item)
    end
    -- Preserve the imported catalog's existing field precedence. Only
    -- the extraction of the source references depends on its format.
    if type(entry.zones)=="table" and table.getn(entry.zones)>0 then
        for _,value in ipairs(entry.zones) do
            local zone=ResolveReference(r,"zones",value)
            if entry.dungeon then Add(ResolveReference(r,"dungeon",entry.dungeon),zone)
            else Add(zone) end
        end
    elseif type(entry.turtleArea)=="number" and entry.turtleArea>0 then
        local source=ResolveReference(r,"turtleArea",entry.turtleArea)
        local meta=areaMeta[entry.turtleArea]
        local context
        if meta and meta.parentZone then context=ResolveReference(r,"zones",meta.parentZone)
        elseif meta and meta.parentArea then context=ResolveReference(r,"turtleArea",meta.parentArea) end
        Add(source,context)
    end
    return result
end

-- S1 compatibility projection. Retain existing categories, numeric IDs and
-- subtitles while later stages switch the tree to canonical assignments.
-- Never use a Places-only map binding to decide the kind of a quest category.
local function ProjectAssignment(item,r,areaMeta)
    local source,context=item.source,item.context
    local id,value=item.locationID,source.value
    if source.field=="zones" then
        local mapID=UpstreamMap(r,id) or value
        return {kind="zone",locationID=id,mapID=mapID,zoneID=mapID,sourceMapID=value}
    elseif source.field=="dungeon" then
        return {kind="dungeon",locationID=id,
            dungeonID=UniqueValue(r,id,"instanceMap","vanilla_instance_catalog") or value,
            sourceDungeonID=value,zoneID=UpstreamMap(r,item.contextLocationID) or context.value,
            contextLocationID=item.contextLocationID,sourceMapID=context.value}
    end
    local aid=value
    local meta=areaMeta[aid]
    local mapID=meta and meta.uiMapID
    local dungeonID=meta and meta.dungeonMapID
    if r then
        if mapID and (not id or MapLocation(r,mapID)~=id) then mapID=nil end
        if dungeonID and (not id or InstanceLocation(r,dungeonID)~=id) then dungeonID=nil end
    end
    if mapID then
        return {kind="zone",locationID=id,zoneID=mapID,
            sourceAreaID=aid,sourceScope="tortoise_snapshot"}
    elseif dungeonID and meta and meta.parentZone and
        (not r or (item.contextLocationID and InstanceLocation(r,dungeonID)==id)) then
        return {kind="dungeon",locationID=id,dungeonID=dungeonID,
            zoneID=UpstreamMap(r,item.contextLocationID) or meta.parentZone,
            contextLocationID=item.contextLocationID,sourceAreaID=aid,sourceScope="tortoise_snapshot"}
    end
    local aliases=ContentValues(r,id,"areaTable","tortoise_snapshot")
    local representative=aliases[1] or aid
    local presentation=areaMeta[representative] or meta
    return {kind="area",locationID=id,areaID=representative,
        sourceAreaID=aid,sourceScope="tortoise_snapshot",meta=presentation,
        legacySeasonal=presentation and presentation.instanceType=="seasonal" or nil,
        instanceType=not r and presentation and
            (presentation.instanceType=="raid" or presentation.instanceType=="dungeon") and
            presentation.instanceType or nil}
end
local function Geography(entry,r,areaMeta,cache)
    local result={}
    for _,item in ipairs(ResolveAssignments(entry,r,areaMeta,cache)) do
        local projected=ProjectAssignment(item,r,areaMeta)
        projected.location=item.location
        projected.contextLocation=item.contextLocation
        if item.location then projected.instanceType=item.location.instanceType end
        table.insert(result,projected)
    end
    return result
end

-- Public canonical input for the subsequent entity-driven tree. A fresh
-- result is computed on each call; no persistent data or stale cache.
function QuestCatalog:GetLocationAssignments(questID)
    return ResolveAssignments(self:Entry(questID),Registry(),_G.SSCTurtleAreaMeta or {})
end
function QuestCatalog:GetGeography(questID)
    return Geography(self:Entry(questID),Registry(),_G.SSCTurtleAreaMeta or {})
end

function QuestCatalog:GeographyLabel(questID)
    local entry=self:Entry(questID)
    local r=Registry()
    local places=Geography(entry,r,_G.SSCTurtleAreaMeta or {})
    local names,seen={},{}
    for _,p in ipairs(places) do
        local name
        if p.sourceAreaID and p.kind=="dungeon" then
            name=LocationName(r,p.locationID) or SpokenCompendium.DungeonName(p.dungeonID)
        elseif p.kind=="area" then
            name=LocationName(r,p.locationID) or (p.meta and p.meta.name) or ("Turtle Area "..p.sourceAreaID)
        elseif p.zoneID then
            -- Preserve the source quest's existing entrance-zone subtitle.
            name=LocationName(r,p.contextLocationID or p.locationID and p.kind=="zone" and p.locationID)
                or QuestState:MapName(p.zoneID)
        end
        if name and not seen[name] then seen[name]=true;table.insert(names,name) end
    end
    if table.getn(names)>0 then return table.concat(names,", ") end
    if entry and entry.sort then return SortName(entry.sort) end
    return "Place unknown (Turtle/uncatalogued quest)"
end

function QuestCatalog:BuildTree()
    local all,zones,turtleAreas,nativeAreaDungeons,sorts,unknown={},{},{},{},{},{}
    local areaMeta=_G.SSCTurtleAreaMeta or {}
    local r=Registry()
    local areaInfo,zoneInfo,dungeonInfo={},{},{}
    local descriptions={}
    for id,entry in pairs(Raw().quests) do
        if Allowed(entry) then
            all[id]=true
            local places=Geography(entry,r,areaMeta,descriptions)
            if table.getn(places)>0 then
                for _,place in ipairs(places) do
                    if place.kind=="zone" then
                        zoneInfo[place.zoneID]=place.locationID
                        AddTo(zones,place.zoneID,id)
                    elseif place.kind=="dungeon" then
                        zoneInfo[place.zoneID]=place.contextLocationID
                        dungeonInfo[place.dungeonID]=place.locationID
                        local byZone=nativeAreaDungeons[place.zoneID] or {}
                        nativeAreaDungeons[place.zoneID]=byZone
                        AddTo(byZone,place.dungeonID,id)
                    else
                        areaInfo[place.areaID]=place
                        AddTo(turtleAreas,place.areaID,id)
                    end
                end
            elseif entry.sort then
                AddTo(sorts,entry.sort,id)
            else
                table.insert(unknown,id)
            end
        end
    end
    -- Discovered Turtle-only quests MUST NOT disappear because they are absent
    -- from Spoken's upstream static quest corpus.
    for id in pairs(QuestState:SeenIDs()) do
        if not all[id] and not Raw().quests[id] then
            all[id]=true
            table.insert(unknown,id)
        end
    end
    local root=Node("root","Quests","root")
    local continents={}
    for _,mapID in ipairs({1414,1415}) do
        local id=MapLocation(r,mapID)
        local fallback=mapID==1414 and "Kalimdor" or "Eastern Kingdoms"
        local node=Attach(root,Node("continent:"..mapID,LocationName(r,id) or fallback,"continent"))
        node.locationID=id
        ApplyClassification(node,r,DescribeLocation(r,id,descriptions))
        continents[mapID]=node
    end
    local loose=Attach(root,Node("zones:other","Other Lands","section"))
    local cityIn=SpokenCompendium and SpokenCompendium.CITY_IN or {}
    local zoneNodes={}
    -- Create enclosing zone nodes even if their only quests come from an
    -- AreaTable-linked dungeon or a Turtle-exclusive instance.
    local usedZones={}
    for zone in pairs(zones) do usedZones[zone]=true end
    for zone in pairs(nativeAreaDungeons) do usedZones[zone]=true end
    for areaID in pairs(turtleAreas) do
        local meta=areaInfo[areaID].meta
        if meta and meta.parentZone then
            local parent=Zone(r,meta.parentZone)
            usedZones[parent.mapID]=true
            zoneInfo[parent.mapID]=parent.locationID
        end
    end
    local function ZoneName(value)
        return LocationName(r,zoneInfo[value] or MapLocation(r,value)) or QuestState:MapName(value)
    end
    local function DungeonName(value)
        return LocationName(r,dungeonInfo[value] or InstanceLocation(r,value)) or SpokenCompendium.DungeonName(value)
    end
    local zoneIDs=SortedKeys(usedZones,ZoneName)
    for _,zone in ipairs(zoneIDs) do
        local zoneNode=Node("zone:"..zone,ZoneName(zone),"zone")
        zoneNodes[zone]=zoneNode
        zoneNode.mapID=zone
        zoneNode.locationID=zoneInfo[zone] or MapLocation(r,zone)
        ApplyClassification(zoneNode,r,DescribeLocation(r,zoneNode.locationID,descriptions),nil,pvpZones[zone])
        local byDungeon=nativeAreaDungeons[zone] or {}
        for _,dungeon in ipairs(SortedKeys(byDungeon,DungeonName)) do
            local dungeonNode=Attach(zoneNode,Node("dungeon:"..zone..":"..dungeon,DungeonName(dungeon),"dungeon"))
            dungeonNode.locationID=dungeonInfo[dungeon] or InstanceLocation(r,dungeon)
            dungeonNode.contextLocationID=zoneNode.locationID
            dungeonNode.dungeonMapID=dungeon
            local legacyInstance=not r and SpokenCompendium.InstanceType(dungeon)
            ApplyClassification(dungeonNode,r,DescribeLocation(r,dungeonNode.locationID,descriptions),legacyInstance)
            MakeLeaves(dungeonNode,byDungeon[dungeon])
        end
        MakeLeaves(zoneNode,zones[zone] or {})
    end
    -- Upstream keeps city quests beneath the surrounding zone card.
    -- A city whose surrounding zone is absent remains on its continent.
    for _,zone in ipairs(zoneIDs) do
        local parentZone=cityIn[zone] or zone
        local cont=Continent(r,MapLocation(r,parentZone),descriptions)
        if not r then cont=SpokenCompendium and SpokenCompendium.ContinentOf and SpokenCompendium.ContinentOf(parentZone) end
        local parent=(cityIn[zone] and zoneNodes[cityIn[zone]]) or continents[cont] or loose
        Attach(parent,zoneNodes[zone])
    end
    -- Custom instances remain identified by AreaTable ID (no fabricated
    -- native instance Map ID). Attach them to a known entrance zone or a
    -- parent Turtle area, without changing their quest records.
    local areaNodes,areaByLocation={},{}
    local function AreaName(aid)
        local info=areaInfo[aid]
        return LocationName(r,info.locationID) or (info.meta and info.meta.name) or ("Turtle Area "..aid)
    end
    local areaIDs=SortedKeys(turtleAreas,AreaName)
    for _,areaID in ipairs(areaIDs) do
        local info=areaInfo[areaID]
        local instance=info.instanceType=="dungeon" or info.instanceType=="raid"
        local areaNode=Node("turtle-area:"..areaID,AreaName(areaID),instance and "dungeon" or "zone")
        areaNode.areaID=areaID
        areaNode.locationID=info.locationID
        ApplyClassification(areaNode,r,info.location,info.instanceType,pvpAreas[areaID])
        -- Preserve the source event filing separately until E6. A seasonal
        -- zone is not an instance type.
        areaNode.legacySeasonal=info.legacySeasonal
        MakeLeaves(areaNode,turtleAreas[areaID])
        areaNodes[areaID]=areaNode
        if info.locationID then areaByLocation[info.locationID]=areaNode end
    end
    for _,areaID in ipairs(areaIDs) do
        local info=areaInfo[areaID]
        local meta=info.meta
        local parent
        if meta and meta.parentArea then
            local canonicalParent=AreaLocation(r,meta.parentArea)
            parent=canonicalParent and areaByLocation[canonicalParent] or (not r and areaNodes[meta.parentArea])
        end
        if not parent and meta and meta.parentZone then
            parent=zoneNodes[Zone(r,meta.parentZone).mapID]
        end
        -- Source continent is a legacy filing hint, never a claim of
        -- physical ancestry. S4 replaces the presentation hierarchy.
        local cont=Continent(r,info.locationID,descriptions) or (meta and meta.continent)
        parent=parent or continents[cont] or loose
        Attach(parent,areaNodes[areaID])
    end
    for _,section in ipairs(sections) do
        local sec=Attach(root,Node("section:"..section.key,section.label,"section"))
        for _,sort in ipairs(SortedKeys(sorts,function(k) return SortName(k) end)) do
            if SectionOf(sort)==section.key then
                local grouped=Attach(sec,Node("sort:"..tostring(sort),SortName(sort),"sort"))
                MakeLeaves(grouped,sorts[sort])
            end
        end
        if section.key=="other" then
            local holder=Attach(sec,Node("unknown","Place Unknown / Turtle Quests","sort"))
            MakeLeaves(holder,unknown)
        end
    end
    -- Return counts of UNIQUE quests in every subtree (multi-zone quests
    -- only count once per ancestor).
    local function Compute(node)
        local ids={}
        if node.leaf then ids[node.id]=true end
        for _,child in ipairs(node.children) do
            for id in pairs(Compute(child)) do ids[id]=true end
        end
        node.idSet=ids
        node.total=0
        for id in pairs(ids) do node.total=node.total+1 end
        return ids
    end
    Compute(root)
    return root
end
