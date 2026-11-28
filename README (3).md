# 8-Point NTT and INTT Design with Layered SystemVerilog Testbench

**Course:** Functional and Formal Verification of Digital Designs (FFVDD)  
**Design:** 8-point Number Theoretic Transform (NTT), Inverse NTT (INTT), and scaling over Z17  
**Configuration:** N = 8, modulus q = 17, coefficient width = 5 bits

## 1. Project overview

This project implements an 8-point NTT followed by an inverse NTT and multiplication by
\(8^{-1} \bmod 17 = 15\). The expected mathematical property is reconstruction:
the eight output coefficients should equal the eight input coefficients.

The RTL uses an in-place 8 x 5-bit coefficient memory and reuses butterfly arithmetic
hardware. The controller progresses through:

`IDLE -> LOAD -> COMPUTE_NTT -> COMPUTE_INTT -> SCALE -> OUTPUT`

There are three stages with four butterflies per stage in both the forward and inverse
transform. The design then scales all eight coefficients by 15 modulo 17.

## 2. Repository structure

```text
NTT_INTT_SystemVerilog_GitHub/
├── rtl/
│   └── ntt_intt_design.sv
├── tb/
│   └── tb_ntt_intt_top.sv
├── docs/
│   ├── ARCHITECTURE.md
│   └── VERIFICATION.md
├── presentation/
│   └── FFVDD_ntt_intt_Presentation.pptx
├── reports/
│   ├── waveforms/
│   ├── coverage/
│   └── synthesis/
├── .gitignore
└── README.md
```

## 3. RTL hierarchy

- `ntt_top`: top-level wrapper.
- `ntt_intt_core`: FSM, coefficient memory, address schedule and datapath control.
- `ntt_twiddle_rom`: forward/inverse twiddle-factor lookup.
- `ntt_butterfly`: forward butterfly.
- `intt_butterfly`: inverse butterfly.
- `mod_add`, `mod_sub`, `mod_mult`: modular arithmetic units.

Forward butterfly:
- `y0 = a + w*b (mod 17)`
- `y1 = a - w*b (mod 17)`

Inverse butterfly:
- `y0 = a + b (mod 17)`
- `y1 = (a-b)*w_inv (mod 17)`

## 4. Verification environment

The SystemVerilog testbench contains:
- `ntt_if`: interface and four concurrent assertions.
- `ntt_transaction`: randomized eight-coefficient transaction.
- `ntt_generator`: five directed tests plus constrained-random tests.
- `ntt_driver`: reset, start pulse and eight-cycle input stream.
- `ntt_monitor`: captures each input transaction.
- `ntt_scoreboard`: compares output coefficients against the NTT/INTT reconstruction property.
- `ntt_env`: connects components and collects functional coverage.

Directed vectors:
1. All zeros.
2. All ones.
3. Ramp sequence 1 through 8.
4. Alternating 0 and 16.
5. One-hot vector.

The remaining 15 transactions are randomized with every coefficient constrained to 0..16.

### Assertions

1. Reset outputs and status flags are low during active-low reset.
2. `start` is not asserted while the DUT is busy.
3. `in_valid` remains high for exactly eight consecutive sampled cycles.
4. Valid output data is in the range 0..16.

### Functional coverage

Input and output coverpoints track zero, maximum value 16, and middle values 1..15.
Input values 17..31 are marked as illegal bins.

## 5. Running the simulation

The testbench uses SystemVerilog classes, mailboxes, covergroups and SVA. Use a simulator
with support for these SystemVerilog features (for example, QuestaSim/Questa).

Example Questa command-line flow (run from the repository root):

```tcl
vlib work
vlog -sv rtl/ntt_intt_design.sv
vlog -sv tb/tb_ntt_intt_top.sv
vsim -c tb_ntt_intt_top -do "run -all; quit -f"
```

For a GUI waveform session:

```tcl
vsim work.tb_ntt_intt_top
add wave -r /*
run -all
```

If your simulator requires packages or compile-order adjustments, compile the RTL first
and the testbench second. The testbench is not intended for plain Verilog-only simulators.

## 6. Results and reports

The accompanying project presentation records the team's reported results:
- 160 / 160 output samples passed.
- 95.71% code coverage.
- 100% functional coverage.
- Reported area: 8205.926 (tool-reported area units; see the original report for context).
- Static power: 3.53284e-05 W.
- Dynamic power: 4.9137e-04 W.
- Clock period: 2600 ps.
- Setup slack: 52 ps.

These are presentation-reported values, not regenerated reports in this repository.
Add the actual simulator waveform, coverage export, synthesis schematic, area, power and
timing reports to the corresponding `reports/` folders before claiming they are included.

## 7. Important verification note

The scoreboard in this repository checks the mathematical round-trip property directly
(output equals input) after the NTT -> INTT -> scale operation. This is a useful end-to-end
check, but it is not an independent stage-by-stage NTT reference implementation.
For stronger verification, add a separately implemented mathematical NTT/INTT model and
compare intermediate/final results, then run the simulation on the target simulator.

Also verify that the chosen simulator accepts the covergroup declaration and interface
assertions as written. Tool compatibility can vary.

## 8. Team and source presentation

The included presentation identifies Team 11 and the project mentor. Review the presentation
before publishing if you want to remove student identifiers or other personal details.

## 9. Suggested GitHub description

`8-point NTT and INTT hardware core over Z17 with SystemVerilog RTL, layered testbench,
SVA assertions, functional coverage and scoreboard-based verification.`
