local POD = "pccl-poc-loaded-pod"
local SPOILABLE = "pccl-poc-spoilable"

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
    if not loaded_from_save or completed then return end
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
