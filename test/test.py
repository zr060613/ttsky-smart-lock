# SPDX-FileCopyrightText: © 2026 Smart Lock ASIC Course Project
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

SEG_0 = 0b0111111
SEG_U = 0b0111110
SEG_E = 0b1111001
SEG_L = 0b0111000
SEG_C = 0b0111001


def pack_ui(digit=0, enter=0, chg=0, lock=0, test_mode=1):
    return (
        ((test_mode & 1) << 7)
        | ((lock & 1) << 6)
        | ((chg & 1) << 5)
        | ((enter & 1) << 4)
        | (digit & 0xF)
    )


def decode_outputs(dut):
    uo = int(dut.uo_out.value)
    uio = int(dut.uio_out.value)
    return {
        "unlocked": (uo >> 0) & 1,
        "locked_out": (uo >> 1) & 1,
        "alarm": (uo >> 2) & 1,
        "chg_active": (uo >> 3) & 1,
        "err_cnt": (uo >> 4) & 3,
        "digit_idx": (uo >> 6) & 3,
        "seg7": uio & 0x7F,
        "seg7_dp": (uio >> 7) & 1,
    }


async def press_enter(dut, digit, chg=0, test_mode=1):
    await FallingEdge(dut.clk)
    dut.ui_in.value = pack_ui(digit=digit, enter=1, chg=chg, test_mode=test_mode)
    await ClockCycles(dut.clk, 2)
    await FallingEdge(dut.clk)
    dut.ui_in.value = pack_ui(digit=digit, enter=0, chg=chg, test_mode=test_mode)
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)


async def enter_4digits(dut, digits, chg=0, test_mode=1):
    for d in digits:
        await press_enter(dut, d, chg=chg, test_mode=test_mode)


async def press_lock(dut, chg=0, test_mode=1):
    await FallingEdge(dut.clk)
    dut.ui_in.value = pack_ui(lock=1, chg=chg, test_mode=test_mode)
    await ClockCycles(dut.clk, 2)
    await FallingEdge(dut.clk)
    dut.ui_in.value = pack_ui(lock=0, chg=chg, test_mode=test_mode)
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)


@cocotb.test()
async def test_smart_lock(dut):
    dut._log.info("Starting Smart Security Digital Password Lock ASIC tests")

    # 50 MHz system clock (20 ns period), compatible with cocotb 1.x and 2.x
    try:
        clock = Clock(dut.clk, 20, unit="ns")
    except TypeError:
        clock = Clock(dut.clk, 20, units="ns")
    cocotb.start_soon(clock.start())

    # TC-01: Power-on Reset
    dut.ena.value = 1
    dut.ui_in.value = pack_ui(test_mode=1)
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)

    st = decode_outputs(dut)
    assert st["unlocked"] == 0 and st["locked_out"] == 0 and st["alarm"] == 0
    assert st["err_cnt"] == 0 and st["digit_idx"] == 0
    assert st["seg7"] == SEG_0 and st["seg7_dp"] == 0
    assert int(dut.uio_oe.value) == 0xFF

    # TC-02: Default password 1-2-3-4 unlock
    await enter_4digits(dut, [1, 2, 3, 4])
    st = decode_outputs(dut)
    assert st["unlocked"] == 1 and st["alarm"] == 0 and st["err_cnt"] == 0
    assert st["seg7"] == SEG_U

    # TC-03: Manual re-lock & mid-entry clear
    await press_lock(dut)
    st = decode_outputs(dut)
    assert st["unlocked"] == 0 and st["seg7"] == SEG_0

    await press_enter(dut, 5)
    await press_enter(dut, 6)
    assert decode_outputs(dut)["digit_idx"] == 2
    await press_lock(dut)
    assert decode_outputs(dut)["digit_idx"] == 0

    # TC-04: 3 consecutive wrong attempts -> LOCKED_OUT & cooldown
    await enter_4digits(dut, [9, 9, 9, 9])
    st = decode_outputs(dut)
    assert st["alarm"] == 1 and st["err_cnt"] == 1 and st["seg7"] == SEG_E
    await ClockCycles(dut.clk, 5)
    await FallingEdge(dut.clk)
    assert decode_outputs(dut)["alarm"] == 0

    await enter_4digits(dut, [8, 8, 8, 8])
    st = decode_outputs(dut)
    assert st["alarm"] == 1 and st["err_cnt"] == 2
    await ClockCycles(dut.clk, 5)
    await FallingEdge(dut.clk)
    assert decode_outputs(dut)["alarm"] == 0

    await enter_4digits(dut, [7, 7, 7, 7])
    st = decode_outputs(dut)
    assert st["locked_out"] == 1 and st["alarm"] == 1 and st["err_cnt"] == 3
    assert st["seg7"] == SEG_L and st["seg7_dp"] == 1

    # Keys ignored during lockout
    await press_enter(dut, 1)
    st = decode_outputs(dut)
    assert st["locked_out"] == 1 and st["digit_idx"] == 0

    # Wait cooldown completion
    await ClockCycles(dut.clk, 15)
    await FallingEdge(dut.clk)
    st = decode_outputs(dut)
    assert st["locked_out"] == 0 and st["alarm"] == 0 and st["err_cnt"] == 0

    # TC-05: Online password change 1-2-3-4 -> 9-8-7-6
    await enter_4digits(dut, [1, 2, 3, 4])
    assert decode_outputs(dut)["unlocked"] == 1

    dut.ui_in.value = pack_ui(chg=1, test_mode=1)
    await ClockCycles(dut.clk, 4)
    await FallingEdge(dut.clk)
    st = decode_outputs(dut)
    assert st["chg_active"] == 1 and st["seg7"] == SEG_C and st["seg7_dp"] == 1

    await enter_4digits(dut, [9, 8, 7, 6], chg=1)
    dut.ui_in.value = pack_ui(chg=0, test_mode=1)
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)
    st = decode_outputs(dut)
    assert st["unlocked"] == 0 and st["chg_active"] == 0

    # Old password rejected
    await enter_4digits(dut, [1, 2, 3, 4])
    st = decode_outputs(dut)
    assert st["unlocked"] == 0 and st["alarm"] == 1 and st["err_cnt"] == 1
    await ClockCycles(dut.clk, 5)
    await FallingEdge(dut.clk)

    # New password accepted
    await enter_4digits(dut, [9, 8, 7, 6])
    st = decode_outputs(dut)
    assert st["unlocked"] == 1 and st["alarm"] == 0 and st["err_cnt"] == 0

    # TC-06: Abort password change mid-way
    dut.ui_in.value = pack_ui(chg=1, test_mode=1)
    await ClockCycles(dut.clk, 4)
    await press_enter(dut, 0xA, chg=1)
    await press_enter(dut, 0xB, chg=1)
    assert decode_outputs(dut)["digit_idx"] == 2

    dut.ui_in.value = pack_ui(chg=0, test_mode=1)
    await ClockCycles(dut.clk, 4)
    await FallingEdge(dut.clk)
    st = decode_outputs(dut)
    assert st["chg_active"] == 0 and st["unlocked"] == 1 and st["digit_idx"] == 0

    await press_lock(dut)
    await enter_4digits(dut, [9, 8, 7, 6])
    assert decode_outputs(dut)["unlocked"] == 1

    dut._log.info("ALL SMART LOCK TESTS PASSED!")
