# dev_chatgpt

This repository contains a 32-bit unsigned multiplier RTL implementation using radix-4 Booth encoding and a Wallace tree reduction. The design is two-stage pipelined (Booth + CSA tree in stage 1, carry-propagate adder in stage 2) and is targeted for high-frequency operation such as 1.5GHz.

## Module
- `rtl/uint32_booth_wallace_mul.sv`: Implements the multiplier with `valid_in/valid_out` handshake and active-low reset `rst_n`.
