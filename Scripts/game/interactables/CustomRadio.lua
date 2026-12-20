-- (c) Xrisofor / https://github.com/Xrisofor/SM-RadioMod
-- Some parts were written with assistance from Google Gemini

dofile( "$CONTENT_DATA/Scripts/game/managers/FmManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SubtitleManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SignManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/ScManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SpeakerManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/GuiManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/TrackManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/PortableManager.lua" )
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
    local isNew = ( self.storage and self.storage:load() == nil )
    TrackManager.sv_onCreate( self )
    ScManager.sv_onCreate( self )
    PortableManager.sv_onShapeCreate( self, isNew )
end

function CustomRadio.server_onSave( self )
    TrackManager.sv_onSave( self )
end

function CustomRadio.server_onUnload( self )
    self.sv_unloaded = true
    TrackManager.sv_onSave( self )
end

function CustomRadio.server_onExplosion( self )
    self.sv_combatDestroyTick = sm.game.getCurrentTick()
end

function CustomRadio.server_onMelee( self )
    self.sv_combatDestroyTick = sm.game.getCurrentTick()
end

function CustomRadio.server_onDestroy( self )
    PortableManager.sv_onShapeDestroy( self )
end

function CustomRadio.server_onFixedUpdate( self, dt )
    TrackManager.sv_onFixedUpdate( self, dt )
    ScManager.sv_onFixedUpdate( self, dt )
    PortableManager.sv_onShapeFixedUpdate( self )
end

function CustomRadio.sv_getRadioInfo( self, _, player )
    TrackManager.sv_getRadioInfo( self, player )
end

CustomRadio.sv_updateSigns = SignManager.sv_updateSigns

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
    if data and data.placedByPlayerId then
        PortableManager.cl_onShapePlaced( data.placedByPlayerId )
    end
    GuiManager.cl_updateRadioInfo( self, data )
end

local TRACK_SV_CALLBACKS = {
    "sv_changeTrack",
    "sv_changePlayState",
    "sv_changePlaylist",
    "sv_changeFmMode",
    "sv_changeFmFrequency",
}

for _, name in ipairs( TRACK_SV_CALLBACKS ) do
    CustomRadio[ name ] = TrackManager[ name ]
end

local GUI_CALLBACKS = {
    "sv_seekTrack",
    "sv_changeShuffle",
    "sv_changeRepeatMode",
    "cl_changeTrack",
    "cl_changePlayState",
    "cl_changePlaylist",
    "cl_changeFmMode",
    "cl_changeFmFrequency",
    "cl_onClose",
    "cl_onTrackScroll",
    "cl_onTrackScrollButtonPressed",
    "cl_onTrackScrollButtonReleased",
    "cl_onTrackScrollButtonDrag",
    "cl_onTrackScrollBarPressed",
    "cl_onPlaylistScroll",
    "cl_onPlaylistScrollButtonPressed",
    "cl_onPlaylistScrollButtonReleased",
    "cl_onPlaylistScrollButtonDrag",
    "cl_onPlaylistScrollBarPressed",
    "cl_onSubtitleScroll",
    "cl_onSubtitleScrollButtonPressed",
    "cl_onSubtitleScrollButtonReleased",
    "cl_onSubtitleScrollButtonDrag",
    "cl_onSubtitleScrollBarPressed",
    "cl_onSubtitleLineClick",
    "cl_onSearchPressed",
    "cl_onSearchTextEdit",
    "cl_onSearchTextEnter",
    "cl_onTrackClick",
    "cl_onPlaylistClick",
    "cl_onPlayClick",
    "cl_onBackClick",
    "cl_onNextClick",
    "cl_onShuffleClick",
    "cl_onRepeatClick",
    "cl_onFmClick",
    "cl_onHorizontalSliderHandlePressed",
    "cl_onHorizontalSliderHandleReleased",
    "cl_onHorizontalSliderHandleDrag",
    "cl_seekTrack",
    "cl_changeShuffle",
    "cl_changeRepeatMode",
    "cl_onVolumeSliderHandlePressed",
    "cl_onVolumeSliderHandleDrag",
    "cl_onVolumeSliderHandleReleased",
    "cl_onVolumeMuteClick",
    "cl_onSubtitleClick",
}

for _, name in ipairs( GUI_CALLBACKS ) do
    CustomRadio[ name ] = GuiManager[ name ]
end