dofile( "$GAME_DATA/Scripts/game/AnimationUtil.lua" )
dofile( "$SURVIVAL_DATA/Scripts/util.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SubtitleManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/GuiManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/TrackManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/Utilities.lua" )

RadioPortable = class()

local PORTABLE_ITEM_UUID = sm.uuid.new( "e2988014-1a09-4079-a498-7e3540d39d40" )

local renderables = { "$CONTENT_DATA/Tools/Portable/radio_portable.rend" }
local renderablesTp = {
    "$SURVIVAL_DATA/Character/Char_Male/Animations/char_male_tp_heavytool.rend",
    "$SURVIVAL_DATA/Character/Char_Tools/char_heavytool/char_heavytool_tp_animlist.rend"
}
local renderablesFp = {
    "$SURVIVAL_DATA/Character/Char_Male/Animations/char_male_fp_heavytool.rend",
    "$SURVIVAL_DATA/Character/Char_Tools/char_heavytool/char_heavytool_fp_animlist.rend"
}

local currentRenderablesTp = {}
local currentRenderablesFp = {}

sm.tool.preloadRenderables( renderables )
sm.tool.preloadRenderables( renderablesTp )
sm.tool.preloadRenderables( renderablesFp )

function RadioPortable.server_onCreate( self )
    TrackManager.sv_onCreate( self )

    self.storageSave = self.storage:load() or {}

    local defaults = {
        track = nil,
        play_state = false,
        play_speed = 1,
        playlist = "All Tracks",
        repeat_mode = REPEAT_NONE,
        shuffle = false,
        track_position = 0
    }
    for k, v in pairs( defaults ) do
        if self.storageSave[k] == nil then
            self.storageSave[k] = v
        end
    end

    self.sv_audioName = self.storageSave.track
    self.sv_playState = self.storageSave.play_state
    self.sv_playSpeed = self.storageSave.play_speed
    self.sv_playlist = self.storageSave.playlist
    self.sv_repeatMode = self.storageSave.repeat_mode
    self.sv_shuffle = self.storageSave.shuffle
    self.sv_trackPosition = self.storageSave.track_position or 0
    self.sv_positionSaveTimer = 0
end

function RadioPortable.server_onUnload( self )
    if self.storageSave then
        self.storageSave.track_position = math.floor( self.sv_trackPosition or 0 )
        self.storage:save( self.storageSave )
    end
end

function RadioPortable:server_onFixedUpdate( dt )
    dt = dt or ( 1 / 40 )

    if self.sv_playState and self.sv_audioName and self.sv_audioName ~= "" then
        local speed = ( self.sv_playSpeed and self.sv_playSpeed > 0 ) and self.sv_playSpeed or 1
        self.sv_trackPosition = ( self.sv_trackPosition or 0 ) + dt * 1000 * speed

        local info = TrackManager.getTrackInfo( self, self.sv_audioName )
        local duration = info.Duration or 0
        if duration > 0 and self.sv_trackPosition > duration then
            self.sv_trackPosition = duration
        end

        self.sv_positionSaveTimer = ( self.sv_positionSaveTimer or 0 ) + dt
        if self.sv_positionSaveTimer >= 3 then
            self.sv_positionSaveTimer = 0
            self.storageSave.track_position = math.floor( self.sv_trackPosition )
            self.storage:save( self.storageSave )
        end
    end
end

local SETTING_FIELD = {
    track = "sv_audioName",
    play_state = "sv_playState",
    play_speed = "sv_playSpeed",
    playlist = "sv_playlist",
    repeat_mode = "sv_repeatMode",
    shuffle = "sv_shuffle"
}

function RadioPortable:sv_updateSetting( key, value, clientFn )
    if self.storageSave[key] ~= value then
        self.storageSave[key] = value
        self[SETTING_FIELD[key] or ( "sv_" .. key )] = value
        self.storage:save( self.storageSave )
        self.network:sendToClients( clientFn, value )
    end
end

function RadioPortable.sv_changeTrack( self, trackKey )
    if self.sv_audioName ~= trackKey then
        self.sv_trackPosition = 0
        self.storageSave.track_position = 0
        self.storage:save( self.storageSave )
    end
    self:sv_updateSetting( "track", trackKey, "cl_changeTrack" )
end

