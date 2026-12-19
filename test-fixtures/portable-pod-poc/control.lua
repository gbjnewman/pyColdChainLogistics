local POD = "pccl-poc-loaded-pod"
local SPOILABLE = "pccl-poc-spoilable"
local ROCKET_SPOILABLE = "pccl-poc-rocket-spoilable"
local PACK_IDLE_TICKS = 120

local loaded_from_save = false
local reload_start_tick
local completed = false
local loaded_rocket_transit_save = false

local function check(condition, message)
    if not condition then
        error("PORTABLE-POD POC FAIL: " .. message, 2)
    end
end

local function create_entity(surface, name, position, direction)
    local entity = surface.create_entity {
        name = name,
        position = position,
        direction = direction,
        force = game.forces.player,
    }
    check(entity and entity.valid, "Could not create " .. name)
    return entity
end

local function create_chest(surface, position)
    return create_entity(surface, "steel-chest", position)
end

local function count_items(inventory, name)
    local count = 0
    for index = 1, #inventory do
        local stack = inventory[index]
        if stack.valid_for_read and stack.name == name then count = count + stack.count end
    end
    return count
end

local function find_item_stack_by_number(inventory, name, item_number)
    for index = 1, #inventory do
        local stack = inventory[index]
        if stack.valid_for_read and stack.name == name
            and stack.item and stack.item.valid
            and stack.item.item_number == item_number then
            return stack
        end
    end
end

local function verify_rocket_pod(test, index, item, location)
    check(item and item.valid and item.is_item_with_inventory,
        location .. ": pod LuaItem is missing or invalid")
    check(item.item_number == test.pod_numbers[index],
        location .. ": pod item_number changed")
    local stack = item.item_stack
    check(stack and stack.valid_for_read and stack.name == POD
        and stack.quality.name == "rare",
        location .. ": pod item or its quality changed")
    local nested = item.get_inventory(defines.inventory.item_main)
    check(nested and nested[1].valid_for_read,
        location .. ": pod nested inventory is missing")
    local cargo = nested[1]
    check(cargo.name == ROCKET_SPOILABLE and cargo.count == 1
        and cargo.quality.name == "rare"
        and cargo.spoil_tick == test.spoil_ticks[index],
        location .. ": nested cargo, quality or spoil metadata changed")
    check(storage.poc_pod_charge_by_item_number[item.item_number]
        == test.charge_values[index],
        location .. ": item-number-keyed charge state changed")
end

