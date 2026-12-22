# signature MATH_ERROR

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MATH_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/math\_error\_sig.sml](../../../../../lib/math/algebra/math_error_sig.sml) |

## Synopsis

```sml
signature MATH_ERROR
structure MathError :> MATH_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathError`](../str/MathError.md) |  | [lib/math/algebra/math\_error.sml](../../../../../lib/math/algebra/math_error.sml) |

Structured error taxonomy, mathematical rigor markers, and proof-status
types shared across all `lib/math/*` libraries.

**Equivalents** PARI/GP `errname`, `factor_proven`; FLINT `truth_t`.

## Contents

[Error classification](#error-classification) &middot;
[Rigor and proof provenance](#rigor-and-proof-provenance) &middot;
[Helpers](#helpers)

## Interface

<pre>
signature MATH_ERROR =
sig
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-domain">Domain</a>
    | <a href="#con-divbyzero">DivByZero</a>
    | <a href="#con-singular">Singular</a>
    | <a href="#con-notprime">NotPrime</a>
    | <a href="#con-notirreducible">NotIrreducible</a>
    | <a href="#con-dimensionmismatch">DimensionMismatch</a>
    | <a href="#con-ringmismatch">RingMismatch</a>
    | <a href="#con-precision">Precision</a>
    | <a href="#con-budget">Budget</a>
    | <a href="#con-datamissing">DataMissing</a>
    | <a href="#con-unsupported">Unsupported</a>
  exception <a href="#exn-error">Error</a> of {<a href="#fld-error.kind">kind</a> : kind, <a href="#fld-error.oper">oper</a> : string, <a href="#fld-error.msg">msg</a> : string}
  datatype <a href="#type-provenance">provenance</a> =
      <a href="#con-proven">Proven</a>
    | <a href="#con-probable">Probable</a>
  datatype <a href="#type-grh_status">grh_status</a> =
      <a href="#con-unconditional">Unconditional</a>
    | <a href="#con-assumedgrh">AssumedGRH</a>
  datatype <a href="#type-rigor">rigor</a> =
      <a href="#con-certified">Certified</a>
    | <a href="#con-heuristic">Heuristic</a>
  val <a href="#val-raiseerror">raiseError</a> : kind * string * string -&gt; 'a
  val <a href="#val-kindtostring">kindToString</a> : kind -&gt; string
  val <a href="#val-format">format</a> : {<a href="#fld-format.kind">kind</a> : kind, <a href="#fld-format.oper">oper</a> : string, <a href="#fld-format.msg">msg</a> : string} -&gt; string
end
</pre>

## Error classification

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    Domain
  | DivByZero
  | Singular
  | NotPrime
  | NotIrreducible
  | DimensionMismatch
  | RingMismatch
  | Precision
  | Budget
  | DataMissing
  | Unsupported
```

Structured classification of mathematical and resource failures.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-domain"></a>`Domain` |  | Input lies outside the mathematical domain of definition. |
| <a name="con-divbyzero"></a>`DivByZero` |  | Division or inversion by zero or a non-unit zero-divisor. |
| <a name="con-singular"></a>`Singular` |  | Singular matrix, degenerate curve, or vanishing discriminant. |
| <a name="con-notprime"></a>`NotPrime` |  | Prime modulus or prime ideal required where composite given. |
| <a name="con-notirreducible"></a>`NotIrreducible` |  | Irreducible defining polynomial required. |
| <a name="con-dimensionmismatch"></a>`DimensionMismatch` |  | Incompatible vector, matrix, lattice, or basis dimensions. |
| <a name="con-ringmismatch"></a>`RingMismatch` |  | Elements belong to incompatible rings, fields, or curves. |
| <a name="con-precision"></a>`Precision` |  | Insufficient bit, p-adic, or power-series precision. |
| <a name="con-budget"></a>`Budget` |  | Operation exceeded an explicit time, size, or degree budget. |
| <a name="con-datamissing"></a>`DataMissing` |  | Optional external mathematical table (elldata/seadata/...) absent. |
| <a name="con-unsupported"></a>`Unsupported` |  | Operation not defined for the requested parameter regime. |

### <a name="exn-error"></a>`Error`

```sml
exception Error of {kind : kind, oper : string, msg : string}
```

Uniform structured exception raised by `lib/math/*` on precondition or budget failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.kind"></a>`kind` | `kind` |  |
| <a name="fld-error.oper"></a>`oper` | `string` |  |
| <a name="fld-error.msg"></a>`msg` | `string` |  |

## Rigor and proof provenance

### <a name="type-provenance"></a>`provenance`

```sml
datatype provenance =
    Proven
  | Probable
```

Distinguishes unconditionally proved primality/factorization from probable results.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-proven"></a>`Proven` |  | Unconditionally proved (APR-CL, ECPP, or trial bound). |
| <a name="con-probable"></a>`Probable` |  | Strong pseudoprime (BPSW); no unconditional proof computed. |

### <a name="type-grh_status"></a>`grh_status`

```sml
datatype grh_status =
    Unconditional
  | AssumedGRH
```

Distinguishes unconditional class-group/unit results from GRH-conditional ones.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unconditional"></a>`Unconditional` |  | Certified free of GRH via `Bnf.certify` or small-discriminant bound. |
| <a name="con-assumedgrh"></a>`AssumedGRH` |  | Computed assuming the Generalized Riemann Hypothesis. |

### <a name="type-rigor"></a>`rigor`

```sml
datatype rigor =
    Certified
  | Heuristic
```

Distinguishes mathematically certified ball enclosures from heuristic numerical estimates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-certified"></a>`Certified` |  | Enclosing ball carries a rigorous mathematical error proof. |
| <a name="con-heuristic"></a>`Heuristic` |  | Numerical acceleration/extrapolation without a formal tail proof. |

## Helpers

### <a name="val-raiseerror"></a>`raiseError`

```sml
val raiseError : kind * string * string -> 'a
```

`raiseError (kind, oper, msg)` raises `Error {kind = kind, oper = oper, msg = msg}`.

**Raises** [`Error`](#exn-error) unconditionally with the supplied diagnostic payload.

### <a name="val-kindtostring"></a>`kindToString`

```sml
val kindToString : kind -> string
```

`kindToString k` returns a lowercase ASCII identifier naming error kind `k`.

**Example** `MathError.kindToString MathError.DivByZero = "div-by-zero"`

### <a name="val-format"></a>`format`

```sml
val format : {kind : kind, oper : string, msg : string} -> string
```

`format {kind, oper, msg}` formats an error payload as a concise single-line diagnostic.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.kind"></a>`kind` | `kind` |  |
| <a name="fld-format.oper"></a>`oper` | `string` |  |
| <a name="fld-format.msg"></a>`msg` | `string` |  |

---

<sub>Generated by runedoc from lib/math/algebra/math\_error\_sig.sml; do not edit.</sub>
