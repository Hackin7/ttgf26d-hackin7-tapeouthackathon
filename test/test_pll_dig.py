# SPDX-FileCopyrightText: © 2026 Hackin7
# SPDX-License-Identifier: Apache-2.0
#
# Standalone unit test of pll_dig (fast digital part of the pll_core macro) with an
# ideal ckv clock. Run with:  make -f Makefile.pll_dig

import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge, Timer
from cocotb.utils import get_sim_time

T_CKV_PS = 1000  # ideal 1 GHz VCO clock


def now_ps():
    return int(get_sim_time(unit="ps"))


async def reset(dut):
    dut.rst_n.value = 0
    dut.ref_clk.value = 0
    dut.n_int.value = 20
    dut.n_frac.value = 0
    dut.sdm_order.value = 0
    dut.sdm_dither.value = 0
    dut.cfg_toggle.value = 0
    dut.div_sel.value = 0
    cocotb.start_soon(Clock(dut.ckv, T_CKV_PS, unit="ps").start())
    await ClockCycles(dut.ckv, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.ckv, 200)


async def set_cfg(dut, n_int, frac=0, order=0, dither=0, settle_frames=8):
    dut.n_int.value = n_int
    dut.n_frac.value = frac
    dut.sdm_order.value = order
    dut.sdm_dither.value = dither
    dut.cfg_toggle.value = 1 - int(dut.cfg_toggle.value)
    # toggle resync (3 frames) + load + p_load register + next frame
    for _ in range(settle_frames):
        await RisingEdge(dut.fb_rt)


