dofile( "$CONTENT_DATA/Scripts/game/managers/CustomGridScrollView.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/CustomHorizontalSlider.lua" )

GuiManager = class()

local GUI_JSON = dofile( "$CONTENT_DATA/Gui/JsonGui/Scrapify.gui" )
ReplaceSubLayouts( GUI_JSON )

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
local SUBTITLE_AUTOSCROLL_COOLDOWN = 12.0
local SUBTITLE_SCROLL_SMOOTH_SPEED = 8.0
local SUBTITLE_MANUAL_SCROLL_SMOOTH_SPEED = 16.0

local Widgets = {
    Header = {
        Icon = FindWidget( GUI_JSON, "Icon" ),
        SubTitle = FindWidget( GUI_JSON, "SubTitle" ),
        Search = FindWidget( GUI_JSON, "Search" ),
        FmButton = FindWidget( GUI_JSON, "FmButton" ),
    },
    Views = {
        TrackList = FindWidget( GUI_JSON, "Track List" ),
        SubtitleHolder = FindWidget( GUI_JSON, "Subtitle Holder" ),
    }
}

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

local function trimSearchQuery( text )
    return string.match( text or "", "^%s*(.-)%s*$" ) or ""
end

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
        return true
    end
    local colors, hasPending = SignManager.cl_getSignsColors( self, self.cl_elapsedTime or 0 )
    self.network:sendToServer( "sv_updateSigns", {
        text = text or "",
        colors = colors
    } )
    return not ( text ~= nil and text ~= "" and hasPending )
end

local function getGridScroll( grid )
    if not grid or not grid.widgets or not grid.widgets.scrollView then
        return 0
    end
    return grid.widgets.scrollView.GridScrollOffset.top or 0
end

local function restoreGridScroll( grid, savedOffset )
    if not grid or not grid.widgets or not grid.widgets.scrollView then return end

    local minTop = grid.allowedScrollRange or 0
    local clampedTop = clamp( savedOffset or 0, minTop, 0 )
    grid.widgets.scrollView.GridScrollOffset.top = clampedTop

    if grid.widgets.scrollButton then
        if minTop < 0 and ( grid.scrollBarLength or 0 ) > 0 then
            grid.widgets.scrollButton.y = math.floor( lerp( 0, grid.scrollBarLength, clampedTop / minTop ) )
        else
            grid.widgets.scrollButton.y = 0
        end
    end
end

local function getSubtitleTargetOffset( grid, lineIndex )
    if not grid or not grid.widgets or not grid.widgets.scrollView then
        return 0
    end

    local minTop = grid.allowedScrollRange or 0
    if minTop >= 0 then
        return 0
    end

    local scrollView = grid.widgets.scrollView
    local itemHeight = scrollView.GridItemSize.height
    local targetTop = -math.max( 0, ( lineIndex - 3 ) * itemHeight )
    return clamp( targetTop, minTop, 0 )
end

local function applySubtitleScrollOffset( grid, offset )
    if not grid or not grid.widgets or not grid.widgets.scrollView then return end

    local minTop = grid.allowedScrollRange or 0
    if minTop >= 0 then
        grid:resetScroll()
        return
    end

    local clampedTop = clamp( offset or 0, minTop, 0 )
    grid.widgets.scrollView.GridScrollOffset.top = round( clampedTop )

    if grid.widgets.scrollButton then
        if ( grid.scrollBarLength or 0 ) > 0 then
            grid.widgets.scrollButton.y = math.floor( lerp( 0, grid.scrollBarLength, clampedTop / minTop ) )
        else
            grid.widgets.scrollButton.y = 0
        end
    end
end

function GuiManager.cl_onCreate( self )
    self.cl_jsonGui = nil
    self.cl_gridViews = {}
    self.cl_progressSlider = nil
    self.cl_volumeSlider = nil
    self.cl_volumeDragging = false
    self.cl_seeking = false
    self.cl_lastUserSeekAt = -math.huge
    self.cl_fmEnabled = false
    self.cl_fmFrequency = nil
    self.cl_currentFmFreqs = {}
    self.cl_currentSearch = ""
    self.cl_lastFmListSig = nil
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_subtitlesTrackKey = nil
    self.cl_guiSubtitlesTrackKey = nil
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

function GuiManager.refreshTrackGrid( self, filterQuery, keepScroll )
    if self.cl_fmEnabled then
        GuiManager.refreshFmGrid( self, filterQuery, keepScroll )
        return
    end

    local trackGrid = self.cl_gridViews[ "Track" ]
    if not trackGrid then return end

    local savedOffset = getGridScroll( trackGrid )

    trackGrid:clearGrid()
    if not keepScroll then
        trackGrid:resetScroll()
    end

    self.cl_currentTrackKeys = {}

    local query = string.lower( trimSearchQuery( filterQuery ) )
    local trackKeys = TrackManager.getPlaylistTracks( self, self.cl_currentPlaylist )

    for _, trackKey in ipairs( trackKeys ) do
        local trackInfo = TrackManager.getTrackInfo( self, trackKey )
        local name = trackInfo.Name or "Unknown"
        local author = trackInfo.Author or "Unknown"

        local matches = true
        if query ~= "" then
            matches = string.find( string.lower( name ), query, 1, true ) ~= nil or
                      string.find( string.lower( author ), query, 1, true ) ~= nil
        end

        if matches then
            local itemModPrefix = trackInfo.ModUUID and ( "$CONTENT_" .. tostring( trackInfo.ModUUID ) ) or getContentPath()
            local isSelected = ( trackKey == self.cl_currentAudio )

            local itemIndex = #self.cl_currentTrackKeys + 1
            TrackItem.Button.Name = "Button_" .. itemIndex
            TrackItem.Button.StateSelected = isSelected

            TrackItem.Name.Caption = name
            TrackItem.Author.Caption = author
            TrackItem.Duration.Caption = ( ( trackInfo.Duration or 0 ) > 0 ) and TrackManager.formatTime( trackInfo.Duration ) or "N/A"
            TrackItem.Image.ImageTexture = itemModPrefix .. "/" .. ( trackInfo.Image or "Gui/Icons/default_image.png" )

            self.cl_currentTrackKeys[ itemIndex ] = trackKey
            trackGrid:addGridItem( TRACK_JSON )
        end
    end

    if keepScroll then
        restoreGridScroll( trackGrid, savedOffset )
    end
