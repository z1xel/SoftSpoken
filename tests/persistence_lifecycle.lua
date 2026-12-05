-- D6C: one process per login, real bundled AceDB and real Core/module DB
-- initialization. Only the client file loader and native importer are simulated.
-- The Python runner creates an isolated fixture directory; never use real WTF.
local dir, scenario, player = assert(arg[1]), assert(arg[2]), assert(arg[3])
local realm = "Test Realm"
local key = player .. " - " .. realm
local function file(name) return dir .. "/" .. name .. ".lua" end
local function Encode(value)
    local kind = type(value)
    if kind == "string" then return string.format("%q", value) end
    if kind == "number" or kind == "boolean" or kind == "nil" then return tostring(value) end
    assert(kind == "table", "unexpected serialized type: " .. kind)
    local parts = {}
    for k,v in pairs(value) do
        parts[#parts+1] = "[" .. Encode(k) .. "]=" .. Encode(v) .. ","
    end
    table.sort(parts)
    return "{" .. table.concat(parts) .. "}"
end
local function Write(name, values)
    local f = assert(io.open(file(name), "w"))
    for k,v in pairs(values) do
        assert(string.find(k, "^%a[%w_]*$"), "invalid fixture variable")
        f:write(k, " = ", Encode(v), "\n")
    end
    f:close()
end
local function Read(name)
    local f = io.open(file(name), "r")
    if not f then return {} end
    f:close()
    -- Only execute fixture files produced by this test in its private temp
    -- directory. This is NOT a proposed implementation of the native parser.
    local chunk = assert(loadfile(file(name)))
    local env = {}
    setfenv(chunk, env)
    chunk()
    return env
end
local function CharFile(addon, name)
    return "char_" .. (name or player) .. "_" .. addon
end
local function AccountFile(addon) return "account_" .. addon end
local function Eq(actual, expected, label)
    assert(actual == expected, (label or "value") .. ": got " .. tostring(actual)
        .. ", expected " .. tostring(expected))
end
local function Same(actual, expected, label)
    Eq(Encode(actual), Encode(expected), label)
end

if scenario == "seed" then
    Write(AccountFile("SoftSpoken"), {SpokenSettings = {
        profileKeys = {["Alice - Test Realm"]="Shared",["Bob - Test Realm"]="Shared"},
        profiles = {Shared={Frame={FrameScale=1.1},Parts={zones=false}},
            Inactive={Frame={FrameScale=1.9}}},
        char = {["Bob - Test Realm"]={IsPaused=true}},
        global = {Layout={Narrator={left=42,top=90,width=300}}, custom="keep"},
    }})
    Write(AccountFile("SoftSpoken_Stories"), {SpokenQuestsSettings = {
        profileKeys = {["Alice - Test Realm"]="A",["Bob - Test Realm"]="B"},
        profiles={A={Audio={Autoplay=false,DisabledVoicePacks={PackA=true}}},
            B={Audio={GreetingFirst=true}},Inactive={DebugEnabled=true}},
        char={["Alice - Test Realm"]={hasSeenGossipForNPC={npcA=true},RecentQuestTitleToID={QuestA=101}},
            ["Bob - Test Realm"]={hasSeenGossipForNPC={npcB=true}}},
    }})
    Write(AccountFile("SoftSpoken_Writings"), {SSBSettings={autoplay=false,readOnce=true,fontSize=16}})
    for _, name in ipairs({"Alice","Bob","HistoryOnly"}) do
        local id = name == "Alice" and 101 or name == "Bob" and 202 or 303
        Write(CharFile("SoftSpoken_Stories",name), {SSCQuestJournal={
            seen={[id]=true},completed={[id]=true},titles={[id]="Quest "..name},
            dialogue={[id]={accept="Hello, "..name.."\nSecond line"}},settings={foundOnly=false,unlock=true},
            custom={keep=name},
        }})
        Write(CharFile("SoftSpoken_Places",name), {SSZCharacter={
            visited={["1411"]=true,["z:1411"]=true},heard={["s:1411:The Razor-Hill"]=true},greeted=true,
            settings={auto=false,holdCombat=true,captions=false,
                discoveryDefaultMigrated=true,mode="unheard",loreFontSize=18},
        }})
        Write(CharFile("SoftSpoken_Writings",name), {SSBCharacter={
            read={[id]=true},locations={[id]={[1411]="encounter"}},
            acquisitions={[id]={[1411]=2}},
        }})
    end
    print("PASS: seeded released account and character files")
    return
end

-- Match the actual TOC declarations rather than hardcode what the client saves.
local declared = {account={},character={}}
for line in io.lines("SoftSpoken/SoftSpoken.toc") do
    local _,_,kind,names = string.find(line, "^## (SavedVariables%a*):%s*(.+)$")
    if kind then
        local scope = kind == "SavedVariables" and "account" or "character"
        for name in string.gmatch(names, "[%w_]+") do
            table.insert(declared[scope], name)
        end
    end
end
local function LoadScope(scope, path)
    local values = Read(path)
    for _, name in ipairs(declared[scope]) do _G[name] = values[name] end
end
local function SaveScope(scope, path)
    local values = {}
    for _, name in ipairs(declared[scope]) do values[name] = _G[name] end
    Write(path, values)
end
local accountFile, characterFile = AccountFile("SoftSpoken"), CharFile("SoftSpoken")
LoadScope("account", accountFile)
LoadScope("character", characterFile)
local originalAccount, originalCharacter = Read(accountFile), Read(characterFile)
local originalLegacy = originalAccount.SpokenSettings

-- Real libraries, including their PLAYER_LOGOUT cleanup handler.
table.setn = function() end
GetRealmName = function() return realm end
UnitName = function() return player end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitRace = function() return "Human", "Human" end
UnitFactionGroup = function() return "Alliance", "Alliance" end
GetLocale = function() return "enUS" end
local errors, frames = {}, {}
geterrorhandler = function()
    return function(err) table.insert(errors,tostring(err)) end
end
CreateFrame = function()
    local frame = {events={},scripts={}}
    function frame:RegisterEvent(name) self.events[name]=true end
    function frame:UnregisterEvent(name) self.events[name]=nil end
    function frame:SetScript(name, callback) self.scripts[name]=callback end
    table.insert(frames, frame)
    return frame
end
local lib = "SoftSpoken/Libs/"
dofile(lib.."LibStub/LibStub.lua")
dofile(lib.."CallbackHandler-1.0/CallbackHandler-1.0.lua")
dofile(lib.."AceCore-3.0/AceCore-3.0.lua")
dofile(lib.."AceDB-3.0/AceDB-3.0.lua")
local timer = LibStub:NewLibrary("AceTimer-3.0",1)
function timer:Embed(target) return target end
local ace = LibStub:NewLibrary("AceAddon-3.0",1)
function ace:GetAddon() return nil end
function ace:NewAddon() return {} end

dofile("SoftSpoken/Environment.lua")
dofile("tests/load_location_registry.lua")()
dofile("SoftSpoken/Locations/History.lua")
dofile("SoftSpoken/Persistence.lua")
dofile("SoftSpoken/Migration.lua")
SpokenEnv.Version = {IsAnyLegacy=true}
dofile("SoftSpoken/Core.lua")
VoiceOver = setmetatable({_G=_G}, {__index=_G})
dofile("SoftSpoken/Modules/Stories/Enums.lua")
dofile("SoftSpoken/Modules/Stories/QuestEntities.lua")
dofile("SoftSpoken/Modules/Stories/QuestRuntime.lua")
dofile("SoftSpoken/Modules/Places/Runtime.lua")
dofile("SoftSpoken/Modules/Places/Settings.lua")
dofile("SoftSpoken/Modules/Writings/Core.lua")
dofile("SoftSpoken/Strings.lua")
-- Options reads the shared locale inventory at file load, as in the manifest.
dofile("SoftSpoken/Language.lua")
dofile("SoftSpoken/UI/Options.lua")

local P, core, options = SpokenEnv.Persistence, SpokenEnv.CoreController, SpokenEnv.Options
local calls = {}
ImportSavedVariables = function(addon)
    table.insert(calls,addon)
    if scenario == "fail" and addon == "SoftSpoken_Stories" then error("simulated unreadable file") end
    if scenario == "reload" or scenario == "lost" or scenario == "newreload" then
        error("completed character attempted import")
    end
    return Read(AccountFile(addon)), Read(CharFile(addon))
end
local function Logout()
    event = "PLAYER_LOGOUT"
    local fired = 0
    for _, frame in ipairs(frames) do
        if frame.events.PLAYER_LOGOUT and frame.scripts.OnEvent then
            frame.scripts.OnEvent()
            fired = fired + 1
        end
    end
    assert(fired > 0, "real AceDB logout handler not exercised")
    Eq(table.getn(errors),0,table.concat(errors,"\n"))
    SaveScope("account",accountFile)
    SaveScope("character",characterFile)
    Same(Read(accountFile).SpokenSettings, originalLegacy, "passive legacy data changed")
end
-- DEV6 uses the actual coordinator, Core initialization/finalization, and
-- module database adapters. Mock the feature UI/event installation and
-- timer execution, not storage, profile operations or serialization.
local function Fire(name)
    event = name
    for _, frame in ipairs(frames) do
        if frame.events[name] and frame.scripts.OnEvent then frame.scripts.OnEvent() end
    end
end
local function SetupStartup()
    local env = SpokenEnv
    env.NarratorWindow={Initialize=function() end}
    env.Transcript={Initialize=function() end}
    env.Minimap={Setup=function() end}
    env.Sources={Iterate=function() return function() end end}
    env.Callbacks={Register=function() end,Fire=function() end}
    env.SoundQueue={SetPaused=function() end}
    options.Setup=function() end
    options.UpdateRows=function() end
    core.ScheduleTimer=function() end
    for _, module in ipairs({VoiceOver.StoriesAddon,SpokenPlacesRuntime,SpokenWritings}) do
        module.Initialize=function(self,worldReady)
            self:InitDB()
            self.initialized=true
            self.worldReady=worldReady
        end
        module.RefreshConfig=function() end
    end
    SlashCmdList={}
    -- The native API contract is present in these storage lifecycle fixtures.
    -- ImportSavedVariables is deliberately independent of that contract.
    local noop=function() end
    env.SoundUtils={BackendError=function() return nil end}
    UnitGUID=noop
    C_QuestLog={GetQuestDialogInfo=noop,GetQuestIDForLogIndex=noop,GetTitleForQuestID=noop,
        RequestLoadQuestByID=noop,IsOnQuest=noop}
    GetQuestsCompleted=noop
    C_CreatureInfo={GetCreatureID=noop,GetCreatureInfoByID=noop,RequestLoadCreatureByID=noop}
    SetPortraitTextureFromCreatureDisplayID=noop
    C_Item={GetItemIconByID=noop}
    C_GossipInfo={GetOptions=noop,SelectOption=noop,SelectOptionByIndex=noop}
    C_Timer={After=noop}
    RunNextFrame=noop
    C_DurationUtil={CreateDuration=noop}
    Enum={StatusBarInterpolation={},StatusBarTimerDirection={}}
    dofile("SoftSpoken/Startup.lua")
    return env.StartupController
end

if scenario == "dev" or scenario == "devlogout" or scenario == "devcrash" then
    local originalAccountRef, originalCharacterRef, legacyRef =
        SoftSpokenDB, SoftSpokenCharacterDB, SpokenSettings
    local function Unchanged()
        Eq(SoftSpokenDB,originalAccountRef,"account reference changed")
        Eq(SoftSpokenCharacterDB,originalCharacterRef,"character reference changed")
        Eq(SpokenSettings,legacyRef,"legacy reference changed")
        Same(SoftSpokenDB,originalAccount.SoftSpokenDB,"account changed")
        Same(SoftSpokenCharacterDB,originalCharacter.SoftSpokenCharacterDB,"character changed")
        Same(SpokenSettings,originalLegacy,"legacy changed")
    end
    ImportSavedVariables=nil
    local startup=SetupStartup()
    Fire("PLAYER_LOGIN")
    Eq(startup:GetState(),"blocked","missing importer must block normal startup")
    assert(not P.root and not P.character)
    Unchanged()
    Fire("PLAYER_ENTERING_WORLD")
    -- A trap confirms DEV never tries the importer even if it appears later.
    ImportSavedVariables=function()
        table.insert(calls,"unexpected DEV import")
        error("DEV must not import")
    end
    SlashCmdList.SPOKEN("dev")
    Eq(startup:GetState(),"dev")
    Eq(P.mode,"dev")
    assert(P.startupComplete and core.enabled)
    Eq(table.getn(calls),0)
    local root,ch=P.root,P.character
    local H=SpokenEnv.LocationHistory
    H:Validate(ch)
    Eq(ch.geographyVersion,1)
    assert(ch.migrationVersion==nil and root.sv.migration==nil)
    Eq(root.profile.Frame.FrameScale,0.7,"fresh settings")
    assert(not next(ch.Stories.journal.completed) and not next(ch.Places.visited)
        and not next(ch.Writings.read),"fresh DEV history")
    Eq(VoiceOver.StoriesAddon.character,ch.Stories)
    Eq(SpokenWritings.character,ch.Writings)
    assert(VoiceOver.StoriesAddon.worldReady and SpokenPlacesRuntime.worldReady)
    Unchanged()
    local st,pl,wr=P:ModuleDB("Stories"),P:ModuleDB("Places"),P:ModuleDB("Writings")
    root.profile.Frame.FrameScale=1.66
    root.global.Layout={Narrator={left=999,top=100,width=300}}
    root.profile.Parts.zones=false
    st.profile.Audio.Autoplay=false
    pl.profile.mode="unheard"
    wr.profile.readOnce=true
    local current=root:GetCurrentProfile()
    options:SetProfile("DEV only")
    options:CopyProfile(current)
    Eq(root.profile.Frame.FrameScale,1.66)
    Eq(st.profile.Audio.Autoplay,false)
    Eq(pl.profile.mode,"unheard")
    Eq(wr.profile.readOnce,true)
    ch.Stories.journal.completed[60606]=true
    ch.Stories.journal.titles[60606]="DEV only"
    assert(H:PlaceMark(ch.Places,"visited","1411/southfury river"))
    SpokenPlacesRuntime.MarkHeard("s:1411:southfury river")
    assert(H:PlaceHas(ch.Places,"heard","s:1411:southfury river"))
    assert(not H:PlaceHas(ch.Places,"visited","1413/southfury river"))
    SpokenWritings:MarkBookFound(60606)
    SpokenWritings:MarkBookRead(60606)
    assert(SpokenWritings:IsBookFound(60606) and SpokenWritings:HasReadBook(60606))
    assert(H:BookMark(ch.Writings,60606,"hyjal","world"))
    assert(H:Acquire(ch.Writings,60606,"hyjal",3))
    SlashCmdList.SPOKEN("dev")
    Eq(P.root,root)
    Eq(P.character,ch)
    assert(not startup:Start("normal"))
    Unchanged()
    if scenario=="devcrash" then
        -- Terminate the simulated process without any logout or save.
        print("PASS: DEV abrupt exit leaves original files alone ("..player..")")
        return
    end
    local reloads=0
    ReloadUI=function() reloads=reloads+1 end
    if scenario=="dev" then
        SlashCmdList.SPOKEN("undev")
        Eq(reloads,1)
        Eq(startup:GetState(),"dev","undev must not switch live storage")
    end
    Logout()
    Unchanged()
    Same(Read(accountFile),originalAccount,"serialized account changed")
    Same(Read(characterFile),originalCharacter,"serialized character changed")
    print("PASS: DEV temporary history, settings, "..scenario.." serialization ("..player..")")
    return
elseif scenario=="normalcheck" or scenario=="freshnormal" then
    -- Completed characters can start without the importer; a first clean
    -- normal login uses the fixture importer. Both reject a live DEV switch.
    if scenario=="normalcheck" then ImportSavedVariables=nil end
    local startup=SetupStartup()
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    Eq(startup:GetState(),"running")
    Eq(P.mode,"normal")
    assert(P.startupComplete and P.root.sv==SoftSpokenDB and P.character==SoftSpokenCharacterDB)
    local root,ch=P.root,P.character
    if scenario=="normalcheck" then
        Eq(root:GetCurrentProfile(),"Alice Current")
        Eq(root.profile.Frame.FrameScale,1.25)
        assert(ch.Stories.journal.completed[101] and ch.Stories.journal.completed[909])
        assert(ch.Writings.read[909])
        Eq(table.getn(calls),0)
    else
        Eq(root.profile.Frame.FrameScale,0.7)
        Eq(root.sv.migration.characters[key],"new")
        Eq(table.getn(calls),4)
    end
    assert(not root.profiles["DEV only"] and not ch.Stories.journal.completed[60606]
        and not ch.Writings.read[60606])
    SlashCmdList.SPOKEN("dev")
    Eq(startup:GetState(),"running")
    Eq(P.root,root)
    Eq(P.character,ch)
    Logout()
    print("PASS: normal startup after DEV, no temporary state ("..player..")")
    return
end

if scenario == "fail" then
    assert(not pcall(function() P:RecoverLegacy() end))
    assert(not SoftSpokenDB and not SoftSpokenCharacterDB)
    Logout()
    assert(not Read(accountFile).SoftSpokenDB)
    print("PASS: failure followed by client-like logout retains legacy Core")
    return
end

assert(P:RecoverLegacy())
core:InitDB()
local root, char = P.root, P.character
local H=SpokenEnv.LocationHistory
Eq(char.geographyVersion,1,"canonical geography version")
H:Validate(char)
local stories, places, writings = P:ModuleDB("Stories"),P:ModuleDB("Places"),P:ModuleDB("Writings")
Eq(root.sv,SoftSpokenDB)
Eq(VoiceOver.StoriesAddon.db,stories)
Eq(SpokenPlacesRuntime.db,places)
Eq(SpokenWritings.db,writings)
Eq(root.keys.char,key,"AceDB character key")
Eq(stories.keys.profile,root:GetCurrentProfile())
Eq(places.keys.profile,root:GetCurrentProfile())
Eq(writings.keys.profile,root:GetCurrentProfile())
local function History(id)
    assert(char.Stories.journal.completed[id] and char.Stories.journal.seen[id])
    Eq(char.Stories.journal.titles[id],"Quest "..player)
    Eq(char.Stories.journal.dialogue[id].accept,"Hello, "..player.."\nSecond line")
    Eq(char.Stories.journal.custom.keep,player)
    assert(char.Places.visited.durotar["1411"])
    assert(char.Places.locationHolds.visited["z:1411"])
    assert(H:PlaceHas(char.Places,"heard","s:1411:razor hill"))
    assert(char.Places.locationHolds.heard["s:1411:The Razor-Hill"] and char.Places.greeted)
    assert(SpokenWritings:HasReadBook(id) and SpokenWritings:IsBookFound(id))
    Eq(char.Writings.locations[id].durotar.encounter,true)
    Eq(char.Writings.acquisitions[id].durotar,2)
end
local function LegacyPrefs()
    Eq(stories.profile.Compendium.foundOnly,false)
    Eq(stories.profile.Compendium.unlock,true)
    Eq(places.profile.auto,false)
    Eq(places.profile.mode,"unheard")
    Eq(places.profile.holdCombat,true)
    Eq(places.profile.stopCombat,true)
    Eq(places.profile.loreFontSize,18)
    Eq(writings.profile.autoplay,false)
    Eq(writings.profile.readOnce,true)
    Eq(writings.profile.fontSize,16)
end

if scenario == "alice" then
    Eq(table.getn(calls),4)
    Eq(root:GetCurrentProfile(),key)
    Eq(root.profile.Frame.FrameScale,1.1)
    Eq(root.profile.Transcript.Enabled,false)
    Eq(root.profile.Parts.zones,false)
    Eq(root.global.Layout.Narrator.left,42)
    assert(not root.profiles.Inactive)
    Eq(stories.profile.Audio.Autoplay,false)
    assert(stories.profile.Audio.DisabledVoicePacks.PackA)
    assert(char.Stories.hasSeenGossipForNPC.npcA)
    Eq(char.Stories.RecentQuestTitleToID.QuestA,101)
    History(101); LegacyPrefs()
    local originalHistory = Encode(char)
    options:SetProfile("Copied")
    options:CopyProfile(key)
    LegacyPrefs()
    Eq(root.profile.Frame.FrameScale,1.1)
    options:ResetCoreSettings()
    Eq(root.profile.Frame.FrameScale,0.7)
    assert(root.global.Layout==nil)
    LegacyPrefs()
    root.global.Layout={Narrator={left=55,top=90,width=300}}
    options:ResetCurrentProfile()
    Eq(stories.profile.Audio.Autoplay,true)
    Eq(places.profile.auto,true)
    Eq(writings.profile.autoplay,true)
    Eq(root.global.Layout.Narrator.left,55)
    options:SetProfile(key)
    LegacyPrefs()
    options:DeleteProfile("Copied")
    assert(not root.profiles.Copied)
    Eq(Encode(char),originalHistory,"profile operations changed character history")
    -- Persist a choice and new history that old files do not contain.
    options:SetProfile("Alice Current")
    options:CopyProfile(key)
    root.profile.Frame.FrameScale=1.25
    SpokenWritings:MarkBookFound(909)
    SpokenWritings:MarkBookRead(909)
    char.Stories.journal.completed[909]=true
    SpokenPlacesRuntime.MarkHeard("z:909")
    assert(H:BookMark(char.Writings,909,"hyjal","world"))
    assert(H:Acquire(char.Writings,909,"hyjal",3))
    options:SetProfile("Empty")
    -- AceDB should strip this default-only namespace on logout.
    Eq(writings.profile.autoplay,true)
    options:SetProfile("Alice Current")
    Logout()
    local saved=Read(accountFile).SoftSpokenDB
    assert(saved.migration.pending.core["Bob - Test Realm"])
    assert(not saved.migration.pending.core[key])
    assert(not saved.namespaces.Writings.profiles.Empty)
elseif scenario == "bob" then
    Eq(table.getn(calls),3)
    Eq(root.profile.Frame.FrameScale,1.1)
    Eq(root.profile.Transcript.Enabled,true) -- old captions import was account-once
    Eq(root.char.IsPaused,true)
    Eq(root.global.Layout.Narrator.left,55)
    Eq(stories.profile.Audio.Autoplay,true)
    Eq(stories.profile.Audio.GreetingFirst,true)
    assert(char.Stories.hasSeenGossipForNPC.npcB and not char.Stories.hasSeenGossipForNPC.npcA)
    assert(not char.Stories.journal.completed[101] and not char.Writings.read[909])
    History(202); LegacyPrefs()
    root.profile.Frame.FrameScale=0.85
    Logout()
elseif scenario == "reload" then
    Eq(table.getn(calls),0)
    Eq(root:GetCurrentProfile(),"Alice Current")
    Eq(root.profile.Frame.FrameScale,1.25)
    History(101); LegacyPrefs()
    assert(char.Writings.read[909] and char.Stories.journal.completed[909] and H:PlaceHas(char.Places,"heard","z:909"))
    Eq(char.Writings.locations[909].hyjal.world,true)
    Eq(char.Writings.acquisitions[909].hyjal,3,"no duplicate counters after serialized reload")
    Eq(root.profiles["Bob - Test Realm"].Frame.FrameScale,0.85)
    Logout()
elseif scenario == "historyonly" then
    Eq(table.getn(calls),3)
    History(303); LegacyPrefs()
    Eq(root.profile.Frame.FrameScale,0.7)
    Logout()
elseif scenario == "new" or scenario == "newreload" then
    Eq(table.getn(calls),scenario=="new" and 3 or 0)
    Eq(root.profile.Frame.FrameScale,0.7)
    Eq(stories.profile.Audio.Autoplay,true)
    Eq(places.profile.auto,true)
    Eq(writings.profile.autoplay,true)
    Eq(writings.profile.readOnce,false)
    Eq(writings.profile.fontSize,12)
    assert(not next(char.Stories.journal.completed) and not next(char.Writings.read))
    Eq(root.sv.migration.characters[key],"new")
    Logout()
elseif scenario == "lost" then
    Eq(table.getn(calls),0)
    Eq(root:GetCurrentProfile(),"Alice Current")
    Eq(root.profile.Frame.FrameScale,1.25)
    LegacyPrefs()
    assert(not next(char.Stories.journal.completed) and not next(char.Writings.read))
    Logout()
else error("unknown scenario: "..scenario) end
print("PASS: "..scenario.." ("..player..")")
