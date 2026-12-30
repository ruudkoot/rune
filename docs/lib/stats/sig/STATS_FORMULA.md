# signature STATS_FORMULA

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_FORMULA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_formula\_sig.sml](../../../../lib/stats/stats_formula_sig.sml) |

## Synopsis

```sml
signature STATS_FORMULA
structure StatsFormula :> STATS_FORMULA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsFormula`](../str/StatsFormula.md) | Wilkinson/R/lme4/survival statistical formula AST, depth- and term-bounded parser, contrast matrices, and polynomial/spline basis builders. | [lib/stats/stats\_formula.sml](../../../../lib/stats/stats_formula.sml) |

Wilkinson/R/lme4/survival statistical formula AST, depth- and term-bounded
parser, contrast matrices, and polynomial/spline basis builders.

## Contents

[Parsing &amp; Inspection](#parsing--inspection) &middot;
[Contrasts &amp; Basis Builders](#contrasts--basis-builders) &middot;
[Immutable Handle-Based Formula &amp; Design-Matrix Builder (\`G22\`)](#immutable-handle-based-formula--design-matrix-builder-g22)

## Interface

<pre>
signature STATS_FORMULA =
sig
  datatype <a href="#type-contrast_kind">contrast_kind</a> =
      <a href="#con-contrasttreatment">ContrastTreatment</a> of string option
    | <a href="#con-contrastsum">ContrastSum</a>
    | <a href="#con-contrasthelmert">ContrastHelmert</a>
    | <a href="#con-contrastpoly">ContrastPoly</a>
    | <a href="#con-contrastdiff">ContrastDiff</a>
  datatype <a href="#type-lhs">lhs</a> =
      <a href="#con-lhsvar">LhsVar</a> of string
    | <a href="#con-lhstransform">LhsTransform</a> of string * string
    | <a href="#con-lhssurv">LhsSurv</a> of {<a href="#fld-lhssurv.time">time</a> : string, <a href="#fld-lhssurv.event">event</a> : string}
    | <a href="#con-lhssurvinterval">LhsSurvInterval</a> of {<a href="#fld-lhssurvinterval.startcol">startCol</a> : string, <a href="#fld-lhssurvinterval.stopcol">stopCol</a> : string, <a href="#fld-lhssurvinterval.event">event</a> : string}
    | <a href="#con-lhsnone">LhsNone</a>
  datatype <a href="#type-random_term">random_term</a> = <a href="#con-randomterm">RandomTerm</a> of {
    <a href="#fld-randomterm.intercept">intercept</a> : bool,
    <a href="#fld-randomterm.slopes">slopes</a> : string list,
    <a href="#fld-randomterm.group">group</a> : string list,
    <a href="#fld-randomterm.correlated">correlated</a> : bool
  }
  datatype <a href="#type-smooth_kind">smooth_kind</a> =
      <a href="#con-smoothbspline">SmoothBspline</a>
    | <a href="#con-smoothcubic">SmoothCubic</a>
    | <a href="#con-smoothnatural">SmoothNatural</a>
    | <a href="#con-smooththinplate">SmoothThinPlate</a>
  datatype <a href="#type-ident_expr">ident_expr</a> =
      <a href="#con-exprvar">ExprVar</a> of string
    | <a href="#con-exprconst">ExprConst</a> of real
    | <a href="#con-exprneg">ExprNeg</a> of ident_expr
    | <a href="#con-expradd">ExprAdd</a> of ident_expr * ident_expr
    | <a href="#con-exprsub">ExprSub</a> of ident_expr * ident_expr
    | <a href="#con-exprmul">ExprMul</a> of ident_expr * ident_expr
    | <a href="#con-exprdiv">ExprDiv</a> of ident_expr * ident_expr
    | <a href="#con-exprpow">ExprPow</a> of ident_expr * ident_expr
    | <a href="#con-exprcall">ExprCall</a> of string * ident_expr
  datatype <a href="#type-term_factor">term_factor</a> =
      <a href="#con-factorvar">FactorVar</a> of string
    | <a href="#con-factortransform">FactorTransform</a> of string * string
    | <a href="#con-factorident">FactorIdent</a> of string * ident_expr
    | <a href="#con-factorcontrast">FactorContrast</a> of string * contrast_kind
    | <a href="#con-factorpoly">FactorPoly</a> of {<a href="#fld-factorpoly.var">var</a> : string, <a href="#fld-factorpoly.degree">degree</a> : int, <a href="#fld-factorpoly.orthogonal">orthogonal</a> : bool}
    | <a href="#con-factorbspline">FactorBspline</a> of {<a href="#fld-factorbspline.var">var</a> : string, <a href="#fld-factorbspline.df">df</a> : int, <a href="#fld-factorbspline.degree">degree</a> : int}
    | <a href="#con-factornatspline">FactorNatSpline</a> of {<a href="#fld-factornatspline.var">var</a> : string, <a href="#fld-factornatspline.df">df</a> : int}
    | <a href="#con-factorsmooth">FactorSmooth</a> of {<a href="#fld-factorsmooth.var">var</a> : string, <a href="#fld-factorsmooth.kind">kind</a> : smooth_kind, <a href="#fld-factorsmooth.df">df</a> : int}
  type <a href="#type-formula">formula</a>
  val <a href="#val-parse">parse</a> : string -&gt; formula
  val <a href="#val-parsewithlimits">parseWithLimits</a> : StatsLimits.t -&gt; string -&gt; formula
  val <a href="#val-tostring">toString</a> : formula -&gt; string
  val <a href="#val-lhsof">lhsOf</a> : formula -&gt; lhs
  val <a href="#val-hasintercept">hasIntercept</a> : formula -&gt; bool
  val <a href="#val-fixedtermnames">fixedTermNames</a> : formula -&gt; string list
  val <a href="#val-fixedterms">fixedTerms</a> : formula -&gt; term_factor list list
  val <a href="#val-randomterms">randomTerms</a> : formula -&gt; random_term list
  val <a href="#val-smoothterms">smoothTerms</a> : formula -&gt; {<a href="#fld-smoothterms.var">var</a> : string, <a href="#fld-smoothterms.kind">kind</a> : smooth_kind, <a href="#fld-smoothterms.df">df</a> : int} list
  val <a href="#val-offsetvar">offsetVar</a> : formula -&gt; string option
  val <a href="#val-contrastspecs">contrastSpecs</a> : formula -&gt; (string * contrast_kind) list
  val <a href="#val-hasdot">hasDot</a> : formula -&gt; bool
  val <a href="#val-contrastmatrix">contrastMatrix</a> : contrast_kind -&gt; int -&gt; Tensor.f64
  val <a href="#val-polybasis">polyBasis</a> : {<a href="#fld-polybasis.degree">degree</a> : int, <a href="#fld-polybasis.orthogonal">orthogonal</a> : bool} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-bsplinebasis">bsplineBasis</a> : {<a href="#fld-bsplinebasis.df">df</a> : int, <a href="#fld-bsplinebasis.degree">degree</a> : int, <a href="#fld-bsplinebasis.knots">knots</a> : real vector option} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-naturalsplinebasis">naturalSplineBasis</a> : {<a href="#fld-naturalsplinebasis.df">df</a> : int, <a href="#fld-naturalsplinebasis.knots">knots</a> : real vector option} -&gt; Tensor.f64 -&gt; Tensor.f64
  datatype <a href="#type-var_kind">var_kind</a> =
      <a href="#con-varnumeric">VarNumeric</a>
    | <a href="#con-varfactor">VarFactor</a> of {<a href="#fld-varfactor.levels">levels</a> : int, <a href="#fld-varfactor.contrast">contrast</a> : contrast_kind}
  type <a href="#type-var_spec">var_spec</a> = {<a href="#fld-var_spec.name">name</a> : string, <a href="#fld-var_spec.kind">kind</a> : var_kind}
  type <a href="#type-handle_t">handle_t</a>
  val <a href="#val-createhandle">createHandle</a> : {
    <a href="#fld-createhandle.limits">limits</a> : StatsLimits.t,
    <a href="#fld-createhandle.vars">vars</a> : var_spec vector,
    <a href="#fld-createhandle.formula">formula</a> : string
  } -&gt; handle_t
  val <a href="#val-withformula">withFormula</a> : handle_t * string -&gt; handle_t
  val <a href="#val-addterm">addTerm</a> : handle_t * string -&gt; handle_t
  val <a href="#val-dropterm">dropTerm</a> : handle_t * string -&gt; handle_t
  val <a href="#val-withcontrast">withContrast</a> : handle_t * string * contrast_kind -&gt; handle_t
  val <a href="#val-handleformula">handleFormula</a> : handle_t -&gt; formula
  val <a href="#val-handletermnames">handleTermNames</a> : handle_t -&gt; string vector
  val <a href="#val-builddesignmatrix">buildDesignMatrix</a> : handle_t -&gt; {
    <a href="#fld-builddesignmatrix.numeric">numeric</a> : (string * Tensor.f64) list,
    <a href="#fld-builddesignmatrix.categorical">categorical</a> : (string * int vector) list
  } -&gt; {
    x : Tensor.f64,
    y : Tensor.f64 option,
    offset : Tensor.f64 option,
    columnNames : string vector,
    termIndices : int vector
  }
end
</pre>

### <a name="type-contrast_kind"></a>`contrast_kind`

```sml
datatype contrast_kind =
    ContrastTreatment of string option
  | ContrastSum
  | ContrastHelmert
  | ContrastPoly
  | ContrastDiff
```

Categorical factor contrast encoding strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-contrasttreatment"></a>`ContrastTreatment` | `string option` | Dummy coding with optional reference level name (first level when `NONE`). |
| <a name="con-contrastsum"></a>`ContrastSum` |  | Sum-to-zero effect coding (`contr.sum`). |
| <a name="con-contrasthelmert"></a>`ContrastHelmert` |  | Reverse Helmert orthogonal-style coding (`contr.helmert`). |
| <a name="con-contrastpoly"></a>`ContrastPoly` |  | Orthogonal polynomial contrasts for ordered factors (`contr.poly`). |
| <a name="con-contrastdiff"></a>`ContrastDiff` |  | Successive-difference contrasts comparing adjacent levels (`contr.sdif`). |

### <a name="type-lhs"></a>`lhs`

```sml
datatype lhs =
    LhsVar of string
  | LhsTransform of string * string
  | LhsSurv of {time : string, event : string}
  | LhsSurvInterval of {startCol : string, stopCol : string, event : string}
  | LhsNone
```

Parsed formula left-hand side response specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lhsvar"></a>`LhsVar` | `string` | Plain response variable `y`. |
| <a name="con-lhstransform"></a>`LhsTransform` | `string * string` | Transformed response `f(y)`, e.g. `log(y)`. |
| <a name="con-lhssurv"></a>`LhsSurv` | `{time : string, event : string}` | Right-censored survival response `Surv(time, event)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lhssurv.time"></a>`time` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lhssurv.event"></a>`event` | `string` |  |
| <a name="con-lhssurvinterval"></a>`LhsSurvInterval` | `{startCol : string, stopCol : string, event : string}` | Counting-process survival `Surv(start, stop, event)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lhssurvinterval.startcol"></a>`startCol` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lhssurvinterval.stopcol"></a>`stopCol` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lhssurvinterval.event"></a>`event` | `string` |  |
| <a name="con-lhsnone"></a>`LhsNone` |  | One-sided formula `~ ...` with no response. |

### <a name="type-random_term"></a>`random_term`

```sml
datatype random_term = RandomTerm of {
  intercept : bool,
  slopes : string list,
  group : string list,
  correlated : bool
}
```

Parsed `lme4`\-style mixed-effects random term.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-randomterm"></a>`RandomTerm` | `{ intercept : bool, slopes : string list, group : string list, correlated : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomterm.intercept"></a>`intercept` | `bool` | Whether the random term includes a random intercept. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomterm.slopes"></a>`slopes` | `string list` | Random slope variable names. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomterm.group"></a>`group` | `string list` | Grouping factor names (`length > 1` denotes nested `g1/g2`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomterm.correlated"></a>`correlated` | `bool` | `true` for correlated `\|`, `false` for uncorrelated `\|\|`. |

### <a name="type-smooth_kind"></a>`smooth_kind`

```sml
datatype smooth_kind =
    SmoothBspline
  | SmoothCubic
  | SmoothNatural
  | SmoothThinPlate
```

Penalized smooth basis kind for GAM `s(...)` terms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-smoothbspline"></a>`SmoothBspline` |  | B-spline / P-spline basis (`bs = "bs"` or `"ps"`). |
| <a name="con-smoothcubic"></a>`SmoothCubic` |  | Cubic regression spline basis (`bs = "cr"` or `"cs"`). |
| <a name="con-smoothnatural"></a>`SmoothNatural` |  | Natural cubic spline basis (`bs = "ns"`). |
| <a name="con-smooththinplate"></a>`SmoothThinPlate` |  | Thin-plate regression spline basis (`bs = "tp"` or `"ts"`). |

### <a name="type-ident_expr"></a>`ident_expr`

```sml
datatype ident_expr =
    ExprVar of string
  | ExprConst of real
  | ExprNeg of ident_expr
  | ExprAdd of ident_expr * ident_expr
  | ExprSub of ident_expr * ident_expr
  | ExprMul of ident_expr * ident_expr
  | ExprDiv of ident_expr * ident_expr
  | ExprPow of ident_expr * ident_expr
  | ExprCall of string * ident_expr
```

Arithmetic expression AST inside `I(...)` identity terms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exprvar"></a>`ExprVar` | `string` | Variable reference. |
| <a name="con-exprconst"></a>`ExprConst` | `real` | Numeric constant literal. |
| <a name="con-exprneg"></a>`ExprNeg` | `ident_expr` | Unary negation `-e`. |
| <a name="con-expradd"></a>`ExprAdd` | `ident_expr * ident_expr` | Addition `e1 + e2`. |
| <a name="con-exprsub"></a>`ExprSub` | `ident_expr * ident_expr` | Subtraction `e1 - e2`. |
| <a name="con-exprmul"></a>`ExprMul` | `ident_expr * ident_expr` | Multiplication `e1 * e2`. |
| <a name="con-exprdiv"></a>`ExprDiv` | `ident_expr * ident_expr` | Division `e1 / e2`. |
| <a name="con-exprpow"></a>`ExprPow` | `ident_expr * ident_expr` | Exponentiation `e1 ^ e2`. |
| <a name="con-exprcall"></a>`ExprCall` | `string * ident_expr` | Unary function call `f(e)`, e.g. `log(x)`. |

### <a name="type-term_factor"></a>`term_factor`

```sml
datatype term_factor =
    FactorVar of string
  | FactorTransform of string * string
  | FactorIdent of string * ident_expr
  | FactorContrast of string * contrast_kind
  | FactorPoly of {var : string, degree : int, orthogonal : bool}
  | FactorBspline of {var : string, df : int, degree : int}
  | FactorNatSpline of {var : string, df : int}
  | FactorSmooth of {var : string, kind : smooth_kind, df : int}
```

Single factor inside a fixed-effect product/interaction term.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-factorvar"></a>`FactorVar` | `string` | Plain variable `x`. |
| <a name="con-factortransform"></a>`FactorTransform` | `string * string` | Unary transform `f(x)`. |
| <a name="con-factorident"></a>`FactorIdent` | `string * ident_expr` | Arithmetic identity expression `I(...)` with raw text. |
| <a name="con-factorcontrast"></a>`FactorContrast` | `string * contrast_kind` | Explicit contrast specification `C(x, ...)`. |
| <a name="con-factorpoly"></a>`FactorPoly` | `{var : string, degree : int, orthogonal : bool}` | Polynomial basis `poly(x, d)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorpoly.var"></a>`var` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorpoly.degree"></a>`degree` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorpoly.orthogonal"></a>`orthogonal` | `bool` |  |
| <a name="con-factorbspline"></a>`FactorBspline` | `{var : string, df : int, degree : int}` | B-spline basis `bs(x, df=..., degree=...)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorbspline.var"></a>`var` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorbspline.df"></a>`df` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorbspline.degree"></a>`degree` | `int` |  |
| <a name="con-factornatspline"></a>`FactorNatSpline` | `{var : string, df : int}` | Natural spline basis `ns(x, df=...)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factornatspline.var"></a>`var` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factornatspline.df"></a>`df` | `int` |  |
| <a name="con-factorsmooth"></a>`FactorSmooth` | `{var : string, kind : smooth_kind, df : int}` | Smooth term `s(x, k=..., bs=...)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorsmooth.var"></a>`var` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorsmooth.kind"></a>`kind` | `smooth_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factorsmooth.df"></a>`df` | `int` |  |

### <a name="type-formula"></a>`formula`

```sml
type formula
```

Parsed and expanded statistical formula.

## Parsing &amp; Inspection

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> formula
```

`parse s` parses Wilkinson formula string `s` under [`StatsLimits.default`](../../stats-core/sig/STATS_LIMITS.md#val-default).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) with `InvalidFormula` or `LimitExceeded`.

**Example** `fixedTermNames (parse "y ~ (a + b)^2") = ["a", "b", "a:b"]`

### <a name="val-parsewithlimits"></a>`parseWithLimits`

```sml
val parseWithLimits : StatsLimits.t -> string -> formula
```

`parseWithLimits lim s` parses `s` enforcing pre-allocation depth and term limits `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) with `InvalidFormula` or `LimitExceeded`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : formula -> string
```

`toString f` renders `f` in canonical Wilkinson formula syntax.

**Example** `toString (parse "y ~ a * b - a:b") = "y ~ a + b"`

### <a name="val-lhsof"></a>`lhsOf`

```sml
val lhsOf : formula -> lhs
```

`lhsOf f` returns the parsed left-hand side response specification of `f`.

### <a name="val-hasintercept"></a>`hasIntercept`

```sml
val hasIntercept : formula -> bool
```

`hasIntercept f` returns `true` iff `f` includes an intercept term.

**Example** `not (hasIntercept (parse "y ~ x - 1"))`

### <a name="val-fixedtermnames"></a>`fixedTermNames`

```sml
val fixedTermNames : formula -> string list
```

`fixedTermNames f` returns the canonical fixed-effect term names in `f`.

### <a name="val-fixedterms"></a>`fixedTerms`

```sml
val fixedTerms : formula -> term_factor list list
```

`fixedTerms f` returns the structured factor lists for each expanded fixed-effect term in `f`.

### <a name="val-randomterms"></a>`randomTerms`

```sml
val randomTerms : formula -> random_term list
```

`randomTerms f` returns all `lme4`\-style random-effect terms in `f`.

### <a name="val-smoothterms"></a>`smoothTerms`

```sml
val smoothTerms : formula -> {var : string, kind : smooth_kind, df : int} list
```

`smoothTerms f` returns all GAM smooth terms `s(...)` in `f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothterms.var"></a>`var` | `string` |  |
| <a name="fld-smoothterms.kind"></a>`kind` | `smooth_kind` |  |
| <a name="fld-smoothterms.df"></a>`df` | `int` |  |

### <a name="val-offsetvar"></a>`offsetVar`

```sml
val offsetVar : formula -> string option
```

`offsetVar f` returns `SOME var` when `offset(var)` is present in `f`, else `NONE`.

### <a name="val-contrastspecs"></a>`contrastSpecs`

```sml
val contrastSpecs : formula -> (string * contrast_kind) list
```

`contrastSpecs f` returns explicit `(var, contrast_kind)` specifications extracted from `C(...)` terms.

### <a name="val-hasdot"></a>`hasDot`

```sml
val hasDot : formula -> bool
```

`hasDot f` returns `true` iff `.` appears in `f` as a wildcard variable.

## Contrasts &amp; Basis Builders

### <a name="val-contrastmatrix"></a>`contrastMatrix`

```sml
val contrastMatrix : contrast_kind -> int -> Tensor.f64
```

`contrastMatrix kind k` constructs the `[k, k - 1]` contrast coding matrix for `k >= 2` levels.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 2`.

**Example** `Tensor.shape (contrastMatrix ContrastSum 4) = [4, 3]`

### <a name="val-polybasis"></a>`polyBasis`

```sml
val polyBasis : {degree : int, orthogonal : bool} -> Tensor.f64 -> Tensor.f64
```

`polyBasis {degree, orthogonal} x` builds a `[n, degree]` polynomial basis matrix from 1-D `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite `x`, `degree < 1`, or insufficient distinct values.

**Example** `Tensor.shape (polyBasis {degree = 2, orthogonal = true} (Tensor.fromList TensorDtype.f64 ([5], [1.0, 2.0, 3.0, 4.0, 5.0]))) = [5, 2]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polybasis.degree"></a>`degree` | `int` |  |
| <a name="fld-polybasis.orthogonal"></a>`orthogonal` | `bool` |  |

### <a name="val-bsplinebasis"></a>`bsplineBasis`

```sml
val bsplineBasis : {df : int, degree : int, knots : real vector option} -> Tensor.f64 -> Tensor.f64
```

`bsplineBasis {df, degree, knots} x` builds a `[n, df]` B-spline basis matrix from 1-D `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite `x`, invalid `df`/`degree`, or invalid `knots`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bsplinebasis.df"></a>`df` | `int` |  |
| <a name="fld-bsplinebasis.degree"></a>`degree` | `int` |  |
| <a name="fld-bsplinebasis.knots"></a>`knots` | `real vector option` |  |

### <a name="val-naturalsplinebasis"></a>`naturalSplineBasis`

```sml
val naturalSplineBasis : {df : int, knots : real vector option} -> Tensor.f64 -> Tensor.f64
```

`naturalSplineBasis {df, knots} x` builds a `[n, df]` natural cubic spline basis matrix from 1-D `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite `x`, `df < 1`, or invalid `knots`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-naturalsplinebasis.df"></a>`df` | `int` |  |
| <a name="fld-naturalsplinebasis.knots"></a>`knots` | `real vector option` |  |

## Immutable Handle-Based Formula &amp; Design-Matrix Builder (\`G22\`)

### <a name="type-var_kind"></a>`var_kind`

```sml
datatype var_kind =
    VarNumeric
  | VarFactor of {levels : int, contrast : contrast_kind}
```

Variable metadata kind registered in an immutable formula handle (`g22ya`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-varnumeric"></a>`VarNumeric` |  | Continuous numeric predictor or response variable. |
| <a name="con-varfactor"></a>`VarFactor` | `{levels : int, contrast : contrast_kind}` | Categorical factor coded in `0..levels-1` with contrast encoding. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varfactor.levels"></a>`levels` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varfactor.contrast"></a>`contrast` | `contrast_kind` |  |

### <a name="type-var_spec"></a>`var_spec`

```sml
type var_spec = {name : string, kind : var_kind}
```

Named variable descriptor for [`createHandle`](#val-createhandle).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-var_spec.name"></a>`name` | `string` |  |
| <a name="fld-var_spec.kind"></a>`kind` | `var_kind` |  |

### <a name="type-handle_t"></a>`handle_t`

```sml
type handle_t
```

Immutable formula specification and submodel builder handle (zero mutable state).

### <a name="val-createhandle"></a>`createHandle`

```sml
val createHandle : {
  limits : StatsLimits.t,
  vars : var_spec vector,
  formula : string
} -> handle_t
```

`createHandle {limits, vars, formula}` creates an immutable `G22` formula handle validated under `limits`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on duplicate variable names, invalid factor levels, invalid formula, or limit violation.

**Equivalents** NAG `g22ya` (`nag_lm_formula_init`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createhandle.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-createhandle.vars"></a>`vars` | `var_spec vector` |  |
| <a name="fld-createhandle.formula"></a>`formula` | `string` |  |

### <a name="val-withformula"></a>`withFormula`

```sml
val withFormula : handle_t * string -> handle_t
```

`withFormula (h, formula)` returns an updated immutable handle with a new parsed formula validated against `h`'s limits.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid formula or limit violation.

### <a name="val-addterm"></a>`addTerm`

```sml
val addTerm : handle_t * string -> handle_t
```

`addTerm (h, term)` returns a new handle with Wilkinson term string `term` added to `h`'s current model.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid term or limit violation.

**Equivalents** NAG `g22ya` incremental submodel builder.

### <a name="val-dropterm"></a>`dropTerm`

```sml
val dropTerm : handle_t * string -> handle_t
```

`dropTerm (h, term)` returns a new handle with Wilkinson term string `term` removed from `h`'s current model.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid term or limit violation.

### <a name="val-withcontrast"></a>`withContrast`

```sml
val withContrast : handle_t * string * contrast_kind -> handle_t
```

`withContrast (h, varName, kind)` returns a new handle overriding the contrast coding of categorical variable `varName`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `varName` is unknown or not a categorical factor.

### <a name="val-handleformula"></a>`handleFormula`

```sml
val handleFormula : handle_t -> formula
```

`handleFormula h` returns the parsed [`formula`](#type-formula) currently held by `h`.

### <a name="val-handletermnames"></a>`handleTermNames`

```sml
val handleTermNames : handle_t -> string vector
```

`handleTermNames h` returns the expanded fixed-effect term names of `h`.

### <a name="val-builddesignmatrix"></a>`buildDesignMatrix`

```sml
val buildDesignMatrix : handle_t -> {
  numeric : (string * Tensor.f64) list,
  categorical : (string * int vector) list
} -> {
  x : Tensor.f64,
  y : Tensor.f64 option,
  offset : Tensor.f64 option,
  columnNames : string vector,
  termIndices : int vector
}
```

`buildDesignMatrix h data` constructs the `[n, p]` design matrix `x`, optional response `y`, optional `offset`, and column labels for [`Regression`](../str/Regression.md)/[`Glm`](../str/Glm.md)/[`MixedEffects`](../str/MixedEffects.md).

Enforces `h`'s [`StatsLimits.t`](../../stats-core/sig/STATS_LIMITS.md#type-t) pre-allocation caps on sample count, column count, and byte footprint before allocation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing variables, length mismatch, out-of-range factor codes, non-finite values, or limit violation.

**Equivalents** NAG `g22za` (`nag_lm_design_matrix`); R `stats::model.matrix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-builddesignmatrix.numeric"></a>`numeric` | `(string * Tensor.f64) list` |  |
| <a name="fld-builddesignmatrix.categorical"></a>`categorical` | `(string * int vector) list` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_formula\_sig.sml; do not edit.</sub>
