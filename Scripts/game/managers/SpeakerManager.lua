-- (c) Xrisofor / https://github.com/Xrisofor/SM-RadioMod
-- Some parts were written with assistance from Google Gemini

SpeakerManager = class()

function SpeakerManager.cl_onCreate( self )
end

function SpeakerManager.isSpeakerShape( shape )
    return shape ~= nil and SPEAKER_BROADCAST_UUIDS[ tostring( shape.uuid ) ] == true
end

function SpeakerManager.getConnectedSpeakers( self )
    if not self.interactable or not sm.exists( self.interactable ) then
        return {}
    end

    local speakers = {}
    for _, element in ipairs( self.interactable:getChildren() ) do
        if sm.exists( element ) then
            local shape = element:getShape()
            if SpeakerManager.isSpeakerShape( shape ) then
                table.insert( speakers, element )
            end
        end
    end

    return speakers
end

function SpeakerManager.send( self, eventName, params )
    for _, speaker in ipairs( SpeakerManager.getConnectedSpeakers( self ) ) do
        sm.event.sendToInteractable( speaker, eventName, params )
    end
end

function SpeakerManager.update( self, playState )
    local vol = self.cl_isMuted and 0.0 or ( self.cl_volume or 1.0 )
    local audio = self.cl_fmEnabled and self.cl_fmCurrentTrack or self.cl_currentAudio
    local pos = self.cl_fmEnabled and ( self.cl_fmTrackPosition or 0 ) or ( self.cl_trackPosition or 0 )

    SpeakerManager.send( self, "remote_radio_controller", {
        currentAudio = audio,
        currentPlayState = playState and true or false,
        currentPosition = pos,
        volume = vol,
    } )
end

function SpeakerManager.setVolume( self, volume )
    SpeakerManager.send( self, "remote_radio_controller_volume", volume or 1.0 )
end

function SpeakerManager.seek( self, positionMs )
    SpeakerManager.send( self, "remote_radio_controller_seek", positionMs or 0 )
end

function SpeakerManager.destroy( self )
    SpeakerManager.send( self, "remote_radio_controller_destroy", "" )
end