SignManager = class()

local SIGN_SCALE_MULTIPLIER = 0.65
local cachedColors = {}
local activeSince = {}
local UV_SYNC_DELAY = 0.1

local function utf8Sub( s, from, to )
    if not s or s == "" then return "" end
    from = from or 1
    to = to or -1

    local len = string.len( s )
    local charIdx = 0
    local byteStart = nil
    local byteEnd = nil

    local p = 1
    while p <= len do
        charIdx = charIdx + 1
        if charIdx == from then
            byteStart = p
        end

        local b = string.byte( s, p )
        local charLen = 1
        if b >= 240 then
            charLen = 4
        elseif b >= 224 then
            charLen = 3
        elseif b >= 192 then
            charLen = 2
        end

        p = p + charLen

        if charIdx == to then
            byteEnd = p - 1
            break
        end
    end

    if not byteStart then return "" end
    byteEnd = byteEnd or ( p - 1 )

    return string.sub( s, byteStart, byteEnd )
end

local function utf8Chars( s )
    local chars = {}
    if not s or s == "" then return chars end

    local len = string.len( s )
    local p = 1
    while p <= len do
        local b = string.byte( s, p )
        local charLen = 1
        if b >= 240 then
            charLen = 4
        elseif b >= 224 then
            charLen = 3
        elseif b >= 192 then
            charLen = 2
        end

        table.insert( chars, string.sub( s, p, p + charLen - 1 ) )
        p = p + charLen
    end

    return chars
end

local function splitTextForSigns( text, signs )
    local results = {}
    for i = 1, #signs do
        results[ i ] = ""
    end

    if not text or text == "" or #signs == 0 then
        return results
    end

    local normalized = string.gsub( text, "\r\n", "\n" )
    normalized = string.gsub( normalized, "\r", "\n" )

    if #signs == 1 then
        local single = string.gsub( normalized, "\n", " " )
        single = string.match( single, "^%s*(.-)%s*$" ) or ""
        results[ 1 ] = utf8Sub( single, 1, signs[ 1 ].limit )
        return results
    end

    local signIdx = 1

    for rawLine in string.gmatch( normalized .. "\n", "([^\n]*)\n" ) do
        if signIdx > #signs then
            break
        end

        local line = string.match( rawLine, "^%s*(.-)%s*$" ) or ""
        if line ~= "" then
            local current = ""
            local currentLen = 0

            for word in string.gmatch( line, "%S+" ) do
                if signIdx > #signs then
                    break
                end

                local wordChars = utf8Chars( word )
                local wordLen = #wordChars
                local limit = signs[ signIdx ].limit or 6
                local needSpace = ( currentLen > 0 ) and 1 or 0

                if currentLen + needSpace + wordLen <= limit then
                    current = current .. ( needSpace == 1 and " " or "" ) .. word
                    currentLen = currentLen + needSpace + wordLen
                else
                    if currentLen > 0 then
                        results[ signIdx ] = current
                        signIdx = signIdx + 1
                        current = ""
                        currentLen = 0

                        if signIdx > #signs then
                            break
                        end
                        limit = signs[ signIdx ].limit or 6
                    end

                    if wordLen > limit then
                        local pos = 1
                        while pos <= wordLen and signIdx <= #signs do
                            limit = signs[ signIdx ].limit or 6
                            local slice = table.concat( wordChars, "", pos, math.min( wordLen, pos + limit - 1 ) )
                            pos = pos + limit

                            if pos <= wordLen then
                                results[ signIdx ] = slice
                                signIdx = signIdx + 1
                            else
                                current = slice
                                currentLen = #utf8Chars( slice )
                            end
                        end
                    else
                        current = word
                        currentLen = wordLen
                    end
                end
            end

            if signIdx <= #signs and currentLen > 0 then
                results[ signIdx ] = current
                signIdx = signIdx + 1
            end
        end
    end

    return results
end

local function cacheSignColor( sign )
    if sign and sign.interactable and sm.exists( sign.interactable ) and sign.cl and sign.cl.state and sign.cl.state.selected then
        cachedColors[ sign.interactable.id ] = sign.cl.state.selected
    end
end

function SignManager.sv_ensurePatch()
    if not DigitalSign or DigitalSign._customRadioServerPatched then
        return
    end

    DigitalSign._customRadioServerPatched = true

    function DigitalSign.sv_customRadioSetText( sign, data )
        local text = type( data ) == "table" and ( data.text or "" ) or ( data or "" )
        local fallbackColor = type( data ) == "table" and data.fallbackColor or 1
        local selected = ( sign.sv and sign.sv.saved and sign.sv.saved.selected ) or fallbackColor or 1

        if sign.data and sign.data.maxTextLength then
            text = utf8Sub( text, 1, sign.data.maxTextLength )
        end

        if sign.sv and sign.sv.saved and sign.sv.saved.text == text then
            return
        end

        sign:sv_n_changeState( {
            selected = selected,
            text = text
        } )
    end
end

