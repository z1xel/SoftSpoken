setfenv(1, VoiceOver)
local Entities=assert(_G.SSCQuestEntities)
local Stages=Entities.Stages

local CURRENT_MODULE_VERSION = 2

-- Native v2 voicepack access. The original stems are compatibility tokens, not
-- a new dialogue registry. Knowledge and audio are independently owned.
local Native = {}
local nativeKind = {NPC = "creature", Object = "gameobject", Item = "item"}
local function BodySex(body)
    local _, _, suffix = string.find(body, "%-([^%-]+)$")
    if suffix == "male" then return 2 end
    if suffix == "female" then return 3 end
end
local function Index(root, key)
    local bucket = root[key]
    if not bucket then bucket = {}; root[key] = bucket end
    return bucket
end
local function NativeLocale(module, client)
    local k = module.NativeKnowledge
    return k.locales and k.locales[client] and client or k.lookupLocale
end
-- Index references to canonical matches, not duplicated strings or legacy tables.
local function NativeIndex(module)
    if module._nativeIndex then return module._nativeIndex end
    local k = module.NativeKnowledge
    local idx = {titles = {}, speakers = {}, names = {}, exceptions = {}}
    for id, q in pairs(k.quests) do
        for locale, titles in pairs(q.titles or {}) do
            for title, stages in pairs(titles) do
                local refs = Index(Index(idx.titles, locale), title)
                table.insert(refs, {id = id, stages = stages})
            end
        end
    end
    for stem, line in pairs(k.gossip) do
        for _, match in ipairs(line.matches) do
            local speakers = Index(Index(idx.speakers, match.locale), match.kind)
            for _, id in ipairs(match.speakers) do
                table.insert(Index(speakers, id), {stem = stem, text = match.text})
            end
        end
    end
    for kind, records in pairs(k.names) do
        for id, names in pairs(records) do
            for locale, name in pairs(names) do
                local clean = string.gsub(name, '"', "'")
                local byName = Index(Index(Index(idx.names, locale), kind), clean)
                table.insert(byName, id)
            end
        end
    end
    for _, e in ipairs(k.gossipNameExceptions) do
        table.insert(Index(Index(Index(idx.exceptions, e.locale), e.kind), e.name), e)
    end
    module._nativeIndex = idx
    return idx
end
local function At(root, a, b, c)
    return root[a] and root[a][b] and root[a][b][c]
end
function Native.Gossip(module, field, speaker, client)
    local _, _, prefix, by = string.find(field, "^GossipLookupBy(%a+)(ID)$")
    if not prefix then _, _, prefix, by = string.find(field, "^GossipLookupBy(%a+)(Name)$") end
    local kind = nativeKind[prefix]
    local locale = NativeLocale(module, client)
    if not kind or speaker == nil then return nil, locale end
    local idx, result = NativeIndex(module), {}
    local texts = module.NativeKnowledge.textPool[locale] or {}
    local function Add(id)
        for _, ref in ipairs(At(idx.speakers, locale, kind, id) or {}) do
            local text = texts[ref.text]
            if result[text] == nil then result[text] = ref.stem
            elseif result[text] ~= ref.stem then result[text] = false end
        end
    end
    if by == "ID" then Add(speaker)
    else
        for _, id in ipairs(At(idx.names, locale, kind, speaker) or {}) do Add(id) end
        for text, stem in pairs(result) do if not stem then result[text] = nil end end
        for _, e in ipairs(At(idx.exceptions, locale, kind, speaker) or {}) do
            result[texts[e.text]] = e.line or nil
        end
    end
    return next(result) and result or nil, locale
end
-- Build only the requested title's match candidates from canonical evidence.
-- Keep legacy exact-title/giver precedence and fuzzy snippets unchanged.
function Native.QuestTitle(module, stage, title, client)
    local locale = NativeLocale(module, client)
    local idx = NativeIndex(module)
    local refs = idx.titles[locale] and idx.titles[locale][title] or {}
    local result = {}
    for _, ref in ipairs(refs) do
        for _, match in ipairs(ref.stages[stage] or {}) do
            if match.giverName == nil then return ref.id, locale end
            if match.snippet == nil then result[match.giverName] = ref.id
            else Index(result, match.giverName)[match.snippet] = ref.id end
        end
    end
    return next(result) and result or nil, locale
end
function Native.Giver(module, questID, kind)
    local q = module.NativeKnowledge.quests[questID]
    for _, p in ipairs(q and q.participants or {}) do
        if p.kind == kind and p.role == "legacyGiver" then return p.id end
    end
end
function Native.Name(module, kind, id, client)
    local locale = NativeLocale(module, client)
    local names = module.NativeKnowledge.names[kind]
    local record = names and names[id]
    return record and record[locale], locale
end
local function Stage(module, line)
    local _, _, q, stage = string.find(line or "", "^(%d+)%-(%a+)$")
    local quest = q and module.NativeAudio.quests[tonumber(q)]
    return quest and quest[stage]
end
local function SelectVariant(record, kind, id, sex)
    if not record then return nil end
    local selected, conflict
    for _, variant in ipairs(record.variants or {}) do
        for _, speaker in ipairs(variant.speakers) do
            if speaker.kind == kind and speaker.id == id then
                if not sex and speaker.default then return variant.recording end
                if sex then
                    for _, body in ipairs(speaker.bodies or {}) do
                        if BodySex(body) == sex then
                            if selected and selected ~= variant.recording then conflict = true end
                            selected = variant.recording
                        end
                    end
                end
            end
        end
    end
    if sex and kind == "creature" then
        for _, e in ipairs(record.sexExceptions or {}) do
            if e.speaker == id and e.sex == sex then return e.recording or nil end
        end
    end
    if not conflict then return selected end
end
function Native.QuestVariant(module, line, kind, id, sex)
    return SelectVariant(Stage(module, line), kind, id, sex)
end
function Native.GossipVariant(module, line, id, sex)
    return SelectVariant(module.NativeAudio.gossip[line], "creature", id, sex)
end
function Native.Followup(module, line, id, sex)
    local record = module.NativeAudio.followup[line]
    return (sex and SelectVariant(record, "creature", id, sex)) or SelectVariant(record, "creature", id)
end
function Native.SplitGossip(module, id)
    -- A speaker is split if at least one sex-specific gossip selector survives.
    -- Build a boolean index once, not another recording-selector database.
    local cache = module._nativeSplitGossip
    if not cache then
        cache = {}; module._nativeSplitGossip = cache
        for _, record in pairs(module.NativeAudio.gossip) do
            local candidates = {}
            for _, variant in ipairs(record.variants or {}) do
                for _, speaker in ipairs(variant.speakers) do
                    if speaker.kind == "creature" and speaker.bodies then candidates[speaker.id] = true end
                end
            end
            for _, e in ipairs(record.sexExceptions or {}) do candidates[e.speaker] = true end
            for speaker in pairs(candidates) do
                if SelectVariant(record, "creature", speaker, 2) or SelectVariant(record, "creature", speaker, 3) then
                    cache[speaker] = true
                end
            end
        end
    end
    return cache[id] == true
end
function Native.VoicedSex(module, id)
    local exception = module.NativeAudio.voicedSexExceptions[id]
    if exception ~= nil then return exception or nil end
    local bodies = module.NativeKnowledge.castingReference.creatureBodies[id]
    local sex
    for _, body in ipairs(bodies or {}) do
        local value = BodySex(body)
        if not value or (sex and sex ~= value) then return nil end
        sex = value
    end
    return sex
end
function Native.Duration(module, stem)
    local recording = module.NativeAudio.recordings[stem]
    return recording and recording.duration
end

-- A TOC index is metadata, not proof of a playable on-disk MP3. Reject
-- malformed/escaping paths without probing files or playing noise.
local function ValidRelativeFile(file)
    if type(file) ~= "string" or not string.find(file, "%S") then return false end
    if string.find(file, ":", 1, true) or string.find(file, "%c") then return false end
    local normalized = string.gsub(file, "\\", "/")
    if string.sub(normalized, 1, 1) == "/" then return false end
    if normalized == ".." or string.find(normalized, "^%.%./")
        or string.find(normalized, "/%.%./") or string.find(normalized, "/%.%.$") then
        return false
    end
    return true
