# XY2-100 — Protocol specification

| Field | Value |
|-------|-------|
| Protocol | XY2-100 and its variants XY2-200 and XY2-100-E / XY2-200-E (serial interface from a scan controller to a galvanometer deflection system) |
| Revision | 0.7 |
| Status | Approved (2026-12-01); terminology entry "Frame" (rev 0.6) approved 2026-12-09; XY2-100-E additions list (rev 0.7) approved 2026-12-10 |
| Route | External documents (S1, S2, S4) and implementations (S3, S5) consolidated into one self-contained description; points the sources leave open were decided with the user |

This document describes the protocol itself, independent of any verification component.

## 1. Sources

The source documents are not distributed with this repository. They are named here so a reader can find them.

| ID | Document | Role |
|----|----------|------|
| S1 | Newson Engineering nv, *rhothor X7 I/O configuration: XY2-100 — Technical datasheet*, revision 0703, © 2000–2007, 2 pages | Primary source for XY2-100 |
| S2 | Anshan Precision Optical Scanning Technology Co. (Ray-Motion), *XY2-100 technical datasheet*, undated, 1 page | Second vendor. The protocol text is word for word the same as S1. It has a different pin table and no STATUS signal. |
| S3 | `github.com/georgemihaila/xy2-100`, open-source Arduino driver (GPL-3.0) | Informative: one sender implementation as found in practice |
| S4 | RAYLASE AG, *Documentation of the SS-III XY2-100-E Interface*, rev 1 (2013-03-19), 44 pages | Primary source for XY2-100-E. Written for one product family (SS-III deflection units). |
| S5 | sigrok protocol decoder `xy2-100` (libsigrokdecode `decoders/xy2-100/pd.py`, GPLv2+, 2019–2020) and its wiki page `sigrok.org/wiki/Protocol_decoder:Xy2-100` | Informative: an independent receiver implementation. Agrees with S4 on all word types. |
| S6 | Aerotech Automation1 documentation, parameter `GalvoScannerInterface` | Informative: names a 20-bit variant "XY3-100" without describing it |

Where the sources agree, the text below states the behavior without a source note. A source is cited only where they differ, where only one source states something, or where a point was decided because no source settles it.

## 2. Overview

XY2-100 transfers position setpoints from a controller to a deflection system (scan head). It is synchronous serial:

- The controller drives a continuously running clock, a word-synchronization signal and one data line per axis.
- One word per axis is 20 bits long. All axes are transferred at the same time on their own data lines, sharing clock and SYNC.
- At the standard clock of 2 MHz one word takes 10 µs, so up to 100 kwords/s per axis.
- The scan head may report back: S1 defines a single STATUS level; S4 defines one serial status channel per axis that uses the same clock and SYNC (§7).

**XY2-200** is the same protocol with a clock of up to 4 MHz (S5). **XY2-100-E** and **XY2-200-E** (S4, S5) keep the signals, the 20-bit word length, the clock edges and the SYNC framing. They add:
- an 18-bit position word and a command word towards the scan head (§4.2, §4.3);
- serial status channels, one per axis, with selectable word formats (§7.2);
- a third axis (Z).

Each signal is a differential pair (`+`/`−`). This spec describes each signal as one single-ended logic level, active high: `1` means the `+` line is high relative to the `−` line. Converting between the differential pair and this logic level (line driver or receiver, or a swapped pair) belongs to the electrical layer, which is not part of this spec (§9).

## 3. Signals

| Signal | Other names | Direction | Description |
|--------|-------------|-----------|-------------|
| SENDCK | CLOCK (S2), CLK (S4) | controller → scan head | Continuously running clock |
| SYNC | — | controller → scan head | Marks the word boundaries |
| CHANNEL_X | CHANNELX (S1), CHAN1 (S2), X (S4) | controller → scan head | Words for the X axis |
| CHANNEL_Y | CHANNELY (S1), CHAN2 (S2), Y (S4) | controller → scan head | Words for the Y axis |
| CHANNEL_Z | Z (S4) | controller → scan head | Words for the Z (focus) axis; XY2-100-E only |
| X_STAT, Y_STAT, Z_STAT | — | scan head → controller | Serial status channel per axis (§7.2); S4 only |
| STATUS | — | scan head → controller | Single status level (§7.1); S1 only |

Axis naming differs between vendors. S4 calls X the axis whose mirror the laser hits first and notes that other vendors call that axis Y. The protocol itself treats all axis channels the same.

## 4. Words towards the scan head

Every word has 20 bits, numbered 19 down to 0 (as in S4). Bit 19 is sent and received first, bit 0 last. (S1 numbers the same positions 1 to 20 in time order, so S1 position 1 is bit 19.)

