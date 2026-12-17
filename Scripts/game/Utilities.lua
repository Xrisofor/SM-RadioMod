function getModUUID()
    return sm.json.open( "$CONTENT_DATA/description.json" ).localId
end

function getContentPath()
    return "$CONTENT_" .. getModUUID()
end

CUSTOM_RADIO_UUIDS = {
    [ "d0ad87eb-22ef-41fb-8c39-002e7507d7e3" ] = true, -- obj_custom_radio
    [ "f6b6faf5-2554-49cd-aa49-23af1a6cb2a3" ] = true, -- obj_custom_small_radio
    [ "e2988014-1a09-4079-a498-7e3540d39d40" ] = true  -- obj_tool_portable_radio
}

SPEAKER_BROADCAST_UUIDS = {
    [ tostring( sm.uuid.new( "99ae2a73-b28d-4b7c-a558-104ed1b59b1d" ) ) ] = true, -- obj_custom_radio_speaker
    [ tostring( sm.uuid.new( "4f30498f-75ce-44de-adff-51a9fcf3614b" ) ) ] = true  -- obj_custom_dekotora_ledhorn
}

SIGN_LIMITS = {
    [ tostring( sm.uuid.new( "4908ecfb-ec05-42c5-a02a-7675ccc3eb19" ) ) ] = 6,  -- obj_interactive_textsign_small
    [ tostring( sm.uuid.new( "a96232ef-2778-4c23-8a11-7cbc5b1de8b0" ) ) ] = 11, -- obj_interactive_textsign_large
    [ tostring( sm.uuid.new( "46d85e5b-353c-4f06-8fd8-b9ddd3443245" ) ) ] = 18  -- obj_interactive_textsign_extralarge
}

PARENT_GATE_UUID = sm.uuid.new( "3f7a7d81-e33a-4a73-91b7-7f9f20d8489d" )
PORTABLE_RADIO_UUID = sm.uuid.new( "e2988014-1a09-4079-a498-7e3540d39d40" )