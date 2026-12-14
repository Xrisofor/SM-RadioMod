dofile( "$CONTENT_DATA/Scripts/game/managers/CustomGridScrollView.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/CustomHorizontalSlider.lua" )

GuiManager = class()

local GUI_JSON = dofile( "$CONTENT_DATA/Gui/JsonGui/Scrapify.gui" )
ReplaceSubLayouts( GUI_JSON )
local Icon = FindWidget( GUI_JSON, "Icon" )
local SubTitle = FindWidget( GUI_JSON, "SubTitle" )

local PLAY_ICON = "Gui/Layouts/play-circle.png"
local PAUSE_ICON = "Gui/Layouts/stop-circle.png"

local REPEAT_ICON = "Gui/Layouts/repeat.png"
local REPEAT_TRACK_ICON = "Gui/Layouts/repeat-1.png"

local MIN_PLAY_TIME_BEFORE_DONE = 0.3
local MAX_TRACK_START_RETRIES = 6

local PROGRESS_SLIDER_RESOLUTION = 1000
local SEEK_SYNC_COOLDOWN = 0.6

local PlaybackControls = {
    Track = {
        Image = FindWidget( GUI_JSON, "TrackImage" ),
        Name = FindWidget( GUI_JSON, "TrackName" ),
        Author = FindWidget( GUI_JSON, "TrackAuthor" ),
    },
    Play = {
        Button = FindWidget( GUI_JSON, "PlayButton" ),
        Icon = FindWidget( GUI_JSON, "PlayIcon" ),
    },
    Shuffle = {
        Button = FindWidget( GUI_JSON, "ShuffleButton" ),
        -- Icon = FindWidget( GUI_JSON, "ShuffleIcon" ),
    },
    Repeat = {
        Button = FindWidget( GUI_JSON, "RepeatButton" ),
        Icon = FindWidget( GUI_JSON, "RepeatIcon" ),
    },
    Progress = {
        Control = FindWidget( GUI_JSON, "Progress Control" ),
        Handle = FindWidget( GUI_JSON, "Handle" ),
        Time = FindWidget( GUI_JSON, "Progress Time" ),
    }
}

-- Track Item
local TRACK_JSON = dofile( "$CONTENT_DATA/Gui/JsonGui/Track.gui" )
local TrackItem = {
    Button = FindWidget( TRACK_JSON, "Button" ),
    Image = FindWidget( TRACK_JSON, "Image" ),
    Name = FindWidget( TRACK_JSON, "Name" ),
    Author = FindWidget( TRACK_JSON, "Author" ),
    Duration = FindWidget( TRACK_JSON, "Duration" )
}

-- Playlist Item
local PLAYLIST_JSON = dofile( "$CONTENT_DATA/Gui/JsonGui/Playlist.gui" )
local PlaylistItem = {
    Button = FindWidget( PLAYLIST_JSON, "Button" ),
    Image = FindWidget( PLAYLIST_JSON, "Image" ),
    Name = FindWidget( PLAYLIST_JSON, "Name" ),
    Author = FindWidget( PLAYLIST_JSON, "Author" ),
    Duration = FindWidget( PLAYLIST_JSON, "Duration" )
}

local function sliderPositionToTime( self, position )
    local duration = self.cl_trackDuration or 0
    if duration <= 0 then return 0 end

    local fraction = ( position - 1 ) / ( PROGRESS_SLIDER_RESOLUTION - 1 )
    return clamp( fraction, 0, 1 ) * duration
end

local function timeToSliderPosition( self, time )
    local duration = self.cl_trackDuration or 0
    if duration <= 0 then return 1 end

    local fraction = clamp( ( time or 0 ) / duration, 0, 1 )
    return round( fraction * ( PROGRESS_SLIDER_RESOLUTION - 1 ) ) + 1
end

function GuiManager.cl_onCreate( self )
    self.cl_jsonGui = nil
    self.cl_gridViews = {}
    self.cl_progressSlider = nil
    self.cl_seeking = false
    self.cl_lastUserSeekAt = -math.huge
