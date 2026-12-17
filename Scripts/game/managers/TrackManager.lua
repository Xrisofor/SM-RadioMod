TrackManager = class()

REPEAT_NONE = 0
REPEAT_TRACK = 1
REPEAT_PLAYLIST = 2

local SETTING_FIELD = {
    track = "sv_audioName",
    play_state = "sv_playState",
    play_speed = "sv_playSpeed",
    playlist = "sv_playlist",
    repeat_mode = "sv_repeatMode",
    shuffle = "sv_shuffle",
    fm_mode = "sv_fmMode",
    fm_frequency = "sv_fmFrequency"
}

function TrackManager.buildTrackInfo( source, key, fallbackName, modUUID )
    return {
        Key = key,
        Name = source.Name or fallbackName,
        Author = source.Author or "Unknown",
        Image = source.Image or "Gui/Icons/default_image.png",
        Duration = source.Duration or 0,
        Subtitles = source.Subtitles or source.Srt,
        ModUUID = modUUID
    }
end

local function addTrack( object, key, record )
    if object.trackIndex[ key ] then
        return
    end

    record = record or {
        Key = key,
        Name = key,
        Author = "Unknown",
        Image = "Gui/Icons/default_image.png",
        Duration = 0
    }

    table.insert( object.tracks, record )
    object.trackIndex[ key ] = #object.tracks
end

function TrackManager.sv_onCreate( self )
    TrackManager.loadCustomMusicTracks( self )

    self.storageSave = ( self.storage and self.storage:load() ) or {}

    local defaults = {
        track = nil,
        play_state = false,
        play_speed = 1,
        playlist = "All Tracks",
        repeat_mode = REPEAT_NONE,
        shuffle = false,
        fm_mode = false,
        fm_frequency = nil,
        track_position = 0
    }
    for k, v in pairs( defaults ) do
        if self.storageSave[ k ] == nil then
            self.storageSave[ k ] = v
        end
    end

    self.sv_audioName = self.storageSave.track
    self.sv_playState = self.storageSave.play_state
    self.sv_playSpeed = self.storageSave.play_speed
    self.sv_playlist = self.storageSave.playlist
    self.sv_repeatMode = self.storageSave.repeat_mode
    self.sv_shuffle = self.storageSave.shuffle
    self.sv_fmMode = self.storageSave.fm_mode
    self.sv_fmFrequency = self.storageSave.fm_frequency
    self.sv_trackPosition = self.storageSave.track_position or 0
end

function TrackManager.sv_onSave( self )
    if not self.storage or not self.storageSave then
        return
    end

    self.storageSave.track = self.sv_audioName
    self.storageSave.play_state = self.sv_playState
    self.storageSave.play_speed = self.sv_playSpeed
    self.storageSave.playlist = self.sv_playlist
    self.storageSave.repeat_mode = self.sv_repeatMode
    self.storageSave.shuffle = self.sv_shuffle
    self.storageSave.fm_mode = self.sv_fmMode
    self.storageSave.fm_frequency = self.sv_fmFrequency
    self.storageSave.track_position = math.floor( self.sv_trackPosition or 0 )

    self.storage:save( self.storageSave )
end

function TrackManager.sv_onFixedUpdate( self, dt )
    dt = dt or ( 1 / 40 )

    local active = true
    if self.interactable and sm.exists( self.interactable ) then
        local parent = self.interactable:getSingleParent()
        if parent then
            local shape = parent:getShape()
            if shape and shape.uuid == PARENT_GATE_UUID then
                active = parent.active
            else
                active = ( parent:getType() == "scripted" ) and true or parent.active
            end
        end
    end

    if active and self.sv_playState and not self.sv_fmMode and self.sv_audioName and self.sv_audioName ~= "" then
        local speed = ( self.sv_playSpeed and self.sv_playSpeed > 0 ) and self.sv_playSpeed or 1
        self.sv_trackPosition = ( self.sv_trackPosition or 0 ) + dt * 1000 * speed

        local info = TrackManager.getTrackInfo( self, self.sv_audioName )
        local duration = info.Duration or 0
        if duration > 0 and self.sv_trackPosition > duration then
            self.sv_trackPosition = duration
        end
    end