function SignManager.cl_ensurePatch( self )
    if not DigitalSign or DigitalSign._customRadioPatched then
        return
    end

    DigitalSign._customRadioPatched = true
    local origUpdateLook = DigitalSign.cl_updateLook
    local origUpdateUvFrame = DigitalSign.cl_updateUvFrame
    local origOnClientDataUpdate = DigitalSign.client_onClientDataUpdate

    function DigitalSign.client_onClientDataUpdate( sign, data )
        origOnClientDataUpdate( sign, data )
        cacheSignColor( sign )
    end

    function DigitalSign.cl_updateUvFrame( sign )
        cacheSignColor( sign )
        origUpdateUvFrame( sign )
    end

    function DigitalSign.cl_updateLook( sign )
        if sign.cl and sign.cl.textWidth == nil and sign.cl_textLimit then
            sign:cl_textLimit( ( sign.cl.state and sign.cl.state.text ) or "" )
        end

        cacheSignColor( sign )
        origUpdateLook( sign )

        if not sign.cl or not sign.cl.textEffect or not sm.exists( sign.cl.textEffect ) then
            return
        end

        local parent = sign.interactable and sign.interactable:getSingleParent()
        local parentShape = parent and parent:getShape()
        if parentShape and CUSTOM_RADIO_UUIDS[ tostring( parentShape.uuid ) ] then
            local scale = sm.vec3.new( sign.data.scale.x, sign.data.scale.y, sign.data.scale.z )
            if ( sign.cl.textWidth or 0 ) > sign.data.maxTextWidth then
                scale = scale * sign.data.oversizeScale
            end
            sign.cl.textEffect:setScale( scale * SIGN_SCALE_MULTIPLIER )
        end
    end

    if self then
        for _, entry in ipairs( SignManager.getConnectedSigns( self ) ) do
            sm.event.sendToInteractable( entry.interactable, "cl_updateLook" )
        end
    end
end

function SignManager.isSignShape( shape )
    return shape ~= nil and SIGN_LIMITS[ tostring( shape.uuid ) ] ~= nil
end

function SignManager.getConnectedSigns( self )
    if not self.interactable or not sm.exists( self.interactable ) then
        return {}
    end

    local signs = {}
    for _, child in ipairs( self.interactable:getChildren() ) do
        if sm.exists( child ) then
            local shape = child:getShape()
            if SignManager.isSignShape( shape ) then
                table.insert( signs, {
                    interactable = child,
                    limit = SIGN_LIMITS[ tostring( shape.uuid ) ]
                } )
            end
        end
    end

    return signs
end

function SignManager.areSignsReady( self, now )
    local signs = SignManager.getConnectedSigns( self )
    for _, entry in ipairs( signs ) do
        local sign = entry.interactable
        if not sign.active then
            activeSince[ sign.id ] = nil
            return false
        end
        local since = activeSince[ sign.id ]
        if not since then
            activeSince[ sign.id ] = now or 0
            return false
        end
        if ( ( now or 0 ) - since ) < UV_SYNC_DELAY then
            return false
        end
    end
    return true
end

function SignManager.cl_getSignsColors( self, now )
    SignManager.cl_ensurePatch( self )

    local colors = {}
    local hasPending = false
    local signs = SignManager.getConnectedSigns( self )
    local currentTime = now or 0

    for _, entry in ipairs( signs ) do
        local sign = entry.interactable
        if sign.active then
            local since = activeSince[ sign.id ]
            if not since then
                activeSince[ sign.id ] = currentTime
                hasPending = true
            elseif ( currentTime - since ) < UV_SYNC_DELAY then
                hasPending = true
            else
                local frameIndex = sign:getUvFrameIndex()
                if frameIndex and frameIndex >= 0 then
                    local color = frameIndex + 1
                    cachedColors[ sign.id ] = color
                    colors[ sign.id ] = color
                else
                    hasPending = true
                end
            end
        else
            activeSince[ sign.id ] = nil
            hasPending = true
        end
    end

    return colors, hasPending
end

function SignManager.sv_updateSigns( self, data )
    local text = type( data ) == "table" and data.text or data
    local colors = type( data ) == "table" and ( data.colors or {} ) or {}

    if self.interactable and sm.exists( self.interactable ) then
        self.interactable.active = ( text ~= nil and text ~= "" )
    end

    local signs = SignManager.getConnectedSigns( self )
    if #signs == 0 then
        return
    end

    SignManager.sv_ensurePatch()

    local chunks = splitTextForSigns( text, signs )

    for i, entry in ipairs( signs ) do
        local sign = entry.interactable
        local knownColor = colors[ sign.id ]
        local chunk = chunks[ i ] or ""

        if DigitalSign and DigitalSign.sv_customRadioSetText then
            sm.event.sendToInteractable( sign, "sv_customRadioSetText", {
                text = chunk,
                fallbackColor = knownColor or 1
            } )
        elseif knownColor ~= nil and text ~= nil and text ~= "" then
            sm.event.sendToInteractable( sign, "sv_n_changeState", {
                selected = knownColor,
                text = chunk
            } )
        end
    end
end