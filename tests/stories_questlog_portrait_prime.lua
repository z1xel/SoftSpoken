-- Run from repository root: lua5.1 tests/stories_questlog_portrait_prime.lua
-- Test the REAL quest-log play-button priming path with absent/rejected API.
local function equal(a,b,label)
    assert(a==b,(label or "value")..": expected "..tostring(b)..", got "..tostring(a))
end
local requests,legacyPrimes={},{}
local preparations,played=0,nil
local typeByQuest={
    [101]=8, [102]=11, [104]=8, [105]=8,
}
local idByQuest={
    [101]=2001, [102]=3001, [104]=nil, [105]=2005,
}
local nativeResult=false
C_CreatureInfo={
    GetCreatureInfoByID=function() return nil end,
    RequestLoadCreatureByID=function() return true end,
}
Spoken={
    PrimePortrait=function(self,id) table.insert(legacyPrimes,id) end,
    RequestCreatureAppearance=function(self,id)
        table.insert(requests,id)
        return nativeResult
    end,
}
VoiceOver=setmetatable({
    AddonFolder="SoftSpoken",
    format=string.format,
    Enums={SoundEvent={QuestAccept=1},GUID={Creature=8,GameObject=11,IsCreature=function(self,k) return k==8 end}},
    SpeakerResolver={ResolveQuest=function(_,request)
        preparations=preparations+1
        request.speakerKind=typeByQuest[request.questID]
        request.speakerID=idByQuest[request.questID]
        request.speakerResolved=true
        request.fileName="take-"..tostring(request.speakerID)
        request.filePath=request.fileName..".mp3"
        return request,true
    end},
    StoriesNarrator={
        Contains=function(_,clip) return clip==played end,
        PlayNow=function(_,clip,prepared)
            equal(prepared,true,"bound button uses prepared request")
            played=clip
            return true
        end,
        Remove=function(_,clip)
            if played==clip then played=nil end
            if clip.stopCallback then clip.stopCallback() end
        end,
    },
    DataModules={GetQuestLogQuestGiverTypeAndID=function(self,quest)
        return typeByQuest[quest],idByQuest[quest]
    end},
},{__index=_G})
dofile("SoftSpoken/Modules/Stories/QuestOverlayUI.lua")
local overlay=VoiceOver.QuestOverlayUI
local button={scripts={}}
function button:SetScript(name,fn) self.scripts[name]=fn end
function button:SetNormalTexture() end
local function bind(quest)
    overlay:BindPlayButton(button,quest,"Quest "..quest,"Quest log")
end

bind(101)
equal(requests[1],2001,"first native lookup")
bind(101)
equal(requests[2],2001,"rejected request retried on row bind")
nativeResult=true
bind(101)
equal(requests[3],2001,"accepted retry")
bind(101)
equal(#requests,3,"accepted quest is primed once")
bind(102)
equal(#requests,3,"object speaker does not query")
bind(104)
equal(#requests,3,"unresolved quest giver not negatively cached")
idByQuest[104]=2004
bind(104)
equal(requests[4],2004,"late quest-giver metadata can prime")
bind(104)
equal(#requests,4,"late metadata primed once")
SoftSpokenClassicPortraits=false
bind(105)
equal(#requests,4,"disabled ClassicAPI does not fetch data")
SoftSpokenClassicPortraits=nil
typeByQuest[106]=8;idByQuest[106]=2006
nativeResult=false
bind(106)
equal(requests[5],2006,"failed native request attempted")
nativeResult=true
bind(106)
equal(requests[6],2006,"failed request remains retryable")
equal(#legacyPrimes,0,"no legacy portrait priming calls")
equal(button.scripts.OnClick~=nil,true,"quest-log playback handler still binds")
print("PASS: quest-log portrait priming retries rejected requests, handles metadata and fallback")

-- Prepared playback does not ask the speaker resolver again, but a changed
-- voice selection invalidates an idle bound request. A queued clip remains
-- the same object and can still be stopped.
bind(101)
local count=preparations
button.scripts.OnClick(button)
equal(preparations,count,"click reuses prepared request")
equal(played.speakerID,2001,"selected speaker")
equal(played.filePath,"take-2001.mp3","prepared recording")
local queued=played
idByQuest[101]=2222
overlay:InvalidateVoiceSelection()
equal(played,queued,"invalidation does not mutate a queued clip")
button.scripts.OnClick(button)
equal(played,nil,"existing clip still stops")
button.scripts.OnClick(button)
equal(preparations,count+1,"stale bound request resolves once on next play")
equal(played.speakerID,2222,"new speaker after invalidation")
equal(played.filePath,"take-2222.mp3","new recording after invalidation")
print("PASS: bound request reuse, voice invalidation and existing queue semantics")