end

function TrackManager.sv_updateSetting( self, key, value, clientFn )
    if not self.storageSave then
        return
    end
    if self.storageSave[ key ] ~= value then
        self.storageSave[ key ] = value
        self[ SETTING_FIELD[ key ] or ( "sv_" .. key ) ] = value
        if self.storage then
            self.storage:save( self.storageSave )
        end
        self.network:sendToClients( clientFn, value )
    end
end

function TrackManager.sv_changeTrack( self, trackKey )
    if self.sv_audioName ~= trackKey then
        self.sv_trackPosition = 0
        if self.storageSave then
            self.storageSave.track_position = 0
        end
    end
    TrackManager.sv_updateSetting( self, "track", trackKey, "cl_changeTrack" )
end

function TrackManager.sv_changePlayState( self, state )
    if self.storageSave then
        self.storageSave.track_position = math.floor( self.sv_trackPosition or 0 )
    end
    TrackManager.sv_updateSetting( self, "play_state", state and true or false, "cl_changePlayState" )
end

function TrackManager.sv_changePlaylist( self, playlistKey )
    TrackManager.sv_updateSetting( self, "playlist", playlistKey, "cl_changePlaylist" )
end

function TrackManager.sv_changeFmMode( self, state )
    TrackManager.sv_updateSetting( self, "fm_mode", state and true or false, "cl_changeFmMode" )
end

function TrackManager.sv_changeFmFrequency( self, freq )
    TrackManager.sv_updateSetting( self, "fm_frequency", freq, "cl_changeFmFrequency" )
end

function TrackManager.sv_getRadioInfo( self, player )
    self.network:sendToClient( player, "cl_updateRadioInfo", {
        track = self.sv_audioName,
        playState = self.sv_playState,
        playSpeed = self.sv_playSpeed,
        playlist = self.sv_playlist,
        repeatMode = self.sv_repeatMode,
        shuffle = self.sv_shuffle,
        fmMode = self.sv_fmMode,
        fmFrequency = self.sv_fmFrequency,
        position = self.sv_trackPosition or 0
    } )
end

function TrackManager.cl_onCreate( self )
    self.cl_currentAudio = nil
    self.cl_playState = false
    self.cl_playSpeed = 1
    self.cl_currentPlaylist = "All Tracks"
    self.cl_repeatMode = REPEAT_NONE
    self.cl_shuffle = false
    self.cl_shuffleQueue = {}
    self.cl_volume = 1.0
    self.cl_lastNonZeroVolume = 1.0
    self.cl_isMuted = false
    self.cl_subtitlesEnabled = false
    self.cl_parsedSubtitles = {}
    self.cl_lastSubtitleText = nil
    self.cl_trackPosition = 0
    self.cl_trackDuration = 0
    self.cl_elapsedTime = 0
    self.cl_trackStartClock = 0
    self.cl_trackStartRetries = 0
    self.cl_pendingRadioInfo = nil

    if not self.tracks then
        TrackManager.loadCustomMusicTracks( self )
    end
end

function TrackManager.applyRadioInfo( self, data, onGuiRefresh )
    self.cl_currentPlaylist = ( data.playlist and data.playlist ~= "" ) and data.playlist or "All Tracks"
    self.cl_playSpeed = data.playSpeed or 1

    TrackManager.setRepeatMode( self, data.repeatMode or REPEAT_NONE )
    TrackManager.setShuffle( self, data.shuffle or false, TrackManager.getPlaylistTracks( self, self.cl_currentPlaylist ) )

    if data.track and data.track ~= "" then
        TrackManager.changeTrack( self, data.track )
    end

    TrackManager.seekTo( self, data.position or 0 )

    self.cl_fmEnabled = data.fmMode and true or false
    self.cl_fmFrequency = data.fmFrequency
    self.cl_playState = data.playState and true or false

    if self.cl_fmEnabled then
        TrackManager.destroyEffect( self )
    elseif not ( self.interactable and self.interactable:getSingleParent() ) then
        TrackManager.updateAudioEffect( self, self.cl_playState )
    end

    if onGuiRefresh then
        onGuiRefresh()
    end
