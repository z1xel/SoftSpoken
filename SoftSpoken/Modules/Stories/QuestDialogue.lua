-- Stories' authoritative quest dialogue: retained Spoken text, curated Turtle
-- stage overrides, and per-character live-captured NPC dialogue.
-- Data lookup and capture live here, independently of the Compendium UI or
-- narrator. Preserve the journal's existing per-quest dialogue format.
-- Lua 5.0 / WoW 1.12 compatible.
local Entities=assert(SSCQuestEntities)
local Stages=Entities.Stages
local Dialogue = {}
VoiceOver.QuestDialogue = Dialogue

local function Number(id)
    id=tonumber(id)
    if id and id>0 and id==math.floor(id) then return id end
end
local function API(f,...)
    if type(f)~="function" then return nil end
    local ok,one,two=pcall(f,...)
    if ok then return one,two end
end
local function Data()
    return VoiceOver and VoiceOver.DataModules
end
local function Database(id)
    return _G.SpokenQuestsText and _G.SpokenQuestsText[id] or nil
end
local function Fill(text)
    if type(text)~="string" then return nil end
    local name=UnitName and UnitName("player") or ""
    local class=UnitClass and UnitClass("player") or ""
    local race=UnitRace and UnitRace("player") or ""
    local female=UnitSex and UnitSex("player")==3
    -- Spoken's original placeholder expansion, safe for the 1.12 Lua client.
    text=string.gsub(text,"%$[Gg]([^:;]*):([^;]*);",function(male,her)
        return (female and her or male):gsub("^%s+",""):gsub("%s+$","")
    end)
    text=string.gsub(text,"%$[Bb]","\n")
    text=string.gsub(text,"%$[Nn]",function() return name end)
    text=string.gsub(text,"%$[Cc]",function() return class end)
    text=string.gsub(text,"%$[Rr]",function() return race end)
    return text
end
local function Stored()
    local character = SpokenEnv.Persistence.character
    return character and character.Stories.journal
end
local function SavedText(id,stage,locale)
    local bucket=Entities:LocaleBucket(Stored(),"dialogueByLocale",locale)
    local entry=bucket and bucket[id]
    return entry and entry[stage]
end
local function Usable(text)
    return type(text)=="string" and string.find(text,"%S")
end
-- The actual locale and provenance accompany text for consumers that need
-- them. Existing callers still receive the text as their first result.
-- Requested locale first; explicit English fallback, independent of audio.
function Dialogue:Text(id,stage,locale)
    if not Stages:Get(stage) then return nil end
    locale=Entities:NormalizeLocale(locale or Entities:ClientLocale())
    local captured=SavedText(id,stage,locale)
    if Usable(captured) then return Fill(captured),locale,"captured" end
    if locale~="enUS" then
        captured=SavedText(id,stage,"enUS")
        if Usable(captured) then return Fill(captured),"enUS","captured" end
    end
    local turtle=_G.SSCTurtleQuestText and _G.SSCTurtleQuestText[id]
    local override=turtle and turtle[stage]
    if Usable(override) then return Fill(override),"enUS","turtle" end
    local english=Database(id)
    local original=english and english[stage]
    if Usable(original) then return Fill(original),"enUS","original" end
end
-- Legacy captures are retained, but their locale cannot be recovered safely.
function Dialogue:LegacyText(id,stage)
    local journal=Stored()
    local entry=journal and journal.dialogue and journal.dialogue[id]
    return entry and entry[stage]
end
-- Record the text actually shown during a live quest interaction.
-- Capture is observational only: no audio enqueueing or quest-status changes.
function Dialogue:CaptureEvent(eventName)
    if Spoken and Spoken.ShouldTrackDiscovery and not Spoken:ShouldTrackDiscovery("quests") then return end
    eventName=type(eventName)=="string" and eventName or _G.event
    local spec=Stages:ForDialogEvent(eventName)
    if not spec then return end
    local stage=spec.key
    local v=VoiceOver
    local id=Number((v and v.GetQuestID and API(v.GetQuestID)) or
        (_G.GetQuestID and API(_G.GetQuestID)))
    local title=_G.GetTitleText and API(_G.GetTitleText)
    local getText=_G[spec.textGetter]
    local text=getText and API(getText)
    if not id then
        local d=Data()
        if d and d.GetQuestID then
            local npc=v and v.Utils and v.Utils.GetNPCName and API(v.Utils.GetNPCName,v.Utils)
            id=Number(API(d.GetQuestID,d,stage,title or "",npc or "",text or ""))
        end
    end
    if not id or type(text)~="string" or text=="" then return end
    local questTextDB=Entities:LocaleBucket(Stored(),"dialogueByLocale",nil,true)
    if not questTextDB then return end
    questTextDB[id]=questTextDB[id] or {}
    questTextDB[id][stage]=text
    -- The UI may opt in to refresh a visible quest page, but the text
    -- store itself does not depend on Compendium frames or quest state.
    if self.onCaptured then self.onCaptured(id,stage,Entities:ClientLocale()) end
end

local capture=CreateFrame("Frame")
for _,stage in ipairs(Stages:Keys()) do
    pcall(capture.RegisterEvent,capture,Stages:Get(stage).dialogEvent)
end
capture:SetScript("OnEvent",function(frame,eventName)
    Dialogue:CaptureEvent(eventName)
end)
