# MiniMax review round 2 — blood_qr

- model: `MiniMax-M3`
- id: `0787aff2d398e4a0b591b02885a546ac`
- usage: `{"input_tokens": 39946, "output_tokens": 1096, "cache_read_input_tokens": 128, "service_tier": "standard"}`
- timestamp_utc: `2027-01-02T04:28:40Z` (elapsed 6.9s)
- `package.blood` sha256 `de91bdd92fde2bf8532e27605556d146a8630d7e9a3fe7f801bfbc79d45a1722`
- `lib.blood` sha256 `f22d5e636eabc67d8cbd17e90cd7c49c9cbb96c5e43586a05346a923d7396609`
- `lib_tests.blood` sha256 `7fc5a2901a90743f2971c2de397d66605641660c90fde55b38610a0bb2c72103`
- `README.md` sha256 `48da7b39c86b3f111bda51109f4a423f567bfb5b9410774e44d916669aba8892`

## Verbatim reviewer reply

## Round 2 findings

### Finding 1 — closed

`module_at` in `lib.blood` uses the safe sequence:

1. Reject `row >= size` or `col >= size`.
2. Reject an empty module vector or zero size before division.
3. Bound the row with `row > (n - 1) / size`.
4. Compute `base = row * size` only after establishing that product is at most `n - 1`.
5. Reject `col >= n - base` before adding it to `base`.

The inequalities are correct:

- `n >= 1` and `size >= 1` at the division.
- `row <= (n - 1) / size` implies
  `row * size <= ((n - 1) / size) * size <= n - 1`.
- Therefore `base < n`, so `n - base` cannot underflow.
- `col < n - base` implies `base + col < n`, so the final addition cannot overflow.

The comparison choices are consistent: `>` is required for the row bound because `row == (n - 1) / size` is valid when the row fits; `>=` is required for the column bound because `col == n - base` denotes the first invalid position.

The extreme cases in `lib_tests.blood` cover:

- `size == u64::MAX` with a short vector.
- `size == 2^32`, where the mathematical index reaches `2^64`.
- `size == 0`.
- Empty and short module vectors.
- Maximum `u64` row and column inputs.

The tests in “module_at out-of-bounds indices return zero including max u64” and “module_at and render never overflow or trap on extreme hand-built QrCode values” are consistent with the implementation.

### Finding 2 — closed

The rewritten `render` in `lib.blood` preserves the prior layout:

- `border` top rows.
- `size` body rows.
- `border` bottom rows.
- Each row contains left padding, the body row, and right padding.
- Rows are joined with `"\n"`.
- A final `"\n"` is appended.

The implementation no longer calculates `2 * border` or `size + 2 * border`. It uses `border` only in `std.text.repeat(light, border)` and the two border loops. The code therefore has no new arithmetic underflow/overflow path involving `border` or `code.size`.

The geometry is explicitly tested with `border = 2000` in `lib_tests.blood`; the test verifies 4,002 lines, the expected 4,001-token blank rows, the trailing empty split element, and the single dark module.

The README now accurately states that `render`:

- Is non-fallible and returns `str`.
- Materializes the complete output in memory.
- Produces `size + 2*border` lines of `size + 2*border` tokens plus newlines.
- Requires the result to fit in available RAM.
- Performs no `2*border` multiplication itself.

That documentation accurately describes both the implementation and the unavoidable resource requirement of returning a fully materialized string.

### Finding 4 — closed

`module_at` now explicitly normalizes module values:

```blood
if val == 1u8 { return 1u8 }
0u8
```

This is the same dark-module predicate used by `render`, which calls `module_at` and checks for `1u8`. The hand-built non-binary test covers values `2`, `1`, `0`, and `9`, and verifies the expected rendering:

```text
LD
LL
```

### Regression and consistency review

No new release-blocking regression was found in the edited code.

- The 29 golden matrix tests and the previously cleared QR encoder core remain intact.
- The new `module_at` behavior is consistent with the existing encoder-produced matrices, whose values are only `0u8` and `1u8`.
- The render rewrite retains the same output semantics for ordinary codes, including the trailing newline.
- The README’s `42` test count matches the probe’s `EXPECTED=42`.
- The README contains the expected `executed=42` summary, and the probe checks that:
  - the executed count is 42,
  - the passed count equals it,
  - the declared test count equals it,
  - the README `executed=` figure equals it,
  - failed, skipped, and refused counts are zero.
- The probe’s SHA-256 extraction is appropriately restricted to `REVIEW-minimax-final.md`. The historical Round 1 transcript is not used for release hash validation.
- The README correctly states that `REVIEW-minimax-final.md` reviews the exact release bytes.
- The README example remains consistent with the code and is exercised verbatim by test #41.

One non-blocking observation is that the README describes `render` as producing a line containing `size + 2*border` tokens, while the implementation uses arbitrary caller-provided `dark` and `light` strings. This is a token-count description, not a byte-length claim, and is consistent with the wording and tests.

VERDICT: NO_BLOCKERS