async def fb_periods(dut, k):
    """Return k consecutive periods of the retimed FB, in ckv cycles."""
    await RisingEdge(dut.fb_rt)
    t0 = now_ps()
    res = []
    for _ in range(k):
        await RisingEdge(dut.fb_rt)
        t1 = now_ps()
        dt = t1 - t0
        assert dt % T_CKV_PS == 0, f"FB edge not aligned to ckv: {dt} ps"
        res.append(dt // T_CKV_PS)
        t0 = t1
    return res


async def check_frame_prescaler(dut, n):
    """Check one feedback frame cycle by cycle: P prescaler cycles, the first S of them
    with MC=1 and length 5, the rest with MC=0 and length 4."""
    p, s = n >> 2, n & 3
    # find a frame start (first = 1 right after a PRE rising edge)
    while True:
        await RisingEdge(dut.pre)
        await ReadOnly()
        if int(dut.u_swc.first.value) == 1:
            break
    cycles = []  # (length, mc)
    t0 = now_ps()
    mc = int(dut.u_swc.mc.value)
    while True:
        await RisingEdge(dut.pre)
        t1 = now_ps()
        cycles.append(((t1 - t0) // T_CKV_PS, mc))
        t0 = t1
        await ReadOnly()
        mc = int(dut.u_swc.mc.value)
        if int(dut.u_swc.first.value) == 1:
            break
    assert len(cycles) == p, f"N={n}: {len(cycles)} PRE cycles, expected P={p}"
    for i, (ln, m) in enumerate(cycles):
        assert m == (1 if i < s else 0), f"N={n}: MC wrong in PRE cycle {i}: {cycles}"
        assert ln == 4 + m, f"N={n}: PRE cycle {i} length {ln} with MC={m}"
    assert sum(c[0] for c in cycles) == n
    await FallingEdge(dut.ckv)  # leave the ReadOnly phase


@cocotb.test()
async def test_integer_n_sweep(dut):
    """Integer-N: every N = 12..255 gives FB period N; prescaler S/P/MC correct; N < 12 clamps."""
    await reset(dut)
    for n in range(12, 256):
        await set_cfg(dut, n, settle_frames=6)
        per = await fb_periods(dut, 3)
        assert per == [n, n, n], f"N={n}: FB periods {per}"
        await check_frame_prescaler(dut, n)
    for n in (0, 5, 11):
        await set_cfg(dut, n, settle_frames=6)
        per = await fb_periods(dut, 3)
        assert per == [12, 12, 12], f"N={n} should clamp to 12, got {per}"
    dut._log.info("integer-N sweep 12..255 OK")


@cocotb.test()
async def test_fractional_average(dut):
    """Fractional-N: average division ratio = n_int + n_frac/2^24 for several orders."""
    await reset(dut)
    cases = [
        # n_int, frac (float), order, dither
        (30, 0.25, 3, 0),
        (30, 0.25, 1, 0),
        (20, 0.5, 2, 0),
        (47, 0.123456, 3, 0),
        (100, 0.999, 3, 1),
        (16, 0.01, 3, 1),
        (64, 0.75, 2, 1),
        (25, 0.333333, 1, 0),
    ]
    rng = {1: (0, 1), 2: (-1, 2), 3: (-3, 4)}
    k = 2000
    for n_int, f, order, dither in cases:
        frac = int(round(f * (1 << 24)))
        await set_cfg(dut, n_int, frac, order, dither, settle_frames=10)
        per = await fb_periods(dut, k)
        total = sum(per)
        ideal = k * (n_int + frac / (1 << 24))
        err = total - ideal
        lo, hi = rng[order]
        dut._log.info(
            f"N={n_int}+{f} order={order} dither={dither}: mean={total / k:.6f} "
            f"err={err:+.2f} cycles over {k} frames, N_k in [{min(per)},{max(per)}]"
        )
        assert abs(err) <= 8, f"average ratio error too large: {err}"
        assert n_int + lo <= min(per) and max(per) <= n_int + hi, "SDM output range"
        if order == 3:
            assert max(per) - min(per) >= 3, "MASH-1-1-1 should produce multiple values"


@cocotb.test()
async def test_output_divider(dut):
    """ck_out = f_ckv / 2^(div_sel+1) with 50 % duty and ckv-aligned edges; ck_mon = f/1024."""
    await reset(dut)
    await set_cfg(dut, 20)
    for d in range(16):
        dut.div_sel.value = d
        await ClockCycles(dut.ckv, 4)
        # skip one full period (first one can be a partial pulse after the switch)
        await RisingEdge(dut.ck_out)
        await RisingEdge(dut.ck_out)
        t0 = now_ps()
        await FallingEdge(dut.ck_out)
        t1 = now_ps()
        await RisingEdge(dut.ck_out)
        t2 = now_ps()
        per = (t2 - t0) // T_CKV_PS
        hi = (t1 - t0) // T_CKV_PS
        assert per == 2 ** (d + 1), f"div_sel={d}: period {per} ckv cycles"
        assert hi == 2**d, f"div_sel={d}: high time {hi}"
        assert t0 % T_CKV_PS == t1 % T_CKV_PS == t2 % T_CKV_PS, "edges not ckv aligned"
    await RisingEdge(dut.ck_mon)
    t0 = now_ps()
    await RisingEdge(dut.ck_mon)
    assert now_ps() - t0 == 1024 * T_CKV_PS
    # fb_mon = FB / 2
    await set_cfg(dut, 37)
    await RisingEdge(dut.fb_mon)
    t0 = now_ps()
    await RisingEdge(dut.fb_mon)
    assert now_ps() - t0 == 2 * 37 * T_CKV_PS


@cocotb.test()
async def test_pfd(dut):
    """PFD: up/dn pulse width follows the ref/fb phase error, overlap only for the reset delay."""
    await reset(dut)
    n = 40  # FB = 25 MHz
    await set_cfg(dut, n)
    # reference slightly faster than FB: phase error grows -> up pulses widen
    cocotb.start_soon(Clock(dut.ref_clk, n * T_CKV_PS - 50, unit="ps").start())
    await Timer(200, unit="ns")
    widths = []
    for _ in range(20):
        await RisingEdge(dut.up)
        t0 = now_ps()
        await FallingEdge(dut.up)
        widths.append(now_ps() - t0)
    assert all(w > 0 for w in widths)
    diffs = [b - a for a, b in zip(widths, widths[1:])]
    # phase error changes by 50 ps per reference period (wrap-around allowed once)
    assert sum(1 for x in diffs if abs(x - 50) <= 2) >= len(diffs) - 2, f"up widths {widths}"
    # overlap check: sample at random (non ckv-aligned) times; up and dn are both high
    # only during the ~250 ps reset delay once per reference period (~0.6 %)
    both = 0
    for _ in range(2000):
        await Timer(random.randint(1001, 97001) + random.choice([137, 391, 613, 859]), unit="ps")
        if int(dut.up.value) == 1 and int(dut.dn.value) == 1:
            both += 1
    assert both < 40, f"up and dn simultaneously high too often ({both}/2000)"


@cocotb.test()
async def test_dmp_self_start(dut):
    """DMP: from each of the 32 states of its flops (a, b, c, e, p) the prescaler falls
    back into the /4 (/5) cycle within a few ckv cycles, with the PRE copy p == a."""
    await reset(dut)
    await set_cfg(dut, 23)  # S = 3: MC toggles within every frame
    dmp = dut.u_dmp
    for st in range(32):
        await FallingEdge(dut.ckv)
        dmp.a.value = st & 1
        dmp.b.value = (st >> 1) & 1
        dmp.c.value = (st >> 2) & 1
        dmp.e.value = (st >> 3) & 1
        dmp.p.value = (st >> 4) & 1
        await ReadOnly()
        forced = [int(dmp.a.value), int(dmp.b.value), int(dmp.c.value), int(dmp.e.value), int(dmp.p.value)]
        assert forced == [(st >> i) & 1 for i in range(5)], "state not forced"
        await ClockCycles(dut.ckv, 6)
        for _ in range(12):
            await FallingEdge(dut.ckv)
            assert int(dmp.p.value) == int(dmp.a.value), f"p != a after start state {st:05b}"
        await RisingEdge(dut.pre)
        t0 = now_ps()
        await RisingEdge(dut.pre)
        assert (now_ps() - t0) // T_CKV_PS in (4, 5), f"PRE period wrong after start state {st:05b}"
    # the feedback division is exact again after the disturbances
    for _ in range(4):
        await RisingEdge(dut.fb_rt)
    assert await fb_periods(dut, 4) == [23] * 4
