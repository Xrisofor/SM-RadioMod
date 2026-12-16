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

local VOLUME_ICON_ON = "Gui/Layouts/volume-up.png"
local VOLUME_ICON_OFF = "Gui/Layouts/volume-off.png"

local MIN_PLAY_TIME_BEFORE_DONE = 0.3
local MAX_TRACK_START_RETRIES = 6

local PROGRESS_SLIDER_RESOLUTION = 1000
local SEEK_SYNC_COOLDOWN = 0.6

local PARENT_GATE_UUID = sm.uuid.new( "3f7a7d81-e33a-4a73-91b7-7f9f20d8489d" )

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
    },
    Repeat = {
        Button = FindWidget( GUI_JSON, "RepeatButton" ),
        Icon = FindWidget( GUI_JSON, "RepeatIcon" ),
    },
    Progress = {
        Control = FindWidget( GUI_JSON, "Progress Control" ),
        Handle = FindWidget( GUI_JSON, "Handle" ),
        Time = FindWidget( GUI_JSON, "Progress Time" ),
    },
    Volume = {
        Control = FindWidget( GUI_JSON, "Volume Control" ),
        Handle = FindWidget( GUI_JSON, "VolumeHandle" ),
        Button = FindWidget( GUI_JSON, "VolumeButton" ),
        Icon = FindWidget( GUI_JSON, "VolumeIcon" ),
    },
    Subtitle = {
        Button = FindWidget( GUI_JSON, "SubtitleButton" ),
        Icon = FindWidget( GUI_JSON, "SubtitleIcon" ),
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

-- Subtitle Item
local SUBTITLE_ITEM_JSON = dofile( "$CONTENT_DATA/Gui/JsonGui/Subtitle.gui" )
local SubtitleItem = {
    Button = FindWidget( SUBTITLE_ITEM_JSON, "Button" ),
    Text = FindWidget( SUBTITLE_ITEM_JSON, "Text" )
}

local TrackListWidget = FindWidget( GUI_JSON, "Track List" )
local SubtitleHolderWidget = FindWidget( GUI_JSON, "Subtitle Holder" )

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

local function getShouldPlay( self )
    local parent = self.interactable and self.interactable:getSingleParent()
    if not parent then
        return self.cl_playState and true or false
    end

    local shape = parent:getShape()
    local active
    if shape and shape.uuid == PARENT_GATE_UUID then
        active = parent.active
    else
        active = ( parent:getType() == "scripted" ) and true or parent.active
    end

    return ( active and self.cl_playState ) and true or false
end

local function hasSpeakersSupport( self )
    return SpeakerManager ~= nil and ( self.maxChildCount or 0 ) > 0
end

local function sendTrackToSigns( self, text )
    if SignManager == nil or not self.shape then
        return
    end
    local colors = SignManager.cl_getSignsColors( self )
    self.network:sendToServer( "sv_updateSigns", {
        text = text or "",
        colors = colors
    } )
end

function GuiManager.cl_onCreate( self )
    self.cl_jsonGui = nil
    self.cl_gridViews = {}
    self.cl_progressSlider = nil
    self.cl_volumeSlider = nil
    self.cl_volumeDragging = false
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

    playlistGrid:setGridItemSize( 270, 81 )
    playlistGrid:setScrollStrength( 1 )
    
    for index, playlist in ipairs( playlists ) do
        local itemModPrefix = playlist.ModUUID and ( "$CONTENT_" .. tostring( playlist.ModUUID ) ) or getContentPath()

        PlaylistItem.Button.Name = "Button_" .. index

        PlaylistItem.Name.Caption = playlist.Name or "Unknown"
        PlaylistItem.Author.Caption = playlist.Author or "Unknown"
        PlaylistItem.Image.ImageTexture = itemModPrefix .. "/" .. ( playlist.Image or "Gui/Icons/default_image.png" )

        local trackCount = playlist.Tracks and #playlist.Tracks or 0
        PlaylistItem.Duration.Caption = tostring( trackCount ) .. ( trackCount == 1 and " track" or " tracks" )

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

function GuiManager.scrollSubtitleToLine( self, lineIndex )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if not grid or not grid.scrollView then return end

    local subtitles = self.cl_parsedSubtitles or {}
    local itemCount = #subtitles
    if itemCount == 0 then return end

    local itemHeight = 54
    local viewHeight = 324
    local maxScroll = math.max( 0, ( itemCount * itemHeight ) - viewHeight )

    local targetScroll = math.max( 0, ( lineIndex - 3 ) * itemHeight )
    local clampedScroll = math.min( targetScroll, maxScroll )

    if grid.scrollView.GridScrollOffset then
        grid.scrollView.GridScrollOffset.top = clampedScroll
    end

    if grid.scrollBar and grid.scrollButton then
        local trackHeight = grid.scrollBar.height - grid.scrollButton.height
        if maxScroll > 0 and trackHeight > 0 then
            grid.scrollButton.y = math.floor( ( clampedScroll / maxScroll ) * trackHeight )
        else
            grid.scrollButton.y = 0
        end
    end

    grid.scrollOffset = clampedScroll
    grid.currentScroll = clampedScroll
    grid.scroll = clampedScroll
    grid.scrollPos = clampedScroll
end

function GuiManager.refreshSubtitleGrid( self )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if not grid then return end

    grid:clearGrid()

    if ( not self.cl_parsedSubtitles or #self.cl_parsedSubtitles == 0 ) and self.cl_currentAudio then
        local info = TrackManager.getTrackInfo( self, self.cl_currentAudio )
        if info and info.Subtitles then
            self.cl_parsedSubtitles = SubtitleManager.loadSubtitles( info.Subtitles, info.ModUUID )
        end
    end

    local subtitles = self.cl_parsedSubtitles or {}
    local currentPos = self.cl_trackPosition or 0
    local activeIndex = nil

    if #subtitles == 0 then
        SubtitleItem.Button.Name = "Sub_Empty"
        SubtitleItem.Text.Caption = "No subtitles available for this track"
        SubtitleItem.Text.FontName = "SM_HeaderMedium"
        SubtitleItem.Text.TextColour = "0.45 0.45 0.48 1"
        grid:addGridItem( SUBTITLE_ITEM_JSON )
        return
    end

    for index, cue in ipairs( subtitles ) do
        local startMs = cue.start or cue.startMs or 0
        local endMs = cue["end"] or cue.endMs or 0
        local isActive = ( currentPos >= startMs and currentPos <= endMs )

        SubtitleItem.Text.FontName = "SM_HeaderMedium"

        if isActive then
            activeIndex = index
            SubtitleItem.Text.TextColour = "1 0.803922 0.247059 1"
        else
            SubtitleItem.Text.TextColour = "0.35 0.35 0.40 1"
        end

        SubtitleItem.Button.Name = "SubLine_" .. index
        SubtitleItem.Text.Caption = cue.text or ""

        grid:addGridItem( SUBTITLE_ITEM_JSON )
    end

    if activeIndex then
        GuiManager.scrollSubtitleToLine( self, activeIndex )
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
end

function GuiManager.refreshRepeatIcon( self )
    local iconPath = ( self.cl_repeatMode == REPEAT_TRACK ) and REPEAT_TRACK_ICON or ( ( self.cl_repeatMode == REPEAT_PLAYLIST ) and REPEAT_ICON or PLAY_ICON )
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

function GuiManager.refreshVolumeGui( self )
    local isMuted = self.cl_isMuted or ( ( self.cl_volume or 1.0 ) <= 0.001 )
    local iconPath = isMuted and VOLUME_ICON_OFF or VOLUME_ICON_ON

    if PlaybackControls.Volume.Icon then
        PlaybackControls.Volume.Icon.ImageTexture = getContentPath() .. "/" .. iconPath
    end

    if self.cl_volumeSlider and not self.cl_volumeDragging then
        local currentVal = isMuted and 0 or ( self.cl_volume or 1.0 )
        self.cl_volumeSlider:setSliderPosition( round( currentVal * 100 ) + 1 )
    end
end

function GuiManager.updateSignsPlayback( self, shouldPlay )
    if SignManager == nil or not self.shape then
        return
    end

    local targetText = ""

    if shouldPlay and TrackManager.hasRealTrack( self ) then
        if ( not self.cl_parsedSubtitles or #self.cl_parsedSubtitles == 0 ) and not self.cl_subtitlesChecked then
            self.cl_subtitlesChecked = true
            local info = TrackManager.getTrackInfo( self, self.cl_currentAudio )
            if info and info.Subtitles then
                self.cl_parsedSubtitles = SubtitleManager.loadSubtitles( info.Subtitles, info.ModUUID )
            else
                self.cl_parsedSubtitles = {}
            end
        end

        local subText = nil
        if self.cl_parsedSubtitles and #self.cl_parsedSubtitles > 0 then
            subText = SubtitleManager.getCurrentSubtitle( self.cl_parsedSubtitles, self.cl_trackPosition or 0 )
        end

        if subText and subText ~= "" then
            targetText = string.gsub( subText, "\n", " " )
        else
            local info = TrackManager.getTrackInfo( self, self.cl_currentAudio )
            targetText = info.Name or self.cl_currentAudio or ""
        end
    end

    if targetText ~= self.cl_lastSignText then
        self.cl_lastSignText = targetText
        sendTrackToSigns( self, targetText )
    end
end

function GuiManager.refreshSubtitleGui( self )
    if PlaybackControls.Subtitle.Button then
        PlaybackControls.Subtitle.Button.StateSelected = self.cl_subtitlesEnabled and true or false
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
            if hasSpeakersSupport( self ) then
                SpeakerManager.update( self, false )
            end
            sendTrackToSigns( self, "" )
            GuiManager.refreshPlayIcon( self )

            if self.hasServerPlaybackSync then
                self.network:sendToServer( "sv_changePlayState", false )
            end
        end,
        function()
            if hasSpeakersSupport( self ) then
                SpeakerManager.destroy( self )
            end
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

    createGridScrollView(
        self,
        "Subtitle",
        GUI_JSON,
        "Subtitle Holder",
        { width = 1080, height = 50 },
        1
    )

    self.cl_seeking = false
    self.cl_progressSlider = CustomHorizontalSlider()
    self.cl_progressSlider:setup( PlaybackControls.Progress.Control, false, false )
    self.cl_progressSlider:setSliderRange( PROGRESS_SLIDER_RESOLUTION )
    self.cl_progressSlider:setSliderPosition( timeToSliderPosition( self, self.cl_trackPosition or 0 ) )

    self.cl_volumeDragging = false
    self.cl_volumeSlider = CustomHorizontalSlider()
    self.cl_volumeSlider:setup( PlaybackControls.Volume.Control, false, false, {
        background = "VolumeBackground",
        progress = "VolumeProgress",
        handle = "VolumeHandle"
    } )
    self.cl_volumeSlider:setSliderRange( 101 )

    local initialVol = self.cl_isMuted and 0 or ( self.cl_volume or 1.0 )
    self.cl_volumeSlider:setSliderPosition( round( initialVol * 100 ) + 1 )

    GuiManager.refreshPlaybackGui( self )
    GuiManager.refreshPlayIcon( self )
    GuiManager.refreshShuffleIcon( self )
    GuiManager.refreshRepeatIcon( self )
    GuiManager.refreshTrackProgress( self )
    GuiManager.refreshVolumeGui( self )
    GuiManager.refreshSubtitleGui( self )
    GuiManager.refreshPlaylistGrid( self )
    GuiManager.refreshTrackGrid( self, "" )

    if self.interactable and ( self.maxChildCount or 0 ) > 0 then
        SubTitle.Caption = #self.interactable:getChildren() .. " / " .. self.maxChildCount
    else
        SubTitle.Caption = "Music is always nearby"
    end
    
    local itemUuid = nil
    if self.tool and sm.exists( self.tool ) then
        itemUuid = sm.uuid.new( "e2988014-1a09-4079-a498-7e3540d39d40" )
    elseif self.shape and sm.exists( self.shape ) then
        itemUuid = self.shape.uuid
    end

    if itemUuid then
        local resource, group, name = sm.gui.getItemIconFromUuid( itemUuid )
        Icon.ImageResource = resource or ""
        Icon.ImageGroup = group or ""
        Icon.ImageName = name or ""
    end

    if TrackListWidget then
        TrackListWidget.Visible = not self.cl_subtitlesEnabled
    end
    if SubtitleHolderWidget then
        SubtitleHolderWidget.Visible = self.cl_subtitlesEnabled and true or false
    end

    if self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self )
    else
        GuiManager.refreshPlaylistGrid( self )
        GuiManager.refreshTrackGrid( self, "" )
    end

    self.cl_jsonGui:render( GUI_JSON )
end

function GuiManager.cl_onSearchTextEdit( self, name, text )
    GuiManager.refreshTrackGrid( self, text )
end

function GuiManager.cl_onSearchTextEnter( self, name, text )
    GuiManager.refreshTrackGrid( self, text )
end

function GuiManager.cl_onUpdate( self, dt )
    self.cl_elapsedTime = ( self.cl_elapsedTime or 0 ) + dt

    local shouldPlay = getShouldPlay( self )

    if shouldPlay and TrackManager.isValidEffect( self ) then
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

    TrackManager.updateAudioEffect( self, shouldPlay )

    if hasSpeakersSupport( self ) then
        SpeakerManager.update( self, shouldPlay )
    end

    GuiManager.updateSignsPlayback( self, shouldPlay )

    if not self.cl_jsonGui then
        return
    end

    GuiManager.refreshTrackProgress( self )

    if self.cl_jsonGui and self.cl_subtitlesEnabled and shouldPlay and self.cl_parsedSubtitles then
        local currentIdx = nil
        local currentPos = self.cl_trackPosition or 0
        for i, cue in ipairs( self.cl_parsedSubtitles ) do
            local startMs = cue.start or cue.startMs or 0
            local endMs = cue["end"] or cue.endMs or 0
            if currentPos >= startMs and currentPos <= endMs then
                currentIdx = i
                break
            end
        end

        if currentIdx ~= self.cl_currentActiveSubIndex then
            self.cl_currentActiveSubIndex = currentIdx
            GuiManager.refreshSubtitleGrid( self )
        end
    end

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
    if not index then return end

    local playlists = TrackManager.getPlaylists( self )
    local playlist = playlists[ index ]
    if playlist then
        self.cl_currentPlaylist = playlist.Key

        if self.hasServerPlaybackSync then
            self.network:sendToServer( "sv_changePlaylist", playlist.Key )
        end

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
        local shouldPlay = getShouldPlay( self )
        TrackManager.updateAudioEffect( self, shouldPlay )
        if hasSpeakersSupport( self ) then
            SpeakerManager.update( self, shouldPlay )
        end

        local info = TrackManager.getTrackInfo( self, trackKey )
        sendTrackToSigns( self, shouldPlay and ( info.Name or trackKey ) or "" )

        if self.hasServerPlaybackSync then
            self.network:sendToServer( "sv_changePlayState", true )
        end

        GuiManager.refreshPlayIcon( self )
        return
    end

    local changed = TrackManager.changeTrack( self, trackKey, function()
        if hasSpeakersSupport( self ) then
            SpeakerManager.destroy( self )
        end
        print( "(Custom Radio / Radio Mod) Track changed to: " .. tostring(trackKey) )
    end )

    if not changed then
        return
    end

    self.cl_playState = true
    local shouldPlay = getShouldPlay( self )
    TrackManager.updateAudioEffect( self, shouldPlay )
    if hasSpeakersSupport( self ) then
        SpeakerManager.update( self, shouldPlay )
    end

    local info = TrackManager.getTrackInfo( self, trackKey )
    local trackName = info.Name or trackKey

    self.cl_subtitlesChecked = false
    self.cl_lastSignText = nil

    if shouldPlay then
        sendTrackToSigns( self, trackName )
    else
        sendTrackToSigns( self, "" )
    end

    if self.hasServerPlaybackSync then
        self.network:sendToServer( "sv_changeTrack", trackKey )
        self.network:sendToServer( "sv_changePlayState", true )
    end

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
    local shouldPlay = getShouldPlay( self )

    TrackManager.updateAudioEffect( self, shouldPlay )
    if hasSpeakersSupport( self ) then
        SpeakerManager.update( self, shouldPlay )
    end

    if shouldPlay and TrackManager.hasRealTrack( self ) then
        local info = TrackManager.getTrackInfo( self, self.cl_currentAudio )
        sendTrackToSigns( self, info.Name or self.cl_currentAudio )
    else
        sendTrackToSigns( self, "" )
    end

    if self.hasServerPlaybackSync then
        self.network:sendToServer( "sv_changePlayState", newState )
    end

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
    return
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
    if hasSpeakersSupport( self ) then
        SpeakerManager.seek( self, self.cl_trackPosition )
    end

    self.network:sendToServer( "sv_seekTrack", self.cl_trackPosition )

    GuiManager.refreshTrackProgress( self )
end

function GuiManager.cl_seekTrack( self, positionMs )
    TrackManager.seekTo( self, positionMs )
    if hasSpeakersSupport( self ) then
        SpeakerManager.seek( self, self.cl_trackPosition )
    end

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

function GuiManager.cl_onVolumeMuteClick( self )
    TrackManager.toggleMute( self )
    if hasSpeakersSupport( self ) then
        SpeakerManager.setVolume( self, self.cl_isMuted and 0.0 or ( self.cl_volume or 1.0 ) )
    end
    GuiManager.refreshVolumeGui( self )
end

function GuiManager.cl_onSubtitleClick( self )
    self.cl_subtitlesEnabled = not self.cl_subtitlesEnabled
    self.cl_currentActiveSubIndex = nil

    if TrackListWidget then
        TrackListWidget.Visible = not self.cl_subtitlesEnabled
    end
    if SubtitleHolderWidget then
        SubtitleHolderWidget.Visible = self.cl_subtitlesEnabled
    end

    GuiManager.refreshSubtitleGui( self )

    if self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self )
    else
        GuiManager.refreshPlaylistGrid( self )
        GuiManager.refreshTrackGrid( self, "" )
    end
end

function GuiManager.cl_onSubtitleLineClick( self, name )
    local index = tonumber( string.match( name, "SubLine_(%d+)" ) )
    if not index or not self.cl_parsedSubtitles then return end

    local cue = self.cl_parsedSubtitles[ index ]
    if cue then
        local targetMs = cue.start or cue.startMs or 0
        GuiManager.seekToTime( self, targetMs )
        GuiManager.refreshSubtitleGrid( self )
    end
end

function GuiManager.cl_onVolumeSliderHandlePressed( self, _, x, y, buttonId )
    if buttonId ~= 0 or not self.cl_volumeSlider or not self.cl_jsonGui then return end
    self.cl_volumeDragging = true
    self.cl_volumeSlider:eventHandlePressed( self.cl_jsonGui, x, buttonId )
end

function GuiManager.cl_onVolumeSliderHandleDrag( self, _, x, y, buttonId )
    if buttonId ~= 0 or not self.cl_volumeSlider or not self.cl_jsonGui or not self.cl_volumeDragging then return end
    self.cl_volumeSlider:eventHandleDrag( self.cl_jsonGui, x, buttonId )

    local fraction = ( self.cl_volumeSlider:getSliderPosition() - 1 ) / 100.0
    TrackManager.setVolume( self, fraction )
    if hasSpeakersSupport( self ) then
        SpeakerManager.setVolume( self, self.cl_isMuted and 0.0 or ( self.cl_volume or 1.0 ) )
    end
    GuiManager.refreshVolumeGui( self )
end

function GuiManager.cl_onVolumeSliderHandleReleased( self, _, x, y, buttonId )
    if buttonId ~= 0 or not self.cl_volumeSlider or not self.cl_jsonGui or not self.cl_volumeDragging then return end
    self.cl_volumeSlider:eventHandleReleased( self.cl_jsonGui, x, buttonId )

    local fraction = ( self.cl_volumeSlider:getSliderPosition() - 1 ) / 100.0
    TrackManager.setVolume( self, fraction )
    self.cl_volumeDragging = false
    if hasSpeakersSupport( self ) then
        SpeakerManager.setVolume( self, self.cl_isMuted and 0.0 or ( self.cl_volume or 1.0 ) )
    end
    GuiManager.refreshVolumeGui( self )
end

function GuiManager.cl_onSubtitleScroll( self, _, scrollValue )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then
        grid:handleScroll( scrollValue )
    end
end

function GuiManager.cl_onSubtitleScrollButtonPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then grid:handleScrollButtonPressed( x, y ) end
end

function GuiManager.cl_onSubtitleScrollButtonReleased( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then grid:handleScrollButtonReleased( x, y ) end
end

function GuiManager.cl_onSubtitleScrollButtonDrag( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then grid:handleScrollButtonDrag( x, y ) end
end

function GuiManager.cl_onSubtitleScrollBarPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then grid:handleScrollBarPressed( x, y ) end
end