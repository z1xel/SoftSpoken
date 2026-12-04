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
local function SectionOf(sort)
    for _,section in ipairs(sections) do
        if section.sorts and section.sorts[sort] then return section.key end
    end
    return "other"
end
local Entities=assert(SSCQuestEntities,"QuestEntities must load before QuestCatalog")
local function SortName(sort)
    if specialNames[sort] then return specialNames[sort] end
    return Entities:SourceSortName(sort,GetLocale and GetLocale() or "enUS") or tostring(sort)
end
function QuestCatalog:Entry(id)
    return Entities:Get(id)
end
function QuestCatalog:Title(id,request)
    local title=Entities:BaseTitle(id)
    return QuestState:Title(id,title,request or (not Entities:Exists(id) and QuestState:IsSeen(id)))
end
function QuestCatalog:SortName(sort) return SortName(sort) end
-- Global predecessor forest. One component per known chain, independent
-- of geography, filters and the character's race/class. Missing parents
-- remain unresolved; do not merge quests through an absent record.
local chainIndex,chainCorpus
local function BuildChainIndex()
    local previous,following,rootOf,cycles,rawPrevious={},{},{},{},{}
    local ids={}
    for id,quest in Entities:Each() do
        table.insert(ids,id)
        rawPrevious[id]=quest.previousID
        if quest.previousID and Entities:Exists(quest.previousID) then
            previous[id]=quest.previousID
            following[quest.previousID]=following[quest.previousID] or {}
            table.insert(following[quest.previousID],id)
        end
    end
    table.sort(ids)
    for _,children in pairs(following) do table.sort(children) end
    -- Memoized parent walks; choose the smallest cycle member as the
    -- stable root if malformed input ever introduces a cycle.
    for _,id in ipairs(ids) do
        if not rootOf[id] then
            local path,positions={},{}
            local at=id
            while at and not rootOf[at] and not positions[at] do
                table.insert(path,at);positions[at]=table.getn(path)
                at=previous[at]
            end
            local root
            if at and rootOf[at] then root=rootOf[at]
            elseif at then
                root=at
                for i=positions[at],table.getn(path) do
                    if path[i]<root then root=path[i] end
                end
                cycles[root]=true
            else root=path[table.getn(path)] end
            for _,member in ipairs(path) do rootOf[member]=root end
        end
    end
    local index={byQuest={},groups={}}
    for _,id in ipairs(ids) do
        local root=rootOf[id]
        local group=index.groups[root]
        if not group then
            group={id=root,cycle=cycles[root] or false,members={},byID={}}
            index.groups[root]=group
        end
        index.byQuest[id]=group
    end
    -- Iterative depth-first traversal keeps each branch together, preserves
    -- prerequisite ordering, and terminates on malformed cycles. The real
    -- predecessor edge is retained even when the cycle root breaks a walk.
    for root,group in pairs(index.groups) do
        local stack={{id=root,depth=0}}
        local visited={}
        while table.getn(stack)>0 do
            local item=table.remove(stack)
            local id=item.id
            if not visited[id] then
                visited[id]=true
                local rawPrev=rawPrevious[id]
                local children=following[id] or {}
                local member={id=id,depth=item.depth,previousID=previous[id],
                    missingPreviousID=rawPrev and not previous[id] and rawPrev or nil,
                    branchCount=table.getn(children),order=table.getn(group.members)+1}
                group.byID[id]=member
                table.insert(group.members,member)
                for i=table.getn(children),1,-1 do
                    if not visited[children[i]] then
                        table.insert(stack,{id=children[i],depth=item.depth+1})
                    end
                end
            end
        end
    end
    chainIndex,chainCorpus=index,Entities:SourceToken()
    return index
end
local function Chains()
    if not chainIndex or chainCorpus~=Entities:SourceToken() then return BuildChainIndex() end
    return chainIndex
end
local function ChainOf(id)
    local group=Chains().byQuest[id]
    if group and (table.getn(group.members)>1 or group.members[1].missingPreviousID or group.cycle) then
        return group
    end
end
local function InOrder(ids,group)
    table.sort(ids,function(a,b)
        return group.byID[a].order<group.byID[b].order
    end)
    return ids
end
local function ChainName(first)
    local entry=Entities:Get(first)
    local label=entry and entry.chainLabel
    if label and label.questID and Entities:Exists(label.questID) then return QuestCatalog:Title(label.questID) end
    if label and label.names then return label.names[GetLocale and GetLocale() or "enUS"] or label.names[1] end
    return QuestCatalog:Title(first)
