SignManager = class()

local SIGN_LIMITS = {
    [tostring( sm.uuid.new( "4908ecfb-ec05-42c5-a02a-7675ccc3eb19" ) )] = 6,  -- obj_interactive_textsign_small
    [tostring( sm.uuid.new( "a96232ef-2778-4c23-8a11-7cbc5b1de8b0" ) )] = 11, -- obj_interactive_textsign_large
    [tostring( sm.uuid.new( "46d85e5b-353c-4f06-8fd8-b9ddd3443245" ) )] = 18  -- obj_interactive_textsign_extralarge
}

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

function SignManager.cl_getSignsColors( self )
    local colors = {}
    local signs = SignManager.getConnectedSigns( self )

    for _, entry in ipairs( signs ) do
        local sign = entry.interactable
        local frameIndex = sign:getUvFrameIndex()
        colors[ sign.id ] = ( frameIndex and frameIndex > 0 ) and ( frameIndex + 1 ) or 1
    end

    return colors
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

    for _, entry in ipairs( signs ) do
        local sign = entry.interactable
        local currentColor = colors[ sign.id ] or 1

        local trimmed = ""
        if text and text ~= "" then
            trimmed = utf8Sub( text, 1, entry.limit )
        end

        sm.event.sendToInteractable( sign, "sv_n_changeState", {
            selected = currentColor,
            text = trimmed
        } )
    end
end