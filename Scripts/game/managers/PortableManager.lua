-- (c) Xrisofor / https://github.com/Xrisofor/SM-RadioMod
-- Some parts were written with assistance from Google Gemini

PortableManager = class()

DEFAULT_COLOR = "170dcaff"

local function getSync()
    sm.radioMod = sm.radioMod or {}
    sm.radioMod._portable = sm.radioMod._portable or {
        tools = {},
        clTools = {},
        places = {},
        destroyedTools = {},
        pickups = {},
        recentTools = {},
        lastTick = -1
    }
    return sm.radioMod._portable
end

function PortableManager.isToolInOwnerHotbar( owner, toolId )
    if sm.game.getLimitedInventory() then return true end
    if not owner or not sm.exists( owner ) then return false end
    local hotbar = owner:getHotbar()
    if not hotbar or not sm.exists( hotbar ) then return false end

    local hasRadio, hasInstance, matched = false, false, false
    for i = 0, hotbar:getSize() - 1 do
        local item = hotbar:getItem( i )
        if item and item.uuid == PORTABLE_RADIO_UUID and ( item.quantity or 0 ) > 0 then
            hasRadio = true
            if item.instance and item.instance > 0 then
                hasInstance = true
                if item.instance == toolId then
                    matched = true
                end
            end
        end
    end

    if not hasRadio then return false end
    if hasInstance then return matched end
    return true
end

local function isPlayerNear( player, world, pos, maxDist, checkAim )
    if not player or not sm.exists( player ) then return false, math.huge end
    local char = player:getCharacter()
    if not char or not sm.exists( char ) then return false, math.huge end
    if world and char:getWorld() ~= world then return false, math.huge end
    if not pos then return true, 0 end

    local delta = pos - char:getWorldPosition()
    local dist = delta:length()
    if dist > ( maxDist or 12.0 ) then return false, math.huge end

    if checkAim and dist >= 2.5 then
        local dir = char:getDirection()
        if dir:dot( delta:safeNormalize( sm.vec3.zero() ) ) < 0.25 then
            return false, math.huge
        end
    end

    return true, dist
end

local function findPlayerById( playerId )
    for _, player in ipairs( sm.player.getAllPlayers() ) do
        if player.id == playerId then
            return player
        end
    end
    return nil
end

local function findClosestPlayer( world, pos, maxDist, checkAim )
    local bestPlayer, bestDist = nil, math.huge
    for _, player in ipairs( sm.player.getAllPlayers() ) do
        local ok, dist = isPlayerNear( player, world, pos, maxDist, checkAim )
        if ok and dist < bestDist then
            bestPlayer, bestDist = player, dist
        end
    end
    return bestPlayer, bestDist
end

local function captureState( object, isShape )
    local color = object.sv_color or DEFAULT_COLOR
    if isShape then
        color = ( object.shape and sm.exists( object.shape ) )
            and object.shape:getColor():getHexStr()
            or ( object.sv_colorHex or color )
    end

    return {
        track = object.sv_audioName,
        play_state = object.sv_playState and true or false,
        play_speed = object.sv_playSpeed or 1,
        playlist = ( object.sv_playlist and object.sv_playlist ~= "" ) and object.sv_playlist or "All Tracks",
        repeat_mode = object.sv_repeatMode or REPEAT_NONE,
        shuffle = object.sv_shuffle and true or false,
        fm_mode = object.sv_fmMode and true or false,
        fm_frequency = object.sv_fmFrequency,
        track_position = math.floor( object.sv_trackPosition or 0 ),
        color = color
    }
end

