-- Q1: structural source adapter. No UI, audio, persistence or pack dependencies.
-- The shipped corpus remains the source of truth; entities are transient views.
SSCQuestEntities = {}
local Entities=SSCQuestEntities

-- Q3: stable quest-stage components. Numeric events retain the public
-- SoundEvent wire contract; gossip and follow-ups are not quest stages.
local stages={
    {key="accept",event=1,dialogEvent="QUEST_DETAIL",textGetter="GetQuestText",label="Description",bullet="quest-accept"},
    {key="progress",event=2,dialogEvent="QUEST_PROGRESS",textGetter="GetProgressText",label="Progress",bullet="quest-progress"},
    {key="complete",event=3,dialogEvent="QUEST_COMPLETE",textGetter="GetRewardText",label="Completion",bullet="quest-complete"},
}
local byKey,byEvent,byDialog={},{},{}
for _,stage in ipairs(stages) do
    byKey[stage.key]=stage;byEvent[stage.event]=stage;byDialog[stage.dialogEvent]=stage
end
local Stages={}
Entities.Stages=Stages
local function CopyStage(spec)
    if not spec then return nil end
    local result={}
    for k,v in pairs(spec) do result[k]=v end
    return result
end
function Stages:Get(key) return CopyStage(byKey[key]) end
function Stages:ForEvent(event) return CopyStage(byEvent[event]) end
function Stages:ForDialogEvent(event) return CopyStage(byDialog[event]) end

-- The current ClassicAPI quest session is the only live identity authority.
local panelEvents = {[0]="QUEST_GREETING",[1]="QUEST_DETAIL",[2]="QUEST_PROGRESS",[3]="QUEST_COMPLETE"}
function Stages:ReadDialog(event)
    local api = VoiceOver and VoiceOver.C_QuestLog or C_QuestLog
    if not api or type(api.GetQuestDialogInfo) ~= "function" then return nil end
    local ok, dialog = pcall(api.GetQuestDialogInfo)
    if not ok or type(dialog) ~= "table" then return nil end
    local actual = panelEvents[dialog.panelType]
    if not actual or (event and actual ~= event) then return nil end
    local id = dialog.questID
    if dialog.panelType ~= 0 and (type(id) ~= "number" or id <= 0 or id ~= math.floor(id)) then
        return nil
    end
    return dialog, actual
end
function Stages:Keys()
    local result={}
    for _,stage in ipairs(stages) do table.insert(result,stage.key) end
    return result
end
function Stages:Event(key)
    local stage=byKey[key]
    return stage and stage.event
end
function Stages:Reference(id,key)
    local spec=byKey[key]
    id=tonumber(id)
    if not spec or not id or id<=0 or id~=math.floor(id) then return nil end
    return {questID=id,stage=spec.key,event=spec.event,
        audioKey=string.format("%d-%s",id,spec.key),
        reportTarget=string.format("quest/%d/%s",id,spec.key)}
end

-- Q4: content language is independent of audio preference. Do not treat
-- untagged historical captures as English. enGB shares the enUS text key.
function Entities:ClientLocale()
    local shared=Spoken and Spoken.Language
    local locale=shared and shared.GetClientLanguage and shared:GetClientLanguage()
    if not locale then locale=GetLocale and GetLocale() or "enUS" end
    return self:NormalizeLocale(locale)
end
function Entities:NormalizeLocale(locale)
    if locale=="enGB" then return "enUS" end
    if type(locale)=="string" and locale~="" then return locale end
    return "enUS"
end
-- New locale-indexed fields are additive; the original untagged tables
-- remain untouched for migration/inspection. Never silently replace data.
function Entities:LocaleBucket(owner,field,locale,create)
    if not owner then return nil end
    locale=self:NormalizeLocale(locale or self:ClientLocale())
    local map=owner[field]
    if map==nil and create then map={};owner[field]=map end
    if type(map)~="table" then return nil end
    local bucket=map[locale]
    if bucket==nil and create then bucket={};map[locale]=bucket end
    if type(bucket)=="table" then return bucket end
end
function Entities:RememberTitleID(character,title,id)
    if type(title)~="string" or title=="" or type(id)~="number" or
       id<=0 or id~=math.floor(id) then return end
    local bucket=self:LocaleBucket(character,"RecentQuestTitleToIDByLocale",nil,true)
    if not bucket then return end
    local prior=bucket[title]
    if prior==nil then bucket[title]=id
    elseif prior~=id then bucket[title]=false end
