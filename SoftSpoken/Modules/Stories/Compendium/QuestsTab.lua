-- Stories quest browser: adapter for Core's shared Compendium virtual list.
-- QuestCatalog.lua owns the quest index and chain grouping;
-- QuestState.lua owns gameplay and persistent discovery state.
SSCQuestsTab = SSCQuestsTab or {}
local QuestsTab=SSCQuestsTab
local Compendium=SpokenCompendium
local QuestState=SSCQuestState
local QuestCatalog=SSCQuestCatalog
local Entities=assert(SSCQuestEntities)
local Preload=SSCQuestPortraitPreload
local list,panel,page,details,tree
local treeRevision=-1
local treeRegistry,treeCorpus,treeLocale,treeCharacter
local selectedQuestID
local chainView,chainExpanded
local opened={ ["location:kalimdor"]=true,["location:eastern_kingdoms"]=true,["section:other"]=true }
local filter=""
local searchClosed={}
local onlyVoiceCache={}

-- Recomputed when voice packs or the preferred language change. Without this,
-- a negative lookup made before deferred Quests data loaded remains stale.
function QuestsTab:InvalidateVoiceCache()
    onlyVoiceCache={}
    local overlay=VoiceOver and VoiceOver.QuestOverlayUI
    if overlay and overlay.InvalidateVoiceSelection then overlay:InvalidateVoiceSelection() end
    if Preload and Preload.active then Preload:Stop() end
    if Compendium and Compendium.IsOpen and Compendium:IsOpen("quests") then
        Compendium:Refresh()
    end
end
if Spoken and Spoken.RegisterCallback then
    Spoken:RegisterCallback("VOICE_PACKS_LOADED",function() QuestsTab:InvalidateVoiceCache() end)
    Spoken:RegisterCallback("VOICE_LANGUAGE_CHANGED",function() QuestsTab:InvalidateVoiceCache() end)
end
local function Lower(text)
    return string.lower(tostring(text or ""))
end
local function Settings(key,value)
    return QuestState:Setting(key,value)
end
local function EnsureCatalog()
    local source=Entities:SourceToken()
    if not source then
        QuestsTab.loadError="Quest catalog data is unavailable. Reinstall SoftSpoken."
        tree=nil;selectedQuestID=nil;chainView=nil
        return nil
    end
    QuestsTab.loadError=nil
    local registry=Entities:Registry()
    local locale=Entities:ClientLocale()
    local _,raceToken,raceID=UnitRace("player")
    local _,classToken,classID=UnitClass("player")
    local character=tostring(raceID or raceToken)..":"..tostring(classID or classToken)
    if not tree or treeRevision~=QuestState.revision or treeRegistry~=registry or
       treeCorpus~=source or treeLocale~=locale or treeCharacter~=character then
        local before=QuestState.revision
        -- Corpus replacement can retain a removed quest as journal-only
        -- history. Do not keep a detail selection from the old corpus.
        if treeCorpus and treeCorpus~=source then
            selectedQuestID=nil;chainView=nil
        end
        tree=QuestCatalog:BuildTree()
        QuestState:SeedActive(tree.idSet)
        -- Rebuild only if seeding actually changed the journal.
        if before~=QuestState.revision then tree=QuestCatalog:BuildTree() end
        treeRevision=QuestState.revision
        treeRegistry,treeCorpus,treeLocale,treeCharacter=registry,source,locale,character
        if selectedQuestID and not tree.idSet[selectedQuestID] then
            selectedQuestID=nil;chainView=nil
        end
    end
    return tree
end
local function Status(id)
    if QuestState:IsCompleted(id) then return "Completed" end
    if QuestState:IsActive(id) then return "In progress" end
    if QuestState:IsSeen(id) then return "Previously encountered" end
    return "Not discovered"
