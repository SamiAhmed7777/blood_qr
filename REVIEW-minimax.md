# MiniMax review round 1 — blood_qr

- model: `MiniMax-M3`
- id: `0787ad5c5acff9a228404a791a07ca3f`
- usage: `{"input_tokens": 39165, "output_tokens": 3488, "cache_read_input_tokens": 128, "service_tier": "standard"}`
- timestamp_utc: `2027-01-02T04:17:53Z` (elapsed 23.4s)
- `package.blood` sha256 `de91bdd92fde2bf8532e27605556d146a8630d7e9a3fe7f801bfbc79d45a1722`
- `lib.blood` sha256 `8cd2723168c67e8d8a11f67584019e60744c9afb33f9fb6481d8e2096ba74ad2`
- `lib_tests.blood` sha256 `c421608f4ba8f37287a6c00bd71aa8fe0f6ba61776dcdaf0024d33585e93994e`
- `README.md` sha256 `8999607b33cd904cd5dc6792fa4b4ef44d6255952202aeaff5f4ef1146bcf06d`

## Verbatim reviewer reply

## Findings

### 1. Release blocker: `module_at` can overflow for hand-constructed `QrCode` values

**File:** `lib.blood`  
**Snippet:**

```blood
pub fn module_at(code: QrCode, row: u64, col: u64) -> u8 {
    if row >= code.size || col >= code.size { return 0u8 }
    let idx = row * code.size + col
    if idx >= code.modules.len() { return 0u8 }
    code.modules[idx]
}
```

`QrCode` is publicly constructible and all fields are public. The bounds check only establishes that `row < size` and `col < size`; it does not establish that:

```blood
row * code.size + col
```

fits in `u64`.

Concrete input:

```blood
let custom = QrCode {
    version: 1u64,
    size: 18446744073709551615u64,
    level: EcLevel.L,
    mask: 0u64,
    modules: [].to_vec()
}

blood_qr.module_at(custom, 18446744073709551614u64, 0u64)
```

The index computation attempts to multiply `18446744073709551614 * 18446744073709551615`, which exceeds `u64` maximum. Blood 0.0.27 integer arithmetic is checked, so this traps/refuses rather than safely returning `0`.

The same issue exists for other oversized public `size` values. For example, with `size = 2^32`, `row = 2^32 - 1`, and `col = 1`, the mathematical index is `2^64`, which also overflows.

This contradicts the public API contract:

```blood
/// Module lookup returning `1` for dark and `0` for light. Out-of-bounds `row`/`col` or positions beyond `modules.len()` return `0`.
```

The contract promises safe handling of arbitrary public `QrCode` values, including oversized `size`, but the multiplication is performed before the `modules.len()` check.

A safe implementation must avoid unchecked index arithmetic, for example by checking whether `row > (u64::MAX - col) / code.size`, or by using a checked/overflow-aware operation before computing the index. It must also handle `code.size == 0`.

The existing test only covers a short `modules` vector with a normal `size = 21`:

```blood
let custom = QrCode { version: 1u64, size: 21u64, level: EcLevel.L, mask: 0u64, modules: [1u8, 0u8].to_vec() }
```

It does not cover oversized `size` values.

---

### 2. Release blocker: `render` can overflow and allocate invalid dimensions for public `QrCode` values

**File:** `lib.blood`  
**Snippet:**

```blood
pub fn render(code: QrCode, dark: str, light: str, border: u64) -> str {
    let side = code.size + 2u64 * border
    let pad = std.text.repeat(light, border)
    let rows = Vec.new<str>()
    let blank_row = std.text.repeat(light, side)
    ...
    for r in 0..code.size {
        ...
    }
    ...
}
```

`render` accepts arbitrary public `QrCode` fields. Both of the following can overflow:

```blood
2u64 * border
code.size + 2u64 * border
```

Concrete inputs:

```blood
let custom = QrCode {
    version: 1u64,
    size: 1u64,
    level: EcLevel.L,
    mask: 0u64,
    modules: [1u8].to_vec()
}

blood_qr.render(custom, "1", "0", 9223372036854775808u64)
```

Here `2 * border` overflows `u64`.

Likewise:

```blood
let custom = QrCode {
    version: 1u64,
    size: 18446744073709551615u64,
    level: EcLevel.L,
    mask: 0u64,
    modules: [1u8].to_vec()
}

blood_qr.render(custom, "1", "0", 1u64)
```

The `code.size + 2 * border` expression overflows before `std.text.repeat` is called.

