SpeakerManager = class()

local SPEAKER_BROADCAST_UUIDS = {
    [tostring( sm.uuid.new( "99ae2a73-b28d-4b7c-a558-104ed1b59b1d" ) )] = true, -- obj_custom_radio_speaker
    [tostring( sm.uuid.new( "4f30498f-75ce-44de-adff-51a9fcf3614b" ) )] = true, -- obj_custom_dekotora_ledhorn
}

function SpeakerManager.cl_onCreate( self )
    self.cl_connectedSpeakers = {}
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

    self.cl_connectedSpeakers = speakers
    return speakers
end

function SpeakerManager.send( self, eventName, params )
    local speakers = SpeakerManager.getConnectedSpeakers( self )
    for _, speaker in ipairs( speakers ) do
        sm.event.sendToInteractable( speaker, eventName, params )
    end
end

function SpeakerManager.update( self, playState )
    local vol = self.cl_isMuted and 0.0 or ( self.cl_volume or 1.0 )

    SpeakerManager.send( self, "remote_radio_controller", {
        currentAudio = self.cl_currentAudio,
        currentPlayState = playState and true or false,
        currentPosition = self.cl_trackPosition or 0,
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