end
function Entities:FindRecentTitleID(character,title)
    local bucket=self:LocaleBucket(character,"RecentQuestTitleToIDByLocale")
    local id=bucket and bucket[title]
    if type(id)=="number" and id>0 then return id end
end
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
-- Q2: typed participant identity and relationships are independent of
-- language, GUID encoding, audio packs, and the character's current faction.
-- A typed ID is a reference in the existing corpus, not proof of a spawn.
local nameFields={creature="npcNames",gameobject="objectNames",item="itemNames"}
local function PositiveID(value)
    local id=tonumber(value)
    if id and id>0 and id==math.floor(id) then return id end
end
function Entities:GetParticipant(kind,id)
    id=PositiveID(id)
    local field=nameFields[kind]
    if not id or not field then return nil end
    local raw=Corpus()
    local names=raw and raw[field]
    local name=names and names[id]
    return {key=kind..":"..id,kind=kind,id=id,
        baseName=type(name)=="string" and name or nil,baseLocale="enUS"}
end
-- Interpret legacy field shape in exactly one place. Role and faction
-- belong to the relationship; they are not properties of the participant.
-- Retain source fields and array order for provenance and compatibility.
local participantFields={
    {field="starter",role="starter",kind="creature"},
    {field="starterObject",role="starter",kind="gameobject"},
    {field="starterItem",role="starter",kind="item"},
    {field="starterAlliance",role="starter",kind="creature",faction="Alliance"},
    {field="starterHorde",role="starter",kind="creature",faction="Horde"},
    {field="starters",role="starter",kind="creature",alternative=true},
    {field="ender",role="ender",kind="creature"},
    {field="enderObject",role="ender",kind="gameobject"},
    {field="enders",role="ender",kind="creature",alternative=true},
    {field="enderObjects",role="ender",kind="gameobject",alternative=true},
}
local function Participants(raw)
    local result={}
    if not raw then return result end
    local function Add(spec,value)
        local id=PositiveID(value)
        if not id then return end
        table.insert(result,{key=spec.kind..":"..id,kind=spec.kind,id=id,
            role=spec.role,faction=spec.faction,alternative=spec.alternative or false,
            sourceField=spec.field})
    end
    for _,spec in ipairs(participantFields) do
        local value=raw[spec.field]
        if spec.alternative then
            if type(value)=="table" then
                for _,id in ipairs(value) do Add(spec,id) end
            end
        else Add(spec,value) end
    end
    return result
end
function Entities:GetParticipants(id)
    return Participants(Records()[id])
end
-- A participant can occupy both roles, and a role may have alternatives.
-- Return candidates rather than deciding that every participant speaks.
-- The stage resolver retains the established explicit-ender / same-giver
-- fallback policy. Live interaction and pack fallback are handled outside
-- this source adapter.
local function RoleCandidates(relationships,role,faction)
    local alternatives,seen={},{}
    local first,factionMatch
    local hasRole=false
    for _,p in ipairs(relationships) do
        if p.role==role then
            hasRole=true
            if not p.faction or p.faction==faction then
                if p.alternative then
                    if not seen[p.key] then
                        seen[p.key]=true;table.insert(alternatives,p)
                    end
                elseif p.faction then factionMatch=factionMatch or p
                else first=first or p end
            end
        end
    end
    -- Explicit multiple candidates must not collapse to a pack-selected NPC.
    if table.getn(alternatives)>1 then return alternatives,hasRole end
    local single=factionMatch or first or alternatives[1]
    return single and {single} or {},hasRole
end
function Entities:GetSpeakerCandidates(id,stage,faction)
    if not Stages:Get(stage) then return {} end
    local relationships=self:GetParticipants(id)
    if stage~="accept" then
        local enders=RoleCandidates(relationships,"ender",faction)
        if table.getn(enders)>0 then return enders,"ender" end
    end
    local starters=RoleCandidates(relationships,"starter",faction)
    return starters,stage=="accept" and "starter" or "starterFallback"
end
-- Uncatalogued live quests may still have valid stage/audio references.
function Entities:GetStage(id,stage,faction)
    local result=Stages:Reference(id,stage)
    if not result then return nil end
    result.catalogued=self:Exists(result.questID)
    result.participants,result.participantRole=self:GetSpeakerCandidates(result.questID,stage,faction)
    return result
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
        previousID=raw.prev,chainLabel=chainLabel,noText=raw.notext,
        participants=Participants(raw)}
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
local function Locale() return Entities:ClientLocale() end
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
