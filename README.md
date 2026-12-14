## Overview

This project implements a SystemVerilog RTL module for detecting and correcting transmission errors in MIPI CSI-2 packet headers. It processes incoming packet headers, corrects single-bit errors, rejects detected double-bit errors, and reassigns virtual channel identifiers to distinguish
between camera streams.

## Features
- 6-bit Hamming ECC calculation
- Syndrome-based error detection
- Single-bit data error correction
- Single-bit ECC error handling
- Double-bit error detection and header rejection
- Parameterized virtual channel reassignment
- ECC regeneration following header modification
- Registered output and error status signals

## Packet Header Structure

The module processes a 32-bit CSI-2 packet header using then following field arrangement for long packets in this respective order: 
| Bits | Field | Width |
|------|-------|-------|
| [31:30] | Reserved | 2 bits |
| [29:24] | ECC | 6 bits |
| [23:8] | Word Count | 16 bits |
| [7:6] | Virtual Channel | 2 bits |
| [5:0] | Data Type | 6 bits |

## Implementation

### 1. ECC Calculation

Six parity bits are calculated from the 24-bit header using XOR operations.

### 2. Syndrome Generation

The calculated ECC is XORed with the received ECC to identify transmission errors.

### 3. Error Detection and Correction

The syndrome determines how the header is processed.

| Syndrome | Action |
|----------|--------|
| Zero | No error detected |
| Matches a data-bit signature | Correct the affected bit |
| Single ECC-bit error | Preserve the original data |
| Uncorrectable error | Reject the header |

The module corrects single-bit errors and detects double-bit errors.

### 4. Virtual Channel Rewriting

The virtual channel ID is replaced with the assigned camera ID while preserving the word count and data type. 

ECC is recalculated for the updated header.


### 5. Output Validation

Corrected headers are forwarded with an asserted output valid signal. Uncorrectable headers are marked invalid.


## Verification

Four directed test cases were simulated using a SystemVerilog testbench.

| Test | Error Injected | Syndrome | Expected Result | Status |
|------|----------------|----------|-----------------|--------|
| 1 | None | 0x00 | Valid header | PASS |
| 2 | Data bit 14 | 0x2A | Correct and forward | PASS |
| 3 | Data bits 14 and 15 | 0x06 | Reject header | PASS |
| 4 | ECC bit 0 | 0x01 | Regenerate ECC and forward | PASS |

### Simulation Waveform

![ECC Verification Waveform](docs/waveform/verification_tb.png)
