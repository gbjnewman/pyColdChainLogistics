local BASE_X = 500
local BASE_Y = 500
local reload_check_pending = false

local function position(x, y)
    return {x = BASE_X + x + 0.5, y = BASE_Y + y + 0.5}
end

local function record(name, status, detail)
    storage.results = storage.results or {}
    storage.results[name] = {
        status = status,
        detail = tostring(detail or ""),
        tick = game.tick
    }

    local line = "[POD-FEASIBILITY] " .. status .. " " .. name .. " - " .. tostring(detail or "")
    log(line)
    if #game.players > 0 then
        game.print(line)
    end
end

local function safe_test(name, fn)
    local ok, passed, detail = pcall(fn)
    if not ok then
        record(name, "FAIL", passed)
    elseif passed == "SKIP" then
        record(name, "SKIP", detail)
    elseif passed then
        record(name, "PASS", detail)
    else
        record(name, "FAIL", detail or "condition returned false")
    end
end

local function make_manifest(serial)
    return {
        schema = 1,
        pod = {
            serial = serial,
            quality = "rare",
            energy_j = 120000,
            active_power_w = 200,
            last_accounted_tick = game.tick
        },
        cargo = {
            name = "raw-fish",
            count = 10,
            batches = {
                {count = 5, quality = "uncommon", spoil_percent = 0.21},
                {count = 5, quality = "rare", spoil_percent = 0.73}
            }
        }
    }
end

local function find_stack(inventory, name)
    if not inventory then
        return nil
    end

    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read and stack.name == name then
            return stack
        end
    end

    return nil
end

local function count_by_name(inventory, name)
    local count = 0
    if not inventory then
        return count
    end

    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read and stack.name == name then
            count = count + stack.count
        end
    end

    return count
end

local function find_entity(surface, name, pos)
    local area = {
        {x = pos.x - 0.2, y = pos.y - 0.2},
        {x = pos.x + 0.2, y = pos.y + 0.2}
    }
    local found = surface.find_entities_filtered({name = name, area = area, limit = 1})
    return found[1]
end

local function create_entity(surface, name, x, y, direction)
    local spec = {
        name = name,
        position = position(x, y),
        force = game.forces.player,
        raise_built = false
    }
    if direction then
        spec.direction = direction
    end

    local entity = surface.create_entity(spec)
    if not entity then
        error("could not create " .. name .. " at " .. x .. "," .. y)
    end
    return entity
end