end

local function EstimateDuration(value)
    local n = tonumber(value)
    if n and n > 0 and n < math.huge then return n end
    return nil
end

-- A pack declares itself with a TOC key rather than a name, which is why a pack published
-- years ago is still found today and why the packs kept their folder names through the
-- rename. The key itself is being renamed, so both generations are read, newest first.
-- X-VoiceOver-DataModule-* is what every shipped pack carries, and what a pack built for
-- upstream AI_VoiceOver carries; those keep working indefinitely. A pack built during the
-- transition carries both, so that it also loads under the addon's previous release.
local MODULE_KEY_PREFIXES = { "X-SpokenQuests-DataModule-", "X-VoiceOver-DataModule-" }

-- The language a pack was recorded in, read off the pack's own TOC. Deliberately not a
-- DataModule- key: it describes the recording rather than the data format, and a pack
-- built for upstream AI_VoiceOver never carries it. Absent is English -- see Language.lua.
local LANGUAGE_KEY = "X-SpokenQuests-Language"

--- One of a pack's module keys, whichever generation it declares.
---@param addon string|number Addon folder name, or its index in the addon list
---@param suffix string "Version" | "Priority" | "Maps"
local function ModuleMeta(addon, suffix)
    for _, prefix in ipairs(MODULE_KEY_PREFIXES) do
        -- Absent reads as nil on a client and as "" in the test harness.
        local value = GetAddOnMetadata(addon, prefix .. suffix)
        if value and value ~= "" then
            return value
        end
    end
end

--- The numeric form. Absent stays absent: the client tolerates tonumber(nil), LuaJIT does not.
local function ModuleNumber(addon, suffix)
    return tonumber(ModuleMeta(addon, suffix) or "")
end
-- Vanilla 1.12 GetAddOnInfo returns (name, title, notes, enabled, loadable, reason,
-- security); later clients omit "enabled". Normalize before inspecting loadability.
local function AddOnInfo(addon)
    local name, title, notes, fourth, fifth, sixth = GetAddOnInfo(addon)
    if type(fifth) == "boolean" or type(fifth) == "number" then
        return name, title, notes, fifth, sixth, fourth
    end
    return name, title, notes, fourth, fifth, nil
end

-- Check the current character's enabled state, not whether the pack has already
-- loaded. A disabled LoadOnDemand pack is still a candidate for deferred startup.
local function SwitchedOff(addon)
    if GetAddOnEnableState then
        local ok, state = pcall(GetAddOnEnableState, nil, addon)
        if ok and type(state) == "number" then
            return state == 0
        end
    end
    local _, _, _, loadable, reason, enabled = AddOnInfo(addon)
    if enabled ~= nil then
        return enabled == false or enabled == 0
    end
    return not loadable and reason == "DISABLED"
end
local LOAD_ALL_MODULES = true