function RadioPortable.sv_changePlayState( self, state )
    self.storageSave.track_position = math.floor( self.sv_trackPosition or 0 )
    self.storage:save( self.storageSave )
    self:sv_updateSetting( "play_state", state, "cl_changePlayState" )
end

function RadioPortable.sv_changePlaylist( self, playlistKey )
    self:sv_updateSetting( "playlist", playlistKey, "cl_changePlaylist" )
end

function RadioPortable.sv_changeRepeatMode( self, mode )
    GuiManager.sv_changeRepeatMode( self, mode )
end

function RadioPortable.sv_changeShuffle( self, state )
    GuiManager.sv_changeShuffle( self, state )
end

function RadioPortable.sv_seekTrack( self, positionMs )
    GuiManager.sv_seekTrack( self, positionMs )
end

function RadioPortable.sv_getRadioInfo( self, _, player )
    self.network:sendToClient( player, "cl_updateRadioInfo", {
        track = self.sv_audioName,
        playState = self.sv_playState,
        playSpeed = self.sv_playSpeed,
        playlist = self.sv_playlist,
        repeatMode = self.sv_repeatMode,
        shuffle = self.sv_shuffle,
        position = self.sv_trackPosition or 0
    } )
end

function RadioPortable.client_onCreate( self )
    self.isLocal = self.tool:isLocal()
    self.hasServerPlaybackSync = true

    TrackManager.cl_onCreate( self )
    GuiManager.cl_onCreate( self )

    self.cl_playSpeed = 1
    self.cl_trackPosition = 0
    self.cl_trackDuration = 0
    self.cl_elapsedTime = 0
    self.cl_trackStartClock = 0
    self.cl_trackStartRetries = 0
    self.cl_pendingRadioInfo = nil

    self:loadAnimations()

    self.network:sendToServer( "sv_getRadioInfo" )
end

function RadioPortable.client_onRefresh( self )
    self:loadAnimations()
end

function RadioPortable.cl_updateRadioInfo( self, data )
    if not self.tracks then
        self.cl_pendingRadioInfo = data
        return
    end
    self:applyRadioInfo( data )
end

function RadioPortable:applyRadioInfo( data )
    self.cl_currentPlaylist = ( data.playlist and data.playlist ~= "" ) and data.playlist or "All Tracks"
    self.cl_playSpeed = data.playSpeed or 1

    TrackManager.setRepeatMode( self, data.repeatMode or REPEAT_NONE )
    TrackManager.setShuffle( self, data.shuffle or false, GuiManager.getActiveTracks( self ) )

    if data.track and data.track ~= "" then
        TrackManager.changeTrack( self, data.track )
    end

    TrackManager.seekTo( self, data.position or 0 )
    self.cl_playState = data.playState and true or false
    TrackManager.updateAudioEffect( self, self.cl_playState )

    if self.cl_jsonGui then
        GuiManager.refreshPlaybackGui( self )
        GuiManager.refreshPlayIcon( self )
        GuiManager.refreshShuffleIcon( self )
        GuiManager.refreshRepeatIcon( self )
        GuiManager.refreshTrackProgress( self )
        GuiManager.refreshPlaylistGrid( self )
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end
end

function RadioPortable.cl_changeTrack( self, newTrack )
    if not newTrack or newTrack == "" then
        return
    end

    local changed = TrackManager.changeTrack( self, newTrack )
    if changed then
        TrackManager.updateAudioEffect( self, self.cl_playState )
        GuiManager.refreshPlaybackGui( self )
        GuiManager.refreshTrackProgress( self )
    end
end

function RadioPortable.cl_changePlayState( self, newState )
    self.cl_playState = newState and true or false
    TrackManager.updateAudioEffect( self, self.cl_playState )
    GuiManager.refreshPlayIcon( self )
end

function RadioPortable.cl_changePlaylist( self, newPlaylist )
    if newPlaylist and newPlaylist ~= "" then
        self.cl_currentPlaylist = newPlaylist
        if self.cl_shuffle then
            TrackManager.rebuildShuffleQueue( self, GuiManager.getActiveTracks( self ) )
        end
        GuiManager.refreshTrackGrid( self, self.cl_currentSearch or "" )
    end
end

