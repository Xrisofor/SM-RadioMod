-- (c) Xrisofor / https://github.com/Xrisofor/SM-RadioMod
-- Some parts were written with assistance from Google Gemini

FmManager = class()

fmdata = fmdata or {}
fmantenna = fmantenna or {}

function FmManager.cl_onCreate( self )
    self.cl_fmEnabled = false
    self.cl_fmFrequency = nil
    self.cl_fmCurrentTrack = nil
    self.cl_fmTrackPosition = 0
    self.cl_lastAntennaFreq = nil
    self.cl_fmSenderId = self.interactable and self.interactable.id or nil
end

function FmManager.getAntennaFrequency( self )
    if not self.interactable or not sm.exists( self.interactable ) then
        return nil
    end

    for _, child in ipairs( self.interactable:getChildren() ) do
        if sm.exists( child ) and fmantenna[ child.id ] ~= nil then
            return fmantenna[ child.id ]
        end
    end

    return nil
end

function FmManager.hasAntenna( self )
    return FmManager.getAntennaFrequency( self ) ~= nil
end

function FmManager.clearSender( self )
    local myId = self.cl_fmSenderId or ( self.interactable and self.interactable.id )
    local prevFreq = self.cl_lastAntennaFreq
    self.cl_lastAntennaFreq = nil

    if not myId or prevFreq == nil or not fmdata[ prevFreq ] then
        return
    end

    fmdata[ prevFreq ][ myId ] = nil
    if next( fmdata[ prevFreq ] ) == nil then
        fmdata[ prevFreq ] = nil
    end
end

function FmManager.cl_updateSender( self, shouldPlay )
    if not self.interactable or not sm.exists( self.interactable ) then
        return
    end

    if self.cl_fmEnabled then
        FmManager.clearSender( self )
        return
    end

    local myId = self.cl_fmSenderId or self.interactable.id
    local targetFreq = FmManager.getAntennaFrequency( self )

    if self.cl_lastAntennaFreq ~= targetFreq then
        FmManager.clearSender( self )
        self.cl_lastAntennaFreq = targetFreq
    end

    if targetFreq == nil then
        return
    end

    fmdata[ targetFreq ] = fmdata[ targetFreq ] or {}

    if TrackManager.hasRealTrack( self ) then
        fmdata[ targetFreq ][ myId ] = {
            track = self.cl_currentAudio,
            playState = shouldPlay and true or false,
            playSpeed = self.cl_playSpeed or 1,
            position = self.cl_trackPosition or 0
        }
    else
        fmdata[ targetFreq ][ myId ] = nil
        if next( fmdata[ targetFreq ] ) == nil then
            fmdata[ targetFreq ] = nil
        end
    end
end

function FmManager.cl_onDestroy( self )
    FmManager.clearSender( self )
end

function FmManager.getSignal( freq )
    local list = freq ~= nil and fmdata[ freq ]
    if not list then
        return nil
    end

    for _, entry in pairs( list ) do
        if entry and entry.track and entry.track ~= "" then
            return entry
        end
    end

    return nil
end

function FmManager.getStations()
    local freqsMap = {}

    for freq in pairs( fmdata ) do
        if type( freq ) == "number" then
            local signal = FmManager.getSignal( freq )
            if signal then
                freqsMap[ freq ] = signal
            end
        end
    end

    for _, freq in pairs( fmantenna ) do
        if type( freq ) == "number" and freqsMap[ freq ] == nil then
            freqsMap[ freq ] = false
        end
    end

    local stations = {}
    for freq, signal in pairs( freqsMap ) do
        table.insert( stations, {
            frequency = freq,
            signal = signal or nil
        } )
    end

    table.sort( stations, function( a, b )
        return a.frequency < b.frequency
    end )

    return stations
end

function FmManager.updateReceiver( self, shouldPlay, dt, onTrackChanged )
    local signal = FmManager.getSignal( self.cl_fmFrequency )
    local actualPlay = TrackManager.updateFmAudio( self, signal, shouldPlay, dt, 500, onTrackChanged )
    return actualPlay, signal
end