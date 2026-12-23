# signature DIM_ANALYSIS

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **DIM_ANALYSIS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/units/dim\_analysis\_sig.sml](../../../../lib/units/dim_analysis_sig.sml) |

## Synopsis

```sml
signature DIM_ANALYSIS
structure DimAnalysis :> DIM_ANALYSIS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DimAnalysis`](../str/DimAnalysis.md) | Exact `Rational.t` dimensional analysis engine: Buckingham Pi theorem, scaling-law exponent solver, symbolic formula homogeneity checking, dimension-matrix rank and independence, and dimensional change of basis. | [lib/units/dim\_analysis.sml](../../../../lib/units/dim_analysis.sml) |

Exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) dimensional analysis engine: Buckingham Pi theorem,
scaling-law exponent solver, symbolic formula homogeneity checking,
dimension-matrix rank and independence, and dimensional change of basis.

## Interface

<pre>
signature DIM_ANALYSIS =
sig
  type <a href="#type-var_spec">var_spec</a> = {
    <a href="#fld-var_spec.name">name</a> : string,
    <a href="#fld-var_spec.dim">dim</a> : Dimension.t
  }
  type <a href="#type-pi_group">pi_group</a> = {
    <a href="#fld-pi_group.label">label</a> : string,
    <a href="#fld-pi_group.factors">factors</a> : (string * Rational.t) list
  }
  datatype <a href="#type-scaling_solution">scaling_solution</a> =
      <a href="#con-unique">Unique</a> of (string * Rational.t) list
    | <a href="#con-underdetermined">Underdetermined</a> of {
        <a href="#fld-underdetermined.particular">particular</a> : (string * Rational.t) list,
        <a href="#fld-underdetermined.nullspace">nullspace</a> : (string * Rational.t) list list
      }
    | <a href="#con-inconsistent">Inconsistent</a> of string
  datatype <a href="#type-dim_expr">dim_expr</a> =
      <a href="#con-dimconst">DimConst</a> of Dimension.t
    | <a href="#con-dimvar">DimVar</a> of string
    | <a href="#con-dimadd">DimAdd</a> of dim_expr * dim_expr
    | <a href="#con-dimsub">DimSub</a> of dim_expr * dim_expr
    | <a href="#con-dimmul">DimMul</a> of dim_expr * dim_expr
    | <a href="#con-dimdiv">DimDiv</a> of dim_expr * dim_expr
    | <a href="#con-dimpow">DimPow</a> of dim_expr * int
    | <a href="#con-dimpowrat">DimPowRat</a> of dim_expr * Rational.t
    | <a href="#con-dimunarydimless">DimUnaryDimless</a> of string * dim_expr
    | <a href="#con-dimtrig">DimTrig</a> of string * dim_expr
  datatype <a href="#type-check_result">check_result</a> =
      <a href="#con-homogeneous">Homogeneous</a> of Dimension.t
    | <a href="#con-inhomogeneous">Inhomogeneous</a> of {
        <a href="#fld-inhomogeneous.message">message</a> : string,
        <a href="#fld-inhomogeneous.expected">expected</a> : Dimension.t option,
        <a href="#fld-inhomogeneous.actual">actual</a> : Dimension.t option
      }
  val <a href="#val-buckinghampi">buckinghamPi</a> : var_spec list -&gt; pi_group list
  val <a href="#val-buckinghampiwith">buckinghamPiWith</a> : UnitLimits.t -&gt; var_spec list -&gt; pi_group list
  val <a href="#val-buckinghampiwithrepeating">buckinghamPiWithRepeating</a> : {
    <a href="#fld-buckinghampiwithrepeating.vars">vars</a> : var_spec list,
    <a href="#fld-buckinghampiwithrepeating.repeating">repeating</a> : string list
  } -&gt; pi_group list
  val <a href="#val-solvescaling">solveScaling</a> : {
    <a href="#fld-solvescaling.target">target</a> : Dimension.t,
    <a href="#fld-solvescaling.vars">vars</a> : var_spec list
  } -&gt; scaling_solution
  val <a href="#val-checkformula">checkFormula</a> : {
    <a href="#fld-checkformula.env">env</a> : var_spec list,
    <a href="#fld-checkformula.expr">expr</a> : dim_expr
  } -&gt; check_result
  val <a href="#val-checkequation">checkEquation</a> : {
    <a href="#fld-checkequation.env">env</a> : var_spec list,
    <a href="#fld-checkequation.lhs">lhs</a> : dim_expr,
    <a href="#fld-checkequation.rhs">rhs</a> : dim_expr
  } -&gt; check_result
  val <a href="#val-dimensionrank">dimensionRank</a> : Dimension.t list -&gt; int
  val <a href="#val-isindependent">isIndependent</a> : Dimension.t list -&gt; bool
  val <a href="#val-changebasis">changeBasis</a> : {
    <a href="#fld-changebasis.newbasis">newBasis</a> : var_spec list,
    <a href="#fld-changebasis.target">target</a> : Dimension.t
  } -&gt; (string * Rational.t) list
  val <a href="#val-formatpigroup">formatPiGroup</a> : pi_group -&gt; string
