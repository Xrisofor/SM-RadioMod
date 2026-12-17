# Custom Radio

[>> Русская версия <<](README-RU.md)

<div align="center">
    <img src="https://github.com/Xrisofor/SM-RadioMod/blob/main/preview.jpg?raw=true" />
</div>

**Custom Radio** - the same familiar Scrap Mechanic radio, rebuilt with support for your own custom tracks, wireless FM broadcasting, multi-speaker setups, subtitles, and full Lua control.

---

## How to get it in Survival mode?

To use Custom Radio in Survival mode, craft all mod items at the Craft Bot in one of the following custom games:

- [Modded Craftbot Recipes](https://steamcommunity.com/sharedfiles/filedetails/?id=2816900681) - all mod items can be crafted at the Craft Bot.
- [Fant Mod 3 Custom Gamemode](https://steamcommunity.com/sharedfiles/filedetails/?id=3772903275) - all mod items can be crafted at the Craft Bot.
- [FreeBuild Survival](https://steamcommunity.com/sharedfiles/filedetails/?id=3774231932) - all mod items can be crafted at the Craft Bot.

Can't find them? Make sure one of the custom games listed above is installed, and that Custom Radio is enabled in the mod list together with [Mod Database](https://steamcommunity.com/workshop/filedetails/?id=2504530003).

---

## What's Inside

- **Custom Radio** - your personal media center that plays both vanilla tracks and your own custom audio files.
- **Mini Custom Radio** - a compact version of the receiver with full functionality that easily fits inside any vehicle cabin.
- **Custom Synth** - a synthesizer-style radio receiver for playing tracks.
- **Portable Radio** - a handheld device that lets you listen to music on the go.
- **Radio Speaker** - an auxiliary speaker for broadcasting audio to remote parts of your builds or vehicles.
- **Custom Dekotora LED Horn** - an LED horn speaker that blasts music from a connected radio instead of honking.
- **Radio Remote Control** - a tool for remotely switching tracks and opening the radio UI on a linked receiver.
- **Custom Reflector Antenna** - connects to a radio receiver and broadcasts or receives music over a frequency from 0 to 255.
- **Custom Satellite Reflector Dish** - a rooftop satellite dish antenna with the same wireless FM functionality.

---

## Key Features

- **Clean Audio Integration** - playback runs natively through *FMOD Studio* without replacing any vanilla Scrap Mechanic files. No third-party DLL injectors or external audio extensions are required.
- **Subtitles & Text Signs** - supports track lyrics and subtitles (`.json` / `.srt`) both in the in-game subtitle overlay and on connected vanilla **Text Signs** (Small, Large, and Extra Large).
- **Wireless FM Network** - tune antennas, satellite dishes, and radio receivers to any of the 256 frequencies (`0`–`255`) to broadcast music wirelessly between builds and vehicles.
- **Multi-Speaker Systems (Multiroom)** - connect up to 15 external speakers or LED horns to a single radio. They stay in sync with the main device's track, volume, and playback speed (pitch).
- **Full Playback Control** - an intuitive GUI with volume control, playback speed (pitch), timeline seeking, shuffle, and three repeat modes (`none`, `track`, `playlist`).
- **Logic System Integration** - supports standard Scrap Mechanic logic inputs via triggers, sensors, buttons, timers, and driver seats.
- **Custom Music Addons** - expand your library with standalone music packs from other creators without conflicts or manual config editing.

---

## SComputers API

Connect any radio receiver to a computer from [SComputers](https://steamcommunity.com/sharedfiles/filedetails/?id=2949350596) (component type: `customRadio`) to control playback and read its state from Lua:

- **State & Metadata**
  - `getState()` - returns the full receiver state table (including `position` and `duration`).
  - `isPlaying()`, `getTrack()`, `getPosition()`, `getDuration()`
  - `getTrackInfo( trackName )` - returns track metadata (defaults to the current track if omitted).
  - `getTracks( playlistKey )`, `getPlaylist()`, `getPlaylists()`, `getPlaylistInfo( playlistKey )`
  - `getRepeatMode()`, `getShuffle()`, `getFmMode()`, `getFmFrequency()`
  - `getChildrenCount()`, `getMaxChildren()`
- **Playback & Seeking**
  - `play()`, `stop()`, `toggle()`, `next()`, `back()`
  - `random( autoPlay )`, `setTrack( trackKey, autoPlay )`, `playTrack( trackKey )`, `seek( positionMs )`
- **Playlists & Modes**
  - `setPlaylist( playlistKey )`, `setShuffle( bool )`, `toggleShuffle()`
  - `setRepeatMode( mode )` - accepts `0` / `1` / `2` or `"none"` / `"track"` / `"playlist"`.
  - `cycleRepeatMode()`
- **FM Radio**
  - `setFmMode( bool )`, `setFmFrequency( freq )` (`0`–`255` or `nil`).

---

## Adding Custom Music

Want to listen to your own tracks in-game? You can package them into an independent addon mod in just a few lines of Lua using the [SM-RadioMod-Example](https://github.com/Xrisofor/SM-RadioMod-Example) template.

A step-by-step guide with code examples and FMOD setup instructions is available on the [official project Wiki on GitHub](https://github.com/Xrisofor/SM-RadioMod/wiki).

> **Note:** For your tracks to appear on radio receivers, your custom music addon must be enabled in your world's mod list.
