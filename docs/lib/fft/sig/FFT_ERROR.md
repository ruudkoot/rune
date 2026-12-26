# signature FFT_ERROR

[Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **FFT_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_error\_sig.sml](../../../../lib/fft/fft_error_sig.sml) |

## Synopsis

```sml
signature FFT_ERROR
structure FftError :> FFT_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftError`](../str/FftError.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/fft`, `lib/fft/autograd`, and `lib/fft/plot`. | [lib/fft/fft\_error.sml](../../../../lib/fft/fft_error.sml) |

Structured diagnostic error codes, exception, and pre-allocation resource
limits shared across `lib/fft`, `lib/fft/autograd`, and `lib/fft/plot`.

**Equivalents** `scipy.fft` / `numpy.fft` `ValueError` checks, FFTW plan
validation, and [`TensorError`](../../tensor/str/TensorError.md) resource bounds.

## Interface

<pre>
signature FFT_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidlength">InvalidLength</a>
    | <a href="#con-invalidaxis">InvalidAxis</a>
    | <a href="#con-invalidshape">InvalidShape</a>
    | <a href="#con-invaliddtype">InvalidDtype</a>
    | <a href="#con-invalidargument">InvalidArgument</a>
    | <a href="#con-shapemismatch">ShapeMismatch</a>
    | <a href="#con-nonfiniteinput">NonFiniteInput</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-singularmodulus">SingularModulus</a>
    | <a href="#con-unsupportedwavelet">UnsupportedWavelet</a>
    | <a href="#con-backenderror">BackendError</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.context">context</a> : string, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  exception <a href="#exn-ffterror">FftError</a> of info
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxelements">maxElements</a> : IntInf.int,
    <a href="#fld-limits.maxplanbytes">maxPlanBytes</a> : IntInf.int,
    <a href="#fld-limits.maxrank">maxRank</a> : int,
    <a href="#fld-limits.maxnufftgrid">maxNufftGrid</a> : IntInf.int,
    <a href="#fld-limits.maxsegments">maxSegments</a> : int,
    <a href="#fld-limits.maxwaveletlevel">maxWaveletLevel</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : {<a href="#fld-format.code">code</a> : error_code, <a href="#fld-format.context">context</a> : string, <a href="#fld-format.message">message</a> : string} -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string * string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidLength
  | InvalidAxis
  | InvalidShape
  | InvalidDtype
  | InvalidArgument
  | ShapeMismatch
  | NonFiniteInput
  | LimitExceeded
  | SingularModulus
  | UnsupportedWavelet
  | BackendError
```

Diagnostic error classification for spectral, harmonic, and wavelet operations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidlength"></a>`InvalidLength` |  | Transform length is non-positive or violates a parity/size constraint. |
| <a name="con-invalidaxis"></a>`InvalidAxis` |  | Axis index is out of range or duplicated in an axis list. |
| <a name="con-invalidshape"></a>`InvalidShape` |  | Input shape or rank is invalid for the requested transform. |
| <a name="con-invaliddtype"></a>`InvalidDtype` |  | Operand element dtype is incompatible with the operation. |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Scalar parameter, tolerance, window argument, or option is invalid. |
| <a name="con-shapemismatch"></a>`ShapeMismatch` |  | Buffer, kernel, or operand shapes do not match the plan or partner array. |
| <a name="con-nonfiniteinput"></a>`NonFiniteInput` |  | Input contains `NaN` or `Inf` where finite values are required. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation element, byte, rank, grid, segment, or wavelet-level cap exceeded. |
| <a name="con-singularmodulus"></a>`SingularModulus` |  | NTT modulus is non-prime, too small, or lacks a valid primitive root. |
| <a name="con-unsupportedwavelet"></a>`UnsupportedWavelet` |  | Requested wavelet family or order is unknown or unsupported. |
| <a name="con-backenderror"></a>`BackendError` |  | Registered external [`FftBackend`](../str/FftBackend.md) callback reported a failure. |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, context : string, message : string}
```

Structured error payload carried by [`Error`](#exn-error) and [`FftError`](#exn-ffterror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.context"></a>`context` | `string` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform structured exception raised on all `lib/fft` domain, shape, limit, and backend errors.

### <a name="exn-ffterror"></a>`FftError`

```sml
exception FftError of info
```

Backwards-compatible alias for [`Error`](#exn-error).

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxElements : IntInf.int,
  maxPlanBytes : IntInf.int,
  maxRank : int,
  maxNufftGrid : IntInf.int,
  maxSegments : int,
  maxWaveletLevel : int
}
```

Pre-allocation resource bounds enforced before allocating large plans or grids.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxelements"></a>`maxElements` | `IntInf.int` |  |
| <a name="fld-limits.maxplanbytes"></a>`maxPlanBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxrank"></a>`maxRank` | `int` |  |
| <a name="fld-limits.maxnufftgrid"></a>`maxNufftGrid` | `IntInf.int` |  |
| <a name="fld-limits.maxsegments"></a>`maxSegments` | `int` |  |
| <a name="fld-limits.maxwaveletlevel"></a>`maxWaveletLevel` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Production resource bounds permitting large transforms while blocking overflow bombs.

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Tight resource bounds suitable for untrusted inputs and bounded-heap tests.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Effectively unbounded resource limits for trusted large-scale scientific workloads.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString code` returns the canonical human-readable identifier for `code`.

**Example** `codeToString LimitExceeded = "LimitExceeded"`

### <a name="val-format"></a>`format`

```sml
val format : {code : error_code, context : string, message : string} -> string
```

`format info` formats `{code, context, message}` as a single diagnostic line.

**Example** `format {code = InvalidLength, context = "FftPlan.planC128", message = "n <= 0"} = "[InvalidLength] FftPlan.planC128: n <= 0"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.code"></a>`code` | `error_code` |  |
| <a name="fld-format.context"></a>`context` | `string` |  |
| <a name="fld-format.message"></a>`message` | `string` |  |

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string * string -> 'a
```

`fail (code, context, msg)` raises `FftError {code = code, context = context, message = msg}`.

**Raises** [`FftError`](#exn-ffterror) unconditionally.

---

<sub>Generated by runedoc from lib/fft/fft\_error\_sig.sml; do not edit.</sub>