---@class DataModuleMetadata
---@field AddonName string Addon name
---@field LoadOnDemand boolean Whether the module can be dynamically loaded (TOC ##LoadOnDemand)
---@field ModuleVersion number Module's data format version (TOC ##X-SpokenQuests-DataModule-Version or ##X-VoiceOver-DataModule-Version, supported versions are 1 (legacy) and 2 (native))
---@field ModulePriority number Module's priority (TOC ##X-SpokenQuests-DataModule-Priority or ##X-VoiceOver-DataModule-Priority, larger number = higher priority)
---@field ContentVersion? string Module's content version (TOC ##Version)
---@field Title string Module's title (TOC ##Title or addon name if missing)
---@field Maps number[] Map IDs in which the module should load (TOC ##X-SpokenQuests-DataModule-Maps or ##X-VoiceOver-DataModule-Maps)
---@field Language string The language the pack was recorded in (TOC ##X-SpokenQuests-Language; absent means enUS)

---@class DataModule
---@field METADATA DataModuleMetadata
---@field LookupLocale? string The client locale the module's text-keyed tables are written in (absent means the pack's own language)
---@field ClientLocaleLookups? table Text-keyed tables in this client's locale, loaded only on a client in it
---@field GetSoundPath fun(self: DataModule, fileName: string, event: SoundEvent): string Function implemented in the module that returns the sound path for the desired voiceover
---@field GossipLookupByNPCID table<number, table<string, string>> Maps Creature ID and fuzzy-searchable gossip text to gossip text hash
---@field GossipLookupByNPCName table<string, table<string, string>> Maps Creature name and fuzzy-searchable gossip text to gossip text hash
---@field GossipLookupByObjectID table<number, table<string, string>> Maps GameObject ID and fuzzy-searchable gossip text to gossip text hash
---@field GossipLookupByObjectName table<string, table<string, string>> Maps GameObject name and fuzzy-searchable gossip text to gossip text hash
---@field QuestIDLookup table<QuestIDLookupSource, table<string, number|table<string, number|table<string, number>>>> Maps quest title to quest ID or (if there is ambiguity) maps quest title and quest giver name to quest ID or (if there is ambiguity) maps quest title and quest giver name and fuzzy-searchable quest text to quest ID
---@field NPCIDLookupByQuestID table<number, number> Maps Quest ID to quest giver Creature ID
---@field ObjectIDLookupByQuestID table<number, number> Maps Quest ID to quest giver GameObject ID
---@field ItemIDLookupByQuestID table<number, number> Maps Quest ID to quest giver Item ID
---@field NPCNameLookupByNPCID table<number, string> Maps Creature ID to Creature name
---@field ObjectNameLookupByObjectID table<number, string> Maps GameObject ID to GameObject name
---@field ItemNameLookupByItemID table<number, string> Maps Item ID to Item name
---@field SoundLengthLookupByFileName table<string, number> Maps sound filenames to their duration in seconds
---@field QuestFileLookupByNPCID? table<string, table<number, string>> Maps a quest line's filename and its giver's Creature ID to the line in that giver's own voice, where it differs
---@field QuestFileLookupByObjectID? table<string, table<number, string>> Maps a quest line's filename and its giver's GameObject ID to the line in that giver's own voice, where it differs
---@field GossipFileLookupByNPCSex? table<number, table<number, table<string, string>>> Maps a split Creature ID, the sex it is drawn as (UnitSex) and a gossip line's hash to the file that sex hears
---@field QuestFileLookupByNPCSex? table<string, table<number, table<number, string>>> Maps a quest line's filename, its split giver's Creature ID and the sex it is drawn as to the file that sex hears
---@field NPCSexByNPCID? table<number, number> Maps every other speaking Creature ID to the sex (UnitSex) it is voiced as

---@class AvailableDataModule
---@field AddonName string Addon name
---@field Title string Module's title (TOC ##Title)
---@field ContentVersion string Module's content version (TOC ##Version)
---@field RelevantAboveVersion? number Interface number above which (inclusive) it makes sense to show this module as available to download or update
---@field RelevantBelowVersion? number Interface number below which (exclusive) it makes sense to show this module as available to download or update
---@field URL string URL where the module can be downloaded

DataModules =
{
    --- Store the modules present in Interface\AddOns folder, whether they're loaded or not
    ---@type table<string, DataModuleMetadata>
    presentModules = {},

    --- Stores present modules with a consistent ordering (which key-value hashmaps don't provide) to avoid bugs that can only be reproduced randomly
    ---@type DataModuleMetadata[]
    presentModulesOrdered = {},

    --- Stores the modules that were already loaded and registered
    ---@type table<string, DataModule>
    registeredModules = {},

    --- Stores registered modules with a consistent ordering (which key-value hashmaps don't provide) to avoid bugs that can only be reproduced randomly
    ---@type DataModule[]
    registeredModulesOrdered = {}, -- To have a consistent ordering of modules (which key-value hashmaps don't provide) to avoid bugs that can only be reproduced randomly

    --- Stores the most recent load failure for each detected module.
    ---@type table<string, string>
    loadErrors = {},

    -- Track whether a pack actually entered LoadModule. Successful registrations
    -- and failure reasons remain authoritative in the existing tables.
    loadAttempts = {},

    --- Stores modules known to exist to present the player with information on how to download or update them
    ---@type AvailableDataModule[]
    -- AddonName is the folder on disk, which is what EnumerateAddons keys presentModules by, so
    -- these have to be the folder names the packs ship under and not their titles. They were
    -- VoiceOverReduxHQAudio* until the rename, and moved with it: a pack's folder can be renamed
    -- because nothing resolves a path from a baked-in name - DataModules composes it from
    -- METADATA.AddonName at play time - and every pack is re-downloaded on the next release
    -- anyway, which is the only cost a rename has.
    --
    -- The sound pack ships in five pieces, so this is a menu rather than a single answer: a
    -- player picks their side plus the shared quests, or takes them all. Only shown
    -- to somebody who has no pack at all - see EnumerateAddons, where having one silences the
    -- other four, since suggesting the Horde pack to an Alliance player who already installed
    -- theirs is noise.
    availableModules = {
        {
            AddonName = "SpokenQuestsAudioAll",
            Title = "Spoken Quests Audio: All",
            ContentVersion = "2.2.0",
            RelevantAboveVersion = 0,
            URL = "https://www.curseforge.com/wow/addons/spoken-quests-audio-all",
        },
        {
            AddonName = "SpokenQuestsAudioAlliance",
            Title = "Spoken Audio: Quests - Alliance",
            ContentVersion = "2.2.0",
            RelevantAboveVersion = 0,
            URL = "https://www.curseforge.com/wow/addons/spoken-audio-quests-alliance",
        },
        {
            AddonName = "SpokenQuestsAudioHorde",
            Title = "Spoken Audio: Quests - Horde",
            ContentVersion = "2.2.0",
            RelevantAboveVersion = 0,
            URL = "https://www.curseforge.com/wow/addons/spoken-audio-quests-horde",
        },
        {
            AddonName = "SpokenQuestsAudioShared",
            Title = "Spoken Audio: Quests - Shared",
            ContentVersion = "2.2.0",
            RelevantAboveVersion = 0,
            URL = "https://www.curseforge.com/wow/addons/spoken-audio-quests-shared",
        },
        {
            AddonName = "SpokenQuestsAudioGossip",
            Title = "Spoken Audio: Gossip",
            ContentVersion = "2.2.0",
            RelevantAboveVersion = 0,
            URL = "https://www.curseforge.com/wow/addons/spoken-audio-gossip",
        },
    },
}

-- The quest/gossip audio packs ship with unrelated priorities (Spoken: 100,
-- Turtle: 101, Combined: much lower). Enforce SoftSpoken's listening preference
-- independently of third-party TOCs so updating a pack cannot reverse it:
-- Spoken -> SSS_VOFallback -> Turtle -> any other compatible packs.
--
-- Match folder names, not display titles. All current and future
-- SpokenQuestsAudio* packs belong to the same family; priority from their TOC
-- still decides ties *within* a family. Unknown packs retain their own TOC
-- priority relative to one another. No addon files are changed.
local function PackPreferenceTier(name)
    if string.sub(name, 1, string.len("SpokenQuestsAudio")) == "SpokenQuestsAudio" then
        return 3
    elseif name == "SSS_VOFallback" then
        return 2
    elseif name == "AI_VoiceOverData_Turtle" then
        return 1
    end
    return 0
end

---@param a DataModule|DataModuleMetadata
---@param b DataModule|DataModuleMetadata
local function SortModules(a, b)
    a = a.METADATA or a
    b = b.METADATA or b
    local aTier, bTier = PackPreferenceTier(a.AddonName), PackPreferenceTier(b.AddonName)
    if aTier ~= bTier then
        return aTier > bTier
    end
    if a.ModulePriority ~= b.ModulePriority then
        return a.ModulePriority > b.ModulePriority
    end
    return a.AddonName < b.AddonName
end

-- Read installed TOC metadata on demand. A pack may register before login,
-- when the full settings inventory has not yet been constructed.
local function RememberPresentModule(self, name)
    if self.presentModules[name] then return self.presentModules[name] end
    if not name or GetAddOnInfo(name) ~= name then return nil end
    local moduleVersion = ModuleNumber(name, "Version")
    if not moduleVersion then return nil end
    local maps = {}
    local mapsString = ModuleMeta(name, "Maps")
    if mapsString then
        for _, mapString in ipairs({ strsplit(",", mapsString) }) do
            local map = tonumber(mapString)
            if map then maps[map] = true end
        end
    end
    local module = {
        AddonName = name,
        LoadOnDemand = IsAddOnLoadOnDemand(name),
        ModuleVersion = moduleVersion,
        ModulePriority = ModuleNumber(name, "Priority") or 0,
        ContentVersion = GetAddOnMetadata(name, "Version"),
        Title = GetAddOnMetadata(name, "Title") or name,
        Maps = maps,
        Language = Language:Normalize(GetAddOnMetadata(name, LANGUAGE_KEY)),
    }
    self.presentModules[name] = module
    table.insert(self.presentModulesOrdered, module)
    return module
end

---@param name string Addon name
---@param module DataModule Module data table
function DataModules:Register(name, module)
    assert(not self.registeredModules[name], format([[Module "%s" already registered]], name))

    local metadata = assert(RememberPresentModule(self, name),
        format([[Module "%s" attempted to register but wasn't detected during addon enumeration]], name))
    local moduleVersion = assert(ModuleNumber(name, "Version"),
        format([[Module "%s" is missing data format version]], name))

    -- Ideally if module format would ever change - there should be fallbacks in place to handle outdated formats
    assert(moduleVersion == 1 or moduleVersion == CURRENT_MODULE_VERSION,
        format([[Module "%s" contains unsupported data format (version %d)]], name, moduleVersion))
    if moduleVersion == CURRENT_MODULE_VERSION then
        assert(module.NativeKnowledge and module.NativeKnowledge.schemaVersion == 2 and
            module.NativeAudio and module.NativeAudio.schemaVersion == 2 and
            Language:Normalize(module.NativeAudio.language) == metadata.Language,
            format([[Module "%s" has invalid native voicepack data]], name))
    end

    module.METADATA = metadata

    self.registeredModules[name] = module
    table.insert(self.registeredModulesOrdered, module)

    -- Order the modules by priority (higher first) then by name (case-sensitive alphabetical)
    -- Modules with higher priority will be iterated through first, so one can create a module with "overrides" for data in other modules by simply giving it a higher priority
    table.sort(self.registeredModulesOrdered, SortModules)
end

-- SoftSpoken's per-profile selection is authoritative for loading. A missing
-- entry means enabled, including packs installed after the profile was saved.
-- This is intentionally independent of the character-screen addon checkbox.
function DataModules:IsPackEnabled(name)
    local audio = StoriesAddon and StoriesAddon.db and StoriesAddon.db.profile and StoriesAddon.db.profile.Audio
    local disabled = audio and audio.DisabledVoicePacks
    return not (disabled and disabled[name] == true)
end

function DataModules:SetPackEnabled(name, enabled)
    local audio = assert(StoriesAddon and StoriesAddon.db and StoriesAddon.db.profile and StoriesAddon.db.profile.Audio,
        "Stories audio preferences are not initialized")
    audio.DisabledVoicePacks = audio.DisabledVoicePacks or {}
    if enabled then
        audio.DisabledVoicePacks[name] = nil
    else
        audio.DisabledVoicePacks[name] = true
    end
end

function DataModules:HasRegisteredModules()
    return next(self.registeredModules) ~= nil
end

-- Derive status rather than maintaining a second success/failure registry.
-- A load interrupted by an unexpected error is distinguishable from one not attempted.
function DataModules:GetModuleLoadStatus(name)
    if not self:IsPackEnabled(name) then
        if self.registeredModules[name] then return "reload required" end
        return "disabled"
    end
    if self.registeredModules[name] then return "loaded" end
    if self.loadErrors[name] then return "failed", tostring(self.loadErrors[name]) end
    if self.loadAttempts[name] then return "failed", "LOAD_INTERRUPTED" end
    return "not attempted"
end

function DataModules:GetLoadSummary()
    local summary = { detected = 0, loaded = 0, failed = 0, disabled = 0, notAttempted = 0 }
    for _, module in self:GetPresentModules() do
        summary.detected = summary.detected + 1
        local status = self:GetModuleLoadStatus(module.AddonName)
        if status == "loaded" or status == "reload required" then
            summary.loaded = summary.loaded + 1
        elseif status == "disabled" then
            summary.disabled = summary.disabled + 1
        elseif status == "failed" then
            summary.failed = summary.failed + 1
        else
            summary.notAttempted = summary.notAttempted + 1
        end
    end
    return summary
end

function DataModules:GetModule(name)
    return self.registeredModules[name]
end

function DataModules:GetModules()
    return ipairs(self.registeredModulesOrdered)
end

function DataModules:GetPresentModule(name)
    return self.presentModules[name]
end

function DataModules:GetPresentModules()
    return ipairs(self.presentModulesOrdered)
end

function DataModules:GetAvailableModules()
    return ipairs(self.availableModules)
end

-- Profile changes can flip pack preferences without going through a specific
-- pack's checkbox. Such a change must not silently leave the loaded registry
-- out of sync with the selected profile.
function DataModules:NeedsLoadSelectionReload()
    for _, module in self:GetPresentModules() do
        if module.LoadOnDemand then
            local name = module.AddonName
            local wanted = self:IsPackEnabled(name)
            local registered = self:GetModule(name) ~= nil
            if registered and not wanted then return true end
            if wanted and not registered and not self.loadAttempts[name] then return true end
        end
    end
    return false
end

-- Short display names for the known sound packs, shown on the download buttons.
-- Keyed by folder name, which is the stable identifier; the titles themselves come
-- from the packs and cannot be translated. Anything unknown falls back to the
-- title with the shared prefix stripped, exactly what the buttons showed before.
local PACK_LABELS = {
    SpokenQuestsAudioAll = "OPT_PACK_ALL",
    SpokenQuestsAudioAlliance = "OPT_PACK_ALLIANCE",
    SpokenQuestsAudioHorde = "OPT_PACK_HORDE",
    SpokenQuestsAudioShared = "OPT_PACK_SHARED",
    SpokenQuestsAudioGossip = "OPT_PACK_GOSSIP",
}

---@param module DataModuleMetadata
function DataModules:GetPackLabel(module)
    local key = module and PACK_LABELS[module.AddonName]
    local label = key and L[key]
    if label then
        return label
    end
    local title = module and module.Title or ""
    -- "Spoken German Audio: Quests - Horde", or a pack built before that, "Spoken Quests Audio: Horde".
    title = string.gsub(title, "^Spoken [^:]*Audio: ", "")
    return (string.gsub(title, "VoiceOver Data %- ", ""))
end

--- The language the player's packs speak to them: the first language in the resolution
--- order that an installed pack is recorded in. With none installed, the chosen language.
---
--- What a report is filed under when there is no clip to ask, and what a contribution says
--- the player was listening to.
---@return string code
function DataModules:GetPackLanguage()
    local order = Language:ResolutionOrder()
    for _, language in ipairs(order) do
        for _, module in self:GetPresentModules() do
            if self:IsPackEnabled(module.AddonName) and module.Language == language then
                return language
            end
        end
    end
    return order[1]
end

---@param loadModules? boolean Whether LoadOnDemand data modules should be loaded during enumeration
function DataModules:EnumerateAddons(loadModules)
    assert(GetNumAddOns and GetAddOnMetadata and GetAddOnInfo,
        "The 1.12 AddOn-management globals are unavailable")

    for i = 1, GetNumAddOns() do
        local moduleVersion = ModuleNumber(i, "Version")
        if moduleVersion then
            local name = GetAddOnInfo(i)
            local module = RememberPresentModule(self, name)

            -- Maybe in the future we can load modules based on the map the player is in (select(8, GetInstanceInfo())), but for now - just load everything
            if module and loadModules ~= false and LOAD_ALL_MODULES and IsAddOnLoadOnDemand(name)
                and self:IsPackEnabled(name) then
                DataModules:LoadModule(module)
            end
        end
    end

    table.sort(self.presentModulesOrdered, SortModules)
    for order, module in self:GetPresentModules() do
        Options:AddDataModule(module, order)
    end

    -- A player with no pack at all is offered every one of them and picks; a player who has
    -- one is offered only updates to what they installed. Before the pack was split there was
    -- a single entry and "you do not have it" was the whole question, but now four of the five
    -- are absent from any sensible install, and advertising those is nagging.
    local hasAnyPack = next(self.presentModules) ~= nil

    for order, module in self:GetAvailableModules() do
        local min = module.RelevantAboveVersion
        local max = module.RelevantBelowVersion
        if (not min or Version.Interface >= min) and (not max or Version.Interface < max) then
            local present = self.presentModules[module.AddonName]
            local update = present and DataModules:IsOlderContent(present.ContentVersion, module.ContentVersion)
            if (not present and not hasAnyPack) or update then
                Options:AddAvailableDataModule(module, order, update)
            end
        end
    end
end

--- Whether an installed pack's version is older than the one this addon knows of. Older, not
--- different: the versions above are written into the addon, so a pack released after it --
--- 2.1.0 packs under an addon that still says 2.0.0 -- would otherwise be told to "update" back
--- to the version it replaced. A version that is not dotted numbers is never called out of date.
---@param installed string?
---@param known string?
---@return boolean
function DataModules:IsOlderContent(installed, known)
    -- Lua 5.0 safe, as this file loads on 1.12: no `#`, no string methods, gfind there.
    local gmatch = string.gmatch or string.gfind
    local function parts(version)
        if type(version) ~= "string" or not string.find(version, "^%d+[%d.]*$") then return nil end
        local out = {}
        for n in gmatch(version, "%d+") do table.insert(out, tonumber(n)) end
        return out
    end
    local a, b = parts(installed), parts(known)
    if not a or not b then return false end
    for i = 1, math.max(table.getn(a), table.getn(b)) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x < y end
    end
    return false
end

-- An early registration does not imply that all selected packs are loaded.
function DataModules:HasPendingModules()
    for _, module in self:GetPresentModules() do
        if LOAD_ALL_MODULES and module.LoadOnDemand and self:IsPackEnabled(module.AddonName)
            and not self:GetModule(module.AddonName) then return true end
    end
    return false
end

function DataModules:LoadPresentModules()
    for _, module in self:GetPresentModules() do
        if LOAD_ALL_MODULES and module.LoadOnDemand and self:IsPackEnabled(module.AddonName)
            and not self:GetModule(module.AddonName) then
            self:LoadModule(module)
        end
    end
    return self:HasRegisteredModules()
end

-- Loading honors the client's "Load out of date AddOns" setting. The user
-- must enable it before login; probing or loading a voice pack must not modify
-- a global client CVar.

---@param module DataModuleMetadata
function DataModules:LoadModule(module)
    -- A disabled pack is never force-enabled or loaded, even via legacy Load.
    -- Its records remain discoverable from its TOC for the settings inventory.
    if not self:IsPackEnabled(module.AddonName) then
        return false, "PACK_DISABLED"
    end
    self.loadAttempts[module.AddonName] = true
    if not module.LoadOnDemand then
        self.loadErrors[module.AddonName] = "NOT_LOAD_ON_DEMAND"
        return false, self.loadErrors[module.AddonName]
    end
    if self:GetModule(module.AddonName) then
        self.loadErrors[module.AddonName] = nil
        return true
    end
    if IsAddOnLoaded(module.AddonName) then
        self.loadErrors[module.AddonName] = "LOADED_BUT_NOT_REGISTERED"
        return false, self.loadErrors[module.AddonName]
    end

    -- A third-party addon manager may have disabled this pack. Re-enable it once
    -- just before the deferred LoadAddOn; never disable it afterward or poll pfUI.
    -- The already-registered Lua tables remain usable if its flag changes later.
    if SwitchedOff(module.AddonName) then
        -- In DEV leave the client's persistent addon-enable flags alone.
        -- Already registered or client-enabled packs remain usable.
        local persistence = SpokenEnv and SpokenEnv.Persistence
        if persistence and persistence.mode == "dev" then
            self.loadErrors[module.AddonName] = "DISABLED"
            return false, self.loadErrors[module.AddonName]
        end
        if type(EnableAddOn) ~= "function" then
            self.loadErrors[module.AddonName] = "ENABLE_UNAVAILABLE"
            return false, self.loadErrors[module.AddonName]
        end
        local enabled, enableError = pcall(EnableAddOn, module.AddonName)
        if not enabled then
            self.loadErrors[module.AddonName] = "ENABLE_FAILED: " .. tostring(enableError)
            return false, self.loadErrors[module.AddonName]
        end
    end

    local callSucceeded, loaded, reason = pcall(LoadAddOn, module.AddonName)

    if not callSucceeded then
        reason = tostring(loaded)
        loaded = false
    elseif loaded and not self:GetModule(module.AddonName) then
        loaded = false
        reason = "DID_NOT_REGISTER"
    end

    if loaded then
        self.loadErrors[module.AddonName] = nil
        -- Also cover packs loaded manually from Quests' settings.
        if Spoken and Spoken.NotifyVoicePacksChanged then
            Spoken:NotifyVoicePacksChanged()
        end
    else
        self.loadErrors[module.AddonName] = reason or "UNKNOWN"
    end
    return loaded, reason
end

function DataModules:GetModuleLoadError(name)
    return self.loadErrors[name]
end

function DataModules:GetModuleAddOnInfo(module)
    local name, title, notes, loadable, reason = AddOnInfo(module.AddonName)
    -- Disabling an already-loaded pack does not unregister its data.
    if self:GetModule(module.AddonName) then reason = nil end
    return name, title, notes, loadable, reason
end

local function replaceDoubleQuotes(text)
    return string.gsub(text, '"', "'")
end

--- One of a module's text-keyed tables, and the client locale its keys are written in.
---
--- A pack can carry a copy for the client's own locale (ClientLocaleLookups, which the pack
--- loads only on a client in that locale), and that copy is preferred. Otherwise the plain
--- table is in LookupLocale, which a pack sets when its tables are not in its own language --
--- this project builds them from the English corpus whatever the audio is -- or else in the
--- pack's own language: a pack somebody built from their own client holds the text that
--- client showed.
---@param module DataModule
---@param name string
---@return table|nil data
---@return string locale
local function TextLookup(module, name)
    local localized = module.ClientLocaleLookups and module.ClientLocaleLookups[name]
    if localized then
        return localized, Entities:ClientLocale()
    end
    return module[name], Entities:NormalizeLocale(module.LookupLocale or (module.METADATA and module.METADATA.Language))
end

-- Resolve only the requested speaker's text candidates, in the client locale.
local function GossipCandidates(module, field, speaker)
    if module.NativeKnowledge then
        return Native.Gossip(module, field, speaker, Language:GetClientLanguage())
    end
    local data, locale = TextLookup(module, field)
    return data and data[speaker], locale
end

--- A table of `prefix`ByNPCID or `prefix`ByObjectID for the giver a GUID names, and its id.
---@param prefix string
---@param unitGUID string
---@return string|nil table
---@return number|nil id
local function GiverLookupKey(prefix, unitGUID, speakerID, speakerKind)
    local kind = speakerKind
    if kind == nil then
        if not unitGUID or not Utils.GetGUIDType then return nil end
        local ok
        ok, kind = pcall(Utils.GetGUIDType, Utils, unitGUID)
        if not ok or not kind then return nil end
    end
    local suffix
    if Enums.GUID:IsCreature(kind) then suffix = "ByNPCID"
    elseif kind == Enums.GUID.GameObject then suffix = "ByObjectID"
    else return nil end
    -- Prefer the template captured while the speaker was still in view.
    if type(speakerID) ~= "number" or speakerID <= 0 then
        -- A captured source with no usable template must not be re-identified
        -- after the dialogue closes. Only old/non-live clips decode here.
        if speakerKind ~= nil or not Utils.GetIDFromGUID then return nil end
        local idOK, id = pcall(Utils.GetIDFromGUID, Utils, unitGUID)
        if not idOK or type(id) ~= "number" or id <= 0 then return nil end
        speakerID = id
    end
    return prefix .. suffix, speakerID
end

--- The gossip table a speaker is filed under, and its key there.
---@param soundData { unitGUID: string?, name: string?, unitIsObjectOrItem: boolean? }
---@return string|nil table
---@return any npc
local function GossipNameKey(soundData)
    return soundData.unitIsObjectOrItem and "GossipLookupByObjectName" or "GossipLookupByNPCName",
        soundData.name and (replaceDoubleQuotes(soundData.name))
end

local function GossipLookupKey(soundData)
    if soundData.unitGUID or soundData.speakerKind ~= nil then
        local field, id = GiverLookupKey("GossipLookup", soundData.unitGUID, soundData.speakerID, soundData.speakerKind)
        if field then return field, id end
        local kind = soundData.speakerKind
        if kind and (Enums.GUID:IsCreature(kind) or kind == Enums.GUID.GameObject) then
            return GossipNameKey(soundData)
        end
        return nil
    end
    return GossipNameKey(soundData)
end

--- Whether a pack holds the audio of any of this speaker's gossip lines, whatever the text on
--- screen. Asked the moment a gossip dialog opens, before its text can be trusted, to decide
--- whether to silence the NPC's greeting for a line that is coming. The addon's own text names
--- every NPC's lines, so it counts only where a pack has the file.
---@param soundData { unitGUID: string?, name: string?, unitIsObjectOrItem: boolean? }
---@return boolean
function DataModules:HasGossipFor(soundData)
    local table, npc = GossipLookupKey(soundData)
    if not table or npc == nil then
        return false
    end
    local probe = { event = Enums.SoundEvent.Gossip, unitGUID = soundData.unitGUID, name = soundData.name,
        unitIsObjectOrItem = soundData.unitIsObjectOrItem, speakerID = soundData.speakerID,
        npcSex = soundData.npcSex, speakerKind = soundData.speakerKind }
    local function Voiced(lines)
        for text in pairs(lines or {}) do
            probe.text = text
            if self:PrepareSound(probe) then
                return true
            end
        end
        return false
    end
    local function HasVoiced(field, key)
        if not field or key == nil then return false end
        if Voiced(GossipText and GossipText[field] and GossipText[field][key]) then
            return true
        end
        for _, module in self:GetModules() do
            if Voiced(GossipCandidates(module, field, key)) then return true end
        end
        return false
    end
    if HasVoiced(table, npc) then return true end
    if soundData.unitGUID then
        local field, key = GossipNameKey(soundData)
        return HasVoiced(field, key)
    end
    return false
end

---@param soundData SoundData
---@return string|nil hash
local function MatchGossip(self, table, npc, text)
    if not table or npc == nil then return nil end

    local text_entries = {}

    -- A gossip table maps the NPC's text *as a client shows it* to the line's hash, so the
    -- tables that can match exactly are the ones written in the client's own locale --
    -- which is not the language the player chose to hear: an English client playing a
    -- Portuguese pack still shows English text. The hash is the line's, not the recording's,
    -- so whichever table found it, PrepareSound looks for the clip in the voice language.
    --
    -- Only when no pack in the client's locale knows this NPC are the rest searched. That is
    -- what every non-English client has always done with English packs, and it mostly works:
    -- most NPCs have a single line, and the fuzzy match lands on it whatever it is shown in.
    --
    -- GossipText (Gossip/<locale>.lua, built only on a client in that locale) is this addon's
    -- own copy of every line's text in the client's locale, so it is asked before any pack's.
    local client = Language:GetClientLanguage()
    local function collect(inClientLocale)
        local own = inClientLocale and GossipText and GossipText[table]
        if own and own[npc] then
            for text, hash in pairs(own[npc]) do
                text_entries[text] = hash
            end
        end
        for _, module in self:GetModules() do
            local npc_gossip_table, locale = GossipCandidates(module, table, npc)
            if npc_gossip_table and (locale == client) == inClientLocale then
                if npc_gossip_table then
                    for text, hash in pairs(npc_gossip_table) do
                        text_entries[text] = text_entries[text] or
                            hash -- Respect module priority, don't overwrite the entry if there is already one
                    end
                end
            end
        end
    end
    collect(true)
    if next(text_entries) == nil then
        collect(false)
    end

    return FuzzySearchBestKeys(text, text_entries)
end

function DataModules:GetNPCGossipTextHash(soundData)
    local field, key = GossipLookupKey(soundData)
    if not field or key == nil then return nil end
    local result = MatchGossip(self, field, key, soundData.text)
    if soundData.unitGUID and (not result or result.text ~= soundData.text) then
        -- A name-only exact line can fill a gap in the ID lookup, but never
        -- displace an exact ID match or replace a known ID with a fuzzy name.
        local nameField, nameKey = GossipNameKey(soundData)
        if nameField ~= field or nameKey ~= key then
            local fallback = MatchGossip(self, nameField, nameKey, soundData.text)
            if fallback and (not result or fallback.text == soundData.text) then
                result = fallback
            end
        end
    end
    return result and result.value
end

local function getFirstNWords(text, n)
    local firstNWords = {}
    local count = 0

    for word in string.gmatch(text, "%S+") do
        count = count + 1
        table.insert(firstNWords, word)
        if count >= n then
            break
        end
    end

    return table.concat(firstNWords, " ")
end

local function getLastNWords(text, n)
    local lastNWords = {}
    local count = 0

    for word in string.gmatch(text, "%S+") do
        table.insert(lastNWords, word)
        count = count + 1
    end

    local startIndex = math.max(1, count - n + 1)
    local endIndex = count

    return table.concat(lastNWords, " ", startIndex, endIndex)
end

---@alias QuestIDLookupSource "accept"|"progress"|"complete"

---@param questStage QuestIDLookupSource
---@param title string
---@param npcName string
---@param text string
---@return number questID
function DataModules:GetQuestID(questStage, title, npcName, text)
    -- A missing or still-loading quest page has no safe quest ID to resolve.
    if not Stages:Get(questStage) or type(title) ~= "string" or title == "" then
        return nil
    end
    -- NPC identity and dialogue text may be absent during 1.12 frame transitions.
    npcName = type(npcName) == "string" and npcName or ""
    text = type(text) == "string" and text or ""
    local cleanedTitle = replaceDoubleQuotes(title)
    local cleanedNPCName = replaceDoubleQuotes(npcName)
    local cleanedText = replaceDoubleQuotes(getFirstNWords(text, 15)) ..
        " " .. replaceDoubleQuotes(getLastNWords(text, 15))
    local text_entries = {}

    local client=Entities:ClientLocale()
    for _, module in self:GetModules() do
        local titleLookup, locale
        if module.NativeKnowledge then
            titleLookup, locale = Native.QuestTitle(module, questStage, cleanedTitle, client)
        else
            local data
            data, locale = TextLookup(module, "QuestIDLookup")
            titleLookup = data and data[questStage] and data[questStage][cleanedTitle]
        end
        if titleLookup and locale == client then
            if titleLookup then
                if type(titleLookup) == "number" then
                    return titleLookup
                else
                    -- else titleLookup is a table and we need to search it further
                    local npcLookup = titleLookup[cleanedNPCName]
                    if npcLookup then
                        if type(npcLookup) == "number" then
                            return npcLookup
                        else
                            for text, ID in pairs(npcLookup) do
                                text_entries[text] = text_entries[text] or
                                    ID -- Respect module priority, don't overwrite the entry if there is already one
                            end
                        end
                    end
                end
            end
        end
    end

    local best_result = FuzzySearchBestKeys(cleanedText, text_entries)
    return best_result and best_result.value
end

---@param questID number
---@return GUID|nil type `Enums.GUID` type of the quest giver
---@return number|nil id ID of the quest giver
function DataModules:GetQuestLogQuestGiverTypeAndID(questID)
    for _, module in self:GetModules() do
        if module.NativeKnowledge then
            local npcID = Native.Giver(module, questID, "creature")
            if npcID then return Enums.GUID.Creature, npcID end
            local objectID = Native.Giver(module, questID, "gameobject")
            if objectID then return Enums.GUID.GameObject, objectID end
            local itemID = Native.Giver(module, questID, "item")
            if itemID then return Enums.GUID.Item, itemID end
        else
            local data = module.NPCIDLookupByQuestID
            if data and data[questID] then return Enums.GUID.Creature, data[questID] end
            data = module.ObjectIDLookupByQuestID
            if data and data[questID] then return Enums.GUID.GameObject, data[questID] end
            data = module.ItemIDLookupByQuestID
            if data and data[questID] then return Enums.GUID.Item, data[questID] end
        end
    end
end

---@param type GUID `Enums.GUID` type of the desired object
---@param id number ID of the desired object
---@return string|nil name
function DataModules:GetObjectName(type, id, locale)
    local table, kind
    if not type or not id then return nil end
    if Enums.GUID:IsCreature(type) then
        table, kind = "NPCNameLookupByNPCID", "creature"
    elseif type == Enums.GUID.GameObject then
        table, kind = "ObjectNameLookupByObjectID", "gameobject"
    elseif type == Enums.GUID.Item then
        table, kind = "ItemNameLookupByItemID", "item"
    else
        return
    end

    -- The packs' names are the English corpus's. Locale/Names holds the client's own, so a
    -- quest-log line names its giver as the dialog did. It holds quest givers only - the ids
    -- the packs' questlog tables can return - and a giver missing there is one whose name the
    -- language does not translate.
    locale=Entities:NormalizeLocale(locale or Entities:ClientLocale())
    local localized = GiverNames and GiverNames[kind] and GiverNames[kind][id]
    if localized and localized ~= "" and locale==Entities:ClientLocale() then
        return localized,locale
    end
    local english
    for _, module in self:GetModules() do
        local npcName, sourceLocale
        if module.NativeKnowledge then
            npcName, sourceLocale = Native.Name(module, kind, id, Entities:ClientLocale())
        else
            local data
            data, sourceLocale = TextLookup(module, table)
            npcName = data and data[id]
        end
        if npcName and npcName ~= "" then
            if sourceLocale==locale then return npcName,sourceLocale end
            if sourceLocale=="enUS" and not english then english=npcName end
        end
    end
    if english then return english,"enUS" end
    local participant = Entities:GetParticipant(kind, id)
    if participant and participant.baseName and participant.baseName ~= "" then
        return participant.baseName, participant.baseLocale
    end
end

---@type table<SoundEvent, fun(soundData: SoundData): string|nil>
local getFileNameForEvent =
{
    [Enums.SoundEvent.QuestGreeting] = function(soundData) return DataModules:GetNPCGossipTextHash(soundData) end,
    [Enums.SoundEvent.Gossip]        = function(soundData) return DataModules:GetNPCGossipTextHash(soundData) end,
}
setmetatable(getFileNameForEvent,
    {
        __index = function(self, event)
            error(format([[Unhandled Spoken Quests sound event %d "%s"]], event,
                Enums.SoundEvent:GetName(event) or "???"))
        end
    })

--- The file a quest line is in, in the voice of the NPC or object giving it, where that is
--- not the line's own: one quest given by NPCs of different voices is a file per voice.
---@param soundData SoundData Its fileName the quest line's own, as getFileNameForEvent names it
---@return string|nil
function DataModules:GetQuestFileForGiver(soundData, onlyModule, line)
    if not Enums.SoundEvent:IsQuestEvent(soundData.event) or
        (not soundData.unitGUID and soundData.speakerKind == nil) then
        return
    end
    local name, id = GiverLookupKey("QuestFileLookup", soundData.unitGUID, soundData.speakerID, soundData.speakerKind)
    if not name then
        return
    end
    line = line or soundData.fileName
    local function FromModule(module)
        if module.NativeAudio then
            local kind = name == "QuestFileLookupByNPCID" and "creature" or "gameobject"
            return Native.QuestVariant(module, line, kind, id)
        end
        local byGiver = module[name] and module[name][line]
        return byGiver and byGiver[id]
    end
    if onlyModule then return FromModule(onlyModule) end
    for _, module in self:GetModules() do
        local file = FromModule(module)
        if file then return file end
    end
end

--- The creature a GUID names, its id and the sex it is drawn as, for the tables keyed on both.
---@param soundData SoundData
---@return number|nil id
---@return number|nil sex
local function CreatureSex(soundData)
    local field, id = GiverLookupKey("Creature", soundData.unitGUID, soundData.speakerID, soundData.speakerKind)
    if field ~= "CreatureByNPCID" or not id then return end
    if soundData.speakerKind == nil and not soundData.speakerResolved then
        soundData.npcSex = soundData.npcSex or Utils:GetSexForGUID(soundData.unitGUID)
    end
    return id, soundData.npcSex
end

--- The file a line is in for the sex its NPC is drawn as, for an NPC split by sex.
---@param soundData SoundData
---@param line string The line's own file
---@return string|nil
function DataModules:GetFileForSex(soundData, line, onlyModule)
    local id, sex = CreatureSex(soundData)
    if not id or (sex ~= 2 and sex ~= 3) then return end
    local quest = Enums.SoundEvent:IsQuestEvent(soundData.event)
    local function FromModule(module)
        if module.NativeAudio then
            if quest then return Native.QuestVariant(module, line, "creature", id, sex) end
            return Native.GossipVariant(module, line, id, sex)
        elseif quest then
            local byGiver = module.QuestFileLookupByNPCSex and module.QuestFileLookupByNPCSex[line]
            return byGiver and byGiver[id] and byGiver[id][sex]
        else
            local bySex = module.GossipFileLookupByNPCSex and module.GossipFileLookupByNPCSex[id]
            return bySex and bySex[sex] and bySex[sex][line]
        end
    end
    if onlyModule then return FromModule(onlyModule) end
    for _, module in self:GetModules() do
        local file = FromModule(module)
        if file then return file end
    end
end

--- Whether an unsplit NPC is drawn as the sex its voice is not. Its line still plays, and the
--- site has to hear about it to give the other sex a voice.
---@param soundData SoundData
---@return boolean
function DataModules:IsOtherSex(soundData)
    local id, sex = CreatureSex(soundData)
    if not id or (sex ~= 2 and sex ~= 3) then
        return false
    end
    for _, module in self:GetModules() do
        if module.NativeAudio then
            if Native.SplitGossip(module, id) then return false end
        elseif module.GossipFileLookupByNPCSex and module.GossipFileLookupByNPCSex[id] then
            return false
        end
    end
    for _, module in self:GetModules() do
        local voiced
        if module.NativeAudio then voiced = Native.VoicedSex(module, id)
        else voiced = module.NPCSexByNPCID and module.NPCSexByNPCID[id] end
        if voiced then
            return voiced ~= sex
        end
    end
    return false
end

-- Follow-up identity is its existing broadcast line ID; only casting belongs here.
function DataModules:GetNativeFollowupFile(module, line, speaker, sex, exactSex)
    if exactSex then
        if sex ~= 2 and sex ~= 3 then return nil end
        return SelectVariant(module.NativeAudio.followup[line], "creature", speaker, sex)
    end
    return Native.Followup(module, line, speaker, sex)
end

--- A greeting's table names its speaker's own voice's file, `{hash}-{voice}`: the line's own
--- file is the hash, tried in each language before the next.
---@param fileName string
---@return string|nil
local function GreetingOfVoice(fileName)
    local _, _, hash = string.find(fileName, "^(" .. string.rep("%x", 32) .. ")%-")
    return hash
end

---@param soundData SoundData
---@return boolean found Whether the sound is found and can be played
--- Whether a pack has the line, filling in its file, length and pack if so. When not, the second
--- value says why, for the debug log.
-- A single metadata/path check, shared by selection and playback. Physical
-- file rejection still belongs to the audio queue.
local function RecordingOption(module, stem, gendered, event)
    local data = module.SoundLengthLookupByFileName
    if not module.NativeAudio and not data then return nil end
    local function Duration(name)
        if module.NativeAudio then return Native.Duration(module, name) end
        return data[name]
    end
    local fileName = stem
    local length = Duration(gendered)
    if length then fileName = gendered else length = Duration(stem) end
    if length == nil or not ValidRelativeFile(fileName) then return nil end
    local relative = fileName
    if module.GetSoundPath then
        local ok, result = pcall(module.GetSoundPath, module, fileName, event)
        relative = ok and result or nil
    end
    if not ValidRelativeFile(relative) then return nil end
    local path = format([[Interface\AddOns\%s\%s]], module.METADATA.AddonName, relative)
    return {fileName=fileName, filePath=path, path=path, length=EstimateDuration(length),
        module=module, language=module.METADATA.Language}
end

local function ExpandCandidates(names)
    local candidates, seen = {}, {}
    local function Add(name)
        if not seen[name] then
            seen[name] = true
            table.insert(candidates, name)
        end
    end
    for _, name in ipairs(names) do
        Add(name)
        local aliases = GossipAliases and GossipAliases[name]
        for _, alias in ipairs(aliases or {}) do Add(alias) end
    end
    return candidates
end

-- Intersect the stage's recorded assignments with the ordered eligible
-- participants. Unknown offline sex cannot authorize a body-only take.
-- Language precedes specificity; ties between speakers keep corpus order.
function DataModules:SelectQuestSpeaker(questID, event, participants)
    local stage = Stages:ForEvent(event)
    local ref = stage and Stages:Reference(questID, stage.key)
    if not ref or table.getn(participants) == 0 then return nil end
    if table.getn(participants) == 1 then return participants[1] end
    local line = ref.audioKey
    local eligible = {}
    for index, participant in ipairs(participants) do
        eligible[participant.kind..":"..participant.id] = index
    end
    for _, language in ipairs(Language:ResolutionOrder()) do
        local best, weak, generic
        local available = {}
        -- A filename may also be supplied by another pack in this language.
        -- Share the playback resolver's alias and pack-priority rules, and
        -- inspect each stem only once during this selection.
        local function Available(stem)
            if type(stem) ~= "string" or stem == "" then return nil end
            if available[stem] ~= nil then return available[stem] or nil end
            for _, name in ipairs(ExpandCandidates({stem})) do
                local gendered = self:AddPlayerGenderToFilename(name)
                for _, module in self:GetModules() do
                    if module.METADATA.Language == language then
                        local option = RecordingOption(module, name, gendered, event)
                        if option then available[stem] = option; return option end
                    end
                end
            end
            available[stem] = false
        end
        local function Consider(module, kind, id, stem)
            local index = eligible[kind..":"..id]
            if not index or (best and index >= best) then return end
            local option = Available(stem)
            if not option then return end
            -- A file from a different pack is not proof of that pack's
            -- casting. Retain it as an available, lower-confidence fallback.
            if option.module == module and (option.fileName == stem or
                option.fileName == self:AddPlayerGenderToFilename(stem)) then
                best = index
            elseif not weak or index < weak then
                weak = index
            end
        end
        for _, module in self:GetModules() do
            if module.METADATA.Language == language then
                if module.NativeAudio then
                    local record = Stage(module, line)
                    if record then
                        -- The same first default per speaker as SelectVariant.
                        local seen = {}
                        for _, variant in ipairs(record.variants or {}) do
                            for _, speaker in ipairs(variant.speakers) do
                                local key = speaker.kind..":"..speaker.id
                                if speaker.default and not seen[key] then
                                    seen[key] = true
                                    if speaker.kind == "creature" or speaker.kind == "gameobject" then
                                        Consider(module, speaker.kind, speaker.id, variant.recording)
                                    end
                                end
                            end
                        end
                        generic = generic or Available(record.default)
                    end
                else
                    for _, kind in ipairs({"creature", "gameobject"}) do
                        local lookup = kind == "creature" and module.QuestFileLookupByNPCID
                            or (kind == "gameobject" and module.QuestFileLookupByObjectID)
                        for id, stem in pairs(lookup and lookup[line] or {}) do
                            Consider(module, kind, id, stem)
                        end
                    end
                end
                generic = generic or Available(line) or Available(GreetingOfVoice(line))
            end
        end
        if best then return participants[best] end
        if generic then return participants[1] end
        if weak then return participants[weak] end
    end
    return participants[1]
end

local function PositiveID(value)
    local id = tonumber(value)
    if id and id > 0 and id == math.floor(id) then return id end
end

-- Resolve only the selected participant, not a complete hypothetical
-- narration request for every eligible speaker.
function DataModules:PrepareQuest(request, mode)
    local spec = Stages:ForEvent(request.event)
    local stage = spec and spec.key
    local id = PositiveID(request.questID)
    local faction
    if UnitFactionGroup then
        local ok, value = pcall(UnitFactionGroup, "player")
        if ok then faction = value end
    end
    local candidates = id and stage and Entities:GetSpeakerCandidates(id, stage, faction) or {}
    local participant = self:SelectQuestSpeaker(id, request.event, candidates)
    local kind, speaker
    if participant then
        local types = Enums.GUID
        kind = ({creature=types.Creature, gameobject=types.GameObject, item=types.Item})[participant.kind]
        speaker = participant.id
    elseif id and stage and table.getn(candidates) == 0 then
        -- Legacy giver metadata is only a fallback for incomplete stage
        -- knowledge, never a substitute for an excluded faction participant.
        local excluded = false
        for _, p in ipairs(Entities:GetParticipants(id)) do
            if p.faction and p.faction ~= faction then excluded = true end
        end
        if not excluded then
            kind, speaker = self:GetQuestLogQuestGiverTypeAndID(id)
            speaker = PositiveID(speaker)
            if not speaker then kind = nil end
        end
    end
    request.speakerResolved = true
    request.speakerKind, request.speakerID = kind, speaker
    request.unitGUID, request.npcSex = nil, nil
    request.unitIsObjectOrItem = kind ~= nil and not Enums.GUID:IsCreature(kind)
    if mode == "identity" then return request end
    if mode ~= "availability" then request.name = self:GetObjectName(kind, speaker) or request.title end
    local voiced = self:PrepareSound(request)
    return request, voiced and true or false
end

function DataModules:PrepareSound(soundData)
    -- Spoken > Developer: a quest line answered as one no pack has, before any pack is asked,
    -- so everything that asks here -- autoplay, the Play buttons, the Contribute button --
    -- sees the voice-over missing, as it would be.
    if Debug.IsMockingMissingVoice and Debug:IsMockingMissingVoice()
        and Enums.SoundEvent:IsQuestEvent(soundData.event) then
        return false, "Mock Missing Voice Over is on (Spoken > Developer)"
    end

    local stage=Stages:ForEvent(soundData.event)
    if stage then
        local ref=Stages:Reference(soundData.questID,stage.key)
        soundData.fileName=ref and ref.audioKey
    else
        soundData.fileName = getFileNameForEvent[soundData.event](soundData)
    end

    if soundData.fileName == nil then
        return false, "no file name for it (no quest ID, or a greeting no pack's text matches)"
    end

    -- A quest given by NPCs of different voices is a file per voice: this giver's own first,
    -- then the line's, in each language before the next, so a voice no pack in the player's
    -- language has yet plays the line in that language rather than the voice in another.
    local line = soundData.fileName
    -- One pass per language, preserving sex-specific, speaker-specific,
    -- default and generic ordering across installed packs.
    local function Assignments(module)
        if module.NativeAudio and stage then
            local field, id = GiverLookupKey("QuestFileLookup", soundData.unitGUID,
                soundData.speakerID, soundData.speakerKind)
            local record = Stage(module, line)
            local kind = field == "QuestFileLookupByNPCID" and "creature" or
                (field == "QuestFileLookupByObjectID" and "gameobject")
            local sex = soundData.npcSex
            if kind == "creature" and soundData.speakerKind == nil and not soundData.speakerResolved then
                local _, actual = CreatureSex(soundData)
                sex = actual
            end
            local exact = kind == "creature" and (sex == 2 or sex == 3) and
                SelectVariant(record, kind, id, sex) or nil
            local giver = kind and SelectVariant(record, kind, id) or nil
            return exact, giver, record and record.default
        end
        local record = module.NativeAudio and module.NativeAudio.gossip[line]
        return self:GetFileForSex(soundData, line, module),
            self:GetQuestFileForGiver(soundData, module, line), record and record.default
    end
    local function Candidates(language)
        local exact, giver, defaults, names, seen = {}, {}, {}, {}, {}
        for _, module in self:GetModules() do
            if module.METADATA.Language == language then
                local a, b, c = Assignments(module)
                if a then table.insert(exact, a) end
                if b then table.insert(giver, b) end
                if c then table.insert(defaults, c) end
            end
        end
        local function Add(name)
            if type(name) == "string" and name ~= "" and not seen[name] then
                seen[name] = true
                table.insert(names, name)
            end
        end
        for _, group in ipairs({exact, giver, defaults}) do
            for _, name in ipairs(group) do Add(name) end
        end
        Add(line)
        Add(GreetingOfVoice(line))
        return names
    end
    if self:ResolveSoundFile(soundData, nil, Candidates) then
        return true
    end
    soundData.fileName = line

    -- No pack holds the line - but an easter egg for it ships with the player itself.
    if EasterEggs:Apply(soundData) then
        return true
    end
    return false, format("no pack loaded has %s", tostring(soundData.fileName))
end

--- Find the pack holding `soundData.fileName` and fill in the path, length and language.
--- Split from PrepareSound for a caller that already knows the file it wants rather than
--- the line - Followup.lua, whose packs name a follow-up line's file in FollowupLookup.
--- `instead`, where given, is the file to try in each language when that one is missing there.
---@param soundData SoundData
---@param instead string|nil
---@return boolean found
function DataModules:ResolveSoundFile(soundData, instead, candidatesForLanguage)
    -- Language before priority. A pack that holds the line in the language the player
    -- asked for answers it even if a higher-priority pack holds the same line in another
    -- language; only when no pack in the selected language has it does the fallback
    -- language get a turn, and the packs within each language keep their own priority
    -- order. With only English packs installed -- every install that exists today -- the
    -- English pass is the only one that finds anything, so the result is what it always was.
    --
    -- Gossip falls back like any other line. Its file is named for a hash of the English
    -- text in every language a pack is built in, so the fallback pack holds the same name.
    --
    -- A gossip line may be one moment with lines recorded under other names (GossipAliases:
    -- the same BroadcastText id and voice, minted before anything tied them). Those are asked
    -- after the line's own name, within each language, so a take in the chosen language under
    -- a sibling's name beats the fallback language under the line's own.
    local languages = Language:ResolutionOrder()

    -- Keep playable alternatives in the same language/alias/pack order. Metadata
    -- only tells us where a file *should* be; ClassicAPI is the first authority
    -- that can reject an absent physical MP3. The queue can then try the next
    -- indexed recording without losing the player's requested line.
    local selected, alternatives, seen = nil, {}, {}
    for _, language in ipairs(languages) do
        local names = candidatesForLanguage and candidatesForLanguage(language) or { soundData.fileName, instead }
        for _, wantedFileName in ipairs(ExpandCandidates(names)) do
            local playerGenderedFileName = DataModules:AddPlayerGenderToFilename(wantedFileName)
            for _, module in self:GetModules() do
                local data = module.SoundLengthLookupByFileName
                if (module.NativeAudio or data) and module.METADATA.Language == language then
                    local option = RecordingOption(module, wantedFileName, playerGenderedFileName, soundData.event)
                    if option and not seen[option.filePath] then
                        seen[option.filePath] = true
                        if not selected then selected = option
                        else table.insert(alternatives, option) end
                    end
                end
            end
        end
    end
    if not selected then return false end
    soundData.fileName = selected.fileName
    soundData.filePath = selected.filePath
    soundData.length = selected.length
    soundData.module = selected.module
    soundData.language = selected.language
    soundData.fallbacks = alternatives
    EasterEggs:Apply(soundData)
    return true
end

function DataModules:AddPlayerGenderToFilename(fileName)
    local playerGender = UnitSex("player")

    if playerGender == 2 then     -- male
        return "m-" .. fileName
    elseif playerGender == 3 then -- female
        return "f-" .. fileName
    else                          -- unknown or error
        return fileName
    end
end
