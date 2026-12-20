# SML/NJ 110.99.9 (32-bit): `Real.fmt StringCvt.EXACT` -> `Real.fromString` fails lossless roundtrip on `~1e~12` and `~1e~8`

## Summary

* **The trigger:** `Real.fmt StringCvt.EXACT` followed by `Real.fromString` on
  negative powers of ten such as `~1e~12` and `~1e~8` on 32-bit x87 SML/NJ
  110.99.9 (`smlnj32`).
* **What goes wrong:**
  - `Real.fmt StringCvt.EXACT ~1e~12` produces `"~0.1E~11"`.
  - Parsing `"~0.1E~11"` back with `Real.fromString` yields a `Real.real`
    different from `~1e~12` (`Real.== (r, r2)` is `false`).
  - The same mismatch occurs for `~1e~8` (`"~0.1E~7"`).
* **Required behaviour:** the
  [Basis `REAL` specification](https://smlfamily.github.io/Basis/real.html):
  `StringCvt.EXACT` formats a finite real with enough digits that
  `Real.fromString` recovers the exact same IEEE-754 binary64 value.

## Where it happens

| Build | `~1e~12` and `~1e~8` roundtrip |
|---|---|
| SML/NJ 110.99.9 (32-bit x87, `smlnj32`) | WRONG (`Real.==` is `false`) |
| SML/NJ 110.99.9 (64-bit, `smlnj-legacy`) | ok |
| SML/NJ 2026.2 (64-bit, `smlnj-dev`) | ok |
| MLton, Poly/ML, MLKit, Rune | ok |

## How Rune met it

`lib/sexpr` tests lossless IEEE-754 real roundtrips via `Real.fmt
StringCvt.EXACT` and `Real.fromString`, failing `sexpr.*` on `native:smlnj32`
(`tests/lib/deviations.txt`).
