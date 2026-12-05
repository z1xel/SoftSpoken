-- Test the real native startup coordinator with minimal Vanilla globals.
local calls, messages, frame = {}, {}, nil
local failure, conflict, startup, reenter, modes, late, opened, reloads
local function record(name) calls[table.getn(calls)+1] = name end
local function expectState(expected, why)
    local state, reason = startup:GetState()
    assert(state == expected and reason == why,
        "unexpected startup state: " .. tostring(state) .. "/" .. tostring(reason))
end
local function setup(fail, blocked, recursive, missingAPI)
    calls, messages, modes, late = {}, {}, {}, {}
    opened, reloads = 0, 0
    SlashCmdList = {}
    Options = {Open = function() opened = opened + 1 end}
    ReloadUI = function() reloads = reloads + 1 end
    failure, conflict, reenter = fail, blocked, recursive
    local function controller(name)
        return { Initialize = function(_, arg)
            record(name)
            if name == "Core" then modes[#modes+1] = arg
            else late[name] = arg end
            if failure == name then error("test startup failure") end
        end }
    end
    CoreController = controller("Core")
    function CoreController:FinalizeStartup()
        record("Finalize")
        if failure == "Finalize" then return false end
    end
    VoiceOver = { StoriesAddon = controller("Stories") }
    SpokenPlacesRuntime = controller("Places")
    SpokenWritings = controller("Writings")
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, message)
        messages[table.getn(messages)+1] = message
    end }
    CreateFrame = function()
        frame = { registered = {}, scripts = {} }
        function frame:RegisterEvent(name) self.registered[name] = true end
        function frame:UnregisterEvent(name) self.registered[name] = nil end
        function frame:SetScript(name, fn) self.scripts[name] = fn end
        return frame
    end
    Persistence = { RecoverLegacy = function()
        record("Migration")
        expectState("initializing")
        if reenter then
            local ok, why = startup:Start("normal")
            assert(not ok and why == "initializing", "reentrant startup accepted")
            ok, why = startup:Start("dev")
            assert(not ok and why == "initializing", "reentrant DEV startup accepted")
        end
        if failure == "Migration" then error("import failed") end
    end }
    local noop = function() end
    SoundUtils = {BackendError=function() return nil end}
    UnitGUID = noop
    C_QuestLog = {GetQuestDialogInfo=not missingAPI and noop or nil,
        GetQuestIDForLogIndex=noop,GetTitleForQuestID=noop,RequestLoadQuestByID=noop,IsOnQuest=noop}
    GetQuestsCompleted = noop
    C_CreatureInfo = {GetCreatureID=noop,GetCreatureInfoByID=noop,RequestLoadCreatureByID=noop}
    SetPortraitTextureFromCreatureDisplayID = noop
    C_Item = {GetItemIconByID=noop}
    C_GossipInfo = {GetOptions=noop,SelectOption=noop,SelectOptionByIndex=noop}
    C_Timer = {After=noop}
    RunNextFrame = noop
    C_DurationUtil = {CreateDuration=noop}
    Enum = {StatusBarInterpolation={},StatusBarTimerDirection={}}
    SpokenEnv = setmetatable({ UpgradeGuard = { CanStart = function() return not conflict end } }, { __index = _G })
    assert(loadfile("SoftSpoken/Startup.lua"))()
    startup = SpokenEnv.StartupController
    expectState("pending")
    assert(SLASH_SPOKEN1 == "/softspoken" and type(SlashCmdList.SPOKEN) == "function")
    local ok, why = startup:Start("normal")
    assert(not ok and why == "awaiting-login")
    ok, why = startup:Start("dev")
    assert(not ok and why == "awaiting-login")
    assert(table.getn(calls) == 0, "startup before login")
    assert(frame.registered.PLAYER_LOGIN, "login event missing")
    event = "ADDON_LOADED"
    frame.scripts.OnEvent()
    assert(table.getn(calls) == 0, "startup on unrelated event")
    event = "PLAYER_LOGIN"
    frame.scripts.OnEvent()
    assert(not frame.registered.PLAYER_LOGIN, "startup listener not removed")
    frame.scripts.OnEvent()
    assert(frame.registered.PLAYER_ENTERING_WORLD)
    event = "PLAYER_ENTERING_WORLD"
    frame.scripts.OnEvent()
    assert(not frame.registered.PLAYER_ENTERING_WORLD)
