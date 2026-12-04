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

-- S3: the only source-specific part of geographical tree construction is
-- this legacy placement policy. A placement is a view of a canonical
-- entity, not a second entity. Keep old UI keys until S4 chooses new filing.
-- The same entity can intentionally have several placements (multi-zone
-- instance filing); unknown scoped IDs retain their original display keys.
local function LegacyGeography(r,areaMeta)
    local graph={placements={},descriptions={},areaByLocation={}}
    local function Ensure(key,locationID,role,value)
        local placement=graph.placements[key]
        if not placement then
            placement={key=key,locationID=locationID,role=role,value=value,ids={},seen={}}
            graph.placements[key]=placement
        elseif locationID then
            assert(not placement.locationID or placement.locationID==locationID,
                "Conflicting canonical identity for "..key)
            placement.locationID=locationID
        end
        placement.location=DescribeLocation(r,placement.locationID,graph.descriptions)
        return placement
    end
    local function ZonePlacement(mapID,id)
        local row=Ensure("zone:"..mapID,id or MapLocation(r,mapID),"zone",mapID)
        row.mapID=mapID
        return row
    end
    function graph:Add(place,questID)
        local row
        if place.kind=="zone" then
            row=ZonePlacement(place.zoneID,place.locationID)
        elseif place.kind=="dungeon" then
            local parent=ZonePlacement(place.zoneID,place.contextLocationID)
            row=Ensure("dungeon:"..place.zoneID..":"..place.dungeonID,
                place.locationID,"instance",place.dungeonID)
            row.parentKey=parent.key
            row.contextLocationID=parent.locationID
            row.dungeonMapID=place.dungeonID
        else
            row=Ensure("turtle-area:"..place.areaID,place.locationID,"area",place.areaID)
            row.areaID=place.areaID
            row.meta=place.meta
            row.legacyInstance=place.instanceType
            row.legacySeasonal=place.legacySeasonal
            if row.locationID then self.areaByLocation[row.locationID]=row.key end
            if row.meta and row.meta.parentZone then
                local zone=Zone(r,row.meta.parentZone)
                row.zoneParent=ZonePlacement(zone.mapID,zone.locationID).key
            end
        end
        if not row.seen[questID] then
            row.seen[questID]=true
            table.insert(row.ids,questID)
        end
    end
    -- Resolve the legacy navigation policy once after collecting every
    -- placement. A missing city region/parent area is not invented.
    function graph:Finish()
        local cityIn=SpokenCompendium and SpokenCompendium.CITY_IN or {}
        for _,row in pairs(self.placements) do
            local value=row.value
            local name=row.location and row.location.name
            if row.role=="zone" then
                row.label=name or QuestState:MapName(value)
                row.kind="zone"
                row.legacyPvP=pvpZones[value]
                local region=cityIn[value]
                local map=region or value
                local cont=Continent(r,MapLocation(r,map),self.descriptions)
                if not r and SpokenCompendium and SpokenCompendium.ContinentOf then
                    cont=SpokenCompendium.ContinentOf(map)
                end
                local parent=region and "zone:"..region
                row.parentKey=(parent and self.placements[parent] and parent)
                    or (cont and "continent:"..cont) or "zones:other"
                row.phase=2
            elseif row.role=="instance" then
                row.label=name or SpokenCompendium.DungeonName(value)
                row.kind="dungeon"
                row.legacyInstance=not r and SpokenCompendium.InstanceType(value)
                row.phase=1
            else
                local meta=row.meta
                row.label=name or (meta and meta.name) or ("Turtle Area "..value)
                local instance=row.location and row.location.instanceType or row.legacyInstance
                row.kind=(instance=="dungeon" or instance=="raid") and "dungeon" or "zone"
                row.legacyPvP=pvpAreas[value]
                local parent
                if meta and meta.parentArea then
                    local canonical=AreaLocation(r,meta.parentArea)
                    parent=canonical and self.areaByLocation[canonical]
                    if not r then
                        local key="turtle-area:"..meta.parentArea
                        if self.placements[key] then parent=key end
                    end
                end
                local cont=Continent(r,row.locationID,self.descriptions) or (meta and meta.continent)
                row.parentKey=parent or row.zoneParent or (cont and "continent:"..cont) or "zones:other"
                row.phase=3
            end
        end
        return self.placements
    end
    return graph
end

