# signature STATS_ERROR

[Core Probability Distributions &amp; Descriptive Statistics](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/stats/core/stats\_error\_sig.sml](../../../../lib/stats/core/stats_error_sig.sml) |

## Synopsis

```sml
signature STATS_ERROR
structure StatsError :> STATS_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsError`](../str/StatsError.md) | Structured diagnostic error codes and exception shared across `lib/stats/core`, `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`. | [lib/stats/core/stats\_error.sml](../../../../lib/stats/core/stats_error.sml) |

Structured diagnostic error codes and exception shared across `lib/stats/core`,
`lib/stats`, `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`.

**Equivalents** SciPy `scipy.stats` exceptions; R `stop()` condition classes.

## Interface

<pre>
signature STATS_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidconfig">InvalidConfig</a>
    | <a href="#con-invalidinput">InvalidInput</a>
    | <a href="#con-shapemismatch">ShapeMismatch</a>
    | <a href="#con-nonfiniteinput">NonFiniteInput</a>
    | <a href="#con-emptydata">EmptyData</a>
    | <a href="#con-insufficientdata">InsufficientData</a>
    | <a href="#con-rankdeficient">RankDeficient</a>
    | <a href="#con-singularmatrix">SingularMatrix</a>
    | <a href="#con-convergencefailure">ConvergenceFailure</a>
    | <a href="#con-nonstationary">NonStationary</a>
    | <a href="#con-invalidformula">InvalidFormula</a>
    | <a href="#con-invaliddistribution">InvalidDistribution</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-invalidformat">InvalidFormat</a>
    | <a href="#con-unsupportedoperation">UnsupportedOperation</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidConfig
  | InvalidInput
  | ShapeMismatch
  | NonFiniteInput
  | EmptyData
  | InsufficientData
  | RankDeficient
  | SingularMatrix
  | ConvergenceFailure
  | NonStationary
  | InvalidFormula
  | InvalidDistribution
  | LimitExceeded
  | InvalidFormat
  | UnsupportedOperation
```

Diagnostic error classification for distributions, descriptive statistics, statistical modeling, and codecs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidconfig"></a>`InvalidConfig` |  | Configuration, hyperparameter, or option record is invalid. |
| <a name="con-invalidinput"></a>`InvalidInput` |  | Input vector, scalar argument, or parameter value is invalid. |
| <a name="con-shapemismatch"></a>`ShapeMismatch` |  | Sample count, feature count, group count, or tensor shape mismatch. |
| <a name="con-nonfiniteinput"></a>`NonFiniteInput` |  | Input contains `NaN` or `Inf` where finite values are required. |
| <a name="con-emptydata"></a>`EmptyData` |  | Input dataset, sample vector, or design matrix is empty. |
| <a name="con-insufficientdata"></a>`InsufficientData` |  | Too few observations or degrees of freedom for the requested procedure. |
| <a name="con-rankdeficient"></a>`RankDeficient` |  | Design matrix is rank-deficient or collinear where full rank is required. |
| <a name="con-singularmatrix"></a>`SingularMatrix` |  | Matrix is singular, numerically non-invertible, or not positive definite. |
| <a name="con-convergencefailure"></a>`ConvergenceFailure` |  | Iterative optimizer, IRLS, EM, or solver failed to converge. |
| <a name="con-nonstationary"></a>`NonStationary` |  | Time-series or ARMA/GARCH parameters violate stationarity or invertibility. |
| <a name="con-invalidformula"></a>`InvalidFormula` |  | Malformed or unsupported Wilkinson/R statistical formula string. |
| <a name="con-invaliddistribution"></a>`InvalidDistribution` |  | Distribution or copula parameters or support values are out of domain. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation size, depth, term, lag, iteration, or byte limit exceeded. |
| <a name="con-invalidformat"></a>`InvalidFormat` |  | Corrupted or unsupported serialized model, CSV, or JSON payload. |
| <a name="con-unsupportedoperation"></a>`UnsupportedOperation` |  | Requested operation is not supported for this model or mode. |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, message : string}
```

Structured error payload carried by [`Error`](#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised across `lib/stats/core` and `lib/stats*`.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString code` returns the canonical human-readable name of `code`.

**Example** `codeToString InvalidDistribution = "InvalidDistribution"`

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` formats `info` as `"[<codeToString>] <message>"`.

**Example** `format {code = EmptyData, message = "empty"} = "[EmptyData] empty"`

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (code, msg)` raises `Error {code = code, message = msg}`.

**Raises** [`Error`](#exn-error) unconditionally.

---

<sub>Generated by runedoc from lib/stats/core/stats\_error\_sig.sml; do not edit.</sub>
