-- Optional runtime patch in Transport Drones' Lua state, verified against 2.1.14 and 2.1.15.
-- Store only scalar cargo metadata on the upstream drone record. No tick handler,
-- duplicate inventory, second scheduler or separate registry of in-flight cargo.
local transport = require("__pyColdChainLogistics__/shared/transport-drones")
local thermal = require("__pyColdChainLogistics__/shared/thermal")
local eligible = require("__pyColdChainLogistics__/script/preservation-eligibility")
local upstream = "__Transport_Drones_Continued_Fixed__/"
local drone = require(upstream .. "script/transport_drone")

local multiplier_by_source = {}
for _, quality in ipairs(transport.qualities) do
    multiplier_by_source[transport.source_supply_chest_name(quality.level)] = 1
    for tier = 1, transport.tier_count do
        multiplier_by_source[transport.supply[tier].chests[quality.level]] = thermal.tiers[tier].rate
    end
end

local function multiplier_for(name, proto, rate)
    return eligible(name, proto) and rate or 1
end

-- Retire the original payload while its reservation key/count still describe
-- it. Used by decay without a result and by world-context spoil effects.
local function consume(self)
    self:clear_reservations()
    self.held_item = nil
    self.held_count = nil
    self.held_quality = nil
    self.held_spoil_percent = nil
    self.held_temperature = nil
    self.items_reserved_key = nil
    self.refused_by = nil
    self.hold_alerted = nil
    self.pycc_transit = nil
    self:update_sticker()
    return true
end

