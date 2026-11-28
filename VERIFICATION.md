# Verification plan

## Test matrix

| Test | Input vector | Purpose |
|---|---|---|
| 1 | all zeros | lower boundary |
| 2 | all ones | constant vector |
| 3 | 1..8 | ramp |
| 4 | alternating 0 and 16 | lower/upper boundary mix |
| 5 | one-hot | sparse vector |
| 6..20 | constrained random, each coefficient 0..16 | broad value exploration |

## Checks

- Four SVA properties are declared in `ntt_if`.
- The monitor reconstructs each accepted input transaction.
- The scoreboard checks eight output samples per transaction.
- Input and output coverpoints track the modular range.

## Before final submission

1. Run the complete testbench in your simulator.
2. Confirm all 20 transactions complete and 160 output samples are checked.
3. Export the waveform and functional coverage report.
4. Save synthesis schematic, area, power and timing reports.
5. Keep simulator logs and tool/version details with the reports.
