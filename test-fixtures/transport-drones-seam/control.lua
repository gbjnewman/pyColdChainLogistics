local supported = script.active_mods["Transport_Drones_Continued_Fixed"] == "2.1.14"
local transport_drones = require("__pyColdChainLogistics__/shared/transport-drones")
local depot_lifecycle = require("lifecycle")
local machine_name, chest_name = "pycc-seam-supply-machine", "pycc-seam-supply-chest"
local request_name, stock_name = "pycc-seam-request", "pycc-seam-request-stock"
local active_qualities = {}
local loaded_from_save = false
local session_first_tick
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
    assert((settings.startup["pycc-transport-drones-transit-spoilage"] ~= nil) == supported,
        "Transit spoilage setting visibility does not match supported dependency")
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

local function finish_refrigerated_test(preservation, keep_depots)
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
        if preservation.reload_verified then
            local rate = ({5, 10, 20})[record.tier]
            local elapsed = game.tick - preservation.saved_tick
            local expected = elapsed - (math.floor(game.tick / rate)
                - math.floor(preservation.saved_tick / rate))
            local actual = stack.spoil_tick - record.saved_spoil_tick
            -- The scheduler may have an uncredited interval at either
            -- observation. The existing configured maximum refresh gap
            -- bounds the difference between these two intervals.
            local tolerance = settings.global["fridge-max-refresh-gap"].value + 2
            assert(actual > 0 and math.abs(actual - expected) <= tolerance,
                "Incorrect post-reload preservation: " .. record.cargo_name
                    .. " actual=" .. actual .. " expected=" .. expected
                    .. " tolerance=" .. tolerance)
        end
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

    if keep_depots then return end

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

-- Test the real persisted companion graph and cargo, without introducing
-- a production observer or inspecting another mod's private storage.
local function depot_snapshot(preservation, capture)
    local surface = assert(game.get_surface(preservation.surface_index))
    assert(#td("get_all_depots") == preservation.depot_count,
        "Depot count changed across the save boundary")
    for _, record in ipairs(preservation.records) do
        local cargo = one(surface, record.position, record.cargo_name)
        local depot = one(surface, record.position, record.depot_entity_name)
        assert(cargo.unit_number == record.cargo_unit_number
            and depot.unit_number == record.depot_unit_number,
            "Refrigerated depot or cargo companion was replaced")
        assert(depot.quality.name == record.quality_name, "Depot quality changed")
        local parts = owned(record.family == "supply" and cargo or depot)
        local companions
        if record.family == "supply" then
            assert(parts.entity == cargo and parts.assembler == depot,
                "Refrigerated supply ownership mismatch")
            companions = {condition = parts.condition}
            assert(parts.condition and parts.condition.valid, "Missing supply condition companion")
        else
            assert(parts.entity == depot and parts.stock == cargo,
                "Refrigerated request ownership mismatch")
            companions = {declaration = parts.declaration, drone = parts.drone}
            assert(parts.declaration and parts.declaration.valid
                and parts.drone and parts.drone.valid, "Missing request companion")
        end
        local info = assert(td("get_depot_info",
            record.family == "supply" and cargo.unit_number or depot.unit_number))
        assert(info.connected and info.network_id == preservation.network_id,
            "Refrigerated depot lost its road network")
        local stack = cargo.get_inventory(defines.inventory.chest)[record.slot]
        assert(stack.valid_for_read and stack.name == record.item_name,
            "Refrigerated cargo missing at save boundary")
        if capture then
            record.saved_spoil_tick = stack.spoil_tick
            record.saved_count = stack.count
            record.saved_quality = stack.quality.name
            record.saved_cargo_quality = cargo.quality.name
            record.saved_companions = {}
            for name, entity in pairs(companions) do
                record.saved_companions[name] = entity.unit_number
            end
        else
            assert(stack.count == record.saved_count
                and stack.quality.name == record.saved_quality
                and cargo.quality.name == record.saved_cargo_quality,
                "Refrigerated cargo quantity or quality changed on reload")
            for name, entity in pairs(companions) do
                assert(entity.unit_number == record.saved_companions[name],
                    "Refrigerated depot companion was replaced on reload: " .. name)
            end
            -- A scheduler visit on the first resumed tick may account for
            -- elapsed preservation not yet credited at the saved tick.
            -- It cannot undo existing preservation or credit more than
            -- one configured refresh interval in this bounded fixture.
            local advance = stack.spoil_tick - record.saved_spoil_tick
            assert(advance >= 0
                and advance <= settings.global["fridge-max-refresh-gap"].value + 2,
                "Unexpected freshness change at depot reload: " .. record.cargo_name)
        end
    end
    assert(td("get_network_item_supply", preservation.network_id, "pycc-test-spoilable")
        == preservation.supply_count, "Refrigerated network supply changed across save boundary")
end

local function depot_save_test_enabled()
    local setting = settings.startup["pycc-seam-depot-save-test"]
    return setting and setting.value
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
    -- The player scenario owns its generated world and registrations.
    -- The ordinary benchmark fixture remains unchanged in its own profile.
    if settings.startup["pycc-seam-player-scenario"].value then
        log("TD-SEAM isolated player scenario profile")
        return
    end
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
    loaded_from_save = true
    log("TD-SEAM reload: " .. (supported and "supported" or "inactive"))
end)

-- Standalone native pull-delivery cases. The fixture observes the real
-- upstream payload and destination inventory, without moving cargo itself.
local transit_item = "pycc-test-spoilable"
local mode_setting = "pycc-transport-drones-transit-spoilage"