end

function GuiManager.refreshFmGrid( self, filterQuery, keepScroll )
    local trackGrid = self.cl_gridViews[ "Track" ]
    if not trackGrid then return end

    local savedOffset = getGridScroll( trackGrid )

    trackGrid:clearGrid()
    if not keepScroll then
        trackGrid:resetScroll()
    end

    self.cl_currentFmFreqs = {}

    local query = string.lower( trimSearchQuery( filterQuery ) )
    local stations = FmManager and FmManager.getStations() or {}

    for _, station in ipairs( stations ) do
        local freq = station.frequency
        local signal = station.signal
        local fmTitle = "FM " .. tostring( freq )

        local trackInfo = signal and TrackManager.getTrackInfo( self, signal.track ) or nil
        local subtitle = trackInfo and ( ( trackInfo.Name or "Unknown" ) .. " - " .. ( trackInfo.Author or "Unknown" ) ) or "No signal"

        local matches = true
        if query ~= "" then
            matches = string.find( string.lower( fmTitle ), query, 1, true ) ~= nil or
                      string.find( string.lower( subtitle ), query, 1, true ) ~= nil
        end

        if matches then
            local itemModPrefix = ( trackInfo and trackInfo.ModUUID )
                and ( "$CONTENT_" .. tostring( trackInfo.ModUUID ) )
                or getContentPath()

            local itemIndex = #self.cl_currentFmFreqs + 1
            TrackItem.Button.Name = "Button_" .. itemIndex
            TrackItem.Button.StateSelected = ( self.cl_fmFrequency == freq )

            TrackItem.Name.Caption = fmTitle
            TrackItem.Author.Caption = subtitle
            TrackItem.Duration.Caption = ( signal and signal.playState ) and "LIVE" or "IDLE"
            TrackItem.Image.ImageTexture = itemModPrefix .. "/" .. ( ( trackInfo and trackInfo.Image ) or "Gui/Icons/default_image.png" )

            self.cl_currentFmFreqs[ itemIndex ] = freq
            trackGrid:addGridItem( TRACK_JSON )
        end
    end

    if keepScroll then
        restoreGridScroll( trackGrid, savedOffset )
    end
end

function GuiManager.scrollSubtitleToLine( self, lineIndex, instant )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if not grid or not grid.widgets or not grid.widgets.scrollView then return end

    local minTop = grid.allowedScrollRange or 0
    if minTop >= 0 then
        self.cl_subtitleScrollTarget = 0
        self.cl_subtitleScrollCurrent = 0
        grid:resetScroll()
        return
    end

    local targetTop = getSubtitleTargetOffset( grid, lineIndex )
    self.cl_subtitleScrollTarget = targetTop

    if instant or self.cl_subtitleScrollCurrent == nil then
        self.cl_subtitleScrollCurrent = targetTop
        applySubtitleScrollOffset( grid, targetTop )
    end
end

local function findActiveSubtitleIndex( subtitles, currentPos )
    if not subtitles or #subtitles == 0 then
        return nil
    end

    local activeIndex = nil
    for index, cue in ipairs( subtitles ) do
        local startMs = cue.start or cue.startMs or 0
        local endMs = cue[ "end" ] or cue.endMs or 0
        if currentPos >= startMs and currentPos <= endMs then
            activeIndex = index
        end
    end

    return activeIndex
end

local function findScrollTargetSubtitleIndex( subtitles, currentPos )
    if not subtitles or #subtitles == 0 then
        return nil
    end

    local activeIndex = nil
    local lastPassedIndex = nil
    for index, cue in ipairs( subtitles ) do
        local startMs = cue.start or cue.startMs or 0
        local endMs = cue[ "end" ] or cue.endMs or 0
        if currentPos >= startMs and currentPos <= endMs then
            activeIndex = index
        elseif currentPos > endMs then
            lastPassedIndex = index
        end
    end

    return activeIndex or lastPassedIndex
end

