-- C1 feasibility only: collect evidence under ordinary Factorio loading rules.
-- Not an acceptance gate or a production fingerprint algorithm.
local function dump(fn, strip)
    if type(string.dump) ~= "function" then return nil, "unavailable" end
    local ok, bytes = pcall(string.dump, fn, strip)
    if not ok or type(bytes) ~= "string" then return nil, "rejected" end
    return bytes, "available"
end

local function describe(bytes, status)
    if not bytes then return status end
    -- Diagnostic checksum only; equality observations below compare full bytes.
    local a, b = 1, 0
    for i = 1, #bytes do
        a = (a + bytes:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return #bytes .. ":" .. a .. ":" .. b
end

local function metadata(fn)
    if type(debug) ~= "table" or type(debug.getinfo) ~= "function" then
        return "unavailable"
    end
    local ok, info = pcall(debug.getinfo, fn, "Su")
    if not ok or type(info) ~= "table" then return "rejected" end
    return table.concat({
        tostring(info.source), tostring(info.what), tostring(info.linedefined),
        tostring(info.lastlinedefined), tostring(info.nparams), tostring(info.nups),
        tostring(info.isvararg),
    }, "|")
end

local function same(a, b)
    if a == nil or b == nil then return "unavailable" end
    return tostring(a == b)
end

local function closure(helper)
    return function(value) return helper(value) end
end

local function increment(value) return value + 1 end
local function decrement(value) return value - 1 end

return function(stage, upstream)
    local original, repeat_original = closure(increment), closure(increment)
    local changed_dependency = closure(decrement)
    assert(original(10) == 11 and repeat_original(10) == 11
        and changed_dependency(10) == 9, "C1 synthetic closure control failed")
    local a, a_status = dump(original, false)
    local b = dump(repeat_original, false)
    local c = dump(changed_dependency, false)
    local sa, sa_status = dump(original, true)
    local sb = dump(repeat_original, true)
    local sc = dump(changed_dependency, true)
    local direct_a = dump(increment, false)
    local direct_b = dump(decrement, false)
    local info_a, info_c = metadata(original), metadata(changed_dependency)
    log("TD-CONTRACT stage=" .. stage
        .. " dump=" .. describe(a, a_status)
        .. " stripped=" .. describe(sa, sa_status)
        .. " repeat_equal=" .. same(a, b)
        .. " changed_capture_equal=" .. same(a, c)
        .. " stripped_repeat_equal=" .. same(sa, sb)
        .. " stripped_changed_capture_equal=" .. same(sa, sc)
        .. " direct_change_equal=" .. same(direct_a, direct_b)
        .. " metadata=" .. info_a
        .. " changed_capture_metadata_equal=" .. tostring(info_a == info_c)
        .. " getupvalue=" .. tostring(type(debug) == "table" and type(debug.getupvalue) == "function"))
    -- Same chunk name and different source-line placement: test whether the
    -- optional strip argument actually removes source/line sensitivity.
    local function compiled(source)
        if type(load) ~= "function" then return nil end
        local ok, chunk = pcall(load, source, "=pycc-contract-line")
        if not ok or type(chunk) ~= "function" then return nil end
        return chunk()
    end
    local f1 = compiled("return function(x) return x + 1 end")
    local f2 = compiled("\nreturn function(x) return x + 1 end")
    local f3 = compiled("return function(x) return x + 2 end")
    if f1 and f2 and f3 then
        assert(f1(10) == 11 and f2(10) == 11 and f3(10) == 12)
        local raw1, raw2, raw3 = dump(f1, false), dump(f2, false), dump(f3, false)
        local strip1, strip2, strip3 = dump(f1, true), dump(f2, true), dump(f3, true)
        log("TD-CONTRACT lines stage=" .. stage
            .. " raw_equal=" .. same(raw1, raw2)
            .. " stripped_equal=" .. same(strip1, strip2)
            .. " changed_body_equal=" .. same(raw1, raw3)
            .. " stripped_changed_body_equal=" .. same(strip1, strip3))
    else
        log("TD-CONTRACT lines stage=" .. stage .. " source_load=unavailable")
    end
    if upstream then
        -- The fixture registry may run before or after the production adapter.
        -- Source metadata identifies what was observed; never presume originals.
        for _, name in ipairs({"process_pickup", "hand_cargo_to",
            "on_configuration_changed", "get_all_drones", "clear_reservations",
            "update_sticker"}) do
            local fn = upstream[name]
            if type(fn) == "function" then
                local bytes, status = dump(fn, false)
                log("TD-CONTRACT upstream symbol=" .. name
                    .. " dump=" .. describe(bytes, status) .. " metadata=" .. metadata(fn))
            else
                log("TD-CONTRACT upstream symbol=" .. name .. " type=" .. type(fn))
            end
        end
    end
end