local function applyState( object, state, isShape )
    if not state then return end

    object.sv_audioName = state.track
    object.sv_playState = state.play_state and true or false
    object.sv_playSpeed = state.play_speed or 1
    object.sv_playlist = ( state.playlist and state.playlist ~= "" ) and state.playlist or "All Tracks"
    object.sv_repeatMode = state.repeat_mode or REPEAT_NONE
    object.sv_shuffle = state.shuffle and true or false
    object.sv_fmMode = state.fm_mode and true or false
    object.sv_fmFrequency = state.fm_frequency
    object.sv_trackPosition = state.track_position or 0
    object.sv_color = state.color or DEFAULT_COLOR

    if isShape then
        if object.shape and sm.exists( object.shape ) then
            object.shape:setColor( sm.color.new( object.sv_color ) )
            object.sv_color = object.shape:getColor():getHexStr()
        end
        object.sv_colorHex = object.sv_color
    end

    if object.storageSave then
        object.storageSave.track = object.sv_audioName
        object.storageSave.play_state = object.sv_playState
        object.storageSave.play_speed = object.sv_playSpeed
        object.storageSave.playlist = object.sv_playlist
        object.storageSave.repeat_mode = object.sv_repeatMode
        object.storageSave.shuffle = object.sv_shuffle
        object.storageSave.fm_mode = object.sv_fmMode
        object.storageSave.fm_frequency = object.sv_fmFrequency
        object.storageSave.track_position = math.floor( object.sv_trackPosition or 0 )
        object.storageSave.color = object.sv_color
        if object.storage then
            object.storage:save( object.storageSave )
        end
    end
end

local function findToolForPlayer( sync, player )
    if not player then return nil end
    local target
    for _, toolSelf in pairs( sync.tools ) do
        if toolSelf.sv_owner == player and toolSelf.tool and sm.exists( toolSelf.tool ) then
            target = toolSelf
            if toolSelf.sv_isEquipped then break end
        end
    end
    return target
end

local function consumePickupForTool( toolSelf )
    if not toolSelf or not toolSelf.sv_owner then return false end
    local sync = getSync()
    local tick = sm.game.getCurrentTick()
    local bestIdx, bestDist = nil, math.huge

    for i, entry in ipairs( sync.pickups ) do
        if not entry.handled and ( tick - entry.tick ) <= 400 then
            local ok, dist = isPlayerNear( toolSelf.sv_owner, entry.world, entry.worldPos, 12.0 )
            if ok and dist < bestDist then
                bestIdx, bestDist = i, dist
            end
        end
    end

    if bestIdx then
        local entry = sync.pickups[ bestIdx ]
        entry.handled = true
        applyState( toolSelf, entry.state, false )
        return true
    end
    return false
end

local function pruneExpiredMap( map, maxAge, tick )
    for k, v in pairs( map ) do
        if tick - v.tick > maxAge then
            map[ k ] = nil
        end
    end
end

local function tickSync()
    local sync = getSync()
    local tick = sm.game.getCurrentTick()
    if sync.lastTick == tick then return end
    sync.lastTick = tick

    for _, entry in ipairs( sync.pickups ) do
        if not entry.handled and ( tick - entry.tick ) >= 1 then
            local player = findClosestPlayer( entry.world, entry.worldPos, 12.0, true )
            local target = findToolForPlayer( sync, player )
            if target then
                entry.handled = true
                sm.event.sendToTool( target.tool, "sv_applyPortableState", entry.state )
            end
        end
    end

    pruneExpiredMap( sync.places, 10, tick )
    pruneExpiredMap( sync.destroyedTools, 4, tick )

    for i = #sync.pickups, 1, -1 do
        local v = sync.pickups[ i ]
        if v.handled or ( tick - v.tick ) > 400 then
            table.remove( sync.pickups, i )
        end
    end
    for i = #sync.recentTools, 1, -1 do
        if tick - sync.recentTools[ i ].tick > 2 then
            table.remove( sync.recentTools, i )
        end
    end
end

function PortableManager.cl_registerTool( self )
    local sync = getSync()
    if self.tool and sm.exists( self.tool ) then
        sync.clTools[ self.tool:getId() ] = self
    end
end

function PortableManager.cl_unregisterTool( self )
    local sync = getSync()
    if self.tool and sm.exists( self.tool ) then
        sync.clTools[ self.tool:getId() ] = nil
    end
end

function PortableManager.cl_onShapePlaced( playerId )
    if not sm.game.getLimitedInventory() or not playerId then return end
    local localPlayer = sm.localPlayer.getPlayer()
    if not localPlayer or localPlayer.id ~= playerId then return end

    local sync = getSync()
    for _, toolSelf in pairs( sync.clTools ) do
        if toolSelf.isLocal and not toolSelf.equipped and not toolSelf.intendedEquipped then
            toolSelf:cl_forceStop()
        end
    end