local function updateSubtitleScroll( self, dt, subtitles, currentPos, isPlaying )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if not grid or not grid.widgets or not grid.widgets.scrollView then
        return
    end

    if not subtitles or #subtitles == 0 then
        return
    end

    local minTop = grid.allowedScrollRange or 0
    if minTop >= 0 then
        self.cl_subtitleScrollCurrent = 0
        self.cl_subtitleScrollTarget = 0
        self.cl_subtitleManualTarget = nil
        return
    end

    if self.cl_subtitleScrollDragging then
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0
        self.cl_subtitleManualTarget = nil
        self.cl_subtitleScrollTarget = nil
        self.cl_subtitleScrollCurrent = getGridScroll( grid )
        return
    end

    local manualScrollAge = ( self.cl_elapsedTime or 0 ) - ( self.cl_subtitleManualScrollAt or -math.huge )
    if manualScrollAge < SUBTITLE_AUTOSCROLL_COOLDOWN then
        self.cl_subtitleScrollTarget = nil

        if self.cl_subtitleManualTarget ~= nil then
            local current = self.cl_subtitleScrollCurrent
            if current == nil then
                current = getGridScroll( grid )
            end

            local diff = self.cl_subtitleManualTarget - current
            if math.abs( diff ) <= 0.5 then
                current = self.cl_subtitleManualTarget
                self.cl_subtitleManualTarget = nil
            else
                local alpha = 1 - math.exp( -SUBTITLE_MANUAL_SCROLL_SMOOTH_SPEED * dt )
                current = lerp( current, self.cl_subtitleManualTarget, alpha )
            end

            self.cl_subtitleScrollCurrent = current
            applySubtitleScrollOffset( grid, current )
        else
            self.cl_subtitleScrollCurrent = getGridScroll( grid )
        end
        return
    end

    self.cl_subtitleManualTarget = nil

    if isPlaying then
        local scrollTargetIndex = findScrollTargetSubtitleIndex( subtitles, currentPos )
        self.cl_subtitleScrollTarget = scrollTargetIndex and getSubtitleTargetOffset( grid, scrollTargetIndex ) or 0
    end

    if self.cl_subtitleScrollTarget ~= nil then
        local current = self.cl_subtitleScrollCurrent
        if current == nil then
            current = getGridScroll( grid )
        end

        local diff = self.cl_subtitleScrollTarget - current
        if math.abs( diff ) <= 0.5 then
            current = self.cl_subtitleScrollTarget
            if not isPlaying then
                self.cl_subtitleScrollTarget = nil
            end
        else
            local alpha = 1 - math.exp( -SUBTITLE_SCROLL_SMOOTH_SPEED * dt )
            current = lerp( current, self.cl_subtitleScrollTarget, alpha )
        end

        self.cl_subtitleScrollCurrent = current
        applySubtitleScrollOffset( grid, current )
    end
end