local function start_transit_case(case)
    local distance = case.distance or 96
    local surface = game.create_surface("pycc-transit-" .. case.label)
    for x = 0, distance, 32 do
        surface.request_to_generate_chunks({x, 0}, 1)
    end
    surface.force_generate_chunk_requests()
    for _, entity in pairs(surface.find_entities_filtered{area = {{-6,-7},{distance + 8,7}}}) do
        if entity.valid then entity.destroy() end
    end
    local tiles = {}
    for x = -6, distance + 7 do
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
        }, "Could not build transit case " .. case.label .. ": " .. name)
    end
    local variant = transport_drones.supply[case.tier]
    local machine = build(variant and variant.machine or "supply-depot-machine", {0,0})
    local source = one(surface, {0,0}, variant and variant.chests[0] or "supply-depot-chest")
    local request_variant = transport_drones.request[case.destination_tier]
    local request = build(request_variant and request_variant.entity or "request-depot-item", {distance,0})
    local parts = owned(request)
    local destination = check_owned(parts.stock,
        request_variant and request_variant.stock[0] or "request-depot-stock-chest", request.position)
    local declaration = check_owned(parts.declaration, "request-depot-declaration-chest", request.position)
    local drones = check_owned(parts.drone, "request-depot-drone-chest", request.position)
    local network = check_depot(source, variant and machine.name or "supply-depot")
    assert(check_depot(request, request.name) == network, "Transit depots disconnected")
    local item = case.item or transit_item
    local quality = case.quality or "normal"
    local proto = assert(prototypes.item[item])
    local count = case.count or proto.stack_size
    local source_inventory = source.get_inventory(defines.inventory.chest)
    assert(source_inventory.insert{name=item, count=count, quality=quality} == count)
    local stack = source_inventory[1]
    local lifetime = proto.get_spoil_ticks(quality)
    stack.spoil_tick = game.tick + (case.remaining or math.floor(lifetime * 0.8))
    local deadline = stack.spoil_tick
    assert(deadline > game.tick and deadline < game.tick + lifetime)
    assert(td("force_depot_update", source.unit_number), "Could not publish transit cargo")
    if quality == "normal" then
        assert(td("get_network_item_supply", network, item) == count, "Transit cargo not published")
    end

    local function declare(chest, name, amount)
        local sections = assert(chest.get_logistic_sections(), "Missing declaration sections")
        local section = sections.get_section(1) or sections.add_section()
        section.set_slot(1, {value={type="item", name=name, quality=quality, comparator="="},
            min=amount, max=amount})
        local filter = section.get_slot(1)
        assert(filter and filter.value and filter.value.name == name and filter.min == amount,
            "Native declaration did not retain request")
    end
    declare(declaration, item, count)
    local redirects
    if case.reroute then
        redirects = {}
        for i, x in ipairs({64, 32}) do
            local alternate = build("request-depot-item", {x,0})
            local alternate_parts = owned(alternate)
            assert(check_depot(alternate, "request-depot-item") == network,
                "Alternate requester disconnected")
            declare(alternate_parts.declaration, item, count)
            assert(td("force_depot_update", alternate.unit_number))
            redirects[i] = alternate.unit_number
        end
    end
    local gate
    if case.circuit_gate then
        local supply_gate = case.circuit_gate == "supply"
        local owner = supply_gate and source or request
        local condition_entity = supply_gate and owned(source).condition or declaration
        local behavior = assert(condition_entity.get_or_create_control_behavior())
        behavior.circuit_condition = {
            first_signal={type="virtual",name="signal-A"},comparator=">",constant=0}
        behavior.circuit_condition_enabled = true
        gate = assert(surface.create_entity{name="constant-combinator",
            position={owner.position.x,4},force="player"})
        local red = defines.wire_connector_id.circuit_red
        assert(owner.get_wire_connector(red,true).connect_to(gate.get_wire_connector(red,true)))
        local combinator = assert(gate.get_or_create_control_behavior())
        local section = combinator.get_section(1) or combinator.add_section()
        section.set_slot(1,{value={type="virtual",name="signal-A",quality="normal",comparator="="},min=1})
        combinator.enabled = false
    end

    local fuel = assert(prototypes.recipe["fuel-depots"], "Missing native fuel recipe").products[1].name
    request.set_fluid(1, {name=fuel, amount=5000, temperature=15})
    assert(request.get_fluid(1), "Could not fill requester fuel box")
    assert(drones.get_inventory(defines.inventory.chest).insert{name="transport-drone", count=1} == 1,
        "Could not stock the requester drone")

    log("TD-TRANSIT setup " .. case.label .. ": count=" .. count .. " deadline=" .. deadline
        .. " lifetime=" .. lifetime .. " tick=" .. game.tick)
    return {
        label=case.label, tier=case.tier, item=item, quality=quality,
        result=case.result, consumed=case.consumed, multiplier=case.multiplier,
        context=case.context, world_result=case.world_result, trigger_count=case.trigger_count,
        world_unit=case.world_unit, surface_index=surface.index,
        reroute=case.reroute, redirects=redirects,
        parked_hold=case.parked_hold,
        source_unit=source.unit_number, destination_unit=destination.unit_number,
        request_unit=request.unit_number, network_id=network,
        source_tier=case.tier or 0, source_tier_after=case.source_tier_after,
        source_tier_change_done=false,
        started=game.tick, deadline=deadline, initial_deadline=deadline,
        lifetime=lifetime, count=count, distance=distance,
        py_transit_case=case.py_transit_case,
        expect_source_unpreserved=case.expect_source_unpreserved,
        expected_source_rate=case.expected_source_rate,
        save_snapshot=case.save_snapshot,
        destination_tier=case.destination_tier,
        circuit_gate=case.circuit_gate,gate=gate,
    }
end

-- The fixture occupies actual stock slots after pickup, not the upstream
-- acceptance function. Keep the ordinary requester's physical capacity as
-- the only cause of refusal. Count fixture stock separately from drone cargo.
local function occupy_stock(inv, item, quality, leave, count)
    assert(inv.is_empty(), "Fixture cannot occupy nonempty stock")
    local filler = "copper-plate"
    local seed = count - leave
    if leave > 0 then
        assert(inv[1].set_stack{name=item, count=seed, quality=quality})
    end
    local first = leave > 0 and 2 or 1
    local size = prototypes.item[filler].stack_size
    for i = first, #inv do
        assert(inv[i].set_stack{name=filler, count=size})
    end
    assert(inv.get_insertable_count{name=item, quality=quality} == leave,
        "Fixture stock capacity mismatch")
    return leave > 0 and seed or 0
end

local function ledger(unit)
    local rows = remote.call("pycc-seam-observe", "reservations", unit)
    local sum = 0
    for _, count in pairs(rows) do
        assert(type(count) == "number" and count >= 0,
            "Invalid native reservation row: " .. serpent.line(rows))
        sum = sum + count
    end
    return sum
end