-- A contextual trigger needs an actual world position and stack. Let Factorio
-- execute its own effects, including quality, stack rounding, and mod events.
-- Materialize only on expiry, at the drone's current handoff location. World
-- effects and any resulting physical items belong there, not in a virtual
-- request inventory. Never re-serialize the output of arbitrary script effects.
local function expire_context(self, depot, name, proto, quality)
    local entity = self.entity
    if not (entity and entity.valid) then entity = depot.entity end
    local surface, position = entity.surface, entity.position
    local remaining = self.held_count
    local stacks = {}
    -- Stage all original units before retiring the payload, so a failed
    -- placement does not consume the reservation or leave partial world cargo.
    while remaining > 0 do
        local count = math.min(remaining, proto.stack_size)
        local ground = surface.create_entity{
            name = "item-on-ground", position = position,
            stack = {name = name, count = count, quality = quality},
        }
        if not ground then
            for _, stack in ipairs(stacks) do
                if stack.valid then stack.destroy() end
            end
            error("pyColdChain: could not materialize contextual spoilage at a drone handoff")
        end
        stacks[#stacks + 1] = ground
        remaining = remaining - count
    end

    -- Trigger handlers may run synchronously. Remove virtual ownership before
    -- invoking any effects, so the cargo cannot be recovered or delivered twice.
    consume(self)
    for _, ground in ipairs(stacks) do
        if ground.valid and ground.stack.valid_for_read then
            ground.stack.spoil_tick = game.tick - 1
        end
    end
    return true
end

-- Advance once per handoff attempt, then retain the updated timestamp if
-- upstream carries any refused remainder onwards. Use native quality duration.
-- Expiry is deliberately a separate path: changing the reserved payload's
-- identity or consuming it must not be conflated with freshness-only updates.
local function advance(self, depot, cargo)
    local item = prototypes.item[self.held_item]
    local quality = self.held_quality or "normal"
    local lifetime = item and item.get_spoil_ticks(quality) or 0
    if lifetime <= 0 then
        self.pycc_transit = nil
        return
    end
    local elapsed = game.tick - cargo.tick
    assert(elapsed >= 0, "pyColdChain: transit clock moved backwards")
    local progress = (self.held_spoil_percent or 0)
        + elapsed / (lifetime * multiplier_for(self.held_item, item, cargo.rate))
    if progress >= 1 then
        -- Ordinary item transformations are one-for-one. Preserve the existing
        -- reservation key: native hand_cargo_to accounts for accepted units
        -- under that key, even when the cargo itself now has another name.
        -- The expiry path is refined against native engine tests before release.
        local remaining = elapsed
        local name = self.held_item
        local initial = self.held_spoil_percent or 0
        local seen = {}
        while true do
            local proto = assert(prototypes.item[name], "Missing transit spoil prototype")
            local ticks = proto.get_spoil_ticks(quality)
            if ticks == 0 then
                self.held_item = name
                self.held_spoil_percent = nil
                self.pycc_transit = nil
                return
            end
            local duration = ticks * multiplier_for(name, proto, cargo.rate)
            local until_expiry = duration * (1 - initial)
            if remaining < until_expiry then
                self.held_item = name
                self.held_spoil_percent = initial + remaining / duration
                break
            end
            -- Cyclic spoil chains (e.g. Py transformations) may traverse the
            -- same prototypes repeatedly. Skip complete, already-seen cycles
            -- rather than performing work proportional to the trip duration.
            if initial == 0 and seen[name] then
                local period = seen[name] - remaining
                if period > 0 then remaining = remaining % period end
                if remaining < until_expiry then
                    self.held_item = name
                    self.held_spoil_percent = remaining / duration
                    break
                end
            end
            if initial == 0 then seen[name] = remaining end
            if proto.spoil_to_trigger_result then
                return expire_context(self, depot, name, proto, quality)
            end
            remaining = remaining - until_expiry
            local result = proto.spoil_result
            if not result then
                -- No spoil result means all units are consumed by natural
                -- decay. Release the original reservation while the full
                -- original count/key are still present, then clear the payload.
                return consume(self)
            end
            name = result.name
            initial = 0
        end
    else
        self.held_spoil_percent = progress
    end
    cargo.tick = game.tick
    cargo.item = self.held_item
end

local installed = false
local transit = {}

function transit.install(mode)
    if installed then return end
    assert(mode == "native" or mode == "cold-chain",
        "pyColdChain: invalid Transport Drones transit mode " .. tostring(mode))
    assert(type(drone.process_pickup) == "function"
        and type(drone.hand_cargo_to) == "function"
        and type(drone.on_configuration_changed) == "function"
        and type(drone.get_all_drones) == "function",
        "Transport Drones transit seam is incomplete")
    installed = true

    if mode == "cold-chain" then
        local pickup = drone.process_pickup
        drone.process_pickup = function(self, ...)
            local source = self.supply_depot
            local entity = source and source.entity
            local rate = entity and entity.valid and multiplier_by_source[entity.name]
            local already_loaded = self.held_item ~= nil
            local result = table.pack(pickup(self, ...))
            if not already_loaded and self.held_item then
                self.pycc_transit = nil
                local proto = rate and prototypes.item[self.held_item]
                if proto and proto.get_spoil_ticks(self.held_quality or "normal") > 0 then
                    self.pycc_transit = {tick = game.tick, rate = rate, item = self.held_item}
                end
            end
            return table.unpack(result, 1, result.n)
        end

        local handoff = drone.hand_cargo_to
        drone.hand_cargo_to = function(self, depot, reserved, ...)
            local cargo = self.pycc_transit
            if cargo and cargo.item == self.held_item then
                if advance(self, depot, cargo) then return true end
            end
            local result = table.pack(handoff(self, depot, reserved, ...))
            if not self.held_item then self.pycc_transit = nil end
            return table.unpack(result, 1, result.n)
        end
    end

    -- A startup-mode change is a precise observation boundary. If cargo was
    -- picked up in cold-chain mode, account for that interval exactly once
    -- before changing behaviour. Cold-chain -> native finalizes elapsed
    -- preservation then lets upstream freeze the remainder. Native -> cold-
    -- chain has no pickup provenance, so existing cargo remains native until
    -- delivery; only later pickups receive cold-chain metadata. When the mode
    -- remains cold-chain, rebase the timestamp and retain its provenance.
    local configuration_changed = drone.on_configuration_changed
    drone.on_configuration_changed = function(...)
        local rebased, cleared = 0, 0
        for _, active in pairs(drone.get_all_drones()) do
            local cargo = active.pycc_transit
            if cargo then
                if active.held_item and cargo.item == active.held_item
                    and active.entity and active.entity.valid then
                    advance(active, active.target_depot, cargo)
                    rebased = rebased + 1
                else
                    active.pycc_transit = nil
                    cleared = cleared + 1
                end
                if mode == "native" and active.pycc_transit then
                    active.pycc_transit = nil
                    cleared = cleared + 1
                end
            end
        end
        log("PYCC-TD transit configuration boundary: mode=" .. mode
            .. " rebased=" .. rebased .. " cleared=" .. cleared)
        return configuration_changed(...)
    end

    if mode == "cold-chain" then
        log("PYCC-TD transit wrappers installed: cold-chain")
    else
        log("PYCC-TD transit transition hook installed: native")
    end
end

return transit