function RadioPortable.loadAnimations( self )
    self.tpAnimations = createTpAnimations( self.tool, {
        idle = { "heavytool_idle", {
            looping = true
        } },
        sprint = { "heavytool_sprint_idle" },
        pickup = { "heavytool_pickup", {
            nextAnimation = "idle"
        } },
        putdown = { "heavytool_putdown" }
    } )

    local movementAnimations = {
        idle = "heavytool_idle",
        runFwd = "heavytool_run",
        runBwd = "heavytool_runbwd",
        sprint = "heavytool_sprint_idle",
        jump = "heavytool_jump",
        jumpUp = "heavytool_jump_up",
        jumpDown = "heavytool_jump_down",
        land = "heavytool_jump_land",
        landFwd = "heavytool_jump_land_fwd",
        landBwd = "heavytool_jump_land_bwd",
        crouchIdle = "heavytool_crouch_idle",
        crouchFwd = "heavytool_crouch_run",
        crouchBwd = "heavytool_crouch_runbwd"
    }
    for name, animation in pairs( movementAnimations ) do
        self.tool:setMovementAnimation( name, animation )
    end

    if self.tool:isLocal() then
        self.fpAnimations = createFpAnimations( self.tool, {
            idle = { "heavytool_idle", {
                looping = true
            } },
            sprintInto = { "heavytool_sprint_into", {
                nextAnimation = "sprintIdle",
                blendNext = 0.2
            } },
            sprintIdle = { "heavytool_sprint_idle", {
                looping = true
            } },
            sprintExit = { "heavytool_sprint_exit", {
                nextAnimation = "idle",
                blendNext = 0
            } },
            equip = { "heavytool_pickup", {
                nextAnimation = "idle"
            } },
            unequip = { "heavytool_putdown" }
        } )
    end

    setTpAnimation( self.tpAnimations, "idle", 5.0 )
    self.blendTime = 0.2
end

function RadioPortable.client_onUpdate( self, dt )
    if self.cl_pendingRadioInfo and self.tracks then
        local pending = self.cl_pendingRadioInfo
        self.cl_pendingRadioInfo = nil
        self:applyRadioInfo( pending )
    end

    GuiManager.cl_onUpdate( self, dt )

    local isCrouching = self.tool:isCrouching()
    local crouchWeight = isCrouching and 1.0 or 0.0
    local normalWeight = 1.0 - crouchWeight
    local totalWeight = 0.0

    if self.tool:isLocal() then
        updateFpAnimations( self.fpAnimations, self.equipped, dt )
    end

    if not self.equipped then
        if self.intendedEquipped then
            self.intendedEquipped = false
            self.equipped = true
        end
        return
    end

    for name, animation in pairs( self.tpAnimations.animations ) do
        animation.time = animation.time + dt

        if name == self.tpAnimations.currentAnimation then
            animation.weight = math.min( animation.weight + ( self.tpAnimations.blendSpeed * dt ), 1.0 )

            if animation.looping then
                if animation.time >= animation.info.duration then
                    animation.time = animation.time - animation.info.duration
                end
            end

            if animation.time >= animation.info.duration - self.blendTime and not animation.looping then
                if name == "use" then
                    setTpAnimation( self.tpAnimations, "idle", 10.0 )
                elseif name == "pickup" then
                    setTpAnimation( self.tpAnimations, "idle", 0.001 )
                elseif animation.nextAnimation ~= "" then
                    setTpAnimation( self.tpAnimations, animation.nextAnimation, 0.001 )
                end
            end
        else
            animation.weight = math.max( animation.weight - ( self.tpAnimations.blendSpeed * dt ), 0.0 )
        end

        totalWeight = totalWeight + animation.weight
    end

    totalWeight = totalWeight == 0 and 1.0 or totalWeight
    for name, animation in pairs( self.tpAnimations.animations ) do
        local weight = animation.weight / totalWeight
        if name == "idle" then
            self.tool:updateMovementAnimation( animation.time, weight )
        elseif animation.crouch then
            self.tool:updateAnimation( animation.info.name, animation.time, weight * normalWeight )
            self.tool:updateAnimation( animation.crouch.name, animation.time, weight * crouchWeight )
        else
            self.tool:updateAnimation( animation.info.name, animation.time, weight )
        end
    end
end

