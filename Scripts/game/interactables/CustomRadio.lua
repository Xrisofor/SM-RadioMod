dofile( "$CONTENT_DATA/Scripts/game/managers/FmManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SubtitleManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SignManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/ScManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SpeakerManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/GuiManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/TrackManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/Utilities.lua" )

CustomRadio = class()

CustomRadio.poseWeightCount = 1
CustomRadio.maxParentCount = 1
CustomRadio.maxChildCount = 15

CustomRadio.colorNormal = sm.color.new( 0x6238f7ff )
CustomRadio.colorHighlight = sm.color.new( 0x864ff2ff )

CustomRadio.connectionInput = sm.interactable.connectionType.logic + sm.interactable.connectionType.seated + ( sm.interactable.connectionType.composite or 0 )
CustomRadio.connectionOutput = sm.interactable.connectionType.logic
CustomRadio.componentType = "customRadio"

function CustomRadio.server_onCreate( self )
    TrackManager.sv_onCreate( self )
    ScManager.sv_onCreate( self )
end

function CustomRadio.server_onSave( self )
    TrackManager.sv_onSave( self )
end

function CustomRadio.server_onFixedUpdate( self, dt )
    TrackManager.sv_onFixedUpdate( self, dt )
    ScManager.sv_onFixedUpdate( self, dt )
end

function CustomRadio.sv_changeTrack( self, trackKey )
    TrackManager.sv_changeTrack( self, trackKey )
end

function CustomRadio.sv_changePlayState( self, state )
    TrackManager.sv_changePlayState( self, state )
end

function CustomRadio.sv_changePlaylist( self, playlistKey )
    TrackManager.sv_changePlaylist( self, playlistKey )
end

function CustomRadio.sv_changeFmMode( self, state )
    TrackManager.sv_changeFmMode( self, state )
end

function CustomRadio.sv_changeFmFrequency( self, freq )
    TrackManager.sv_changeFmFrequency( self, freq )
end

function CustomRadio.sv_getRadioInfo( self, _, player )
    TrackManager.sv_getRadioInfo( self, player )
end

function CustomRadio.sv_seekTrack( self, positionMs, player )
    GuiManager.sv_seekTrack( self, positionMs, player )
end

function CustomRadio.sv_changeShuffle( self, state )
    GuiManager.sv_changeShuffle( self, state )
end

function CustomRadio.sv_changeRepeatMode( self, mode )
    GuiManager.sv_changeRepeatMode( self, mode )
end

function CustomRadio.sv_updateSigns( self, text )
    SignManager.sv_updateSigns( self, text )
end

function CustomRadio.client_onCreate( self )
    self.hasServerPlaybackSync = true

    TrackManager.cl_onCreate( self )
    GuiManager.cl_onCreate( self )
    SpeakerManager.cl_onCreate( self )
    FmManager.cl_onCreate( self )

    self.network:sendToServer( "sv_getRadioInfo" )
end

function CustomRadio.client_onInteract( self, char, state )
    GuiManager.cl_onInteract( self, char, state )
end

function CustomRadio.cl_remoteInteract( self )
    local player = sm.localPlayer.getPlayer()
    local char = player and player.character or nil
    GuiManager.cl_onInteract( self, char, true )
end

function CustomRadio.client_onUpdate( self, dt )
    GuiManager.cl_onUpdate( self, dt )
end

function CustomRadio.client_onDestroy( self )
    FmManager.cl_onDestroy( self )
    SpeakerManager.destroy( self )
    TrackManager.destroyEffect( self )
    GuiManager.cl_onDestroy( self )
end

function CustomRadio.cl_updateRadioInfo( self, data )
    GuiManager.cl_updateRadioInfo( self, data )
end

function CustomRadio.cl_changeTrack( self, newTrack )
    GuiManager.cl_changeTrack( self, newTrack )
end

function CustomRadio.cl_changePlayState( self, newState )
    GuiManager.cl_changePlayState( self, newState )
end

function CustomRadio.cl_changePlaylist( self, newPlaylist )
    GuiManager.cl_changePlaylist( self, newPlaylist )
end

function CustomRadio.cl_changeFmMode( self, state )
    GuiManager.cl_changeFmMode( self, state )
end

function CustomRadio.cl_changeFmFrequency( self, freq )
    GuiManager.cl_changeFmFrequency( self, freq )
end

function CustomRadio.cl_onClose( self )
    GuiManager.cl_onClose( self )
end

function CustomRadio.cl_onTrackScroll( self, _, scrollValue )
    GuiManager.cl_onTrackScroll( self, _, scrollValue )
end

function CustomRadio.cl_onTrackScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonPressed( self, _, x, y )
end

function CustomRadio.cl_onTrackScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonReleased( self, _, x, y )
end

