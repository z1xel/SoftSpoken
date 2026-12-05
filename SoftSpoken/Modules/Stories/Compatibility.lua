setfenv(1, VoiceOver)

-- Quest-specific Turtle WoW 1.12 adapters. Shared Lua/FrameXML primitives
-- are installed in Environment.lua before any other Quests implementation
-- files load, so top-level frames also receive the Core wrappers.

if not QUESTS_DISPLAYED then
    if QuestLogScrollFrame then
        QUESTS_DISPLAYED = getn(QuestLogScrollFrame.buttons)
    end
end

-- Turtle may expose UnitGUID through client extensions. Its legacy hexadecimal
-- GUID format is not the 4.x+ Player-... format; preserve the 1.12 resolver.
if not UnitGUID then
    Utils.GetGUIDType=nil
    Utils.GetIDFromGUID=nil
    Utils.MakeGUID=function() end
else
    Enums.GUID.Player     = tonumber("0000", 16)
    Enums.GUID.Item       = tonumber("4000", 16)
    Enums.GUID.Creature   = tonumber("F130", 16)
    Enums.GUID.Vehicle    = tonumber("F150", 16)
    Enums.GUID.GameObject = tonumber("F110", 16)

    function Utils:GetGUIDType(guid)
        return guid and tonumber(guid:sub(3, 3 + 4 - 1), 16)
    end

    function Utils:GetIDFromGUID(guid)
        local type = assert(self:GetGUIDType(guid), format([[Failed to determine the type of GUID "%s"]], guid))
        assert(Enums.GUID:GetName(type), format([[Unknown GUID type %d]], type))
        assert(Enums.GUID:CanHaveID(type), format([[GUID "%s" does not contain ID]], guid))
        return tonumber(guid:sub(7, 7 + 6 - 1), 16)
    end

    function Utils:MakeGUID(type, id)
        assert(Enums.GUID:CanHaveID(type), format("GUID of type %d (%s) cannot contain ID", type, Enums.GUID:GetName(type) or "Unknown"))
        return format("0x%04X%06X%06X", type, id, 0)
    end
end

-- Native WoW 1.12 GetQuestLogTitle returns exactly six values:
-- title, level, questTag, isHeader, isCollapsed, isComplete.
-- There is no suggestedGroup or isDaily return in this client. The normalized
-- frequency is therefore always 1, exactly as the previous 1.12 adapter
-- returned; do not infer daily status from questTag or later-client APIs.
local oldGetQuestLogTitle=GetQuestLogTitle -- Capture before EQL3 changes the quest-log UI.
function GetQuestLogTitle(questIndex)
    local title,level,questTag,isHeader,isCollapsed,isComplete=oldGetQuestLogTitle(questIndex)
    local questID
    if not isHeader then
        local id = C_QuestLog.GetQuestIDForLogIndex(questIndex)
        if type(id) == "number" and id > 0 and id == math.floor(id) then questID = id end
    end
    return title,level,nil,isHeader,isCollapsed,isComplete,1,questID
end

-- Quest-specific 1.12 behavior is deliberately local to this module.
LibStub("AceConfig-3.0"):Embed(StoriesAddon)

local function getargn(...)
    return arg.n
end
function GetNumGossipActiveQuests()
    return getargn(GetGossipActiveQuests())
end
function GetNumGossipAvailableQuests()
    return getargn(GetGossipAvailableQuests())
end

function Utils:GetNPCName()
    return UnitName("npc")
end
function Utils:GetNPCGUID()
    -- Vanilla's interaction token, not the player's current target.
    if type(UnitGUID) ~= "function" or not self.GetGUIDType then return nil end
    local ok, guid = pcall(UnitGUID, "npc")
    if not ok or type(guid) ~= "string" or string.len(guid) ~= 18
        or not string.find(guid, "^0[xX]%x+$") or string.find(guid, "^0[xX]0+$") then return nil end
    local kind = self:GetGUIDType(guid)
    if Enums.GUID:CanHaveID(kind) or kind == Enums.GUID.Player or kind == Enums.GUID.Item then
        return guid
    end
end
function Utils:IsNPCObjectOrItem()
    return not UnitExists("npc")
end
function Utils:IsNPCPlayer()
    return UnitIsPlayer("npc")
end

-- Extended Quest Log 3 changes quest-log frames, not shared FrameXML methods.
function StoriesAddon.OnAddonLoad.EQL3() -- Extended Quest Log 3
    QUESTS_DISPLAYED = EQL3_QUESTS_DISPLAYED

    QuestLogFrame = EQL3_QuestLogFrame
    QuestLogListScrollFrame = EQL3_QuestLogListScrollFrame

    function Utils:GetQuestLogTitleFrame(index)
        return _G["EQL3_QuestLogTitle" .. index]
    end

    function Utils:GetQuestLogTitleNormalText(index)
        return _G["EQL3_QuestLogTitle" .. index .. "NormalText"]
    end

    function Utils:GetQuestLogTitleCheck(index)
        return _G["EQL3_QuestLogTitle" .. index .. "Check"]
    end

    -- Hook the new function created by EQL3
    hooksecurefunc("QuestLog_Update", function()
        QuestOverlayUI:Update()
    end)
end