end

function TrackManager.loadCustomMusicTracks( object )
    object.tracks = {}
    object.trackIndex = {}

    local function loadTracks( filePath )
        if not sm.json.fileExists( filePath ) then
            print( "(Custom Radio / Radio Mod) File not found: " .. filePath )
            return
        end

        local success, data = pcall( sm.json.open, filePath )
        if not success or type( data ) ~= "table" then
            print( "(Custom Radio / Radio Mod) Failed to parse file (invalid format): " .. filePath )
            return
        end

        local isEffectSet = false
        for k, _ in pairs( data ) do
            if type( k ) == "string" then
                isEffectSet = true
            end
            break
        end

        if isEffectSet then
            for name, effect in pairs( data ) do
                if type( name ) == "string" and name:gsub( ":", "" ) == name and type( effect ) == "table" and effect.radioMod then
                    local record = TrackManager.buildTrackInfo( effect.radioMod, name, name )
                    addTrack( object, name, record )
                end
            end
        else
            for _, file in ipairs( data ) do
                local fullPath = "$CONTENT_DATA/Effects/Database/EffectSets/" .. file
                if sm.json.fileExists( fullPath ) then
                    local success2, effects = pcall( sm.json.open, fullPath )
                    if success2 and type( effects ) == "table" then
                        for name, effect in pairs( effects ) do
                            if type( name ) == "string" and name:gsub( ":", "" ) == name and type( effect ) == "table" and effect.radioMod then
                                local record = TrackManager.buildTrackInfo( effect.radioMod, name, name )
                                addTrack( object, name, record )
                            end
                        end
                    else
                        print( "(Custom Radio / Radio Mod) Failed to load effects from: " .. fullPath )
                    end
                else
                    print( "(Custom Radio / Radio Mod) File not found: " .. fullPath )
                end
            end
        end
    end

    loadTracks( "$CONTENT_DATA/Effects/Database/EffectSets/game.effectset" )
    loadTracks( "$CONTENT_DATA/Effects/Database/EffectSets/events.effectset" )
    loadTracks( "$CONTENT_DATA/Effects/Database/EffectSets/custom_events.effectset" )

    table.sort( object.tracks, function( a, b ) return a.Key < b.Key end )
    for i, t in ipairs( object.tracks ) do
        object.trackIndex[ t.Key ] = i
    end

    TrackManager.loadPlaylists( object )
    TrackManager.initCustomTracks( object )
end

function TrackManager.extractPlaylistData( raw )
    if type( raw ) ~= "table" then
        return nil, nil
    end

    if type( raw.Tracks ) == "table" then
        local tracks = {}
        for _, trackName in ipairs( raw.Tracks ) do
            if type( trackName ) == "string" then
                table.insert( tracks, trackName )
            end
        end
        local info = {
            Name = raw.Name,
            Author = raw.Author,
            Image = raw.Image,
            ModUUID = raw.ModUUID
        }
        return tracks, info
    end

    local tracks = {}
    for _, trackName in ipairs( raw ) do
        if type( trackName ) == "string" then
            table.insert( tracks, trackName )
        end
    end
    return tracks, nil
end

function TrackManager.formatTime( ms )
    ms = tonumber( ms ) or 0
    if ms < 0 then
        ms = 0
    end

    local totalSeconds = math.floor( ms / 1000 )
    local minutes = math.floor( totalSeconds / 60 )
    local seconds = totalSeconds % 60

    return string.format( "%d:%02d", minutes, seconds )
end

function TrackManager.buildTrackKey( name, modUUID )
    if modUUID and tostring( modUUID ) ~= "" then
        return tostring( modUUID ) .. name
    end
    return name
end