end
local function HasVoice(id)
    if onlyVoiceCache[id]~=nil then return onlyVoiceCache[id] end
    local v=VoiceOver
    local resolver=v and v.DataModules
    if not resolver or not resolver.PrepareQuest then return false end
    local result=false
    for _,stage in ipairs(Entities.Stages:Keys()) do
        local kind=Entities.Stages:Event(stage)
        if kind then
            local ok,request,voiced=pcall(resolver.PrepareQuest,resolver,{event=kind,questID=id},"availability")
            if ok and voiced then result=true;break end
        end
    end
    onlyVoiceCache[id]=result
    return result
end
local function IsVisible(id)
    if Settings("foundOnly") and not QuestState:IsSeen(id) then return false end
    if Settings("voicedOnly") and not HasVoice(id) then return false end
    return true
end
local function Match(str)
    return filter=="" or string.find(Lower(str),filter,1,true)~=nil
end
local function Matching(node,forced)
    if node.leaf then
        return IsVisible(node.id) and (forced or Match(QuestCatalog:Title(node.id)))
    end
    local full=forced or Match(node.label)
    for _,child in ipairs(node.children) do
        if Matching(child,full) then return true end
    end
    return false
end
local function Count(node)
    local found,total,completed=0,0,0
    for id in pairs(node.idSet or {}) do
        if IsVisible(id) then
            total=total+1
            if QuestState:IsSeen(id) then found=found+1 end
            if QuestState:IsCompleted(id) then completed=completed+1 end
        end
    end
    return found,total,completed
end
local function AddRow(rows,node,depth,forceMatch)
    if not Matching(node,forceMatch) then return end
    if node.leaf then
        table.insert(rows,{kind="quest",leaf=true,id=node.id,depth=depth,
            label=QuestCatalog:Title(node.id),locked=not QuestState:IsSeen(node.id) and not Settings("unlock"),
            missing=not QuestState:IsSeen(node.id)})
        return
    end
    local openedNow = (filter~="" and not searchClosed[node.key]) or
        (filter=="" and opened[node.key]==true)
    local found,total,completed=Count(node)
    if total==0 then return end
    table.insert(rows,{kind=node.kind,key=node.key,label=node.label,depth=depth,
        leaf=false,open=openedNow, count=completed,total=total, found=found,
        instanceType=node.instanceType,iconType=node.iconType,locationID=node.locationID,
        contextLocationID=node.contextLocationID})
    if openedNow then
        local all=forceMatch or Match(node.label)
        for _,child in ipairs(node.children) do AddRow(rows,child,depth+1,all) end
    end
end
-- Contextual chain browser reuses the virtual list, not the geography
-- tree. All counters remain local to this view; journal totals are unchanged.
local function ChainRows(roots)
    local chain=selectedQuestID and QuestCatalog:GetQuestChain(selectedQuestID)
    if not chain or chain.id~=chainView then return nil end
    local rows={{kind="section",key="chain:back",label="Back to locations",chainBack=true}}
    local members,byID,visibleChildren={},{},{}
    local found,completed=0,0
    -- Filter by actual current tree membership first (race/class gates),
    -- then the same discovery/voice filters as geographic browsing.
    for _,member in ipairs(chain.members) do
        if roots.idSet[member.id] and IsVisible(member.id) and Match(QuestCatalog:Title(member.id)) then
            table.insert(members,member)
            byID[member.id]=member
            if member.previousID then
                visibleChildren[member.previousID]=(visibleChildren[member.previousID] or 0)+1
            end
            if QuestState:IsSeen(member.id) then found=found+1 end
            if QuestState:IsCompleted(member.id) then completed=completed+1 end
        end
    end
    local total=table.getn(members)
    local label="Quest chain"
    -- Disclose incomplete source linkage only for visible members.
    for _,member in ipairs(members) do
        if member.missingPreviousID then label="Quest chain (incomplete)";break end
    end
    if chain.cycle then label="Quest chain (cyclic source)" end
    table.insert(rows,{kind="chain",key="chain:view:"..chain.id,label=label,
        open=chainExpanded,chainToggle=true,total=total,count=completed,found=found})
    if chainExpanded then
        -- Indent only visible branching ancestors, not the length of a
        -- linear chain. Hidden members do not leak their titles or IDs.
        local depths={}
        for _,member in ipairs(members) do
            local prior=byID[member.previousID]
            local depth=prior and (depths[prior.id] or 0) or 0
            if prior and (visibleChildren[prior.id] or 0)>1 then depth=math.min(3,depth+1) end
            depths[member.id]=depth
            table.insert(rows,{kind="quest",leaf=true,id=member.id,depth=1+depth,
                label=QuestCatalog:Title(member.id),
                locked=not QuestState:IsSeen(member.id) and not Settings("unlock"),
                missing=not QuestState:IsSeen(member.id),chainMember=true})
        end
    end
    return rows