The parity bit P (bit 0) is computed over bits 19 to 1, that is over the type bits and the data. Even parity makes the number of `1`s in all 20 bits even; odd parity makes it odd. (S5 computes it this way; S3 computes it over the data bits only, which gives the opposite P for a 16-bit position word.)

The type bits at the start of a word and the parity rule identify the word type:

| Type | Bits 19–17 | Bits 16–1 | Bit 0 | Defined in |
|------|----------|-----------|--------|------------|
| 16-bit position | `0 0 1` | D15..D0 | P, even | S1, S2, S4, S5 |
| 18-bit position | `1`, then D17 D16 | D15..D0 | P, odd | S4, S5 |
| Command | `1 1 1` | command code (8 bits), then parameter (8 bits) | P, even | S4, S5 |

No other combination of type bits and parity is defined. Plain XY2-100 (S1, S2) defines only the 16-bit position word. How a receiver reacts to a word that does not match its supported types (ignore it, flag an error, keep the last position) is device behavior and not part of the protocol.

### 4.1 16-bit position word

- Bits 19–17 = type bits `001`; S1 calls this value "motor setpoint value".
- Bits 16–1 = D15..D0, an unsigned number, 0 to 65535 (S1 calls it "offset binary", S4 "unsigned integer").
- Bit 0 = P with even parity.

### 4.2 18-bit position word (XY2-100-E)

- Bit 19 = `1`, bits 18–1 = D17..D0 as an unsigned number (0 to 262143), bit 0 = P with **odd** parity.

### 4.3 Command word (XY2-100-E)

- Bits 19–17 = `111`, bits 16–9 = 8-bit command code, bits 8–1 = 8-bit parameter, bit 0 = P with even parity.
- An 18-bit position word whose D17 and D16 are both `1` starts with the same three bits. Only the parity rule tells the two apart: a receiver reads such a word with even parity as a command and with odd parity as a position. A single bit error on such a word therefore cannot be detected; it turns the word into the other type (S4, S5).
- The command codes and what they do are product specific and not part of this spec (§9).

### 4.4 Mixing word types

Word types may follow in any order on each axis (S4). During a command word no position is transferred for that axis.

## 5. Framing (SYNC)

- SYNC is high for bits 19 to 1 and low for bit 0 (P). The low SYNC marks the last bit of a word. A rising SYNC marks bit 19 of the next word. S4 describes SYNC as the latch signal of the word.
- SYNC changes on the same clock edge as the data lines (§6), so a receiver samples it like a data bit.
- Words may follow back to back (SYNC low for exactly one bit period, as in the diagrams of S1, S2 and S4), which gives the maximum word rate. Words may also be separated by gaps: SYNC stays low for more than one bit period while the clock keeps running (S3, S4 "isolated frame"). The data lines carry no information during a gap.
- The status channels use the same SYNC to delimit their words (§7.2).

## 6. Clock and timing

| Parameter | Value | Source |
|-----------|-------|--------|
| Clock frequency, XY2-100 | 2 MHz (500 ns per bit, 10 µs per word) | S1, S2 |
| Clock frequency, XY2-200 | up to 4 MHz | S5 |
| Clock frequency, SS-III heads | up to 10 MHz, 4 MHz recommended | S4 |
| Clock duty cycle | not specified by the sources; set once for a link and constant during operation | — |
| Words towards the scan head: data and SYNC change | on the rising clock edge | S1, S2, S4 |
| Words towards the scan head: sampled by the scan head | on the falling clock edge | S1, S2, S5 |
| Status channel words: data change | on the falling clock edge, half a clock period after the corresponding bit towards the scan head | S4 |
| Status channel words: sampled by the controller | on the rising clock edge | S5 |
| Data-in setup time tDS | min 50 ns, before the falling (sampling) clock edge | S1, S2 (2 MHz) |
| Data-in hold time tDH | min 100 ns, after the falling (sampling) clock edge | S1, S2 (2 MHz) |

Data that changes at the rising edge is stable from there until the next rising edge. Setup is therefore limited by the high time of the clock and hold by its low time. At 2 MHz with a 50 % duty cycle, each is 250 ns, well above tDS and tDH. S4 gives no setup or hold times for faster clocks.

The clock runs continuously, also between words ("continuously running clock", S1, S2).

## 7. Status from the scan head

The sources describe two different ways for the scan head to report status, and some scan heads report none (S2). What the status means is vendor specific (§9).

### 7.1 STATUS level (S1)