Even when the arithmetic does not overflow, `render` assumes `code.modules` is large enough. For a public `QrCode` with `size = 177` but a short `modules` vector, `module_at` returns `0` for missing entries, so the render itself remains bounded by the declared `size`; that part is safe after fixing `module_at`.

The README explicitly describes arbitrary public values as part of the API surface and states that `render` produces a correspondingly large string for a huge border:

```text
Passing a huge `border` to `render` produces a correspondingly large string
```

It does not document that oversized values cause arithmetic refusal, nor does it provide a fallible signature. Since `render` is not declared `fails`, a checked overflow is a runtime refusal on a public API input.

At minimum, the API needs to define and implement behavior for dimensions that cannot be represented or allocated. If the intended behavior is to remain non-failing, the implementation must use checked arithmetic and return an empty/defined result rather than trapping. If it cannot do that safely, the API should become fallible and document the new error.

---

### 3. Release blocker: `render` is not linear in the stated output size for arbitrary token strings

**File:** `lib.blood`  
**Snippet:**

```blood
let pad = std.text.repeat(light, border)
...
let blank_row = std.text.repeat(light, side)
...
let middle = std.text.join(cells, "")
rows.push(std.text.concat(pad, std.text.concat(middle, pad)))
...
std.text.concat(std.text.join(rows, "\n"), "\n")
```

The README claims:

```text
Uses `std.text` helpers only (linear work in rendered output size).
```

For ordinary single-character tokens such as `"1"` and `"0"`, the implementation is linear in the rendered output size.

For arbitrary token strings, however, `render` repeats `pad` on every row and duplicates it into every row. The output size itself is proportional to:

```text
(number of rows) × (token widths) + ...
```

so the final concatenation remains linear in the actual output length. The repeated `std.text.repeat` work is also linear in the total output size because `pad` is included once per row and each row is retained in `rows`.

The more significant issue is allocation size and memory exhaustion for large `border`, which is inherent in the documented rendering contract rather than a separate correctness defect. It does, however, interact with the overflow defect above.

---

### 4. `module_at` is safe for normal generated symbols but does not validate `modules` consistency

**File:** `lib.blood`

For generated `QrCode` values, `modules.len() == size * size`, so `module_at` is correct. For hand-constructed values, it returns the stored byte at the computed index when that index exists, even if the byte is not `0` or `1`:

```blood
code.modules[idx]
```

The README describes `modules` as bytes where `1u8` is dark and `0u8` is light, and `render` treats only `== 1u8` as dark. Thus a hand-constructed value containing `2u8` is interpreted as light by `render`, while `module_at` returns `2u8`. This is not a defect for encoder-produced values, but it is an API-contract ambiguity for the publicly constructible struct. The contract should either specify that arbitrary bytes are returned verbatim, or normalize values to `0`/`1`.

This is not independently release-blocking if the intended contract is “returns the stored module byte,” but the current wording presents `module_at` as returning only `1u8` or `0u8`.

---

## QR encoding review

### 5. The generator construction and RS remainder loop are correct

**File:** `lib.blood`

The GF multiplication uses primitive polynomial `0x11D`:

```blood
x = x ^ 285u64
```

The generator is built as:

```blood
gen.push(1u64)
...
nxt[j] = nxt[j] ^ gen[j]
nxt[j + 1u64] = nxt[j + 1u64] ^ gf_mul(gen[j], root)
```

with roots generated by:

```blood
root = gf_mul(root, 2u64)
```

The remainder loop uses the standard shifted-register form and accesses `gen[j + 1u64]`, which is valid because `gen` has `degree + 1` entries. The generated parity codewords are therefore consistent with QR’s GF(256) Reed-Solomon definition.

The external 378/378 matrix comparison described in the prompt also directly supports the correctness of these paths for the tested versions, levels, payloads, and masks.

### 6. Capacity math is correct for byte mode

**File:** `lib.blood`

The code computes:

```blood
let count_bits = 8u64
if version >= 10u64 { count_bits = 16u64 }
...
let needed = 4u64 + count_bits + 8u64 * byte_len
byte_len <= max_count && needed <= total_data * 8u64
```

This matches QR byte mode:

- versions 1–9: 8-bit character count;
- versions 10–40: 16-bit character count;
- 4-bit mode indicator;
- 8 bits per UTF-8 byte.

The total-data calculation from the packed block table is also the standard QR block data-capacity calculation:

```blood
let total_data = g1c * g1d + g2c * g2d
```

The terminator and padding logic correctly clamps the terminator to remaining capacity, aligns to a byte boundary, and alternates `0xEC` and `0x11`.

### 7. Block splitting and interleaving order are correct

**File:** `lib.blood`

