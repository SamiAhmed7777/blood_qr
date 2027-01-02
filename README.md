# blood_qr

QR Code Model 2 encoder (byte mode) in pure [Blood](https://github.com/anomalyco/blood) **0.0.27**:
UTF-8 input to a `QrCode` module matrix, with Reed-Solomon error correction, versions `1..=40`,
error-correction levels `L`, `M`, `Q`, `H`, masks `0..=7`, automatic version selection, automatic
ISO penalty mask selection, and plain-text rendering with a quiet zone.

No external dependencies and no capabilities (`needs`) required.

## Status: pre-alpha, unaudited

Small, focused library — **pre-alpha, unaudited**. Blood 0.0.27 itself is pre-alpha. Verify encoded
symbols with the barcode readers you actually care about before relying on this for payments,
access, or mission-critical labels.

## Install

```bash
blood pkg add github:SamiAhmed7777/blood_qr@v0.2.0
```

Package name and namespace: `blood_qr`.

Why `v0.2.0` for the first real encoder: the repository's `v0.1.0` tag was an early placeholder
scaffold that only exported a greeting stub. Tags are immutable; `v0.2.0` is the first release with
the real encoder.

## Verification (Blood 0.0.27)

- `blood check`: **`ok: check`** (exit 0).
- `blood lint`: **`ok: 0 lint findings`** (0 warnings, 0 advice).
- Fresh tests with `BLOOD_NO_VERDICT_CACHE=1 blood test` (run on an isolated copy containing only
  `package.blood`, `lib.blood` and `lib_tests.blood`):
  **`ok listed=0 picked=42 executed=42 passed=42 failed=0 skipped=0 refused=0`** (42 tests passing).
- What the 42 tests pin (all through the public API):
  - 29 complete symbol matrices generated with `python-qrcode` (`QRData` in `MODE_8BIT_BYTE`, forced
    `version`, forced `mask_pattern`), compared character-for-character via `render(code, "1", "0", 0u64)`
    with a trailing newline. Those matrices span the 13 versions `1, 2, 3, 4, 5, 6, 7, 9, 10, 14, 20, 35, 40`,
    all four EC levels, all eight masks (0 through 7 all asserted at version 3-Q, plus individual masks at
    the other versions), exact-capacity fills, UTF-8 multibyte strings, two-group Reed-Solomon block shapes
    (`v5-Q` and `v20-M`), the `v9` to `v10` character-count width change, and BCH version information (`v7+`).
  - An exhaustive structural sweep of every version `1..=40` crossed with every level `L/M/Q/H`
    (160 encoded symbols), plus exact alignment-pattern checks (`v2`, `v7`, `v14`, `v35`), full row 6 and
    column 6 checks (`v1`, `v7`, `v14`), exact 7x7 finder patterns, separators and dark module, and a
    regression check that the bottom-right corner has no phantom fourth finder pattern.
  - Capacity and validation boundaries: exact `v1` byte capacities for L/M/Q/H, UTF-8 byte length versus
    character count, `v9-L` 230-byte boundary versus `v10`, `v40` maximum capacities and `TooLong` overflow
    for all levels, `InvalidVersion` (0 and 41), `InvalidMask` (8 and `u64` max), validation precedence
    (`InvalidVersion` before `InvalidMask` before `TooLong`), `module_at` bounds and overflow safety (including
    hand-built `QrCode` values with `size` equal to `0`, `u64::MAX`, or `2^32` and short `modules` vectors), non-binary
    byte normalization agreement between `module_at` and `render`, `render` quiet-zone geometry (including
    `border = 2000`), determinism across all three constructors, and the README example statements below.
- Development-time external cross-checks (run before packaging on the compiled Blood binary; **not**
  re-run by `blood test` or by `blood_judge_probe.sh`, which are pure Blood and need no Python):
  - Differential matrix check against `python-qrcode`: **378/378** Blood outputs matched `python-qrcode`'s
    module matrix bit-for-bit (comparing each symbol against `python-qrcode` at that symbol's mask) with
    **0** unexpected errors. For auto-mask symbols, the chosen mask also matched an independent Python
    computation of the minimum ISO N1–N4 penalty over all eight candidate `python-qrcode` matrices
    (smallest mask index on ties).
  - Independent real-world decoding with `zxing-cpp` on bitmap images rendered from Blood `render`
    output (quiet zone `4`): **27/27** non-empty payloads decoded to their exact original text and were
    identified as QR Code (covering plain ASCII, URLs, accented Latin, emoji, Cyrillic, Japanese, Chinese,
    masks 0 through 7, EC levels L/M/Q/H, exact version/mask encodes, auto encodes, and versions up to 40).
    An additional empty-string symbol encoded cleanly and matched `python-qrcode` bit-for-bit, but
    `zxing-cpp` returns no result for an empty decoded payload, so it is not included in that count.
- Evidence files in this repository:
  - `REVIEW-minimax.md`, `REVIEW-minimax-r2.md`, `REVIEW-minimax-final.md` — independent MiniMax review
    transcripts saved with model, message ID, usage, UTC timestamp and reviewed file SHA-256s.
    `REVIEW-minimax-final.md` reviews the exact bytes in this release and records `VERDICT: NO_BLOCKERS`.
  - `blood_judge_probe.sh` — isolated verification script that copies the `.blood` sources and docs to
    a temporary directory and runs `blood check`, `blood lint` (asserting `ok: 0 lint findings`) and
    `BLOOD_NO_VERDICT_CACHE=1 blood test`, asserting `failed=0`, `skipped=0`, `refused=0`, and asserting
    that `executed`, `passed`, the `test "` declaration count in `lib_tests.blood`, and the `executed=N`
    figure in this section all equal 42, and that the SHA-256 of `package.blood`, `lib.blood`,
    `lib_tests.blood` and `README.md` match `REVIEW-minimax-final.md`.

## Example

Use the statements below inside a test block (where `?` is allowed without a `fails` clause) or in a
function that propagates `QrError`:

```blood
// Choose smallest version and best ISO-penalty mask at error-correction level Q
let code = blood_qr.encode("https://blood-lang.org", EcLevel.Q)?
assert code.version == 3u64
assert code.mask == 2u64

// Symbol geometry: version v has side size = 17 + 4*v
assert code.size == 17u64 + 4u64 * code.version
assert code.modules.len() == code.size * code.size
assert blood_qr.module_at(code, code.size - 8u64, 8u64) == 1u8

// Render as text with the standard 4-module quiet zone border
let art = blood_qr.render(code, "##", "  ", 4u64)
assert art.len() > 0u64

// Fixed version and mask when integrating with an existing layout
let fixed = blood_qr.encode_masked("HELLO", EcLevel.M, 1u64, 3u64)?
assert fixed.version == 1u64
assert fixed.size == 21u64
```

These exact statements run verbatim inside the test named
`"README example scenario runs and verifies as documented"` in `lib_tests.blood`.

## Public API (namespace `blood_qr`)

Types:
- `pub enum EcLevel` (`@derive(Copy, std.Eq)`): variants `L`, `M`, `Q`, `H` (unit variants, no payload).
  Correspond to QR error-correction levels Low (~7% recovery), Medium (~15%), Quartile (~25%) and High (~30%).
- `pub enum QrError` (`@derive(Copy)`): variants `TooLong`, `InvalidVersion`, `InvalidMask`
  (unit variants, no fields).
- `pub struct QrCode`:
  - `pub version: u64` — QR Model 2 version `1..=40`.
  - `pub size: u64` — matrix side length in modules (`17 + 4 * version`, i.e. `21` for version 1 through `177` for version 40). Does not include quiet zone.
  - `pub level: EcLevel` — error-correction level used.
  - `pub mask: u64` — data mask number `0..=7` actually applied to this symbol (and encoded in its format info bits).
  - `pub modules: Vec<u8>` — `size * size` bytes in row-major order: `modules[row * size + col]` is `1u8` for a dark module and `0u8` for a light module. Quiet zone is not included.

Functions:
- `pub fn encode(text: str, level: EcLevel) -> QrCode fails { QrError }`
  - Encodes the **UTF-8 bytes** of `text` in byte mode.
  - Selects the **smallest** version `1..=40` whose byte capacity fits `text`, then evaluates all eight masks (`0..=7`) and selects the one with minimum ISO penalty.
  - Fails with `QrError.TooLong` only when the UTF-8 byte string does not fit version 40 at `level`.
- `pub fn encode_version(text: str, level: EcLevel, version: u64) -> QrCode fails { QrError }`
  - Encodes at the exact requested `version` (`1..=40`), choosing the minimum-penalty mask.
  - Fails with `QrError.InvalidVersion` if `version < 1` or `version > 40`; otherwise fails with `QrError.TooLong` if `text` does not fit `version` at `level`.
- `pub fn encode_masked(text: str, level: EcLevel, version: u64, mask: u64) -> QrCode fails { QrError }`
  - Encodes at exact `version` and exact `mask` (`0..=7`) — deterministic, and bit-identical to `python-qrcode` for the same `(text UTF-8 bytes, level, version, mask)` in byte mode.
  - Validation order is exact: `version` out of `1..=40` → `QrError.InvalidVersion`; then `mask > 7` → `QrError.InvalidMask`; then capacity overflow → `QrError.TooLong`. So `(version = 0, mask = 8)` reports `InvalidVersion`, and `(version = 1, mask = 8)` on an oversized string reports `InvalidMask`.
- `pub fn module_at(code: QrCode, row: u64, col: u64) -> u8`
  - Returns `1u8` when `modules[row * size + col]` is `1u8`, and `0u8` otherwise. Encoder-produced matrices contain only `0u8` and `1u8`; non-binary bytes in a hand-constructed `QrCode` normalize to `0u8`, matching `render`'s dark predicate.
  - Total and overflow-free on every `u64` input: returns `0u8` if `row >= code.size`, `col >= code.size`, `code.size == 0` (checked before any division, so never divides by zero), `modules` is empty, or the `(row, col)` cell lies beyond `modules.len()`. Never overflows `u64` even when `code.size` and `row` are near `u64::MAX` (index bounds are established by division before multiplication).
- `pub fn render(code: QrCode, dark: str, light: str, border: u64) -> str`
  - Renders each module as one `dark` or `light` token string (no separator between tokens): `dark` when `module_at(code, row, col) == 1u8`, `light` otherwise.
  - Surrounds the symbol on all four sides with `border` modules of `light`: each output line contains `size + 2 * border` tokens, and there are `size + 2 * border` lines.
  - Lines are joined by `"\n"` with a single trailing `"\n"`. So `render(c, "1", "0", 0u64)` produces `size` lines of `size` characters (`0` or `1`), each of length `size`, plus a trailing newline.
  - Uses `std.text` helpers only and performs no `border` arithmetic itself (`border` is used only as a repetition and loop count); work is linear in the output string's byte length. Non-fallible (returns `str`, no `fails`), so the rendered string must fit in available memory. No image encoding, file I/O, or capabilities.

## How it encodes (ISO/IEC 18004 subset)

- **Mode & character count:** byte-mode indicator `0100` (`4` in 4 bits), followed by UTF-8 byte count in
  8 bits for versions `1..=9` and 16 bits for versions `10..=40`. Lengths are byte counts, not Unicode scalar counts.
- **Terminator & padding:** up to 4 zero bits (clamped to remaining capacity), zero bits to the next byte
  boundary, then alternating pad bytes `0xEC` (236) and `0x11` (17) until data codewords are filled.
- **Reed-Solomon ECC:** GF(256) with primitive polynomial `x^8 + x^4 + x^3 + x^2 + 1` (`0x11D`) and generator
  base `α = 2`, roots `α^0 .. α^(ec-1)`. Data is split into group 1 (`g1c` blocks of `g1d` bytes) and group 2
  (`g2c` blocks of `g2d` bytes), each block gets `ec` ECC codewords, and codewords are interleaved data-first
  then ECC. Block parameters are baked in from ISO/QR reference tables for all 40 versions and 4 levels.
- **Function patterns:** three finders and separators at `(0, 0)`, `(0, size - 7)`, `(size - 7, 0)` (never
  bottom-right); alignment patterns at ISO alignment centers (drawn before timing so timing never blocks
  them); timing on row 6 and column 6; BCH(15,5) format information with mask `0x5412` for both EC level and
  chosen mask; BCH(18,6) version information for version >= 7; always-dark module at `(size - 8, 8)`.
- **Placement & masking:** two-column upward/downward zigzag stripes from the right (skipping column 6),
  unreserved modules only; each of the 8 mask predicates XORed with data modules only. Format bits are written
  for each candidate mask before penalty scoring.

### Mask choice note (why auto mask can differ from `python-qrcode` default)

`blood_qr` computes N1–N4 penalties on the **complete candidate symbol**, including that candidate's format
information bits (and dark module). `python-qrcode`'s default mask loop scores candidates during its internal
`test=True` pass where format bits are not yet placed, so `blood_qr.encode`/`encode_version` can choose a
different mask number than `python-qrcode` on some inputs. Both are valid QR symbols for their selected masks
and decode identically for the same payload. To compare bit-for-bit with `python-qrcode`, pass `mask_pattern=m`
to `python-qrcode` and `m` to `encode_masked` — those are bit-identical.

## What this package does NOT do

- **No decoding or scanning.** It encodes text into a module matrix; it does not read barcodes, camera
  frames, or image files, and does not correct damaged modules when reading.
- **Byte mode only.** No compact numeric, alphanumeric or Kanji segments, no ECI header, no FNC1 mode, no
  structured append (multi-symbol chaining). Non-ASCII strings are emitted as raw UTF-8 bytes in byte mode;
  readers with UTF-8 byte-mode text detection (such as `zxing-cpp` and modern phone cameras) decode them
  cleanly, but byte-to-text interpretation of non-ASCII bytes ultimately follows the scanner's convention.
- **QR Model 2 only.** No Micro QR, no rMQR (rectangular micro QR), no Model 1.
- **Text rendering only.** No PNG/SVG/JPEG/PDF writer, no raster scaling or pixel output, no color/rounded-module
  styling and no logo/artwork overlay. Quiet zone width is chosen by the caller through `render`'s `border`
  argument — `4` modules is the ISO recommendation and is used for readability in examples. `render` is non-fallible and materializes the whole
  string in memory (`size + 2*border` lines of `size + 2*border` tokens plus newlines), so `border` and a
  hand-constructed `code.size` must both be chosen so the result fits in available RAM; `render` itself performs
  no `2*border` multiplication and all module reads go through overflow-safe `module_at`.
- **No network, files or environment access.** The package performs pure in-memory computation and declares
  no `needs` capabilities.