-- S4: canonical navigation is a presentation policy, not additional
-- physical containment. Use only reviewed containment and access relations.
-- Each entity has one placement; multiple source contexts union their quests.
local function CanonicalGeography(r,areaMeta)
    local graph={placements={},descriptions={},direct={}}
    local function IsInstance(id)
        local entity=r:Get(id)
        return entity and (entity.kind=="dungeon" or entity.kind=="raid")
    end
    local function Key(id)
        -- Preserve the two existing root keys (initial UI expansion state).
        if id=="kalimdor" then return "continent:1414" end
        if id=="eastern_kingdoms" then return "continent:1415" end
        return "location:"..id
    end
    local function PhysicalParents(id)
        local set,result={},{}
        local function Add(parent)
            if parent and not set[parent] and r:Get(parent) then
                set[parent]=true;table.insert(result,parent)
            end
        end
        local entity=r:Get(id)
        -- Capital-city navigation is intentionally distinct from containment.
        local cityRegion=entity and entity.kind=="city" and r:GetCityRegions()[id]
        if cityRegion then Add(cityRegion)
        else
            Add(r:GetParent(id))
            for _,parent in ipairs(r:GetRelations(id,"within")) do Add(parent) end
        end
        table.sort(result)
        return result
    end
    local function OutdoorAccess(id)
        local outdoor,nested,seen={},{},{}
        local function Add(target)
            if target~=id and r:Get(target) and not seen[target] then
                seen[target]=true
                if IsInstance(target) then table.insert(nested,target)
                else table.insert(outdoor,target) end
            end
        end
        for _,target in ipairs(r:GetRelations(id,"entranceIn")) do Add(target) end
        -- Exteriors supply an access context only when no explicit outdoor
        -- entrance exists. They do not themselves prove a usable portal.
        if table.getn(outdoor)==0 then
            for _,target in ipairs(r:GetRelations(id,"hasExterior")) do Add(target) end
        end
        return outdoor,nested
    end
    local function Ensure(id)
        local key=Key(id)
        local row=graph.placements[key]
        if row then return row end
        local location=assert(DescribeLocation(r,id,graph.descriptions))
        row={key=key,locationID=id,location=location,label=location.name,
            value=id,kind=location.instanceType and "dungeon" or "zone",
            phase=location.instanceType and 1 or 2,ids={},seen={}}
        graph.placements[key]=row
        return row
    end
    function graph:Add(item,questID)
        local row
        if item.locationID then
            row=Ensure(item.locationID)
            self.direct[item.locationID]=true
        else
            -- Ready registry, unresolved scoped content: keep it explicit,
            -- and never substitute a numerically matching native map.
            local key="held:"..ReferenceKey(item.source)
            row=self.placements[key]
            if not row then
                row={key=key,value=key,label="Unresolved "..item.source.field.." "..tostring(item.source.value),
                    kind="zone",phase=2,parentKey="zones:other",ids={},seen={},
                    resolutionStatus=item.status,source=item.source}
                self.placements[key]=row
            end
        end
        if not row.seen[questID] then
            row.seen[questID]=true;table.insert(row.ids,questID)
        end
        local meta=item.source.field=="turtleArea" and areaMeta[item.source.value]
        if meta and meta.instanceType=="seasonal" then row.legacySeasonal=true end
    end
    -- Resolve the complete navigation path before emitting any parent rows.
    -- A shared or cross-region outdoor complex stays visible. Ordinary
    -- one-instance exteriors/entrance landmarks collapse to the nearest
    -- region or city unless they have direct quests of their own.
    function graph:Finish()
        local accessCount={}
        for id in pairs(self.direct) do
            if IsInstance(id) then
                local outdoor=OutdoorAccess(id)
                for _,target in ipairs(outdoor) do accessCount[target]=(accessCount[target] or 0)+1 end
            end
        end
        local function Anchor(id)
            local entity=r:Get(id)
            if not entity or entity.kind=="world" or IsInstance(id) then return false end
            if entity.kind=="zone" or entity.kind=="city" or entity.kind=="continent" then return true end
            return self.direct[id] or (accessCount[id] or 0)>1 or
                table.getn(r:GetRelations(id,"exteriorOf"))>1 or
                table.getn(PhysicalParents(id))>1
        end
        local memo,visiting={},{}
        local Parent
        local function Path(id)
            local result,seen={},{}
            while id and not seen[id] do
                seen[id]=true
                local entity=r:Get(id)
                if not entity or entity.kind=="world" then break end
                if Anchor(id) then table.insert(result,id) end
                if entity.kind=="continent" then break end
                id=Parent(id)
            end
            return result
        end
        local function Common(candidates)
            local first
            local common={}
            for _,id in ipairs(candidates) do
                local path=Path(id)
                if not first then
                    first=path
                    for _,v in ipairs(path) do common[v]=true end
                else
                    local set={}
                    for _,v in ipairs(path) do set[v]=true end
                    for v in pairs(common) do if not set[v] then common[v]=nil end end
                end
            end
            for _,id in ipairs(first or {}) do if common[id] then return id end end
        end
        Parent=function(id)
            if memo[id]~=nil then return memo[id] or nil end
            if visiting[id] then return nil end
            visiting[id]=true
            local result
            if IsInstance(id) then
                local outdoor,nested=OutdoorAccess(id)
                if table.getn(outdoor)>0 then result=Common(outdoor)
                elseif table.getn(nested)>0 then result=Common(nested)
                else result=Common(PhysicalParents(id)) end
            else
                result=Common(PhysicalParents(id))
            end
            visiting[id]=nil
            if result==id then result=nil end
            memo[id]=result or false
            return result
        end
        local function Place(id)
            local entity=r:Get(id)
            if not entity or entity.kind=="world" then return "zones:other" end
            if entity.kind=="continent" then
                if id=="kalimdor" or id=="eastern_kingdoms" then return Key(id) end
                return "zones:other"
            end
            local row=Ensure(id)
            if row.parentKey then return row.key end
            -- Set a provisional parent first to guard malformed access paths.
            row.parentKey="zones:other"
            local parent=Parent(id)
            if parent and parent~=id then
                row.parentKey=Place(parent)
                row.contextLocationID=parent
            end
            return row.key
        end
        local ids={}
        for id in pairs(self.direct) do table.insert(ids,id) end
        table.sort(ids)
        for _,id in ipairs(ids) do Place(id) end
        return self.placements
    end
    return graph
