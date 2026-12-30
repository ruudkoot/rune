# structure StatsFormula

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsFormula**

|  |  |
| --- | --- |
| Signature | [`STATS_FORMULA`](../sig/STATS_FORMULA.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/stats/stats\_formula.sml](../../../../lib/stats/stats_formula.sml) |

## Synopsis

```sml
structure StatsFormula :> STATS_FORMULA
```

Wilkinson/R/lme4/survival statistical formula AST, depth- and term-bounded
parser, contrast matrices, and polynomial/spline basis builders.

## Members

What each means is on [`STATS_FORMULA`](../sig/STATS_FORMULA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`contrast_kind`](../sig/STATS_FORMULA.md#type-contrast_kind) | `ContrastTreatment` &#124; `ContrastSum` &#124; `ContrastHelmert` &#124; `ContrastPoly` &#124; `ContrastDiff` |
| type | [`formula`](../sig/STATS_FORMULA.md#type-formula) | *a type of its own* |
| type | [`handle_t`](../sig/STATS_FORMULA.md#type-handle_t) | *a type of its own* |
| datatype | [`ident_expr`](../sig/STATS_FORMULA.md#type-ident_expr) | `ExprVar` &#124; `ExprConst` &#124; `ExprNeg` &#124; `ExprAdd` &#124; `ExprSub` &#124; `ExprMul` &#124; `ExprDiv` &#124; `ExprPow` &#124; `ExprCall` |
| datatype | [`lhs`](../sig/STATS_FORMULA.md#type-lhs) | `LhsVar` &#124; `LhsTransform` &#124; `LhsSurv` &#124; `LhsSurvInterval` &#124; `LhsNone` |
| datatype | [`random_term`](../sig/STATS_FORMULA.md#type-random_term) | `RandomTerm` |
| datatype | [`smooth_kind`](../sig/STATS_FORMULA.md#type-smooth_kind) | `SmoothBspline` &#124; `SmoothCubic` &#124; `SmoothNatural` &#124; `SmoothThinPlate` |
| datatype | [`term_factor`](../sig/STATS_FORMULA.md#type-term_factor) | `FactorVar` &#124; `FactorTransform` &#124; `FactorIdent` &#124; `FactorContrast` &#124; `FactorPoly` &#124; `FactorBspline` &#124; `FactorNatSpline` &#124; `FactorSmooth` |
| datatype | [`var_kind`](../sig/STATS_FORMULA.md#type-var_kind) | `VarNumeric` &#124; `VarFactor` |
| type | [`var_spec`](../sig/STATS_FORMULA.md#type-var_spec) | `{kind : var_kind, name : string}` |
| val | [`addTerm`](../sig/STATS_FORMULA.md#val-addterm) | `handle_t * string -> handle_t` |
| val | [`bsplineBasis`](../sig/STATS_FORMULA.md#val-bsplinebasis) | `{degree : int, df : int, knots : real vector option} -> real Tensor.t -> real Tensor.t` |
| val | [`buildDesignMatrix`](../sig/STATS_FORMULA.md#val-builddesignmatrix) | `handle_t -> {categorical : (string * int vector) list, numeric : (string * real Tensor.t) list} -> {columnNames : string vector, offset : real Tensor.t option, termIndices : int vector, x : real Tensor.t, y : real Tensor.t option}` |
| val | [`contrastMatrix`](../sig/STATS_FORMULA.md#val-contrastmatrix) | `contrast_kind -> int -> real Tensor.t` |
| val | [`contrastSpecs`](../sig/STATS_FORMULA.md#val-contrastspecs) | `formula -> (string * contrast_kind) list` |
| val | [`createHandle`](../sig/STATS_FORMULA.md#val-createhandle) | `{formula : string, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, vars : var_spec vector} -> handle_t` |
| val | [`dropTerm`](../sig/STATS_FORMULA.md#val-dropterm) | `handle_t * string -> handle_t` |
| val | [`fixedTermNames`](../sig/STATS_FORMULA.md#val-fixedtermnames) | `formula -> string list` |
| val | [`fixedTerms`](../sig/STATS_FORMULA.md#val-fixedterms) | `formula -> term_factor list list` |
| val | [`handleFormula`](../sig/STATS_FORMULA.md#val-handleformula) | `handle_t -> formula` |
| val | [`handleTermNames`](../sig/STATS_FORMULA.md#val-handletermnames) | `handle_t -> string vector` |
| val | [`hasDot`](../sig/STATS_FORMULA.md#val-hasdot) | `formula -> bool` |
| val | [`hasIntercept`](../sig/STATS_FORMULA.md#val-hasintercept) | `formula -> bool` |
| val | [`lhsOf`](../sig/STATS_FORMULA.md#val-lhsof) | `formula -> lhs` |
| val | [`naturalSplineBasis`](../sig/STATS_FORMULA.md#val-naturalsplinebasis) | `{df : int, knots : real vector option} -> real Tensor.t -> real Tensor.t` |
| val | [`offsetVar`](../sig/STATS_FORMULA.md#val-offsetvar) | `formula -> string option` |
| val | [`parse`](../sig/STATS_FORMULA.md#val-parse) | `string -> formula` |
| val | [`parseWithLimits`](../sig/STATS_FORMULA.md#val-parsewithlimits) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> string -> formula` |
| val | [`polyBasis`](../sig/STATS_FORMULA.md#val-polybasis) | `{degree : int, orthogonal : bool} -> real Tensor.t -> real Tensor.t` |
| val | [`randomTerms`](../sig/STATS_FORMULA.md#val-randomterms) | `formula -> random_term list` |
| val | [`smoothTerms`](../sig/STATS_FORMULA.md#val-smoothterms) | `formula -> {df : int, kind : smooth_kind, var : string} list` |
| val | [`toString`](../sig/STATS_FORMULA.md#val-tostring) | `formula -> string` |
| val | [`withContrast`](../sig/STATS_FORMULA.md#val-withcontrast) | `handle_t * string * contrast_kind -> handle_t` |
| val | [`withFormula`](../sig/STATS_FORMULA.md#val-withformula) | `handle_t * string -> handle_t` |

---

<sub>Generated by runedoc from lib/stats/stats\_formula.sml; do not edit.</sub>
