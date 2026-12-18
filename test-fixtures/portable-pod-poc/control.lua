local POD = "pccl-poc-loaded-pod"
local SPOILABLE = "pccl-poc-spoilable"
local PACK_IDLE_TICKS = 120
local TEST_CHARGE_TICKS = 300
local TEST_CHARGE_ENERGY = TEST_CHARGE_TICKS * 1000

local loaded_from_save = false
local reload_start_tick
local completed = false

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
local function count_items(inventory, name)
    local count = 0
    for index = 1, #inventory do
        local stack = inventory[index]
        if stack.valid_for_read and stack.name == name then count = count + stack.count end
    end
    return count
end
local function find_spoil_stack(inventory, quality)
    for index = 1, #inventory do
        local stack = inventory[index]
        if stack.valid_for_read and stack.name == SPOILABLE
            and stack.quality.name == quality then return stack end
    end
end
local function create_portable_loop_test(surface)
    surface.request_to_generate_chunks({60, 60}, 2)
    surface.force_generate_chunk_requests()
    local tiles = {}
    for x = 40, 80 do
        for y = 40, 80 do tiles[#tiles + 1] = {name = "landfill", position = {x = x, y = y}} end
    end
    surface.set_tiles(tiles, false, false, false, false)

    -- First input inserter feeds the shell and quality-bearing spoilable stacks.
    local feed_inserter = create_entity(surface, "burner-inserter",
        {x = 60.5, y = 60.5}, defines.direction.north)
    local source = create_chest(surface, feed_inserter.pickup_position)
    local packer = create_entity(surface, "portable-pod-packer", feed_inserter.drop_position)
    script.raise_script_built {entity = packer}
    local packer_inventory = packer.get_inventory(defines.inventory.chest)
    check(packer_inventory, "Packer has no input inventory")

    local power_proxy = surface.find_entity("portable-pod-power-proxy", {
        x = packer.position.x, y = packer.position.y + 1,
    })
    check(power_proxy and power_proxy.valid, "Packer power proxy was not created")
    local charger_pole = create_entity(surface, "medium-electric-pole",
        {x = packer.position.x, y = packer.position.y + 2})
    local accumulator = create_entity(surface, "accumulator",
        {x = packer.position.x + 2, y = packer.position.y + 2})
    accumulator.energy = 0

    local source_inventory = source.get_inventory(defines.inventory.chest)
    check(source_inventory[4].set_stack {name = "portable-cold-chain-shell", count = 1},
        "Could not create the portable pod shell")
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
    check(packer_inventory.insert {name = "portable-cold-chain-pod", count = 1} == 1,
        "Could not create the nested-pod exclusion fixture")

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
    -- Factorio 2.1 allows filters on every inserter. Hold the pod with a
    -- non-matching filter until the charge/depletion observation finishes.
    transfer_inserter.set_filter(1, "copper-ore")
    transfer_inserter.inserter_filter_mode = "whitelist"
    transfer_inserter.use_filters = true

    local unpacker = create_entity(surface, "portable-pod-unpacker", transfer_inserter.drop_position)
    script.raise_script_built {entity = unpacker}
    local transfer_fuel = transfer_inserter.get_fuel_inventory()
    check(transfer_fuel, "Could not access the pod transfer inserter fuel inventory")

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
        power_proxy = power_proxy, charger_pole = charger_pole, accumulator = accumulator,
        transfer_inserter = transfer_inserter, transfer_fuel = transfer_fuel, unpacker = unpacker,
        unpacker_output = unpacker_output,
        normal_spoil_tick = normal_spoil_tick, rare_spoil_tick = rare_spoil_tick,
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
    local packer_output_inventory = state.packer_output.get_inventory(defines.inventory.chest)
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
                .. " shell=" .. tostring(packer_inventory and packer_inventory.get_item_count("portable-cold-chain-shell") or -1)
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
        else
            check(not any_pod, "Packer charged spoilable cargo without factory electricity")
            check(state.power_proxy.energy <= 1,
                "New pod charger started with a free initial buffer charge")
            state.accumulator.energy = 5000000
            state.power_enabled_tick = event.tick
            state.phase = "waiting-for-powered-pack"
        end
        return
    end

    if state.phase == "waiting-for-powered-pack" then
        if packer_output_inventory[1].valid_for_read then
            local pod = packer_output_inventory[1]
            check(pod.name == "portable-cold-chain-pod", "Packer output contained the wrong item")
            local nested = pod.get_inventory(defines.inventory.item_main)
            check(nested, "Loaded pod has no nested inventory")
            check(count_items(nested, "pccl-poc-spoilable") == 3
                and nested.get_item_count("copper-ore") == 4,
                "Packer did not move mixed spoilable and non-spoilable cargo into the pod")
            local normal = find_spoil_stack(nested, "normal")
            local rare = find_spoil_stack(nested, "rare")
            check(normal and normal.count == 2 and normal.spoil_tick == state.normal_spoil_tick
                and rare and rare.count == 1 and rare.spoil_tick == state.rare_spoil_tick,
                "Packer changed cargo quality, count or spoil deadlines before the first pod visit")
            check(state.accumulator.energy < 5000000,
                "Factory accumulator did not supply the packer charger")
            check(state.power_proxy.energy < TEST_CHARGE_ENERGY,
                "Packer did not debit its electric buffer when charging the pod")
            local packer_inventory = state.packer.get_inventory(defines.inventory.chest)
            check(packer_inventory.get_item_count("portable-cold-chain-pod") == 1,
                "Packer incorrectly nested a loaded pod inside another pod")
            state.packed_tick = event.tick
            state.pod_item_number = pod.item.item_number
            state.phase = "charging-in-transit"
        elseif event.tick - state.power_enabled_tick > 240 then
            error("PORTABLE-LOOP POC FAIL: powered packer did not charge and output a loaded pod; buffer="
                .. tostring(state.power_proxy.energy))
        end
        return
    end

    if state.phase == "charging-in-transit" then
        local pod = packer_output_inventory[1]
        if not pod.valid_for_read or pod.name ~= "portable-cold-chain-pod" then
            local held = state.transfer_inserter.held_stack
            local filter = state.transfer_inserter.get_filter(1)
            log("PORTABLE-LOOP POC CHARGE DIAG: packer-output="
                .. tostring(packer_output_inventory.get_item_count("portable-cold-chain-pod"))
                .. " unpacker-input="
                .. tostring(unpacker_inventory.get_item_count("portable-cold-chain-pod"))
                .. " inserter-held="
                .. tostring(held and held.valid_for_read and held.name or "empty")
                .. " inserter-filter=" .. tostring(filter and filter.name or "nil")
                .. " filter-mode=" .. tostring(state.transfer_inserter.inserter_filter_mode)
                .. " use-filters=" .. tostring(state.transfer_inserter.use_filters))
            error("PORTABLE-LOOP POC FAIL: loaded pod left the packer before the charge test completed")
        end
        check(pod.item and pod.item.item_number == state.pod_item_number,
            "Loaded pod identity changed while waiting in the output chest")
        local nested = pod.get_inventory(defines.inventory.item_main)
        local normal = find_spoil_stack(nested, "normal")
        local rare = find_spoil_stack(nested, "rare")
        check(normal and rare, "Charged pod lost a spoilable stack")
        local elapsed = event.tick - state.packed_tick
        if elapsed >= TEST_CHARGE_TICKS + 150 then
            check(normal.spoil_tick > state.normal_spoil_tick + 200
                and normal.spoil_tick <= state.normal_spoil_tick + TEST_CHARGE_TICKS,
                "Pod did not preserve only the charged interval, or credited time from before packing")
            check(rare.spoil_tick > state.rare_spoil_tick + 200
                and rare.spoil_tick <= state.rare_spoil_tick + TEST_CHARGE_TICKS,
                "Quality-bearing cargo did not receive only the charged post-pack interval")
            state.depleted_normal_spoil_tick = normal.spoil_tick
            state.depleted_rare_spoil_tick = rare.spoil_tick
            state.depleted_normal_spoil_percent = normal.spoil_percent
            state.depleted_rare_spoil_percent = rare.spoil_percent
            state.depleted_tick = event.tick
            state.phase = "waiting-for-depleted-spoil"
        end
        return
    end

    if state.phase == "waiting-for-depleted-spoil" then
        local pod = packer_output_inventory[1]
        check(pod.valid_for_read and pod.name == "portable-cold-chain-pod",
            "Loaded pod disappeared after its charge was depleted")
        local nested = pod.get_inventory(defines.inventory.item_main)
        local normal = find_spoil_stack(nested, "normal")
        local rare = find_spoil_stack(nested, "rare")
        check(normal and rare, "Pod lost spoilable cargo after charge depletion")
        if event.tick - state.depleted_tick >= 120 then
            check(normal.spoil_tick == state.depleted_normal_spoil_tick
                and rare.spoil_tick == state.depleted_rare_spoil_tick,
                "Pod continued extending spoil deadlines after its reserve was exhausted")
            check(normal.spoil_percent > state.depleted_normal_spoil_percent + 0.01
                and rare.spoil_percent > state.depleted_rare_spoil_percent + 0.01,
                "Native spoilage did not resume after charge depletion")
            check(state.transfer_fuel.insert {name = "coal", count = 5} == 5,
                "Could not fuel the pod transfer inserter after the charge test")
            state.transfer_inserter.set_filter(1, "portable-cold-chain-pod")
            state.transfer_started_tick = event.tick
            state.phase = "waiting-for-first-unpack"
            log("PORTABLE-LOOP POC CHARGE PASS: factory-powered charging, charged preservation, depletion and native spoilage")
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
            check(output_inventory.get_item_count("portable-cold-chain-shell") == 0,
                "Unpacker returned the shell before all cargo was transferred")
            check(output_inventory[1].name == "iron-plate" and output_inventory[1].count == 1,
                "Unexpected first filler slot")
            output_inventory[1].clear()
            state.phase = "waiting-for-second-unpack"
            state.first_unpacked_tick = event.tick
        elseif event.tick - state.transfer_started_tick > 180 then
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
                "Unpacker output should be full before shell return")
            check(output_inventory.get_item_count("portable-cold-chain-shell") == 0,
                "Unpacker returned the shell while its output was still full")
            check(output_inventory[2].name == "copper-plate" and output_inventory[2].count == 1,
                "Unexpected second filler slot")
            output_inventory[2].clear()
            state.phase = "waiting-for-shell"
            state.second_unpacked_tick = event.tick
        elseif event.tick - state.first_unpacked_tick > 180 then
            error("PORTABLE-LOOP POC FAIL: unpacker did not resume after output space was freed")
        end
        return
    end

    if state.phase == "waiting-for-shell" then
        if not unpacker_inventory[1].valid_for_read
            and output_inventory.get_item_count("portable-cold-chain-shell") == 1 then
            check(count_items(output_inventory, "pccl-poc-spoilable") == 3
                and output_inventory.get_item_count("copper-ore") == 4,
                "Unpacker lost or duplicated mixed cargo")
            local normal_found, rare_found, copper_ore_found = false, false, false
            for index = 1, #output_inventory do
                local stack = output_inventory[index]
                if stack.valid_for_read and stack.name == "pccl-poc-spoilable" then
                    if stack.quality.name == "normal" then
                        normal_found = stack.count == 2
                            and stack.spoil_tick == state.depleted_normal_spoil_tick
                    elseif stack.quality.name == "rare" then
                        rare_found = stack.count == 1
                            and stack.spoil_tick == state.depleted_rare_spoil_tick
                    end
                elseif stack.valid_for_read and stack.name == "copper-ore" then
                    copper_ore_found = stack.count == 4
                end
            end
            check(normal_found and rare_found and copper_ore_found,
                "Unpacker did not preserve mixed cargo, quality or spoil deadlines")
            state.done = true
            log("PORTABLE-LOOP POC PASS: inserter-fed packer, metadata-preserving pod, blocked/partial unpack and empty-shell return")
        elseif event.tick - state.second_unpacked_tick > 180 then
            error("PORTABLE-LOOP POC FAIL: unpacker did not return the empty shell after output space was freed")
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
end)

script.on_event(defines.events.on_tick, function(event)
    if not loaded_from_save then return end
    run_portable_loop_test(event)
    if completed then return end
    if not reload_start_tick then reload_start_tick = event.tick end
    if event.tick - reload_start_tick < 300 then return end

    local saved = storage.portable_pod_poc
    check(saved, "The persisted POC record is missing")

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

    completed = true
    log("PORTABLE-POD POC PASS: Factorio native item model is viable for the tested paths")
end)
