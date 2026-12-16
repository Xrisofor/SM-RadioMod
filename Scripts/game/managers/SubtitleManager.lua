SubtitleManager = class()

local function parseTimestamp( timeStr )
    if not timeStr then return nil end
    local h, m, s, ms = string.match( timeStr, "(%d+):(%d+):(%d+)[,.](%d+)" )
    if not h then return nil end

    return ( tonumber( h ) * 3600 + tonumber( m ) * 60 + tonumber( s ) ) * 1000 + tonumber( ms )
end

function SubtitleManager.parseSrt( rawText )
    if type( rawText ) ~= "string" or rawText == "" then
        return {}
    end

    local entries = {}
    local currentStartMs = nil
    local currentEndMs = nil
    local currentTextLines = {}

    local function flushCurrent()
        if currentStartMs and currentEndMs then
            local text = table.concat( currentTextLines, "\n" )
            text = string.match( text, "^%s*(.-)%s*$" ) or ""
            if text ~= "" then
                table.insert( entries, {
                    start = currentStartMs,
                    endMs = currentEndMs,
                    text = text
                } )
            end
        end
        currentStartMs = nil
        currentEndMs = nil
        currentTextLines = {}
    end

    local normalized = string.gsub( rawText, "\r\n", "\n" )
    normalized = string.gsub( normalized, "\r", "\n" )

    for line in string.gmatch( normalized .. "\n", "([^\n]*)\n" ) do
        local trimmed = string.match( line, "^%s*(.-)%s*$" )

        local tStart, tEnd = string.match( trimmed, "([%d:.,]+)%s*%-%->%s*([%d:.,]+)" )
        if tStart and tEnd then
            flushCurrent()
            currentStartMs = parseTimestamp( tStart )
            currentEndMs = parseTimestamp( tEnd )
        elseif currentStartMs and currentEndMs then
            if trimmed == "" then
                flushCurrent()
            else
                table.insert( currentTextLines, trimmed )
            end
        end
    end
    flushCurrent()

    table.sort( entries, function( a, b ) return a.start < b.start end )
    return entries
end

function SubtitleManager.loadSubtitles( relativePath, modUUID )
    if not relativePath or relativePath == "" then
        return {}
    end

    if type( relativePath ) == "string" and string.find( relativePath, "%-%->" ) then
        return SubtitleManager.parseSrt( relativePath )
    end

    if type( relativePath ) == "string" then
        local fullPath
        if string.sub( relativePath, 1, 1 ) == "$" then
            if modUUID then
                fullPath = string.gsub( relativePath, "^%$CONTENT_DATA", "$CONTENT_" .. tostring( modUUID ) )
            else
                fullPath = relativePath
            end
        else
            local prefix = modUUID and ( "$CONTENT_" .. tostring( modUUID ) ) or getContentPath()
            fullPath = prefix .. "/" .. relativePath
        end

        if not sm.json.fileExists( fullPath ) then
            print( "(Custom Radio / Subtitles) Subtitle file not found: " .. tostring( fullPath ) )
            return {}
        end

        local success, data = pcall( sm.json.open, fullPath )
        if not success or type( data ) ~= "table" then
            print( "(Custom Radio / Subtitles) Failed to parse subtitle JSON: " .. tostring( fullPath ) )
            return {}
        end

        if type( data.subtitles ) == "table" then
            return data.subtitles
        elseif type( data.srt ) == "string" then
            return SubtitleManager.parseSrt( data.srt )
        end
    end

    return {}
end

function SubtitleManager.getCurrentSubtitle( entries, positionMs )
    if not entries or #entries == 0 or not positionMs then
        return nil, 0
    end

    for _, item in ipairs( entries ) do
        local startMs = item.start or item.startMs or 0
        local endMs = item["end"] or item.endMs or 0

        if positionMs >= startMs and positionMs <= endMs then
            local remainingSec = ( endMs - positionMs ) / 1000.0
            return item.text, remainingSec
        end
        if startMs > positionMs then
            break
        end
    end

    return nil, 0
end