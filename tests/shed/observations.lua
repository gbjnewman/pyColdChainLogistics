-- Exercise the packaged pass with actual native stack transfers. Each scan
-- is 60 ticks apart and offers 48 ticks of credit at 5 degrees.
local Preservation = require("__pyColdChainLogistics__.runtime.preservation")
local M = {}

function M.tick(t)
    if t == 1 then
        local inv = game.create_inventory(2)
        assert(inv[1].set_stack{name = "agar", count = 4})
        inv[1].spoil_percent = 0.5
        storage.sample = {inventory = inv, timers = {agar = {normal = inv[1].prototype.get_spoil_ticks("normal")}}}
    end
    local run = storage.sample
    if not run or (t - 1) % 60 ~= 0 then return end
    local inv = run.inventory
    local function scan()
        local deadline
        deadline, run.observations = Preservation.apply(inv, 48, game.tick, run.timers, run.observations)
        return deadline
    end
    local a, b = inv[1], inv[2]
    if t == 1 then
        run.expiry = a.spoil_tick
        assert(scan() == run.expiry and a.spoil_tick == run.expiry)
    elseif t == 61 then
        assert(b.transfer_stack(a))
        assert(scan() == run.expiry and b.spoil_tick == run.expiry, "Moved stack gained credit")
    elseif t == 121 then
        a.transfer_stack(b, 1)
        assert(a.count == 1 and b.count == 3)
        assert(scan() == run.expiry and a.spoil_tick == run.expiry and b.spoil_tick > run.expiry,
            "Only the remainder of a split should get credit")
    elseif t == 181 then
        -- Merge with the same expiry, so the count alone reveals the addition.
        local expiry = b.spoil_tick
        a.spoil_tick = expiry
        assert(b.transfer_stack(a) and b.count == 4)
        b.spoil_tick = expiry
        assert(scan() == expiry and b.spoil_tick == expiry, "Larger stack gained credit")
    elseif t == 241 then
        b.spoil_tick = run.expiry
        assert(scan() == run.expiry and b.spoil_tick == run.expiry, "Changed expiry gained credit")
    elseif t == 301 then
        -- Replacement with identical visible fields cannot be distinguished.
        b.clear()
        assert(b.set_stack{name = "agar", count = 4})
        b.spoil_tick = run.expiry
        assert(scan() == b.spoil_tick and b.spoil_tick > run.expiry)
        log("[CC-SHED] PASS observations identical_replacement_credit=" .. (b.spoil_tick - run.expiry))
        inv.destroy()
        storage.sample = nil
    end
end

return M