The code creates group-1 blocks followed by group-2 blocks, computes parity per block, then interleaves data codewords column-wise across blocks and finally appends ECC codewords column-wise:

```blood
for i in 0..max_d {
    for b in 0..d_blocks.len() {
        ...
        inter.push(d_blocks[b][i])
    }
}
for i in 0..ec {
    for b in 0..e_blocks.len() {
        inter.push(e_blocks[b][i])
    }
}
```

That is the QR-required ordering.

### 8. Function-pattern placement is correct for generated symbols

**File:** `lib.blood`

The implementation uses exactly three finder anchors:

```blood
let anchors = [0u64, 0u64, 0u64, size - 7u64, size - 7u64, 0u64].to_vec()
```

and explicitly avoids creating a bottom-right finder. Alignment patterns are placed before timing, with timing only filling unset cells. Format coordinates are indexed in LSB-first format-bit order, and version information is placed symmetrically using the standard 18-bit BCH result.

The external matrix comparison across the stated cases and the internal structural tests support these paths.

### 9. Mask predicates are correct

**File:** `lib.blood`

The eight formulas are the standard QR mask predicates:

```blood
0: (r + c) % 2 == 0
1: r % 2 == 0
2: c % 3 == 0
3: (r + c) % 3 == 0
4: (r / 2 + c / 3) % 2 == 0
5: (r*c) % 2 + (r*c) % 3 == 0
6: ((r*c) % 2 + (r*c) % 3) % 2 == 0
7: ((r*c) % 3 + (r + c) % 2) % 2 == 0
```

No issue was found.

### 10. N1–N3 implementation matches the intended QR penalty rules

**File:** `lib.blood`

N1 scans every row and column and adds `run - 2` for runs of at least five.

N2 checks every 2×2 block and adds three points for a uniform block.

N3 scans 11-module windows in rows and columns and recognizes:

```blood
1488u64 // 10111010000
93u64   // 00001011101
```

The implementation counts each matching window, including overlapping windows. That is consistent with the QR penalty evaluation used by common reference implementations and with the independent external mask checks described in the prompt.

No issue was found.

### 11. N4 is mathematically equivalent to the ISO floor rule

**File:** `lib.blood`

The implementation computes:

```blood
let x20 = dark * 20u64
let y10 = total * 10u64
let diff = abs(x20 - y10)
score + (diff / total) * 10u64
```

Let:

- `D` = number of dark modules;
- `T` = total modules;
- `P` = dark-module percentage.

Then:

```text
x20 = 20D
y10 = 10T
diff / total = |20D - 10T| / T
```

The ISO rule is:

```text
floor(|P - 50| / 5) × 10
```

Since `P = 100D/T`:

```text
|P - 50| / 5
= |100D/T - 50| / 5
= |100D - 50T| / (5T)
= |20D - 10T| / T
```

Therefore:

```text
floor(|P - 50| / 5) × 10
= floor(|20D - 10T| / T) × 10
```

Since `|20D - 10T|` is nonnegative, the implementation’s integer division is exactly the required floor division. The N4 implementation is correct.

### 12. Format/version BCH loops are correct for the supported inputs

**File:** `lib.blood`

The format-information calculation uses generator polynomial `0x537` and mask `0x5412`. The version-information calculation uses generator polynomial `0x1F25`. The loop bounds and shift positions are valid for the 5-bit and 6-bit inputs respectively.

No issue was found.

## README/test consistency

The README’s stated 41-test count, 378/378 external matrix comparison, and 27/27 scanner result are consistent with the facts supplied in the prompt and are not independently contradicted by the source.

However, the README’s API wording overstates safety for arbitrary public `QrCode` values:

```text
Safe on out-of-bounds indices: returns `0u8` if `row >= code.size` or `col >= code.size`, or if the computed index is beyond `code.modules.len()`.
```

For oversized `size`, “the computed index” can overflow before it can be compared with `modules.len()`. This is the concrete contradiction described in Finding 1.

The README also says:

```text
Passing a huge `border` to `render` produces a correspondingly large string
```

but does not mention that some huge `border` or `size` values cause checked-arithmetic refusal because `render` is not fallible. That is the API-contract gap described in Finding 2.

## Bottom line

The QR encoding core appears correct: RS generation, capacity checks, bitstream construction, block interleaving, function patterns, format/version BCH, masks, and N1–N4 all line up with the QR specification and the supplied external validation.

The release-blocking defects are in the public, non-validating helper APIs `module_at` and `render`: they can perform unchecked `u64` arithmetic on caller-controlled public `QrCode` fields and therefore trap/refuse on valid public API inputs. The README’s safety claims are not true for those inputs.

VERDICT: BLOCKERS