end

local function createGridScrollView( self, name, guiJson, holderName, gridItemSize, scrollStrength )
    assert( self.cl_jsonGui, "(Custom Radio / Radio Mod) jsonGui must be created before calling createGridScrollView" )

    local grid = CustomGridScrollView()
    local holder = FindWidget( guiJson, holderName )
    assert( holder, "(Custom Radio / Radio Mod) Widget holder not found: " .. tostring( holderName ) )

    grid:setup( holder, self.cl_jsonGui, name )

    if gridItemSize then
        grid:setGridItemSize( gridItemSize.width, gridItemSize.height )
    end

    grid:setScrollStrength( scrollStrength or 1 )
    grid:clearGrid()
    grid:resetScroll()

    self.cl_gridViews[ name ] = grid

    return grid
end

function GuiManager.refreshPlaylistGrid( self )
    local playlistGrid = self.cl_gridViews[ "Playlist" ]
    if not playlistGrid then return end

    playlistGrid:clearGrid()
    playlistGrid:resetScroll()

    local playlists = TrackManager.getPlaylists( self )

    local count = #playlists
    local viewHeight = playlistGrid.widgets.scrollView.height -- 324
    local cardHeight = 75
    local minGap = 6
    local maxGap = 24
    local itemHeight = cardHeight + minGap
   
    if count > 1 and ( count * itemHeight ) <= viewHeight then
        local freeSpace = viewHeight - ( count * cardHeight )
        local gap = clamp( math.floor( freeSpace / count ), minGap, maxGap )
        itemHeight = cardHeight + gap
    end

    playlistGrid:setGridItemSize( 270, itemHeight )
    playlistGrid:setScrollStrength( 1 )
    
    for index, playlist in ipairs( playlists ) do
        local itemModPrefix = playlist.ModUUID and ("$CONTENT_" .. tostring(playlist.ModUUID)) or getContentPath()

        PlaylistItem.Button.Name = "Button_" .. index

        PlaylistItem.Name.Caption = playlist.Name or "Unknown"
        PlaylistItem.Author.Caption = playlist.Author or "Unknown"
        PlaylistItem.Image.ImageTexture = itemModPrefix .. "/" .. (playlist.Image or "Gui/Icons/default_image.png")

        local trackCount = playlist.Tracks and #playlist.Tracks or 0
        PlaylistItem.Duration.Caption = tostring( trackCount ) .. (trackCount == 1 and " track" or " tracks")

        playlistGrid:addGridItem( PLAYLIST_JSON )
    end
end

function GuiManager.refreshTrackGrid( self, filterQuery )
    local trackGrid = self.cl_gridViews[ "Track" ]
    if not trackGrid then return end

    trackGrid:clearGrid()
    trackGrid:resetScroll()

    self.cl_currentTrackKeys = {}

    local query = filterQuery and string.lower( filterQuery ) or ""
    local trackKeys = TrackManager.getPlaylistTracks( self, self.cl_currentPlaylist )

    for index, trackKey in ipairs( trackKeys ) do
        local trackInfo = TrackManager.getTrackInfo( self, trackKey )
        local name = trackInfo.Name or "Unknown"
        local author = trackInfo.Author or "Unknown"

        local matches = true
        if query ~= "" then
            matches = string.find( string.lower( name ), query, 1, true ) ~= nil or
                      string.find( string.lower( author ), query, 1, true ) ~= nil
        end

        if matches then
            local itemModPrefix = trackInfo.ModUUID and ("$CONTENT_" .. tostring(trackInfo.ModUUID)) or getContentPath()
            local isSelected = ( trackKey == self.cl_currentAudio )

            TrackItem.Button.Name = "Button_" .. index
            TrackItem.Button.StateSelected = isSelected

            TrackItem.Name.Caption = name
            TrackItem.Author.Caption = author
            TrackItem.Duration.Caption = ( ( trackInfo.Duration or 0 ) > 0 ) and TrackManager.formatTime( trackInfo.Duration ) or "N/A"
            TrackItem.Image.ImageTexture = itemModPrefix .. "/" .. (trackInfo.Image or "Gui/Icons/default_image.png")

            self.cl_currentTrackKeys[ index ] = trackKey

            trackGrid:addGridItem( TRACK_JSON )
        end
    end