local function ensureSubtitlesLoaded( self, trackKey )
    if trackKey ~= self.cl_subtitlesTrackKey then
        self.cl_subtitlesTrackKey = trackKey
        self.cl_subtitlesChecked = false
        self.cl_parsedSubtitles = {}
    end

    if ( not self.cl_parsedSubtitles or #self.cl_parsedSubtitles == 0 ) and not self.cl_subtitlesChecked then
        self.cl_subtitlesChecked = true
        if trackKey and trackKey ~= "" then
            local info = TrackManager.getTrackInfo( self, trackKey )
            if info and info.Subtitles then
                self.cl_parsedSubtitles = SubtitleManager.loadSubtitles( info.Subtitles, info.ModUUID )
            else
                self.cl_parsedSubtitles = {}
            end
        else
            self.cl_parsedSubtitles = {}
        end
    end
end

function GuiManager.refreshSubtitleGrid( self, forceAutoScroll, instant )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if not grid then return end

    local savedOffset = self.cl_subtitleScrollCurrent
    if savedOffset == nil then
        savedOffset = getGridScroll( grid )
    end

    grid:clearGrid()

    local fmSignal = self.cl_fmEnabled and ( FmManager and FmManager.getSignal( self.cl_fmFrequency ) or nil ) or nil
    local activeTrack = self.cl_fmEnabled and ( ( fmSignal and fmSignal.track ) or self.cl_fmCurrentTrack ) or self.cl_currentAudio

    local currentPos
    if self.cl_fmEnabled then
        if self.cl_fmTrackPosition ~= nil then
            currentPos = self.cl_fmTrackPosition
        else
            currentPos = ( fmSignal and fmSignal.position ) or 0
        end
    else
        currentPos = self.cl_trackPosition or 0
    end

    ensureSubtitlesLoaded( self, activeTrack )
    self.cl_guiSubtitlesTrackKey = activeTrack

    local subtitles = self.cl_parsedSubtitles or {}

    if #subtitles == 0 then
        self.cl_currentActiveSubIndex = nil
        self.cl_subtitleScrollTarget = nil
        self.cl_subtitleManualTarget = nil
        self.cl_subtitleScrollCurrent = 0
        SubtitleItem.Button.Name = "Sub_Empty"
        SubtitleItem.Text.Caption = "No subtitles available for this track"
        SubtitleItem.Text.FontName = "SM_HeaderMedium"
        SubtitleItem.Text.TextColour = "0.45 0.45 0.48 1"
        grid:addGridItem( SUBTITLE_ITEM_JSON )
        grid:resetScroll()
        return
    end

    local activeIndex = findActiveSubtitleIndex( subtitles, currentPos )
    local scrollTargetIndex = activeIndex or findScrollTargetSubtitleIndex( subtitles, currentPos )

    for index, cue in ipairs( subtitles ) do
        local isActive = ( index == activeIndex )

        SubtitleItem.Text.FontName = "SM_HeaderMedium"

        if isActive then
            SubtitleItem.Text.TextColour = "1 0.803922 0.247059 1"
        else
            SubtitleItem.Text.TextColour = "0.35 0.35 0.40 1"
        end

        SubtitleItem.Button.Name = "SubLine_" .. index
        SubtitleItem.Text.Caption = cue.text or ""

        grid:addGridItem( SUBTITLE_ITEM_JSON )
    end

    self.cl_currentActiveSubIndex = activeIndex

    local manualScrollAge = ( self.cl_elapsedTime or 0 ) - ( self.cl_subtitleManualScrollAt or -math.huge )
    local allowAutoScroll = forceAutoScroll or ( not self.cl_subtitleScrollDragging and manualScrollAge >= SUBTITLE_AUTOSCROLL_COOLDOWN )

    if allowAutoScroll then
        self.cl_subtitleManualTarget = nil
        local targetTop = scrollTargetIndex and getSubtitleTargetOffset( grid, scrollTargetIndex ) or 0
        self.cl_subtitleScrollTarget = targetTop

        if instant or self.cl_subtitleScrollCurrent == nil then
            self.cl_subtitleScrollCurrent = targetTop
            applySubtitleScrollOffset( grid, targetTop )
        else
            restoreGridScroll( grid, savedOffset )
        end
    else
        self.cl_subtitleScrollTarget = nil
        restoreGridScroll( grid, savedOffset )
    end
end

function GuiManager.refreshPlaybackGui( self )
    if self.cl_fmEnabled then
        local signal = FmManager and FmManager.getSignal( self.cl_fmFrequency ) or nil
        if signal then
            local info = TrackManager.getTrackInfo( self, signal.track )
            local modPrefix = info.ModUUID and ( "$CONTENT_" .. tostring( info.ModUUID ) ) or getContentPath()
            PlaybackControls.Track.Name.Caption = "FM " .. tostring( self.cl_fmFrequency ) .. " | " .. ( info.Name or "Unknown" )
            PlaybackControls.Track.Author.Caption = info.Author or "Unknown"
            PlaybackControls.Track.Image.ImageTexture = modPrefix .. "/" .. ( info.Image or "Gui/Icons/default_image.png" )
        else
            PlaybackControls.Track.Name.Caption = self.cl_fmFrequency and ( "FM " .. tostring( self.cl_fmFrequency ) ) or "FM Radio"
            PlaybackControls.Track.Author.Caption = "No signal"
            PlaybackControls.Track.Image.ImageTexture = getContentPath() .. "/Gui/Icons/default_image.png"
        end
        return
    end

    local trackKey = self.cl_currentAudioName or self.cl_currentAudio
    local info = TrackManager.getTrackInfo( self, trackKey )
    local modPrefix = info.ModUUID and ( "$CONTENT_" .. tostring( info.ModUUID ) ) or getContentPath()

    PlaybackControls.Track.Name.Caption = info.Name
    PlaybackControls.Track.Author.Caption = info.Author
    PlaybackControls.Track.Image.ImageTexture = modPrefix .. "/" .. ( info.Image or "Gui/Icons/default_image.png" )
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
    local iconPath = ( self.cl_repeatMode == REPEAT_TRACK ) and REPEAT_TRACK_ICON or REPEAT_ICON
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

function GuiManager.updateSignsPlayback( self, shouldPlay, trackKey, positionMs )
    if SignManager == nil or not self.shape then
        return
    end

    if not self.cl_fmEnabled then
        trackKey = trackKey or self.cl_currentAudio
        positionMs = positionMs or self.cl_trackPosition or 0
    else
        positionMs = positionMs or 0
    end

    SignManager.cl_ensurePatch( self )
    local targetText = ""

    if shouldPlay and trackKey and trackKey ~= "" then
        ensureSubtitlesLoaded( self, trackKey )

        if self.cl_parsedSubtitles and #self.cl_parsedSubtitles > 0 then
            local subText = SubtitleManager.getCurrentSubtitle( self.cl_parsedSubtitles, positionMs )
            targetText = ( subText and subText ~= "" ) and subText or ""
        else
            local info = TrackManager.getTrackInfo( self, trackKey )
            targetText = info.Name or trackKey or ""
        end
    end

    if targetText ~= self.cl_lastSignText then
        self.cl_lastSignText = targetText
        self.cl_signsPendingSync = not sendTrackToSigns( self, targetText )
    elseif self.cl_signsPendingSync then
        if targetText == "" then
            self.cl_signsPendingSync = false
        elseif SignManager.areSignsReady( self, self.cl_elapsedTime or 0 ) then
            self.cl_signsPendingSync = not sendTrackToSigns( self, targetText )
        end
    end
end

function GuiManager.refreshSubtitleGui( self )
    if PlaybackControls.Subtitle.Button then
        PlaybackControls.Subtitle.Button.Enabled = true
        PlaybackControls.Subtitle.Button.StateSelected = self.cl_subtitlesEnabled and true or false
    end
end

function GuiManager.refreshFmGui( self )
    if Widgets.Header.FmButton then
        local hasAntenna = FmManager and FmManager.hasAntenna( self )
        Widgets.Header.FmButton.Enabled = not hasAntenna
        Widgets.Header.FmButton.StateSelected = ( not hasAntenna and self.cl_fmEnabled ) and true or false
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

function GuiManager.cl_updateRadioInfo( self, data )
    if not self.tracks then
        self.cl_pendingRadioInfo = data
        return
    end
    TrackManager.applyRadioInfo( self, data, function()
        self.cl_currentActiveSubIndex = nil
        self.cl_subtitleManualScrollAt = -math.huge
        self.cl_subtitleScrollDragging = false
        self.cl_subtitleScrollCurrent = nil
        self.cl_subtitleScrollTarget = nil
        self.cl_subtitleManualTarget = nil
        self.cl_subtitlesTrackKey = nil
        self.cl_guiSubtitlesTrackKey = nil
        self.cl_subtitlesChecked = false
        if self.cl_jsonGui then
            GuiManager.refreshPlaybackGui( self )
            GuiManager.refreshPlayIcon( self )
            GuiManager.refreshShuffleIcon( self )
            GuiManager.refreshRepeatIcon( self )
            GuiManager.refreshTrackProgress( self )
            GuiManager.refreshFmGui( self )
            GuiManager.refreshSubtitleGui( self )
            if self.cl_subtitlesEnabled then
                GuiManager.refreshSubtitleGrid( self, true, true )
            else
                GuiManager.refreshPlaylistGrid( self )
                GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "", true )
            end
        end
    end )
end

