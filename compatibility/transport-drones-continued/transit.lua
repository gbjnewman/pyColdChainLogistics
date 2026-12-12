-- Optional runtime patch in Transport Drones' Lua state, verified against 2.1.14.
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

-- Advance once per handoff attempt, then retain the updated timestamp if
-- upstream carries any refused remainder onwards. Use native quality duration.
-- Expiry is deliberately a separate path: changing the reserved payload's
-- identity or consuming it must not be conflated with freshness-only updates.
local function advance(self, cargo)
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
            -- Contextual spoil triggers need engine semantics; do not ship this
            -- draft with an unverified substitution for those effects.
            assert(not proto.spoil_to_trigger_result,
                "pyColdChain: transit spoil-trigger handling not yet verified")
            remaining = remaining - until_expiry
            local result = proto.spoil_result
            if not result then
                -- No spoil result means all units are consumed by natural
                -- decay. Release the original reservation while the full
                -- original count/key are still present, then clear the payload.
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

function transit.install()
    if installed then return end
    assert(type(drone.process_pickup) == "function"
        and type(drone.hand_cargo_to) == "function"
        and type(drone.on_configuration_changed) == "function"
        and type(drone.get_all_drones) == "function",
        "Transport Drones 2.1.14 transit seam is incomplete")
    installed = true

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
            if advance(self, cargo) then return true end
        end
        local result = table.pack(handoff(self, depot, reserved, ...))
        if not self.held_item then self.pycc_transit = nil end
        return table.unpack(result, 1, result.n)
    end

    -- Existing saves may contain native-mode cargo or old metadata from a
    -- previous cold-chain session. A configuration change is a conservative
    -- observation boundary; never age across an unobserved configuration.
    local configuration_changed = drone.on_configuration_changed
    drone.on_configuration_changed = function(...)
        for _, active in pairs(drone.get_all_drones()) do
            active.pycc_transit = nil
        end
        return configuration_changed(...)
    end
    log("PYCC-TD transit wrappers installed: cold-chain")
end

return transit