end
function QuestsTab:BuildRows()
    local roots=EnsureCatalog()
    if not roots then return {} end
    if chainView then
        local rows=ChainRows(roots)
        if rows then return rows end
        chainView=nil
    end
    local rows={}
    for _,node in ipairs(roots.children) do AddRow(rows,node,0,false) end
    return rows
end
function QuestsTab:IsSelected(item)
    return item.leaf and item.id==selectedQuestID or false
end
local function PageEntry()
    if QuestsTab.loadError and not tree then
        return {title="Stories",subtitle="Missing companion data",text=QuestsTab.loadError,empty=true}
    end
    if not selectedQuestID then
        return {title="Stories",subtitle="Quest acceptance, progress and completion",
            text="Select a quest to read its dialogue and replay available recordings."}
    end
    local title=QuestCatalog:Title(selectedQuestID,true)
    local status=Status(selectedQuestID)
    local place=QuestCatalog:GeographyLabel(selectedQuestID)
    local subtitle=place.."  ·  "..status
    local chain=QuestCatalog:GetQuestChain(selectedQuestID)
    local onSubtitle
    if chain then
        subtitle=(chainView and "Back to locations  ·  " or "View chain  ·  ")..subtitle
        onSubtitle=function() QuestsTab:ToggleChainView() end
    end
    return {title=title,subtitle=subtitle,key="quest:"..selectedQuestID,
        onSubtitle=onSubtitle,text=""}
end
function QuestsTab:Refresh()
    if not list then return end
    -- Turning off the Settings unlock checkbox must also revoke any
    -- previously selected undiscovered quest's detail page.
    if selectedQuestID and not QuestState:IsSeen(selectedQuestID) and not Settings("unlock") then
        selectedQuestID=nil
        chainView=nil
    end
    -- Selected quest first; visible-row work starts only after the list redraw.
    if Preload then
        if Compendium and Compendium.IsOpen and Compendium:IsOpen("quests") then
            Preload:Start()
            Preload:Selected(selectedQuestID)
        else
            Preload:Stop()
        end
    end
    list:Render()
    if page then
        local entry=PageEntry()
        page:Show(entry)
        if details then details:Show(selectedQuestID) end
    end
end
function QuestsTab:ToggleChainView()
    local roots=EnsureCatalog()
    if not roots then self:Refresh();return end
    if chainView then chainView=nil
    else
        if not selectedQuestID or not roots.idSet[selectedQuestID] or
           (not QuestState:IsSeen(selectedQuestID) and not Settings("unlock")) then return end
        local chain=QuestCatalog:GetQuestChain(selectedQuestID)
        if not chain then return end
        chainView=chain.id
        chainExpanded=true
    end
    filter="";searchClosed={}
    if list and list.ClearSearch then list:ClearSearch() end
    self:Refresh()
    if list then
        if chainView and list.ScrollToSelection then list:ScrollToSelection()
        elseif list.ScrollTo then list:ScrollTo(0) end
    end