end

function PortableManager.sv_applyStateToSelf( self, state )
    applyState( self, state, false )
end

function PortableManager.sv_onToolCreate( self, isNew )
    local sync = getSync()
    self.sv_toolId = self.tool:getId()
    self.sv_owner = self.tool:getOwner()
    self.sv_isEquipped = false
    self.sv_seenInHotbar = false
    sync.tools[ self.sv_toolId ] = self

    if consumePickupForTool( self ) then
        return
    end

    if isNew then
        table.insert( sync.recentTools, { tick = sm.game.getCurrentTick(), toolSelf = self } )
    end
end

function PortableManager.sv_onToolEquip( self )
    if consumePickupForTool( self ) then
        TrackManager.sv_broadcastRadioInfo( self )
    end
end

function PortableManager.sv_onToolFixedUpdate( self )
    tickSync()

    if self.sv_owner and self.sv_toolId and not sm.game.getLimitedInventory() then
        if PortableManager.isToolInOwnerHotbar( self.sv_owner, self.sv_toolId ) then
            self.sv_seenInHotbar = true
        elseif self.sv_seenInHotbar then
            self.sv_seenInHotbar = false
            if self.sv_playState then
                TrackManager.sv_changePlayState( self, false )
            end
            self.network:sendToClients( "cl_forceStop" )
        end
    end
end

function PortableManager.sv_onToolDestroy( self )
    local sync = getSync()
    if self.sv_toolId then
        sync.tools[ self.sv_toolId ] = nil
    end

    if self.sv_owner and sm.exists( self.sv_owner ) then
        sync.destroyedTools[ self.sv_owner.id ] = {
            tick = sm.game.getCurrentTick(),
            wasEquipped = self.sv_isEquipped or ( self.sv_owner:getCurrentToolUuid() == PORTABLE_TOOL_UUID ),
            state = captureState( self, false )
        }
    end

    pcall( function()
        self.network:sendToClients( "cl_forceStop" )
    end )
end

function PortableManager.sv_preparePlace( self, data, player )
    if not player or not sm.exists( player ) then return end
    if self.sv_owner and player ~= self.sv_owner then return end

    local sync = getSync()
    local tick = sm.game.getCurrentTick()
    if self.sv_lastConsumedTick and ( tick - self.sv_lastConsumedTick ) <= 2 then return end

    sync.places[ player.id ] = {
        tick = tick,
        toolId = self.sv_toolId,
        worldPos = data and data.worldPos or nil,
        state = captureState( self, false )
    }
end

