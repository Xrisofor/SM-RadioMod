dofile( "$CONTENT_DATA/Scripts/game/managers/GuiManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/TrackManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/Utilities.lua" )

GuiTest = class()

function GuiTest.server_onCreate(self)
    TrackManager.sv_onCreate(self)
end

function GuiTest.client_onCreate(self)
    TrackManager.cl_onCreate(self)
    GuiManager.cl_onCreate(self)
end

function GuiTest.client_onInteract(self, char, state)
    GuiManager.cl_onInteract(self, char, state)
end

function GuiTest.client_onUpdate( self, dt )
    GuiManager.cl_onUpdate(self, dt)
end

function GuiTest.client_onDestroy(self)
    GuiManager.cl_onDestroy(self)
end

function GuiTest.cl_onClose( self )
    GuiManager.cl_onClose(self)
end

function GuiTest.cl_onTrackScroll( self, _, scrollValue )
    GuiManager.cl_onTrackScroll( self, _, scrollValue )
end

function GuiTest.cl_onPlaylistScroll( self, _, scrollValue )
    GuiManager.cl_onPlaylistScroll( self, _, scrollValue )
end

function GuiTest.cl_onTrackScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonPressed( self, _, x, y )
end

function GuiTest.cl_onPlaylistScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonPressed( self, _, x, y )
end

function GuiTest.cl_onTrackScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonReleased( self, _, x, y )
end

function GuiTest.cl_onPlaylistScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonReleased( self, _, x, y )
end

function GuiTest.cl_onTrackScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonDrag( self, _, x, y )
end

function GuiTest.cl_onPlaylistScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonDrag( self, _, x, y )
end

function GuiTest.cl_onTrackScrollBarPressed( self, _, x, y )
    GuiManager.cl_onTrackScrollBarPressed( self, _, x, y ) 
end

function GuiTest.cl_onPlaylistScrollBarPressed( self, _, x, y )
    GuiManager.cl_onPlaylistScrollBarPressed( self, _, x, y )
end

function GuiTest.cl_onSearchTextEdit( self, name, text )
    GuiManager.cl_onSearchTextEdit( self, name, text )
end

function GuiTest.cl_onSearchTextEnter( self, name, text )
    GuiManager.cl_onSearchTextEnter( self, name, text )
end

function GuiTest.cl_onTrackClick( self, name )
    GuiManager.cl_onTrackClick( self, name )
end

function GuiTest.cl_onPlaylistClick( self, name )
    GuiManager.cl_onPlaylistClick( self, name )
end

function GuiTest.cl_onPlayClick( self, _ )
    GuiManager.cl_onPlayClick( self )
end

function GuiTest.cl_onBackClick( self, _ )
    GuiManager.cl_onBackClick( self )
end

function GuiTest.cl_onNextClick( self, _ )
    GuiManager.cl_onNextClick( self )
end

function GuiTest.cl_onShuffleClick( self, _ )
    GuiManager.cl_onShuffleClick( self )
end

function GuiTest.cl_onRepeatClick( self, _ )
    GuiManager.cl_onRepeatClick( self )
end

function GuiTest.cl_onFmClick( self, _ )
    GuiManager.cl_onFmClick( self )
end

function GuiTest.cl_onHorizontalSliderHandlePressed( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandlePressed( self, name, x, y, buttonId )
end

function GuiTest.cl_onHorizontalSliderHandleReleased( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandleReleased( self, name, x, y, buttonId )
end

function GuiTest.cl_onHorizontalSliderHandleDrag( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandleDrag( self, name, x, y, buttonId )
end

function GuiTest.sv_seekTrack( self, positionMs )
    GuiManager.sv_seekTrack( self, positionMs )
end

function GuiTest.cl_seekTrack( self, positionMs )
    GuiManager.cl_seekTrack( self, positionMs )
end

function GuiTest.sv_changeShuffle( self, state )
    GuiManager.sv_changeShuffle( self, state )
end

function GuiTest.cl_changeShuffle( self, state )
    GuiManager.cl_changeShuffle( self, state )
end

function GuiTest.sv_changeRepeatMode( self, mode )
    GuiManager.sv_changeRepeatMode( self, mode )
end

function GuiTest.cl_changeRepeatMode( self, mode )
    GuiManager.cl_changeRepeatMode( self, mode )
end