local function observe_reroute(state, stock, cargo, left)
    local first = state.redirects[1]
    local second = state.redirects[2]
    local inv1 = remote.call("pycc-seam-observe", "companions", first).stock.get_inventory(defines.inventory.chest)
    local inv2 = remote.call("pycc-seam-observe", "companions", second).stock.get_inventory(defines.inventory.chest)
    local filter = {name=state.item, quality=state.quality}
    local final_filter = {name=state.result or state.item, quality=state.quality}
    local home = stock.get_item_count(filter) - state.home_seed
    local delivered1 = inv1.get_item_count(final_filter) - (state.first_seed or 0)
    local delivered2 = inv2.get_item_count(final_filter)
    local carried = cargo and cargo.count or 0
    local claim1, claim2 = ledger(first), ledger(second)
    assert(left == 0 and home >= 0 and delivered1 >= 0 and delivered2 >= 0,
        "Invalid cargo accounting: " .. state.label)
    assert(home + delivered1 + delivered2 + carried == state.count,
        "Cargo lost/duplicated: " .. state.label .. " home=" .. home
            .. " first=" .. delivered1 .. " second=" .. delivered2 .. " carried=" .. carried)
    if cargo then
        assert(cargo.index == state.drone_index, "Cargo changed drone")
        assert(cargo.quality == state.quality, "Cargo quality changed")
        if cargo.target == first then
            assert(claim1 == carried and claim2 == 0 and cargo.reserved_key,
                "Reroute to first depot has wrong reservation")
            if not state.first_seen then
                state.first_seen = game.tick
                assert(home == state.home_leave, "Home accepted wrong amount")
                -- First alternate advertised demand while empty. Occupy it
                -- only once the actual reroute has reserved its cargo.
                if state.reroute == "two-partial" then
                    state.first_seed = occupy_stock(inv1, state.item, state.quality,
                        math.floor(carried / 2), state.count)
                    state.first_leave = math.floor(carried / 2)
                end
                log("TD-REROUTE reserved first: " .. state.label .. " count=" .. carried)
            end
        elseif cargo.target == second then
            assert(state.first_seen and claim1 == 0 and claim2 == carried and cargo.reserved_key,
                "Reservation was not moved from first depot to second")
            assert(delivered1 == state.first_leave, "First alternate accepted wrong amount")
            state.second_seen = game.tick
        else
            assert(claim1 == 0 and claim2 == 0, "Reservation before redirect")
        end
        if state.multiplier > 0 and cargo.transit and cargo.name == state.item then
            local elapsed = cargo.transit.tick - state.pickup
            local expected = 1 - (state.deadline - state.pickup) / state.lifetime
                + elapsed / (state.lifetime * state.multiplier)
            assert(math.abs(cargo.spoil_percent - expected) * state.lifetime <= 2,
                "Refused remainder lost or double-counted ageing")
        end
    else
        assert(state.first_seen and claim1 == 0 and claim2 == 0,
            "Delivery completed without clearing inbound reservations")
        if state.reroute == "two-partial" then
            assert(state.second_seen and home == state.home_leave
                and delivered1 == state.first_leave and delivered2 > 0,
                "Did not exercise both partial handoffs")
        else
            assert(home == state.home_leave and delivered1 == state.count - home and delivered2 == 0,
                "Unexpected final cargo distribution")
        end
        if not state.result then
            local last = state.reroute == "two-partial" and inv2 or inv1
            local stack = last[1]
            assert(stack.valid_for_read and stack.name == state.item and stack.quality.name == state.quality)
            local elapsed = game.tick - state.pickup
            local shift = state.multiplier == 0 and elapsed or elapsed * (1 - 1 / state.multiplier)
            assert(math.abs(stack.spoil_tick - state.deadline - shift) <= 2,
                "Final rerouted cargo freshness differs from full elapsed transit")
        else
            assert(game.tick >= state.deadline and delivered1 == state.count,
                "Reserved cargo did not transform in transit")
        end
        local surface = assert(game.get_surface(state.surface_index))
        assert(surface.count_entities_filtered{type="item-entity"} == 0,
            "Reroute unexpectedly spilled cargo")
        log("TD-REROUTE PASS: " .. state.label .. " home=" .. home
            .. " first=" .. delivered1 .. " second=" .. delivered2 .. " ledger=0")
        return true
    end
    if game.tick - state.started >= 12000 then
        error("Native reroute timed out: " .. state.label .. " cargo=" .. serpent.line(cargo)
            .. " claim1=" .. claim1 .. " claim2=" .. claim2)
    end
    return false
end

local function verify_inflight_reload(state, cargo)
    local snapshot = storage.seam.inflight_snapshot
    if not (state.save_snapshot and snapshot and not snapshot.verified
        and loaded_from_save and session_first_tick
        and session_first_tick >= snapshot.saved_tick) then
        return
    end
    assert(game.tick <= snapshot.saved_tick + 2,
        "In-flight save test did not resume at the saved tick")
    assert(cargo and cargo.index == snapshot.drone_index
        and cargo.name == snapshot.item and cargo.count == snapshot.count
        and cargo.quality == snapshot.quality,
        "In-flight drone payload was not restored exactly")
    local mode = settings.startup[mode_setting].value
    if snapshot.origin_mode == "cold-chain" and mode == "cold-chain" then
        assert(cargo.transit and cargo.transit.tick == snapshot.transit_tick
            and cargo.transit.rate == snapshot.transit_rate
            and cargo.transit.item == snapshot.transit_item,
            "Cold-chain transit provenance did not survive save/load")
        assert(math.abs(cargo.spoil_percent - snapshot.spoil_percent) * snapshot.lifetime <= 2,
            "Cold-chain cargo freshness changed during same-mode save/load")
    elseif snapshot.origin_mode == "cold-chain" and mode == "native" then
        assert(not cargo.transit, "Cold-chain metadata survived transition to native mode")
        local expected = snapshot.spoil_percent
            + (snapshot.saved_tick - snapshot.transit_tick)
                / (snapshot.lifetime * snapshot.transit_rate)
        assert(math.abs(cargo.spoil_percent - expected) * snapshot.lifetime <= 2,
            "Cold-chain ageing was not finalized at the native-mode boundary")
    elseif snapshot.origin_mode == "native" and mode == "cold-chain" then
        assert(not cargo.transit, "Native in-flight cargo received retroactive cold-chain metadata")
        assert(math.abs(cargo.spoil_percent - snapshot.spoil_percent) * snapshot.lifetime <= 2,
            "Native in-flight cargo was retroactively aged on cold-chain enable")
    else
        error("Unsupported in-flight mode transition: " .. snapshot.origin_mode .. " -> " .. mode)
    end
    state.transition_mode = mode
    state.transition_tick = snapshot.saved_tick
    snapshot.verified = true
    log("TD-INFLIGHT RELOAD PASS: " .. snapshot.origin_mode .. " -> " .. mode
        .. " drone=" .. cargo.index .. " tick=" .. game.tick)
end

-- Replace the source depot only after the real upstream drone has picked up
-- its payload. A depot tier is changed by mining/rebuilding, not by mutating
-- the prototype or faking a new entity name. The in-flight batch must retain
-- the scalar rate captured at pickup even though its original source vanishes.
local function replace_supply_tier_after_pickup(state, source, cargo)
    local old_tier, new_tier = state.source_tier, state.source_tier_after
    assert(old_tier and old_tier > 0 and new_tier and new_tier > 0 and old_tier ~= new_tier,
        "Invalid source tier transition: " .. state.label)
    assert(source and source.valid and source.unit_number == state.source_unit,
        "Source depot changed before the in-flight tier test: " .. state.label)
    assert(cargo and cargo.name == state.item and cargo.count == state.count,
        "Drone was not carrying the expected payload at source tier change: " .. state.label)

    local surface = source.surface
    local companions = owned(source)
    local machine = assert(companions.assembler and companions.assembler.valid
        and companions.assembler, "Supply assembler missing before tier change")
    local old_variant = transport_drones.supply[old_tier]
    assert(machine.name == old_variant.machine and source.name == old_variant.chests[0],
        "Observed source depot does not match its recorded tier: " .. state.label)
    local position = {x=machine.position.x,y=machine.position.y}
    assert(companions.entity == source and companions.condition and companions.condition.valid,
        "Supply companion ownership invalid before tier change")
    assert(source.get_inventory(defines.inventory.chest).is_empty(),
        "Source depot still contains cargo after pickup")

    local old_unit = source.unit_number
    local returned = game.create_inventory(1)
    assert(source.mine{inventory=returned,raise_destroyed=true},
        "Could not mine source depot after pickup: " .. state.label)
    assert(not source.valid and not machine.valid and not companions.condition.valid,
        "Mining source depot left an owned entity behind: " .. state.label)
    assert(not td("get_depot_info",old_unit),
        "Mined source depot remained registered: " .. state.label)
    assert(returned.get_item_count(transport_drones.supply[old_tier].item) == 1,
        "Mining returned the wrong source-tier item: " .. state.label)

    local replacement_variant = transport_drones.supply[new_tier]
    local ghost = assert(surface.create_entity{
        name="entity-ghost",inner_name=replacement_variant.machine,
        position=position,direction=defines.direction.north,force="player",expires=false,
    }, "Could not create replacement source ghost: " .. state.label)
    local _, replacement = ghost.revive{raise_revive=true}
    assert(replacement and replacement.valid and replacement.name == replacement_variant.machine,
        "Could not revive replacement source tier: " .. state.label)
    local replacement_chest = one(surface,position,replacement_variant.chests[0])
    local replacement_parts = owned(replacement_chest)
    assert(replacement_parts.assembler == replacement
        and replacement_parts.entity == replacement_chest
        and replacement_parts.condition and replacement_parts.condition.valid,
        "Replacement source companion ownership is invalid: " .. state.label)
    assert(replacement_chest.get_inventory(defines.inventory.chest).is_empty(),
        "Replacement source unexpectedly inherited cargo: " .. state.label)
    local network = check_depot(replacement_chest,replacement.name)
    assert(network == state.network_id,
        "Replacement source did not rejoin the original road network: " .. state.label)
    returned.destroy()

    state.source_unit = replacement_chest.unit_number
    state.source_tier = new_tier
    state.source_tier_change_done = true
    state.source_tier_change_tick = game.tick

    local still_held = remote.call("pycc-seam-observe","cargo_for_request",state.request_unit)
    assert(still_held and still_held.name == state.item and still_held.count == state.count
        and still_held.quality == state.quality,
        "Changing source tier lost or altered the in-flight payload: " .. state.label)
    if settings.startup[mode_setting].value == "cold-chain" then
        local expected_rate = ({5,10,20})[old_tier]
        assert(still_held.transit and still_held.transit.item == state.item
            and still_held.transit.rate == expected_rate
            and math.abs(still_held.transit.tick - state.pickup) <= 2,
            "Source tier change rewrote captured transit provenance: " .. state.label
                .. " cargo=" .. serpent.line(still_held))
    else
        assert(not still_held.transit,
            "Native mode acquired cold-chain provenance during source tier change: " .. state.label)
    end
    log("TD-TRANSIT source tier change PASS: " .. state.label
        .. " mk" .. old_tier .. " -> mk" .. new_tier
        .. " captured_rate=" .. tostring(still_held.transit and still_held.transit.rate or "native"))
