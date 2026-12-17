FmManager = class()

if not fmdata then
    fmdata = {}
end

if not fmantenna then
    fmantenna = {}
end

function FmManager.cl_onCreate( self )
    self.cl_fmEnabled = false
    self.cl_fmFrequency = nil
    self.cl_fmCurrentTrack = nil
    self.cl_fmTrackPosition = 0
    self.cl_lastAntennaFreq = nil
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
    if not self.interactable then return end

    local myId = self.interactable.id
    if self.cl_lastAntennaFreq ~= nil and fmdata[ self.cl_lastAntennaFreq ] then
        fmdata[ self.cl_lastAntennaFreq ][ myId ] = nil
    end
    self.cl_lastAntennaFreq = nil
end

function FmManager.cl_updateSender( self, shouldPlay )
    if not self.interactable or not sm.exists( self.interactable ) then
        return
    end

    if self.cl_fmEnabled then
        FmManager.clearSender( self )
        return
    end

    local myId = self.interactable.id
    local targetFreq = FmManager.getAntennaFrequency( self )

    if self.cl_lastAntennaFreq ~= nil and self.cl_lastAntennaFreq ~= targetFreq then
        if fmdata[ self.cl_lastAntennaFreq ] then
            fmdata[ self.cl_lastAntennaFreq ][ myId ] = nil
        end
    end
    self.cl_lastAntennaFreq = targetFreq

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
    end
end

function FmManager.cl_onDestroy( self )
    FmManager.clearSender( self )
end

function FmManager.getSignal( freq )
    if freq == nil or not fmdata[ freq ] then
        return nil
    end

    for _, entry in pairs( fmdata[ freq ] ) do
        if entry and entry.track and entry.track ~= "" then
            return entry
        end
    end

    return nil
end

function FmManager.getStations()
    local freqsMap = {}

    for freq, list in pairs( fmdata ) do
        if type( freq ) == "number" then
            for _, entry in pairs( list ) do
                if entry and entry.track and entry.track ~= "" then
                    freqsMap[ freq ] = entry
                    break
                end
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