end
function QuestsTab:Select(item)
    if item.chainBack then self:ToggleChainView();return end
    if item.chainToggle then
        chainExpanded=not chainExpanded;self:Refresh();return
    end
    if item.leaf then
        local roots=EnsureCatalog()
        if item.locked or not roots or not roots.idSet[item.id] or not IsVisible(item.id) or
            (not QuestState:IsSeen(item.id) and not Settings("unlock")) then return end
        if chainView then
            local chain=QuestCatalog:GetQuestChain(item.id)
            if not chain or chain.id~=chainView then return end
        end
        selectedQuestID=item.id
    else
        if filter~="" then
            -- Upstream allows closing a branch even when search opens it.
            searchClosed[item.key]=not searchClosed[item.key] or nil
        else
            opened[item.key]=not opened[item.key]
        end
    end
    QuestsTab:Refresh()
end
local function Build(panelFrame)
    panel=panelFrame
    EnsureCatalog()
    list=Compendium.NewList(panelFrame,{
        search="Search",
        none="No matching quests.",
        noneDiscovered="No quests discovered yet.",
        discoveryOnly=function()
            return not QuestsTab.loadError and Settings("foundOnly") and not Settings("voicedOnly")
        end,
        only="Discovered Only",
        onlyGet=function() return Settings("foundOnly") end,
        onlySet=function(on) Settings("foundOnly",on) end,
        checks={
            {label="Voiced Only",get=function() return Settings("voicedOnly") end,
                set=function(on) Settings("voicedOnly",on) end},
        },
        build=function() return QuestsTab:BuildRows() end,
        isSelected=function(item) return QuestsTab:IsSelected(item) end,
        onClick=function(item) QuestsTab:Select(item) end,
        onHover=function(item)
            if Preload and Compendium and Compendium.IsOpen and Compendium:IsOpen("quests") then Preload:Hover(item) end
        end,
        onVisibleRows=function(items,first,last)
            if Preload and Compendium and Compendium.IsOpen and Compendium:IsOpen("quests") then
                Preload:Visible(items,first,last)
            end
        end,
        onSearch=function(text)
            filter=Lower(string.gsub(string.gsub(text or "","^%s+",""),"%s+$",""))
            searchClosed={}
            QuestsTab:Refresh()
        end,
    })
    panelFrame.Refresh=function() QuestsTab:Refresh() end
    panelFrame.listInset=list.inset
    -- Use the very same right-page construction as Places and Readables.
    -- The shared Compendium skin owns parchment art, geometry and scroll
    -- chrome; Quests supplies only quest-specific content and actions.
    local pageInset
    pageInset, page = Compendium.CreatePagePane(panelFrame, list, function(holder)
        return SSCLorePage.CreateLorePage(holder)
    end)
    if SSCQuestPage and SSCQuestPage.Create then
        details=SSCQuestPage.Create(page)
    end
    panelFrame.pageInset=pageInset
    panelFrame.page=page.frame
    page:Show(PageEntry())
end
-- Register before PLAYER_ENTERING_WORLD; zone tab can register before or
-- after this one without requiring a window rewrite.
if Compendium and Compendium.Register and not Compendium:Tab("quests") then
    Compendium:Register("quests",{
        label="Stories",order=0,title="Azeroth's Compendium",
        build=Build,
        onShow=function() QuestState:ReadLog() end,
        onHide=function() if Preload then Preload:Stop() end end,
        -- A second click on the currently selected tab returns to its landing
        -- page; switching away and back never clears the current quest.
        onReselect=function() selectedQuestID=nil;chainView=nil;QuestsTab:Refresh() end,
        -- The Quests module switch governs both audio and its Compendium page.
        -- Gossip has its own independent narration switch.
        enabled=function() return Spoken and Spoken.IsPartOn and Spoken:IsPartOn("quests") end,
        unlock={
            get=function() return Settings("unlock") end,
            set=function(on)
                Settings("unlock",on)
                QuestsTab:Refresh()
            end,
        },
    })
end
