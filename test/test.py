# SPDX-FileCopyrightText: © 2026 Hackin7
# SPDX-License-Identifier: Apache-2.0
#
# System tests of the fractional-N PLL (TT top + pll_core behavioral model).

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge, Timer, with_timeout
from cocotb.utils import get_sim_time

I2C_ADDR = 0x52

# register map
R_CTRL, R_NINT, R_FRAC0, R_FRAC1, R_FRAC2, R_ICPDIV = 0x00, 0x01, 0x02, 0x03, 0x04, 0x05
R_GATE, R_TOL, R_FCNT, R_STATUS, R_CFG2, R_ID = 0x06, 0x07, 0x08, 0x0C, 0x0D, 0x0F

CTRL_PLL_EN, CTRL_I2C_MODE, CTRL_DITHER, CTRL_CP_OFFSET = 0x01, 0x02, 0x10, 0x20


def ctrl_order(order):
    return (order & 3) << 2


def now_ns():
    return get_sim_time(unit="ns")


class Pins:
    """Input pin state: ui_in = n_int, uio[3:2] = icp[2:1], uio[7:4] = div_sel, uio[1:0] = SCL/SDA."""

    def __init__(self, dut):
        self.dut = dut
        self.ui = 0
        self.icp_hi = 0
        self.div = 0
        self.scl = 1
        self.sda = 1

    def apply(self):
        self.dut.ui_in.value = self.ui & 0xFF
        self.dut.uio_in.value = (
            ((self.div & 0xF) << 4) | ((self.icp_hi & 3) << 2) | (self.scl << 1) | self.sda
        )


class I2CMaster:
    """Bit-banged I2C master on uio[1] (SCL) / uio[0] (SDA, open drain via tb.sda_line)."""

    def __init__(self, dut, pins, freq_hz=1_000_000):
        self.dut = dut
        self.pins = pins
        self.q = 1e9 / freq_hz / 4  # quarter period, ns

    async def _wait(self, quarters=1):
        await Timer(self.q * quarters, unit="ns", round_mode="round")

    def _set(self, scl=None, sda=None):
        if scl is not None:
            self.pins.scl = scl
        if sda is not None:
            self.pins.sda = sda
        self.pins.apply()

    async def start(self):
        self._set(sda=1)
        await self._wait()
        self._set(scl=1)
        await self._wait(2)
        self._set(sda=0)
        await self._wait(2)
        self._set(scl=0)
        await self._wait()

    async def stop(self):
        self._set(sda=0)
        await self._wait()
        self._set(scl=1)
        await self._wait(2)
        self._set(sda=1)
        await self._wait(4)

    async def _bit(self, b):
        """Clock one bit (SCL low on entry/exit); returns the sampled line."""
        self._set(sda=b)
        await self._wait()
        self._set(scl=1)
        await self._wait()
        v = int(self.dut.sda_line.value)
        await self._wait()
        self._set(scl=0)
        await self._wait()
        return v

    async def write_byte(self, byte):
        for i in range(7, -1, -1):
            await self._bit((byte >> i) & 1)
        return await self._bit(1) == 0  # ACK

    async def read_byte(self, ack):
        v = 0
        for _ in range(8):
            v = (v << 1) | await self._bit(1)
        await self._bit(0 if ack else 1)
        return v

    async def write_regs(self, reg, data):
        await self.start()
        assert await self.write_byte(I2C_ADDR << 1), "no ACK on address (write)"
        assert await self.write_byte(reg), "no ACK on register pointer"
        for d in data:
            assert await self.write_byte(d), "no ACK on data"
        await self.stop()

    async def read_regs(self, reg, n):
        await self.start()
        assert await self.write_byte(I2C_ADDR << 1), "no ACK on address (write)"
        assert await self.write_byte(reg), "no ACK on register pointer"
        await self.start()  # repeated START
        assert await self.write_byte((I2C_ADDR << 1) | 1), "no ACK on address (read)"
        res = [await self.read_byte(ack=(i < n - 1)) for i in range(n)]
        await self.stop()
        return res

    async def read_reg(self, reg):
        return (await self.read_regs(reg, 1))[0]