end

-- One renderer for canonical navigation and registry-unavailable legacy
-- compatibility. It consumes descriptions, parent keys and IDs uniformly.
-- Phase 1 groups are sorted with chains before direct quest leaves; phases
-- 2/3 follow them, preserving the established city/area browsing order.
local function BuildGeography(root,r,graph)
    local roots={}
    for _,mapID in ipairs({1414,1415}) do
        local id=MapLocation(r,mapID)
        local fallback=mapID==1414 and "Kalimdor" or "Eastern Kingdoms"
        local node=Attach(root,Node("continent:"..mapID,LocationName(r,id) or fallback,"continent"))
        node.locationID=id
        ApplyClassification(node,r,DescribeLocation(r,id,graph.descriptions))
        roots[node.key]=node
    end
    local loose=Attach(root,Node("zones:other","Other Lands","section"))
    roots[loose.key]=loose
    local placements=graph:Finish()
    local children={}
    -- Reject malformed/cyclic legacy parent paths without dropping quests.
    -- Route only the affected placement to Other Lands.
    local function ValidParent(row)
        local parent=row.parentKey
        local seen={[row.key]=true}
        while parent and not roots[parent] do
            if seen[parent] or not placements[parent] then return false end
            seen[parent]=true
            parent=placements[parent].parentKey
        end
        return parent and roots[parent]~=nil
    end
    for key,row in pairs(placements) do
        local parent=ValidParent(row) and row.parentKey or loose.key
        if not children[parent] then children[parent]={} end
        table.insert(children[parent],row)
    end
    for _,rows in pairs(children) do
        table.sort(rows,function(x,y)
            if x.phase~=y.phase then return x.phase<y.phase end
            if x.label~=y.label then return x.label<y.label end
            if tostring(x.value)~=tostring(y.value) then return tostring(x.value)<tostring(y.value) end
            return x.key<y.key
        end)
    end
    local function Render(node,ids)
        local rows=children[node.key] or {}
        local function Append(row)
            local child=Attach(node,Node(row.key,row.label,row.kind))
            child.locationID=row.locationID
            child.contextLocationID=row.contextLocationID
            child.mapID=row.mapID
            child.dungeonMapID=row.dungeonMapID
            child.areaID=row.areaID
            child.legacySeasonal=row.legacySeasonal
            child.resolutionStatus=row.resolutionStatus
            ApplyClassification(child,r,row.location,row.legacyInstance,row.legacyPvP)
            Render(child,row.ids)
        end
        for _,row in ipairs(rows) do if row.phase==1 then Append(row) end end
        MakeLeaves(node,ids)
        for _,row in ipairs(rows) do if row.phase~=1 then Append(row) end end
    end
    for _,node in ipairs(root.children) do Render(node,{}) end
end

function QuestCatalog:BuildTree()
    local all,sorts,unknown={},{},{}
    local areaMeta=_G.SSCTurtleAreaMeta or {}
    local r=Registry()
    local graph=r and CanonicalGeography(r,areaMeta) or LegacyGeography(r,areaMeta)
    for id,entry in pairs(Raw().quests) do
        if Allowed(entry) then
            all[id]=true
            local places
            if r then places=ResolveAssignments(entry,r,areaMeta,graph.descriptions)
            else places=Geography(entry,r,areaMeta,graph.descriptions) end
            if table.getn(places)>0 then
                for _,place in ipairs(places) do graph:Add(place,id) end
            elseif entry.sort then
                AddTo(sorts,entry.sort,id)
            else
                table.insert(unknown,id)
            end
        end
    end
    -- Discovered custom quests absent from the shipped corpus still survive.
    for id in pairs(QuestState:SeenIDs()) do
        if not all[id] and not Raw().quests[id] then
            all[id]=true
            table.insert(unknown,id)
        end
    end
    local root=Node("root","Quests","root")
    BuildGeography(root,r,graph)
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
