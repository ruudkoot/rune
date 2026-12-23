# signature STATS_ERROR

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **STATS_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_error\_sig.sml](../../../../lib/stats/stats_error_sig.sml) |

## Synopsis

```sml
signature STATS_ERROR
structure StatsError :> STATS_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsError`](../str/StatsError.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`. | [lib/stats/stats\_error.sml](../../../../lib/stats/stats_error.sml) |

Structured diagnostic error codes, exception, and pre-allocation resource
limits shared across `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and
`lib/stats/plot`.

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
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxsamples">maxSamples</a> : int,
    <a href="#fld-limits.maxfeatures">maxFeatures</a> : int,
    <a href="#fld-limits.maxgroups">maxGroups</a> : int,
    <a href="#fld-limits.maxchains">maxChains</a> : int,
    <a href="#fld-limits.maxdraws">maxDraws</a> : int,
    <a href="#fld-limits.maxtreedepth">maxTreeDepth</a> : int,
    <a href="#fld-limits.maxformuladepth">maxFormulaDepth</a> : int,
    <a href="#fld-limits.maxformulaterms">maxFormulaTerms</a> : int,
    <a href="#fld-limits.maxlag">maxLag</a> : int,
    <a href="#fld-limits.maxorder">maxOrder</a> : int,
    <a href="#fld-limits.maxiter">maxIter</a> : int,
    <a href="#fld-limits.maxexactstates">maxExactStates</a> : int,
    <a href="#fld-limits.maxbytes">maxBytes</a> : IntInf.int,
    <a href="#fld-limits.maxjsondepth">maxJsonDepth</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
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

Diagnostic error classification for statistical modeling, inference, and codecs.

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

Exception raised on all `lib/stats*` domain, shape, convergence, formula, and limit errors.

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxSamples : int,
  maxFeatures : int,
  maxGroups : int,
  maxChains : int,
  maxDraws : int,
  maxTreeDepth : int,
  maxFormulaDepth : int,
  maxFormulaTerms : int,
  maxLag : int,
  maxOrder : int,
  maxIter : int,
  maxExactStates : int,
  maxBytes : IntInf.int,
  maxJsonDepth : int
}
```

Pre-allocation resource bounds protecting against formula, matrix, and codec bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxsamples"></a>`maxSamples` | `int` |  |
| <a name="fld-limits.maxfeatures"></a>`maxFeatures` | `int` |  |
| <a name="fld-limits.maxgroups"></a>`maxGroups` | `int` |  |
| <a name="fld-limits.maxchains"></a>`maxChains` | `int` |  |
| <a name="fld-limits.maxdraws"></a>`maxDraws` | `int` |  |
| <a name="fld-limits.maxtreedepth"></a>`maxTreeDepth` | `int` |  |
| <a name="fld-limits.maxformuladepth"></a>`maxFormulaDepth` | `int` |  |
| <a name="fld-limits.maxformulaterms"></a>`maxFormulaTerms` | `int` |  |
| <a name="fld-limits.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-limits.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-limits.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-limits.maxexactstates"></a>`maxExactStates` | `int` |  |
| <a name="fld-limits.maxbytes"></a>`maxBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxjsondepth"></a>`maxJsonDepth` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds rejecting adversarial bombs while allowing large analyses.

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

<sub>Generated by runedoc from lib/stats/stats\_error\_sig.sml; do not edit.</sub>
