dofile( "$GAME_DATA/Scripts/game/AnimationUtil.lua" )
dofile( "$SURVIVAL_DATA/Scripts/util.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/FmManager.lua" )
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
end

function RadioPortable.server_onSave( self )
    TrackManager.sv_onSave( self )
end

function RadioPortable.server_onFixedUpdate( self, dt )
    TrackManager.sv_onFixedUpdate( self, dt )
end

function RadioPortable.sv_changeTrack( self, trackKey )
    TrackManager.sv_changeTrack( self, trackKey )
end

function RadioPortable.sv_changePlayState( self, state )
    TrackManager.sv_changePlayState( self, state )
end

function RadioPortable.sv_changePlaylist( self, playlistKey )
    TrackManager.sv_changePlaylist( self, playlistKey )
end

function RadioPortable.sv_changeFmMode( self, state )
    TrackManager.sv_changeFmMode( self, state )
end

function RadioPortable.sv_changeFmFrequency( self, freq )
    TrackManager.sv_changeFmFrequency( self, freq )
end

function RadioPortable.sv_changeRepeatMode( self, mode )
    GuiManager.sv_changeRepeatMode( self, mode )
end

function RadioPortable.sv_changeShuffle( self, state )
    GuiManager.sv_changeShuffle( self, state )
end

function RadioPortable.sv_seekTrack( self, positionMs, player )
    GuiManager.sv_seekTrack( self, positionMs, player )
end

function RadioPortable.sv_getRadioInfo( self, _, player )
    TrackManager.sv_getRadioInfo( self, player )
end

function RadioPortable.client_onCreate( self )
    self.isLocal = self.tool:isLocal()
    self.hasServerPlaybackSync = true

    TrackManager.cl_onCreate( self )
    GuiManager.cl_onCreate( self )
    FmManager.cl_onCreate( self )

    self:loadAnimations()

    self.network:sendToServer( "sv_getRadioInfo" )
end

function RadioPortable.client_onRefresh( self )
    self:loadAnimations()
end

function RadioPortable.cl_updateRadioInfo( self, data )
    GuiManager.cl_updateRadioInfo( self, data )
end

function RadioPortable.cl_changeTrack( self, newTrack )
    GuiManager.cl_changeTrack( self, newTrack )
end

function RadioPortable.cl_changePlayState( self, newState )
    GuiManager.cl_changePlayState( self, newState )
end

function RadioPortable.cl_changePlaylist( self, newPlaylist )
    GuiManager.cl_changePlaylist( self, newPlaylist )
end

function RadioPortable.cl_changeFmMode( self, state )
    GuiManager.cl_changeFmMode( self, state )
end

function RadioPortable.cl_changeFmFrequency( self, freq )
    GuiManager.cl_changeFmFrequency( self, freq )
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
        currentRenderablesTp[ #currentRenderablesTp + 1 ] = v
    end

    for _, v in pairs( renderablesFp ) do
        currentRenderablesFp[ #currentRenderablesFp + 1 ] = v
    end

    for _, v in pairs( renderables ) do
        currentRenderablesTp[ #currentRenderablesTp + 1 ] = v
    end

    for _, v in pairs( renderables ) do
        currentRenderablesFp[ #currentRenderablesFp + 1 ] = v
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

function RadioPortable.cl_onSearchPressed( self, name, x, y, buttonId )
    GuiManager.cl_onSearchPressed( self, name )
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
    FmManager.cl_onDestroy( self )
    TrackManager.destroyEffect( self )
    GuiManager.cl_onDestroy( self )
end