function RadioPortable.client_onEquip( self )
    sm.audio.play( "Sledgehammer - Equip", self.tool:getPosition() )

    self.intendedEquipped = true
    currentRenderablesTp = {}
    currentRenderablesFp = {}

    for _, v in pairs( renderablesTp ) do
        currentRenderablesTp[#currentRenderablesTp + 1] = v
    end

    for _, v in pairs( renderablesFp ) do
        currentRenderablesFp[#currentRenderablesFp + 1] = v
    end

    for _, v in pairs( renderables ) do
        currentRenderablesTp[#currentRenderablesTp + 1] = v
    end

    for _, v in pairs( renderables ) do
        currentRenderablesFp[#currentRenderablesFp + 1] = v
    end

    self.tool:setTpRenderables( currentRenderablesTp )
    if self.tool:isLocal() then
        self.tool:setFpRenderables( currentRenderablesFp )
    end

    self:loadAnimations()
    setTpAnimation( self.tpAnimations, "pickup", 0.0001 )
    if self.tool:isLocal() then
        swapFpAnimation( self.fpAnimations, "unequip", "equip", 0.2 )
    end
end

function RadioPortable.client_onUnequip( self )
    sm.audio.play( "Sledgehammer - Unequip", self.tool:getPosition() )

    self.intendedEquipped = false
    self.equipped = false

    GuiManager.cl_onClose( self )

    if sm.exists( self.tool ) then
        setTpAnimation( self.tpAnimations, "putdown" )
        if self.tool:isLocal() and self.fpAnimations.currentAnimation ~= "unequip" then
            swapFpAnimation( self.fpAnimations, "equip", "unequip", 0.2 )
        end
    end
end

function RadioPortable.client_onToggle( self )
    return false
end

local updateForceBuildText = function()
    local valid, worldPos, worldNormal = ConstructionRayCast( { "terrainSurface", "terrainAsset", "body", "joint" } )
    if valid then
        local keyBindingText = sm.gui.getKeyBinding( "ForceBuild", true )
        sm.gui.setInteractionText( "", keyBindingText, "#{INTERACTION_FORCE_BUILD}" )
    end
end

function RadioPortable.client_onEquippedUpdate( self, primaryState, secondaryState, forceBuildActive )
    local activeItem = sm.localPlayer.getActiveItem()

    if activeItem == PORTABLE_ITEM_UUID and not forceBuildActive then
        local rayStart = sm.localPlayer.getRaycastStart()
        local rayDir = sm.localPlayer.getDirection()
        local player = sm.localPlayer.getPlayer()
        local character = player and player.character or nil
        local success = sm.physics.raycast( rayStart, rayStart + rayDir * 7.5, character, bit.bor( sm.physics.filter.default, sm.physics.filter.areaTrigger ) )

        if success then
            -- sm.gui.setCenterIcon( "Use" )
            local keyBindingText = sm.gui.getKeyBinding( "Create", true )
            sm.gui.setInteractionText( "", keyBindingText, "Use" )

            updateForceBuildText()
        end

        if primaryState == sm.tool.interactState.start and not forceBuildActive then
            GuiManager.cl_onInteract( self, character, true )
            sm.audio.play( "ConnectTool - Selected" )
        end

        updateForceBuildText()
        return true, false
    end

    return false, false
end

function RadioPortable.cl_onClose( self )
    GuiManager.cl_onClose( self )
end

function RadioPortable.cl_onTrackScroll( self, _, scrollValue )
    GuiManager.cl_onTrackScroll( self, _, scrollValue )
end

function RadioPortable.cl_onPlaylistScroll( self, _, scrollValue )
    GuiManager.cl_onPlaylistScroll( self, _, scrollValue )
end

function RadioPortable.cl_onTrackScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonPressed( self, _, x, y )
end

function RadioPortable.cl_onPlaylistScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonPressed( self, _, x, y )
end

function RadioPortable.cl_onTrackScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonReleased( self, _, x, y )
end

function RadioPortable.cl_onPlaylistScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonReleased( self, _, x, y )
end

function RadioPortable.cl_onTrackScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onTrackScrollButtonDrag( self, _, x, y )
end

function RadioPortable.cl_onPlaylistScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onPlaylistScrollButtonDrag( self, _, x, y )
end

function RadioPortable.cl_onTrackScrollBarPressed( self, _, x, y )
    GuiManager.cl_onTrackScrollBarPressed( self, _, x, y )
end

function RadioPortable.cl_onPlaylistScrollBarPressed( self, _, x, y )
    GuiManager.cl_onPlaylistScrollBarPressed( self, _, x, y )
end

function RadioPortable.cl_onSearchTextEdit( self, name, text )
    GuiManager.cl_onSearchTextEdit( self, name, text )
end

function RadioPortable.cl_onSearchTextEnter( self, name, text )
    GuiManager.cl_onSearchTextEnter( self, name, text )
end

function RadioPortable.cl_onTrackClick( self, name )
    GuiManager.cl_onTrackClick( self, name )
end

function RadioPortable.cl_onPlaylistClick( self, name )
    GuiManager.cl_onPlaylistClick( self, name )
end

function RadioPortable.cl_onPlayClick( self, _ )
    GuiManager.cl_onPlayClick( self )
end

function RadioPortable.cl_onBackClick( self, _ )
    GuiManager.cl_onBackClick( self )
end

function RadioPortable.cl_onNextClick( self, _ )
    GuiManager.cl_onNextClick( self )
end

function RadioPortable.cl_onShuffleClick( self, _ )
    GuiManager.cl_onShuffleClick( self )
end

function RadioPortable.cl_onRepeatClick( self, _ )
    GuiManager.cl_onRepeatClick( self )
end

function RadioPortable.cl_onFmClick( self, _ )
    GuiManager.cl_onFmClick( self )
end

function RadioPortable.cl_onHorizontalSliderHandlePressed( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandlePressed( self, name, x, y, buttonId )
end

function RadioPortable.cl_onHorizontalSliderHandleReleased( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandleReleased( self, name, x, y, buttonId )
end

function RadioPortable.cl_onHorizontalSliderHandleDrag( self, name, x, y, buttonId )
    GuiManager.cl_onHorizontalSliderHandleDrag( self, name, x, y, buttonId )
end

function RadioPortable.cl_seekTrack( self, positionMs )
    GuiManager.cl_seekTrack( self, positionMs )
end

function RadioPortable.cl_changeShuffle( self, state )
    GuiManager.cl_changeShuffle( self, state )
end

function RadioPortable.cl_changeRepeatMode( self, mode )
    GuiManager.cl_changeRepeatMode( self, mode )
end

function RadioPortable.cl_onVolumeSliderHandlePressed( self, name, x, y, buttonId )
    GuiManager.cl_onVolumeSliderHandlePressed( self, name, x, y, buttonId )
end

function RadioPortable.cl_onVolumeSliderHandleDrag( self, name, x, y, buttonId )
    GuiManager.cl_onVolumeSliderHandleDrag( self, name, x, y, buttonId )
end

function RadioPortable.cl_onVolumeSliderHandleReleased( self, name, x, y, buttonId )
    GuiManager.cl_onVolumeSliderHandleReleased( self, name, x, y, buttonId )
end

function RadioPortable.cl_onVolumeMuteClick( self, _ )
    GuiManager.cl_onVolumeMuteClick( self )
end

function RadioPortable.cl_onSubtitleClick( self, _ )
    GuiManager.cl_onSubtitleClick( self )
end

function RadioPortable.cl_onSubtitleScroll( self, _, scrollValue )
    GuiManager.cl_onSubtitleScroll( self, _, scrollValue )
end

function RadioPortable.cl_onSubtitleScrollButtonPressed( self, _, x, y )
    GuiManager.cl_onSubtitleScrollButtonPressed( self, _, x, y )
end

function RadioPortable.cl_onSubtitleScrollButtonReleased( self, _, x, y )
    GuiManager.cl_onSubtitleScrollButtonReleased( self, _, x, y )
end

function RadioPortable.cl_onSubtitleScrollButtonDrag( self, _, x, y )
    GuiManager.cl_onSubtitleScrollButtonDrag( self, _, x, y )
end

function RadioPortable.cl_onSubtitleScrollBarPressed( self, _, x, y )
    GuiManager.cl_onSubtitleScrollBarPressed( self, _, x, y )
end

function RadioPortable.cl_onSubtitleLineClick( self, name )
    GuiManager.cl_onSubtitleLineClick( self, name )
end

function RadioPortable.client_onDestroy( self )
    TrackManager.destroyEffect( self )
    GuiManager.cl_onDestroy( self )
end