function GuiManager.cl_changeTrack( self, newTrack )
    if not newTrack or newTrack == "" then return end
    if TrackManager.changeTrack( self, newTrack ) then
        self.cl_subtitlesChecked = true
        self.cl_lastSignText = nil
        self.cl_currentActiveSubIndex = nil
        self.cl_subtitleManualScrollAt = -math.huge
        self.cl_subtitleScrollDragging = false
        self.cl_subtitleScrollCurrent = nil
        self.cl_subtitleScrollTarget = nil
        self.cl_subtitleManualTarget = nil
        self.cl_subtitlesTrackKey = newTrack
        self.cl_guiSubtitlesTrackKey = nil
        if not self.cl_fmEnabled then
            TrackManager.updateAudioEffect( self, getShouldPlay( self ) )
        end
        if self.cl_jsonGui then
            GuiManager.refreshPlaybackGui( self )
            GuiManager.refreshTrackProgress( self )
            if self.cl_subtitlesEnabled and not self.cl_fmEnabled then
                GuiManager.refreshSubtitleGrid( self, true, true )
            else
                GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "", true )
            end
        end
    end
end

function GuiManager.cl_changePlayState( self, newState )
    self.cl_playState = newState and true or false
    if not self.cl_fmEnabled then
        TrackManager.updateAudioEffect( self, getShouldPlay( self ) )
    end
    if self.cl_jsonGui then
        GuiManager.refreshPlayIcon( self )
    end
end

function GuiManager.cl_changePlaylist( self, newPlaylist )
    if newPlaylist and newPlaylist ~= "" then
        self.cl_currentPlaylist = newPlaylist
        if self.cl_shuffle then
            TrackManager.rebuildShuffleQueue( self, GuiManager.getActiveTracks( self ) )
        end
        if self.cl_jsonGui then
            GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
        end
    end
end

function GuiManager.cl_changeFmMode( self, state )
    local enabled = state and true or false
    if self.cl_fmEnabled == enabled then return end

    self.cl_fmEnabled = enabled
    self.cl_fmCurrentTrack = nil
    self.cl_fmTrackPosition = nil
    self.cl_lastFmUiKey = nil
    self.cl_lastFmListSig = nil
    self.cl_lastSignText = nil
    self.cl_currentActiveSubIndex = nil
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_subtitlesTrackKey = nil
    self.cl_guiSubtitlesTrackKey = nil
    self.cl_subtitlesChecked = false

    TrackManager.destroyEffect( self )
    if hasSpeakersSupport( self ) then
        SpeakerManager.destroy( self )
    end
    if not self.cl_fmEnabled and TrackManager.hasRealTrack( self ) then
        TrackManager.createEffect( self, self.cl_currentAudio )
    end

    if self.cl_jsonGui then
        GuiManager.refreshFmGui( self )
        GuiManager.refreshSubtitleGui( self )
        GuiManager.refreshPlayIcon( self )
        GuiManager.refreshPlaybackGui( self )
        GuiManager.refreshTrackProgress( self )
        if self.cl_subtitlesEnabled then
            GuiManager.refreshSubtitleGrid( self, true, true )
        else
            GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
        end
    end
end

function GuiManager.cl_changeFmFrequency( self, freq )
    if self.cl_fmFrequency == freq then return end
    self.cl_fmFrequency = freq
    self.cl_fmTrackPosition = nil
    self.cl_lastSignText = nil
    self.cl_currentActiveSubIndex = nil
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_subtitlesTrackKey = nil
    self.cl_guiSubtitlesTrackKey = nil
    self.cl_subtitlesChecked = false
    if self.cl_jsonGui and self.cl_fmEnabled then
        GuiManager.refreshPlaybackGui( self )
        if self.cl_subtitlesEnabled then
            GuiManager.refreshSubtitleGrid( self, true, true )
        else
            GuiManager.refreshFmGrid( self, self.cl_currentSearch or "", true )
        end
    end
end

function GuiManager.cl_onInteract( self, char, state )
    if not state then
        return
    end

    if FmManager and FmManager.hasAntenna( self ) and self.cl_fmEnabled then
        self.cl_fmEnabled = false
        self.cl_fmCurrentTrack = nil
        self.cl_lastFmUiKey = nil
        if self.hasServerPlaybackSync then
            self.network:sendToServer( "sv_changeFmMode", false )
        end
    end
    self.cl_lastFmListSig = nil
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_guiSubtitlesTrackKey = nil

    self.cl_currentSearch = ""
    if Widgets.Header.Search then
        Widgets.Header.Search.Caption = "#{SEARCH}"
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
    GuiManager.refreshFmGui( self )

    if Widgets.Header.SubTitle then
        if self.interactable and ( self.maxChildCount or 0 ) > 0 then
            Widgets.Header.SubTitle.Caption = #self.interactable:getChildren() .. " / " .. self.maxChildCount
        else
            Widgets.Header.SubTitle.Caption = "Music is always nearby"
        end
    end

    local itemUuid = nil
    if self.tool and sm.exists( self.tool ) then
        itemUuid = PORTABLE_RADIO_UUID
    elseif self.shape and sm.exists( self.shape ) then
        itemUuid = self.shape.uuid
    end

    if itemUuid and Widgets.Header.Icon then
        local resource, group, name = sm.gui.getItemIconFromUuid( itemUuid )
        Widgets.Header.Icon.ImageResource = resource or ""
        Widgets.Header.Icon.ImageGroup = group or ""
        Widgets.Header.Icon.ImageName = name or ""
    end

    if Widgets.Views.TrackList then
        Widgets.Views.TrackList.Visible = not self.cl_subtitlesEnabled
    end
    if Widgets.Views.SubtitleHolder then
        Widgets.Views.SubtitleHolder.Visible = self.cl_subtitlesEnabled and true or false
    end

    if self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self, true, true )
    else
        GuiManager.refreshPlaylistGrid( self )
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end

    self.cl_jsonGui:render( GUI_JSON )
