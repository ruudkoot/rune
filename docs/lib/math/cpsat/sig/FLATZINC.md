# signature FLATZINC

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **FLATZINC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/cpsat/flatzinc\_sig.sml](../../../../../lib/math/cpsat/flatzinc_sig.sml) |

## Synopsis

```sml
signature FLATZINC
structure FlatZinc :> FLATZINC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FlatZinc`](../str/FlatZinc.md) | Complete FlatZinc 2.0 lexer, parser, CP-SAT flattener, and solution checker. | [lib/math/cpsat/flatzinc.sml](../../../../../lib/math/cpsat/flatzinc.sml) |

Complete FlatZinc 2.0 lexer, parser, CP-SAT flattener, and solution checker.

Parses FlatZinc 2.0 source strings bounded by [`CpSatLimits.t`](../sig/CPSAT_LIMITS.md#type-t), flattens
standard FlatZinc 2.0 predicates, set constraints via Boolean vectors, and
custom OR-Tools mznlib globals into [`CpModel.t`](../sig/CP_MODEL.md#type-t), independently verifies
candidate assignments against the parsed AST, and formats MiniZinc output.

**Equivalents** Google OR-Tools v10.0 `ortools/flatzinc` (`Parser`, `Model`,
`CpModelFzSolver`, `CheckSolution`).

## Contents

[FlatZinc 2.0 Abstract Syntax Tree](#flatzinc-20-abstract-syntax-tree) &middot;
[Flattening, Solving, Verification, and Formatting](#flattening-solving-verification-and-formatting)

## Interface

<pre>
signature FLATZINC =
sig
  datatype <a href="#type-fz_domain">fz_domain</a> =
      <a href="#con-dombool">DomBool</a>
    | <a href="#con-domallint">DomAllInt</a>
    | <a href="#con-domintrange">DomIntRange</a> of IntInf.int * IntInf.int
    | <a href="#con-domintset">DomIntSet</a> of IntInf.int list
    | <a href="#con-domfloat">DomFloat</a>
    | <a href="#con-domfloatrange">DomFloatRange</a> of real * real
    | <a href="#con-domsetof">DomSetOf</a> of fz_domain
  datatype <a href="#type-expr">expr</a> =
      <a href="#con-ebool">EBool</a> of bool
    | <a href="#con-eint">EInt</a> of IntInf.int
    | <a href="#con-efloat">EFloat</a> of real
    | <a href="#con-estring">EString</a> of string
    | <a href="#con-esetrange">ESetRange</a> of IntInf.int * IntInf.int
    | <a href="#con-esetlit">ESetLit</a> of IntInf.int list
    | <a href="#con-eident">EIdent</a> of string
    | <a href="#con-earrayaccess">EArrayAccess</a> of string * IntInf.int
    | <a href="#con-earraylit">EArrayLit</a> of expr list
  datatype <a href="#type-ann">ann</a> =
      <a href="#con-annatom">AnnAtom</a> of string
    | <a href="#con-anncall">AnnCall</a> of string * ann list
    | <a href="#con-annexpr">AnnExpr</a> of expr
    | <a href="#con-annarray">AnnArray</a> of ann list
  type <a href="#type-pred_decl">pred_decl</a> = {
    <a href="#fld-pred_decl.name">name</a> : string,
    <a href="#fld-pred_decl.params">params</a> : (string * string) list
  }
  type <a href="#type-par_decl">par_decl</a> = {
    <a href="#fld-par_decl.name">name</a> : string,
    <a href="#fld-par_decl.ty">ty</a> : string,
    <a href="#fld-par_decl.indexrange">indexRange</a> : (IntInf.int * IntInf.int) option,
    <a href="#fld-par_decl.value">value</a> : expr
  }
  type <a href="#type-var_decl">var_decl</a> = {
    <a href="#fld-var_decl.name">name</a> : string,
    <a href="#fld-var_decl.domain">domain</a> : fz_domain,
    <a href="#fld-var_decl.isarray">isArray</a> : bool,
    <a href="#fld-var_decl.indexrange">indexRange</a> : (IntInf.int * IntInf.int) option,
    <a href="#fld-var_decl.annotations">annotations</a> : ann list,
    <a href="#fld-var_decl.rhs">rhs</a> : expr option
  }
  type <a href="#type-constraint_decl">constraint_decl</a> = {
    <a href="#fld-constraint_decl.name">name</a> : string,
    <a href="#fld-constraint_decl.args">args</a> : expr list,
    <a href="#fld-constraint_decl.annotations">annotations</a> : ann list
  }
  datatype <a href="#type-solve_goal">solve_goal</a> =
      <a href="#con-satisfy">Satisfy</a>
    | <a href="#con-minimize">Minimize</a> of expr
    | <a href="#con-maximize">Maximize</a> of expr
  type <a href="#type-solve_decl">solve_decl</a> = {
    <a href="#fld-solve_decl.goal">goal</a> : solve_goal,
    <a href="#fld-solve_decl.annotations">annotations</a> : ann list
  }
  type <a href="#type-model">model</a> = {
    <a href="#fld-model.predicates">predicates</a> : pred_decl list,
    <a href="#fld-model.parameters">parameters</a> : par_decl list,
    <a href="#fld-model.variables">variables</a> : var_decl list,
    <a href="#fld-model.constraints">constraints</a> : constraint_decl list,
    <a href="#fld-model.solve">solve</a> : solve_decl
  }
  datatype <a href="#type-sol_val">sol_val</a> =
      <a href="#con-solbool">SolBool</a> of bool
    | <a href="#con-solint">SolInt</a> of IntInf.int
    | <a href="#con-solintset">SolIntSet</a> of IntInf.int list
  type <a href="#type-flattened">flattened</a>
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : CpSolver.status,
    <a href="#fld-solution.values">values</a> : (string * sol_val) list,
    <a href="#fld-solution.objectivevalue">objectiveValue</a> : real option,
    <a href="#fld-solution.cpresponse">cpResponse</a> : CpSolver.response
  }
  val <a href="#val-parse">parse</a> : CpSatLimits.t -&gt; string -&gt; model
  val <a href="#val-flatten">flatten</a> : CpSatLimits.t -&gt; model -&gt; flattened
  val <a href="#val-cpmodel">cpModel</a> : flattened -&gt; CpModel.t
  val <a href="#val-tocpmodel">toCpModel</a> : CpSatLimits.t -&gt; model -&gt; CpModel.t
  val <a href="#val-extractsolution">extractSolution</a> : flattened * IntInf.int vector -&gt; (string * sol_val) list
  val <a href="#val-checksolution">checkSolution</a> : model * (string * sol_val) list -&gt; string option
  val <a href="#val-formatsolution">formatSolution</a> : model * solution -&gt; string
  val <a href="#val-solve">solve</a> : CpSolver.options -&gt; model -&gt; solution
  val <a href="#val-solvestring">solveString</a> : CpSolver.options -&gt; string -&gt; solution
end
</pre>

## FlatZinc 2.0 Abstract Syntax Tree

### <a name="type-fz_domain"></a>`fz_domain`

```sml
datatype fz_domain =
    DomBool
  | DomAllInt
  | DomIntRange of IntInf.int * IntInf.int
  | DomIntSet of IntInf.int list
  | DomFloat
  | DomFloatRange of real * real
  | DomSetOf of fz_domain
```

Declared domain of a FlatZinc variable or set element universe.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dombool"></a>`DomBool` |  | Boolean variable domain (`false..true`). |
| <a name="con-domallint"></a>`DomAllInt` |  | Unbounded integer declaration (`var int`). |
| <a name="con-domintrange"></a>`DomIntRange` | `IntInf.int * IntInf.int` | Closed integer interval `lo..hi`. |
| <a name="con-domintset"></a>`DomIntSet` | `IntInf.int list` | Explicit finite integer value list `{v1, ...}`. |
| <a name="con-domfloat"></a>`DomFloat` |  | Unbounded float declaration (`var float`). |
| <a name="con-domfloatrange"></a>`DomFloatRange` | `real * real` | Closed floating-point interval `lo..hi`. |
| <a name="con-domsetof"></a>`DomSetOf` | `fz_domain` | Set-of-integers domain (`var set of dom`). |

### <a name="type-expr"></a>`expr`

```sml
datatype expr =
    EBool of bool
  | EInt of IntInf.int
  | EFloat of real
  | EString of string
  | ESetRange of IntInf.int * IntInf.int
  | ESetLit of IntInf.int list
  | EIdent of string
  | EArrayAccess of string * IntInf.int
  | EArrayLit of expr list
```

FlatZinc 2.0 scalar, set, array, or identifier expression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ebool"></a>`EBool` | `bool` | Boolean literal `true` or `false`. |
| <a name="con-eint"></a>`EInt` | `IntInf.int` | Exact integer literal. |
| <a name="con-efloat"></a>`EFloat` | `real` | Floating-point literal. |
| <a name="con-estring"></a>`EString` | `string` | Double-quoted string literal. |
| <a name="con-esetrange"></a>`ESetRange` | `IntInf.int * IntInf.int` | Closed integer set range `lo..hi`. |
| <a name="con-esetlit"></a>`ESetLit` | `IntInf.int list` | Explicit integer set literal `{v1, ...}`. |
| <a name="con-eident"></a>`EIdent` | `string` | Parameter or variable identifier. |
| <a name="con-earrayaccess"></a>`EArrayAccess` | `string * IntInf.int` | Indexed array element `arr[idx]`. |
| <a name="con-earraylit"></a>`EArrayLit` | `expr list` | Flat array literal `[e1, ...]`. |

### <a name="type-ann"></a>`ann`

```sml
datatype ann =
    AnnAtom of string
  | AnnCall of string * ann list
  | AnnExpr of expr
  | AnnArray of ann list
```

Structured FlatZinc annotation attached to variables, constraints, or solve items.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-annatom"></a>`AnnAtom` | `string` | Bare annotation identifier (e.g., `output_var`). |
| <a name="con-anncall"></a>`AnnCall` | `string * ann list` | Parameterized annotation `name(a1, ...)`. |
| <a name="con-annexpr"></a>`AnnExpr` | `expr` | Expression argument inside an annotation. |
| <a name="con-annarray"></a>`AnnArray` | `ann list` | Array of annotation items `[a1, ...]`. |

### <a name="type-pred_decl"></a>`pred_decl`

```sml
type pred_decl = {
  name : string,
  params : (string * string) list
}
```

Predicate header declaration `predicate name(params);`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pred_decl.name"></a>`name` | `string` | Declared predicate identifier. |
| <a name="fld-pred_decl.params"></a>`params` | `(string * string) list` | Parameter `(typeText, paramName)` pairs. |

### <a name="type-par_decl"></a>`par_decl`

```sml
type par_decl = {
  name : string,
  ty : string,
  indexRange : (IntInf.int * IntInf.int) option,
  value : expr
}
```

Parameter declaration `ty : name = value;`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-par_decl.name"></a>`name` | `string` | Parameter identifier. |
| <a name="fld-par_decl.ty"></a>`ty` | `string` | Base type tag (`bool`, `int`, `float`, `set of int`). |
| <a name="fld-par_decl.indexrange"></a>`indexRange` | `(IntInf.int * IntInf.int) option` | Optional 1D array index range `lo..hi`. |
| <a name="fld-par_decl.value"></a>`value` | `expr` | Parameter value expression. |

### <a name="type-var_decl"></a>`var_decl`

```sml
type var_decl = {
  name : string,
  domain : fz_domain,
  isArray : bool,
  indexRange : (IntInf.int * IntInf.int) option,
  annotations : ann list,
  rhs : expr option
}
```

Variable or variable-array declaration with annotations and optional alias RHS.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-var_decl.name"></a>`name` | `string` | Variable or array identifier. |
| <a name="fld-var_decl.domain"></a>`domain` | `fz_domain` | Scalar or element domain specification. |
| <a name="fld-var_decl.isarray"></a>`isArray` | `bool` | `true` for array declarations, `false` for scalars. |
| <a name="fld-var_decl.indexrange"></a>`indexRange` | `(IntInf.int * IntInf.int) option` | Optional 1D array index range `lo..hi`. |
| <a name="fld-var_decl.annotations"></a>`annotations` | `ann list` | Attached `::` annotations. |
| <a name="fld-var_decl.rhs"></a>`rhs` | `expr option` | Optional defining expression or array literal. |

### <a name="type-constraint_decl"></a>`constraint_decl`

```sml
type constraint_decl = {
  name : string,
  args : expr list,
  annotations : ann list
}
```

Constraint item `constraint name(args) annotations;`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constraint_decl.name"></a>`name` | `string` | Constraint predicate name. |
| <a name="fld-constraint_decl.args"></a>`args` | `expr list` | Argument expressions in declaration order. |
| <a name="fld-constraint_decl.annotations"></a>`annotations` | `ann list` | Attached `::` annotations. |

### <a name="type-solve_goal"></a>`solve_goal`

```sml
datatype solve_goal =
    Satisfy
  | Minimize of expr
  | Maximize of expr
```

Optimization or satisfaction goal of a FlatZinc [`solve`](#val-solve) item.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-satisfy"></a>`Satisfy` |  | Pure constraint satisfaction (`solve satisfy;`). |
| <a name="con-minimize"></a>`Minimize` | `expr` | Minimize objective expression (`solve minimize e;`). |
| <a name="con-maximize"></a>`Maximize` | `expr` | Maximize objective expression (`solve maximize e;`). |

### <a name="type-solve_decl"></a>`solve_decl`

```sml
type solve_decl = {
  goal : solve_goal,
  annotations : ann list
}
```

Solve item carrying the goal and search or warm-start annotations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_decl.goal"></a>`goal` | `solve_goal` | Satisfaction or optimization objective. |
| <a name="fld-solve_decl.annotations"></a>`annotations` | `ann list` | Search strategy and warm-start annotations. |

### <a name="type-model"></a>`model`

```sml
type model = {
  predicates : pred_decl list,
  parameters : par_decl list,
  variables : var_decl list,
  constraints : constraint_decl list,
  solve : solve_decl
}
```

Complete immutable parsed FlatZinc 2.0 model AST.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model.predicates"></a>`predicates` | `pred_decl list` | Predicate declarations in file order. |
| <a name="fld-model.parameters"></a>`parameters` | `par_decl list` | Parameter definitions in file order. |
| <a name="fld-model.variables"></a>`variables` | `var_decl list` | Variable declarations in file order. |
| <a name="fld-model.constraints"></a>`constraints` | `constraint_decl list` | Constraint applications in file order. |
| <a name="fld-model.solve"></a>`solve` | `solve_decl` | Required terminal [`solve`](#val-solve) item. |

## Flattening, Solving, Verification, and Formatting

### <a name="type-sol_val"></a>`sol_val`

```sml
datatype sol_val =
    SolBool of bool
  | SolInt of IntInf.int
  | SolIntSet of IntInf.int list
```

Concrete value assigned to a FlatZinc scalar variable in a solution.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solbool"></a>`SolBool` | `bool` | Assigned Boolean value. |
| <a name="con-solint"></a>`SolInt` | `IntInf.int` | Assigned exact integer value. |
| <a name="con-solintset"></a>`SolIntSet` | `IntInf.int list` | Assigned sorted integer set value. |

### <a name="type-flattened"></a>`flattened`

```sml
type flattened
```

Abstract flattened FlatZinc model linking a [`CpModel.t`](../sig/CP_MODEL.md#type-t) to original variable names.

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : CpSolver.status,
  values : (string * sol_val) list,
  objectiveValue : real option,
  cpResponse : CpSolver.response
}
```

Complete FlatZinc solve outcome with extracted variable values and CP-SAT response.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `CpSolver.status` | Solver termination status. |
| <a name="fld-solution.values"></a>`values` | `(string * sol_val) list` | Extracted scalar variable assignments (empty if none). |
| <a name="fld-solution.objectivevalue"></a>`objectiveValue` | `real option` | Objective value for optimization models, else `NONE`. |
| <a name="fld-solution.cpresponse"></a>`cpResponse` | `CpSolver.response` | Underlying [`CpSolver.response`](../sig/CP_SOLVER.md#type-response) and counters. |

### <a name="val-parse"></a>`parse`

```sml
val parse : CpSatLimits.t -> string -> model
```

`parse lim text` lexes and parses FlatZinc 2.0 source `text` enforcing `lim`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`) on syntax errors or cap violations.

### <a name="val-flatten"></a>`flatten`

```sml
val flatten : CpSatLimits.t -> model -> flattened
```

`flatten lim model` flattens `model` into a [`flattened`](#type-flattened) CP-SAT representation under `lim`.

Supports standard FlatZinc 2.0 constraints, Boolean-vector set encodings,
half-reified constraints, search annotations, and custom OR-Tools mznlib globals.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) on unsupported predicates, malformed arguments, or exceeded limits.

### <a name="val-cpmodel"></a>`cpModel`

```sml
val cpModel : flattened -> CpModel.t
```

`cpModel fl` extracts the compiled immutable [`CpModel.t`](../sig/CP_MODEL.md#type-t) from `fl`.

### <a name="val-tocpmodel"></a>`toCpModel`

```sml
val toCpModel : CpSatLimits.t -> model -> CpModel.t
```

`toCpModel lim model` flattens `model` under `lim` and returns its [`CpModel.t`](../sig/CP_MODEL.md#type-t).

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) on malformed constraints, unsupported predicates, or exceeded limits.

### <a name="val-extractsolution"></a>`extractSolution`

```sml
val extractSolution : flattened * IntInf.int vector -> (string * sol_val) list
```

`extractSolution (fl, cpSol)` decodes CP-SAT solution vector `cpSol` into FlatZinc variable bindings.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : model * (string * sol_val) list -> string option
```

`checkSolution (model, values)` independently checks `values` directly against `model`'s AST.

Returns `NONE` iff every variable domain and every constraint in `model` holds.

### <a name="val-formatsolution"></a>`formatSolution`

```sml
val formatSolution : model * solution -> string
```

`formatSolution (model, sol)` formats `sol` in standard MiniZinc output syntax.

Emits `output_var` and `output_array` assignments terminated by standard
FlatZinc status separators.

### <a name="val-solve"></a>`solve`

```sml
val solve : CpSolver.options -> model -> solution
```

`solve opts model` flattens `model`, runs `CpSolver.solve opts`, and extracts verified values.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) on invalid options, flattening errors, or exceeded limits.

### <a name="val-solvestring"></a>`solveString`

```sml
val solveString : CpSolver.options -> string -> solution
```

`solveString opts text` parses `text` under `#limits opts` and solves it with `opts`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) on parse, flattening, option, or limit failures.

## See also

[`CP_MODEL`](../sig/CP_MODEL.md), [`CP_SOLVER`](../sig/CP_SOLVER.md), [`CPSAT_LIMITS`](../sig/CPSAT_LIMITS.md), [`CPSAT_ERROR`](../sig/CPSAT_ERROR.md)

---

<sub>Generated by runedoc from lib/math/cpsat/flatzinc\_sig.sml; do not edit.</sub>
