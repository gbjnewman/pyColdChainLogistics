local supported = script.active_mods["Transport_Drones_Continued_Fixed"] == "2.1.14"
local transport_drones = require("__pyColdChainLogistics__/shared/transport-drones")
local machine_name, chest_name = "pycc-seam-supply-machine", "pycc-seam-supply-chest"
local request_name, stock_name = "pycc-seam-request", "pycc-seam-request-stock"
local active_qualities = {}
for _, quality in ipairs(transport_drones.qualities) do
    if quality.level == 0 or script.active_mods["quality"] then
        active_qualities[#active_qualities + 1] = quality
    end
end
assert(not supported or (active_qualities[1] and active_qualities[1].level == 0),
    "Transport Drones normal-quality cargo prototypes are unavailable")
local function td(method, ...)
    return remote.call("transport_drones", method, ...)
end
local function one(surface, pos, name)
    local found = surface.find_entities_filtered{position = pos, name = name}
    assert(#found == 1, "Expected one " .. name .. " at " .. serpent.line(pos) .. ", got " .. #found)
    return found[1]
end
local function owned(entity)
    return remote.call("pycc-seam-observe", "companions", entity.unit_number)
end
local function check_owned(entity, name, position)
    assert(entity and entity.valid, "Missing owned companion " .. name)
    assert(entity.name == name, "Wrong owned companion: " .. entity.name .. " != " .. name)
    assert(entity.position.x == position.x and entity.position.y == position.y,
        "Wrong companion position for " .. name .. ": " .. serpent.line(entity.position))
    return entity
end
local function check_depot(entity, expected_type)
    local info = assert(td("get_depot_info", entity.unit_number), "Depot not registered: " .. entity.name)
    assert(info.type == expected_type, "Wrong family name: " .. tostring(info.type))
    assert(info.entity == entity, "Wrong registered entity")
    assert(info.connected and info.network_id, "No road attachment: " .. entity.name)
    assert(td("force_depot_update", entity.unit_number), "First update failed: " .. entity.name)
    return info.network_id
end
local function check_production_prototypes()
    for tier = 1, transport_drones.tier_count do
        local supply = transport_drones.supply[tier]
        local request = transport_drones.request[tier]
        assert((prototypes.item[supply.item] ~= nil) == supported,
            "Unexpected refrigerated supply item " .. supply.item)
        assert((prototypes.entity[supply.machine] ~= nil) == supported,
            "Unexpected refrigerated supply machine " .. supply.machine)
        assert((prototypes.item[request.item] ~= nil) == supported,
            "Unexpected refrigerated request item " .. request.item)
        assert((prototypes.entity[request.entity] ~= nil) == supported,
            "Unexpected refrigerated request entity " .. request.entity)

        if supported then
            assert(settings.startup["transport_drones_add_" .. supply.machine],
                "Missing supply family registration setting " .. supply.machine)
            assert(settings.startup["transport_drones_add_" .. request.entity],
                "Missing request family registration setting " .. request.entity)
            for _, quality in ipairs(active_qualities) do
                local supply_chest = supply.chests[quality.level]
                local request_stock = request.stock[quality.level]
                assert(prototypes.entity[supply_chest], "Missing refrigerated supply chest " .. supply_chest)
                assert(prototypes.entity[request_stock], "Missing refrigerated request stock " .. request_stock)
                assert(settings.startup["transport_drones_add_" .. supply_chest],
                    "Missing supply chest registration setting " .. supply_chest)
            end
        end
    end
end

local function start_refrigerated_test(surface)
    local cases = {}
    for tier = 1, transport_drones.tier_count do
        for _, quality in ipairs(active_qualities) do
            cases[#cases + 1] = {family = "supply", tier = tier, quality = quality}
            cases[#cases + 1] = {family = "request", tier = tier, quality = quality}
        end
    end
    -- Keep the same 55-depot burst in every profile, including Py profiles
    -- where only normal quality is active.
    local extra_count = math.max(25, 55 - #cases)
    for index = 1, extra_count do
        cases[#cases + 1] = {
            family = index % 2 == 0 and "supply" or "request",
            tier = (index - 1) % transport_drones.tier_count + 1,
            quality = active_qualities[(index - 1) % #active_qualities + 1],
        }
    end

    local last_x = 24 + #cases * 8
    for x = 24, last_x, 32 do
        surface.request_to_generate_chunks({x,0}, 1)
    end
    surface.force_generate_chunk_requests()
    local road_tiles = {}
    for x = 23, last_x + 1 do
        road_tiles[#road_tiles + 1] = {name = "transport-drone-road", position = {x,-2}}
    end
    surface.set_tiles(road_tiles, false, false, false, true)

    local records = {}
    local network_id
    local supply_count = 0
    local function build(name, position, quality)
        return assert(surface.create_entity{
            name = name, position = position, direction = defines.direction.north,
            quality = quality.name,
            force = "player", raise_built = true,
        }, "Failed to build refrigerated depot " .. name .. " (" .. quality.name .. ")")
    end
    local function add_cargo(family, tier, quality, position, depot, cargo, cargo_name)
        local inventory = cargo.get_inventory(defines.inventory.chest)
        assert(inventory.insert{name = "pycc-test-spoilable", count = 1} == 1,
            "Could not insert spoilable cargo into " .. cargo_name)
        local stack = inventory[1]
        assert(stack.valid_for_read and stack.name == "pycc-test-spoilable",
            "Test cargo missing from " .. cargo_name)
        assert(stack.spoil_tick and stack.spoil_tick > game.tick,
            "Test cargo has no spoil deadline in " .. cargo_name)

        local current_network = check_depot(family == "supply" and cargo or depot, depot.name)
        if network_id then
            assert(current_network == network_id, "Refrigerated depots joined different road networks")
        else
            network_id = current_network
        end
        if family == "supply" then supply_count = supply_count + 1 end
        records[#records + 1] = {
            family = family,
            tier = tier,
            quality_name = quality.name,
            quality_level = quality.level,
            position = {x = position.x, y = position.y},
            depot_entity_name = depot.name,
            depot_unit_number = depot.unit_number,
            cargo_name = cargo_name,
            cargo_unit_number = cargo.unit_number,
            item_name = "pycc-test-spoilable",
            slot = 1,
            baseline_spoil_tick = stack.spoil_tick,
        }

        -- In Py profiles, also put a real Py spoilable in each cargo chest.
        -- This verifies the upstream depot inventories preserve actual Py
        -- item freshness, not only the fixture's synthetic control item.
        local py_item = prototypes.item["acetaldehyde"]
        if py_item and py_item.get_spoil_ticks() > 0 then
            local py_stack = inventory[2]
            assert(py_stack and py_stack.set_stack{name = "acetaldehyde", count = 1},
                "Could not insert Py spoilable cargo into " .. cargo_name)
            local fresh_ticks = py_item.get_spoil_ticks()
            assert(fresh_ticks > 0, "Py spoilable item has no normal freshness: acetaldehyde")
            py_stack.spoil_tick = game.tick + fresh_ticks
            assert(py_stack.spoil_tick and py_stack.spoil_tick > game.tick,
                "Py cargo has no spoil deadline in " .. cargo_name)
            records[#records + 1] = {
                family = family,
                tier = tier,
                quality_name = quality.name,
                quality_level = quality.level,
                position = {x = position.x, y = position.y},
                depot_entity_name = depot.name,
                depot_unit_number = depot.unit_number,
                cargo_name = cargo_name,
                cargo_unit_number = cargo.unit_number,
                item_name = "acetaldehyde",
                slot = 2,
                baseline_spoil_tick = py_stack.spoil_tick,
            }
        end
    end

    for index, case in ipairs(cases) do
        local position = {x = 24 + index * 8, y = 0}
        if case.family == "supply" then
            local supply = transport_drones.supply[case.tier]
            local machine = build(supply.machine, position, case.quality)
            local cargo = one(surface, position, supply.chests[case.quality.level])
            add_cargo("supply", case.tier, case.quality, position,
                machine, cargo, supply.chests[case.quality.level])
        else
            local request = transport_drones.request[case.tier]
            local depot = build(request.entity, position, case.quality)
            local stock = one(surface, position, request.stock[case.quality.level])
            add_cargo("request", case.tier, case.quality, position,
                depot, stock, request.stock[case.quality.level])
        end
    end

    assert(#td("get_all_depots") == #cases,
        "Expected " .. #cases .. " refrigerated depots, got " .. #td("get_all_depots"))
    assert(td("get_network_item_supply", network_id, "pycc-test-spoilable") == supply_count,
        "Refrigerated supply cargo was not published")
    storage.seam.preservation = {
        surface_index = surface.index,
        due_tick = game.tick + 900,
        network_id = network_id,
        supply_count = supply_count,
        depot_count = #cases,
        records = records,
    }
    log("TD-SEAM refrigerated depot construction, all active qualities and burst registration PASS")
end

local function finish_refrigerated_test(preservation)
    local surface = game.get_surface(preservation.surface_index)
    assert(surface and surface.valid, "Refrigerated test surface disappeared")
    local results = {supply = {}, request = {}}
    for _, family in ipairs({"supply", "request"}) do
        for tier = 1, transport_drones.tier_count do
            results[family][tier] = {}
        end
    end

    for _, record in ipairs(preservation.records) do
        local cargo = one(surface, record.position, record.cargo_name)
        local depot = one(surface, record.position, record.depot_entity_name)
        assert(cargo.unit_number == record.cargo_unit_number,
            "Refrigerated cargo companion changed during the preservation run")
        assert(depot.unit_number == record.depot_unit_number,
            "Refrigerated depot entity changed during the preservation run")
        local stack = cargo.get_inventory(defines.inventory.chest)[record.slot]
        assert(stack.valid_for_read and stack.name == record.item_name,
            "Refrigerated cargo disappeared from " .. record.cargo_name .. " slot " .. record.slot)
        assert(stack.spoil_tick > record.baseline_spoil_tick,
            "Cargo was not preserved in " .. record.family .. " Mk" .. record.tier
                .. ": " .. record.item_name)
        if record.item_name == "pycc-test-spoilable" then
            results[record.family][record.tier][record.quality_level] = stack.spoil_tick
        end
    end

    for _, family in ipairs({"supply", "request"}) do
        for _, quality in ipairs(active_qualities) do
            assert(results[family][3][quality.level] > results[family][2][quality.level]
                and results[family][2][quality.level] > results[family][1][quality.level],
                "Refrigeration rates are not tiered correctly for " .. family .. " " .. quality.name)
        end
    end
    assert(#td("get_all_depots") == preservation.depot_count,
        "Refrigerated depots lost registration")
    assert(td("get_network_item_supply", preservation.network_id, "pycc-test-spoilable")
        == preservation.supply_count,
        "Refrigerated supply changed during preservation")

    local py_supply_count, py_request_count = 0, 0
    for _, record in ipairs(preservation.records) do
        if record.item_name == "acetaldehyde" then
            if record.family == "supply" then
                py_supply_count = py_supply_count + 1
            else
                py_request_count = py_request_count + 1
            end
        end
    end
    if script.active_mods["pyalternativeenergy"] then
        assert(py_supply_count > 0 and py_request_count > 0,
            "Real Py spoilable cargo was not tested in both depot families")
    end
    local py_cargo_count = py_supply_count + py_request_count
    log("TD-SEAM refrigerated cargo preservation across all active qualities and all tiers PASS")
    if py_cargo_count > 0 then
        log("TD-SEAM real Py spoilable cargo preserved in supply and request inventories PASS")
    end

    local removed_depots = {}
    for _, record in ipairs(preservation.records) do
        if not removed_depots[record.depot_unit_number] then
            removed_depots[record.depot_unit_number] = true
            local cargo = one(surface, record.position, record.cargo_name)
            local depot = one(surface, record.position, record.depot_entity_name)
            if record.family == "supply" then
                cargo.destroy{raise_destroy = true}
                assert(not cargo.valid and not depot.valid, "Supply depot companion was stranded")
            else
                depot.destroy{raise_destroy = true}
                assert(not depot.valid and not cargo.valid, "Request depot stock was stranded")
            end
        end
    end

    assert(#td("get_all_depots") == 0, "Refrigerated depot registration stranded after removal")
    assert(td("get_network_item_supply", preservation.network_id, "pycc-test-spoilable") == 0,
        "Refrigerated supply remained after removal")
    log("TD-SEAM refrigerated depot removal PASS")
end

local function verify()
    local s = storage.seam
    local surface = game.get_surface(s.surface_index)
    local chest1 = one(surface, {0,0}, chest_name)
    local chest2 = one(surface, {8,0}, chest_name)
    local machine1 = one(surface, {0,0}, machine_name)
    local machine2 = one(surface, {8,0}, machine_name)
    local request = one(surface, {16,0}, request_name)
    local stock = one(surface, {16,0}, stock_name)
    local req, sup1, sup2 = owned(request), owned(chest1), owned(chest2)
    assert(req.entity == request and req.stock == stock, "Request stock ownership mismatch")
    check_owned(req.declaration, "request-depot-declaration-chest", request.position)
    check_owned(req.drone, "request-depot-drone-chest", request.position)
    assert(sup1.entity == chest1 and sup1.assembler == machine1, "Machine-first pair ownership mismatch")
    assert(sup2.entity == chest2 and sup2.assembler == machine2, "Chest-first pair ownership mismatch")
    check_owned(sup1.condition, "supply-depot-condition-chest", chest1.position)
    check_owned(sup2.condition, "supply-depot-condition-chest", chest2.position)
    assert(#td("get_all_depots") == 3, "Expected exactly three registered depots")
    local network = check_depot(chest1, machine_name)
    assert(check_depot(chest2, machine_name) == network, "Chest-first depot on wrong network")
    assert(check_depot(request, request_name) == network, "Request depot on wrong network")
    assert(td("get_network_item_supply", network, "iron-plate") == 30, "Supply not published")
    assert(chest1.get_inventory(defines.inventory.chest).get_item_count("iron-plate") == 10)
    assert(chest2.get_inventory(defines.inventory.chest).get_item_count("iron-plate") == 20)
    assert(stock.get_inventory(defines.inventory.chest).get_item_count("copper-plate") == 7)
    return surface, chest1, chest2, machine1, machine2, request, stock, network, req, sup1, sup2
end

script.on_init(function()
    check_production_prototypes()
    for _, name in ipairs({machine_name, chest_name, request_name, stock_name}) do
        assert((prototypes.entity[name] ~= nil) == supported, "Unexpected depot prototype " .. name)
        if name ~= stock_name then
            assert((settings.startup["transport_drones_add_" .. name] ~= nil) == supported,
                "Unexpected registration setting " .. name)
        end
    end
    log("TD-SEAM init PASS: " .. (supported and "supported" or "inactive"))
    if not supported then return end
    local surface = game.create_surface("pycc-seam-world")
    surface.request_to_generate_chunks({0,0}, 2)
    surface.force_generate_chunk_requests()
    for _, e in pairs(surface.find_entities_filtered{area = {{-5,-5},{22,5}}}) do
        if e.valid then e.destroy() end
    end
    local tiles = {}
    for x = -5, 22 do
        for y = -5, 5 do
            tiles[#tiles+1] = {name = y == -2 and "transport-drone-road" or "grass-1", position = {x,y}}
        end
    end
    surface.set_tiles(tiles, false, false, false, true)
    local function build(name, pos)
        return assert(surface.create_entity{
            name = name, position = pos, direction = defines.direction.north,
            force = "player", raise_built = true,
        }, "Failed to build " .. name)
    end
    build(machine_name, {0,0})
    local chest1 = one(surface, {0,0}, chest_name)
    assert(chest1.insert{name="iron-plate",count=10} == 10)
    -- Blueprint-style two-ghost revival with the chest revived first.
    local machine_ghost = assert(surface.create_entity{
        name="entity-ghost", inner_name=machine_name, position={8,0},
        direction=defines.direction.north, force="player", expires=false,
    })
    local chest_ghost = assert(surface.create_entity{
        name="entity-ghost", inner_name=chest_name, position={8,0},
        direction=defines.direction.north, force="player", expires=false,
    })
    local _, chest2 = chest_ghost.revive{raise_revive=true}
    assert(chest2 and chest2.valid, "Chest-first revival failed")
    assert(not machine_ghost.valid, "Upstream did not adopt machine ghost")
    assert(chest2.insert{name="iron-plate",count=20} == 20)
    build(request_name, {16,0})
    assert(one(surface, {16,0}, stock_name).insert{name="copper-plate",count=7} == 7)
    storage.seam = {surface_index=surface.index, pending=true}
    verify()
    log("TD-SEAM construction, road attachment, update and chest-first revival PASS")
end)

script.on_load(function()
    log("TD-SEAM reload: " .. (supported and "supported" or "inactive"))
end)

-- Standalone native pull-delivery baseline. Observe actual inventories after
-- upstream's tick handler; no calls that move, replace or refresh cargo.
local transit_item = "pycc-test-spoilable"

local function start_transit_baseline()
    local surface = game.create_surface("pycc-transit-baseline")
    surface.request_to_generate_chunks({48, 0}, 3)
    surface.force_generate_chunk_requests()
    for _, entity in pairs(surface.find_entities_filtered{area = {{-6,-7},{104,7}}}) do
        if entity.valid then entity.destroy() end
    end
    local tiles = {}
    for x = -6, 103 do
        for y = -6, 6 do
            tiles[#tiles+1] = {name = y >= -4 and y <= -2
                and "transport-drone-road" or "grass-1", position = {x,y}}
        end
    end
    surface.set_tiles(tiles, false, false, false, true)
    local function build(name, position)
        return assert(surface.create_entity{
            name = name, position = position, direction = defines.direction.north,
            force = "player", raise_built = true,
        }, "Could not build transit baseline " .. name)
    end
    build("supply-depot-machine", {0,0})
    local source = one(surface, {0,0}, "supply-depot-chest")
    local request = build("request-depot-item", {96,0})
    local parts = owned(request)
    local destination = check_owned(parts.stock, "request-depot-stock-chest", request.position)
    local declaration = check_owned(parts.declaration, "request-depot-declaration-chest", request.position)
    local drones = check_owned(parts.drone, "request-depot-drone-chest", request.position)
    -- The public API canonicalizes the ordinary supply machine to its buildable item name.
    local network = check_depot(source, "supply-depot")
    assert(check_depot(request, "request-depot-item") == network, "Transit depots disconnected")
    local count = prototypes.item[transit_item].stack_size
    local source_inventory = source.get_inventory(defines.inventory.chest)
    assert(source_inventory.insert{name=transit_item, count=count} == count)
    local stack = source_inventory[1]
    local lifetime = prototypes.item[transit_item].get_spoil_ticks()
    stack.spoil_tick = game.tick + math.floor(lifetime * 0.8)
    local deadline = stack.spoil_tick
    assert(deadline > game.tick and deadline < game.tick + lifetime)
    assert(td("force_depot_update", source.unit_number), "Could not publish transit cargo")
    assert(td("get_network_item_supply", network, transit_item) == count, "Transit cargo not published")

    local sections = assert(declaration.get_logistic_sections(), "Missing declaration sections")
    local section = sections.get_section(1) or sections.add_section()
    section.set_slot(1, {value={type="item", name=transit_item, quality="normal", comparator="="},
        min=count, max=count})
    local filter = section.get_slot(1)
    assert(filter and filter.value and filter.value.name == transit_item and filter.min == count,
        "Native declaration did not retain request")
    local fuel = assert(prototypes.recipe["fuel-depots"], "Missing native fuel recipe").products[1].name
    request.set_fluid(1, {name=fuel, amount=5000, temperature=15})
    assert(request.get_fluid(1), "Could not fill requester fuel box")
    assert(drones.get_inventory(defines.inventory.chest).insert{name="transport-drone", count=1} == 1,
        "Could not stock the requester drone")

    storage.seam.transit = {
        surface_index=surface.index, source_unit=source.unit_number,
        destination_unit=destination.unit_number, request_unit=request.unit_number,
        started=game.tick, deadline=deadline, lifetime=lifetime, count=count,
    }
    log("TD-TRANSIT baseline setup: count=" .. count .. " deadline=" .. deadline
        .. " lifetime=" .. lifetime .. " tick=" .. game.tick)
end

local function observe_transit(state)
    -- Hidden companion prototypes need not support get_entity_by_unit_number.
    -- Resolve the same registered upstream-owned entities as the other seam tests.
    local source = remote.call("pycc-seam-observe", "companions", state.source_unit).entity
    local destination = remote.call("pycc-seam-observe", "companions", state.request_unit).stock
    assert(source and source.valid and source.unit_number == state.source_unit,
        "Transit source ownership changed")
    assert(destination and destination.valid and destination.unit_number == state.destination_unit,
        "Transit destination ownership changed")
    local supply = source.get_inventory(defines.inventory.chest)
    local stock = destination.get_inventory(defines.inventory.chest)
    local left = supply.get_item_count(transit_item)
    local delivered = stock.get_item_count(transit_item)
    if not state.pickup and left == 0 then
        assert(delivered == 0, "No observable transit interval")
        state.pickup = game.tick
        log("TD-TRANSIT pickup tick=" .. state.pickup)
    end
    if delivered > 0 then
        assert(state.pickup and left == 0 and delivered == state.count,
            "Baseline must deliver exactly the single cargo stack")
        local stack = stock[1]
        assert(stack.valid_for_read and stack.name == transit_item and stack.count == state.count)
        local elapsed = game.tick - state.pickup
        assert(elapsed >= 20, "Transit duration too short to distinguish spoilage semantics")
        local shift = stack.spoil_tick - state.deadline
        local mode = math.abs(shift) <= 2 and "normal"
            or math.abs(shift - elapsed) <= 2 and "frozen" or "other"
        log("TD-TRANSIT baseline delivery PASS: pickup=" .. state.pickup
            .. " arrival=" .. game.tick .. " elapsed=" .. elapsed
            .. " original_deadline=" .. state.deadline .. " arrival_deadline=" .. stack.spoil_tick
            .. " deadline_shift=" .. shift .. " mode=" .. mode
            .. " spoil_percent=" .. stack.spoil_percent)
        local selected = settings.startup["pycc-transport-drones-transit-spoilage"].value
        local expected = selected == "cold-chain" and "normal" or "frozen"
        assert(mode == expected, "Transit spoilage mode " .. selected .. " expected " .. expected .. ", measured " .. mode)
        log("TD-TRANSIT selected mode PASS: " .. selected)
        storage.seam.transit = nil
        return
    end
    if game.tick - state.started >= 12000 then
        local info = td("get_depot_info", state.request_unit)
        error("Native transit baseline timed out: supply=" .. left .. " delivered=" .. delivered
            .. " pickup=" .. tostring(state.pickup) .. " depot=" .. serpent.line(info)
            .. " remote=" .. serpent.line(remote.interfaces.transport_drones))
    end
end

script.on_event(defines.events.on_tick, function()
    if not supported or not storage.seam then return end

    if storage.seam.pending then
        local surface, chest1, chest2, machine1, machine2, request, stock, network, req, sup1, sup2 = verify()
        log("TD-SEAM populated reload and update PASS")
        request.destroy{raise_destroy=true}
        assert(not stock.valid, "Stock companion stranded")
        assert(not req.declaration.valid and not req.drone.valid, "Request companion stranded")
        assert(#surface.find_entities_filtered{name={
            "request-depot-declaration-chest","request-depot-drone-chest"}} == 0,
            "Extra request companion stranded")
        chest1.destroy{raise_destroy=true}
        chest2.destroy{raise_destroy=true}
        assert(not machine1.valid and not machine2.valid, "Supply machine stranded")
        assert(not sup1.condition.valid and not sup2.condition.valid, "Owned condition companion stranded")
        assert(#surface.find_entities_filtered{name="supply-depot-condition-chest"} == 0,
            "Supply condition companion stranded")
        assert(#td("get_all_depots") == 0, "Depot registration stranded")
        assert(td("get_network_item_supply", network, "iron-plate") == 0, "Network supply stranded")
        storage.seam.pending = false
        log("TD-SEAM removal PASS")
        start_refrigerated_test(surface)
        return
    end

    local preservation = storage.seam.preservation
    if preservation and game.tick >= preservation.due_tick then
        finish_refrigerated_test(preservation)
        storage.seam.preservation = nil
        -- The existing Py fixtures retain their previous workload; this
        -- baseline is required in the dedicated standalone drone profile.
        if not script.active_mods["pyalternativeenergy"] then
            start_transit_baseline()
        end
    elseif storage.seam.transit then
        observe_transit(storage.seam.transit)
    end
end)