end

function GuiManager.cl_onSearchPressed( self, name )
    if Widgets.Header.Search and Widgets.Header.Search.Caption == "#{SEARCH}" then
        Widgets.Header.Search.Caption = ""
        self.cl_currentSearch = ""
        GuiManager.refreshTrackGrid( self, "" )
        if self.cl_jsonGui then
            self.cl_jsonGui:render( GUI_JSON )
        end
    end
end

function GuiManager.cl_onSearchTextEdit( self, name, text )
    self.cl_currentSearch = trimSearchQuery( text )
    GuiManager.refreshTrackGrid( self, self.cl_currentSearch )
end

function GuiManager.cl_onSearchTextEnter( self, name, text )
    self.cl_currentSearch = trimSearchQuery( text )
    if self.cl_currentSearch == "" and Widgets.Header.Search then
        Widgets.Header.Search.Caption = "#{SEARCH}"
        if self.cl_jsonGui then
            self.cl_jsonGui:render( GUI_JSON )
        end
    end
    GuiManager.refreshTrackGrid( self, self.cl_currentSearch )
end

function GuiManager.cl_onUpdate( self, dt )
    if self.cl_pendingRadioInfo and self.tracks then
        local pending = self.cl_pendingRadioInfo
        self.cl_pendingRadioInfo = nil
        GuiManager.cl_updateRadioInfo( self, pending )
    end

    self.cl_elapsedTime = ( self.cl_elapsedTime or 0 ) + dt

    if self.cl_subtitleScrollDragging then
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0
    end

    local shouldPlay = getShouldPlay( self )

    if self.cl_fmEnabled then
        local actualPlay, signal = false, nil
        if FmManager then
            FmManager.clearSender( self )
            actualPlay, signal = FmManager.updateReceiver( self, shouldPlay, dt, function()
                if hasSpeakersSupport( self ) then
                    SpeakerManager.destroy( self )
                end
            end )
        end

        if hasSpeakersSupport( self ) then
            SpeakerManager.update( self, actualPlay )
        end

        local fmTrack = signal and signal.track or nil
        local fmPos = self.cl_fmTrackPosition
        if fmPos == nil then
            fmPos = ( signal and signal.position ) or 0
        end

        GuiManager.updateSignsPlayback( self, actualPlay, fmTrack, fmPos )

        if self.cl_jsonGui then
            if FmManager then
                local stations = FmManager.getStations()
                local sigParts = {}
                for _, st in ipairs( stations ) do
                    local s = st.signal
                    table.insert( sigParts, tostring( st.frequency ) .. ":" .. tostring( s and s.track ) .. ":" .. tostring( s and s.playState ) )
                end
                local listSig = table.concat( sigParts, "|" )
                if listSig ~= self.cl_lastFmListSig then
                    self.cl_lastFmListSig = listSig
                    GuiManager.refreshFmGrid( self, self.cl_currentSearch or "", true )
                end
            end

            local fmSigKey = tostring( self.cl_fmFrequency ) .. ":" .. tostring( fmTrack )
            if fmSigKey ~= self.cl_lastFmUiKey then
                self.cl_lastFmUiKey = fmSigKey
                GuiManager.refreshPlaybackGui( self )
            end

            PlaybackControls.Progress.Handle.Visible = false
            if self.cl_progressSlider and self.cl_progressSlider.widgets.progress then
                self.cl_progressSlider.widgets.progress.Visible = false
            end

            if signal then
                local info = TrackManager.getTrackInfo( self, signal.track )
                local dur = info.Duration or 0
                PlaybackControls.Progress.Time.Caption = dur > 0
                    and ( TrackManager.formatTime( fmPos ) .. " / " .. TrackManager.formatTime( dur ) )
                    or "LIVE"
            else
                PlaybackControls.Progress.Time.Caption = "No signal"
            end

            if self.cl_subtitlesEnabled then
                if fmTrack ~= self.cl_guiSubtitlesTrackKey then
                    self.cl_currentActiveSubIndex = nil
                    self.cl_subtitleManualScrollAt = -math.huge
                    self.cl_subtitleScrollCurrent = nil
                    self.cl_subtitleScrollTarget = nil
                    self.cl_subtitleManualTarget = nil
                    GuiManager.refreshSubtitleGrid( self, true, true )
                elseif actualPlay and self.cl_parsedSubtitles and #self.cl_parsedSubtitles > 0 then
                    local currentIdx = findActiveSubtitleIndex( self.cl_parsedSubtitles, fmPos )
                    if currentIdx ~= self.cl_currentActiveSubIndex then
                        self.cl_currentActiveSubIndex = currentIdx
                        GuiManager.refreshSubtitleGrid( self, false, false )
                    end
                end
                updateSubtitleScroll( self, dt, self.cl_parsedSubtitles, fmPos, actualPlay )
            end

            self.cl_jsonGui:render( GUI_JSON )
        end
        return
    end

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

    if FmManager then
        FmManager.cl_updateSender( self, shouldPlay )
    end

    if hasSpeakersSupport( self ) then
        SpeakerManager.update( self, shouldPlay )
    end

    GuiManager.updateSignsPlayback( self, shouldPlay, self.cl_currentAudio, self.cl_trackPosition or 0 )

    if not self.cl_jsonGui then
        return
    end

    GuiManager.refreshTrackProgress( self )

    if self.cl_subtitlesEnabled then
        if shouldPlay and self.cl_parsedSubtitles then
            local currentIdx = findActiveSubtitleIndex( self.cl_parsedSubtitles, self.cl_trackPosition or 0 )

            if currentIdx ~= self.cl_currentActiveSubIndex then
                self.cl_currentActiveSubIndex = currentIdx
                GuiManager.refreshSubtitleGrid( self, false, false )
            end
        end
        updateSubtitleScroll( self, dt, self.cl_parsedSubtitles, self.cl_trackPosition or 0, shouldPlay )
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
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_guiSubtitlesTrackKey = nil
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
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_guiSubtitlesTrackKey = nil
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

        if self.cl_fmEnabled then
            self.cl_fmEnabled = false
            self.cl_fmCurrentTrack = nil
            self.cl_fmTrackPosition = nil
            self.cl_lastFmUiKey = nil
            self.cl_lastSignText = nil
            self.cl_subtitlesTrackKey = nil
            self.cl_guiSubtitlesTrackKey = nil
            self.cl_subtitlesChecked = false
            self.cl_currentActiveSubIndex = nil
            self.cl_subtitleScrollCurrent = nil
            self.cl_subtitleScrollTarget = nil
            self.cl_subtitleManualTarget = nil
            TrackManager.destroyEffect( self )
            if hasSpeakersSupport( self ) then
                SpeakerManager.destroy( self )
            end
            if TrackManager.hasRealTrack( self ) then
                TrackManager.createEffect( self, self.cl_currentAudio )
            else
                self.cl_playState = false
            end
            if self.hasServerPlaybackSync then
                self.network:sendToServer( "sv_changeFmMode", false )
                if not TrackManager.hasRealTrack( self ) then
                    self.network:sendToServer( "sv_changePlayState", false )
                end
            end
            GuiManager.refreshFmGui( self )
            GuiManager.refreshPlayIcon( self )
            GuiManager.refreshPlaybackGui( self )
            GuiManager.refreshTrackProgress( self )
        end

        if self.hasServerPlaybackSync then
            self.network:sendToServer( "sv_changePlaylist", playlist.Key )
        end

        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end
