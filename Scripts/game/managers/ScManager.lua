ScManager = class()

local REPEAT_NAME_TO_MODE = {
    none = REPEAT_NONE,
    track = REPEAT_TRACK,
    playlist = REPEAT_PLAYLIST
}

local function consumeFlag( self, flag )
    if self[ flag ] then
        self[ flag ] = nil
        return true
    end
    return false
end

local function copyTrackInfo( info )
    if not info then
        return nil
    end

    return {
        Key = info.Key,
        Name = info.Name,
        Author = info.Author,
        Image = info.Image,
        Duration = info.Duration or 0,
        Subtitles = info.Subtitles,
        ModUUID = info.ModUUID
    }
end

local function copyPlaylistInfo( playlist )
    if not playlist then
        return nil
    end

    local tracksCopy = {}
    for _, key in ipairs( playlist.Tracks or {} ) do
        table.insert( tracksCopy, key )
    end

    return {
        Key = playlist.Key,
        Name = playlist.Name,
        Author = playlist.Author,
        Image = playlist.Image,
        ModUUID = playlist.ModUUID,
        TrackCount = #tracksCopy,
        Tracks = tracksCopy
    }
end

local function rebuildServerShuffleQueue( self, tracks )
    local pool = {}
    for _, t in ipairs( tracks or {} ) do
        if t ~= self.sv_audioName then
            table.insert( pool, t )
        end
    end

    for i = #pool, 2, -1 do
        local j = math.random( 1, i )
        pool[ i ], pool[ j ] = pool[ j ], pool[ i ]
    end

    self.sv_shuffleQueue = pool
end

local function nextServerShuffleTrack( self, tracks )
    if #( self.sv_shuffleQueue or {} ) == 0 then
        rebuildServerShuffleQueue( self, tracks )
    end

    if #( self.sv_shuffleQueue or {} ) == 0 then
        return tracks and tracks[ 1 ] or nil
    end

    local track = self.sv_shuffleQueue[ 1 ]
    table.remove( self.sv_shuffleQueue, 1 )
    return track
end