end

local function observe_transit(state)
    local source = remote.call("pycc-seam-observe", "companions", state.source_unit).entity
    local destination = remote.call("pycc-seam-observe", "companions", state.request_unit).stock
    assert(source and source.valid and source.unit_number == state.source_unit,
        "Transit source ownership changed")
    assert(destination and destination.valid and destination.unit_number == state.destination_unit,
        "Transit destination ownership changed")
    local supply = source.get_inventory(defines.inventory.chest)
    local stock = destination.get_inventory(defines.inventory.chest)
    local left = supply.get_item_count{name=state.item, quality=state.quality}
    local total = stock.get_item_count()
    local cargo = remote.call("pycc-seam-observe", "cargo_for_request", state.request_unit)
    verify_inflight_reload(state, cargo)

    if state.circuit_gate and not state.gate_open then
        assert(left == state.count and total == 0 and not cargo,
            "Disabled circuit permitted cargo movement: " .. state.label)
        if game.tick - state.started >= 300 then
            assert(ledger(state.request_unit) == 0,
                "Disabled circuit retained a reservation: " .. state.label)
        end
        state.deadline = supply[1].spoil_tick
        if game.tick - state.started >= 900 then
            state.gate.get_or_create_control_behavior().enabled = true
            state.gate_open = true
            log("TD-CIRCUIT blocked PASS: " .. state.label)
        end
        return false
    end

    if state.arrival then
        assert(left == 0 and not cargo and ledger(state.request_unit) == 0,
            "Delivered cargo was re-reserved or picked up: " .. state.label)
        local stack = stock[1]
        assert(total == state.count and stack.valid_for_read and stack.name == state.item
            and stack.count == state.count and stack.quality.name == state.quality,
            "Destination storage changed delivered quantity or quality: " .. state.label)
        if game.tick - state.arrival < 3600 then return false end
        local rate = ({5, 10, 20})[state.destination_tier] or 1
        local expected = game.tick - state.arrival
            - (math.floor(game.tick / rate) - math.floor(state.arrival / rate))
        local shift = stack.spoil_tick - state.arrival_deadline
        local tolerance = rate == 1 and 0
            or settings.global["fridge-max-refresh-gap"].value + 2
        assert(math.abs(shift - expected) <= tolerance,
            "Wrong destination storage rate: " .. state.label
                .. " shift=" .. shift .. " expected=" .. expected)
        log("TD-LIFECYCLE destination PASS: " .. state.label .. " storage_rate=" .. rate
            .. " shift=" .. shift .. " expected=" .. expected)
        return true
    end

    if not state.pickup then
        if left > 0 then
            assert(left == state.count, "Unexpected split pickup: " .. state.label)
            -- Refrigeration may extend the source deadline before pickup.
            -- Use the last observed actual stack deadline, not the setup value.
            state.deadline = supply[1].spoil_tick
        else
            assert(total == 0 and cargo and cargo.name == state.item
                and cargo.count == state.count and cargo.quality == state.quality,
                "Cargo vanished without the expected native pickup: " .. state.label)
            state.pickup = game.tick
            state.save_origin_mode = settings.startup[mode_setting].value
            local serialized_deadline = game.tick + (1 - cargo.spoil_percent) * state.lifetime
            assert(math.abs(serialized_deadline - state.deadline) <= 2,
                "Upstream serialized the wrong pickup freshness: " .. state.label)
            if state.py_transit_case then
                local mode = settings.startup[mode_setting].value
                if mode == "cold-chain" then
                    assert(cargo.transit and cargo.transit.item == state.item
                        and cargo.transit.rate == state.expected_source_rate
                        and math.abs(cargo.transit.tick - state.pickup) <= 2,
                        "Py cargo did not capture its actual source tier at pickup: "
                            .. state.label .. " cargo=" .. serpent.line(cargo))
                else
                    assert(not cargo.transit,
                        "Native Py cargo acquired cold-chain transit metadata: " .. state.label)
                end
                if state.expect_source_unpreserved then
                    assert(math.abs(state.deadline - state.initial_deadline) <= 2,
                        "Excluded Py cargo was preserved in its source depot: " .. state.label
                            .. " initial=" .. state.initial_deadline
                            .. " pickup=" .. state.deadline)
                end
                if state.py_transit_case and state.result then
                    assert(state.deadline > state.pickup,
                        "Py cargo transformed before drone pickup: " .. state.label)
                end
            end
            log("TD-TRANSIT pickup " .. state.label .. " tick=" .. state.pickup
                .. " deadline=" .. state.deadline .. " quality=" .. state.quality)
            if state.reroute then
                state.drone_index = cargo.index
                state.home_leave = state.reroute == "two-partial" and math.floor(state.count / 2) or 0
                state.home_seed = occupy_stock(stock, state.item, state.quality, state.home_leave, state.count)
                state.first_seed = 0
            end
            if state.parked_hold then
                assert(cargo.transit and cargo.transit.item == state.item
                    and cargo.transit.rate == state.multiplier
                    and math.abs(cargo.transit.tick - state.pickup) <= 2,
                    "Parked-hold case did not capture pickup-time transit metadata")
                occupy_stock(stock, state.item, state.quality, 0, state.count)
                state.park_stock_count = stock.get_item_count()
                state.park_filler_count = stock.get_item_count{name="copper-plate"}
                state.drone_index = cargo.index
                assert(state.park_filler_count == state.park_stock_count
                    and state.park_stock_count > 0,
                    "Parked-hold fixture did not fill the request stock")
                log("TD-TRANSIT parked hold stock filled: " .. state.label
                    .. " items=" .. state.park_stock_count)
            end
        end
    end

    if state.source_tier_after and state.pickup and not state.source_tier_change_done then
        replace_supply_tier_after_pickup(state,source,cargo)
        return false
    end

    if state.parked_hold and state.pickup and not state.park_released then
        assert(state.park_stock_count and stock.get_item_count() == state.park_stock_count
            and stock.get_item_count{name="copper-plate"} == state.park_filler_count
            and stock.get_item_count{name=state.item,quality=state.quality} == 0,
            "Parked-hold destination stock changed before release: " .. state.label)
        assert(left == 0 and cargo and cargo.index == state.drone_index
            and cargo.name == state.item and cargo.count == state.count
            and cargo.quality == state.quality,
            "Drone payload changed during parked hold: " .. state.label
                .. " cargo=" .. serpent.line(cargo))
        assert(cargo.transit and cargo.transit.item == state.item
            and cargo.transit.rate == state.multiplier,
            "Parked hold lost pickup-time preservation provenance: " .. state.label)
        local initial_progress = 1 - (state.deadline - state.pickup) / state.lifetime
        local expected_progress = initial_progress
            + (cargo.transit.tick - state.pickup) / (state.lifetime * state.multiplier)
        assert(math.abs(cargo.spoil_percent - expected_progress) * state.lifetime <= 2,
            "Parked hold freshness does not match the last accounted transit tick: " .. state.label)
        assert(cargo.target == nil or cargo.target == state.request_unit,
            "Parked-hold drone was routed to an unexpected depot: " .. state.label
                .. " cargo=" .. serpent.line(cargo))
        local reserved = ledger(state.request_unit)
        assert(reserved == 0 or reserved == state.count,
            "Parked hold has a partial inbound reservation: " .. state.label
                .. " reserved=" .. reserved)
        assert((cargo.reserved_key and reserved == state.count)
            or (not cargo.reserved_key and reserved == 0),
            "Parked-hold cargo reservation key and depot ledger disagree: " .. state.label
                .. " cargo=" .. serpent.line(cargo) .. " reserved=" .. reserved)
        if cargo.transit.tick > state.pickup then
            local position = assert(cargo.position,
                "Parked-hold observer could not read the drone position: " .. state.label)
            local at_request = math.abs(position.x - state.distance) <= 4
                and position.y >= -5 and position.y <= 1
            if not at_request then
                if game.tick % 600 == 0 then
                    log("TD-TRANSIT parked hold waiting at request: " .. state.label
                        .. " position=" .. serpent.line(position)
                        .. " target=" .. tostring(cargo.target)
                        .. " reserved=" .. reserved)
                end
                return false
            end
            if not state.park_candidate_position then
                state.park_candidate_position = position
                state.park_candidate_since = game.tick
            elseif math.abs(position.x - state.park_candidate_position.x) > 0.25
                or math.abs(position.y - state.park_candidate_position.y) > 0.25 then
                state.park_candidate_position = position
                state.park_candidate_since = game.tick
            elseif not state.park_started and game.tick - state.park_candidate_since >= 120 then
                state.park_started = game.tick
                state.park_position = position
                log("TD-TRANSIT parked hold confirmed: " .. state.label
                    .. " position=" .. serpent.line(position))
            end
            if state.park_started then
                assert(math.abs(position.x - state.park_position.x) <= 0.25
                    and math.abs(position.y - state.park_position.y) <= 0.25,
                    "Drone moved after entering parked hold: " .. state.label
                        .. " position=" .. serpent.line(position))
                if game.tick - state.park_started >= state.parked_hold then
                    stock.clear()
                    assert(stock.is_empty(), "Parked-hold stock could not be cleared")
                    state.park_released = true
                    state.park_release_tick = game.tick
                    log("TD-TRANSIT parked hold released: " .. state.label
                        .. " parked_ticks=" .. (state.park_release_tick - state.park_started))
                end
            end
        end
        return false
    end

    if state.save_snapshot and state.pickup and cargo and not state.save_requested
        and game.tick - state.pickup >= 200 then
        local transit = cargo.transit
        if state.save_origin_mode == "cold-chain" then
            assert(transit and transit.item == state.item and transit.rate == 10
                and math.abs(transit.tick - state.pickup) <= 2,
                "Cold-chain save snapshot lacks its pickup provenance: "
                    .. serpent.line({transit=transit, pickup=state.pickup, item=state.item}))
        else
            assert(not transit, "Native save snapshot unexpectedly has cold-chain metadata")
        end
        storage.seam.inflight_snapshot = {
            origin_mode = state.save_origin_mode,
            saved_tick = game.tick,
            pickup_tick = state.pickup,
            deadline = state.deadline,
            lifetime = state.lifetime,
            item = state.item,
            count = state.count,
            quality = state.quality,
            drone_index = cargo.index,
            spoil_percent = cargo.spoil_percent,
            transit_tick = transit and transit.tick,
            transit_rate = transit and transit.rate,
            transit_item = transit and transit.item,
        }
        state.save_requested = true
        game.server_save("pycc-td-inflight-" .. state.save_origin_mode)
        log("TD-INFLIGHT SAVE REQUESTED: mode=" .. state.save_origin_mode
            .. " pickup=" .. state.pickup .. " saved=" .. game.tick
            .. " drone=" .. cargo.index)
    end

    if state.reroute and state.pickup then
        return observe_reroute(state, stock, cargo, left)
    end

    if state.pickup and (total > 0 or (state.consumed and not cargo)) then
        assert(left == 0 and not cargo, "Payload still on drone after delivery: " .. state.label)
        if state.source_tier_after then
            assert(state.source_tier_change_done and state.source_tier == state.source_tier_after,
                "Source tier was not changed after pickup: " .. state.label)
        end
        local elapsed = game.tick - state.pickup
        assert(elapsed >= 20, "Transit duration too short to distinguish spoilage semantics")
        local expected_name = state.result or state.item
        if state.consumed then
            assert(total == 0 and game.tick >= state.deadline,
                "Cargo was not completely consumed by natural expiry")
            if state.context then
                local surface = assert(game.get_surface(state.surface_index))
                local events = 0
                for _, event in ipairs(storage.seam.context_events or {}) do
                    if event.surface == surface.index then
                        -- The AI completion callback can run after the
                        -- fixture's on_tick sample. Handoff must therefore
                        -- have occurred in this one-tick observation window.
                        assert(event.tick >= game.tick - 1 and event.tick <= game.tick
                            and event.tick >= state.deadline and event.position
                            and event.position.x >= 90 and event.position.x <= 100
                            and event.position.y >= -4 and event.position.y <= 1,
                            "Contextual effect occurred outside the handoff: " .. serpent.line(event))
                        events = events + 1
                    end
                end
                assert(events == (state.trigger_count or 0),
                    "Contextual transit effect count: " .. state.label .. " got " .. events)
                local count = 0
                for _, entity in pairs(surface.find_entities_filtered{type="item-entity"}) do
                    if entity.valid and entity.stack.valid_for_read then
                        assert(state.world_result and entity.stack.name == state.world_result
                            and entity.stack.quality.name == state.quality,
                            "Unexpected residual ground cargo: " .. state.label)
                        count = count + entity.stack.count
                    end
                end
                assert(count == (state.world_result and state.count or 0),
                    "Contextual spoil result lost or duplicated: " .. state.label .. " count=" .. count)
                if state.world_unit then
                    assert(surface.count_entities_filtered{name=state.world_unit,
                        area={{90,-8},{104,8}}} > 0, "Native egg did not hatch at handoff")
                end
                log("TD-CONTEXT journey PASS: " .. state.label .. " effects=" .. events
                    .. " residual=" .. count)
            end
        else
            assert(total == state.count
                and stock.get_item_count{name=expected_name, quality=state.quality} == state.count,
                "Wrong delivered item, quality or count: " .. state.label
                    .. " stock=" .. serpent.line(stock.get_contents()))
            local stack = stock[1]
            assert(stack.valid_for_read and stack.name == expected_name and stack.count == state.count)
            if state.result then
                assert(game.tick >= state.deadline, "Cargo transformed before expiry: " .. state.label)
                local result_lifetime = prototypes.item[expected_name].get_spoil_ticks(state.quality)
                if result_lifetime > 0 then
                    assert(math.abs(stack.spoil_tick - (state.deadline + result_lifetime)) <= 2,
                        "Spoil-result ageing lost the residual transit interval: " .. state.label)
                end
                if state.py_transit_case then
                    log("TD-TRANSIT Py cargo transformation PASS: " .. state.label
                        .. " mode=" .. state.save_origin_mode
                        .. " result=" .. expected_name
                        .. " pickup=" .. state.pickup .. " arrival=" .. game.tick
                        .. " expiry_deadline=" .. state.deadline)
                end
            else
                local expected_shift
                if state.transition_mode == "native"
                    and state.save_origin_mode == "cold-chain" then
                    local cold_elapsed = state.transition_tick - state.pickup
                    expected_shift = cold_elapsed * (1 - 1 / state.multiplier)
                        + game.tick - state.transition_tick
                elseif state.transition_mode == "cold-chain"
                    and state.save_origin_mode == "native" then
                    expected_shift = elapsed
                else
                    expected_shift = state.multiplier == 0 and elapsed
                        or elapsed * (1 - 1 / state.multiplier)
                end
                local shift = stack.spoil_tick - state.deadline
                assert(math.abs(shift - expected_shift) <= 2,
                    "Wrong transit rate: " .. state.label .. " shift=" .. shift
                        .. " expected=" .. expected_shift)
                log("TD-TRANSIT baseline delivery PASS: case=" .. state.label .. " pickup=" .. state.pickup
                    .. " arrival=" .. game.tick .. " elapsed=" .. elapsed
                    .. " original_deadline=" .. state.deadline .. " arrival_deadline=" .. stack.spoil_tick
                    .. " deadline_shift=" .. shift .. " spoil_percent=" .. stack.spoil_percent)
                if state.parked_hold then
                    assert(state.park_released and state.park_started
                        and game.tick - state.park_started >= state.parked_hold,
                        "Parked-hold delivery completed without the full hold: " .. state.label)
                    log("TD-TRANSIT parked hold PASS: " .. state.label
                        .. " parked_ticks=" .. (state.park_release_tick - state.park_started)
                        .. " total_elapsed=" .. elapsed .. " rate=" .. state.multiplier
                        .. " deadline_shift=" .. shift .. " expected=" .. expected_shift)
                end
                if state.py_transit_case then
                    local effective_rate = state.multiplier == 0 and "native"
                        or tostring(state.multiplier)
                    log("TD-TRANSIT Py cargo case PASS: " .. state.label
                        .. " mode=" .. state.save_origin_mode
                        .. " effective_rate=" .. effective_rate
                        .. " elapsed=" .. elapsed .. " shift=" .. shift
                        .. " expected=" .. expected_shift)
                end
            end
        end
        log("TD-TRANSIT case PASS: " .. state.label)
        if state.circuit_gate then
            assert(state.gate_open and ledger(state.request_unit) == 0,
                "Circuit-enabled delivery did not release reservation")
            log("TD-CIRCUIT resumed delivery PASS: " .. state.label)
        end
        if state.destination_tier ~= nil then
            state.arrival = game.tick
            state.arrival_deadline = stock[1].spoil_tick
            return false
        end
        if state.save_snapshot then
            assert(storage.seam.inflight_snapshot and storage.seam.inflight_snapshot.verified,
                "In-flight save was not reloaded and verified")
            log("TD-INFLIGHT DELIVERY PASS: " .. state.save_origin_mode
                .. " -> " .. tostring(state.transition_mode or state.save_origin_mode))
        end
        return true
    end
    local timeout = state.save_snapshot and 30000
        or state.parked_hold and state.parked_hold + 12000
        or 12000
    if game.tick - state.started >= timeout then
        local info = td("get_depot_info", state.request_unit)
        error("Native transit case timed out: " .. state.label .. " supply=" .. left .. " stock=" .. total
            .. " pickup=" .. tostring(state.pickup) .. " depot=" .. serpent.line(info)
            .. " cargo=" .. serpent.line(cargo))
    end
    return false