end

function GuiManager.refreshPlaybackGui( self )
    local trackKey = self.cl_currentAudioName or self.cl_currentAudio
    local info = TrackManager.getTrackInfo( self, trackKey )
    local modPrefix = info.ModUUID and ("$CONTENT_" .. tostring(info.ModUUID)) or getContentPath()

    PlaybackControls.Track.Name.Caption = info.Name
    PlaybackControls.Track.Author.Caption = info.Author
    PlaybackControls.Track.Image.ImageTexture = modPrefix .. "/" .. (info.Image or "Gui/Icons/default_image.png")
end

function GuiManager.refreshPlayIcon( self )
    local iconPath = self.cl_playState and PAUSE_ICON or PLAY_ICON
    PlaybackControls.Play.Icon.ImageTexture = getContentPath() .. "/" .. iconPath
    PlaybackControls.Play.Button.StateSelected = self.cl_playState and true or false
end

function GuiManager.refreshShuffleIcon( self )
    PlaybackControls.Shuffle.Button.StateSelected = self.cl_shuffle and true or false
    -- TODO: тут иконка (Shuffle on/off)
end

function GuiManager.refreshRepeatIcon( self )
    local iconPath = self.cl_repeatMode and REPEAT_ICON or PLAY_ICON
    PlaybackControls.Repeat.Icon.ImageTexture = getContentPath() .. "/" .. iconPath
    PlaybackControls.Repeat.Button.StateSelected = TrackManager.repeatModeState( self.cl_repeatMode )
end

function GuiManager.refreshTrackProgress( self )
    local duration = self.cl_trackDuration or 0
    local hasDuration = duration > 0

    if not hasDuration then
        PlaybackControls.Progress.Time.Caption = "Seeking unavailable"
        PlaybackControls.Progress.Handle.Visible = false
        if self.cl_progressSlider and self.cl_progressSlider.widgets.progress then
            self.cl_progressSlider.widgets.progress.Visible = false
        end
        return
    end

    PlaybackControls.Progress.Handle.Visible = true
    if self.cl_progressSlider and self.cl_progressSlider.widgets.progress then
        self.cl_progressSlider.widgets.progress.Visible = true
    end

    if self.cl_seeking then
        if self.cl_progressSlider then
            local targetTime = sliderPositionToTime( self, self.cl_progressSlider:getSliderPosition() )
            PlaybackControls.Progress.Time.Caption = TrackManager.formatTime( targetTime ) .. " / " .. TrackManager.formatTime( duration )
        end
        return
    end

    local sinceUserInput = ( self.cl_elapsedTime or 0 ) - ( self.cl_lastUserSeekAt or -math.huge )
    if sinceUserInput < SEEK_SYNC_COOLDOWN then
        return
    end

    PlaybackControls.Progress.Time.Caption = TrackManager.formatTime( self.cl_trackPosition or 0 ) .. " / " .. TrackManager.formatTime( duration )

    if self.cl_progressSlider then
        self.cl_progressSlider:setSliderPosition( timeToSliderPosition( self, self.cl_trackPosition or 0 ) )
    end
end

function GuiManager.getActiveTracks( self )
    return TrackManager.getPlaylistTracks( self, self.cl_currentPlaylist )
end

function GuiManager.onTrackEnded( self )
    TrackManager.onTrackEnded( self, GuiManager.getActiveTracks( self ),
        function( track )
            GuiManager.selectTrack( self, track )
        end,
        function()
            self.cl_playState = false
            TrackManager.updateAudioEffect( self, false )
            GuiManager.refreshPlayIcon( self )
        end,
        function()
            print( "(Custom Radio / Radio Mod) No tracks available to play after track ended." )
        end
    )
