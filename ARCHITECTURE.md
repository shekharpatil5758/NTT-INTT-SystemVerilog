# Architecture

The input interface accepts `start`, `in_valid` and `in_data[4:0]`. Eight coefficients
are loaded into an 8 x 5-bit register array. The FSM then executes three NTT stages,
three INTT stages, scales each coefficient by 15 modulo 17, and streams eight outputs.

The same coefficient memory is used for intermediate values. An address decoder selects
the two operands for each butterfly. The twiddle ROM selects forward or inverse twiddle
factors based on the current transform mode, stage and butterfly index.

The top-level hierarchy is:

`ntt_top -> ntt_intt_core -> {ntt_twiddle_rom, ntt_butterfly, intt_butterfly, mod_mult}`

The butterfly units instantiate modular arithmetic helpers.
