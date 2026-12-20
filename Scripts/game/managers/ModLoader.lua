-- (c) Xrisofor / https://github.com/Xrisofor/SM-RadioMod
-- Some parts were written with assistance from Google Gemini

ModLoader = class()

sm.radioMod = sm.radioMod or {}
sm.radioMod.tracks = sm.radioMod.tracks or {}
sm.radioMod.playlists = sm.radioMod.playlists or {}

local trackOwner = {}
local trackSlot = {}
local playlistOwner = {}

local RESERVED_PLAYLISTS = {
    [ "All Tracks" ] = true,
}

local function isValidModUUID( modUUID )
    return modUUID ~= nil and tostring( modUUID ) ~= ""
end

local function buildTrackKey( name, modUUID )
    if TrackManager and TrackManager.buildTrackKey then
        return TrackManager.buildTrackKey( name, modUUID )
    end
    if modUUID and tostring( modUUID ) ~= "" then
        return tostring( modUUID ) .. name
    end
    return name
end

local function getOwnedPlaylist( modUUID, playlistKey )
    if not isValidModUUID( modUUID ) then
        return nil, "invalid ModUUID"
    end

    local playlist = sm.radioMod.playlists[ playlistKey ]
    if not playlist or playlistOwner[ playlistKey ] ~= modUUID then
        return nil, "playlist \"" .. tostring( playlistKey ) .. "\" is not yours"
    end

    return playlist
end

function ModLoader.registerTrack( modUUID, name, trackInfo )
    if not isValidModUUID( modUUID ) then
        return false, "invalid ModUUID"
    end
    if type( name ) ~= "string" or name == "" then
        return false, "invalid track name"
    end

    local key = buildTrackKey( name, modUUID )
    local owner = trackOwner[ key ]
    if owner and owner ~= modUUID then
        return false, "track \"" .. name .. "\" is already registered by another mod"
    end

    local entry = {
        Name = name,
        ModUUID = modUUID,
        TrackInfo = trackInfo,
    }

    local slot = trackSlot[ key ]
    if owner == modUUID and slot then
        sm.radioMod.tracks[ slot ] = entry
    else
        table.insert( sm.radioMod.tracks, entry )
        trackSlot[ key ] = #sm.radioMod.tracks
        trackOwner[ key ] = modUUID
    end

    return true
end

function ModLoader.unregisterTrack( modUUID, name )
    if not isValidModUUID( modUUID ) then
        return false, "invalid ModUUID"
    end

    local key = buildTrackKey( name, modUUID )
    local owner = trackOwner[ key ]
    if not owner then
        return false, "track \"" .. tostring( name ) .. "\" is not registered"
    end
    if owner ~= modUUID then
        return false, "track \"" .. tostring( name ) .. "\" belongs to another mod"
    end

    local slot = trackSlot[ key ]
    if slot then
        table.remove( sm.radioMod.tracks, slot )
        trackSlot[ key ] = nil

        for otherKey, otherSlot in pairs( trackSlot ) do
            if otherSlot > slot then
                trackSlot[ otherKey ] = otherSlot - 1
            end
        end
    end

    trackOwner[ key ] = nil
    return true
end

function ModLoader.registerPlaylist( modUUID, key, data )
    if not isValidModUUID( modUUID ) then
        return false, "invalid ModUUID"
    end
    if type( key ) ~= "string" or key == "" then
        return false, "invalid playlist key"
    end
    if RESERVED_PLAYLISTS[ key ] then
        return false, "playlist key \"" .. key .. "\" is reserved"
    end

    local owner = playlistOwner[ key ]
    if owner and owner ~= modUUID then
        return false, "playlist \"" .. key .. "\" is already registered by another mod"
    end

    data = data or {}
    sm.radioMod.playlists[ key ] = {
        Tracks = data.Tracks or {},
        Name = data.Name or key,
        Author = data.Author or "Unknown",
        Image = data.Image or "Gui/Icons/default_image.png",
        ModUUID = modUUID,
    }
    playlistOwner[ key ] = modUUID

    return true
end

function ModLoader.unregisterPlaylist( modUUID, key )
    if not isValidModUUID( modUUID ) then
        return false, "invalid ModUUID"
    end
    if RESERVED_PLAYLISTS[ key ] then
        return false, "playlist key \"" .. tostring( key ) .. "\" is reserved"
    end

    local owner = playlistOwner[ key ]
    if not owner then
        return false, "playlist \"" .. tostring( key ) .. "\" is not registered"
    end
    if owner ~= modUUID then
        return false, "playlist \"" .. tostring( key ) .. "\" belongs to another mod"
    end

    sm.radioMod.playlists[ key ] = nil
    playlistOwner[ key ] = nil

    return true
end

function ModLoader.addTrackToPlaylist( modUUID, playlistKey, trackName )
    local playlist, err = getOwnedPlaylist( modUUID, playlistKey )
    if not playlist then
        return false, err
    end

    local trackKey = buildTrackKey( trackName, modUUID )
    if trackOwner[ trackKey ] ~= modUUID then
        return false, "track \"" .. tostring( trackName ) .. "\" is not yours"
    end

    for _, existing in ipairs( playlist.Tracks ) do
        if existing == trackName then
            return true
        end
    end

    table.insert( playlist.Tracks, trackName )
    return true
end

function ModLoader.removeTrackFromPlaylist( modUUID, playlistKey, trackName )
    local playlist, err = getOwnedPlaylist( modUUID, playlistKey )
    if not playlist then
        return false, err
    end

    for i, existing in ipairs( playlist.Tracks ) do
        if existing == trackName then
            table.remove( playlist.Tracks, i )
            return true
        end
    end

    return false, "track \"" .. tostring( trackName ) .. "\" not found in playlist"
end

function ModLoader.registerPlaylistWithTracks( modUUID, key, playlistData, tracks )
    local trackNames = {}

    for _, track in ipairs( tracks or {} ) do
        local ok, err = ModLoader.registerTrack( modUUID, track.Name, track.TrackInfo )
        if ok then
            table.insert( trackNames, track.Name )
        else
            print( "(Custom Radio / Radio Mod) Failed to register track \"" .. tostring( track.Name ) .. "\": " .. tostring( err ) )
        end
    end

    playlistData = playlistData or {}
    playlistData.Tracks = trackNames

    local ok, err = ModLoader.registerPlaylist( modUUID, key, playlistData )
    if not ok then
        print( "(Custom Radio / Radio Mod) Failed to register playlist \"" .. tostring( key ) .. "\": " .. tostring( err ) )
    end

    return ok, err
end

function ModLoader.isTrackOwnedBy( modUUID, name )
    return trackOwner[ buildTrackKey( name, modUUID ) ] == modUUID
end

function ModLoader.isPlaylistOwnedBy( modUUID, key )
    return playlistOwner[ key ] == modUUID
end