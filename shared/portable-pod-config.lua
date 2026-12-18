-- Portable pod charge values shared by the data and runtime stages.
-- These are an engineering baseline, not final gameplay balance; P3 tunes them.
return {
    charge_ticks = 60 * 60 * 10,
    test_charge_ticks = 300,
    energy_per_tick = 1000,
    charge_power_mw = 10,
    proxy_name = "portable-pod-power-proxy",
}