function TrackManager.getPlaylistInfo( object, playlistKey )
    local idx = object.playlistIndex and playlistKey and object.playlistIndex[ playlistKey ]
    local playlist = idx and object.playlists[ idx ]
    return playlist or {
        Key = playlistKey,
        Name = playlistKey or "Unknown",
        Author = "",
        Image = "Gui/Icons/default_image.png",
        Tracks = {}
    }
end

local function getOrCreatePlaylist( object, key, defaults )
    local idx = object.playlistIndex[ key ]

    if idx then
        return object.playlists[ idx ], false
    end

    table.insert( object.playlists, defaults )
    object.playlistIndex[ key ] = #object.playlists

    return defaults, true
end

function TrackManager.initCustomTracks( object )
    print( "(Custom Radio / Radio Mod) Loading tracks from registered mods" )

    sm.radioMod = sm.radioMod or {}
    sm.radioMod.tracks = sm.radioMod.tracks or {}
    sm.radioMod.playlists = sm.radioMod.playlists or {}

    for _, entry in ipairs( sm.radioMod.tracks ) do
        local name = entry.Name
        local trackInfo = entry.TrackInfo
        local modUUID = entry.ModUUID

        if type( name ) == "string" and name:gsub( ":", "" ) == name then
            local key = TrackManager.buildTrackKey( name, modUUID )
            local record = trackInfo and TrackManager.buildTrackInfo( trackInfo, key, name, modUUID )
            addTrack( object, key, record )
        end
    end

    for playlistName, rawEntry in pairs( sm.radioMod.playlists ) do
        if type( playlistName ) == "string" and type( rawEntry ) == "table" then
            local rawTracks, info = TrackManager.extractPlaylistData( rawEntry )

            if rawTracks and #rawTracks > 0 then
                local playlistModUUID = info and info.ModUUID
                local tracks = {}
                for _, t in ipairs( rawTracks ) do
                    table.insert( tracks, TrackManager.buildTrackKey( t, playlistModUUID ) )
                end

                local playlist, isNew = getOrCreatePlaylist( object, playlistName, {
                    Key = playlistName,
                    Name = ( info and info.Name ) or playlistName,
                    Author = ( info and info.Author ) or "Unknown",
                    Image = ( info and info.Image ) or "Gui/Icons/default_image.png",
                    ModUUID = info and info.ModUUID,
                    Tracks = tracks
                } )
                if not isNew then
                    for _, t in ipairs( tracks ) do
                        table.insert( playlist.Tracks, t )
                    end
                end

                local allTracks = TrackManager.getPlaylistInfo( object, "All Tracks" ).Tracks
                for _, t in ipairs( tracks ) do
                    local found = false
                    for _, existing in ipairs( allTracks ) do
                        if existing == t then
                            found = true
                            break
                        end
                    end
                    if not found then
                        table.insert( allTracks, t )
                    end
                end
            end
        end
    end
end