function PortableManager.sv_onShapeCreate( self, isNew )
    if not self.shape or not sm.exists( self.shape ) or self.shape.uuid ~= PORTABLE_RADIO_UUID then
        return
    end

    self.sv_isPortable = true
    self.sv_lastWorldPos = self.shape:getWorldPosition()
    self.sv_lastWorld = self.shape.body:getWorld()
    self.sv_colorHex = self.shape:getColor():getHexStr()

    if not isNew then
        self.sv_color = self.sv_colorHex
        return
    end

    local sync = getSync()
    local tick = sm.game.getCurrentTick()
    local state, sourceTool, placedByPlayerId

    local bestId, bestScore = nil, math.huge
    for playerId, entry in pairs( sync.places ) do
        if ( tick - entry.tick ) <= 10 then
            if entry.worldPos then
                local dist = ( entry.worldPos - self.sv_lastWorldPos ):length()
                if dist <= 2.5 and dist < bestScore then
                    bestId, bestScore = playerId, dist
                end
            else
                local ok, dist = isPlayerNear( findPlayerById( playerId ), self.sv_lastWorld, self.sv_lastWorldPos, 12.0 )
                if ok and dist < bestScore then
                    bestId, bestScore = playerId, dist
                end
            end
        end
    end

    if bestId then
        local entry = sync.places[ bestId ]
        sync.places[ bestId ] = nil
        state = entry.state
        sourceTool = entry.toolId and sync.tools[ entry.toolId ] or nil
        placedByPlayerId = bestId
    end

    if not state then
        bestId, bestScore = nil, math.huge
        for playerId, entry in pairs( sync.destroyedTools ) do
            if entry.wasEquipped and ( tick - entry.tick ) <= 3 then
                local ok, dist = isPlayerNear( findPlayerById( playerId ), self.sv_lastWorld, self.sv_lastWorldPos, 12.0 )
                if ok and dist < bestScore then
                    bestId, bestScore = playerId, dist
                end
            end
        end
        if bestId then
            state = sync.destroyedTools[ bestId ].state
            sync.destroyedTools[ bestId ] = nil
            placedByPlayerId = bestId
        end
    end

    if not state then
        bestScore = math.huge
        for _, toolSelf in pairs( sync.tools ) do
            if toolSelf.sv_owner and sm.exists( toolSelf.sv_owner ) and toolSelf.sv_owner:getCurrentToolUuid() == PORTABLE_TOOL_UUID then
                local ok, dist = isPlayerNear( toolSelf.sv_owner, self.sv_lastWorld, self.sv_lastWorldPos, 12.0 )
                if ok then
                    local score = toolSelf.sv_isEquipped and dist or ( dist + 100.0 )
                    if score < bestScore then
                        bestScore = score
                        sourceTool = toolSelf
                    end
                end
            end
        end
        if sourceTool then
            state = captureState( sourceTool, false )
            placedByPlayerId = sourceTool.sv_owner and sourceTool.sv_owner.id or nil
        end
    end

    if state then
        applyState( self, state, true )
        self.sv_placedByPlayerId = placedByPlayerId
        if sourceTool and sourceTool.tool and sm.exists( sourceTool.tool ) then
            sourceTool.sv_lastConsumedTick = tick
            sm.event.sendToTool( sourceTool.tool, "sv_onPlacedInWorld", { stopTool = sm.game.getLimitedInventory() } )
        end
    else
        self.sv_color = self.sv_colorHex
        if self.storageSave then
            self.storageSave.color = self.sv_colorHex
        end
    end
end

function PortableManager.sv_onShapeFixedUpdate( self )
    tickSync()

    if not self.sv_isPortable or not self.shape or not sm.exists( self.shape ) then
        return
    end

    self.sv_lastWorldPos = self.shape:getWorldPosition()
    self.sv_lastWorld = self.shape.body:getWorld()

    local hex = self.shape:getColor():getHexStr()
    if hex ~= self.sv_colorHex then
        self.sv_colorHex = hex
        self.sv_color = hex
        if self.storageSave then
            self.storageSave.color = hex
            if self.storage then
                self.storage:save( self.storageSave )
            end
        end
    end
end

function PortableManager.sv_onShapeDestroy( self )
    if not self.sv_isPortable or self.sv_unloaded then return end

    local tick = sm.game.getCurrentTick()
    if self.sv_combatDestroyTick == tick then return end

    local state = captureState( self, true )
    local sync = getSync()

    local bestIdx, bestDist = nil, math.huge
    for i, entry in ipairs( sync.recentTools ) do
        if entry.tick == tick and entry.toolSelf and entry.toolSelf.tool and sm.exists( entry.toolSelf.tool ) then
            local ok, dist = isPlayerNear( entry.toolSelf.sv_owner, self.sv_lastWorld, self.sv_lastWorldPos, 12.0 )
            if ok and dist < bestDist then
                bestIdx, bestDist = i, dist
            end
        end
    end

    if bestIdx then
        local toolSelf = sync.recentTools[ bestIdx ].toolSelf
        table.remove( sync.recentTools, bestIdx )
        sm.event.sendToTool( toolSelf.tool, "sv_applyPortableState", state )
        return
    end

    if not sm.game.getLimitedInventory() then
        local player = findClosestPlayer( self.sv_lastWorld, self.sv_lastWorldPos, 12.0, true )
        local target = findToolForPlayer( sync, player )
        if target then
            sm.event.sendToTool( target.tool, "sv_applyPortableState", state )
            return
        end
    end

    table.insert( sync.pickups, {
        tick = tick,
        world = self.sv_lastWorld,
        worldPos = self.sv_lastWorldPos,
        state = state,
        handled = false
    } )
end