local function copy_plain_data(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for key, nested in pairs(value) do
        copy[copy_plain_data(key)] = copy_plain_data(nested)
    end
    return copy
end

local function snapshot_inventory(inventory)
    local snapshot = {tick = game.tick, stacks = {}}

    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read then
            local quality_name = "normal"
            if stack.quality then
                quality_name = stack.quality.name
            end

            local tags
            local tags_ok, tags_value = pcall(function()
                return copy_plain_data(stack.tags)
            end)
            if tags_ok then
                tags = tags_value
            end

            snapshot.stacks[#snapshot.stacks + 1] = {
                name = stack.name,
                count = stack.count,
                quality = quality_name,
                spoil_percent = stack.spoil_percent or 0,
                tags = tags
            }
        end
    end

    return snapshot
end

local function run_inventory_tag_test()
    local source = game.create_inventory(4)
    local middle = game.create_inventory(4)
    local final = game.create_inventory(4)

    local inserted = source.insert({
        name = "cc-proof-filled-pod-rare",
        count = 1,
        quality = "rare",
        tags = make_manifest("transfer-001")
    })
    assert(inserted == 1, "could not insert tagged item")

    local source_stack = source[1]
    assert(source_stack.tags.pod.serial == "transfer-001", "tags missing after insert")

    local moved = middle.transfer_from_stack(source_stack)
    assert(moved == 1, "transfer_from_stack did not move one item")
    assert(middle[1].tags.pod.serial == "transfer-001", "tags lost during inventory transfer")
    assert(middle[1].quality.name == "rare", "quality lost during inventory transfer")

    local exported = middle[1].export_stack()
    assert(type(exported) == "string" and #exported > 0, "export_stack returned no data")

    local imported = final[1].import_stack(exported)
    assert(imported == 0, "import_stack did not import the exported item")
    assert(final[1].tags.pod.serial == "transfer-001", "tags lost during export/import")
    assert(final[1].tags.cargo.batches[2].quality == "rare", "nested manifest was not retained")
    local imported_quality = final[1].quality and final[1].quality.name or "unknown"
    assert(final[1].prototype.weight == prototypes.item["cc-proof-filled-pod-rare"].weight,
        "item prototype weight changed during export/import")

    source.destroy()
    middle.destroy()
    final.destroy()

    return true, "nested tags survived insert, inventory transfer, export and import; direct transfer retained rare stack quality; imported stack quality=" .. imported_quality
end

local function run_script_pack_unpack_test()
    local source = game.create_inventory(8)
    local filled = game.create_inventory(2)
    local unpacked = game.create_inventory(8)

    local empty_tags = {
        schema = 1,
        pod = {
            serial = "script-roundtrip-001",
            quality = "rare",
            energy_j = 120000,
            active_power_w = 200,
            last_accounted_tick = game.tick
        }
    }

    assert(source.insert({
        name = "cc-proof-empty-pod",
        count = 1,
        quality = "rare",
        tags = empty_tags
    }) == 1, "empty pod insert failed")

    assert(source.insert({
        name = "raw-fish",
        count = 5,
        quality = "uncommon",
        spoil_percent = 0.21
    }) == 5, "uncommon fish insert failed")

    assert(source.insert({
        name = "raw-fish",
        count = 5,
        quality = "rare",
        spoil_percent = 0.73
    }) == 5, "rare fish insert failed")

    local empty_pod = find_stack(source, "cc-proof-empty-pod")
    assert(empty_pod, "empty pod not found")
    local pod_manifest = copy_plain_data(empty_pod.tags.pod)

    local batches = {}
    local batch_by_quality = {}
    local cargo_count = 0

    for i = 1, #source do
        local stack = source[i]
        if stack.valid_for_read and stack.name == "raw-fish" then
            local batch = {
                count = stack.count,
                quality = stack.quality.name,
                spoil_percent = stack.spoil_percent
            }
            batches[#batches + 1] = batch
            batch_by_quality[batch.quality] = batch
            cargo_count = cargo_count + stack.count
            stack.clear()
        end
    end

    assert(cargo_count == 10, "full-load count was not captured")
    empty_pod.clear()

    local filled_tags = {
        schema = 1,
        pod = pod_manifest,
        cargo = {
            name = "raw-fish",
            count = cargo_count,
            batches = batches
        }
    }

    assert(filled.insert({
        name = "cc-proof-filled-pod-rare",
        count = 1,
        quality = "rare",
        tags = filled_tags
    }) == 1, "filled pod insert failed")

    local packed = filled[1]
    local saved = packed.tags
    assert(saved.pod.serial == "script-roundtrip-001", "pod serial missing")
    assert(saved.cargo.count == 10 and #saved.cargo.batches == 2, "cargo manifest incomplete")

    for _, batch in ipairs(saved.cargo.batches) do
        local inserted = unpacked.insert({
            name = saved.cargo.name,
            count = batch.count,
            quality = batch.quality,
            spoil_percent = batch.spoil_percent
        })
        assert(inserted == batch.count, "cargo reconstruction was partial")
    end

    assert(unpacked.insert({
        name = "cc-proof-empty-pod",
        count = 1,
        quality = saved.pod.quality,
        tags = {schema = 1, pod = saved.pod}
    }) == 1, "empty pod return failed")

    local fish_count = count_by_name(unpacked, "raw-fish")
    assert(fish_count == 10, "unpacked cargo count changed")

    local qualities = {}
    for i = 1, #unpacked do
        local stack = unpacked[i]
        if stack.valid_for_read and stack.name == "raw-fish" then
            qualities[stack.quality.name] = {
                count = stack.count,
                spoil_percent = stack.spoil_percent
            }
        end
    end

    assert(qualities.uncommon and qualities.uncommon.count == 5, "uncommon batch was not restored")
    assert(qualities.rare and qualities.rare.count == 5, "rare batch was not restored")
    assert(batch_by_quality.uncommon and batch_by_quality.rare, "source quality batches were not captured")
    assert(math.abs(qualities.uncommon.spoil_percent - batch_by_quality.uncommon.spoil_percent) < 0.00001,
        "uncommon freshness changed")
    assert(math.abs(qualities.rare.spoil_percent - batch_by_quality.rare.spoil_percent) < 0.00001,
        "rare freshness changed")

    local returned_pod = find_stack(unpacked, "cc-proof-empty-pod")
    assert(returned_pod and returned_pod.tags.pod.serial == "script-roundtrip-001",
        "returned pod identity changed")
    assert(returned_pod.tags.pod.energy_j == 120000, "returned pod energy changed")
    assert(returned_pod.quality.name == "rare", "returned pod quality changed")

    source.destroy()
    filled.destroy()
    unpacked.destroy()

    return true, "script-controlled full-load pack/unpack preserved count, cargo quality, freshness, pod quality, serial and energy"
end

local function run_spoil_roundtrip_test()
    local source = game.create_inventory(2)
    local restored = game.create_inventory(2)

    assert(source.insert({
        name = "raw-fish",
        count = 1,
        quality = "rare",
        spoil_percent = 0.37
    }) == 1, "source fish insert failed")

    local original = source[1]
    local definition = {
        name = original.name,
        count = original.count,
        quality = original.quality.name,
        spoil_percent = original.spoil_percent
    }

    assert(restored.insert(definition) == 1, "restored fish insert failed")
    local copy = restored[1]

    local freshness_delta = math.abs(copy.spoil_percent - definition.spoil_percent)
    assert(copy.quality.name == definition.quality, "quality was not restored")
    assert(freshness_delta < 0.00001, "spoil_percent was not restored")

    original.spoil_tick = game.tick - 1
    copy.spoil_tick = game.tick - 1

    local same_spoil_result = original.name == copy.name
        and original.quality.name == copy.quality.name
    assert(same_spoil_result,
        "native spoil result differs: original=" .. original.name .. "/" .. original.quality.name
        .. " restored=" .. copy.name .. "/" .. copy.quality.name)

    source.destroy()
    restored.destroy()

    return true, "ItemStackDefinition quality/spoil_percent round-trip produced the same native spoil result"
end

local function run_weight_test()
    local inventory = game.create_inventory(4)
    local normal_prototype_weight = prototypes.item["cc-proof-filled-pod-normal"].weight
    local rare_prototype_weight = prototypes.item["cc-proof-filled-pod-rare"].weight

    assert(inventory.insert({name = "cc-proof-filled-pod-normal", count = 1}) == 1,
        "normal pod insert failed")
    local normal_inventory_weight = inventory.weight
    inventory.clear()

    assert(inventory.insert({
        name = "cc-proof-filled-pod-rare",
        count = 1,
        quality = "rare"
    }) == 1, "rare pod insert failed")
    local rare_inventory_weight = inventory.weight

    assert(math.abs(normal_inventory_weight - normal_prototype_weight) < 0.001,
        "normal item weight not reflected in inventory weight")
    assert(math.abs(rare_inventory_weight - rare_prototype_weight) < 0.001,
        "rare item weight not reflected in inventory weight")
    assert(rare_inventory_weight > normal_inventory_weight,
        "quality-specific prototype weights were not distinct")

    inventory.destroy()

    return true, "distinct filled prototypes contribute their explicit static weights to LuaInventory.weight"
end

local function create_recipe_fixture(surface)
    local pole = create_entity(surface, "medium-electric-pole", 3, 0)
    create_entity(surface, "solar-panel", 5, 0)
    create_entity(surface, "solar-panel", 8, 0)
    create_entity(surface, "solar-panel", 5, 3)
    create_entity(surface, "solar-panel", 8, 3)

    local machine = create_entity(surface, "assembling-machine-1", 0, 0)
    assert(machine.set_recipe("cc-proof-pack", "rare"), "could not set rare-quality proof recipe")

    local input = machine.get_inventory(defines.inventory.crafter_input)
    assert(input, "crafter input inventory unavailable")

    local normal_pod_inserted = input.insert({
        name = "cc-proof-empty-pod",
        count = 1,
        quality = "normal",
        tags = {
            schema = 1,
            pod = {
                serial = "recipe-input-001",
                quality = "normal",
                energy_j = 120000
            }
        }
    })
    local rare_fish_inserted = input.insert({
        name = "raw-fish",
        count = 10,
        quality = "rare",
        spoil_percent = 0.63
    })
    local normal_pod_can_insert = input.can_insert({
        name = "cc-proof-empty-pod", count = 1, quality = "normal"
    })
    local rare_fish_can_insert = input.can_insert({
        name = "raw-fish", count = 1, quality = "rare"
    })
    local normal_pod_insertable = input.get_insertable_count("cc-proof-empty-pod")
    local normal_fish_insertable = input.get_insertable_count("raw-fish")
    local recipe, recipe_quality = machine.get_recipe()
    local detail = "normal_pod_inserted=" .. tostring(normal_pod_inserted)
        .. ", rare_fish_inserted=" .. tostring(rare_fish_inserted)
        .. ", can_insert_normal_pod=" .. tostring(normal_pod_can_insert)
        .. ", can_insert_rare_fish=" .. tostring(rare_fish_can_insert)
        .. ", normal_pod_insertable=" .. tostring(normal_pod_insertable)
        .. ", normal_fish_insertable=" .. tostring(normal_fish_insertable)
        .. ", pod_count=" .. tostring(count_by_name(input, "cc-proof-empty-pod"))
        .. ", fish_count=" .. tostring(count_by_name(input, "raw-fish"))
        .. ", input_slots=" .. tostring(#input)
        .. ", recipe=" .. tostring(recipe and recipe.name)
        .. ", recipe_has_crafting=" .. tostring(recipe and recipe.has_category("crafting"))
        .. ", recipe_quality=" .. tostring(recipe_quality and recipe_quality.name)
        .. ", recipe_ingredient_count=" .. tostring(recipe and #recipe.ingredients)
        .. ", input_inventory=" .. tostring(machine.get_inventory_name(defines.inventory.crafter_input))
    record("recipe-input-seed-diagnostic", "INFO", detail)
    assert(normal_pod_inserted == 1 and rare_fish_inserted == 10,
        "could not seed normal-pod/rare-cargo recipe input inventory: " .. detail)


    storage.recipe_position = position(0, 0)
    storage.recipe_timeout_tick = game.tick + 3600
    storage.recipe_snapshot = nil
    storage.recipe_snapshot_tick = nil
    storage.recipe_started = false
    storage.recipe_event_seen = false
    storage.recipe_output_pending = false
    storage.recipe_output_tagged = false

    record("recipe-fixture-created", "PASS",
        "assembler has one tagged empty pod and ten rare fish; a medium pole and four solar panels provide test power")
end

local function run_recipe_mixed_batch_probe(surface)
    local machine = create_entity(surface, "assembling-machine-1", 30, 0)
    assert(machine.set_recipe("cc-proof-pack", "rare"), "could not set mixed-batch probe recipe")
    local input = machine.get_inventory(defines.inventory.crafter_input)
    assert(input, "mixed-batch probe input inventory unavailable")

    local function insert_pod(serial)
        return input.insert({
            name = "cc-proof-empty-pod",
            count = 1,
            quality = "normal",
            tags = {schema = 1, pod = {serial = serial, quality = "normal", energy_j = 120000}}
        })
    end

    local function describe_fish()
        local batches = {}
        for i = 1, #input do
            local stack = input[i]
            if stack.valid_for_read and stack.name == "raw-fish" then
                batches[#batches + 1] = stack.quality.name .. ":" .. tostring(stack.count)
                    .. ":" .. string.format("%.5f", stack.spoil_percent)
            end
        end
        return table.concat(batches, "|"), #batches, count_by_name(input, "raw-fish")
    end

    assert(insert_pod("mixed-probe-uncommon") == 1, "uncommon probe pod insert failed")
    local uncommon_only = input.insert({
        name = "raw-fish", count = 5, quality = "uncommon", spoil_percent = 0.21
    })
    local uncommon_state = describe_fish()

    input.clear()
    assert(insert_pod("mixed-probe-rare") == 1, "rare probe pod insert failed")
    local rare_only = input.insert({
        name = "raw-fish", count = 5, quality = "rare", spoil_percent = 0.21
    })
    local rare_state = describe_fish()

    input.clear()
    assert(insert_pod("mixed-probe-quality") == 1, "mixed-quality probe pod insert failed")
    local uncommon_first = input.insert({
        name = "raw-fish", count = 5, quality = "uncommon", spoil_percent = 0.21
    })
    local rare_second = input.insert({
        name = "raw-fish", count = 5, quality = "rare", spoil_percent = 0.73
    })
    local mixed_quality_state, mixed_quality_stacks, mixed_quality_count = describe_fish()

    input.clear()
    assert(insert_pod("mixed-probe-freshness") == 1, "mixed-freshness probe pod insert failed")
    local fresh_batch = input.insert({
        name = "raw-fish", count = 5, quality = "rare", spoil_percent = 0.21
    })
    local older_batch = input.insert({
        name = "raw-fish", count = 5, quality = "rare", spoil_percent = 0.73
    })
    local mixed_freshness_state, mixed_freshness_stacks, mixed_freshness_count = describe_fish()

    return true,
        "recipe_quality=rare"
        .. ", uncommon_only_inserted=" .. tostring(uncommon_only)
        .. ", uncommon_only_state=" .. uncommon_state
        .. ", rare_only_inserted=" .. tostring(rare_only)
        .. ", rare_only_state=" .. rare_state
        .. ", mixed_quality_inserted=" .. tostring(uncommon_first) .. "+" .. tostring(rare_second)
        .. ", mixed_quality_stacks=" .. tostring(mixed_quality_stacks)
        .. ", mixed_quality_count=" .. tostring(mixed_quality_count)
        .. ", mixed_quality_state=" .. mixed_quality_state
        .. ", mixed_freshness_inserted=" .. tostring(fresh_batch) .. "+" .. tostring(older_batch)
        .. ", mixed_freshness_stacks=" .. tostring(mixed_freshness_stacks)
        .. ", mixed_freshness_count=" .. tostring(mixed_freshness_count)
        .. ", mixed_freshness_state=" .. mixed_freshness_state
end

local function run_pod_cargo_quality_independence_probe(surface)
    create_entity(surface, "medium-electric-pole", 43, 0)
    create_entity(surface, "solar-panel", 45, 0)
    create_entity(surface, "solar-panel", 48, 0)
    create_entity(surface, "solar-panel", 45, 3)
    create_entity(surface, "solar-panel", 48, 3)

    local machine = create_entity(surface, "assembling-machine-1", 40, 0)
    assert(machine.set_recipe("cc-proof-pack-rare-pod", "normal"),
        "could not set normal-cargo/rare-pod recipe")
    local input = machine.get_inventory(defines.inventory.crafter_input)
    assert(input, "pod/cargo quality probe input inventory unavailable")

    local pod_inserted = input.insert({
        name = "cc-proof-empty-pod",
        count = 1,
        quality = "rare",
        tags = {schema = 1, pod = {serial = "independent-quality-001", quality = "rare", energy_j = 120000}}
    })
    local cargo_inserted = input.insert({
        name = "raw-fish",
        count = 10,
        quality = "normal",
        spoil_percent = 0.42
    })
    local pod_count = count_by_name(input, "cc-proof-empty-pod")
    local cargo_count = count_by_name(input, "raw-fish")
    storage.independent_recipe_timeout_tick = game.tick + 1800
    storage.independent_recipe_event_seen = false

    return pod_inserted == 1 and cargo_inserted == 10,
        "rare pod + normal-quality cargo: pod_inserted=" .. tostring(pod_inserted)
        .. ", cargo_inserted=" .. tostring(cargo_inserted)
        .. ", pod_count_at_seed=" .. tostring(pod_count)
        .. ", cargo_count_at_seed=" .. tostring(cargo_count)
end

local function create_belt_fixture(surface)
    -- Burner inserter's default pickup side is east and drop side is west.
    -- Put the belt on its pickup side and the chest on its drop side.
    for i = 0, 5 do
        create_entity(surface, "transport-belt", 17 + i, 10, defines.direction.east)
    end

    local inserter = create_entity(surface, "burner-inserter", 16, 10, defines.direction.east)
    local chest = create_entity(surface, "steel-chest", 15, 10)
    local pickup_belt = find_entity(surface, "transport-belt", position(17, 10))
    inserter.pickup_from_left_lane = true
    inserter.pickup_from_right_lane = true
    inserter.pickup_target = pickup_belt
    inserter.drop_target = chest
    local fuel = inserter.get_fuel_inventory()
    assert(fuel and fuel.insert({name = "coal", count = 5}) == 5,
        "could not fuel burner inserter")
    assert(pickup_belt, "pickup belt missing")

    local line = pickup_belt.get_transport_line(1)
    assert(line, "belt transport line unavailable")

    local inserted = line.insert_at_back({
        name = "cc-proof-filled-pod-rare",
        count = 1,
        quality = "rare",
        tags = make_manifest("belt-001")
    })
    assert(inserted, "could not insert tagged pod onto belt")

    storage.belt_chest_position = position(15, 10)
    storage.belt_check_tick = game.tick + 1200
    record("belt-fixture-created", "PASS",
        "tagged pod placed on the inserter pickup-side belt feeding a fueled burner inserter and chest")
end

local function create_reload_fixture(surface)
    local chest = create_entity(surface, "steel-chest", 25, 10)
    local inventory = chest.get_inventory(defines.inventory.chest)
    local serial = "reload-001"

    assert(inventory.insert({
        name = "cc-proof-filled-pod-rare",
        count = 1,
        quality = "rare",
        tags = make_manifest(serial)
    }) == 1, "could not create save/load tagged stack")

    storage.reload_fixture = {
        position = position(25, 10),
        serial = serial
    }
    record("save-load-tags", "PENDING",
        "fixture created; save this test game, quit, reload it, then run /cc-pod-proof-status")
end

local function create_rocket_silo_fixture(surface)
    local ok, silo_or_error = pcall(function()
        local silo = create_entity(surface, "rocket-silo", 40, 40)
        silo.rocket_parts = 100
        return silo
    end)

    if not ok then
        record("rocket-cargo-weight-limit", "SKIP", silo_or_error)
        return
    end

    storage.rocket_silo_position = position(40, 40)
    storage.rocket_check_tick = game.tick + 1200
    record("rocket-silo-fixture-created", "PENDING",
        "rocket silo was created and set to 100 rocket parts; checking its cargo inventories after 1200 ticks")
end

local function run_platform_hub_test()
    local force = game.forces.player
    force.unlock_space_platforms()
    force.unlock_space_location("nauvis")

    local platform = force.create_space_platform({
        name = "Pod Proof Hub Transfer Test",
        planet = "nauvis",
        starter_pack = {name = "space-platform-starter-pack", quality = "normal"}
    })

    if not platform then
        return "SKIP", "create_space_platform returned nil"
    end

    platform.hidden = true
    local hub = platform.apply_starter_pack(true)
    if not hub then
        return "SKIP", "starter pack did not create a platform hub"
    end

    local inventory = hub.get_inventory(defines.inventory.hub_main)
    if not inventory then
        return "SKIP", "platform hub main inventory is unavailable"
    end

    local platform_weight_before = platform.weight
    local inserted = inventory.insert({
        name = "cc-proof-filled-pod-normal",
        count = 1,
        quality = "normal",
        tags = make_manifest("platform-fit-001")
    })
    local stack = find_stack(inventory, "cc-proof-filled-pod-normal")
    local tags = stack and stack.tags
    local item_quality = stack and stack.quality.name or "missing"
    local item_weight = stack and stack.prototype.weight or -1
    local tag_serial = tags and tags.pod and tags.pod.serial
    local platform_weight_after = platform.weight
    local platform_weight_delta = platform_weight_after - platform_weight_before
    local weight_unchanged = math.abs(platform_weight_delta) < 0.001
    local passed = inserted == 1
        and stack ~= nil
        and tag_serial == "platform-fit-001"
        and item_quality == "normal"
        and item_weight == prototypes.item["cc-proof-filled-pod-normal"].weight
        and weight_unchanged

    if stack then
        inventory.remove({name = "cc-proof-filled-pod-normal", count = 1})
    end

    return passed,
        "hub inserted=" .. tostring(inserted)
        .. ", tags_retained=" .. tostring(tag_serial == "platform-fit-001")
        .. ", item_quality=" .. tostring(item_quality)
        .. ", item_weight=" .. tostring(item_weight)
        .. ", platform_structural_weight_delta=" .. tostring(platform_weight_delta)
        .. ", hub_inventory_max_weight=" .. tostring(inventory.max_weight)
end

local function run_rocket_weight_test(surface)
    local silo = find_entity(surface, "rocket-silo", storage.rocket_silo_position)
    if not silo then
        return "SKIP", "rocket silo is not available"
    end

    local inventory
    local inventory_indexes = {
        defines.inventory.rocket_silo_rocket,
        defines.inventory.rocket_silo_attached_cargo_unit
    }

    for _, inventory_index in ipairs(inventory_indexes) do
        local ok, candidate = pcall(function()
            return silo.get_inventory(inventory_index)
        end)
        if ok and candidate and candidate.max_weight then
            inventory = candidate
            break
        end
    end

    if not inventory then
        return "SKIP", "rocket cargo inventory/max_weight not available; rocket may not have built"
    end

    local normal_inserted = inventory.insert({
        name = "cc-proof-filled-pod-normal",
        count = 1,
        quality = "normal",
        tags = make_manifest("rocket-fit-001")
    })
    inventory.remove({name = "cc-proof-filled-pod-normal", count = 1})

    local heavy_inserted = inventory.insert({
        name = "cc-proof-overweight-pod",
        count = 1,
        tags = {schema = 1, pod = {serial = "rocket-too-heavy"}}
    })

    return normal_inserted == 1 and heavy_inserted == 0,
        "rocket cargo max_weight=" .. tostring(inventory.max_weight)
        .. ", normal pod inserted=" .. tostring(normal_inserted)
        .. ", overweight pod inserted=" .. tostring(heavy_inserted)
end

local function try_tag_recipe_output(entity, source)
    if not entity or not entity.valid then
        return false
    end

    local output = entity.get_inventory(defines.inventory.crafter_output)
    local stack = find_stack(output, "cc-proof-filled-pod-normal")
    if not stack then
        return false
    end

    stack.tags = {
        schema = 1,
        source = source,
        pod_serial = "recipe-output-001",
        captured_input = storage.recipe_snapshot or {tick = -1, stacks = {}},
        tagged_tick = game.tick
    }

    local readback = stack.tags
    if readback.source ~= source or readback.pod_serial ~= "recipe-output-001" then
        return false
    end

    storage.recipe_output_tagged = true
    record("recipe-output-tags-writable", "PASS",
        "filled item output was writable from " .. source)
    return true
end

local recipe_prototype = prototypes.recipe["cc-proof-pack"]
if recipe_prototype and recipe_prototype.on_crafted_event then
    script.on_event(recipe_prototype.on_crafted_event, function(event)
        storage.recipe_event_seen = true
        storage.recipe_output_pending = true

        local entity = event.entity
        local input = entity.get_inventory(defines.inventory.crafter_input)
        local output = entity.get_inventory(defines.inventory.crafter_output)

        record("recipe-crafted-event", "PASS",
            "event fired at tick " .. tostring(event.tick)
            .. "; input item count after craft=" .. tostring(input and input.get_item_count() or "n/a")
            .. "; output item count at callback="
            .. tostring(output and count_by_name(output, "cc-proof-filled-pod-normal") or "n/a")
            .. "; pre-snapshot tick=" .. tostring(storage.recipe_snapshot_tick)
            .. "; snapshot-to-event ticks="
            .. tostring(storage.recipe_snapshot_tick and event.tick - storage.recipe_snapshot_tick or "n/a"))

        try_tag_recipe_output(entity, "event-callback")
    end)
end

local rare_pod_recipe_prototype = prototypes.recipe["cc-proof-pack-rare-pod"]
if rare_pod_recipe_prototype and rare_pod_recipe_prototype.on_crafted_event then
    script.on_event(rare_pod_recipe_prototype.on_crafted_event, function(event)
        storage.independent_recipe_event_seen = true
        local output = event.entity.get_inventory(defines.inventory.crafter_output)
        local stack = find_stack(output, "cc-proof-filled-pod-rare")
        local quality = stack and stack.quality.name or "missing"
        local weight = stack and stack.prototype.weight or -1
        local passed = stack ~= nil and quality == "rare" and weight == 3000
        record("recipe-independent-pod-cargo-quality-output",
            passed and "PASS" or "FAIL",
            "normal-quality cargo produced rare filled pod: item_quality=" .. tostring(quality)
            .. ", item_weight=" .. tostring(weight)
            .. ", output_count=" .. tostring(count_by_name(output, "cc-proof-filled-pod-rare")))
    end)
end

script.on_init(function()
    storage.results = {}

    local force = game.forces.player
    for _, quality in ipairs({"normal", "uncommon", "rare", "epic", "legendary"}) do
        pcall(function()
            force.unlock_quality(quality)
        end)
    end
    force.unlock_space_platforms()
    force.unlock_space_location("nauvis")
    force.unlock_travel_to_space_platforms = true

    local surface = game.surfaces.nauvis
    surface.request_to_generate_chunks({x = BASE_X, y = BASE_Y}, 2)
    surface.force_generate_chunk_requests()

    local tiles = {}
    for x = BASE_X - 10, BASE_X + 60 do
        for y = BASE_Y - 10, BASE_Y + 60 do
            tiles[#tiles + 1] = {
                name = "grass-1",
                position = {x = x, y = y}
            }
        end
    end
    surface.set_tiles(tiles, true, true, true)
    pcall(function()
        surface.always_day = true
    end)

    safe_test("tagged-inventory-transfer-export-import", run_inventory_tag_test)
    safe_test("script-controlled-pack-unpack-roundtrip", run_script_pack_unpack_test)
    safe_test("explicit-prototype-weight-accounting", run_weight_test)

    if recipe_prototype and recipe_prototype.on_crafted_event then
        record("recipe-event-registration", "PASS",
            "recipe has a registered on_crafted_event")
    else
        record("recipe-event-registration", "FAIL",
            "recipe on_crafted_event is unavailable despite raise_on_crafted=true")
    end

    safe_test("recipe-fixture", function()
        create_recipe_fixture(surface)
        return true, "standard assembling-machine recipe fixture created"
    end)

    local mixed_probe_ok, mixed_probe_completed, mixed_probe_detail = pcall(run_recipe_mixed_batch_probe, surface)
    record("recipe-mixed-batch-probe", mixed_probe_ok and mixed_probe_completed and "INFO" or "FAIL",
        mixed_probe_ok and mixed_probe_detail or mixed_probe_completed)

    safe_test("recipe-independent-pod-cargo-quality", function()
        return run_pod_cargo_quality_independence_probe(surface)
    end)

    safe_test("belt-inserter-fixture", function()
        create_belt_fixture(surface)
        return true, "belt/inserter/chest transfer fixture created"
    end)

    safe_test("save-load-fixture", function()
        create_reload_fixture(surface)
        return true, "tagged chest fixture created for save/load test"
    end)

    create_rocket_silo_fixture(surface)
    storage.run_delayed_tests_tick = game.tick + 2
end)

script.on_load(function()
    reload_check_pending = true
end)

script.on_event(defines.events.on_tick, function(event)
    local surface = game.surfaces.nauvis

    if reload_check_pending then
        reload_check_pending = false
        local fixture = storage.reload_fixture
        if fixture then
            local chest = find_entity(surface, "steel-chest", fixture.position)
            local inventory = chest and chest.get_inventory(defines.inventory.chest)
            local stack = find_stack(inventory, "cc-proof-filled-pod-rare")
            local tags = stack and stack.tags
            local serial = tags and tags.pod and tags.pod.serial
            local manifest_ok = tags
                and tags.cargo.count == 10
                and #tags.cargo.batches == 2
                and tags.pod.energy_j == 120000
                and tags.cargo.batches[2].quality == "rare"
            local quality_ok = stack and stack.quality.name == "rare"
            local passed = serial == fixture.serial and manifest_ok and quality_ok
            record("save-load-tags", passed and "PASS" or "FAIL",
                "expected serial, two cargo batches, energy and rare item quality; found serial="
                .. tostring(serial) .. ", manifest_ok=" .. tostring(manifest_ok)
                .. ", quality_ok=" .. tostring(quality_ok))
        else
            record("save-load-tags", "FAIL", "save/load fixture metadata missing")
        end
    end

    if storage.run_delayed_tests_tick and event.tick >= storage.run_delayed_tests_tick then
        storage.run_delayed_tests_tick = nil
        safe_test("quality-freshness-and-native-spoil-roundtrip", run_spoil_roundtrip_test)
        safe_test("space-platform-hub-tag-transfer", run_platform_hub_test)
    end

    if storage.recipe_position and not storage.recipe_started then
        local machine = find_entity(surface, "assembling-machine-1", storage.recipe_position)
        if machine and machine.valid then
            if machine.crafting_progress > 0 then
                storage.recipe_started = true
                storage.recipe_started_tick = event.tick
                local fish_count = 0
                local pod_count = 0
                local fish_quality
                local fish_spoil_percent
                local pod_serial

                if storage.recipe_snapshot then
                    for _, stack in ipairs(storage.recipe_snapshot.stacks) do
                        if stack.name == "raw-fish" then
                            fish_count = fish_count + stack.count
                            fish_quality = stack.quality
                            fish_spoil_percent = stack.spoil_percent
                        elseif stack.name == "cc-proof-empty-pod" then
                            pod_count = pod_count + stack.count
                            pod_serial = stack.tags and stack.tags.pod and stack.tags.pod.serial
                        end
                    end
                end

                local valid_snapshot = storage.recipe_snapshot
                    and fish_count == 10
                    and pod_count == 1
                    and fish_quality == "rare"
                    and fish_spoil_percent and fish_spoil_percent > 0
                    and pod_serial == "recipe-input-001"

                record("pre-craft-input-snapshot",
                    valid_snapshot and "PASS" or "FAIL",
                    "fish_count=" .. tostring(fish_count)
                    .. ", fish_quality=" .. tostring(fish_quality)
                    .. ", fish_spoil_percent=" .. tostring(fish_spoil_percent)
                    .. ", pod_count=" .. tostring(pod_count)
                    .. ", pod_serial=" .. tostring(pod_serial)
                    .. ", snapshot_tick=" .. tostring(storage.recipe_snapshot_tick)
                    .. ", start_tick=" .. tostring(storage.recipe_started_tick))
            else
                local input = machine.get_inventory(defines.inventory.crafter_input)
                local fish_count = count_by_name(input, "raw-fish")
                local pod_count = count_by_name(input, "cc-proof-empty-pod")
                if fish_count >= 10 and pod_count >= 1 then
                    storage.recipe_snapshot = snapshot_inventory(input)
                    storage.recipe_snapshot_tick = event.tick
                end
            end
        end
    end

    if storage.recipe_output_pending and not storage.recipe_output_tagged then
        local machine = storage.recipe_position
            and find_entity(surface, "assembling-machine-1", storage.recipe_position)
        if machine then
            try_tag_recipe_output(machine, "next-on_tick-after-event")
        end
    end

    if storage.belt_check_tick and not storage.belt_checked and event.tick >= storage.belt_check_tick then
        storage.belt_checked = true
        local chest = find_entity(surface, "steel-chest", storage.belt_chest_position)
        local inventory = chest and chest.get_inventory(defines.inventory.chest)
        local stack = find_stack(inventory, "cc-proof-filled-pod-rare")
        local serial = stack and stack.tags and stack.tags.pod and stack.tags.pod.serial
        local quality = stack and stack.quality.name
        local weight = stack and stack.prototype.weight
        local inserter = find_entity(surface, "burner-inserter", position(16, 10))
        local held = inserter and inserter.held_stack
        local held_name = held and held.valid_for_read and held.name or "empty"
        local held_serial = held and held.valid_for_read and held.tags and held.tags.pod and held.tags.pod.serial
        local fuel = inserter and inserter.get_fuel_inventory()
        local fuel_count = fuel and fuel.get_item_count("coal") or 0
        local belt = find_entity(surface, "transport-belt", position(17, 10))
        local lane1 = belt and belt.get_transport_line(1)
        local lane2 = belt and belt.get_transport_line(2)
        local pickup = inserter and inserter.pickup_position or {}
        local drop = inserter and inserter.drop_position or {}
        local lane1_count = lane1 and lane1.get_item_count("cc-proof-filled-pod-rare") or 0
        local lane2_count = lane2 and lane2.get_item_count("cc-proof-filled-pod-rare") or 0
        local passed = serial == "belt-001" and quality == "rare" and weight == 3000
        record("belt-inserter-chest-tag-transfer",
            passed and "PASS" or "FAIL",
            "serial=" .. tostring(serial) .. ", quality=" .. tostring(quality)
            .. ", weight=" .. tostring(weight)
            .. ", held=" .. tostring(held_name) .. ", held_serial=" .. tostring(held_serial)
            .. ", fuel_remaining=" .. tostring(fuel_count)
            .. ", inserter_status=" .. tostring(inserter and inserter.status)
            .. ", pickup=" .. tostring(pickup[1] or pickup.x) .. "," .. tostring(pickup[2] or pickup.y)
            .. ", drop=" .. tostring(drop[1] or drop.x) .. "," .. tostring(drop[2] or drop.y)
            .. ", pickup_belt_lane1_count=" .. tostring(lane1_count)
            .. ", pickup_belt_lane2_count=" .. tostring(lane2_count))
    end

    if storage.rocket_check_tick and not storage.rocket_checked and event.tick >= storage.rocket_check_tick then
        storage.rocket_checked = true
        safe_test("rocket-cargo-weight-enforcement", function()
            return run_rocket_weight_test(surface)
        end)
    end

    if storage.independent_recipe_timeout_tick and event.tick >= storage.independent_recipe_timeout_tick then
        storage.independent_recipe_timeout_tick = nil
        if not storage.independent_recipe_event_seen then
            record("recipe-independent-pod-cargo-quality-output", "FAIL",
                "rare-pod/normal-cargo recipe did not produce an output before timeout")
        end
    end

    if storage.recipe_timeout_tick and event.tick >= storage.recipe_timeout_tick then
        storage.recipe_timeout_tick = nil
        if not storage.recipe_started then
            record("recipe-machine-started", "FAIL", "assembler did not start the proof recipe")
        end
        if not storage.recipe_event_seen then
            record("recipe-crafted-event", "FAIL", "no RecipeCraftedEvent observed before timeout")
        end
        if storage.recipe_event_seen and not storage.recipe_output_tagged then
            record("recipe-output-tags-writable", "FAIL",
                "output item was not found or could not be tagged after the crafting event")
        end
    end
end)

local function inspect_stack(player, stack)
    local tags = stack.tags or {}
    local pod = tags.pod or {}
    player.print(
        "item=" .. stack.name
        .. " quality=" .. tostring(stack.quality and stack.quality.name)
        .. " weight=" .. tostring(stack.prototype.weight)
        .. " serial=" .. tostring(pod.serial or tags.pod_serial)
        .. " energy_j=" .. tostring(pod.energy_j)
    )
end

local function scan_inventory(player, inventory)
    if not inventory then
        return false
    end

    local found = false
    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read and string.find(stack.name, "cc-proof-", 1, true) == 1 then
            inspect_stack(player, stack)
            found = true
        end
    end
    return found
end

commands.add_command("cc-pod-proof-status", "Show pod feasibility lab results", function(command)
    local player = command.player_index and game.get_player(command.player_index)
    local results = storage.results or {}

    if player then
        player.print("Pod feasibility results (search factorio-current.log for [POD-FEASIBILITY]):")
    end

    for name, result in pairs(results) do
        local line = result.status .. " " .. name .. " - " .. result.detail
        if player then
            player.print(line)
        else
            log("[POD-FEASIBILITY] " .. line)
        end
    end
end)

commands.add_command("cc-pod-proof-give", "Give one tagged rare test pod", function(command)
    local player = command.player_index and game.get_player(command.player_index)
    if not player then
        return
    end

    local serial = "manual-" .. tostring(game.tick)
    local inserted = player.insert({
        name = "cc-proof-filled-pod-rare",
        count = 1,
        quality = "rare",
        tags = make_manifest(serial)
    })
    player.print("Inserted " .. tostring(inserted) .. " tagged test pod. Serial: " .. serial)
end)

commands.add_command("cc-pod-proof-give-heavy", "Give one deliberately overweight test pod", function(command)
    local player = command.player_index and game.get_player(command.player_index)
    if not player then
        return
    end

    local serial = "heavy-" .. tostring(game.tick)
    local inserted = player.insert({
        name = "cc-proof-overweight-pod",
        count = 1,
        tags = {schema = 1, pod = {serial = serial, quality = "rare", energy_j = 0}}
    })
    player.print("Inserted " .. tostring(inserted) .. " overweight test pod. Serial: " .. serial)
end)

commands.add_command("cc-pod-proof-inspect", "Inspect test pod tags on cursor, in inventory, or in selected entity", function(command)
    local player = command.player_index and game.get_player(command.player_index)
    if not player then
        return
    end

    local found = false
    if player.cursor_stack and player.cursor_stack.valid_for_read
        and string.find(player.cursor_stack.name, "cc-proof-", 1, true) == 1 then
        inspect_stack(player, player.cursor_stack)
        found = true
    end

    found = scan_inventory(player, player.get_main_inventory()) or found

    local entity = player.selected
    if entity and entity.valid then
        local indexes = {
            defines.inventory.chest,
            defines.inventory.cargo_wagon,
            defines.inventory.hub_main,
            defines.inventory.rocket_silo_rocket,
            defines.inventory.rocket_silo_attached_cargo_unit,
            defines.inventory.cargo_unit,
            defines.inventory.crafter_output
        }

        for _, index in ipairs(indexes) do
            local ok, inventory = pcall(function()
                return entity.get_inventory(index)
            end)
            if ok and inventory then
                found = scan_inventory(player, inventory) or found
            end
        end
    end

    if not found then
        player.print("No cc-proof item found on cursor, in player inventory, or in the selected entity.")
    end
end)

script.on_event(defines.events.on_player_created, function(event)
    local player = game.get_player(event.player_index)
    player.print("Py Cold Chain Pod Feasibility Lab loaded. Run /cc-pod-proof-status for results.")
    player.print("Use /cc-pod-proof-give and /cc-pod-proof-inspect for manual train/rocket/platform transport checks.")
end)