end

local function check_engine_expiry()
    -- Check the actual 2.1.25 engine contract for the mathematical simple
    -- spoil-result path, including freshness and quality of the next item.
    local inv = game.create_inventory(1)
    local stack = inv[1]
    assert(stack.set_stack{name="pycc-transit-chain-start", count=10, quality="rare"})
    stack.spoil_tick = game.tick - 1
    assert(stack.valid_for_read and stack.name == "pycc-transit-chain-next"
        and stack.count == 10 and stack.quality.name == "rare",
        "Native spoil-result contract changed")
    assert(stack.spoil_percent <= 1 / prototypes.item[stack.name].get_spoil_ticks("rare"),
        "Native spoil result was not fresh")
    assert(stack.set_stack{name="pycc-transit-vanishing", count=10})
    stack.spoil_tick = game.tick - 1
    assert(not stack.valid_for_read, "Native no-result spoil contract changed")
    inv.destroy()
    log("TD-TRANSIT native expiry contract PASS")
end

-- Measure the engine context and stack-result contract directly on the
-- actual Factorio surface. No synthetic invocation of trigger handlers.
script.on_event(defines.events.on_script_trigger_effect, function(event)
    if event.effect_id ~= "pycc-transit-context" then return end
    local records = storage.seam.context_events
    if not records then return end
    local entity = event.source_entity
    local target = event.target_entity
    records[#records+1] = {
        tick=game.tick, surface=event.surface_index,
        source=entity and entity.valid and entity.name or nil,
        target=target and target.valid and target.name or nil,
        position=event.source_position,
    }
end)