function TrackManager._loadPlaylistFile( object, filePath )
    local success, data = pcall( sm.json.open, filePath )
    if not success or type( data ) ~= "table" then
        print( "(Custom Radio / Radio Mod) Failed to load playlists from: " .. filePath )
        return
    end

    for playlistName, rawEntry in pairs( data ) do
        if type( playlistName ) == "string" and type( rawEntry ) == "table" then
            local rawTracks, info = TrackManager.extractPlaylistData( rawEntry )

            if rawTracks and #rawTracks > 0 then
                local playlistModUUID = info and info.ModUUID
                local tracks = {}
                for _, t in ipairs( rawTracks ) do
                    table.insert( tracks, TrackManager.buildTrackKey( t, playlistModUUID ) )
                end

                local playlist, isNew = getOrCreatePlaylist( object, playlistName, {
                    Key = playlistName,
                    Name = ( info and info.Name ) or playlistName,
                    Author = ( info and info.Author ) or "Unknown",
                    Image = ( info and info.Image ) or "Gui/Icons/default_image.png",
                    ModUUID = info and info.ModUUID,
                    Tracks = tracks
                } )
                if isNew then
                    print( "(Custom Radio / Radio Mod) Loaded playlist \"" .. playlistName .. "\" (" .. #tracks .. " tracks) from " .. filePath )
                else
                    for _, t in ipairs( tracks ) do
                        table.insert( playlist.Tracks, t )
                    end
                    print( "(Custom Radio / Radio Mod) Merged playlist \"" .. playlistName .. "\" from " .. filePath )
                end
            end
        end
    end
end

function TrackManager.loadPlaylists( object )
    object.playlists = {}
    object.playlistIndex = {}

    local allTracks = {}
    for _, t in ipairs( object.tracks ) do
        table.insert( allTracks, t.Key )
    end

    getOrCreatePlaylist( object, "All Tracks", {
        Key = "All Tracks",
        Name = "All Tracks",
        Author = "You",
        Image = "Gui/Icons/default_image.png",
        Tracks = allTracks
    } )

    local ownPath = "$CONTENT_DATA/Effects/playlists.json"
    if sm.json.fileExists( ownPath ) then
        TrackManager._loadPlaylistFile( object, ownPath )
    else
        print( "(Custom Radio / Radio Mod) No playlists.json found at " .. ownPath .. " - only \"All Tracks\" available" )
    end

    local extras = {}
    for i = 2, #object.playlists do
        table.insert( extras, object.playlists[ i ] )
    end
    table.sort( extras, function( a, b ) return a.Key < b.Key end )

    for i, playlist in ipairs( extras ) do
        object.playlists[ i + 1 ] = playlist
        object.playlistIndex[ playlist.Key ] = i + 1
    end

    print( "(Custom Radio / Radio Mod) Loaded " .. #object.playlists .. " playlist(s)" )
end

function TrackManager.getPlaylists( object )
    return object.playlists or {}
end

function TrackManager.getPlaylistTracks( object, playlistKey )
    local idx = object.playlistIndex and playlistKey and object.playlistIndex[ playlistKey ]
    local playlist = idx and object.playlists[ idx ]
    if playlist then
        return playlist.Tracks
    end

    return TrackManager.getPlaylistInfo( object, "All Tracks" ).Tracks
end

function TrackManager.getTracks( object )
    return object.tracks or {}
end

function TrackManager.getTrackInfo( object, trackKey )
    local idx = object.trackIndex and trackKey and object.trackIndex[ trackKey ]
    local track = idx and object.tracks[ idx ]
    return track or {
        Key = trackKey,
        Name = trackKey or "Unknown",
        Author = "Unknown",
        Image = "Gui/Icons/default_image.png",
        Duration = 0
    }
end

function TrackManager.rebuildShuffleQueue( object, tracks )
    tracks = tracks or TrackManager.getPlaylistInfo( object, "All Tracks" ).Tracks
    local pool = {}

    for _, t in ipairs( tracks ) do
        if t ~= object.cl_currentAudio then
            table.insert( pool, t )
        end
    end

    for i = #pool, 2, -1 do
        local j = math.random( 1, i )
        pool[ i ], pool[ j ] = pool[ j ], pool[ i ]
    end

    object.cl_shuffleQueue = pool
end

function TrackManager.nextShuffleTrack( object, tracks )
    if #( object.cl_shuffleQueue or {} ) == 0 then
        TrackManager.rebuildShuffleQueue( object, tracks )
    end

    if #object.cl_shuffleQueue == 0 then
        return nil
    end

    local track = object.cl_shuffleQueue[ 1 ]
    table.remove( object.cl_shuffleQueue, 1 )
    return track
end

function TrackManager.repeatModeState( mode )
    return mode == REPEAT_TRACK or mode == REPEAT_PLAYLIST
end

function TrackManager.cycleRepeatMode( object )
    object.cl_repeatMode = ( ( object.cl_repeatMode or REPEAT_NONE ) + 1 ) % 3
    return object.cl_repeatMode
end

function TrackManager.setRepeatMode( object, mode )
    object.cl_repeatMode = mode or REPEAT_NONE
    return object.cl_repeatMode
end

function TrackManager.setShuffle( object, state, tracks )
    object.cl_shuffle = state and true or false

    if object.cl_shuffle then
        TrackManager.rebuildShuffleQueue( object, tracks )
    end

    return object.cl_shuffle
end

function TrackManager.toggleShuffle( object, tracks )
    return TrackManager.setShuffle( object, not object.cl_shuffle, tracks )
end

function TrackManager.sv_changeRepeatMode( object, mode )
    object.sv_repeatMode = mode

    if object.storage and object.storageSave then
        object.storageSave.repeat_mode = mode
        object.storage:save( object.storageSave )
    end

    object.network:sendToClients( "cl_changeRepeatMode", mode )
end

function TrackManager.sv_changeShuffle( object, state )
    object.sv_shuffle = state

    if object.storage and object.storageSave then
        object.storageSave.shuffle = state
        object.storage:save( object.storageSave )
    end

    object.network:sendToClients( "cl_changeShuffle", state )
end

function TrackManager.selectRandomTrack( object, callback )
    local tracks = object.tracks or {}

    if #tracks == 0 then
        return
    end

    callback( tracks[ math.random( 1, #tracks ) ].Key )
end

function TrackManager.changeSound( object, direction, tracks, callback )
    if not tracks or #tracks == 0 then
        return
    end

    if object.cl_shuffle then
        local next = TrackManager.nextShuffleTrack( object, tracks )
        if next then
            callback( next )
        end
        return
    end

    local currentIndex = nil
    for i, track in ipairs( tracks ) do
        if track == object.cl_currentAudio then
            currentIndex = i
            break
        end
    end

    if not currentIndex then
        callback( tracks[ 1 ] )
        return
    end

    local newIndex = ( ( currentIndex - 1 + direction ) % #tracks ) + 1
    callback( tracks[ newIndex ] )
end

function TrackManager.isValidEffect( object )
    return object.cl_audio_effect ~= nil and sm.exists( object.cl_audio_effect )
end

function TrackManager.hasRealTrack( object )
    return object.cl_currentAudio ~= nil and object.cl_currentAudio ~= ""
end

function TrackManager.destroyEffect( object )
    if TrackManager.isValidEffect( object ) then
        if object.cl_audio_effect:isPlaying() then
            object.cl_audio_effect:stop()
        end
        object.cl_audio_effect:destroy()
    end
    object.cl_audio_effect = nil
end

function TrackManager.createEffect( object, trackName )
    if trackName and trackName ~= "" then
        local host = nil

        if object.tool and sm.exists( object.tool ) then
            local owner = object.tool:getOwner()
            if owner and sm.exists( owner ) then
                local character = owner:getCharacter()
                if character and sm.exists( character ) then
                    host = character
                end
            end
        elseif object.interactable and sm.exists( object.interactable ) then
            host = object.interactable
        end

        if host then
            object.cl_audio_effect = sm.effect.createEffect( trackName, host )
        else
            object.cl_audio_effect = sm.effect.createEffect( trackName )
        end
        TrackManager.applyVolume( object )
    else
        object.cl_audio_effect = nil
    end
end

function TrackManager.changeTrack( object, newTrack, onDestroyed )
    if object.cl_currentAudio == newTrack then
        return false
    end

    local hadEffect = TrackManager.isValidEffect( object )
    TrackManager.destroyEffect( object )
    if hadEffect and onDestroyed then
        onDestroyed()
    end

    object.cl_effectJustStarted = false
    object.cl_currentAudio = newTrack

    TrackManager.createEffect( object, newTrack )

    local info = TrackManager.getTrackInfo( object, newTrack )
    object.cl_trackDuration = info.Duration or 0
    object.cl_trackPosition = 0
    object.cl_trackStartRetries = 0

    object.cl_parsedSubtitles = SubtitleManager.loadSubtitles( info.Subtitles, info.ModUUID )
    object.cl_lastSubtitleText = nil

    return true
end

function TrackManager.seekTo( object, positionMs )
    local duration = object.cl_trackDuration or 0
    positionMs = positionMs or 0

    if positionMs < 0 then
        positionMs = 0
    elseif duration > 0 and positionMs > duration then
        positionMs = duration
    end

    object.cl_trackPosition = positionMs

    if TrackManager.isValidEffect( object ) and object.cl_audio_effect:isPlaying() then
        object.cl_audio_effect:stop()
        object.cl_audio_effect:start( positionMs / 1000.0 )
        object.cl_effectJustStarted = true
        object.cl_trackStartClock = object.cl_elapsedTime or 0
        TrackManager.applyVolume( object )
    end

    return positionMs
end

function TrackManager.sv_seekTrack( object, positionMs, callerPlayer )
    object.sv_trackPosition = positionMs

    if object.storage and object.storageSave then
        object.storageSave.track_position = math.floor( positionMs )
        object.storage:save( object.storageSave )
    end

    if callerPlayer then
        for _, player in ipairs( sm.player.getAllPlayers() ) do
            if player ~= callerPlayer then
                object.network:sendToClient( player, "cl_seekTrack", positionMs )
            end
        end
    else
        object.network:sendToClients( "cl_seekTrack", positionMs )
    end
end

function TrackManager.updateAudioEffect( object, play )
    if play then
        if TrackManager.hasRealTrack( object ) then
            if TrackManager.isValidEffect( object ) and not object.cl_audio_effect:isPlaying() then
                object.cl_audio_effect:start( ( object.cl_trackPosition or 0 ) / 1000.0 )
                object.cl_effectJustStarted = true
                object.cl_trackStartClock = object.cl_elapsedTime or 0

                TrackManager.applyVolume( object )

                if ( object.poseWeightCount or 0 ) > 0 and object.interactable then
                    object.interactable:setPoseWeight( 0, 1 )
                end
            end
        else
            TrackManager.destroyEffect( object )

            if ( object.poseWeightCount or 0 ) > 0 and object.interactable then
                object.interactable:setPoseWeight( 0, 0 )
            end
        end
    else
        if TrackManager.isValidEffect( object ) then
            if object.cl_audio_effect:isPlaying() then
                object.cl_audio_effect:stop()
            end

            if ( object.poseWeightCount or 0 ) > 0 and object.interactable then
                object.interactable:setPoseWeight( 0, 0 )
            end
        end
    end
end

function TrackManager.retryCurrentTrack( object )
    object.cl_trackStartRetries = ( object.cl_trackStartRetries or 0 ) + 1
    TrackManager.destroyEffect( object )
    TrackManager.createEffect( object, object.cl_currentAudio )
    object.cl_effectJustStarted = false
end

function TrackManager.onTrackEnded( object, activeTracks, selectTrack, stopPlayback, onRestart )
    if object.cl_repeatMode == REPEAT_TRACK then
        TrackManager.destroyEffect( object )

        if onRestart then
            onRestart()
        end

        TrackManager.createEffect( object, object.cl_currentAudio )
        object.cl_effectJustStarted = true
        object.cl_trackPosition = 0
        object.cl_trackStartRetries = 0

        return
    end

    activeTracks = activeTracks or {}

    if object.cl_shuffle then
        local next = TrackManager.nextShuffleTrack( object, activeTracks )
        if next then
            selectTrack( next )
        end
        return
    end

    local idx = 0
    for i, t in ipairs( activeTracks ) do
        if t == object.cl_currentAudio then
            idx = i
            break
        end
    end

    if idx >= #activeTracks then
        if object.cl_repeatMode == REPEAT_PLAYLIST then
            selectTrack( activeTracks[ 1 ] )
        else
            stopPlayback()
        end
    else
        selectTrack( activeTracks[ idx + 1 ] )
    end
end

function TrackManager.updateFmAudio( object, signal, shouldPlay, dt, driftThresholdMs, onTrackChanged )
    driftThresholdMs = driftThresholdMs or 500

    if not signal then
        if TrackManager.isValidEffect( object ) and object.cl_audio_effect:isPlaying() then
            object.cl_audio_effect:stop()
        end

        if ( object.poseWeightCount or 0 ) > 0 and object.interactable then
            object.interactable:setPoseWeight( 0, 0 )
        end

        object.cl_fmCurrentTrack = nil
        object.cl_fmTrackPosition = 0
        return false
    end

    local wasPlaying = TrackManager.isValidEffect( object ) and object.cl_audio_effect:isPlaying()
    local trackChanged = signal.track ~= object.cl_fmCurrentTrack

    if trackChanged then
        local hadEffect = TrackManager.isValidEffect( object )
        TrackManager.destroyEffect( object )

        if hadEffect and onTrackChanged then
            onTrackChanged()
        end

        object.cl_fmCurrentTrack = signal.track
        object.cl_fmTrackPosition = signal.position or 0

        if signal.track and signal.track ~= "" then
            TrackManager.createEffect( object, signal.track )
        end
    end

    local actualPlay = shouldPlay and signal.playState

    if actualPlay then
        if TrackManager.isValidEffect( object ) and not object.cl_audio_effect:isPlaying() then
            object.cl_fmTrackPosition = signal.position or 0
            object.cl_audio_effect:start( object.cl_fmTrackPosition / 1000.0 )
            TrackManager.applyVolume( object )

            if ( object.poseWeightCount or 0 ) > 0 and object.interactable then
                object.interactable:setPoseWeight( 0, 1 )
            end
        end
    else
        if TrackManager.isValidEffect( object ) and object.cl_audio_effect:isPlaying() then
            object.cl_audio_effect:stop()
        end

        if ( object.poseWeightCount or 0 ) > 0 and object.interactable then
            object.interactable:setPoseWeight( 0, 0 )
        end
    end

    if actualPlay and not trackChanged and wasPlaying then
        local speed = ( signal.playSpeed and signal.playSpeed > 0 ) and signal.playSpeed or 1
        object.cl_fmTrackPosition = ( object.cl_fmTrackPosition or 0 ) + dt * 1000 * speed

        local drift = math.abs( ( object.cl_fmTrackPosition or 0 ) - ( signal.position or 0 ) )
        if drift > driftThresholdMs then
            object.cl_fmTrackPosition = signal.position or 0

            if TrackManager.isValidEffect( object ) and object.cl_audio_effect:isPlaying() then
                object.cl_audio_effect:stop()
                object.cl_audio_effect:start( object.cl_fmTrackPosition / 1000.0 )
                TrackManager.applyVolume( object )
            end
        end
    end

    if TrackManager.isValidEffect( object ) then
        local spd = signal.playSpeed or 1
        object.cl_audio_effect:setParameter( "CAE_Pitch", spd > 0 and spd or 0.5 )
    end

    return actualPlay
end

function TrackManager.applyVolume( object )
    if TrackManager.isValidEffect( object ) then
        local vol = object.cl_isMuted and 0.0 or ( object.cl_volume or 1.0 )
        object.cl_audio_effect:setParameter( "volume", vol )
    end
end

function TrackManager.setVolume( object, volume )
    local v = math.max( 0.0, math.min( 1.0, tonumber( volume ) or 1.0 ) )
    object.cl_volume = v
    if v > 0.001 then
        object.cl_lastNonZeroVolume = v
        object.cl_isMuted = false
    end
    TrackManager.applyVolume( object )
end

function TrackManager.toggleMute( object )
    if not object.cl_isMuted and ( object.cl_volume or 1.0 ) <= 0.001 then
        object.cl_volume = object.cl_lastNonZeroVolume or 1.0
        object.cl_isMuted = false
    else
        object.cl_isMuted = not object.cl_isMuted
        if not object.cl_isMuted and ( object.cl_volume or 0 ) <= 0.001 then
            object.cl_volume = object.cl_lastNonZeroVolume or 1.0
        end
    end
    TrackManager.applyVolume( object )
    return object.cl_isMuted
end