end

local full = "Migration,Core,Stories,Places,Writings,Finalize"
setup(nil,nil,false,true)
expectState("blocked","classicapi")
assert(#calls == 0 and string.find(messages[1],"C_QuestLog.GetQuestDialogInfo",1,true))
assert(not startup:Start("dev"),"DEV must not bypass missing native dependency")
assert(#calls == 0)
C_QuestLog.GetQuestDialogInfo=function() end
assert(startup:Start("normal"))
expectState("running")
assert(table.concat(calls,",")==full,"dependency recovery initializes once")
setup(nil,nil,true)
assert(table.concat(calls, ",") == full)
assert(table.getn(messages) == 0 and Persistence.startupComplete == true)
expectState("running")
assert(modes[1] == "normal" and late.Stories == false and late.Places == false)
SlashCmdList.SPOKEN("dev")
SlashCmdList.SPOKEN("undev")
assert(reloads == 0 and opened == 0)
SlashCmdList.SPOKEN("")
assert(opened == 1)
assert(not startup:Start("normal") and not startup:Start("dev"))
assert(table.concat(calls, ",") == full)

setup("Stories")
assert(table.concat(calls, ",") == full)
assert(table.getn(messages) == 1 and string.find(messages[1], "Stories", 1, true))
assert(Persistence.startupComplete == false)
expectState("failed", "controllers")
assert(not startup:Start("normal") and not startup:Start("dev"))
assert(table.concat(calls, ",") == full)

setup("Finalize")
expectState("failed", "controllers")
assert(Persistence.startupComplete == false)
assert(not startup:Start("normal"))

setup("Core")
assert(table.concat(calls, ",") == "Migration,Core")
assert(not Persistence.startupComplete)
assert(table.getn(messages) == 1)
expectState("failed", "core")
assert(not startup:Start("normal") and not startup:Start("dev"))
assert(table.concat(calls, ",") == "Migration,Core")

setup("Migration")
assert(table.concat(calls, ",") == "Migration" and table.getn(messages) == 2)
expectState("blocked", "migration")
assert(string.find(messages[2], "/softspoken dev", 1, true))
SlashCmdList.SPOKEN("")
assert(opened == 0)
SlashCmdList.SPOKEN("status")
assert(string.find(messages[table.getn(messages)], "blocked", 1, true))
SlashCmdList.SPOKEN("undev")
assert(reloads == 0)
SlashCmdList.SPOKEN("  DEV  ")
expectState("dev")
assert(Persistence.startupComplete and modes[1] == "dev")
assert(late.Stories == true and late.Places == true, "late world entry not propagated")
assert(table.concat(calls, ",") == full, "DEV must not repeat migration")
assert(not startup:Start("normal") and not startup:Start("dev"))
SlashCmdList.SPOKEN("dev")
assert(table.concat(calls, ",") == full)
SlashCmdList.SPOKEN("")
assert(opened == 1)
SlashCmdList.SPOKEN("undev")
assert(reloads == 1 and startup:GetState() == "dev", "exit must reload, not switch live DB")
assert(table.concat(calls, ",") == full)

setup("Migration")
failure = "Core"
assert(not startup:Start("dev"))
expectState("failed", "core")
assert(not startup:Start("normal") and not startup:Start("dev"))
assert(table.concat(calls, ",") == "Migration,Core")

setup("Migration")
failure = nil
assert(startup:Start("normal"), "explicit retry after pre-controller block failed")
expectState("running")
assert(table.concat(calls, ",") == "Migration," .. full)

setup(nil, true)
assert(table.getn(calls) == 0, "conflicting old installation initialized")
expectState("blocked", "upgrade-guard")
assert(not startup:Start("dev"))
assert(not startup:Start("normal"), "old installation conflict bypassed")
assert(table.getn(calls) == 0)
conflict = false
assert(startup:Start("normal"))
expectState("running")
assert(table.concat(calls, ",") == full)

setup("Migration")
Persistence.root = {}
assert(not startup:Start("normal"))
expectState("failed", "storage-already-initialized")
assert(table.concat(calls, ",") == "Migration")
print("PASS: native startup order, explicit pre-controller retry, reentry guards, failure isolation and DEV startup and late world entry")