local function changeTrackStep( self, direction )
    if self.sv_fmMode then
        return
    end

    local tracks = TrackManager.getPlaylistTracks( self, self.sv_playlist )
    if not tracks or #tracks == 0 then
        return
    end

    if self.sv_shuffle then
        local nextTrack = nextServerShuffleTrack( self, tracks )
        if nextTrack then
            TrackManager.sv_changeTrack( self, nextTrack )
        end
        return
    end

    local currentIndex = nil
    for i, track in ipairs( tracks ) do
        if track == self.sv_audioName then
            currentIndex = i
            break
        end
    end

    if not currentIndex then
        TrackManager.sv_changeTrack( self, tracks[ 1 ] )
        return
    end

    local newIndex = ( ( currentIndex - 1 + direction ) % #tracks ) + 1
    TrackManager.sv_changeTrack( self, tracks[ newIndex ] )
end

local function selectRandomTrack( self, autoPlay )
    if self.sv_fmMode then
        return
    end

    local tracks = TrackManager.getPlaylistTracks( self, self.sv_playlist )
    if not tracks or #tracks == 0 then
        return
    end

    local pool = {}
    for _, t in ipairs( tracks ) do
        if t ~= self.sv_audioName then
            table.insert( pool, t )
        end
    end

    local pick = ( #pool > 0 ) and pool[ math.random( 1, #pool ) ] or tracks[ 1 ]
    TrackManager.sv_changeTrack( self, pick )
    if autoPlay then
        TrackManager.sv_changePlayState( self, true )
    end
end

local function setPlayState( self, targetState )
    if targetState and not self.sv_fmMode then
        local tracks = TrackManager.getPlaylistTracks( self, self.sv_playlist )
        local trackInPlaylist = false

        if self.sv_audioName and self.sv_audioName ~= "" then
            for _, t in ipairs( tracks ) do
                if t == self.sv_audioName then
                    trackInPlaylist = true
                    break
                end
            end
        end

        if ( not self.sv_audioName or self.sv_audioName == "" or not trackInPlaylist ) and #tracks > 0 then
            local nextTrack = self.sv_shuffle and nextServerShuffleTrack( self, tracks ) or tracks[ 1 ]
            if nextTrack then
                TrackManager.sv_changeTrack( self, nextTrack )
            end
        end
    end

    TrackManager.sv_changePlayState( self, targetState )
end

local function queueCommand( self, cmdType, value, extra )
    self.sc_commandQueue = self.sc_commandQueue or {}
    table.insert( self.sc_commandQueue, {
        type = cmdType,
        value = value,
        extra = extra
    } )
end

local function parseRepeatMode( mode )
    if type( mode ) == "string" then
        return REPEAT_NAME_TO_MODE[ string.lower( mode ) ]
    end
    if type( mode ) == "number" then
        local m = math.floor( mode )
        if m == REPEAT_NONE or m == REPEAT_TRACK or m == REPEAT_PLAYLIST then
            return m
        end
    end
    return nil
end

function ScManager.sv_onCreate( self )
    if not self.interactable or not sm.exists( self.interactable ) then
        return
    end

    self.sv_shuffleQueue = {}
    self.sc_commandQueue = {}

    self.interactable.publicData = {
        sc_component = {
            type = self.componentType or "customRadio",
            api = {
                getState = function()
                    local duration = 0
                    if self.sv_audioName and self.sv_audioName ~= "" then
                        local info = TrackManager.getTrackInfo( self, self.sv_audioName )
                        duration = info.Duration or 0
                    end

                    return {
                        track = self.sv_audioName,
                        play_state = self.sv_playState,
                        play_speed = self.sv_playSpeed,
                        playlist = self.sv_playlist,
                        repeat_mode = self.sv_repeatMode,
                        shuffle = self.sv_shuffle,
                        fm_mode = self.sv_fmMode,
                        fm_frequency = self.sv_fmFrequency,
                        position = math.floor( self.sv_trackPosition or 0 ),
                        duration = duration
                    }
                end,
                isPlaying = function()
                    return self.sv_playState and true or false
                end,
                getTrack = function()
                    return self.sv_audioName
                end,
                getPosition = function()
                    return math.floor( self.sv_trackPosition or 0 )
                end,
                getDuration = function()
                    if not self.sv_audioName or self.sv_audioName == "" then
                        return 0
                    end
                    local info = TrackManager.getTrackInfo( self, self.sv_audioName )
                    return info.Duration or 0
                end,
                getTrackInfo = function( trackName )
                    local key = trackName or self.sv_audioName
                    if not key or key == "" then
                        return nil
                    end
                    return copyTrackInfo( TrackManager.getTrackInfo( self, key ) )
                end,
                getTracks = function( playlistKey )
                    local result = {}
                    if playlistKey ~= nil then
                        if not self.playlistIndex or not self.playlistIndex[ playlistKey ] then
                            return {}
                        end
                        for _, key in ipairs( TrackManager.getPlaylistTracks( self, playlistKey ) ) do
                            table.insert( result, key )
                        end
                    else
                        for _, track in ipairs( TrackManager.getTracks( self ) ) do
                            table.insert( result, track.Key )
                        end
                    end
                    return result
                end,
                getPlaylist = function()
                    return self.sv_playlist
                end,
                getPlaylists = function()
                    local result = {}
                    for _, playlist in ipairs( TrackManager.getPlaylists( self ) ) do
                        table.insert( result, {
                            Key = playlist.Key,
                            Name = playlist.Name,
                            Author = playlist.Author,
                            Image = playlist.Image,
                            ModUUID = playlist.ModUUID,
                            TrackCount = playlist.Tracks and #playlist.Tracks or 0
                        } )
                    end
                    return result
                end,
                getPlaylistInfo = function( playlistKey )
                    local key = playlistKey or self.sv_playlist
                    if not self.playlistIndex or not self.playlistIndex[ key ] then
                        return nil
                    end
                    return copyPlaylistInfo( TrackManager.getPlaylistInfo( self, key ) )
                end,
                getRepeatMode = function()
                    return self.sv_repeatMode or REPEAT_NONE
                end,
                getShuffle = function()
                    return self.sv_shuffle and true or false
                end,
                getFmMode = function()
                    return self.sv_fmMode and true or false
                end,
                getFmFrequency = function()
                    return self.sv_fmFrequency
                end,
                getChildrenCount = function()
                    return ( self.interactable and sm.exists( self.interactable ) ) and #self.interactable:getChildren() or 0
                end,
                getMaxChildren = function()
                    return self.maxChildCount or 0
                end,

                play = function()
                    queueCommand( self, "play" )
                    return true
                end,
                stop = function()
                    queueCommand( self, "stop" )
                    return true
                end,
                toggle = function()
                    queueCommand( self, "toggle" )
                    return true
                end,
                next = function()
                    if self.sv_fmMode then
                        return false, "FM mode is active"
                    end
                    queueCommand( self, "next" )
                    return true
                end,
                back = function()
                    if self.sv_fmMode then
                        return false, "FM mode is active"
                    end
                    queueCommand( self, "back" )
                    return true
                end,
                random = function( autoPlay )
                    if self.sv_fmMode then
                        return false, "FM mode is active"
                    end
                    queueCommand( self, "random", autoPlay and true or false )
                    return true
                end,
                setTrack = function( trackKey, autoPlay )
                    if self.sv_fmMode then
                        return false, "FM mode is active"
                    end
                    if type( trackKey ) ~= "string" or not self.trackIndex or not self.trackIndex[ trackKey ] then
                        return false, "Track not found"
                    end
                    queueCommand( self, "setTrack", trackKey, autoPlay and true or false )
                    return true
                end,
                playTrack = function( trackKey )
                    if self.sv_fmMode then
                        return false, "FM mode is active"
                    end
                    if type( trackKey ) ~= "string" or not self.trackIndex or not self.trackIndex[ trackKey ] then
                        return false, "Track not found"
                    end
                    queueCommand( self, "setTrack", trackKey, true )
                    return true
                end,
                seek = function( positionMs )
                    if self.sv_fmMode then
                        return false, "FM mode is active"
                    end
                    if type( positionMs ) ~= "number" then
                        return false, "Position must be a number (ms)"
                    end
                    if not self.sv_audioName or self.sv_audioName == "" then
                        return false, "No track selected"
                    end
                    local info = TrackManager.getTrackInfo( self, self.sv_audioName )
                    local duration = info.Duration or 0
                    if duration <= 0 then
                        return false, "Seeking unavailable for this track"
                    end
                    local clamped = math.max( 0, math.min( duration, math.floor( positionMs ) ) )
                    queueCommand( self, "seek", clamped )
                    return true
                end,

                setPlaylist = function( playlistKey )
                    if type( playlistKey ) ~= "string" or not self.playlistIndex or not self.playlistIndex[ playlistKey ] then
                        return false, "Playlist not found"
                    end
                    queueCommand( self, "setPlaylist", playlistKey )
                    return true
                end,
                setShuffle = function( state )
                    queueCommand( self, "setShuffle", state and true or false )
                    return true
                end,
                toggleShuffle = function()
                    queueCommand( self, "toggleShuffle" )
                    return true
                end,
                setRepeatMode = function( mode )
                    local parsed = parseRepeatMode( mode )
                    if parsed == nil then
                        return false, "Invalid repeat mode (expected 0/1/2 or 'none'/'track'/'playlist')"
                    end
                    queueCommand( self, "setRepeatMode", parsed )
                    return true
                end,
                cycleRepeatMode = function()
                    queueCommand( self, "cycleRepeatMode" )
                    return true
                end,

                setFmMode = function( state )
                    queueCommand( self, "setFmMode", state and true or false )
                    return true
                end,
                setFmFrequency = function( freq )
                    if freq == nil then
                        queueCommand( self, "setFmFrequency", nil )
                        return true
                    end
                    local n = tonumber( freq )
                    if not n then
                        return false, "Frequency must be a number (0..255) or nil"
                    end
                    local clamped = math.max( 0, math.min( 255, math.floor( n ) ) )
                    queueCommand( self, "setFmFrequency", clamped )
                    return true
                end
            }
        }
    }
end

function ScManager.sv_onFixedUpdate( self, dt )
    if consumeFlag( self, "sc_set_state" ) then
        setPlayState( self, not self.sv_playState )
    end
    if consumeFlag( self, "sc_play" ) then
        setPlayState( self, true )
    end
    if consumeFlag( self, "sc_stop" ) then
        setPlayState( self, false )
    end
    if consumeFlag( self, "sc_next_sound" ) then
        changeTrackStep( self, 1 )
    end
    if consumeFlag( self, "sc_back_sound" ) then
        changeTrackStep( self, -1 )
    end

    if not self.sc_commandQueue or #self.sc_commandQueue == 0 then
        return
    end

    local queue = self.sc_commandQueue
    self.sc_commandQueue = {}

    for _, cmd in ipairs( queue ) do
        if cmd.type == "play" then
            setPlayState( self, true )
        elseif cmd.type == "stop" then
            setPlayState( self, false )
        elseif cmd.type == "toggle" then
            setPlayState( self, not self.sv_playState )
        elseif cmd.type == "next" then
            changeTrackStep( self, 1 )
        elseif cmd.type == "back" then
            changeTrackStep( self, -1 )
        elseif cmd.type == "random" then
            selectRandomTrack( self, cmd.value )
        elseif cmd.type == "setTrack" then
            if not self.sv_fmMode then
                TrackManager.sv_changeTrack( self, cmd.value )
                if cmd.extra then
                    TrackManager.sv_changePlayState( self, true )
                end
            end
        elseif cmd.type == "seek" then
            if not self.sv_fmMode then
                TrackManager.sv_seekTrack( self, cmd.value )
            end
        elseif cmd.type == "setPlaylist" then
            TrackManager.sv_changePlaylist( self, cmd.value )
            self.sv_shuffleQueue = {}
        elseif cmd.type == "setShuffle" then
            TrackManager.sv_changeShuffle( self, cmd.value )
            if cmd.value then
                rebuildServerShuffleQueue( self, TrackManager.getPlaylistTracks( self, self.sv_playlist ) )
            end
        elseif cmd.type == "toggleShuffle" then
            local nextShuffle = not self.sv_shuffle
            TrackManager.sv_changeShuffle( self, nextShuffle )
            if nextShuffle then
                rebuildServerShuffleQueue( self, TrackManager.getPlaylistTracks( self, self.sv_playlist ) )
            end
        elseif cmd.type == "setRepeatMode" then
            TrackManager.sv_changeRepeatMode( self, cmd.value )
        elseif cmd.type == "cycleRepeatMode" then
            local nextMode = ( ( self.sv_repeatMode or REPEAT_NONE ) + 1 ) % 3
            TrackManager.sv_changeRepeatMode( self, nextMode )
        elseif cmd.type == "setFmMode" then
            TrackManager.sv_changeFmMode( self, cmd.value )
        elseif cmd.type == "setFmFrequency" then
            TrackManager.sv_changeFmFrequency( self, cmd.value )
        end
    end
end