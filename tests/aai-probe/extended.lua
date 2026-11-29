-- Exercise real AAI loaders in both directions and against a stopped wagon.
-- Ordinary AAI machines are the control for every refrigerated-tier fixture.
local extended = {}
local part = "pccl-loader-test-spoilable"
local mode = settings.startup["aai-loaders-mode"].value
local east, south = defines.direction.east, defines.direction.south

local function place(surface, name, x, y, direction, kind)
    return assert(surface.create_entity{
        name = name, position = {x, y}, direction = direction,
        type = kind, force = "player", raise_built = true,
    }, "Could not place " .. name .. " at " .. x .. "," .. y)
end

local function pipe(loader)
    local pipes = loader.surface.find_entities_filtered{
        name = loader.name .. "-pipe", position = loader.position, radius = 1.5,
    }
    assert(#pipes == 1, "Missing or duplicate lubricant tank " .. loader.name)
    return pipes[1]
end

local function supply(loader)
    if mode ~= "lubricated" then return end
    local tank = pipe(loader)
    local filter = tank.get_fluid_filter(1)
    local fluid = filter and filter.name or "lubricant"
    assert(tank.insert_fluid{name = fluid, amount = 100} > 0, "Cannot supply " .. loader.name)
end

local function drain(loader, allow_empty)
    local tank = pipe(loader)
    local filter = tank.get_fluid_filter(1)
    local fluid = filter and filter.name or "lubricant"
    local amount = tank.get_fluid_count(fluid)
    if allow_empty and amount == 0 then return end
    assert(amount > 0, "Fixture ran out of lubricant early")
    tank.remove_fluid(1, amount)
    assert(tank.get_fluid_count(fluid) == 0, "Lubricant was not removed")
end

local function loader_count(loader)
    local sum = 0
    for lane = 1, loader.get_max_transport_line_index() do
        sum = sum + loader.get_transport_line(lane).get_item_count(part)
    end
    return sum
end

local function set_filter(loader)
    assert(loader.filter_slot_count > 0, "AAI loader has no filters")
    loader.loader_filter_mode = "whitelist"
    loader.set_filter(1, {name = part})
    assert(loader.get_filter(1).name == part, "Filter not retained")
end

function extended.setup(surface, names)
    -- Known level ground, spaced apart so snap and fluid connections cannot
    -- cross between the ordinary loader and its refrigerated counterparts.
    surface.request_to_generate_chunks({45, 40}, 4)
    surface.force_generate_chunk_requests()
    local area = {{8, 17}, {114, 79}}
    for _, obstacle in ipairs(surface.find_entities_filtered{
        area = area, type = {"tree", "simple-entity", "cliff"},
    }) do obstacle.destroy() end
    local tiles = {}
    for x = 8, 113 do
        for y = 17, 78 do tiles[#tiles + 1] = {name = "landfill", position = {x, y}} end
    end
    surface.set_tiles(tiles, true)

    storage.extended = {}
    for i, name in ipairs(names) do
        local y = 20.5 + 5 * i
        local source = place(surface, "steel-chest", 10.5, y)
        assert(source.insert{name = "iron-plate", count = 100} == 100)
        assert(source.insert{name = part, count = 1000, spoil_percent = 0.5} == 1000)
        local sink = place(surface, "steel-chest", 14.5, y)
        local belt = place(surface, "transport-belt", 12.5, y, east)
        local output = place(surface, name, 11.5, y, east, "output")
        local input = place(surface, name, 13.5, y, east, "input")
        set_filter(output)

        -- Build deliberately wrong types next to an already-placed belt and
        -- container. Record whether ordinary AAI corrects script-built
        -- entities; require the same behaviour from every Mk counterpart.
        local sy = y + 2
        local snap_source = place(surface, "steel-chest", 18.5, sy)
        local snap_sink = place(surface, "steel-chest", 22.5, sy)
        place(surface, "transport-belt", 20.5, sy, east)
        local snap_output = place(surface, name, 19.5, sy, east, "input")
        local snap_input = place(surface, name, 21.5, sy, east, "output")

        -- A stopped wagon aligned east-west, with an input loader north and
        -- an output loader south. Native loader orientation is the direction
        -- of item flow, including input loaders facing the wagon.
        local wx, wy = 41 + 20 * (i - 1), 51
        for rx = wx - 8, wx + 8, 2 do
            place(surface, "straight-rail", rx, wy, east)
        end
        local wagon = place(surface, "cargo-wagon", wx, wy, east)
        wagon.train.manual_mode = true
        local train_belt = place(surface, "transport-belt", wx - 0.5, wy - 2.5, south)
        local train_input = place(surface, name, wx - 0.5, wy - 1.5, south, "input")
        local train_sink = place(surface, "steel-chest", wx - 0.5, wy + 4.5)

        storage.extended[i] = {
            name = name, source = source, sink = sink, belt = belt,
            output = output, input = input, snap_source = snap_source, snap_sink = snap_sink,
            snap_output = snap_output, snap_input = snap_input,
            wagon = wagon, train_input = train_input, train_belt = train_belt, train_sink = train_sink,
            wx = wx, wy = wy, fed = 0,
        }
    end
end

function extended.tick(tick)
    local tests = storage.extended
    if tick == 2 then
        local control
        for i, t in ipairs(tests) do
            local snap = table.concat({
                t.snap_output.loader_type, t.snap_output.direction,
                t.snap_input.loader_type, t.snap_input.direction,
                tostring(t.snap_output.loader_container == t.snap_source),
                tostring(t.snap_input.loader_container == t.snap_sink),
            }, "/")
            control = control or snap
            assert(snap == control, "Script-build snapping differs from ordinary AAI: " .. t.name)
            supply(t.output)
            supply(t.input)
            supply(t.train_input)
            supply(t.snap_output)
            supply(t.snap_input)
        end
        log("AAI-TEST PASS: script-build snap parity before supply " .. control)
    elseif tick == 60 then
        -- AAI temporarily disconnects unlubricated loaders. First supply
        -- lubricant, then allow its update cycle to reconnect them.
        local control
        for _, t in ipairs(tests) do
            local snap = table.concat({
                t.snap_output.loader_type, t.snap_output.direction,
                t.snap_input.loader_type, t.snap_input.direction,
                tostring(t.snap_output.loader_container == t.snap_source),
                tostring(t.snap_input.loader_container == t.snap_sink),
            }, "/")
            control = control or snap
            assert(snap == control, "Lubricated script-build snapping differs from control: " .. t.name)
            assert(t.output.loader_type == "output" and t.output.loader_container == t.source,
                "Output loader disconnected after supply: " .. t.name .. " type=" .. t.output.loader_type .. " dir=" .. t.output.direction)
            assert(t.input.loader_type == "input" and t.input.loader_container == t.sink,
                "Input loader disconnected after supply: " .. t.name .. " type=" .. t.input.loader_type .. " dir=" .. t.input.direction)
            assert(t.train_input.loader_container == t.wagon, "Train input disconnected: " .. t.name)
        end
        log("AAI-TEST PASS: input/output and stopped-wagon connections after startup; snap=" .. control)
    end

    -- Compare a settled transfer window rather than the initial partial
    -- window: AAI enables newly lubricated loaders on staggered updates.
    if tick == 120 then
        for _, t in ipairs(tests) do t.received_start = t.sink.get_item_count(part) end
    end
    local stack_size = script.active_mods["space-age"] and 4 or 1
    local train_target = 16 * stack_size
    if tick >= 65 and tick <= 175 and tick % 5 == 0 then
        for _, t in ipairs(tests) do
            for lane = 1, 2 do
                if t.fed < train_target and t.train_belt.get_transport_line(lane).insert_at_back(
                    {name = part, count = stack_size, spoil_percent = 0.5}, stack_size) then
                    t.fed = t.fed + stack_size
                end
            end
        end
    elseif tick == 240 then
        local transferred
        for _, t in ipairs(tests) do
            local received = t.sink.get_item_count(part) - t.received_start
            transferred = transferred or received
            log("AAI-TEST paired settled throughput " .. t.name .. "=" .. received)
            assert(received > 0 and math.abs(received - transferred) <= 2,
                "Settled paired throughput differs by more than one item per lane: " .. t.name)
            assert(t.sink.get_item_count("iron-plate") == 0 and t.source.get_item_count("iron-plate") == 100,
                "Output whitelist failed: " .. t.name)
            if mode == "lubricated" then
                -- Isolate the whole route: companion tanks may share native
                -- fluid networks. Empty both rather than leave an alternate
                -- source able to replenish the tested output tank.
                drain(t.output)
                drain(t.input, true)
            end
        end
        log("AAI-TEST PASS: paired filtered transfer over settled 120-tick window; ordinary=" .. transferred)
    elseif tick == 300 then
        for _, t in ipairs(tests) do
            local loaded = t.wagon.get_item_count(part)
            assert(t.fed == train_target and loaded == train_target,
                "Train did not receive the complete controlled load: " .. t.name .. " fed=" .. t.fed .. " loaded=" .. loaded)
            assert(loaded + loader_count(t.train_input)
                + t.train_belt.get_transport_line(1).get_item_count(part)
                + t.train_belt.get_transport_line(2).get_item_count(part) == t.fed,
                "Train loading lost or duplicated items")
            t.train_belt.destroy{raise_destroy = true}
            t.train_input.destroy{raise_destroy = true}
            t.loaded = loaded
            local s = t.wagon.surface
            t.train_out_belt = place(s, "transport-belt", t.wx - 0.5, t.wy + 2.5, south)
            t.train_output = place(s, t.name, t.wx - 0.5, t.wy + 1.5, south, "output")
            t.train_receiver = place(s, t.name, t.wx - 0.5, t.wy + 3.5, south, "input")
        end
        log("AAI-TEST PASS: complete train loading; items per train=" .. train_target)
    elseif tick == 302 then
        for _, t in ipairs(tests) do
            supply(t.train_output)
            supply(t.train_receiver)
        end
    elseif tick == 2400 then
        for _, t in ipairs(tests) do
            assert(t.source.insert{name = part, count = 500, spoil_percent = 0.5} == 500,
                "Could not replenish controlled source load")
        end
    elseif mode == "lubricated" and (tick == 320 or tick == 480 or tick == 4000 or tick == 4240) then
        -- Record the ordinary and Mk control states after physically
        -- draining lubricant. AAI can continue running with an empty tank
        -- for a substantial period, so don't assume an instant shutdown.
        for _, t in ipairs(tests) do
            local tank = pipe(t.output)
            local filter = tank.get_fluid_filter(1)
            local amount = tank.get_fluid_count(filter and filter.name or "lubricant")
            log("AAI-TEST lubricant interruption " .. t.name .. " tick=" .. tick
                .. " fluid=" .. amount .. " source=" .. t.source.get_item_count(part)
                .. " connected=" .. tostring(t.output.loader_container == t.source))
            assert(amount == 0, "Lubricant returned without supply: " .. t.name)
        end
    elseif tick == 5200 then
        local transferred
        for _, t in ipairs(tests) do
            local received = t.train_sink.get_item_count(part)
            assert(t.train_output.loader_container == t.wagon and t.train_receiver.loader_container == t.train_sink,
                "Train output route disconnected")
            assert(received == t.loaded and t.wagon.get_item_count(part) == 0, "Train did not fully unload " .. t.name)
            assert(received + t.wagon.get_item_count(part) + loader_count(t.train_output)
                + loader_count(t.train_receiver) + t.train_out_belt.get_transport_line(1).get_item_count(part)
                + t.train_out_belt.get_transport_line(2).get_item_count(part) == t.loaded,
                "Train route lost or duplicated items")
            transferred = transferred or received
            assert(received == transferred, "Train unloading throughput differs")
            assert(t.sink.get_item_count("iron-plate") == 0 and t.source.get_item_count("iron-plate") == 100)
            assert(t.sink.get_item_count(part) + t.source.get_item_count(part)
                + loader_count(t.output) + loader_count(t.input)
                + t.belt.get_transport_line(1).get_item_count(part)
                + t.belt.get_transport_line(2).get_item_count(part) == 1500,
                "Paired route lost or duplicated items")
        end
        log("AAI-TEST PASS: train unloading, conservation, and filters; received=" .. transferred)
        if mode ~= "lubricated" then
            script.finish_test(true)
            return
        end
        -- The controlled spoilable route has completed its conservation
        -- check. Switch to iron plates so that extended depletion testing
        -- is never affected by food spoiling or a chest becoming empty.
        for _, t in ipairs(tests) do
            t.source.get_inventory(defines.inventory.chest).clear()
            t.sink.get_inventory(defines.inventory.chest).clear()
            for _, entity in ipairs{t.output, t.belt, t.input} do
                for lane = 1, entity.get_max_transport_line_index() do
                    entity.get_transport_line(lane).clear()
                end
            end
            t.output.set_filter(1, {name = "iron-plate"})
            assert(t.source.insert{name = "iron-plate", count = 500} == 500)
            t.depletion_start = tick
        end
    elseif mode == "lubricated" and tick > 5200 and (tick - 5200) % 600 == 0 then
        local all_off, oldest, newest, control = true, math.huge, 0, nil
        for _, t in ipairs(tests) do
            local received = t.sink.get_item_count("iron-plate")
            local extracted = 500 - t.source.get_item_count("iron-plate")
            assert(extracted >= 0 and extracted < 500, "Depletion source unexpectedly emptied")
            if storage.aai_restored then
                log("AAI-TEST recovery " .. t.name .. " extracted=" .. extracted .. " received=" .. received)
                assert(received > 0 and extracted > 0, "Loader did not restart on lubricant restoration")
                control = control or received
                assert(math.abs(received - control) <= 15, "Restoration throughput differs from ordinary control")
            else
                for _, loader in ipairs{t.output, t.input} do
                    local tank = pipe(loader)
                    local filter = tank.get_fluid_filter(1)
                    assert(tank.get_fluid_count(filter and filter.name or "lubricant") == 0,
                        "Lubricant returned without supply")
                end
                if extracted == 0 and received == 0 then
                    -- AAI may leave loader_container attached when it
                    -- disables actual transport. The source still holds
                    -- 500 plates and the receiver was emptied; a complete
                    -- window with zero extraction and delivery is decisive.
                    t.off_tick = t.off_tick or tick
                else
                    all_off = false
                end
                if t.off_tick then
                    oldest = math.min(oldest, t.off_tick)
                    newest = math.max(newest, t.off_tick)
                end
                if tick % 6000 == 5200 % 6000 or t.off_tick == tick then
                    log("AAI-TEST depletion " .. t.name .. " tick=" .. tick .. " extracted=" .. extracted
                        .. " received=" .. received .. " stopped=" .. tostring(t.off_tick)
                        .. " output_status=" .. t.output.status .. " input_status=" .. t.input.status)
                end
            end
            t.source.get_inventory(defines.inventory.chest).clear()
            t.sink.get_inventory(defines.inventory.chest).clear()
            assert(t.source.insert{name = "iron-plate", count = 500} == 500)
        end
        if storage.aai_restored then
            log("AAI-TEST PASS: lubricant loss and restoration")
            script.finish_test(true)
        elseif all_off then
            assert(newest - oldest <= 600, "Lubricant shutdown timing differs from ordinary AAI")
            log("AAI-TEST all routes stopped without lubricant by tick " .. tick)
            for _, t in ipairs(tests) do
                supply(t.output)
                supply(t.input)
            end
            storage.aai_restored = true
        elseif tick >= 119800 then
            error("Ordinary or refrigerated AAI did not exhaust its lubricant operating period within the test")
        end
    end
end

return extended