local function check_context_expiry()
    local surface = game.create_surface("pycc-context-engine")
    surface.request_to_generate_chunks({0,0}, 1)
    surface.force_generate_chunk_requests()
    for _, entity in pairs(surface.find_entities_filtered{area={{-8,-8},{8,8}}}) do
        if entity.valid then entity.destroy() end
    end
    local tiles = {}
    for x=-8,8 do for y=-8,8 do
        tiles[#tiles+1] = {name="grass-1", position={x,y}}
    end end
    surface.set_tiles(tiles, false, false, false, true)
    storage.seam.context_events = {}
    local function expire(name, count, pos, quality)
        local entity = assert(surface.create_entity{name="item-on-ground",
            position=pos, stack={name=name,count=count,quality=quality or "normal"}})
        assert(entity.stack.valid_for_read and entity.stack.count == count)
        entity.stack.spoil_tick = game.tick - 1
        return entity
    end
    local item = expire("pycc-transit-trigger", 10, {0,0}, "rare")
    assert(#storage.seam.context_events == 4,
        "Ground-stack expiry failed to execute native script triggers: " .. serpent.line(storage.seam.context_events))
    assert(item.valid and item.stack.valid_for_read and item.stack.name == "iron-plate"
        and item.stack.count == 10 and item.stack.quality.name == "rare",
        "Contextual ground spoil result differs from native stack contract")
    item.destroy()
    local consumed = expire("pycc-transit-trigger-consumed", 10, {2,0})
    assert(#storage.seam.context_events == 8, "No-result contextual effect count changed")
    assert(not consumed.valid or not consumed.stack.valid_for_read,
        "No-result contextual item survived expiry")
    if consumed.valid then consumed.destroy() end
    for i, event in ipairs(storage.seam.context_events) do
        -- The no-result item entity is already gone when its trigger runs.
        -- Its position and surface must still be supplied by the engine.
        assert(event.surface == surface.index and event.position
            and event.position.x == (i <= 4 and 0 or 2) and event.position.y == 0,
            "Native context missing surface/position: " .. serpent.line(event))
        if i <= 4 then
            assert(event.source == "item-on-ground", "Native result context lost its live source")
        else
            assert(not event.source, "Consumed source unexpectedly survived native expiry")
        end
    end
    local egg = prototypes.item["biter-egg"]
    assert(egg and egg.spoil_to_trigger_result, "Missing real Space Age biter-egg trigger")
    local before = surface.count_entities_filtered{type="unit", area={{-8,-8},{8,8}}}
    local hatched = expire("biter-egg", 1, {4,0})
    local after = surface.count_entities_filtered{type="unit", area={{-8,-8},{8,8}}}
    assert(after > before, "Actual biter egg did not hatch from ground-stack expiry")
    assert(not hatched.valid or not hatched.stack.valid_for_read, "Hatched egg survived expiry")
    log("TD-CONTEXT engine PASS: script effects=8, preserved result/quality, consumed item, hatched egg; events="
        .. serpent.line(storage.seam.context_events))
    storage.seam.context_events = nil
end

local function start_py_transit_tests()
    local cold = settings.startup[mode_setting].value == "cold-chain"
    local biological = {
        {name="acetaldehyde", tier=1, rate=5},
        {name="petri-dish-bacteria", tier=2, rate=10},
        {name="agar", tier=3, rate=20},
    }
    local natural = {
        {name="redhot-coke", result="coke"},
        {name="time-crystal", result="time-crystal"},
        {name="charged-auog", result="auog"},
        {name="charged-dingrit", result="dingrits"},
    }
    local nuclear_names = {}
    for name, proto in pairs(prototypes.item) do
        local subgroup = proto.subgroup
        if subgroup and subgroup.name == "py-nuclear" then
            local lifetime = proto.get_spoil_ticks("normal")
            if lifetime and lifetime > 0 then
                assert(not proto.spoil_to_trigger_result,
                    "Py nuclear transit needs a contextual spoil case: " .. name)
                local result = proto.spoil_result
                assert(result and prototypes.item[result.name],
                    "Py nuclear spoil result is missing: " .. name)
                nuclear_names[#nuclear_names + 1] = name
            end
        end
    end
    table.sort(nuclear_names)
    assert(#nuclear_names == 21,
        "Expected all 21 spoilable Py nuclear items in transit, found " .. #nuclear_names)

    local cases = {}
    local source_rates = {[1]=5, [2]=10, [3]=20}
    local function add_case(category, name, tier, effective_rate, expect_source_unpreserved, expected_result, remaining)
        local proto = assert(prototypes.item[name], "Missing Py transit item " .. name)
        local lifetime = proto.get_spoil_ticks("normal")
        assert(lifetime and lifetime > 0, "Py transit item is not spoilable: " .. name)
        if expected_result then
            assert(not proto.spoil_to_trigger_result,
                "Py transformation needs a contextual transit case: " .. name)
            local result = proto.spoil_result
            assert(result and result.name == expected_result,
                "Unexpected Py spoil result: " .. name)
        end
        local source_rate = assert(source_rates[tier], "Invalid Py transit source tier")
        local transform_in_transit = cold and expected_result ~= nil
        cases[#cases + 1] = {
            label = "py-" .. category .. "-" .. name .. "-mk" .. tier,
            tier = tier,
            item = name,
            result = transform_in_transit and expected_result or nil,
            count = 1,
            quality = "normal",
            -- In cold-chain mode, excluded cargo has 600 ticks remaining at
            -- setup. The observed 293–321 tick dispatch plus 380-tick route
            -- makes it transform after pickup but before delivery. Native
            -- mode retains upstream behaviour and checks the unexpired timer.
            remaining = transform_in_transit and remaining or math.floor(lifetime * 0.95),
            distance = 24,
            multiplier = cold and effective_rate or 0,
            py_transit_case = true,
            expect_source_unpreserved = expect_source_unpreserved,
            expected_source_rate = source_rate,
        }
    end

    for _, item in ipairs(biological) do
        add_case("biological", item.name, item.tier, item.rate, false)
    end
    for _, item in ipairs(natural) do
        add_case("natural", item.name, 3, 1, true, item.result, 600)
    end
    for _, name in ipairs(nuclear_names) do
        local result = assert(prototypes.item[name].spoil_result,
            "Missing Py nuclear spoil result: " .. name).name
        add_case("nuclear", name, 3, 1, true, result, 600)
    end

    local pending = {}
    for _, case in ipairs(cases) do
        pending[#pending + 1] = start_transit_case(case)
    end
    storage.seam.py_transit_summary = {
        mode = settings.startup[mode_setting].value,
        biological = #biological,
        nuclear = #nuclear_names,
        natural = #natural,
    }
    storage.seam.transit = pending
    log("TD-TRANSIT Py cargo setup: mode=" .. storage.seam.py_transit_summary.mode
        .. " biological=" .. #biological
        .. " nuclear=" .. #nuclear_names .. " natural=" .. #natural)
end

local function start_transit_tests()
    local cold = settings.startup[mode_setting].value == "cold-chain"
    local save_test = settings.startup["pycc-seam-inflight-save-test"]
    if save_test and save_test.value then
        local case = {
            label = "inflight-save", tier = 2, multiplier = cold and 10 or 0,
            quality = "rare", distance = 96, save_snapshot = true,
        }
        storage.seam.transit = {start_transit_case(case)}
        return
    end
    local cases = {
        {label="ordinary", tier=0, multiplier=cold and 1 or 0},
        {label="refused-reroute", tier=0, multiplier=cold and 1 or 0, reroute="refused"},
        {label="ordinary-to-mk3", tier=0, destination_tier=3, multiplier=cold and 1 or 0},
        {label="mk1-to-mk3", tier=1, destination_tier=3, multiplier=cold and 5 or 0},
        {label="mk3-to-ordinary", tier=3, destination_tier=0, multiplier=cold and 20 or 0},
        {label="source-tier-upgrade-after-pickup", tier=1, source_tier_after=3,
            multiplier=cold and 5 or 0},
        {label="source-tier-downgrade-after-pickup", tier=3, source_tier_after=1,
            multiplier=cold and 20 or 0},
        {label="circuit-supply-ordinary", tier=0, multiplier=cold and 1 or 0, circuit_gate="supply"},
        {label="circuit-supply-mk2", tier=2, multiplier=cold and 10 or 0, circuit_gate="supply"},
        {label="circuit-request-ordinary", tier=0, multiplier=cold and 1 or 0, circuit_gate="request"},
        {label="circuit-request-mk2", tier=0, destination_tier=2, multiplier=cold and 1 or 0, circuit_gate="request"},
    }
    if cold then
        cases[#cases+1] = {label="partial-reroute", tier=2, multiplier=10,
            reroute="two-partial", quality="rare"}
        cases[#cases+1] = {label="parked-hold", tier=1, multiplier=5,
            item="pycc-test-spoilable", remaining=30000, parked_hold=18000}
        cases[#cases+1] = {label="reserved-expiry", tier=0, multiplier=1,
            reroute="refused", remaining=2600, result="iron-plate"}
        check_engine_expiry()
        if script.active_mods["space-age"] then check_context_expiry() end
        for tier, multiplier in ipairs({5, 10, 20}) do
            cases[#cases+1] = {label="mk" .. tier, tier=tier, multiplier=multiplier}
        end
        cases[#cases+1] = {label="rare-mk2", tier=2, multiplier=10, quality="rare"}
        cases[#cases+1] = {label="expiry", tier=0, remaining=1500, result="iron-plate"}
        cases[#cases+1] = {label="spoil-chain", tier=0, remaining=1500,
            item="pycc-transit-chain-start", result="pycc-transit-chain-next"}
        cases[#cases+1] = {label="consumed", tier=0, remaining=1500,
            item="pycc-transit-vanishing", consumed=true}
        if script.active_mods["space-age"] then
            storage.seam.context_events = {}
            cases[#cases+1] = {label="context-result", tier=0, remaining=1500,
                item="pycc-transit-trigger", count=10, quality="rare",
                consumed=true, context=true, world_result="iron-plate", trigger_count=4}
            cases[#cases+1] = {label="context-consumed", tier=0, remaining=1500,
                item="pycc-transit-trigger-consumed", count=10,
                consumed=true, context=true, trigger_count=4}
            cases[#cases+1] = {label="biter-egg", tier=0, remaining=1500,
                item="biter-egg", count=1, consumed=true, context=true, world_unit="big-biter"}
        end
    end
    local pending = {}
    for _, case in ipairs(cases) do pending[#pending+1] = start_transit_case(case) end
    storage.seam.transit = pending
    storage.seam.depot_lifecycle = depot_lifecycle.start()
    depot_lifecycle.check_death()
    storage.seam.robot_lifecycle = depot_lifecycle.start_robots()
    storage.seam.configuration_lifecycle = depot_lifecycle.start_configuration()
end

script.on_event(defines.events.on_robot_built_entity, function(event)
    if storage.seam then depot_lifecycle.robot_built(storage.seam.robot_lifecycle,event) end
end)

script.on_event(defines.events.on_robot_pre_mined, function(event)
    if storage.seam then depot_lifecycle.robot_pre_mined(storage.seam.robot_lifecycle,event) end
end)

script.on_event(defines.events.on_robot_mined_entity, function(event)
    if storage.seam then depot_lifecycle.robot_mined(storage.seam.robot_lifecycle,event) end
end)

script.on_event(defines.events.on_robot_mined, function(event)
    if storage.seam then depot_lifecycle.robot_product(storage.seam.robot_lifecycle,event) end
end)

script.on_event(defines.events.on_tick, function()
    if not session_first_tick then session_first_tick = game.tick end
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
        if settings.startup["pycc-seam-inflight-save-test"]
            and settings.startup["pycc-seam-inflight-save-test"].value then
            start_transit_tests()
        else
            start_refrigerated_test(surface)
        end
        return
    end

    if storage.seam.configuration_lifecycle
        and depot_lifecycle.observe_configuration(storage.seam.configuration_lifecycle) then
        storage.seam.configuration_lifecycle = nil
    end

    if storage.seam.robot_lifecycle
        and depot_lifecycle.observe_robots(storage.seam.robot_lifecycle) then
        storage.seam.robot_lifecycle = nil
    end

    if storage.seam.depot_lifecycle
        and depot_lifecycle.observe(storage.seam.depot_lifecycle) then
        storage.seam.depot_lifecycle = nil
    end

    local preservation = storage.seam.preservation
    if preservation and depot_save_test_enabled() then
        if not preservation.saved_tick and game.tick >= preservation.due_tick then
            finish_refrigerated_test(preservation, true)
            depot_snapshot(preservation, true)
            preservation.saved_tick = game.tick
            game.server_save("pycc-td-depot-" .. settings.startup[mode_setting].value)
            log("TD-DEPOT SAVE REQUESTED: mode=" .. settings.startup[mode_setting].value
                .. " tick=" .. game.tick .. " depots=" .. preservation.depot_count)
        elseif preservation.saved_tick and not preservation.reload_verified
            and loaded_from_save and session_first_tick > preservation.saved_tick then
            assert(game.tick == preservation.saved_tick + 1,
                "Depot fixture did not resume immediately after the saved tick")
            depot_snapshot(preservation, false)
            preservation.reload_verified = true
            preservation.due_tick = game.tick + 7200
            log("TD-DEPOT RELOAD PASS: mode=" .. settings.startup[mode_setting].value
                .. " depots=" .. preservation.depot_count)
        elseif preservation.reload_verified and game.tick >= preservation.due_tick then
            -- Recheck identities and contents at the end of the observation
            -- interval. Freshness is checked against the saved baseline in
            -- finish_refrigerated_test, not against the first-tick bound.
            finish_refrigerated_test(preservation)
            storage.seam.preservation = nil
            log("TD-DEPOT PRESERVATION PASS: mode=" .. settings.startup[mode_setting].value)
        end
        return
    end

    if preservation and game.tick >= preservation.due_tick then
        finish_refrigerated_test(preservation)
        storage.seam.preservation = nil
        -- Run real Py cargo through the upstream drone route after the
        -- depot-storage baseline; standalone profiles retain the broader suite.
        if script.active_mods["pyalternativeenergy"] then
            start_py_transit_tests()
        else
            start_transit_tests()
        end
    elseif storage.seam.transit then
        local pending = storage.seam.transit
        for i = #pending, 1, -1 do
            if observe_transit(pending[i]) then table.remove(pending, i) end
        end
        if #pending == 0 then
            local summary = storage.seam.py_transit_summary
            if summary then
                log("TD-TRANSIT Py cargo matrix PASS: mode=" .. summary.mode
                    .. " biological=" .. summary.biological
                    .. " nuclear=" .. summary.nuclear
                    .. " natural=" .. summary.natural)
                storage.seam.py_transit_summary = nil
            end
            log("TD-TRANSIT selected mode PASS: " .. settings.startup[mode_setting].value)
            storage.seam.transit = nil
        end
    end
end)