end

function GuiManager.cl_onInteract( self, char, state )
    if not state then
        return
    end

    self.cl_jsonGui = sm.jsonGui.createGui( { isInteractive = true, bNeedsCursor = true } )

    createGridScrollView(
        self,
        "Playlist",
        GUI_JSON,
        "Playlist Holder",
        { width = 270, height = 81 },
        1
    )

    createGridScrollView(
        self,
        "Track",
        GUI_JSON,
        "Track Holder",
        { width = 386, height = 81 },
        1
    )

    self.cl_seeking = false
    self.cl_progressSlider = CustomHorizontalSlider()
    self.cl_progressSlider:setup( PlaybackControls.Progress.Control, false, false )
    self.cl_progressSlider:setSliderRange( PROGRESS_SLIDER_RESOLUTION )
    self.cl_progressSlider:setSliderPosition( timeToSliderPosition( self, self.cl_trackPosition or 0 ) )

    GuiManager.refreshPlaybackGui( self )
    GuiManager.refreshPlayIcon( self )
    GuiManager.refreshShuffleIcon( self )
    GuiManager.refreshRepeatIcon( self )
    GuiManager.refreshTrackProgress( self )
    GuiManager.refreshPlaylistGrid( self )
    GuiManager.refreshTrackGrid( self, "" )

    SubTitle.Caption = ( ( self.maxChildCount or 0 ) > 0 ) and ( #self.interactable:getChildren() .. " / " .. self.maxChildCount ) or "Music is always nearby"
    
    local resource, group, name, _, type = sm.gui.getItemIconFromUuid( self.shape.uuid )
    Icon.ImageResource = resource
    Icon.ImageGroup = group
    Icon.ImageName = name

    self.cl_jsonGui:render( GUI_JSON )
end

function GuiManager.cl_onSearchTextEdit( self, name, text )
    GuiManager.refreshTrackGrid( self, text )
end

function GuiManager.cl_onSearchTextEnter( self, name, text )
    GuiManager.refreshTrackGrid( self, text )
end

function GuiManager.cl_onUpdate( self, dt )
    if not self.cl_jsonGui then
        return
    end

    self.cl_elapsedTime = ( self.cl_elapsedTime or 0 ) + dt

    if self.cl_playState and TrackManager.isValidEffect( self ) then
        if self.cl_effectJustStarted then
            if self.cl_audio_effect:isPlaying() then
                self.cl_effectJustStarted = false
            end
        elseif self.cl_audio_effect:isDone() then
            local playedFor = ( self.cl_elapsedTime or 0 ) - ( self.cl_trackStartClock or 0 )
            if playedFor < MIN_PLAY_TIME_BEFORE_DONE and ( self.cl_trackStartRetries or 0 ) < MAX_TRACK_START_RETRIES then
                TrackManager.retryCurrentTrack( self )
            else
                GuiManager.onTrackEnded( self )
            end
        else
            local durationMs = self.cl_trackDuration or 0
            local speed = ( self.cl_playSpeed and self.cl_playSpeed > 0 ) and self.cl_playSpeed or 1
            self.cl_trackPosition = ( self.cl_trackPosition or 0 ) + dt * 1000 * speed
            if durationMs > 0 and self.cl_trackPosition > durationMs then
                self.cl_trackPosition = durationMs
            end
        end
    end

    TrackManager.updateAudioEffect( self, self.cl_playState )
    GuiManager.refreshTrackProgress( self )

    self.cl_jsonGui:render( GUI_JSON )
end

function GuiManager.cl_onDestroy( self )
    if self.cl_jsonGui then
        self.cl_jsonGui:close()
        self.cl_jsonGui = nil
    end
    self.cl_gridViews = {}
    self.cl_progressSlider = nil
    self.cl_seeking = false
    self.cl_lastUserSeekAt = -math.huge
end

function GuiManager.cl_onClose( self )
    if self.cl_jsonGui then
        self.cl_jsonGui:close()
        self.cl_jsonGui = nil
    end
    self.cl_gridViews = {}
    self.cl_progressSlider = nil
    self.cl_seeking = false
    self.cl_lastUserSeekAt = -math.huge
end

function GuiManager.cl_onTrackScroll( self, _, scrollValue )
    local grid = self.cl_gridViews[ "Track" ]
    if grid then
        grid:handleScroll( scrollValue )
    end
end

function GuiManager.cl_onPlaylistScroll( self, _, scrollValue )
    local grid = self.cl_gridViews[ "Playlist" ]
    if grid then
        grid:handleScroll( scrollValue )
    end
end

function GuiManager.cl_onTrackScrollButtonPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Track" ]
    if grid then
        grid:handleScrollButtonPressed( x, y )
    end
end

function GuiManager.cl_onPlaylistScrollButtonPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Playlist" ]
    if grid then
        grid:handleScrollButtonPressed( x, y )
    end
end

function GuiManager.cl_onTrackScrollButtonReleased( self, _, x, y )
    local grid = self.cl_gridViews[ "Track" ]
    if grid then
        grid:handleScrollButtonReleased( x, y )
    end
end

function GuiManager.cl_onPlaylistScrollButtonReleased( self, _, x, y )
    local grid = self.cl_gridViews[ "Playlist" ]
    if grid then
        grid:handleScrollButtonReleased( x, y )
    end
end

function GuiManager.cl_onTrackScrollButtonDrag( self, _, x, y )
    local grid = self.cl_gridViews[ "Track" ]
    if grid then
        grid:handleScrollButtonDrag( x, y )
    end
end

function GuiManager.cl_onPlaylistScrollButtonDrag( self, _, x, y )
    local grid = self.cl_gridViews[ "Playlist" ]
    if grid then
        grid:handleScrollButtonDrag( x, y )
    end
end

function GuiManager.cl_onTrackScrollBarPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Track" ]
    if grid then
        grid:handleScrollBarPressed( x, y )
    end
end

function GuiManager.cl_onPlaylistScrollBarPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Playlist" ]
    if grid then
        grid:handleScrollBarPressed( x, y )
    end
end

function GuiManager.cl_onPlaylistClick( self, name )
    local index = tonumber( string.match( name, "Button_(%d+)" ) )
    print("Playlist Clicked: " .. name .. " (Index: " .. tostring(index) .. ")")
    if not index then return end

    local playlists = TrackManager.getPlaylists( self )
    local playlist = playlists[ index ]
    if playlist then
        self.cl_currentPlaylist = playlist.Key
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end
end

function GuiManager.cl_onTrackClick( self, name )
    local index = tonumber( string.match( name, "Button_(%d+)" ) )
    if not index then return end

    local trackKey = self.cl_currentTrackKeys and self.cl_currentTrackKeys[ index ]
    if not trackKey then return end

    GuiManager.selectTrack( self, trackKey )
end

function GuiManager.selectTrack( self, trackKey )
    if not trackKey or trackKey == "" then
        return
    end

    if self.cl_currentAudio == trackKey then
        self.cl_playState = true
        TrackManager.updateAudioEffect( self, true )
        GuiManager.refreshPlayIcon( self )
        return
    end

    local changed = TrackManager.changeTrack( self, trackKey, function()
        print( "(Custom Radio / Radio Mod) Track changed to: " .. tostring(trackKey) )
    end )

    if not changed then
        return
    end

    self.cl_playState = true
    TrackManager.updateAudioEffect( self, true )

    GuiManager.refreshPlaybackGui( self )
    GuiManager.refreshPlayIcon( self )
    GuiManager.refreshTrackProgress( self )
end

function GuiManager.cl_onPlayClick( self )
    local newState = not self.cl_playState

    if newState and not TrackManager.hasRealTrack( self ) then
        local trackKeys = GuiManager.getActiveTracks( self )
        if trackKeys and trackKeys[ 1 ] then
            GuiManager.selectTrack( self, trackKeys[ 1 ] )
        end
        return
    end

    self.cl_playState = newState
    TrackManager.updateAudioEffect( self, self.cl_playState )
    GuiManager.refreshPlayIcon( self )
end

function GuiManager.cl_onShuffleClick( self )
    TrackManager.toggleShuffle( self, GuiManager.getActiveTracks( self ) )

    self.network:sendToServer( "sv_changeShuffle", self.cl_shuffle )

    GuiManager.refreshShuffleIcon( self )
end

function GuiManager.cl_onRepeatClick( self )
    TrackManager.cycleRepeatMode( self )

    self.network:sendToServer( "sv_changeRepeatMode", self.cl_repeatMode )

    GuiManager.refreshRepeatIcon( self )
end

function GuiManager.cl_changeShuffle( self, state )
    TrackManager.setShuffle( self, state, GuiManager.getActiveTracks( self ) )

    GuiManager.refreshShuffleIcon( self )
end

function GuiManager.cl_changeRepeatMode( self, mode )
    TrackManager.setRepeatMode( self, mode )

    GuiManager.refreshRepeatIcon( self )
end

function GuiManager.cl_onFmClick( self, mode )
    return -- TODO: FM mode is not implemented yet
end

function GuiManager.cl_onHorizontalSliderHandlePressed( self, _, x, y, buttonId )
    if not self.cl_progressSlider or not self.cl_jsonGui or ( self.cl_trackDuration or 0 ) <= 0 then
        return
    end

    self.cl_seeking = true
    self.cl_lastUserSeekAt = self.cl_elapsedTime or 0
    self.cl_progressSlider:eventHandlePressed( self.cl_jsonGui, x, buttonId )
end

function GuiManager.cl_onHorizontalSliderHandleDrag( self, _, x, y, buttonId )
    if not self.cl_progressSlider or not self.cl_jsonGui or not self.cl_seeking then
        return
    end

    self.cl_progressSlider:eventHandleDrag( self.cl_jsonGui, x, buttonId )
    self.cl_lastUserSeekAt = self.cl_elapsedTime or 0

    local targetTime = sliderPositionToTime( self, self.cl_progressSlider:getSliderPosition() )
    GuiManager.seekToTime( self, targetTime )
end

function GuiManager.cl_onHorizontalSliderHandleReleased( self, _, x, y, buttonId )
    if not self.cl_progressSlider or not self.cl_jsonGui or not self.cl_seeking then
        return
    end

    self.cl_progressSlider:eventHandleReleased( self.cl_jsonGui, x, buttonId )
    self.cl_lastUserSeekAt = self.cl_elapsedTime or 0

    local targetTime = sliderPositionToTime( self, self.cl_progressSlider:getSliderPosition() )
    GuiManager.seekToTime( self, targetTime )

    self.cl_seeking = false
end
 
function GuiManager.seekToTime( self, time )
    TrackManager.seekTo( self, time )
 
    self.network:sendToServer( "sv_seekTrack", self.cl_trackPosition )
 
    GuiManager.refreshTrackProgress( self )
end
 
function GuiManager.cl_seekTrack( self, positionMs )
    TrackManager.seekTo( self, positionMs )
 
    GuiManager.refreshTrackProgress( self )
end

function GuiManager.sv_seekTrack( self, positionMs )
    TrackManager.sv_seekTrack( self, positionMs )
end
 
function GuiManager.sv_changeShuffle( self, state )
    TrackManager.sv_changeShuffle( self, state )
end
 
function GuiManager.sv_changeRepeatMode( self, mode )
    TrackManager.sv_changeRepeatMode( self, mode )
end
 
function GuiManager.cl_onBackClick( self )
    TrackManager.changeSound( self, -1, GuiManager.getActiveTracks( self ), function( track )
        GuiManager.selectTrack( self, track )
    end )
end

function GuiManager.cl_onNextClick( self )
    TrackManager.changeSound( self, 1, GuiManager.getActiveTracks( self ), function( track )
        GuiManager.selectTrack( self, track )
    end )
end