end

function GuiManager.cl_onTrackClick( self, name )
    local index = tonumber( string.match( name, "Button_(%d+)" ) )
    if not index then return end

    if self.cl_fmEnabled then
        local freq = self.cl_currentFmFreqs and self.cl_currentFmFreqs[ index ]
        if freq == nil then return end

        self.cl_fmFrequency = freq
        self.cl_fmTrackPosition = nil
        self.cl_lastSignText = nil
        self.cl_subtitlesTrackKey = nil
        self.cl_guiSubtitlesTrackKey = nil
        self.cl_subtitlesChecked = false
        self.cl_currentActiveSubIndex = nil
        self.cl_subtitleManualScrollAt = -math.huge
        self.cl_subtitleScrollCurrent = nil
        self.cl_subtitleScrollTarget = nil
        self.cl_subtitleManualTarget = nil
        self.cl_playState = true

        if self.hasServerPlaybackSync then
            self.network:sendToServer( "sv_changeFmFrequency", freq )
            self.network:sendToServer( "sv_changePlayState", true )
        end

        GuiManager.refreshPlayIcon( self )
        GuiManager.refreshPlaybackGui( self )
        GuiManager.refreshFmGrid( self, self.cl_currentSearch or "", true )
        return
    end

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

        self.cl_lastSignText = nil
        GuiManager.updateSignsPlayback( self, shouldPlay, trackKey, self.cl_trackPosition or 0 )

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
        print( "(Custom Radio / Radio Mod) Track changed to: " .. tostring( trackKey ) )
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

    self.cl_subtitlesChecked = true
    self.cl_lastSignText = nil
    self.cl_currentActiveSubIndex = nil
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_subtitlesTrackKey = trackKey
    self.cl_guiSubtitlesTrackKey = nil

    GuiManager.updateSignsPlayback( self, shouldPlay, trackKey, self.cl_trackPosition or 0 )

    if self.hasServerPlaybackSync then
        self.network:sendToServer( "sv_changeTrack", trackKey )
        self.network:sendToServer( "sv_changePlayState", true )
    end

    GuiManager.refreshPlaybackGui( self )
    GuiManager.refreshPlayIcon( self )
    GuiManager.refreshTrackProgress( self )
    if self.cl_jsonGui and self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self, true, true )
    else
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "", true )
    end
end

function GuiManager.cl_onPlayClick( self )
    if self.cl_fmEnabled then
        self.cl_playState = not self.cl_playState
        if self.hasServerPlaybackSync then
            self.network:sendToServer( "sv_changePlayState", self.cl_playState )
        end
        GuiManager.refreshPlayIcon( self )
        return
    end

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

    self.cl_lastSignText = nil
    GuiManager.updateSignsPlayback( self, shouldPlay, self.cl_currentAudio, self.cl_trackPosition or 0 )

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

function GuiManager.cl_onFmClick( self )
    self.cl_fmEnabled = not self.cl_fmEnabled
    self.cl_fmCurrentTrack = nil
    self.cl_fmTrackPosition = nil
    self.cl_lastFmUiKey = nil
    self.cl_lastFmListSig = nil
    self.cl_lastSignText = nil
    self.cl_currentActiveSubIndex = nil
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil
    self.cl_subtitlesTrackKey = nil
    self.cl_guiSubtitlesTrackKey = nil
    self.cl_subtitlesChecked = false

    TrackManager.destroyEffect( self )
    if hasSpeakersSupport( self ) then
        SpeakerManager.destroy( self )
    end

    if not self.cl_fmEnabled then
        if TrackManager.hasRealTrack( self ) then
            TrackManager.createEffect( self, self.cl_currentAudio )
        else
            self.cl_playState = false
        end
    end

    if self.hasServerPlaybackSync then
        self.network:sendToServer( "sv_changeFmMode", self.cl_fmEnabled )
        if not self.cl_fmEnabled and not TrackManager.hasRealTrack( self ) then
            self.network:sendToServer( "sv_changePlayState", false )
        end
    end

    GuiManager.refreshFmGui( self )
    GuiManager.refreshSubtitleGui( self )
    GuiManager.refreshPlayIcon( self )
    GuiManager.refreshPlaybackGui( self )
    GuiManager.refreshTrackProgress( self )
    if self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self, true, true )
    else
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end
end

