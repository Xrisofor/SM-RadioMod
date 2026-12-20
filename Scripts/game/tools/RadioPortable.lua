-- (c) Xrisofor / https://github.com/Xrisofor/SM-RadioMod
-- Some parts were written with assistance from Google Gemini

dofile( "$GAME_DATA/Scripts/game/AnimationUtil.lua" )
dofile( "$SURVIVAL_DATA/Scripts/util.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/FmManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/SubtitleManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/GuiManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/TrackManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/managers/PortableManager.lua" )
dofile( "$CONTENT_DATA/Scripts/game/Utilities.lua" )

RadioPortable = class()

local renderables = { "$CONTENT_DATA/Tools/Portable/radio_portable.rend" }
local renderablesTp = {
    "$SURVIVAL_DATA/Character/Char_Male/Animations/char_male_tp_heavytool.rend",
    "$SURVIVAL_DATA/Character/Char_Tools/char_heavytool/char_heavytool_tp_animlist.rend"
}
local renderablesFp = {
    "$SURVIVAL_DATA/Character/Char_Male/Animations/char_male_fp_heavytool.rend",
    "$SURVIVAL_DATA/Character/Char_Tools/char_heavytool/char_heavytool_fp_animlist.rend"
}

sm.tool.preloadRenderables( renderables )
sm.tool.preloadRenderables( renderablesTp )
sm.tool.preloadRenderables( renderablesFp )

local currentRenderablesTp = {}
local currentRenderablesFp = {}
for _, v in ipairs( renderablesTp ) do table.insert( currentRenderablesTp, v ) end
for _, v in ipairs( renderablesFp ) do table.insert( currentRenderablesFp, v ) end
for _, v in ipairs( renderables ) do
    table.insert( currentRenderablesTp, v )
    table.insert( currentRenderablesFp, v )
end

local function isInHotbar( tool )
    if sm.game.getLimitedInventory() then return true end
    if not tool or not sm.exists( tool ) then return false end
    return PortableManager.isToolInOwnerHotbar( tool:getOwner(), tool:getId() )
end

local function getOwnerCharacter( tool )
    local owner = sm.exists( tool ) and tool:getOwner()
    local character = owner and sm.exists( owner ) and owner:getCharacter()
    return ( character and sm.exists( character ) ) and character or nil
end

function RadioPortable.server_onCreate( self )
    local isNew = ( self.storage and self.storage:load() == nil )
    TrackManager.sv_onCreate( self )
    PortableManager.sv_onToolCreate( self, isNew )
end

function RadioPortable.server_onSave( self )
    TrackManager.sv_onSave( self )
end

function RadioPortable.server_onFixedUpdate( self, dt )
    TrackManager.sv_onFixedUpdate( self, dt )
    PortableManager.sv_onToolFixedUpdate( self )
end

function RadioPortable.server_onDestroy( self )
    PortableManager.sv_onToolDestroy( self )
end

function RadioPortable.sv_preparePlace( self, data, player )
    PortableManager.sv_preparePlace( self, data, player )
end

function RadioPortable.sv_setEquipped( self, equipped, player )
    if not self.sv_owner or player == self.sv_owner then
        self.sv_isEquipped = equipped and true or false
        if self.sv_isEquipped then
            PortableManager.sv_onToolEquip( self )
        end
    end
end

function RadioPortable.sv_applyPortableState( self, state )
    PortableManager.sv_applyStateToSelf( self, state )
    TrackManager.sv_broadcastRadioInfo( self )
end

function RadioPortable.sv_onPlacedInWorld( self, args )
    if self.sv_playState then
        TrackManager.sv_changePlayState( self, false )
    end
    if args and args.stopTool then
        self.network:sendToClients( "cl_forceStop" )
    end
end

function RadioPortable.sv_getRadioInfo( self, _, player )
    TrackManager.sv_getRadioInfo( self, player )
end

function RadioPortable.client_onCreate( self )
    self.isLocal = self.tool:isLocal()
    self.hasServerPlaybackSync = true
    self.cl_color = sm.color.new( "170dcaff" )
    self.cl_seenInHotbar = false
    self.cl_wasSwimming = false

    TrackManager.cl_onCreate( self )
    GuiManager.cl_onCreate( self )
    FmManager.cl_onCreate( self )
    PortableManager.cl_registerTool( self )

    self:loadAnimations()

    self.network:sendToServer( "sv_getRadioInfo" )
