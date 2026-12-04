-- Q1: structural source adapter. No UI, audio, persistence or pack dependencies.
-- The shipped corpus remains the source of truth; entities are transient views.
SSCQuestEntities = {}
local Entities=SSCQuestEntities
local empty={}
local function Corpus()
    local raw=_G.SpokenQuestsCompendium
    if raw and type(raw.quests)=="table" then return raw end
end
local function Records()
    local raw=Corpus()
    return raw and raw.quests or empty
end
-- Opaque source identity for cache invalidation, not a record API.
function Entities:SourceToken()
    local raw=Corpus()
    return raw and raw.quests or nil
end
function Entities:Exists(id) return Records()[id]~=nil end
function Entities:BaseTitle(id)
    local raw=Records()[id]
    return raw and raw[1]
end
function Entities:SourceSortName(sort,locale)
    local raw=Corpus()
    local label=raw and raw.sorts and raw.sorts[sort]
    if label then return label[locale] or label[1] end
end
local sourceTypes={
    zones={namespace="upstreamUiMap",scope="spoken_classic"},
    dungeon={namespace="instanceMap",scope="vanilla_instance_catalog"},
    turtleArea={namespace="areaTable",scope="tortoise_snapshot"},
}
local function Source(field,value)
    local spec=sourceTypes[field]
    return {field=field,namespace=spec.namespace,scope=spec.scope,value=value}
end
local function Normalize(id,raw)
    if not raw then return nil end
    local references={}
    -- Preserve the existing in-game catalogue, not actual objective geography.
    if type(raw.zones)=="table" and table.getn(raw.zones)>0 then
        for _,value in ipairs(raw.zones) do
            local zone=Source("zones",value)
            if raw.dungeon then
                table.insert(references,{source=Source("dungeon",raw.dungeon),context=zone})
            else table.insert(references,{source=zone}) end
        end
    elseif type(raw.turtleArea)=="number" and raw.turtleArea>0 then
        table.insert(references,{source=Source("turtleArea",raw.turtleArea)})
    end
    local chainLabel
    if type(raw.name)=="number" then chainLabel={questID=raw.name}
    elseif type(raw.name)=="table" then
        local names={}
        for k,v in pairs(raw.name) do names[k]=v end
        chainLabel={names=names}
    end
    return {id=id,baseTitle=raw[1],
        catalogue={references=references,sortID=raw.sort},
        eligibility={raceMask=raw.races,classMask=raw.classes},
        previousID=raw.prev,chainLabel=chainLabel,noText=raw.notext}
end
-- Fresh normalized structural entity; no mutable reference to source records.
function Entities:Get(id) return Normalize(id,Records()[id]) end
function Entities:Each()
    local records=Records()
    local id,finished
    return function()
        if finished then return nil end
        local raw
        id,raw=next(records,id)
        if id then return id,Normalize(id,raw) end
        finished=true
    end
end
function Entities:Registry()
    local r=SpokenEnv and SpokenEnv.Locations
    if r and r:IsReady() then return r end
end
local function ResolveReference(r,reference)
    local id,status
    if type(reference.value)~="number" then status="unknown"
    elseif not r then status="unavailable"
    else id,status=r:ResolveContentIdentifier(reference.namespace,reference.value,reference.scope) end
    return {field=reference.field,namespace=reference.namespace,scope=reference.scope,
        value=reference.value,locationID=id,status=id and "resolved" or status or "unknown"}
end
local raceBits={[95]=32,[96]=33}
-- Stock 1.12 UnitRace/UnitClass commonly return only localized/token names;
-- modern ClassicAPI may provide numeric IDs. Handle either without guessing
-- IDs for Turtle-exclusive races that this client does not report numerically.
local raceIDs={Human=1,Orc=2,Dwarf=3,NightElf=4,Scourge=5,Undead=5,
    Tauren=6,Gnome=7,Troll=8}
local classIDs={WARRIOR=1,PALADIN=2,HUNTER=3,ROGUE=4,PRIEST=5,
    SHAMAN=7,MAGE=8,WARLOCK=9,DRUID=11}
-- Upstream's arithmetic race/class-mask check (avoids 32-bit bitwise truncation).
local function Has(mask,id,bits)
    if not id or id<1 then return true end
    return math.floor(mask / (2 ^ (bits and bits[id] or id-1))) % 2 == 1
end
function Entities:IsEligible(quest)
    if quest.eligibility.raceMask then
        local _,raceToken,race=UnitRace("player")
        race=race or raceIDs[raceToken]
        if not Has(quest.eligibility.raceMask,race,raceBits) then return false end
    end
    if quest.eligibility.classMask then
        local _,classToken,class=UnitClass("player")
        class=class or classIDs[classToken]
        if not Has(quest.eligibility.classMask,class) then return false end
    end
    return true
end
local function Locale() return GetLocale and GetLocale() or "enUS" end
-- One description of an entity, regardless of its imported source.
-- A ready registry is authoritative, including unknown classifications.
-- Cache only inside a tree build; public assignment results stay fresh.
function Entities.DescribeLocation(r,id,cache)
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
-- Canonical assignment model. Raw source IDs remain scoped provenance.
-- 'source' identifies the quest's catalogued place. 'context' is only a
-- source filing reference; it is NOT an objective, containment or entrance
-- assertion. 'provenance' preserves repeated and aliased source references.
-- A missing registry or unknown scoped ID never triggers native ID guessing.
function Entities.ReferenceKey(ref)
    if not ref then return "" end
    return ref.locationID or (ref.namespace..":"..ref.scope..":"..tostring(ref.value))
end
function Entities.ResolveLocations(entry,r,cache)
    local result,byKey={},{}
    if not entry then return result end
    local function Add(source,context)
        local key=Entities.ReferenceKey(source).."|"..Entities.ReferenceKey(context)
        local evidence={source=source,context=context}
        local prior=byKey[key]
        if prior then
            table.insert(prior.provenance,evidence)
            return
        end
        local item={locationID=source.locationID,status=source.status,
            contextLocationID=context and context.locationID,
            source=source,context=context,provenance={evidence},
            location=Entities.DescribeLocation(r,source.locationID,cache),
            contextLocation=Entities.DescribeLocation(r,context and context.locationID,cache)}
        byKey[key]=item
        table.insert(result,item)
    end
    for _,reference in ipairs(entry.catalogue.references) do
        Add(ResolveReference(r,reference.source),reference.context and ResolveReference(r,reference.context))
    end
    return result
end
function Entities:GetLocationAssignments(id)
    return self.ResolveLocations(self:Get(id),self:Registry())
end
