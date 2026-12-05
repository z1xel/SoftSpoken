setfenv(1, SpokenEnv)

-- The portrait: what the frame shows beside the queue for the clip that is speaking.
--
-- A renderer per `kind`, so the player never learns what a GUID or a zone is. A clip's
-- presentation names a kind and the arguments that kind needs; three ship here, and a
-- feature addon may register its own through Spoken:RegisterPortraitRenderer.
--
--   { kind = "texture", texture = [[...]], texCoord = { l, r, t, b } }
--   { kind = "texture", texture = [[...]], fit = "cover", aspectRatio = 2 }
--     cover center-crops to the player's square portrait without distorting art.
--     Explicit texCoord overrides fit; existing icon/material portraits are unchanged.
--   { kind = "model",   creatureID = 196, animation = 60, fallback = { kind = "texture", ... } }
--   { kind = "none" }
--
-- A renderer's Update returns false when it has nothing to draw -- a model with no
-- creature, a creature the client has not cached -- and the portrait then draws the
-- spec's `fallback` instead, once. Unlike upstream VoiceOverRedux's
-- ShouldShowBookFor, placeholder artwork for items, objects, missing GUIDs
-- or unloaded models is selected by Stories rather than hard-coded in Core.
Portrait = {}

local WAIT_FOR_ANIMATION_FINISH_BEFORE_IDLE = true

--------------------------------------------------------------------------------
-- Animation durations, by model FileDataID. Lifted whole from the quests addon's
-- Utils.lua: 200 lines about models, none about quests.
--------------------------------------------------------------------------------
local animationDurations = {
    ["Original"] = {
        [130737]  = { [60] = 1533 }, -- interface/buttons/talktomequestion_white
        [116921]  = { [60] = 4000 }, [1100258] = { [60] = 4000 }, -- bloodelf female
        [117170]  = { [60] = 2000 }, [1100087] = { [60] = 2000 }, -- bloodelf male
        [117400]  = { [60] = 2934 }, [117412]  = { [60] = 2934 }, -- broken
        [117437]  = { [60] = 3000 }, [1022598] = { [60] = 3000 }, -- draenei female
        [117721]  = { [60] = 3334 }, [1005887] = { [60] = 3334 }, -- draenei male
        [118135]  = { [60] = 2000 }, [950080]  = { [60] = 2000 }, -- dwarf female
        [118355]  = { [60] = 2000 }, [878772]  = { [60] = 2000 }, -- dwarf male
        [118652]  = { [60] = 2000 }, [118653]  = { [60] = 2000 }, [118654] = { [60] = 2000 }, [118667] = { [60] = 2000 }, -- felorc
        [118798]  = { [60] = 2500 }, -- foresttroll
        [119063]  = { [60] = 4000 }, [940356]  = { [60] = 4000 }, -- gnome female
        [119159]  = { [60] = 4000 }, [900914]  = { [60] = 4000 }, -- gnome male
        [119369]  = { [60] = 1800 }, [119376]  = { [60] = 1800 }, -- goblin
        [119563]  = { [60] = 2667 }, [1000764] = { [60] = 2667 }, -- human female
        [119940]  = { [60] = 2000 }, [1011653] = { [60] = 2000 }, -- human male
        [232863]  = { [60] = 2500 }, -- icetroll
        [120263]  = { [60] = 3000 }, [120294]  = { [60] = 3000 }, -- naga
        [120590]  = { [60] = 2100 }, [921844]  = { [60] = 2100 }, -- nightelf female
        [120791]  = { [60] = 2000 }, [974343]  = { [60] = 2000 }, -- nightelf male
        [233367]  = { [60] = 3600 }, -- northrendskeleton
        [121087]  = { [60] = 2000 }, [949470]  = { [60] = 2000 }, -- orc female
        [121287]  = { [60] = 2000 }, [917116]  = { [60] = 2000 }, -- orc male
        [121608]  = { [60] = 2000 }, [997378]  = { [60] = 2467 }, -- scourge female
        [121768]  = { [60] = 2667 }, [959310]  = { [60] = 2667 }, -- scourge male
        [121942]  = { [60] = 2667 }, -- skeleton
        [233878]  = { [60] = 2934 }, -- taunka
        [121961]  = { [60] = 2934 }, [986648]  = { [60] = 2934 }, -- tauren female
        [122055]  = { [60] = 2934 }, [968705]  = { [60] = 2934 }, -- tauren male
        [122414]  = { [60] = 2500 }, [1018060] = { [60] = 2500 }, -- troll female
        [122560]  = { [60] = 2500 }, [1022938] = { [60] = 2500 }, -- troll male
        [122738]  = { [60] = 3000 }, -- tuskarr
        [122815]  = { [60] = 3600 }, -- vrykul
    },
}
-- Original 1.12 Goblin models lack the talk animation; use idle.
animationDurations["Original"][119369][60] = 0
animationDurations["Original"][119376][60] = 0

