# SoftSpoken v0.9.1-beta

> **Development preview — not the published release.** This branch uses one `SoftSpoken/` addon containing Stories, Places and Writings. The [published v0.9.1-beta release](https://github.com/z1xel/SoftSpoken/tree/main) still uses four addon folders. The preview requires a proposed ClassicAPI `ImportSavedVariables` function for first-time migration and unseen characters; that native extension and real-client validation remain release gates. Test only against a disposable client with an independent backup of the entire `WTF` directory. See [development status](docs/CONSOLIDATION_STATUS.md) and [migration validation](docs/UNIFIED_PERSISTENCE.md#d5-client-validation).
*Voiced dialogue, lore, and text for World of Warcraft Vanilla.*

<p align="center">
  <img src="docs/images/softspoken-icon-320.png" width="320" height="320" alt="SoftSpoken icon">
</p>

SoftSpoken brings Azeroth to life through narrated quests, NPC conversations, books, and exploration, alongside an in-game Compendium for revisiting the world you've discovered.

The project is primarily developed for **Turtle WoW** successors and related Vanilla-based experiences, such as **OctoWoW**.

Considerable effort has gone into making SoftSpoken feel at home in the original game. Its interface draws extensively from Blizzard's own artwork and design conventions, with the aim of making its additions feel like a natural extension of Vanilla's own UI.

SoftSpoken is an ongoing effort to bring [Spoken](https://github.com/rusty-key/spoken-wow) to the original World of Warcraft 1.12 client, making use of the capabilities provided by ClassicAPI and other client extensions where appropriate. This is less a straightforward compatibility patch than an extensive reworking of Spoken, rebuilding and adapting its components to the capabilities and limitations of the original Vanilla client.

Whether you're already familiar with the projects SoftSpoken builds upon, or are encountering them for the first time, the following overview introduces its capabilities.

## How SoftSpoken Works

SoftSpoken is a single installable addon with a shared narration player and audio system that its internal feature modules use for playback. It also hosts the underlying framework of the **Compendium**, a unified interface for browsing the game's narrated content.

<img src="docs/images/PLAYER_NEW%20%281%29.png" alt="SoftSpoken narration player displaying voiced dialogue in the game world" />

There are currently three specialized modules, with at least one more planned:

- **[SoftSpoken Stories](#stories)** — Handles the narration of quests and NPC conversations, keeping a record of quests you've undertaken and their associated dialogue, from acceptance to completion.

- **[SoftSpoken Places](#places)** — Provides narrated lore for Azeroth's zones and subzones as you explore, tracking the places you've discovered and integrating with the World Map.

- **[SoftSpoken Writings](#writings)** — Narrates books, letters, notes, and other readable objects encountered throughout the world, maintaining a record of your discoveries and reading history.

Modules can be enabled or disabled individually in settings without reloading. By default, disabled modules silently retain discovery progress; the **Silent discovery** settings let you opt out for each module. Gossip remains an independent narration switch. Voice packs are still separate addons.

### The Compendium

<img src="docs/images/COMPENDIUM_NEW%20%281%29.png" alt="Azeroth's Compendium showing its catalog of discovered narrated lore" />

Each module has a dedicated tab within the Compendium, containing a catalogue of its respective entries.

By default, the Compendium follows a **discovery-based approach**, intended to complement exploration and preserve the experience of a blind playthrough. Content is progressively unlocked through your adventures:

- **Stories:** Quests are recorded as they're accepted, with completion dialogue becoming available once the quest has been completed.
- **Places:** Lore is unlocked as you encounter and discover locations throughout Azeroth.
- **Writings:** Books and other readable objects are unlocked as you discover and inspect them.

Undiscovered entries remain locked, allowing the Compendium to grow alongside your character's journey rather than reveal everything from the outset.

However, this behavior is entirely optional. Players who prefer to explore the lore without these restrictions can unlock undiscovered entries, effectively turning the Compendium into a more traditional **encyclopedia of Azeroth**.

## Stories

SoftSpoken Stories provides narration for quests and NPC gossip throughout the game. Narration can play automatically as you interact with NPCs, with configurable behavior for greetings, conversations, and quest dialogue.

Within the Compendium, Stories maintains a record of the quests you've encountered, organizing them by location and quest chain. Quests completed before installing SoftSpoken are also recognized, allowing your past adventures to be reflected in the Compendium. Entries contain the associated dialogue and available recordings, accompanied by portraits of the characters involved.

<img src="docs/images/STORIES_NEW%20%281%29.png" alt="Stories module showing quest dialogue within Azeroth's Compendium" />

## Places

SoftSpoken Places brings narrated lore to the world's zones and subzones, providing historical background and descriptions of the locations you encounter throughout your travels. Narration can be triggered automatically as you discover new areas or played manually through the Compendium.

Places also integrates directly with the in-game World Map, providing access to its lore without having to leave the map interface.

<img src="docs/images/screenshots/places.webp" alt="Places module displaying narrated lore for a discovered location" />

The World Map can also display lore for a selected location:

<img src="docs/images/MAP_NEW%20%281%29.png" alt="World Map displaying the narrated Starbreeze Village zone lore panel" />

Discovering new areas can trigger a narration notification in the game world:

<img src="docs/images/DISCOVERY_NEW%20%281%29.png" alt="Discovery notification displaying narrated lore for Deathknell" />

## Writings

SoftSpoken Writings provides narration for supported books, letters, scrolls, notes, and other readable objects encountered during your adventures.

When reading an object in the world, narration follows the page currently being viewed. When revisiting it through the Compendium, playback can continue through the entire work.

<img src="docs/images/WRITINGS_NEW%20%281%29.png" alt="Writings module narrating an in-game book as it is read" />

## Requirements

SoftSpoken is designed for World of Warcraft 1.12 clients, primarily OctoWoW and related Vanilla-based environments.

**The latest [ClassicAPI](https://github.com/brues-code/ClassicAPI) is a mandatory dependency.** This development branch requires the native quest-dialogue, quest lifecycle, creature appearance and duration-bar APIs. Startup checks the required capabilities before initializing or migrating any controllers and refuses to run if they are missing. A build predating `C_QuestLog.GetQuestDialogInfo()` is not supported.

### OctoWoW Users

SoftSpoken needs **ClassicAPI** to be loaded by the game client, not simply present as an addon in `Interface\AddOns`.

The OctoWoW launcher includes ClassicAPI under the **Mods** tab, but its bundled version may be outdated. Older versions can cause crashes or compatibility issues.

**Use the [latest official ClassicAPI release](https://github.com/brues-code/ClassicAPI/releases/latest)**. For this development branch, if the required APIs have not yet reached that release, a compatible newer development build is necessary.

#### Updating ClassicAPI in OctoWoW

1. Open the OctoWoW launcher, go to **Mods**, and **uncheck the built-in ClassicAPI** option.
2. Download `ClassicAPI.dll` from the [latest ClassicAPI release](https://github.com/brues-code/ClassicAPI/releases/latest). It is a DLL file; no extraction is needed if you download it directly.
3. Rename the file to something recognizable, such as `NewClassicAPI.dll` (keep the `.dll` extension), and put it in the main OctoWoW folder alongside `WoW.exe`.
4. In the launcher's **Mods** tab, scroll to **Your DLL Mods**, choose **Add DLL**, and select your downloaded DLL.
5. Enable the new DLL in the launcher, then start the game normally.

<p align="center">
  <img src="docs/images/image(20261108-055622).png" width="600" alt="Annotated OctoWoW launcher Mods tab showing how to disable the built-in ClassicAPI, add a replacement DLL, and enable it" />
</p>

**Do not enable two versions of ClassicAPI at once.** Leave the built-in ClassicAPI unchecked while using your manually installed copy.

You can find the source code and releases in the [ClassicAPI repository](https://github.com/brues-code/ClassicAPI).

## Installation

### Published release

For regular play, download [SoftSpoken-v0.9.1-beta.zip](https://github.com/z1xel/SoftSpoken/releases/download/v0.9.1-beta/SoftSpoken-v0.9.1-beta.zip) and follow the [released installation instructions](https://github.com/z1xel/SoftSpoken/blob/main/README.md#installation). The previous [SoftSpoken-v0.8.1-beta.zip](https://github.com/z1xel/SoftSpoken/releases/download/v0.8.1-beta/SoftSpoken-v0.8.1-beta.zip) remains available.

### Development preview (single addon)

**Do not upgrade your only live installation to this branch.** The native import extension is required before a first-time or unseen-character login can complete safely.

1. Close the client. Make a separate test installation and back up its entire `WTF` directory outside the game.
2. Enable a ClassicAPI build implementing the [migration contract](docs/UNIFIED_PERSISTENCE.md#d4-implementation-contract).
3. Remove the four old SoftSpoken addon folders from the test installation: `SoftSpoken`, `SoftSpoken_Stories`, `SoftSpoken_Places`, and `SoftSpoken_Writings`. Do not delete SavedVariables or independent voice packs.
4. Copy the unified `SoftSpoken/` directory from this branch or its Actions preview artifact into `Interface\AddOns`.

   ```text
   Interface/
   └── AddOns/
       └── SoftSpoken/
   ```
5. Enable **Load out of date AddOns** and SoftSpoken in the character-selection AddOns menu. Enable any desired voice packs separately. Follow the [client validation checklist](docs/UNIFIED_PERSISTENCE.md#d5-client-validation).

Use `/softspoken` to open settings or `/compendium` to open Azeroth's Compendium. The Compendium also has a default keybinding of **J**, provided that key was not already assigned to another action.

**Voice packs are installed separately** as described below.

### OctoWoW Launcher Compatibility

The OctoWoW launcher may not recognize manually installed copies of SoftSpoken correctly. As a result, it may display SoftSpoken as missing or report missing dependencies for SoftSpoken Stories, Places, or Writings.

**These warnings do not necessarily indicate a broken installation.**

<p align="center">
  <img src="https://github.com/user-attachments/assets/81aab28c-1564-43d1-839c-d13042726086" width="600" alt="OctoWoW launcher displaying misleading SoftSpoken dependency warnings" />
</p>

If chat commands work and the addon functions normally, the launcher's dependency warnings can be safely ignored.

### Voice Packs

SoftSpoken's narration is provided through separately installed voice packs, which its modules automatically recognize and play.

This allows different voice packs to be installed, combined, or updated independently of SoftSpoken itself.

To enable narration, install compatible voice packs for whichever modules you intend to use.

| Module | Voice pack |
|---|---|
| **Stories** | [Spoken Quests Audio: All](https://github.com/rusty-key/spoken-wow/releases/tag/quests-audio/v2.4.0) — quests and NPC gossip |
| **Places** | [Spoken Zones Audio — Vanilla 1.12](https://github.com/z1xel/SoftSpoken/releases/download/audio-vanilla-112-v1/SpokenZonesAudio-2.0.1-1.12.zip) — zones and subzones |
| **Writings** | [Spoken Books Audio — Vanilla 1.12](https://github.com/z1xel/SoftSpoken/releases/download/audio-vanilla-112-v1/SpokenBooksAudio-2.1.2-1.12.zip) — books and other readable objects |

These voice packs originate from [Spoken](https://github.com/rusty-key/spoken-wow) by Rusty Key. The **Places** and **Writings** downloads above are [Vanilla 1.12-compatible repacks](https://github.com/z1xel/SoftSpoken/releases/tag/audio-vanilla-112-v1) of the [original Zones](https://github.com/rusty-key/spoken-wow/releases/tag/zones-audio/v2.0.1) and [Books](https://github.com/rusty-key/spoken-wow/releases/tag/books-audio/v2.1.2) releases. Only the addon manifests (`.toc` files) were adjusted; the recordings are unchanged.

**Installing voice packs:** Download the packs you want and extract them directly into `Interface\AddOns`, alongside the single SoftSpoken addon (or the four folders in the published release).

**Important:** The `SpokenQuestsAudioAll` download contains four separate voicepack folders. Place those folders directly inside `Interface\AddOns`—**not** inside an extra `SpokenQuestsAudioAll` folder.

For example, a development-preview installation with all the optional voice packs might look like this:

```text
Interface/
└── AddOns/
    ├── SoftSpoken/
    │
    ├── SpokenQuestsAudioAlliance/
    ├── SpokenQuestsAudioHorde/
    ├── SpokenQuestsAudioShared/
    ├── SpokenQuestsAudioGossip/
    │
    ├── SpokenZonesAudio/
    ├── SpokenBooksAudio/
    │
    ├── AI_VoiceOverData_Turtle/
    └── SSS_VOFallback/
```

You only need to install the voice packs you intend to use. Each installed pack should have its own folder directly under `AddOns`.

After login, open `/softspoken` and check the **Voice Packs** section of each module to confirm it detected your installation.

### Additional Quest Audio

A substantial amount of Turtle WoW's custom quest and NPC dialogue has been voiced through the AI VoiceOver project. **SoftSpoken Stories supports these recordings directly**, without requiring the original AI VoiceOver addon or manual configuration.

I've also prepared **SSS_VOFallback** (SoftSpoken Stories VoiceOver Fallback), a supplementary pack containing Vanilla quest and gossip recordings not already covered by Spoken.

| Voice pack | Description | Download |
|---|---|---|
| **Turtle WoW VoiceOver** | AI-generated narration for Turtle WoW's custom quests and NPC dialogue. | [Download Turtle WoW Voice Data](https://github.com/lightbladeninja/wow-voiceover/releases/download/v1.5.0/AI_VoiceOverData_Turtle.zip) |
| **SSS_VOFallback** | Additional Vanilla and VanillaExtra recordings that fill gaps in Spoken's quest and gossip coverage. | [SSS_VOFallback Pack](https://github.com/z1xel/SoftSpoken/releases/download/v0.8.0-beta.1/SSS_VOFallback.zip) |

**Installation:** Place the `AI_VoiceOverData_Turtle` and/or `SSS_VOFallback` folders directly inside `Interface\AddOns`, alongside the single SoftSpoken addon (or the four folders in the published release).

When multiple packs contain the same recording, SoftSpoken automatically prioritizes **Spoken → SSS_VOFallback → Turtle WoW**, without requiring manual edits to audio priorities.

## Troubleshooting

### SoftSpoken Doesn't Load or Its Commands Don't Work

First, verify that ClassicAPI is enabled in the OctoWoW launcher's **Mods** tab, then restart the game client completely.

Next, confirm that SoftSpoken and its three modules are enabled in the in-game AddOns menu.

Common symptoms of missing or inactive ClassicAPI include:

- The SoftSpoken minimap button does not appear.
- `/softspoken` and `/compendium` do not respond.
- Narration and other addon features fail to initialize.
- Lua errors appear during gameplay.

### WoW Crashes When Loading a Character

If you encounter **WoW Error #132** while logging in, check which version of ClassicAPI is active. Some crashes with older OctoWoW launcher builds have been resolved by [updating ClassicAPI](#updating-classicapi-in-octowow).

An update will not necessarily fix every Error #132. If the game still crashes, try disabling unrelated addons to rule out a conflict and include the most recent crash report when asking for help.

### The Interface Works, but No Audio Plays

Verify that the appropriate voice packs are installed in their own folders directly under `Interface\AddOns`. SoftSpoken's interface and narration system are separate from the audio files themselves. Keep **Load out of date AddOns** enabled at character selection.

Open `/softspoken` and check each module's **Voice Packs** section. For **Stories**, confirm that the desired packs are enabled **within SoftSpoken** and check their **Loaded** status or any reported load errors. Stories manages loading compatible selected packs; disabling an already-loaded Stories pack requires a UI reload.

For **Places** and **Writings**, check that the corresponding voice-pack addons are enabled at character selection. If a pack does not appear in Settings at all, double-check its folder layout and installation instructions in [Voice Packs](#voice-packs).

If Stories still fails to play recordings, open its diagnostics and include the affected pack names and load errors when [reporting an issue](https://github.com/z1xel/SoftSpoken/issues).

### Still Having Trouble?

Bug reports, compatibility issues, and suggestions are always welcome!

You can report problems through [GitHub Issues](https://github.com/z1xel/SoftSpoken/issues) or ask for help in the [OctoWoW Discord thread](https://discord.com/channels/1547014756463026197/1565378252959129600).

## Development and Feedback

SoftSpoken is currently in beta and under active development. Some features may be incomplete, and bugs are to be expected.

For the time being, development remains maintainer-led, and external pull requests are not being accepted. However, I plan to open contributions in the future, with technical documentation to be published in the coming months to help others understand the codebase.

## Support SoftSpoken

SoftSpoken is a free project, but developing and maintaining it takes a considerable amount of time and effort.

If you'd like to support my work, consider [buying me a coffee](https://buymeacoffee.com/zaxl).

## Credits and licensing

**SoftSpoken is developed and maintained by [z1xel](https://github.com/z1xel).** It builds upon [Spoken](https://github.com/rusty-key/spoken-wow) by Rusty Key.

For licensing information and third-party acknowledgments, see [LICENSE](LICENSE) and [THIRD_PARTY.md](THIRD_PARTY.md).