end
-- Fresh public chain metadata. The structural graph may include members
-- excluded from the current character's tree; callers must apply their
-- own visibility/unlock policy before presenting or opening a quest.
function QuestCatalog:GetQuestChain(questID)
    local group=ChainOf(questID)
    if not group then return nil end
    local result={id=group.id,cycle=group.cycle,members={}}
    for _,member in ipairs(group.members) do
        table.insert(result.members,{id=member.id,depth=member.depth,
            previousID=member.previousID,missingPreviousID=member.missingPreviousID,
            branchCount=member.branchCount})
    end
    return result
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
        local global=ChainOf(id)
        if global then
            chains[global.id]=chains[global.id] or {}
            table.insert(chains[global.id],id)
        else
            table.insert(singles,id)
        end
    end
    for first,members in pairs(chains) do
        if table.getn(members)>1 then
            local global=assert(ChainOf(first))
            local chain=Attach(group,Node(group.key..":chain:"..first,ChainName(first),"chain"))
            chain.chainID=first
            chain.ids=InOrder(members,global)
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
-- Canonical geographical queries live at the source adapter boundary.
local function Registry() return Entities:Registry() end
local DescribeLocation=Entities.DescribeLocation
local ReferenceKey=Entities.ReferenceKey
-- Public canonical assignments; no legacy numeric presentation projection.
function QuestCatalog:GetLocationAssignments(questID)
    return Entities:GetLocationAssignments(questID)
end
local function UnresolvedName(source)
    return "Unresolved "..source.field.." "..tostring(source.value)
end
function QuestCatalog:GeographyLabel(questID)
    local names,seen={},{}
    for _,item in ipairs(self:GetLocationAssignments(questID)) do
        local name=item.location and item.location.name or UnresolvedName(item.source)
        if not seen[name] then seen[name]=true;table.insert(names,name) end
    end
    if table.getn(names)>0 then return table.concat(names,", ") end
    local entry=self:Entry(questID)
    if entry and entry.catalogue.sortID then return SortName(entry.catalogue.sortID) end
    return "Place unknown (Turtle/uncatalogued quest)"
end

-- S4: canonical navigation is a presentation policy, not additional
-- physical containment. Use only reviewed containment and access relations.
-- Each entity has one placement; multiple source contexts union their quests.
local function CanonicalGeography(r)
    local graph={placements={},descriptions={},direct={}}
    local function IsInstance(id)
        local entity=r:Get(id)
        return entity and (entity.kind=="dungeon" or entity.kind=="raid")
    end
    local function Key(id)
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
            -- Unresolved or unavailable registry: retain the source group
            -- without inventing an identity or a second geographical tree.
            local key="held:"..ReferenceKey(item.source)
            row=self.placements[key]
            if not row then
                row={key=key,value=key,label=UnresolvedName(item.source),
                    kind="zone",phase=2,parentKey="zones:other",ids={},seen={},
                    resolutionStatus=item.status,source=item.source}
                self.placements[key]=row
            end
        end
        if not row.seen[questID] then
            row.seen[questID]=true;table.insert(row.ids,questID)
        end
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

-- One renderer, including explicitly unresolved groups when the registry
-- is unavailable. Instance groups sort with chains before direct leaves.
local function BuildGeography(root,r,graph)
    local roots,rootIDs={},{}
    local placements=graph:Finish()
    if r then
        -- The two supported continent roots are presentation order only.
        -- Their names, kinds and identities come directly from the registry.
        for _,id in ipairs({"kalimdor","eastern_kingdoms"}) do
            local location=DescribeLocation(r,id,graph.descriptions)
            if location and location.kind=="continent" then
                local node=Attach(root,Node("location:"..id,location.name,"continent"))
                node.locationID=id
                node.entityKind=location.kind
                roots[node.key]=node
                local row=placements[node.key]
                if row then rootIDs[node.key]=row.ids;placements[node.key]=nil end
            end
        end
    end
    local loose=Attach(root,Node("zones:other","Other Lands","section"))
    roots[loose.key]=loose
    local children={}
    -- Reject malformed/cyclic navigation paths without dropping quests.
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
            child.resolutionStatus=row.resolutionStatus
            if row.location then
                child.entityKind=row.location.kind
                child.instanceType=row.location.instanceType
                child.iconType=row.location.iconType
            end
            Render(child,row.ids)
        end
        for _,row in ipairs(rows) do if row.phase==1 then Append(row) end end
        MakeLeaves(node,ids)
        for _,row in ipairs(rows) do if row.phase~=1 then Append(row) end end
    end
    for _,node in ipairs(root.children) do Render(node,rootIDs[node.key] or {}) end
end

function QuestCatalog:BuildTree()
    -- Refresh when source data changes in-place as well as on table swaps.
    BuildChainIndex()
    local all,sorts,unknown={},{},{}
    local r=Registry()
    local graph=CanonicalGeography(r)
    for id,entry in Entities:Each() do
        if Entities:IsEligible(entry) then
            all[id]=true
            local places=Entities.ResolveLocations(entry,r,graph.descriptions)
            if table.getn(places)>0 then
                for _,place in ipairs(places) do graph:Add(place,id) end
            elseif entry.catalogue.sortID then
                AddTo(sorts,entry.catalogue.sortID,id)
            else
                table.insert(unknown,id)
            end
        end
    end
    -- Discovered custom quests absent from the shipped corpus still survive.
    for id in pairs(QuestState:SeenIDs()) do
        if not all[id] and not Entities:Exists(id) then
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
