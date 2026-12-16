dofile( "$CONTENT_DATA/Scripts/game/managers/TrackManager.lua" )

CustomRadioSpeaker = class()

CustomRadioSpeaker.maxParentCount = 1
CustomRadioSpeaker.poseWeightCount = 1

CustomRadioSpeaker.colorNormal = sm.color.new( 0x6238f7ff )
CustomRadioSpeaker.colorHighlight = sm.color.new( 0x864ff2ff )

CustomRadioSpeaker.connectionInput = sm.interactable.connectionType.logic

local DRIFT_THRESHOLD_MS = 500
local END_MARGIN_MS = 300
local MIN_PLAYED_MS = 1000

function CustomRadioSpeaker.client_onCreate( self )
    self.cl_currentAudio = nil
    self.cl_playState = false
    self.cl_audio_effect = nil
    self.cl_trackPosition = 0
    self.cl_volume = 1.0
    self.cl_isMuted = false

    self.cl_ended = false
    self.cl_effectStarted = false
    self.cl_startPos = 0
end

function CustomRadioSpeaker.client_onFixedUpdate( self, timeStep )
    local parent = self.interactable:getSingleParent()
    if not sm.exists( parent ) then
        self:remote_radio_controller_destroy()
        return
    end

    if self.cl_playState and TrackManager.isValidEffect( self ) then
        self.cl_trackPosition = ( self.cl_trackPosition or 0 ) + ( timeStep or ( 1 / 40 ) ) * 1000
    end
end

function CustomRadioSpeaker:cl_startEffect( position )
    self.cl_trackPosition = position
    self.cl_startPos = position
    self.cl_effectStarted = true
    self.cl_audio_effect:start( position / 1000.0 )
    TrackManager.applyVolume( self )
    self.interactable:setPoseWeight( 0, 1 )
end

function CustomRadioSpeaker:cl_stopEffect()
    if TrackManager.isValidEffect( self ) and self.cl_audio_effect:isPlaying() then
        self.cl_audio_effect:stop()
    end
    self.cl_effectStarted = false
    self.interactable:setPoseWeight( 0, 0 )
end

function CustomRadioSpeaker.remote_radio_controller( self, params )
    local newAudio = params[ "currentAudio" ]
    local newState = params[ "currentPlayState" ]
    local newPosition = params[ "currentPosition" ] or 0
    local newVolume = params[ "volume" ]
    local duration = params[ "duration" ] or 0

    if newVolume ~= nil then
        self.cl_volume = newVolume
        self.cl_isMuted = false
    end

    local trackChanged = newAudio ~= self.cl_currentAudio

    if trackChanged then
        TrackManager.destroyEffect( self )
        self.cl_trackPosition = newPosition
        self.cl_ended = false
        self.cl_effectStarted = false
    end

    self.cl_currentAudio = newAudio
    self.cl_playState = newState

    local isRealTrack = newAudio ~= nil and newAudio ~= ""

    if not ( newState and isRealTrack ) then
        self:cl_stopEffect()
        return
    end

    if self.cl_effectStarted and TrackManager.isValidEffect( self ) then
        local effect = self.cl_audio_effect
        if not effect:isPlaying() and effect:isDone()
            and ( self.cl_trackPosition - self.cl_startPos ) >= MIN_PLAYED_MS then
            self.cl_ended = true
            self.cl_effectStarted = false
            TrackManager.destroyEffect( self )
            self.interactable:setPoseWeight( 0, 0 )
        end
    end

    local isPlaying = TrackManager.isValidEffect( self ) and self.cl_audio_effect:isPlaying()

    if isPlaying then
        TrackManager.applyVolume( self )

        local drift = math.abs( ( self.cl_trackPosition or 0 ) - newPosition )
        if drift > DRIFT_THRESHOLD_MS then
            self.cl_audio_effect:stop()
            self:cl_startEffect( newPosition )
        end
        return
    end

    local nearEnd = duration > 0 and newPosition >= duration - END_MARGIN_MS
    if self.cl_ended or nearEnd then
        return
    end

    if not TrackManager.isValidEffect( self ) then
        TrackManager.createEffect( self, newAudio )
    end

    if TrackManager.isValidEffect( self ) then
        TrackManager.applyVolume( self )
        self:cl_startEffect( newPosition )
    end
end

function CustomRadioSpeaker.remote_radio_controller_seek( self, positionMs )
    self.cl_trackPosition = positionMs or 0
    self.cl_ended = false

    if TrackManager.isValidEffect( self ) and self.cl_audio_effect:isPlaying() then
        self.cl_audio_effect:stop()
        self:cl_startEffect( self.cl_trackPosition )
    end
end

function CustomRadioSpeaker.remote_radio_controller_volume( self, volume )
    self.cl_volume = volume or 1.0
    self.cl_isMuted = false
    TrackManager.applyVolume( self )
end

function CustomRadioSpeaker.remote_radio_controller_destroy( self )
    TrackManager.destroyEffect( self )
    self.cl_currentAudio = nil
    self.cl_trackPosition = 0
    self.cl_ended = false
    self.cl_effectStarted = false
    self.interactable:setPoseWeight( 0, 0 )
end