function GuiManager.cl_onHorizontalSliderHandlePressed( self, _, x, y, buttonId )
    if self.cl_fmEnabled or not self.cl_progressSlider or not self.cl_jsonGui or ( self.cl_trackDuration or 0 ) <= 0 then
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
    self.cl_lastUserSeekAt = self.cl_elapsedTime or 0
    TrackManager.seekTo( self, time )
    if hasSpeakersSupport( self ) then
        SpeakerManager.seek( self, self.cl_trackPosition )
    end

    self.network:sendToServer( "sv_seekTrack", self.cl_trackPosition )

    GuiManager.refreshTrackProgress( self )
    if self.cl_jsonGui and self.cl_subtitlesEnabled then
        self.cl_subtitleManualScrollAt = -math.huge
        self.cl_subtitleManualTarget = nil
        GuiManager.refreshSubtitleGrid( self, true, false )
    end
end

function GuiManager.cl_seekTrack( self, positionMs )
    TrackManager.seekTo( self, positionMs )
    if hasSpeakersSupport( self ) then
        SpeakerManager.seek( self, self.cl_trackPosition )
    end

    GuiManager.refreshTrackProgress( self )
    if self.cl_jsonGui and self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self, false, false )
    end
end

function GuiManager.sv_seekTrack( self, positionMs, player )
    TrackManager.sv_seekTrack( self, positionMs, player )
end

function GuiManager.sv_changeShuffle( self, state )
    TrackManager.sv_changeShuffle( self, state )
end

function GuiManager.sv_changeRepeatMode( self, mode )
    TrackManager.sv_changeRepeatMode( self, mode )
end

function GuiManager.cl_onBackClick( self )
    if self.cl_fmEnabled then return end

    TrackManager.changeSound( self, -1, GuiManager.getActiveTracks( self ), function( track )
        GuiManager.selectTrack( self, track )
    end )
end

function GuiManager.cl_onNextClick( self )
    if self.cl_fmEnabled then return end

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
    self.cl_subtitleManualScrollAt = -math.huge
    self.cl_subtitleScrollDragging = false
    self.cl_subtitleScrollCurrent = nil
    self.cl_subtitleScrollTarget = nil
    self.cl_subtitleManualTarget = nil

    if Widgets.Views.TrackList then
        Widgets.Views.TrackList.Visible = not self.cl_subtitlesEnabled
    end
    if Widgets.Views.SubtitleHolder then
        Widgets.Views.SubtitleHolder.Visible = self.cl_subtitlesEnabled
    end

    GuiManager.refreshSubtitleGui( self )

    if self.cl_subtitlesEnabled then
        GuiManager.refreshSubtitleGrid( self, true, true )
    else
        GuiManager.refreshPlaylistGrid( self )
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end
end

function GuiManager.cl_onSubtitleLineClick( self, name )
    if self.cl_fmEnabled then
        return
    end

    local index = tonumber( string.match( name, "SubLine_(%d+)" ) )
    if not index or not self.cl_parsedSubtitles then return end

    local cue = self.cl_parsedSubtitles[ index ]
    if cue then
        self.cl_subtitleManualScrollAt = -math.huge
        self.cl_subtitleScrollDragging = false
        self.cl_subtitleManualTarget = nil
        local targetMs = cue.start or cue.startMs or 0
        GuiManager.seekToTime( self, targetMs )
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
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0

        local prevVisual = self.cl_subtitleScrollCurrent
        if prevVisual == nil then
            prevVisual = getGridScroll( grid )
        end

        if self.cl_subtitleManualTarget ~= nil then
            restoreGridScroll( grid, self.cl_subtitleManualTarget )
        end

        grid:handleScroll( scrollValue )
        self.cl_subtitleManualTarget = getGridScroll( grid )
        self.cl_subtitleScrollTarget = nil
        self.cl_subtitleScrollCurrent = prevVisual
        restoreGridScroll( grid, prevVisual )
    end
end

function GuiManager.cl_onSubtitleScrollButtonPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then
        self.cl_subtitleScrollDragging = true
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0
        self.cl_subtitleManualTarget = nil
        self.cl_subtitleScrollTarget = nil
        grid:handleScrollButtonPressed( x, y )
        self.cl_subtitleScrollCurrent = getGridScroll( grid )
    end
end

function GuiManager.cl_onSubtitleScrollButtonReleased( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then
        self.cl_subtitleScrollDragging = false
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0
        self.cl_subtitleManualTarget = nil
        self.cl_subtitleScrollTarget = nil
        grid:handleScrollButtonReleased( x, y )
        self.cl_subtitleScrollCurrent = getGridScroll( grid )
    end
end

function GuiManager.cl_onSubtitleScrollButtonDrag( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0
        self.cl_subtitleManualTarget = nil
        self.cl_subtitleScrollTarget = nil
        grid:handleScrollButtonDrag( x, y )
        self.cl_subtitleScrollCurrent = getGridScroll( grid )
    end
end

function GuiManager.cl_onSubtitleScrollBarPressed( self, _, x, y )
    local grid = self.cl_gridViews[ "Subtitle" ]
    if grid then
        self.cl_subtitleManualScrollAt = self.cl_elapsedTime or 0
        self.cl_subtitleManualTarget = nil
        self.cl_subtitleScrollTarget = nil
        grid:handleScrollBarPressed( x, y )
        self.cl_subtitleScrollCurrent = getGridScroll( grid )
    end
end