end
</pre>

### <a name="type-var_spec"></a>`var_spec`

```sml
type var_spec = {
  name : string,
  dim : Dimension.t
}
```

Named physical variable with its assigned [`Dimension.t`](../sig/DIMENSION.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-var_spec.name"></a>`name` | `string` |  |
| <a name="fld-var_spec.dim"></a>`dim` | `Dimension.t` |  |

### <a name="type-pi_group"></a>`pi_group`

```sml
type pi_group = {
  label : string,
  factors : (string * Rational.t) list
}
```

Canonical dimensionless Pi group expressed as a product of variable powers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pi_group.label"></a>`label` | `string` |  |
| <a name="fld-pi_group.factors"></a>`factors` | `(string * Rational.t) list` |  |

### <a name="type-scaling_solution"></a>`scaling_solution`

```sml
datatype scaling_solution =
    Unique of (string * Rational.t) list
  | Underdetermined of {
      particular : (string * Rational.t) list,
      nullspace : (string * Rational.t) list list
    }
  | Inconsistent of string
```

Result of solving `target = prod(var_i ^ e_i)` over exact rationals.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unique"></a>`Unique` | `(string * Rational.t) list` |  |
| <a name="con-underdetermined"></a>`Underdetermined` | `{ particular : (string * Rational.t) list, nullspace : (string * Rational.t) list list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-underdetermined.particular"></a>`particular` | `(string * Rational.t) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-underdetermined.nullspace"></a>`nullspace` | `(string * Rational.t) list list` |  |
| <a name="con-inconsistent"></a>`Inconsistent` | `string` |  |

### <a name="type-dim_expr"></a>`dim_expr`

```sml
datatype dim_expr =
    DimConst of Dimension.t
  | DimVar of string
  | DimAdd of dim_expr * dim_expr
  | DimSub of dim_expr * dim_expr
  | DimMul of dim_expr * dim_expr
  | DimDiv of dim_expr * dim_expr
  | DimPow of dim_expr * int
  | DimPowRat of dim_expr * Rational.t
  | DimUnaryDimless of string * dim_expr
  | DimTrig of string * dim_expr
```

Symbolic expression AST for static dimensional homogeneity checking.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dimconst"></a>`DimConst` | `Dimension.t` |  |
| <a name="con-dimvar"></a>`DimVar` | `string` |  |
| <a name="con-dimadd"></a>`DimAdd` | `dim_expr * dim_expr` |  |
| <a name="con-dimsub"></a>`DimSub` | `dim_expr * dim_expr` |  |
| <a name="con-dimmul"></a>`DimMul` | `dim_expr * dim_expr` |  |
| <a name="con-dimdiv"></a>`DimDiv` | `dim_expr * dim_expr` |  |
| <a name="con-dimpow"></a>`DimPow` | `dim_expr * int` |  |
| <a name="con-dimpowrat"></a>`DimPowRat` | `dim_expr * Rational.t` |  |
| <a name="con-dimunarydimless"></a>`DimUnaryDimless` | `string * dim_expr` |  |
| <a name="con-dimtrig"></a>`DimTrig` | `string * dim_expr` |  |

### <a name="type-check_result"></a>`check_result`

```sml
datatype check_result =
    Homogeneous of Dimension.t
  | Inhomogeneous of {
      message : string,
      expected : Dimension.t option,
      actual : Dimension.t option
    }
```

Result of checking dimensional homogeneity of a [`dim_expr`](#type-dim_expr) or equation `lhs = rhs`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-homogeneous"></a>`Homogeneous` | `Dimension.t` |  |
| <a name="con-inhomogeneous"></a>`Inhomogeneous` | `{ message : string, expected : Dimension.t option, actual : Dimension.t option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inhomogeneous.message"></a>`message` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inhomogeneous.expected"></a>`expected` | `Dimension.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inhomogeneous.actual"></a>`actual` | `Dimension.t option` |  |

### <a name="val-buckinghampi"></a>`buckinghamPi`

```sml
val buckinghamPi : var_spec list -> pi_group list
```

`buckinghamPi vars` computes a canonical integer-cleared basis of dimensionless Pi groups via exact rational Gaussian elimination.

**Raises** [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) with `LimitExceeded` if `length vars > #maxPiVars UnitLimits.default`.

### <a name="val-buckinghampiwith"></a>`buckinghamPiWith`

```sml
val buckinghamPiWith : UnitLimits.t -> var_spec list -> pi_group list
```

`buckinghamPiWith lim vars` runs Buckingham Pi enforcing DoS limits `lim`.

### <a name="val-buckinghampiwithrepeating"></a>`buckinghamPiWithRepeating`

```sml
val buckinghamPiWithRepeating : {
  vars : var_spec list,
  repeating : string list
} -> pi_group list
```

`buckinghamPiWithRepeating {vars, repeating}` computes Pi groups normalized over the caller-chosen independent `repeating` variable names.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buckinghampiwithrepeating.vars"></a>`vars` | `var_spec list` |  |
| <a name="fld-buckinghampiwithrepeating.repeating"></a>`repeating` | `string list` |  |

### <a name="val-solvescaling"></a>`solveScaling`

```sml
val solveScaling : {
  target : Dimension.t,
  vars : var_spec list
} -> scaling_solution
```

`solveScaling {target, vars}` solves `target = prod(var_i ^ e_i)` for exact rational exponents over `Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvescaling.target"></a>`target` | `Dimension.t` |  |
| <a name="fld-solvescaling.vars"></a>`vars` | `var_spec list` |  |

### <a name="val-checkformula"></a>`checkFormula`

```sml
val checkFormula : {
  env : var_spec list,
  expr : dim_expr
} -> check_result
```

`checkFormula {env, expr}` verifies dimensional consistency of `expr` under variable dimension environment `env`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkformula.env"></a>`env` | `var_spec list` |  |
| <a name="fld-checkformula.expr"></a>`expr` | `dim_expr` |  |

### <a name="val-checkequation"></a>`checkEquation`

```sml
val checkEquation : {
  env : var_spec list,
  lhs : dim_expr,
  rhs : dim_expr
} -> check_result
```

`checkEquation {env, lhs, rhs}` verifies that `lhs` and `rhs` are both homogeneous and share compatible dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkequation.env"></a>`env` | `var_spec list` |  |
| <a name="fld-checkequation.lhs"></a>`lhs` | `dim_expr` |  |
| <a name="fld-checkequation.rhs"></a>`rhs` | `dim_expr` |  |

### <a name="val-dimensionrank"></a>`dimensionRank`

```sml
val dimensionRank : Dimension.t list -> int
```

`dimensionRank dims` computes the exact linear rank of `dims` over `Q`.

### <a name="val-isindependent"></a>`isIndependent`

```sml
val isIndependent : Dimension.t list -> bool
```

`isIndependent dims` returns `true` iff `dims` are dimensionally linearly independent over `Q`.

### <a name="val-changebasis"></a>`changeBasis`

```sml
val changeBasis : {
  newBasis : var_spec list,
  target : Dimension.t
} -> (string * Rational.t) list
```

`changeBasis {newBasis, target}` expresses `target` as exact rational powers of an independent `newBasis` (e.g., `{c, hbar, G}` Planck basis or `{F, L, T}`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-changebasis.newbasis"></a>`newBasis` | `var_spec list` |  |
| <a name="fld-changebasis.target"></a>`target` | `Dimension.t` |  |

### <a name="val-formatpigroup"></a>`formatPiGroup`

```sml
val formatPiGroup : pi_group -> string
```

`formatPiGroup g` renders `g` in readable ASCII product/quotient form (e.g., `"Pi1 = rho * v * L / mu"`).

---

<sub>Generated by runedoc from lib/units/dim\_analysis\_sig.sml; do not edit.</sub>