--- Frame a loaded model on its head. Every client this addon has run on embeds a
--- portrait camera at index 0 in the creature's M2, and selecting it is what makes the
--- portrait a portrait rather than a figure standing in a box; Compat.lua overrides this
--- for Camelot, whose engine accepts the call and ignores it.
function Portrait:FrameHead(model)
    model:SetCustomCamera(0)
end

---@return number|nil seconds  0 if the model is known to lack the animation
--- Whether a model frame has something to draw.
---
--- Use whichever model-ID accessor the 1.12 compatibility layer provides.
--- Guard the optional methods: an unsupported call would abort the portrait
--- update before the queue rows are refreshed.
function Portrait:ModelLoaded(model)
    if model.GetModelFileID then
        return model:GetModelFileID() ~= nil
    end
    if model.GetModel then
        return type(model:GetModel()) == "string"
    end
    -- Neither: assume it loaded rather than falling back on every clip forever.
    return true
end

function Portrait:GetModelAnimationDuration(model, animation)
    if not model or model == 123 then return end
    local animations = animationDurations["Original"][model]
    local duration = animations and animations[animation]
    return duration and duration / 1000
end

--------------------------------------------------------------------------------
-- Default model-frame implementation. The 1.12 compatibility layer can
-- supply a pooled renderer when native DressUpModel support is insufficient.
--------------------------------------------------------------------------------

function Portrait:AcquireModelFrame(portrait, clip)
    if not portrait.model then
        portrait.model = CreateFrame("DressUpModel", nil, portrait)
        portrait.model:SetAllPoints()
    end
    return portrait.model
end

function Portrait:ReleaseModelFrame(portrait, frame)
end

local function InitModelFrame(model)
    if model._initialized then return end
    model._initialized = true
    model:HookScript("OnHide", function(self)
        self:ClearModel()
        self.oldCreatureID = nil
        self.animation = nil
        self.animDuration = nil
        self.animDelay = nil
        self.animtimer = nil
    end)
    model:HookScript("OnUpdate", function(self, elapsed)
        Portrait:FrameHead(self)
        if self.animation and not self.animDuration then
            self.animDuration = Portrait:GetModelAnimationDuration(self:GetModelFileID(), self.animation)
            if self.animDuration and self.animDuration == 0 then
                self.animation = 0
                self:SetAnimation(self.animation)
            end
        end
        if self.animDelay and not SoundQueue:IsPaused() then
            self.animDelay = self.animDelay - elapsed
            if self.animDelay < 0 then self.animDelay = nil else return end
        end
        local isPaused = not SoundQueue:IsPlaying()
        if not WAIT_FOR_ANIMATION_FINISH_BEFORE_IDLE and self.animation and self.animation ~= 0 and not self.animDelay and isPaused then
            self.animation = 0
            self.animtimer = nil
            self:SetAnimation(self.animation)
        end
        if self.animation and GetTime() - (self.animtimer or 0) >= (self.animDuration or 2) then
            if isPaused or self.animation == 0 then
                if WAIT_FOR_ANIMATION_FINISH_BEFORE_IDLE and self.animation ~= 0 and not self.animDelay then
                    self.animation = 0
                    self.animtimer = nil
                    self:SetAnimation(self.animation)
                end
            else
                self.animtimer = GetTime()
                self:SetAnimation(self.animation)
            end
        end
        self.wasPaused = isPaused
    end)