async def setup(dut, ui=32, icp_hi=1, div=3, clk_ns=40):
    """Start the reference clock, set pins and reset. Defaults: N=32, icp=3, div_sel=3."""
    pins = Pins(dut)
    pins.ui, pins.icp_hi, pins.div = ui, icp_hi, div
    cocotb.start_soon(Clock(dut.clk, clk_ns, unit="ns").start())
    dut.ena.value = 1
    pins.apply()
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)
    return pins, I2CMaster(dut, pins)


async def wait_lock(dut, timeout_us):
    t0 = now_ns()
    while int(dut.lock.value) != 1:
        await Timer(2, unit="us")
        assert now_ns() - t0 < timeout_us * 1000, f"no lock within {timeout_us} us"
    dut._log.info(f"locked after {(now_ns() - t0) / 1000:.1f} us")


async def measure_freq(sig, n_periods, timeout_us=2000):
    """Average frequency [Hz] over n_periods rising-edge to rising-edge intervals."""

    async def _m():
        await RisingEdge(sig)
        t0 = get_sim_time(unit="ps")
        for _ in range(n_periods):
            await RisingEdge(sig)
        return n_periods / ((get_sim_time(unit="ps") - t0) * 1e-12)

    return await with_timeout(_m(), timeout_us, "us")


def check_freq(dut, name, f, f_exp, tol):
    err = f / f_exp - 1
    dut._log.info(f"{name}: {f / 1e6:.6f} MHz (expected {f_exp / 1e6:.6f} MHz, err {err * 1e6:+.0f} ppm)")
    assert abs(err) < tol, f"{name} frequency error {err * 100:.3f} % > {tol * 100} %"


async def read_fcnt(i2c):
    b = await i2c.read_regs(R_FCNT, 4)
    return b[0] | (b[1] << 8) | (b[2] << 16) | (b[3] << 24)


@cocotb.test()
async def test_pin_mode_integer_n(dut):
    """Pin mode, integer-N 32 @ 25 MHz -> f_vco = 800 MHz; outputs, lock, pin change."""
    pins, i2c = await setup(dut, ui=32, icp_hi=1, div=3)
    f_ref = 25e6
    await i2c.write_regs(R_GATE, [10])  # short FCNT window (immediate, stays in pin mode)
    assert int(dut.uo_out.value) & 0x20 == 0, "i2c_mode must be 0 in pin mode"
    await wait_lock(dut, 400)

    f_vco = 32 * f_ref
    check_freq(dut, "ck_mon", await measure_freq(dut.ck_mon, 16), f_vco / 1024, 1e-3)
    check_freq(dut, "fb_mon", await measure_freq(dut.fb_mon, 100), f_ref / 2, 1e-3)
    check_freq(dut, "ck_out", await measure_freq(dut.ck_out, 200), f_vco / 16, 1e-3)
    check_freq(dut, "ref_mon", await measure_freq(dut.ref_mon, 20), f_ref / 2, 1e-6)

    st = await i2c.read_reg(R_STATUS)
    dut._log.info(f"STATUS = 0x{st:02x}")
    assert st & 0x01, "STATUS.lock"
    assert st & 0x02, "STATUS.fcnt_valid"
    assert not st & 0x04, "STATUS.i2c_mode"
    assert (st >> 4) & 3 == 1, "pin mode should lock in VCO band 1"
    fcnt = await read_fcnt(i2c)
    dut._log.info(f"FCNT = {fcnt} (expected 32)")
    assert abs(fcnt - 32) <= 1
    assert int(dut.uo_out.value) & 0x40, "fcnt_valid output"

    # pin change -> new config applied (cfg_toggle), relock at N = 24 (600 MHz)
    pins.ui = 24
    pins.apply()
    await ClockCycles(dut.clk, 40)
    assert int(dut.lock.value) == 0, "lock must drop after a config change"
    await wait_lock(dut, 400)
    check_freq(dut, "ck_mon @N=24", await measure_freq(dut.ck_mon, 16), 24 * f_ref / 1024, 1e-3)