function CustomRadio.cl_onTrackScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonDrag( self, _, x, y )
end

function CustomRadio.cl_onTrackScrollBarPressed( self, _, x, y )
    GuiManager.cl_onTrackScrollBarPressed( self, _, x, y )
end

function CustomRadio.cl_onPlaylistScroll( self, _, scrollValue )
    GuiManager.cl_onPlaylistScroll( self, _, scrollValue )
end

function CustomRadio.cl_onPlaylistScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonPressed( self, _, x, y )
end

function CustomRadio.cl_onPlaylistScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonReleased( self, _, x, y )
end

function CustomRadio.cl_onPlaylistScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonDrag( self, _, x, y )
end

function CustomRadio.cl_onPlaylistScrollBarPressed( self, _, x, y )
    GuiManager.cl_onPlaylistScrollBarPressed( self, _, x, y )
end

function CustomRadio.cl_onSubtitleScroll( self, _, scrollValue )
    GuiManager.cl_onSubtitleScroll( self, _, scrollValue )
end

function CustomRadio.cl_onSubtitleScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onSubtitleScrollButtonPressed( self, _, x, y )
end

function CustomRadio.cl_onSubtitleScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onSubtitleScrollButtonReleased( self, _, x, y )
end

function CustomRadio.cl_onSubtitleScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onSubtitleScrollButtonDrag( self, _, x, y )
end

function CustomRadio.cl_onSubtitleScrollBarPressed( self, _, x, y )
    GuiManager.cl_onSubtitleScrollBarPressed( self, _, x, y )
end

function CustomRadio.cl_onSubtitleLineClick( self, name )
    GuiManager.cl_onSubtitleLineClick( self, name )
end

function CustomRadio.cl_onSearchPressed( self, name, x, y, buttonId )
    GuiManager.cl_onSearchPressed( self, name )
end

function CustomRadio.cl_onSearchTextEdit( self, name, text )
    GuiManager.cl_onSearchTextEdit( self, name, text )
end

function CustomRadio.cl_onSearchTextEnter( self, name, text )
    GuiManager.cl_onSearchTextEnter( self, name, text )
end

function CustomRadio.cl_onTrackClick( self, name )
    GuiManager.cl_onTrackClick( self, name )
end

function CustomRadio.cl_onPlaylistClick( self, name )
    GuiManager.cl_onPlaylistClick( self, name )
end

function CustomRadio.cl_onPlayClick( self, _ )
    GuiManager.cl_onPlayClick( self )
end

function CustomRadio.cl_onBackClick( self, _ )
    GuiManager.cl_onBackClick( self )
end

function CustomRadio.cl_onNextClick( self, _ )
    GuiManager.cl_onNextClick( self )
end

function CustomRadio.cl_onShuffleClick( self, _ )
    GuiManager.cl_onShuffleClick( self )
end

function CustomRadio.cl_onRepeatClick( self, _ )
    GuiManager.cl_onRepeatClick( self )
end

function CustomRadio.cl_onFmClick( self, _ )
    GuiManager.cl_onFmClick( self )
end

function CustomRadio.cl_onHorizontalSliderHandlePressed( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandlePressed( self, name, x, y, buttonId )
end

function CustomRadio.cl_onHorizontalSliderHandleReleased( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandleReleased( self, name, x, y, buttonId )
end

function CustomRadio.cl_onHorizontalSliderHandleDrag( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandleDrag( self, name, x, y, buttonId )
end

function CustomRadio.cl_seekTrack( self, positionMs )
    GuiManager.cl_seekTrack( self, positionMs )
end

function CustomRadio.cl_changeShuffle( self, state )
    GuiManager.cl_changeShuffle( self, state )
end

function CustomRadio.cl_changeRepeatMode( self, mode )
    GuiManager.cl_changeRepeatMode( self, mode )
end

function CustomRadio.cl_onVolumeSliderHandlePressed( self, name, x, y, buttonId )
    GuiManager.cl_onVolumeSliderHandlePressed( self, name, x, y, buttonId )
end

function CustomRadio.cl_onVolumeSliderHandleDrag( self, name, x, y, buttonId )
    GuiManager.cl_onVolumeSliderHandleDrag( self, name, x, y, buttonId )
end

function CustomRadio.cl_onVolumeSliderHandleReleased( self, name, x, y, buttonId )
    GuiManager.cl_onVolumeSliderHandleReleased( self, name, x, y, buttonId )
end

function CustomRadio.cl_onVolumeMuteClick( self, _ )
    GuiManager.cl_onVolumeMuteClick( self )
end

function CustomRadio.cl_onSubtitleClick( self, _ )
    GuiManager.cl_onSubtitleClick( self )
end