end

--------------------------------------------------------------------------------
-- The three built-in renderers
--------------------------------------------------------------------------------

Renderers["none"] = {
    Acquire = function(portrait) return nil end,
    Update = function(frame, clip, spec) return true end,
    Release = function(frame) end,
}

-- Source-image width / height. The player portrait is square on 1.12.
-- Preserve whole height for landscapes, whole width for portraits.
function Portrait:CoverTexCoord(aspectRatio)
    local ratio = tonumber(aspectRatio)
    if not ratio or ratio <= 0 then return nil end
    if ratio >= 1 then
        local crop = 1 / ratio
        local left = (1 - crop) / 2
        return { left, 1 - left, 0, 1 }
    end
    local top = (1 - ratio) / 2
    return { 0, 1, top, 1 - top }
end

Renderers["texture"] = {
    Acquire = function(portrait)
        if not portrait.texture then
            portrait.texture = portrait:CreateTexture(nil, "ARTWORK")
            portrait.texture:SetAllPoints()
        end
        portrait.texture:Show()
        return portrait.texture
    end,
    Update = function(texture, clip, spec)
        if not spec.texture then return false end
        -- A failed custom texture must not suppress the caller's fallback
        -- (e.g. Writings' native Vanilla book icon). Client versions differ:
        -- some report failure from SetTexture, others clear GetTexture.
        local assigned = texture:SetTexture(spec.texture)
        if assigned == false or (texture.GetTexture and not texture:GetTexture()) then
            return false
        end
        local c = spec.texCoord
        if not c and spec.fit == "cover" then
            c = Portrait:CoverTexCoord(spec.aspectRatio)
        end
        c = c or { 8 / 256, 248 / 256, 8 / 256, 248 / 256 }
        texture:SetTexCoord(c[1], c[2], c[3], c[4])
        return true
    end,
    Release = function(texture) texture:Hide() end,
}

Renderers["model"] = {
    Acquire = function(portrait, clip)
        local model = Portrait:AcquireModelFrame(portrait, clip)
        InitModelFrame(model)
        model:Show()
        return model
    end,
    Update = function(model, clip, spec)
        local creatureID = spec.creatureID
        if not creatureID then return false end
        if creatureID ~= model.oldCreatureID then
            model:SetCreature(creatureID)
            Portrait:FrameHead(model)
            model:SetModelScale(2)
            model.animation = spec.animation or 60
            model.animDuration = nil
            model.animDelay = clip.delay
            model.animtimer = nil
            model.oldCreatureID = creatureID
        elseif model.wasPaused and SoundQueue:IsPlaying() then
            model.animation = spec.animation or 60
            model.animDuration = nil
            model.animDelay = clip.delay
        end
        -- A model the client could not load draws nothing; say so, and the fallback shows.
        return Portrait:ModelLoaded(model)
    end,
    Release = function(model)
        model:Hide()
    end,
}

-- Creature data requests and native completion events are shared across
-- narrator, Compendium and quest-log preloading. The service defers callbacks
-- until OnUpdate, so refreshing the player cannot reenter a native API call.
local function OnCreatureAppearance(id, displayID, success)
    if not success or not displayID or rawget(_G, "SoftSpokenClassicPortraits") == false then return end
    local ok, clip = pcall(function()
        return Spoken and Spoken.GetCurrent and Spoken:GetCurrent()
    end)
    if not ok then return end
    local spec = clip and clip.present and clip.present.portrait
    if spec and spec.kind == "creature" and tonumber(spec.creatureID) == id and
       Spoken and type(Spoken.RefreshPlayer) == "function" then
        pcall(Spoken.RefreshPlayer, Spoken)
    end
end
CreatureAppearance:Subscribe(OnCreatureAppearance)

function Portrait:RequestCreatureData(creatureID)
    if rawget(_G, "SoftSpokenClassicPortraits") == false then return false end
    return CreatureAppearance:Request(creatureID)
end

-- Current ClassicAPI owns the creature appearance, camera and lighting.
-- Reuse a single PlayerModel; the texture fallback covers unavailable data.
function Portrait:AcquireCreatureModel(portrait)
    if not portrait.creatureModel then
        local model = CreateFrame("PlayerModel", nil, portrait)
        model:Hide()
        model:SetAllPoints(portrait)
        portrait.creatureModel = model
    end
    return portrait.creatureModel
end

Renderers["creature"] = {
    Acquire = function(portrait)
        -- Keep candidates hidden until a valid display has been assigned.
        return Portrait:AcquireCreatureModel(portrait)
    end,
    Update = function(model, clip, spec)
        if not model or rawget(_G, "SoftSpokenClassicPortraits") == false then return false end
        local displayID = tonumber(spec.displayID)
        local creatureID = tonumber(spec.creatureID)
        if creatureID and creatureID <= 0 then creatureID = nil end
        if displayID and displayID <= 0 then displayID = nil end

        if not displayID and creatureID then
            displayID = CreatureAppearance:GetDisplayID(creatureID)
        end
        if not displayID then
            -- Never show the last speaker while a new NPC is being fetched.
            model:Hide()
            model._spokenDisplayID = nil
            Portrait:RequestCreatureData(creatureID)
            return false
        end
        if model._spokenDisplayID ~= displayID then
            -- Assign before showing. The native model handles skins and
            -- camera setup asynchronously; no manual lighting is required.
            model:Hide()
            model._spokenDisplayID = nil
            model:SetDisplayInfo(displayID)
            model:SetPortraitZoom(1)
            model._spokenDisplayID = displayID
        end
        model:Show()
        -- PlayerModel finishes building skins/camera asynchronously.
        -- An immediate GetModel() == nil is not proof of failure; hiding the
        -- frame at this point prevents the native asynchronous load completing.
        return true
    end,
    Release = function(model)
        if not model then return end
        model:Hide()
        -- PlayerModel retains its display record even across Hide/Show.
        -- Forget the ID so a later speaker always assigns a fresh one.
        model._spokenDisplayID = nil
    end,
}

--------------------------------------------------------------------------------
-- Dispatch
--------------------------------------------------------------------------------

-- Every renderer call is protected: a missing native Model API, bad DBC
-- display, or other visual error cannot interrupt the shared player's update.
local function Resolve(portrait, clip, spec, depth)
    local kind = spec and spec.kind or "none"
    local renderer = Renderers[kind] or Renderers["none"]
    if not Renderers[kind] then kind = "none" end

    if portrait.active ~= kind and portrait.activeFrame then
        local previous = Renderers[portrait.active]
        if previous then pcall(previous.Release, portrait.activeFrame) end
        portrait.activeFrame = nil
    end
    local ok, frame = pcall(renderer.Acquire, portrait, clip)
    portrait.active = kind
    portrait.activeFrame = ok and frame or nil

    if ok then
        local updated, visible = pcall(renderer.Update, frame, clip, spec or {})
        if updated and visible then return end
    end
    if spec and spec.fallback and depth < 2 then
        return Resolve(portrait, clip, spec.fallback, depth + 1)
    end
    if kind ~= "none" then
        Resolve(portrait, clip, { kind = "none" }, 3)
    end
end

--- Show the portrait for `clip`, or nothing.
function Portrait:Configure(portrait, clip)
    -- The primary player must remain functional if a portrait is broken.
    local ok, shown = pcall(portrait.IsShown, portrait)
    if not ok or not shown then return end
    local spec = clip and clip.present and clip.present.portrait or { kind = "none" }
    local rendered = pcall(Resolve, portrait, clip, spec, 0)
    if not rendered then
        -- Last-resort visual recovery; never allow it to throw upstream.
        pcall(Resolve, portrait, clip, { kind = "none" }, 3)
    end
end