@cocotb.test()
async def test_i2c_registers_and_fractional(dut):
    """I2C register access (ID, burst, auto-increment, RO, clamps); fractional N = 30.25 MASH-3."""
    pins, i2c = await setup(dut)
    # register mode with the PLL off (fast simulation of the register checks)
    await i2c.write_regs(R_CTRL, [CTRL_I2C_MODE])
    assert await i2c.read_reg(R_ID) == 0xA7
    assert int(dut.uo_out.value) & 0x20, "i2c_mode output"
    # standard (100 kHz) and fast mode (400 kHz)
    for f_scl in (100_000, 400_000):
        slow = I2CMaster(dut, pins, f_scl)
        await slow.write_regs(R_TOL, [0x5A])
        assert await slow.read_regs(R_GATE, 2) == [16, 0x5A], f"I2C @ {f_scl} Hz"
        assert await slow.read_reg(R_ID) == 0xA7
    await i2c.write_regs(R_TOL, [4])
    assert await i2c.read_regs(R_NINT, 7) == [32, 0, 0, 0, 0x34, 16, 4], "reset values"
    assert await i2c.read_reg(R_CFG2) == 0x0D, "CONFIG2 reset value"

    # burst write with auto-increment + burst read back
    await i2c.write_regs(R_NINT, [0x55, 0x12, 0x34, 0x56, 0xFF])
    assert await i2c.read_regs(R_NINT, 5) == [0x55, 0x12, 0x34, 0x56, 0x7F]
    # single writes / reads
    await i2c.write_regs(R_TOL, [9])
    assert await i2c.read_reg(R_TOL) == 9
    # gate exponent clamped to 10..24
    for w, r in ((3, 10), (200, 24), (12, 12)):
        await i2c.write_regs(R_GATE, [w])
        assert await i2c.read_reg(R_GATE) == r
    # read-only registers
    await i2c.write_regs(R_ID, [0x00])
    assert await i2c.read_reg(R_ID) == 0xA7
    # pointer wraps 0x0F -> 0x00
    assert await i2c.read_regs(R_ID, 2) == [0xA7, CTRL_I2C_MODE]
    # STATUS: i2c_mode set, PLL off -> no lock
    st = await i2c.read_reg(R_STATUS)
    assert st & 0x05 == 0x04, f"STATUS 0x{st:02x}"

    # fractional N = 30.25, MASH-1-1-1, icp = 3, div_sel = 4, gate 2^10
    f_ref = 25e6
    n = 30.25
    frac = int(0.25 * (1 << 24))
    await i2c.write_regs(R_GATE, [10, 4])  # also restores tolerance 4
    await i2c.write_regs(R_NINT, [30, frac & 0xFF, (frac >> 8) & 0xFF, frac >> 16, (3 << 4) | 4])
    await i2c.write_regs(R_CTRL, [CTRL_PLL_EN | CTRL_I2C_MODE | ctrl_order(3)])
    await wait_lock(dut, 400)

    f_vco = n * f_ref
    f = await measure_freq(dut.ck_mon, 150)  # ~200 us window
    check_freq(dut, "ck_mon (avg f_vco/1024)", f, f_vco / 1024, 2e-3)
    dut._log.info(f"average f_vco = {f * 1024 / 1e6:.4f} MHz (ideal {f_vco / 1e6:.4f} MHz)")
    check_freq(dut, "ck_out", await measure_freq(dut.ck_out, 1000), f_vco / 32, 2e-3)

    fcnt = await read_fcnt(i2c)
    dut._log.info(f"FCNT = {fcnt} (expected {n:.2f} for G=10)")
    assert abs(fcnt - n) <= 1.5
    st = await i2c.read_reg(R_STATUS)
    dut._log.info(f"STATUS = 0x{st:02x}")
    assert st & 0x07 == 0x07, "lock, fcnt_valid, i2c_mode"
    # shadow registers read back the committed values
    assert await i2c.read_regs(R_CTRL, 6) == [
        CTRL_PLL_EN | CTRL_I2C_MODE | ctrl_order(3), 30, frac & 0xFF, (frac >> 8) & 0xFF, frac >> 16, 0x34
    ]

    # same N with LSB dither and charge-pump offset current enabled
    await i2c.write_regs(R_CTRL, [CTRL_PLL_EN | CTRL_I2C_MODE | ctrl_order(3) | CTRL_DITHER | CTRL_CP_OFFSET])
    await ClockCycles(dut.clk, 20)
    assert int(dut.lock.value) == 0, "lock must restart after a commit"
    await wait_lock(dut, 400)
    f = await measure_freq(dut.ck_mon, 100)
    check_freq(dut, "ck_mon (dither + cp_offset)", f, f_vco / 1024, 2e-3)