STATUS is a single level, not synchronized to SENDCK. S1 defines `0` as "scan head working normally" and `1` as "at least one of its error or warning conditions is present".

### 7.2 Serial status channels (S4)

There is one status channel per axis, framed by the controller's SYNC and clock (§5, §6). Each status word has 20 bits. The controller chooses which content and format the scan head sends, using a command word (§4.3). The format is therefore known to the controller and is not marked in the word itself. S4 defines three formats:

| Format | Layout, bit 19 → bit 0 |
|--------|------------------------|
| 16-bit | `0 1`, D15..D0, `0 0` |
| 16-bit, downward compatible | `1 1`, D15..D0, `0 0` |
| 18-bit | `1`, D17..D0, `0` |

Status words have no parity bit; the trailing bits are `0`.

## 8. Variants found in practice

| Variant | Description | Source |
|---------|-------------|--------|
| Gaps between words | S3 sends one word, then keeps toggling the clock with SYNC low for a fixed delay (50 µs) before the next word. | S3 |
| Parity over data only | S3 computes P over the 16 data bits only (§4). | S3 |
| Status reporting | Single STATUS level (S1), serial status channels (S4), or none (S2). | S1, S2, S4 |
| Number of axes | Two axes (S1, S2), three axes (S4). | S1, S2, S4 |
| Clock frequency | 2 MHz (S1, S2), up to 4 MHz (S5), up to 10 MHz (S4). The word format is the same. | S1, S2, S4, S5 |
| Repeated positions | Some controllers send each position twice in a row; S4's scan heads can be set to ignore the repeat. | S4 |

## 9. Out of scope

- Electrical layer: differential driver standard, levels, termination, cable and connector pinout (S1, S2 and S4 use different connectors).
- What a scan head does with a word: the physical meaning of a position value (center, direction, field size), servo behavior, interpolation, settling time, and its reaction to words it does not support.
- Product-specific command codes and status contents of XY2-100-E (S4 §4), apart from the word formats in §4.3 and §7.2. This includes the meaning of the bits in a status word.
- The 20-bit variant "XY3-100" (S6): no source describes its word format.
- Other scan head interfaces that are not XY2-100 compatible, such as SL2-100 (SCANLAB) and GSBus (Novanta).

## 10. Terminology

| Term | Meaning |
|------|---------|
| Controller | Sender of setpoints (scan card, laser controller) |
| Scan head / deflection system | Receiver: the galvanometer scanner with its servo electronics |
| Word | One 20-bit transfer on one axis channel (S4: "frame") |
| Frame | One SYNC cycle: one word on every axis channel and, in the same cycle, one status word on every status channel. All channels share SYNC, so S4's "frame" of each channel is part of it |
| Type bits | The first bits of a word towards the scan head (from bit 19) that identify its type (S1: "control word C2..C0") |
| Setpoint / position | Position value D15..D0 or D17..D0 |
| Status channel | Serial channel from the scan head to the controller, one per axis (S4: "feed-back channel") |
| Gap | Time between two words in which SYNC stays low for more than one bit period |

## Change history

| Rev | Date | Change | Approval |
|-----|------|--------|----------|
| 0.1 | 2026-12-01 | First draft from S1, S2 and S3 | — |
| 0.2 | 2026-12-01 | Added XY2-100-E from S4: 18-bit position and command words, Z axis, serial status channels, faster clock | — |
| 0.3 | 2026-12-01 | Added S5 (sigrok) and S6 (Aerotech), XY2-200 clock, single-ended active-high signal model; status bit meanings and non-compatible interfaces out of scope | — |
| 0.4 | 2026-12-01 | Open points decided with the user: parity over all bits before P (A-1), setup/hold from the falling edge (A-2), gaps allowed (A-5), duty cycle fixed per link (A-6), status sampled on rising edge and no status parity (A-7, A-8). Proposed: undefined word types and position meaning are device behavior (A-3, A-4). Q-1…Q-4 closed (no DUT source, no further sources, S4's second 16-bit type ignored, XY3-100 out of scope). | — |
| 0.5 | 2026-12-01 | Bit numbering 19 down to 0 (bit 19 first); axis data signals renamed CHANNEL_X/Y/Z | approved by the user 2026-12-01 (incl. A-3/A-4 handling) |
| 0.6 | 2026-12-09 | Terminology: "Frame" for one SYNC cycle across all channels (used by the VVC design instead of "word slot") | User, 2026-12-09 (Q-29) |
| 0.7 | 2026-12-10 | Section 2: the list of XY2-100-E additions names the serial status channels themselves, not only their word formats (wording; no change in content) | User, 2026-12-10 |