end

function RadioPortable.client_onRefresh( self )
    self:loadAnimations()
end

function RadioPortable.applyToolColor( self )
    local color = self.cl_color or sm.color.new( "170dcaff" )
    if self.equipped or self.intendedEquipped or ( sm.exists( self.tool ) and self.tool:isEquipped() ) then
        if not self.cl_wasSwimming then
            self.tool:setTpColor( color )
        end
        if self.tool:isLocal() then
            self.tool:setFpColor( color )
        end
    end
end

function RadioPortable.cl_forceStop( self )
    self.cl_playState = false
    self.cl_fmEnabled = false
    self.cl_currentAudio = nil
    self.cl_trackDuration = 0
    self.cl_trackPosition = 0
    self.cl_placedTick = nil
    TrackManager.destroyEffect( self )
    if FmManager and FmManager.cl_onDestroy then
        FmManager.cl_onDestroy( self )
    end
    GuiManager.cl_onClose( self )
end

function RadioPortable.cl_updateRadioInfo( self, data )
    if data and data.color then
        self.cl_color = sm.color.new( data.color )
        self:applyToolColor()
    end
    GuiManager.cl_updateRadioInfo( self, data )
end

function RadioPortable.loadAnimations( self, tpOnly )
    self.tpAnimations = createTpAnimations( self.tool, {
        idle = { "heavytool_idle", { looping = true } },
        sprint = { "heavytool_sprint_idle" },
        pickup = { "heavytool_pickup", { nextAnimation = "idle" } }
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
        landLeft = "heavytool_jump_land_left",
        landRight = "heavytool_jump_land_right",
        crouchIdle = "heavytool_crouch_idle",
        crouchFwd = "heavytool_crouch_run",
        crouchBwd = "heavytool_crouch_runbwd"
    }
    for name, animation in pairs( movementAnimations ) do
        self.tool:setMovementAnimation( name, animation )
    end

    if not tpOnly and self.tool:isLocal() and ( self.equipped or self.intendedEquipped ) then
        self.fpAnimations = createFpAnimations( self.tool, {
            idle = { "heavytool_idle", { looping = true } },
            sprintInto = { "heavytool_sprint_into", { nextAnimation = "sprintIdle", blendNext = 0.2 } },
            sprintIdle = { "heavytool_sprint_idle", { looping = true } },
            sprintExit = { "heavytool_sprint_exit", { nextAnimation = "idle", blendNext = 0 } },
            equip = { "heavytool_pickup", { nextAnimation = "idle" } }
        } )
    end

    setTpAnimation( self.tpAnimations, "idle", 5.0 )
    self.blendTime = 0.2
end

function RadioPortable.client_onUpdate( self, dt )
    if self.isLocal and not sm.game.getLimitedInventory() then
        if isInHotbar( self.tool ) then
            self.cl_seenInHotbar = true
        elseif self.cl_seenInHotbar then
            self.cl_seenInHotbar = false
            self:cl_forceStop()
            return
        end
    end

    GuiManager.cl_onUpdate( self, dt )

    if self.tool:isLocal() and self.fpAnimations then
        updateFpAnimations( self.fpAnimations, self.equipped, dt )
    end

    if not self.equipped then
        if self.intendedEquipped then
            self.intendedEquipped = false
            self.equipped = true
        end
        return
    end

    local character = getOwnerCharacter( self.tool )
    local isSwimming = character ~= nil and character:isSwimming() or false
    if isSwimming ~= self.cl_wasSwimming then
        self.cl_wasSwimming = isSwimming
        if isSwimming then
            self.tool:setTpRenderables( {} )
        else
            self.tool:setTpRenderables( currentRenderablesTp )
            self:loadAnimations( true )
            self:applyToolColor()
        end
    end

    if isSwimming or ( character and character:hasActiveOverrideAnimation() ) then
        return
    end

    local totalWeight = 0.0
    for name, animation in pairs( self.tpAnimations.animations ) do
        animation.time = animation.time + dt

        if name == self.tpAnimations.currentAnimation then
            animation.weight = math.min( animation.weight + ( self.tpAnimations.blendSpeed * dt ), 1.0 )

            if animation.looping and animation.time >= animation.info.duration then
                animation.time = animation.time - animation.info.duration
            end

            if animation.time >= animation.info.duration - self.blendTime and not animation.looping then
                if name == "pickup" then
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
        else
            self.tool:updateAnimation( animation.info.name, animation.time, weight )
        end
    end
end

function RadioPortable.client_onEquip( self )
    sm.effect.playEffect( "audio:event:/char/movement/pickup_mech", self.tool:getPosition() )

    self.intendedEquipped = true
    self.cl_placedTick = nil

    local character = getOwnerCharacter( self.tool )
    local isSwimming = character ~= nil and character:isSwimming() or false
    self.cl_wasSwimming = isSwimming

    self.tool:setTpRenderables( isSwimming and {} or currentRenderablesTp )
    if self.tool:isLocal() then
        self.tool:setFpRenderables( currentRenderablesFp )
        self.network:sendToServer( "sv_setEquipped", true )
    end

    self:loadAnimations()
    if not isSwimming then
        setTpAnimation( self.tpAnimations, "pickup", 0.0001 )
    end
    if self.tool:isLocal() and self.fpAnimations then
        setFpAnimation( self.fpAnimations, "equip", 0.2 )
    end

    self:applyToolColor()
end

function RadioPortable.client_onUnequip( self )
    self.intendedEquipped = false
    self.equipped = false
    self.cl_wasSwimming = false

    if self.tool:isLocal() then
        self.network:sendToServer( "sv_setEquipped", false )
        if sm.game.getLimitedInventory() then
            if self.cl_placedTick and ( sm.game.getCurrentTick() - self.cl_placedTick ) <= 5 then
                self:cl_forceStop()
            end
        elseif self.cl_seenInHotbar and not isInHotbar( self.tool ) then
            self.cl_seenInHotbar = false
            self:cl_forceStop()
        end
    end

    GuiManager.cl_onClose( self )
end

function RadioPortable.client_onToggle( self )
    return false
end

local function updateForceBuildText()
    local valid = ConstructionRayCast( { "terrainSurface", "terrainAsset", "body", "joint" } )
    if valid then
        local keyBindingText = sm.gui.getKeyBinding( "ForceBuild", true )
        sm.gui.setInteractionText( "", keyBindingText, "#{INTERACTION_FORCE_BUILD}" )
    end
end

function RadioPortable.client_onEquippedUpdate( self, primaryState, secondaryState, forceBuildActive )
    if sm.localPlayer.getActiveItem() ~= PORTABLE_RADIO_UUID then
        return false, false
    end

    if forceBuildActive then
        if primaryState == sm.tool.interactState.start then
            self.cl_placedTick = sm.game.getCurrentTick()
            local placement = sm.visualization and sm.visualization.getShapePlacementVisualization and sm.visualization.getShapePlacementVisualization()
            self.network:sendToServer( "sv_preparePlace", {
                worldPos = placement and placement.worldPosition or nil
            } )
        end
        return false, false
    end

    local rayStart = sm.localPlayer.getRaycastStart()
    local rayDir = sm.localPlayer.getDirection()
    local player = sm.localPlayer.getPlayer()
    local character = player and player.character or nil
    local success = sm.physics.raycast( rayStart, rayStart + rayDir * 7.5, character, bit.bor( sm.physics.filter.default, sm.physics.filter.areaTrigger ) )

    if success then
        local keyBindingText = sm.gui.getKeyBinding( "Create", true )
        sm.gui.setInteractionText( "", keyBindingText, "#{INTERACTION_USE}" )
    end

    if primaryState == sm.tool.interactState.start then
        GuiManager.cl_onInteract( self, character, true )
        sm.audio.play( "ConnectTool - Selected" )
    end

    updateForceBuildText()
    return true, false
end

function RadioPortable.client_onDestroy( self )
    PortableManager.cl_unregisterTool( self )
    self:cl_forceStop()
end

local TRACK_SV_CALLBACKS = {
    "sv_changeTrack",
    "sv_changePlayState",
    "sv_changePlaylist",
    "sv_changeFmMode",
    "sv_changeFmFrequency",
}

for _, name in ipairs( TRACK_SV_CALLBACKS ) do
    RadioPortable[ name ] = TrackManager[ name ]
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
    RadioPortable[ name ] = GuiManager[ name ]
end