@cocotb.test()
async def test_div_sel(dut):
    """Output divider: ck_out = f_vco / 2^(div_sel+1), via pins and via register 0x05."""
    pins, i2c = await setup(dut, ui=32, icp_hi=1, div=0)
    f_vco = 32 * 25e6
    await i2c.write_regs(R_GATE, [10])
    await wait_lock(dut, 400)
    for d, periods in ((0, 400), (1, 200), (2, 100), (5, 40), (7, 20)):
        pins.div = d
        pins.apply()
        await Timer(25, unit="us")  # pin persistence + hold-off between config updates
        check_freq(dut, f"ck_out div_sel={d}", await measure_freq(dut.ck_out, periods), f_vco / 2 ** (d + 1), 3e-3)
    # register mode, same N, div_sel = 9 -> f_vco / 1024 (same as ck_mon)
    await i2c.write_regs(R_NINT, [32, 0, 0, 0, (3 << 4) | 9])
    await i2c.write_regs(R_CTRL, [CTRL_PLL_EN | CTRL_I2C_MODE])
    await Timer(5, unit="us")
    check_freq(dut, "ck_out div_sel=9 (I2C)", await measure_freq(dut.ck_out, 10), f_vco / 1024, 3e-3)


@cocotb.test()
async def test_autoband(dut):
    """AUTOBAND (pin mode default): 1.5 GHz target is only in band 0 -> search 1 -> 2 -> 0 and lock."""
    f_ref = 50e6
    pins, i2c = await setup(dut, ui=30, icp_hi=1, div=7, clk_ns=20)
    await i2c.write_regs(R_GATE, [10])
    await wait_lock(dut, 700)
    st = await i2c.read_reg(R_STATUS)
    dut._log.info(f"STATUS = 0x{st:02x}")
    assert (st >> 4) & 3 == 0, "should have locked in band 0"
    check_freq(dut, "ck_mon", await measure_freq(dut.ck_mon, 20), 30 * f_ref / 1024, 1e-3)


@cocotb.test()
async def test_auto_recover_and_manual_band(dut):
    """AUTO_RECOVER: 500 MHz in band 0 (min 650 MHz) is 'too fast' -> PLL disabled for one
    window, then re-enabled. Then manual band 3 locks at 500 MHz."""
    f_ref = 25e6
    pins, i2c = await setup(dut)
    # 82 us window (G=11): longer than an I2C STATUS poll (~36 us @ 1 MHz)
    await i2c.write_regs(R_GATE, [11])
    await i2c.write_regs(R_CFG2, [0x04])  # AUTO_RECOVER=1, AUTOBAND=0, VCO_BAND=0
    await i2c.write_regs(R_NINT, [20, 0, 0, 0])
    await i2c.write_regs(R_CTRL, [CTRL_PLL_EN | CTRL_I2C_MODE])
    t0 = now_ns()
    while True:
        st = await i2c.read_reg(R_STATUS)
        if st & 0x08:
            break
        assert now_ns() - t0 < 400_000, "recovery not triggered"
    dut._log.info(f"recovery active after {(now_ns() - t0) / 1000:.0f} us, STATUS=0x{st:02x}")
    assert (st >> 4) & 3 == 0 and not st & 0x01
    # PLL off: ck_mon must stop toggling
    v0, n_tog = int(dut.ck_mon.value), 0
    for _ in range(10):
        await Timer(1, unit="us")
        n_tog += int(dut.ck_mon.value) != v0
    assert n_tog == 0, "ck_mon still toggling while recovery holds pll_en low"
    # re-enabled after one window
    t1 = now_ns()
    while (await i2c.read_reg(R_STATUS)) & 0x08:
        assert now_ns() - t1 < 100_000, "recovery did not end"
    f = await measure_freq(dut.ck_mon, 5)
    dut._log.info(f"after recovery: f_vco ~ {f * 1024 / 1e6:.0f} MHz (band 0 minimum 650 MHz)")
    assert f * 1024 > 600e6

    # manual band 3 (230-700 MHz) covers 500 MHz
    await i2c.write_regs(R_CFG2, [0x03])
    await wait_lock(dut, 400)
    st = await i2c.read_reg(R_STATUS)
    assert (st >> 4) & 3 == 3 and st & 0x09 == 0x01, f"STATUS 0x{st:02x}"
    check_freq(dut, "ck_mon band 3", await measure_freq(dut.ck_mon, 20), 20 * f_ref / 1024, 1e-3)