local function create_rocket_feasibility_test(surface)
    surface.request_to_generate_chunks({1100, 100}, 2)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for x = 1078, 1122 do
        for y = 78, 122 do
            tiles[#tiles + 1] = {name = "landfill", position = {x = x, y = y}}
        end
    end
    surface.set_tiles(tiles, false, true, true, false)

    local force = game.forces.player
    force.unlock_space_platforms()
    force.unlock_travel_to_space_platforms = true
    local platform = force.create_space_platform {
        name = "PCCl rocket feasibility",
        planet = "nauvis",
        starter_pack = "space-platform-starter-pack",
    }
    check(platform and platform.valid, "Could not create the Space Age test platform")
    local hub = platform.apply_starter_pack(true)
    check(hub and hub.valid, "Could not apply the platform starter pack")
    local has_input_hatch = false
    for _, hatch in ipairs(hub.cargo_hatches) do
        if hatch.valid and hatch.is_input_compatible and not hatch.busy and not hatch.reserved then
            has_input_hatch = true
            break
        end
    end
    check(has_input_hatch, "The test platform has no available incoming cargo hatch")

    local silo = create_entity(surface, "pccl-poc-rocket-silo", {x = 1100.5, y = 100.5})
    silo.send_to_orbit_automatically = false
    silo.rocket_parts = 100

    local source = create_chest(surface, {x = 1080.5, y = 100.5})
    local source_inventory = source.get_inventory(defines.inventory.chest)
    check(source_inventory, "Rocket payload source has no inventory")

    local pod_items, pod_numbers, spoil_ticks, charge_values = {}, {}, {}, {}
    storage.poc_pod_charge_by_item_number = {}
    for index = 1, 4 do
        local stack = source_inventory[index]
        check(stack.set_stack {name = POD, count = 1, quality = "rare"},
            "Could not create rocket test pod " .. index)
        local nested = stack.get_inventory(defines.inventory.item_main)
        check(nested and #nested >= 1, "Rocket test pod has no nested inventory")
        check(nested[1].set_stack {
            name = ROCKET_SPOILABLE, count = 1, quality = "rare",
        }, "Could not create heavy nested cargo for pod " .. index)
        local spoil_tick = game.tick + 100000 + index
        nested[1].spoil_tick = spoil_tick

        local item = stack.item
        check(item and item.valid and item.item_number,
            "Rocket test pod has no stable LuaItem identity")
        pod_items[index] = item
        pod_numbers[index] = item.item_number
        spoil_ticks[index] = spoil_tick
        charge_values[index] = 987650 + index
        storage.poc_pod_charge_by_item_number[item.item_number] = charge_values[index]
        check(nested.weight > prototypes.item[POD].weight * 3,
            "Nested test cargo must weigh more than the test rocket's total lift limit")
    end

    check(prototypes.item[POD].weight == prototypes.item["portable-cold-chain-pod"].weight,
        "Rocket POC pod weight differs from the production pod prototype")

    storage.rocket_test = {
        stage = "waiting-for-rocket",
        started_tick = game.tick,
        silo = silo,
        source = source,
        silo_unit_number = silo.unit_number,
        source_unit_number = source.unit_number,
        surface_index = surface.index,
        silo_position = {x = silo.position.x, y = silo.position.y},
        source_position = {x = source.position.x, y = source.position.y},
        platform_index = platform.index,
        hub_unit_number = hub.unit_number,
        pod_items = pod_items,
        pod_numbers = pod_numbers,
        spoil_ticks = spoil_ticks,
        charge_values = charge_values,
        lift_weight = prototypes.item[POD].weight * 3,
    }
    log("PORTABLE-POD ROCKET POC INIT PASS: Space Age platform, weight-limited rocket silo and four loaded pods created")
end

local function run_rocket_feasibility_test(event)
    local test = storage.rocket_test
    if not test or test.stage == "complete" then return end

    if test.stage == "waiting-for-rocket" then
        local silo = test.silo
        if not (silo and silo.valid) and test.silo_unit_number then
            silo = game.get_entity_by_unit_number(test.silo_unit_number)
        end
        if not (silo and silo.valid) then
            local surface = game.surfaces[test.surface_index]
            local found = surface and surface.find_entities_filtered {
                name = "pccl-poc-rocket-silo",
                position = test.silo_position,
                radius = 1,
            }
            silo = found and found[1]
        end
        check(silo and silo.valid, "Test rocket silo could not be recovered after save/load")
        if silo.rocket_silo_status ~= defines.rocket_silo_status.rocket_ready then
            if event.tick - test.started_tick > 1800 then
                error("PORTABLE-POD ROCKET POC FAIL: rocket silo did not become ready; status="
                    .. tostring(silo.rocket_silo_status) .. " parts=" .. tostring(silo.rocket_parts))
            end
            return
        end

        local source = test.source
        if not (source and source.valid) and test.source_unit_number then
            source = game.get_entity_by_unit_number(test.source_unit_number)
        end
        if not (source and source.valid) then
            local surface = game.surfaces[test.surface_index]
            local found = surface and surface.find_entities_filtered {
                name = "steel-chest",
                position = test.source_position,
                radius = 1,
            }
            source = found and found[1]
        end
        check(source and source.valid, "Rocket payload source could not be recovered after save/load")
        local source_inventory = source.get_inventory(defines.inventory.chest)
        local rocket_inventory = silo.get_inventory(defines.inventory.rocket_silo_rocket)
        check(source_inventory and rocket_inventory and rocket_inventory.valid,
            "Could not access the source or rocket payload inventory")

        for index = 1, 3 do
            local source_stack = find_item_stack_by_number(
                source_inventory, POD, test.pod_numbers[index])
            check(source_stack, "Source chest lost preloaded pod " .. index)

            -- Insert a real empty pod first so the engine applies its native
            -- rocket weight limit. Swapping the preloaded pod into that slot
            -- preserves the original LuaItem and nested cargo.
            local inserted = rocket_inventory.insert {name = POD, count = 1}
            check(inserted == 1,
                "Could not allocate rocket payload pod slot " .. index
                    .. "; slots=" .. #rocket_inventory
                    .. " weight=" .. rocket_inventory.weight
                    .. " max_weight=" .. tostring(rocket_inventory.max_weight))

            local target_stack
            for slot = 1, #rocket_inventory do
                local candidate = rocket_inventory[slot]
                if candidate.valid_for_read and candidate.name == POD then
                    local item = candidate.item
                    local is_original_pod = false
                    if item and item.valid then
                        for source_index = 1, 4 do
                            if item.item_number == test.pod_numbers[source_index] then
                                is_original_pod = true
                                break
                            end
                        end
                    end
                    if not is_original_pod then
                        target_stack = candidate
                        break
                    end
                end
            end
            check(target_stack,
                "Could not find newly allocated rocket payload slot " .. index
                    .. "; slots=" .. #rocket_inventory
                    .. " pod_count=" .. count_items(rocket_inventory, POD))
            check(target_stack.swap_stack(source_stack),
                "Rocket payload rejected preloaded item-with-inventory pod " .. index
                    .. "; weight=" .. rocket_inventory.weight
                    .. " max_weight=" .. tostring(rocket_inventory.max_weight))

            -- The newly inserted empty pod was swapped back into the source chest.
            source_stack.clear()
            verify_rocket_pod(test, index, test.pod_items[index], "rocket payload")
            check(target_stack.name == POD
                and target_stack.item.item_number == test.pod_numbers[index],
                "Rocket payload slot does not contain the original pod item " .. index)
        end

        check(count_items(rocket_inventory, POD) == 3,
            "Rocket payload does not contain exactly three pods")
        check(rocket_inventory.weight == test.lift_weight,
            "Rocket payload weight does not equal three fixed outer pod weights; actual="
                .. tostring(rocket_inventory.weight))
        check(rocket_inventory.max_weight == test.lift_weight,
            "Rocket payload inventory has the wrong weight limit; actual max_weight="
                .. tostring(rocket_inventory.max_weight))
        local can_insert_fourth = rocket_inventory.can_insert {
            name = POD, count = 1, quality = "rare",
        }
        local fourth_inserted = rocket_inventory.insert {
            name = POD, count = 1, quality = "rare",
        }
        log("PORTABLE-POD ROCKET CAPACITY CHECK: weight=" .. rocket_inventory.weight
            .. " max_weight=" .. tostring(rocket_inventory.max_weight)
            .. " can_insert_fourth=" .. tostring(can_insert_fourth)
            .. " inserted_fourth=" .. fourth_inserted)
        check(fourth_inserted == 0,
            "Rocket inventory inserted a fourth pod beyond its fixed outer-weight limit")
        check(count_items(rocket_inventory, POD) == 3
            and rocket_inventory.weight == test.lift_weight,
            "Rejected fourth-pod insertion changed the rocket payload")
        local fourth = find_item_stack_by_number(source_inventory, POD, test.pod_numbers[4])
        check(fourth and fourth.valid_for_read,
            "The rejected fourth pod was lost or partially transferred")

        local platform = game.forces.player.platforms[test.platform_index]
        local hub = game.get_entity_by_unit_number(test.hub_unit_number)
        check(platform and platform.valid and hub and hub.valid,
            "Destination platform or hub disappeared before rocket launch")
        local input_hatch
        for _, hatch in ipairs(hub.cargo_hatches) do
            if hatch.valid and hatch.is_input_compatible and not hatch.busy and not hatch.reserved then
                input_hatch = hatch
                break
            end
        end
        check(input_hatch, "The platform has no available incoming cargo hatch")
        local destination = {
            type = defines.cargo_destination.station,
            station = hub,
            hatch = input_hatch,
        }
        check(silo.launch_rocket(destination),
            "Rocket silo refused to launch the loaded pod payload")
        test.stage = "launching"
        test.launch_tick = event.tick
        log("PORTABLE-POD ROCKET CAPACITY PASS: three pods fit the weight-limited rocket; nested cargo weight is excluded and a fourth pod is rejected")
        return
    end

    if test.stage == "transit-saved" and loaded_rocket_transit_save then
        local cargo_pod = test.cargo_pod
        check(cargo_pod and cargo_pod.valid,
            "Cargo pod reference did not survive save/load during rocket transit")
        local cargo_inventory = cargo_pod.get_inventory(defines.inventory.cargo_unit)
        check(cargo_inventory and count_items(cargo_inventory, POD) == 3,
            "Rocket cargo pod lost its three item-with-inventory pods across transit save/load")
        for index = 1, 3 do
            local stored_item = test.pod_items[index]
            check(stored_item and stored_item.valid
                and stored_item.item_number == test.pod_numbers[index],
                "Stored LuaItem reference did not survive transit save/load")
            verify_rocket_pod(test, index, stored_item, "stored LuaItem after transit save/load")
            local stack = find_item_stack_by_number(
                cargo_inventory, POD, test.pod_numbers[index])
            check(stack and stack.item.item_number == stored_item.item_number,
                "Rocket cargo pod does not contain the same stored LuaItem after reload")
            verify_rocket_pod(test, index, stack.item, "reloaded rocket cargo pod")
        end
        test.stage = "resuming"
        test.resume_tick = event.tick
        loaded_rocket_transit_save = false
        log("PORTABLE-POD ROCKET RELOAD PASS: cargo pod, nested cargo, quality, item numbers and charge state survived a transit save/load")
        return
    end

    if test.stage == "resuming" then
        local cargo_pod = test.cargo_pod
        if not (cargo_pod and cargo_pod.valid) then
            if event.tick - test.resume_tick > 1200 then
                error("PORTABLE-POD ROCKET POC FAIL: cargo pod disappeared before platform delivery")
            end
            return
        end

        local state = cargo_pod.cargo_pod_state
        if state == "ascending" then
            cargo_pod.force_finish_ascending()
        elseif state == "descending" then
            cargo_pod.force_finish_descending()
        elseif event.tick - test.resume_tick > 1200 then
            error("PORTABLE-POD ROCKET POC FAIL: cargo pod did not reach platform delivery; state="
                .. tostring(state))
        end
    end
end


local function same_position(a, b)
    return a and b and math.abs(a.x - b.x) < 0.01 and math.abs(a.y - b.y) < 0.01
end
local function reaches_entity(position, entity_position)
    return math.floor(position.x) == math.floor(entity_position.x)
        and math.floor(position.y) == math.floor(entity_position.y)
        and math.abs(position.x - entity_position.x) <= 0.3
        and math.abs(position.y - entity_position.y) <= 0.3
end
local function count_filled_slots(inventory)
    local count = 0
    for index = 1, #inventory do
        if inventory[index].valid_for_read then count = count + 1 end
    end
    return count
end
local function create_portable_loop_test(surface)
    surface.request_to_generate_chunks({60, 60}, 2)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for x = 40, 80 do
        for y = 40, 80 do tiles[#tiles + 1] = {name = "landfill", position = {x = x, y = y}} end
    end
    surface.set_tiles(tiles, false, false, false, false)

    -- First input inserter feeds the reusable pod and quality-bearing spoilable stacks.
    local feed_inserter = create_entity(surface, "burner-inserter",
        {x = 60.5, y = 60.5}, defines.direction.north)
    local source = create_chest(surface, feed_inserter.pickup_position)
    local packer = create_entity(surface, "portable-pod-packer", feed_inserter.drop_position)
    script.raise_script_built {entity = packer}
    local packer_inventory = packer.get_inventory(defines.inventory.chest)
    check(packer_inventory, "Packer has no input inventory")

    local proxy = surface.find_entity("portable-pod-power-proxy",
        {x = packer.position.x, y = packer.position.y + 1})
    check(proxy and proxy.valid, "Packer charger was not created")
    local pole = create_entity(surface, "medium-electric-pole",
        {x = packer.position.x, y = packer.position.y + 2})
    local accumulator = create_entity(surface, "accumulator",
        {x = packer.position.x + 2, y = packer.position.y + 2})
    accumulator.energy = 0
    local source_inventory = source.get_inventory(defines.inventory.chest)
    check(source_inventory[4].set_stack {name = "portable-cold-chain-pod", count = 1, quality = "rare"},
        "Could not create the empty portable pod")
    local original_pod = source_inventory[4].item
    check(original_pod and original_pod.valid and original_pod.item_number,
        "Empty pod has no stable item identity")
    local original_inventory = source_inventory[4].get_inventory(defines.inventory.item_main)
    check(original_inventory and original_inventory.is_empty()
        and #original_inventory > 15, "Rare pod did not receive native quality-scaled slots")
    check(source_inventory[5].set_stack {name = "pccl-poc-spoilable", count = 2},
        "Could not create normal-quality spoilable cargo")
    check(source_inventory[6].set_stack {name = "pccl-poc-spoilable", count = 1, quality = "rare"},
        "Could not create rare-quality spoilable cargo")
    local normal_spoil_tick = game.tick + 3000
    local rare_spoil_tick = game.tick + 3200
    source_inventory[5].spoil_tick = normal_spoil_tick
    source_inventory[6].spoil_tick = rare_spoil_tick

    -- A second inserter feeds non-spoilable raw material from a single-slot source.
    local feed_inserter_b = create_entity(surface, "burner-inserter",
        {x = packer.position.x - 1, y = packer.position.y}, defines.direction.east)
    if not reaches_entity(feed_inserter_b.drop_position, packer.position) then
        feed_inserter_b.destroy()
        feed_inserter_b = create_entity(surface, "burner-inserter",
            {x = packer.position.x - 1, y = packer.position.y}, defines.direction.west)
    end
    check(reaches_entity(feed_inserter_b.drop_position, packer.position),
        "Could not orient the second input inserter toward the packer")
    local source_b = create_entity(surface, "pccl-poc-single-slot-chest",
        feed_inserter_b.pickup_position)
    local source_b_inventory = source_b.get_inventory(defines.inventory.chest)
    check(source_b_inventory and source_b_inventory[1].set_stack {name = "copper-ore", count = 4},
        "Could not create non-spoilable mixed cargo")

    -- An already-loaded pod is deliberately placed in the input by script;
    -- the packer must reject it rather than create a nested pod.
    check(packer_inventory[1].set_stack {name = "portable-cold-chain-pod", count = 1},
        "Could not create the nested-pod exclusion fixture")
    local rejected_nested = packer_inventory[1].get_inventory(defines.inventory.item_main)
    check(rejected_nested[1].set_stack {name = "iron-plate", count = 1},
        "Could not load the excluded pod")
    local excluded_number = packer_inventory[1].item.item_number

    local feed_fuel = feed_inserter.get_fuel_inventory()
    check(feed_fuel and feed_fuel.insert {name = "coal", count = 5} == 5,
        "Could not fuel the first packer input inserter")
    local feed_fuel_b = feed_inserter_b.get_fuel_inventory()
    check(feed_fuel_b and feed_fuel_b.insert {name = "coal", count = 5} == 5,
        "Could not fuel the second packer input inserter")

    local packer_output_position = {x = packer.position.x + 1, y = packer.position.y}
    local packer_output = surface.find_entity("portable-pod-output-port", packer_output_position)
    check(packer_output and packer_output.valid, "Packer output chest was not created")

    local transfer_inserter = create_entity(surface, "burner-inserter",
        {x = packer.position.x + 2, y = packer.position.y}, defines.direction.east)
    if not same_position(transfer_inserter.pickup_position, packer_output_position) then
        transfer_inserter.destroy()
        transfer_inserter = create_entity(surface, "burner-inserter",
            {x = packer.position.x + 2, y = packer.position.y}, defines.direction.west)
    end
    check(same_position(transfer_inserter.pickup_position, packer_output_position),
        "Could not orient the pod transfer inserter to the packer output chest")

    local unpacker = create_entity(surface, "portable-pod-unpacker", transfer_inserter.drop_position)
    script.raise_script_built {entity = unpacker}
    transfer_inserter.set_filter(1, "copper-ore")
    transfer_inserter.inserter_filter_mode = "whitelist"
    transfer_inserter.use_filters = true
    local transfer_fuel = transfer_inserter.get_fuel_inventory()
    check(transfer_fuel and transfer_fuel.insert {name = "coal", count = 5} == 5,
        "Could not fuel the pod transfer inserter")

    local unpacker_output_position = {x = unpacker.position.x + 1, y = unpacker.position.y}
    local unpacker_output = surface.find_entity("portable-pod-output-port", unpacker_output_position)
    check(unpacker_output and unpacker_output.valid, "Unpacker output chest was not created")
    local unpacker_output_inventory = unpacker_output.get_inventory(defines.inventory.chest)
    check(unpacker_output_inventory, "Unpacker output chest did not expose its inventory")

    local fillers = {
        "iron-plate", "copper-plate", "steel-plate", "plastic-bar", "stone-brick",
        "concrete", "electronic-circuit", "advanced-circuit", "processing-unit",
        "battery", "coal", "stone", "wood", "copper-cable",
    }
    for _, name in ipairs(fillers) do
        check(unpacker_output_inventory.insert {name = name, count = 1} == 1,
            "Could not fill unpacker output slot with " .. name)
    end

    storage.portable_pod_loop = {
        source = source, feed_inserter = feed_inserter,
        source_b = source_b, feed_inserter_b = feed_inserter_b,
        packer = packer, packer_output = packer_output,
        transfer_inserter = transfer_inserter, unpacker = unpacker,
        unpacker_output = unpacker_output,
        normal_spoil_tick = normal_spoil_tick, rare_spoil_tick = rare_spoil_tick,
        power_proxy = proxy, accumulator = accumulator, pole = pole,
        original_pod = original_pod, original_number = original_pod.item_number,
        original_slots = #original_inventory, excluded_number = excluded_number,
        started_tick = game.tick, phase = "feeding",
    }
    log("PORTABLE-LOOP POC INIT PASS: two inserter-fed mixed inputs and blocked-output unpacker fixtures created")
end
local function find_pod_for_test(state)
    local unpacker_inventory = state.unpacker.get_inventory(defines.inventory.chest)
    if unpacker_inventory[1].valid_for_read
        and unpacker_inventory[1].name == "portable-cold-chain-pod" then return unpacker_inventory[1] end
    local output_inventory = state.packer_output.get_inventory(defines.inventory.chest)
    if output_inventory[1].valid_for_read
        and output_inventory[1].name == "portable-cold-chain-pod" then return output_inventory[1] end
    local held = state.transfer_inserter.held_stack
    if held and held.valid_for_read and held.name == "portable-cold-chain-pod" then return held end
end
local function run_portable_loop_test(event)
    local state = storage.portable_pod_loop
    if not state or state.done then return end
    local source_inventory = state.source.get_inventory(defines.inventory.chest)
    local output_inventory = state.unpacker_output.get_inventory(defines.inventory.chest)
    local unpacker_inventory = state.unpacker.get_inventory(defines.inventory.chest)

    if state.phase == "feeding" then
        local held_a = state.feed_inserter.held_stack
        local held_b = state.feed_inserter_b.held_stack
        local source_b_inventory = state.source_b.get_inventory(defines.inventory.chest)
        if source_inventory.get_item_count() == 0 and source_b_inventory.get_item_count() == 0
            and not (held_a and held_a.valid_for_read)
            and not (held_b and held_b.valid_for_read) then
            state.feed_finished_tick = event.tick
            state.phase = "waiting-for-pack"
        elseif event.tick - state.started_tick > 360 then
            local fuel_a = state.feed_inserter.get_fuel_inventory()
            local fuel_b = state.feed_inserter_b.get_fuel_inventory()
            local pickup_a, drop_a = state.feed_inserter.pickup_position, state.feed_inserter.drop_position
            local pickup_b, drop_b = state.feed_inserter_b.pickup_position, state.feed_inserter_b.drop_position
            local packer_inventory = state.packer.get_inventory(defines.inventory.chest)
            log("PORTABLE-LOOP POC INPUT DIAG: source-a=" .. source_inventory.get_item_count()
                .. " source-b=" .. source_b_inventory.get_item_count()
                .. " held-a=" .. tostring(held_a and held_a.valid_for_read and held_a.name or "empty")
                .. " held-b=" .. tostring(held_b and held_b.valid_for_read and held_b.name or "empty")
                .. " active-a=" .. tostring(state.feed_inserter.active)
                .. " active-b=" .. tostring(state.feed_inserter_b.active)
                .. " fuel-a=" .. tostring(fuel_a and fuel_a.get_item_count("coal") or -1)
                .. " fuel-b=" .. tostring(fuel_b and fuel_b.get_item_count("coal") or -1)
                .. " pickup-a=(" .. pickup_a.x .. "," .. pickup_a.y .. ")"
                .. " drop-a=(" .. drop_a.x .. "," .. drop_a.y .. ")"
                .. " pickup-b=(" .. pickup_b.x .. "," .. pickup_b.y .. ")"
                .. " drop-b=(" .. drop_b.x .. "," .. drop_b.y .. ")"
                .. " packer-items=" .. tostring(packer_inventory and packer_inventory.get_item_count() or -1)
                .. " spoilable=" .. tostring(packer_inventory and count_items(packer_inventory, "pccl-poc-spoilable") or -1)
                .. " copper-ore=" .. tostring(packer_inventory and packer_inventory.get_item_count("copper-ore") or -1)
                .. " nested-pod=" .. tostring(packer_inventory and packer_inventory.get_item_count("portable-cold-chain-pod") or -1))
            error("PORTABLE-LOOP POC FAIL: input inserters did not feed the packer")
        end
        return
    end

    if state.phase == "waiting-for-pack" then
        local any_pod = find_pod_for_test(state)
        if event.tick - state.feed_finished_tick < PACK_IDLE_TICKS then
            check(not any_pod, "Packer sealed before the 120-tick input-idle interval")
        elseif event.tick - state.feed_finished_tick >= PACK_IDLE_TICKS + 60 then
            check(not any_pod and state.power_proxy.energy <= 1,
                "Packer dispatched eligible cargo without electricity")
            state.accumulator.energy = 5000000
            state.power_tick = event.tick
            state.phase = "waiting-for-powered-pack"
        end
        return
    end

    if state.phase == "waiting-for-powered-pack" then
        local packed = state.packer_output.get_inventory(defines.inventory.chest)
        if packed[1].valid_for_read then
            local pod = packed[1]
            check(pod.name == "portable-cold-chain-pod" and pod.quality.name == "rare"
                and pod.item.item_number == state.original_number and state.original_pod.valid,
                "Packing or inserter transfer changed the original pod identity or quality")
            local nested = pod.get_inventory(defines.inventory.item_main)
            check(nested, "Loaded pod has no nested inventory")
            check(nested and count_items(nested, "pccl-poc-spoilable") == 3
                and nested.get_item_count("copper-ore") == 4,
                "Packer did not move mixed spoilable and non-spoilable cargo into the pod")
            local normal_found, rare_found, copper_ore_found = false, false, false
            for index = 1, #nested do
                local stack = nested[index]
                if stack.valid_for_read and stack.name == "pccl-poc-spoilable" then
                    if stack.quality.name == "normal" then
                        normal_found = stack.count == 2 and stack.spoil_tick == state.normal_spoil_tick
                    elseif stack.quality.name == "rare" then
                        rare_found = stack.count == 1 and stack.spoil_tick == state.rare_spoil_tick
                    end
                elseif stack.valid_for_read and stack.name == "copper-ore" then
                    copper_ore_found = stack.count == 4
                end
            end
            check(normal_found and rare_found and copper_ore_found,
                "Packer did not preserve mixed cargo, quality/count/spoil deadlines")
            local packer_inventory = state.packer.get_inventory(defines.inventory.chest)
            local excluded = find_item_stack_by_number(packer_inventory,
                "portable-cold-chain-pod", state.excluded_number)
            check(excluded and excluded.get_inventory(defines.inventory.item_main).get_item_count("iron-plate") == 1,
                "Packer incorrectly nested or modified an already loaded pod")
            check(state.accumulator.energy < 5000000
                and state.power_proxy.energy < 900000,
                "Packer did not debit factory electricity for its initial charge")
            state.packed_tick = event.tick
            state.phase = "observe-charge"
        elseif event.tick - state.power_tick > 300 then
            local input = state.packer.get_inventory(defines.inventory.chest)
            local packed = state.packer_output.get_inventory(defines.inventory.chest)
            local original = find_item_stack_by_number(input,
                "portable-cold-chain-pod", state.original_number)
            local held = state.transfer_inserter.held_stack
            local status = state.packer.custom_status
            log("PORTABLE-LOOP POC PACK DIAG: original-in-input=" .. tostring(original ~= nil)
                .. " input-cargo=" .. tostring(count_items(input, "pccl-poc-spoilable") + input.get_item_count("copper-ore"))
                .. " output-pod=" .. tostring(packed[1].valid_for_read and packed[1].quality.name or "empty")
                .. " held-pod=" .. tostring(held.valid_for_read and held.quality.name or "empty")
                .. " packer-status=" .. tostring(status and status.label and status.label[1] or "none"))
            error("PORTABLE-LOOP POC FAIL: packer did not produce and transfer a loaded pod")
        end
        return
    end

    if state.phase == "observe-charge" then
        local packed = state.packer_output.get_inventory(defines.inventory.chest)
        local pod = packed[1]
        check(pod.valid_for_read and pod.item.item_number == state.original_number,
            "Pod left output before charge observation")
        if event.tick - state.packed_tick >= 150 then
            local nested = pod.get_inventory(defines.inventory.item_main)
            for i = 1, #nested do
                local stack = nested[i]
                if stack.valid_for_read and stack.name == "pccl-poc-spoilable" then
                    local initial = stack.quality.name == "rare" and state.rare_spoil_tick
                        or state.normal_spoil_tick
                    check(stack.spoil_tick > initial + 60
                        and stack.spoil_tick <= initial + event.tick - state.packed_tick + 1,
                        "Charged pod did not preserve the post-dispatch interval")
                end
            end
            state.transfer_inserter.set_filter(1, {
                name = "portable-cold-chain-pod", quality = "normal", comparator = ">=",
            })
            state.transfer_tick = event.tick
            state.phase = "waiting-for-delivery"
        end
        return
    end

    if state.phase == "waiting-for-delivery" then
        if unpacker_inventory[1].valid_for_read then
            state.phase = "waiting-for-first-unpack"
        elseif event.tick - state.transfer_tick > 180 then
            error("PORTABLE-LOOP POC FAIL: charged pod did not reach unpacker")
        end
        return
    end

    if state.phase == "waiting-for-first-unpack" then
        local pod = unpacker_inventory[1]
        check(pod.valid_for_read and pod.name == "portable-cold-chain-pod",
            "Unpacker lost the loaded pod while output was blocked")
        local nested = pod.get_inventory(defines.inventory.item_main)
        local cargo_out = count_items(output_inventory, "pccl-poc-spoilable")
            + output_inventory.get_item_count("copper-ore")
        local cargo_left = count_items(nested, "pccl-poc-spoilable")
            + nested.get_item_count("copper-ore")
        if cargo_out > 0 and cargo_left > 0 and count_filled_slots(output_inventory) == 16 then
            check(count_items(output_inventory, "portable-cold-chain-pod") == 0,
                "Unpacker returned the pod before all cargo was transferred")
            check(output_inventory[1].name == "iron-plate" and output_inventory[1].count == 1,
                "Unexpected first filler slot")
            output_inventory[1].clear()
            state.phase = "waiting-for-second-unpack"
            state.first_unpacked_tick = event.tick
        elseif event.tick - state.transfer_tick > 360 then
            error("PORTABLE-LOOP POC FAIL: unpacker did not transfer its first cargo stack")
        end
        return
    end

    if state.phase == "waiting-for-second-unpack" then
        local pod = unpacker_inventory[1]
        check(pod.valid_for_read and pod.name == "portable-cold-chain-pod",
            "Unpacker discarded a partially unloaded pod")
        local nested = pod.get_inventory(defines.inventory.item_main)
        local cargo_out = count_items(output_inventory, "pccl-poc-spoilable")
            + output_inventory.get_item_count("copper-ore")
        local cargo_left = count_items(nested, "pccl-poc-spoilable")
            + nested.get_item_count("copper-ore")
        if cargo_out == 7 and cargo_left == 0 then
            check(count_filled_slots(output_inventory) == 16,
                "Unpacker output should be full before pod return")
            check(count_items(output_inventory, "portable-cold-chain-pod") == 0,
                "Unpacker returned the pod while its output was still full")
            check(output_inventory[2].name == "copper-plate" and output_inventory[2].count == 1,
                "Unexpected second filler slot")
            output_inventory[2].clear()
            state.phase = "waiting-for-return"
            state.second_unpacked_tick = event.tick
        elseif event.tick - state.first_unpacked_tick > 180 then
            error("PORTABLE-LOOP POC FAIL: unpacker did not resume after output space was freed")
        end
        return
    end

    if state.phase == "waiting-for-return" then
        if not unpacker_inventory[1].valid_for_read
            and count_items(output_inventory, "portable-cold-chain-pod") == 1 then
            check(count_items(output_inventory, "pccl-poc-spoilable") == 3
                and output_inventory.get_item_count("copper-ore") == 4,
                "Unpacker lost or duplicated mixed cargo")
            local normal_found, rare_found, copper_ore_found = false, false, false
            for index = 1, #output_inventory do
                local stack = output_inventory[index]
                if stack.valid_for_read and stack.name == "pccl-poc-spoilable" then
                    if stack.quality.name == "normal" then
                        normal_found = stack.count == 2 and stack.spoil_tick > state.normal_spoil_tick
                            and stack.spoil_tick < state.normal_spoil_tick + 900
                    elseif stack.quality.name == "rare" then
                        rare_found = stack.count == 1 and stack.spoil_tick > state.rare_spoil_tick
                            and stack.spoil_tick < state.rare_spoil_tick + 900
                    end
                elseif stack.valid_for_read and stack.name == "copper-ore" then
                    copper_ore_found = stack.count == 4
                end
            end
            check(normal_found and rare_found and copper_ore_found,
                "Unpacker did not preserve mixed cargo, quality or charged spoil deadlines")
            local returned = find_item_stack_by_number(output_inventory,
                "portable-cold-chain-pod", state.original_number)
            check(returned and returned.quality.name == "rare" and state.original_pod.valid
                and returned.get_inventory(defines.inventory.item_main).is_empty(),
                "Unpacker did not return the same empty pod")
            -- Reuse the returned pod for a second journey. Split a heavy
            -- stack at the quality-scaled mass limit without copying it.
            local packer_inventory = state.packer.get_inventory(defines.inventory.chest)
            local empty_slot, mass_slot
            for index = 1, #packer_inventory do
                if not packer_inventory[index].valid_for_read then
                    if not empty_slot then empty_slot = packer_inventory[index]
                    elseif not mass_slot then mass_slot = packer_inventory[index]; break end
                end
            end
            check(empty_slot and mass_slot and empty_slot.swap_stack(returned),
                "Could not return the same pod to the packer")
            check(mass_slot.set_stack {name = "pccl-poc-mass-cargo", count = 50},
                "Could not create the heavy stack for the second journey")
            -- Non-perishable-only reuse must work without factory power.
            state.pole.destroy()
            state.power_proxy.energy = 0
            -- The first automated journey has finished. Remove its transfer
            -- inserter so the second loaded pod remains in the output for
            -- inspection. LuaEntity.active is read-only in Factorio 2.1.
            state.transfer_inserter.destroy()
            state.transfer_inserter = nil
            state.reuse_tick = event.tick
            state.phase = "waiting-for-reuse"
        elseif event.tick - state.second_unpacked_tick > 180 then
            error("PORTABLE-LOOP POC FAIL: unpacker did not return the empty pod after output space was freed")
        end
        return
    end

    if state.phase == "waiting-for-reuse" then
        local packer_output = state.packer_output.get_inventory(defines.inventory.chest)
        if packer_output[1].valid_for_read then
            local pod = packer_output[1]
            local nested = pod.get_inventory(defines.inventory.item_main)
            local max_payload = math.floor(100000 * state.original_slots / 15)
            local expected = math.floor(max_payload / 10000)
            local packer_inventory = state.packer.get_inventory(defines.inventory.chest)
            check(pod.item.item_number == state.original_number and pod.quality.name == "rare"
                and state.original_pod.valid and #nested == state.original_slots,
                "The reused pod lost identity, quality or capacity")
            check(nested.get_item_count("pccl-poc-mass-cargo") == expected
                and nested.weight <= max_payload
                and packer_inventory.get_item_count("pccl-poc-mass-cargo") == 50 - expected,
                "Payload limit failed to retain the excess cargo without loss or duplication")
            check(state.power_proxy.energy <= 1,
                "Non-spoilable cargo should not require electricity")
            -- Return the same pod through the real unpacker for another
            -- journey, then charge it with a known isolated buffer amount.
            check(unpacker_inventory[1].swap_stack(pod), "Could not feed reused pod to unpacker")
            output_inventory.clear()
            state.phase = "waiting-for-recharge-return"
            state.recharge_return_tick = event.tick
        elseif event.tick - state.reuse_tick > 360 then
            error("PORTABLE-LOOP POC FAIL: returned pod was not reusable")
        end
        return
    end

    if state.phase == "waiting-for-recharge-return" then
        local returned = find_item_stack_by_number(output_inventory,
            "portable-cold-chain-pod", state.original_number)
        if returned then
            local input = state.packer.get_inventory(defines.inventory.chest)
            -- Remove only the test's known excess heavy cargo.
            input.remove {name = "pccl-poc-mass-cargo", count = 50}
            local empty, cargo
            for i = 1, #input do
                if not input[i].valid_for_read then
                    if not empty then empty = input[i]
                    elseif not cargo then cargo = input[i]; break end
                end
            end
            check(empty and cargo and empty.swap_stack(returned), "Could not reuse pod for recharge")
            check(cargo.set_stack {name = "pccl-poc-spoilable", count = 1},
                "Could not create recharge cargo")
            state.recharge_spoil_tick = event.tick + 2800
            cargo.spoil_tick = state.recharge_spoil_tick
            state.power_proxy.energy = 900000
            state.recharge_tick = event.tick
            state.phase = "waiting-for-recharged-pack"
        elseif event.tick - state.recharge_return_tick > 180 then
            error("PORTABLE-LOOP POC FAIL: second unpack did not return the same pod")
        end
        return
    end

    if state.phase == "waiting-for-recharged-pack" then
        local packed = state.packer_output.get_inventory(defines.inventory.chest)
        if packed[1].valid_for_read then
            local pod = packed[1]
            check(pod.item.item_number == state.original_number, "Recharge changed pod identity")
            check(state.power_proxy.energy > 1000 and state.power_proxy.energy < 900000 - 1000,
                "Recharge did not debit only the missing charge from the isolated buffer")
            state.recharged_tick = event.tick
            state.phase = "waiting-for-depletion"
        elseif event.tick - state.recharge_tick > 360 then
            error("PORTABLE-LOOP POC FAIL: retained pod could not recharge")
        end
        return
    end

    if state.phase == "waiting-for-depletion" then
        local pod = state.packer_output.get_inventory(defines.inventory.chest)[1]
        check(pod.valid_for_read and pod.item.item_number == state.original_number,
            "Recharged pod disappeared")
        local nested = pod.get_inventory(defines.inventory.item_main)
        local cargo = nested[1]
        check(cargo.valid_for_read and cargo.name == "pccl-poc-spoilable", "Recharge cargo lost")
        local elapsed = event.tick - state.recharged_tick
        if elapsed >= 1000 and not state.depleted_deadline then
            check(cargo.spoil_tick > state.recharge_spoil_tick + 800
                and cargo.spoil_tick <= state.recharge_spoil_tick + 900,
                "Recharged pod did not preserve exactly its finite charged interval")
            state.depleted_deadline = cargo.spoil_tick
            state.depleted_percent = cargo.spoil_percent
            state.depleted_tick = event.tick
        elseif state.depleted_deadline and event.tick - state.depleted_tick >= 60 then
            check(cargo.spoil_tick == state.depleted_deadline
                and cargo.spoil_percent > state.depleted_percent,
                "Native spoilage did not resume after depletion")
            state.done = true
            log("PORTABLE-LOOP POC CHARGE PASS: power gating, retained reserve, top-up, charged preservation and depletion")
            log("PORTABLE-LOOP POC PASS: inserter-fed mixed cargo, same-item blocked/partial unpack, reuse and quality-scaled payload mass")
        end
    end
end

local function find_pod_stack(inventory)
    for index = 1, #inventory do
        local stack = inventory[index]
        if stack.valid_for_read and stack.name == POD then
            return stack
        end
    end
end

script.on_init(function()
    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({0, 0}, 3)
    surface.request_to_generate_chunks({1001, 81}, 2)
    surface.force_generate_chunk_requests()

    -- Give the deterministic test area clear ground.
    local tiles = {}
    for x = -4, 24 do
        for y = -4, 24 do
            tiles[#tiles + 1] = {name = "landfill", position = {x = x, y = y}}
        end
    end
    for x = 970, 1032 do
        for y = 76, 86 do
            tiles[#tiles + 1] = {name = "landfill", position = {x = x, y = y}}
        end
    end
    surface.set_tiles(tiles, false, true, true, false)

    local source = create_chest(surface, {x = 0.5, y = 0.5})
    local transfer = create_chest(surface, {x = 8.5, y = 0.5})
    local cargo_source = create_chest(surface, {x = 16.5, y = 0.5})

    local source_inventory = source.get_inventory(defines.inventory.chest)
    local transfer_inventory = transfer.get_inventory(defines.inventory.chest)
    local cargo_inventory = cargo_source.get_inventory(defines.inventory.chest)

    -- Create an inventory-bearing item and access its real nested inventory.
    check(prototypes.item[POD].stack_size == 1, "The inventory-bearing pod is not unstackable")
    local pod_stack = source_inventory[1]
    check(pod_stack.set_stack {name = POD, count = 1}, "Could not create loaded pod")
    check(pod_stack.is_item_with_inventory,
        "The item stack does not report an inventory-bearing item")
    local pod_inventory = pod_stack.get_inventory(defines.inventory.item_main)
    check(pod_inventory and #pod_inventory == 4, "Could not access the pod's four-slot inner inventory")
    local outer_weight_before = source_inventory.weight

    -- Move real stacks into the pod, including quality and an exact spoil deadline.
    local perishable = cargo_inventory[1]
    check(perishable.set_stack {name = SPOILABLE, count = 1}, "Could not create the spoilable fixture")
    perishable.spoil_tick = game.tick + 120
    local original_spoil_tick = perishable.spoil_tick
    check(pod_inventory[1].transfer_stack(perishable), "Could not transfer the spoilable stack into the pod")
    check(not perishable.valid_for_read, "The source spoilable stack was not consumed by transfer")

    local quality_stack = cargo_inventory[2]
    check(quality_stack.set_stack {name = SPOILABLE, count = 2, quality = "rare"},
        "Could not create the rare-quality spoilable stack")
    quality_stack.spoil_tick = game.tick + 3600
    local quality_spoil_tick = quality_stack.spoil_tick
    local quality_spoil_percent = quality_stack.spoil_percent
    check(pod_inventory[2].transfer_stack(quality_stack), "Could not transfer rare yumako into the pod")
    check(not quality_stack.valid_for_read, "The source quality stack was not consumed by transfer")

    check(pod_inventory[1].name == SPOILABLE
        and pod_inventory[1].spoil_tick == original_spoil_tick,
        "Spoilable stack metadata changed during nested-inventory transfer")
    check(pod_inventory[2].name == SPOILABLE
        and pod_inventory[2].quality.name == "rare"
        and pod_inventory[2].spoil_tick == quality_spoil_tick,
        "Quality or spoil metadata changed during nested-inventory transfer")

    local outer_weight_after = source_inventory.weight
    local nested_cargo_weight = pod_inventory.weight

    local pod = pod_stack.item
    check(pod and pod.valid and pod.is_item_with_inventory,
        "The loaded pod did not expose a stable LuaItem after receiving cargo")
    local pod_number = pod.item_number
    check(pod_number ~= nil, "Loaded pod has no item_number after receiving cargo")

    -- Move the same loaded item between ordinary inventories and a cargo wagon.
    check(transfer_inventory[1].transfer_stack(pod_stack),
        "Could not transfer the loaded pod between chest inventories")
    check(not pod_stack.valid_for_read, "The first chest retained the transferred pod")
    check(pod.valid and pod.item_number == pod_number,
        "LuaItem identity changed during chest-to-chest transfer")

    for rail_x = 981, 1021, 2 do
        create_entity(surface, "straight-rail", {x = rail_x, y = 81}, defines.direction.east)
    end
    local wagon = create_entity(surface, "cargo-wagon", {x = 1001, y = 81}, defines.direction.east)
    create_entity(surface, "locomotive", {x = 1007, y = 81}, defines.direction.east)
    local wagon_inventory = wagon.get_inventory(defines.inventory.cargo_wagon)
    check(wagon_inventory and #wagon_inventory > 0, "Cargo wagon has no cargo inventory")
    check(wagon_inventory[1].transfer_stack(transfer_inventory[1]),
        "Could not transfer the loaded pod into a cargo wagon")
    check(not transfer_inventory[1].valid_for_read, "The transfer chest retained the pod")
    check(pod.valid and pod.item_number == pod_number,
        "LuaItem identity changed during cargo-wagon transfer")
    local wagon_stack = pod.item_stack
    check(wagon_stack and wagon_stack.valid_for_read and wagon_stack.name == POD,
        "LuaItem.item_stack did not resolve the pod in the cargo wagon")

    -- Use a real burner inserter to move an already-loaded pod onto a native belt.
    -- Derive the chest and belt positions from the engine's actual inserter vectors,
    -- rather than assuming which side a given direction picks up from.
    local belt_inserter = create_entity(surface, "burner-inserter",
        {x = 0.5, y = 21.5}, defines.direction.north)
    local pickup_position = belt_inserter.pickup_position
    local drop_position = belt_inserter.drop_position

    local belts = {}
    for x = 0, 11 do
        local belt = create_entity(surface, "transport-belt",
            {x = x + 0.5, y = drop_position.y}, defines.direction.east)
        belts[#belts + 1] = belt
    end
    local belt_source = create_chest(surface, {
        x = pickup_position.x,
        y = pickup_position.y,
    })
    local belt_source_inventory = belt_source.get_inventory(defines.inventory.chest)
    local belt_pod_stack = belt_source_inventory[1]
    check(belt_pod_stack.set_stack {name = POD, count = 1},
        "Could not create the belt-transport pod")
    check(belt_pod_stack.is_item_with_inventory,
        "The belt source stack does not report an inventory-bearing item")
    local belt_pod_inventory = belt_pod_stack.get_inventory(defines.inventory.item_main)
    check(belt_pod_inventory and #belt_pod_inventory == 4,
        "Could not access the belt pod's nested inventory")
    check(belt_pod_inventory[1].set_stack {name = "iron-plate", count = 1},
        "Could not insert cargo into the belt pod")
    local belt_pod = belt_pod_stack.item
    check(belt_pod and belt_pod.valid and belt_pod.is_item_with_inventory,
        "A loaded belt pod did not expose its LuaItem data")
    local belt_pod_number = belt_pod.item_number
    check(belt_pod_number ~= nil, "Belt pod has no item_number after receiving cargo")

    local fuel_inventory = belt_inserter.get_fuel_inventory()
    check(fuel_inventory and fuel_inventory.insert {name = "coal", count = 5} == 5,
        "Could not fuel the belt-transfer inserter")
    log("PORTABLE-POD POC INSERTER: pickup=(" .. pickup_position.x .. ","
        .. pickup_position.y .. ") drop=(" .. drop_position.x .. ","
        .. drop_position.y .. ") fuel=" .. fuel_inventory.get_item_count("coal"))

    local belt_positions = {}
    for _, belt in ipairs(belts) do
        belt_positions[#belt_positions + 1] = {
            x = belt.position.x,
            y = belt.position.y,
        }
    end

    -- Persist LuaItem references, not slot-bound LuaItemStack or inventory handles.
    create_portable_loop_test(surface)
    create_rocket_feasibility_test(surface)

    storage.portable_pod_poc = {
        wagon_item = pod,
        wagon_item_number = pod_number,
        wagon_unit_number = wagon.unit_number,
        expected_quality_spoil_tick = quality_spoil_tick,
        expected_quality_spoil_percent = quality_spoil_percent,
        outer_weight_before = outer_weight_before,
        outer_weight_after = outer_weight_after,
        nested_cargo_weight = nested_cargo_weight,
        belt_item = belt_pod,
        belt_item_number = belt_pod_number,
        belt_source_position = {x = belt_source.position.x, y = belt_source.position.y},
        belt_inserter_position = {x = belt_inserter.position.x, y = belt_inserter.position.y},
        belt_positions = belt_positions,
    }

    log("PORTABLE-POD POC WEIGHT: outer-before=" .. tostring(outer_weight_before)
        .. " outer-after=" .. tostring(outer_weight_after)
        .. " nested-cargo=" .. tostring(nested_cargo_weight)
        .. " prototype=" .. tostring(prototypes.item[POD].weight))
    log("PORTABLE-POD POC INIT PASS: nested inventory, stack metadata transfer, chest movement, cargo wagon, loaded belt transfer")
end)

script.on_load(function()
    loaded_from_save = true
    local test = storage.rocket_test
    loaded_rocket_transit_save = test and test.stage == "transit-saved" or false
end)

script.on_event(defines.events.on_cargo_pod_finished_ascending, function(event)
    local test = storage.rocket_test
    if not test or test.stage ~= "launching" then return end
    check(event.launched_by_rocket,
        "Rocket cargo pod ascent was not attributed to a rocket launch")
    local cargo_pod = event.cargo_pod
    check(cargo_pod and cargo_pod.valid,
        "Rocket ascent event did not provide a valid cargo pod")
    local cargo_inventory = cargo_pod.get_inventory(defines.inventory.cargo_unit)
    check(cargo_inventory and count_items(cargo_inventory, POD) == 3,
        "Rocket cargo pod did not contain all three loaded pods at ascent")
    for index = 1, 3 do
        local stack = find_item_stack_by_number(
            cargo_inventory, POD, test.pod_numbers[index])
        check(stack, "Rocket cargo pod lost item_number " .. test.pod_numbers[index] .. " at ascent")
        verify_rocket_pod(test, index, stack.item, "rocket ascent")
    end

    test.cargo_pod = cargo_pod
    test.stage = "transit-saved"
    test.transit_tick = event.tick
    log("PORTABLE-POD ROCKET ASCENDING PASS: loaded pods entered the native rocket cargo pod")
    -- The initial probe runs on a headless server, which can write a real
    -- save. On reload the persisted stage prevents a second save request.
    game.server_save("pccl-rocket-transit")
    log("PORTABLE-POD ROCKET TRANSIT SAVE REQUESTED: server save queued during cargo-pod transit")
end)

script.on_event(defines.events.on_cargo_pod_delivered_cargo, function(event)
    local test = storage.rocket_test
    if not test or test.stage ~= "resuming" then return end
    local platform = game.forces.player.platforms[test.platform_index]
    check(platform and platform.valid, "Destination platform disappeared")
    local hub = platform.hub
    check(hub and hub.valid and hub.unit_number == test.hub_unit_number,
        "Destination platform hub disappeared or changed")
    local hub_inventory = hub.get_inventory(defines.inventory.hub_main)
    check(hub_inventory and count_items(hub_inventory, POD) == 3,
        "Platform hub did not receive all three portable pods")

    for index = 1, 3 do
        local stack = find_item_stack_by_number(
            hub_inventory, POD, test.pod_numbers[index])
        check(stack, "Platform hub lost item_number " .. test.pod_numbers[index])
        verify_rocket_pod(test, index, stack.item, "platform hub")
    end

    local platform_surface = platform.surface
    check(platform_surface and platform_surface.valid,
        "Destination platform surface is unavailable")
    platform_surface.request_to_generate_chunks({10, 10}, 1)
    platform_surface.force_generate_chunk_requests()
    platform_surface.set_tiles({
        {name = "space-platform-foundation", position = {x = 10, y = 10}},
    }, false, true, true, false)
    local output = create_chest(platform_surface, {x = 10.5, y = 10.5})
    check(output and output.valid, "Could not create ordinary storage on the platform surface")
    local output_inventory = output.get_inventory(defines.inventory.chest)
    local hub_stack = find_item_stack_by_number(
        hub_inventory, POD, test.pod_numbers[1])
    check(output_inventory and hub_stack and output_inventory[1].transfer_stack(hub_stack),
        "Could not transfer a delivered pod from the platform hub into ordinary platform storage")
    verify_rocket_pod(test, 1, test.pod_items[1], "offloaded platform pod")
    check(count_items(hub_inventory, POD) == 2
        and count_items(output_inventory, POD) == 1,
        "Platform offload duplicated or lost a pod")

    test.stage = "complete"
    log("PORTABLE-POD ROCKET ARRIVAL PASS: all three pods reached the platform hub with nested cargo intact")
    log("PORTABLE-POD ROCKET PLATFORM UNLOAD PASS: a pod moved from hub cargo into ordinary platform storage")
    log("PORTABLE-POD ROCKET POC PASS: weight-limited rocket transport, transit save/load and platform offload")
end)

script.on_event(defines.events.on_tick, function(event)
    if not loaded_from_save then return end
    run_portable_loop_test(event)
    run_rocket_feasibility_test(event)

    if completed then return end
    local saved = storage.portable_pod_poc
    check(saved, "The persisted POC record is missing")
    if saved.reload_verified then
        completed = true
        return
    end
    if not reload_start_tick then reload_start_tick = event.tick end
    if event.tick - reload_start_tick < 300 then return end

    -- The LuaItem reference itself must survive saving and loading.
    local pod = saved.wagon_item
    check(pod and pod.valid, "Stored wagon LuaItem reference did not survive save/load")
    check(pod.item_number == saved.wagon_item_number,
        "Wagon pod item_number changed across save/load")
    local pod_inventory = pod.get_inventory(defines.inventory.item_main)
    check(pod_inventory and #pod_inventory == 4,
        "Stored wagon LuaItem no longer exposes its nested inventory")

    -- Native spoilage must continue inside the packed item.
    check(pod_inventory[1].valid_for_read and pod_inventory[1].name == "iron-plate",
        "The spoilable item did not spoil inside the packed pod")

    -- Quality and freshness metadata must remain native and continue advancing.
    local rare = pod_inventory[2]
    check(rare.valid_for_read and rare.name == SPOILABLE and rare.quality.name == "rare",
        "Rare-quality spoilable cargo or its quality was lost inside the pod")
    check(rare.spoil_tick == saved.expected_quality_spoil_tick,
        "Rare yumako spoil_tick changed across save/load")
    check(rare.spoil_percent > saved.expected_quality_spoil_percent + 0.01,
        "Rare yumako did not continue spoiling while packed")

    -- Unpacking can transfer the actual stacks back out without rebuilding metadata.
    local output_inventory = game.create_inventory(4)
    check(output_inventory[1].transfer_stack(pod_inventory[1]),
        "Could not transfer the spoiled result out of the pod")
    check(output_inventory[2].transfer_stack(pod_inventory[2]),
        "Could not transfer the quality stack out of the pod")
    check(not pod_inventory[1].valid_for_read and not pod_inventory[2].valid_for_read,
        "Unpacking left duplicate cargo in the pod")
    check(output_inventory[1].name == "iron-plate"
        and output_inventory[2].name == SPOILABLE
        and output_inventory[2].quality.name == "rare"
        and output_inventory[2].spoil_tick == saved.expected_quality_spoil_tick,
        "Unpacking did not preserve the original cargo metadata")
    output_inventory.destroy()

    local wagon = game.get_entity_by_unit_number(saved.wagon_unit_number)
    check(wagon and wagon.valid, "The cargo wagon disappeared across save/load")
    local wagon_inventory = wagon.get_inventory(defines.inventory.cargo_wagon)
    local wagon_stack = find_pod_stack(wagon_inventory)
    check(wagon_stack and wagon_stack.item
        and wagon_stack.item.item_number == saved.wagon_item_number,
        "The cargo wagon no longer contains the same loaded pod")
    log("PORTABLE-POD POC RELOAD PASS: stored LuaItem reference, item identity, nested cargo, spoilage and quality")

    -- A second stored LuaItem must remain identifiable while its item moves on belts.
    local belt_item = saved.belt_item
    check(belt_item and belt_item.valid, "Stored belt LuaItem reference did not survive save/load")
    check(belt_item.item_number == saved.belt_item_number,
        "Belt pod item_number changed across save/load")
    local belt_inventory = belt_item.get_inventory(defines.inventory.item_main)
    check(belt_inventory and belt_inventory[1].valid_for_read
        and belt_inventory[1].name == "iron-plate",
        "Belt pod lost its nested cargo across save/load")

    local belt_source = game.surfaces.nauvis.find_entity("steel-chest", saved.belt_source_position)
    local source_count = belt_source and belt_source.valid
        and belt_source.get_inventory(defines.inventory.chest).get_item_count(POD) or -1
    if source_count ~= 0 then
        local inserter = game.surfaces.nauvis.find_entity("burner-inserter",
            saved.belt_inserter_position)
        local fuel_count = inserter and inserter.valid
            and inserter.get_fuel_inventory().get_item_count("coal") or -1
        local held = inserter and inserter.valid and inserter.held_stack
        log("PORTABLE-POD POC INSERTER FAILURE: source_count=" .. source_count
            .. " fuel=" .. fuel_count
            .. " active=" .. tostring(inserter and inserter.active)
            .. " held=" .. tostring(held and held.valid_for_read and held.name or "empty"))
    end
    check(source_count == 0,
        "The burner inserter did not remove the loaded pod from its source chest")

    local found_on_belt = false
    for _, position in ipairs(saved.belt_positions) do
        local belt = game.surfaces.nauvis.find_entity("transport-belt", position)
        if belt and belt.valid then
            for line_index = 1, 2 do
                local line = belt.get_transport_line(line_index)
                for index = 1, #line do
                    local stack = line[index]
                    if stack.valid_for_read and stack.name == POD then
                        local item = stack.item
                        if item and item.item_number == saved.belt_item_number then
                            found_on_belt = true
                        end
                    end
                end
            end
        end
    end
    check(found_on_belt, "The same loaded pod could not be found on the belt after save/load")
    log("PORTABLE-POD POC BELT PASS: LuaItem identity and nested cargo survived belt movement and save/load")

    saved.reload_verified = true
    completed = true
    log("PORTABLE-POD POC PASS: Factorio native item model is viable for the tested paths")
end)
