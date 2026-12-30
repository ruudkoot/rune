# signature NAG_C05

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_C05**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_c05\_sig.sml](../../../../../lib/compat/nag/core/nag_c05_sig.sml) |

## Synopsis

```sml
signature NAG_C05
structure NagC05 :> NAG_C05
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagC05`](../str/NagC05.md) | NAG Mark 31.1 Chapter C05 transcendental roots and nonlinear systems facade. | [lib/compat/nag/core/nag\_c05.sml](../../../../../lib/compat/nag/core/nag_c05.sml) |

NAG Mark 31.1 Chapter `C05` transcendental roots and nonlinear systems facade.

Shallow delegation over [`RootFind`](../../../math/float/str/RootFind.md) and [`Special`](../../../math/float/str/Special.md) exposing canonical NAG
`C05` short names ([`c05ay`](#val-c05ay), [`c05az`](#val-c05az), [`c05ba`](#val-c05ba), [`c05bb`](#val-c05bb), [`c05qb`](#val-c05qb), [`c05qc`](#val-c05qc),
[`c05rb`](#val-c05rb), [`c05rc`](#val-c05rc)), descriptive long aliases, and a pure immutable step-state
reverse-communication adapter for [`c05az`](#val-c05az).

**Equivalents** NAG Mark 31.1 `C05` ([`c05ay`](#val-c05ay), [`c05az`](#val-c05az), [`c05ba`](#val-c05ba), [`c05bb`](#val-c05bb),
[`c05qb`](#val-c05qb), [`c05qc`](#val-c05qc), [`c05rb`](#val-c05rb), [`c05rc`](#val-c05rc)); [`RootFind`](../../../math/float/str/RootFind.md); [`Special`](../../../math/float/str/Special.md).

## Contents

[Re-exported domain types](#re-exported-domain-types) &middot;
[Pure immutable reverse-communication types (\`c05az\`)](#pure-immutable-reverse-communication-types-c05az) &middot;
[Canonical NAG C05 short names](#canonical-nag-c05-short-names) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_C05 =
sig
  type <a href="#type-root_result">root_result</a> = RootFind.root_result
  type <a href="#type-bracket_result">bracket_result</a> = RootFind.bracket_result
  type <a href="#type-sys_result">sys_result</a> = RootFind.sys_result
  type <a href="#type-broyden_kind">broyden_kind</a> = RootFind.broyden_kind
  type <a href="#type-anderson_kind">anderson_kind</a> = RootFind.anderson_kind
  datatype <a href="#type-lambert_branch">lambert_branch</a> =
      <a href="#con-principalbranch">PrincipalBranch</a>
    | <a href="#con-lowerbranch">LowerBranch</a>
  type <a href="#type-c05az_state">c05az_state</a>
  datatype <a href="#type-c05az_input">c05az_input</a> =
      <a href="#con-c05azstart">C05azStart</a> of {
        <a href="#fld-c05azstart.a">a</a> : real,
        <a href="#fld-c05azstart.b">b</a> : real,
        <a href="#fld-c05azstart.tol">tol</a> : real,
        <a href="#fld-c05azstart.maxiter">maxIter</a> : int
      }
    | <a href="#con-c05azeval">C05azEval</a> of {
        <a href="#fld-c05azeval.state">state</a> : c05az_state,
        <a href="#fld-c05azeval.fx">fx</a> : real
      }
  datatype <a href="#type-c05az_step">c05az_step</a> =
      <a href="#con-c05azneedeval">C05azNeedEval</a> of {
        <a href="#fld-c05azneedeval.x">x</a> : real,
        <a href="#fld-c05azneedeval.state">state</a> : c05az_state
      }
    | <a href="#con-c05azdone">C05azDone</a> of root_result
  val <a href="#val-c05ay">c05ay</a> : {
    <a href="#fld-c05ay.f">f</a> : real -&gt; real,
    <a href="#fld-c05ay.a">a</a> : real,
    <a href="#fld-c05ay.b">b</a> : real,
    <a href="#fld-c05ay.tol">tol</a> : real,
    <a href="#fld-c05ay.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-c05az">c05az</a> : c05az_input -&gt; c05az_step
  val <a href="#val-c05azinit">c05azInit</a> : {
    <a href="#fld-c05azinit.a">a</a> : real,
    <a href="#fld-c05azinit.b">b</a> : real,
    <a href="#fld-c05azinit.tol">tol</a> : real,
    <a href="#fld-c05azinit.maxiter">maxIter</a> : int
  } -&gt; c05az_step
  val <a href="#val-c05azstep">c05azStep</a> : c05az_state * real -&gt; c05az_step
  val <a href="#val-c05ba">c05ba</a> : lambert_branch * real -&gt; real
  val <a href="#val-c05bb">c05bb</a> : int * Complex.t -&gt; Complex.t
  val <a href="#val-c05qb">c05qb</a> : {
    <a href="#fld-c05qb.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-c05qb.x0">x0</a> : RealVector.vector,
    <a href="#fld-c05qb.tol">tol</a> : real
  } -&gt; sys_result
  val <a href="#val-c05qc">c05qc</a> : {
    <a href="#fld-c05qc.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-c05qc.x0">x0</a> : RealVector.vector,
    <a href="#fld-c05qc.tol">tol</a> : real,
    <a href="#fld-c05qc.maxeval">maxEval</a> : int
  } -&gt; sys_result
  val <a href="#val-c05rb">c05rb</a> : {
    <a href="#fld-c05rb.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-c05rb.jac">jac</a> : RealVector.vector -&gt; RealVector.vector vector,
    <a href="#fld-c05rb.x0">x0</a> : RealVector.vector,
    <a href="#fld-c05rb.tol">tol</a> : real
  } -&gt; sys_result
  val <a href="#val-c05rc">c05rc</a> : {
    <a href="#fld-c05rc.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-c05rc.jac">jac</a> : RealVector.vector -&gt; RealVector.vector vector,
    <a href="#fld-c05rc.x0">x0</a> : RealVector.vector,
    <a href="#fld-c05rc.tol">tol</a> : real,
    <a href="#fld-c05rc.maxeval">maxEval</a> : int
  } -&gt; sys_result
  val <a href="#val-nag_zero_cont_func_bd_1">nag_zero_cont_func_bd_1</a> : {
    <a href="#fld-nag_zero_cont_func_bd_1.f">f</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_bd_1.a">a</a> : real,
    <a href="#fld-nag_zero_cont_func_bd_1.b">b</a> : real,
    <a href="#fld-nag_zero_cont_func_bd_1.tol">tol</a> : real,
    <a href="#fld-nag_zero_cont_func_bd_1.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-nag_zero_cont_func_bd_rcomm">nag_zero_cont_func_bd_rcomm</a> : c05az_input -&gt; c05az_step
  val <a href="#val-nag_lambert_w">nag_lambert_w</a> : lambert_branch * real -&gt; real
  val <a href="#val-nag_lambert_w0">nag_lambert_w0</a> : real -&gt; real
  val <a href="#val-nag_lambert_wm1">nag_lambert_wm1</a> : real -&gt; real
  val <a href="#val-nag_lambert_w_complex">nag_lambert_w_complex</a> : int * Complex.t -&gt; Complex.t
  val <a href="#val-nag_zero_nonlin_eqns_hybrd_easy">nag_zero_nonlin_eqns_hybrd_easy</a> : {
    <a href="#fld-nag_zero_nonlin_eqns_hybrd_easy.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrd_easy.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrd_easy.tol">tol</a> : real
  } -&gt; sys_result
  val <a href="#val-nag_zero_nonlin_eqns_hybrd">nag_zero_nonlin_eqns_hybrd</a> : {
    <a href="#fld-nag_zero_nonlin_eqns_hybrd.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrd.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrd.tol">tol</a> : real,
    <a href="#fld-nag_zero_nonlin_eqns_hybrd.maxeval">maxEval</a> : int
  } -&gt; sys_result
  val <a href="#val-nag_zero_nonlin_eqns_hybrj_easy">nag_zero_nonlin_eqns_hybrj_easy</a> : {
    <a href="#fld-nag_zero_nonlin_eqns_hybrj_easy.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj_easy.jac">jac</a> : RealVector.vector -&gt; RealVector.vector vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj_easy.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj_easy.tol">tol</a> : real
  } -&gt; sys_result
  val <a href="#val-nag_zero_nonlin_eqns_hybrj">nag_zero_nonlin_eqns_hybrj</a> : {
    <a href="#fld-nag_zero_nonlin_eqns_hybrj.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj.jac">jac</a> : RealVector.vector -&gt; RealVector.vector vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj.tol">tol</a> : real,
    <a href="#fld-nag_zero_nonlin_eqns_hybrj.maxeval">maxEval</a> : int
  } -&gt; sys_result
  val <a href="#val-nag_zero_bracket">nag_zero_bracket</a> : {
    <a href="#fld-nag_zero_bracket.f">f</a> : real -&gt; real,
    <a href="#fld-nag_zero_bracket.a">a</a> : real,
    <a href="#fld-nag_zero_bracket.b">b</a> : real,
    <a href="#fld-nag_zero_bracket.factor">factor</a> : real,
    <a href="#fld-nag_zero_bracket.maxiter">maxIter</a> : int
  } -&gt; bracket_result option
  val <a href="#val-nag_zero_cont_func_toms748">nag_zero_cont_func_toms748</a> : {
    <a href="#fld-nag_zero_cont_func_toms748.f">f</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_toms748.a">a</a> : real,
    <a href="#fld-nag_zero_cont_func_toms748.b">b</a> : real,
    <a href="#fld-nag_zero_cont_func_toms748.abstol">absTol</a> : real,
    <a href="#fld-nag_zero_cont_func_toms748.reltol">relTol</a> : real,
    <a href="#fld-nag_zero_cont_func_toms748.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-nag_zero_cont_func_newton">nag_zero_cont_func_newton</a> : {
    <a href="#fld-nag_zero_cont_func_newton.f">f</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_newton.df">df</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_newton.x0">x0</a> : real,
    <a href="#fld-nag_zero_cont_func_newton.bracket">bracket</a> : (real * real) option,
    <a href="#fld-nag_zero_cont_func_newton.abstol">absTol</a> : real,
    <a href="#fld-nag_zero_cont_func_newton.reltol">relTol</a> : real,
    <a href="#fld-nag_zero_cont_func_newton.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-nag_zero_cont_func_halley">nag_zero_cont_func_halley</a> : {
    <a href="#fld-nag_zero_cont_func_halley.f">f</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_halley.df">df</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_halley.d2f">d2f</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_halley.x0">x0</a> : real,
    <a href="#fld-nag_zero_cont_func_halley.bracket">bracket</a> : (real * real) option,
    <a href="#fld-nag_zero_cont_func_halley.abstol">absTol</a> : real,
    <a href="#fld-nag_zero_cont_func_halley.reltol">relTol</a> : real,
    <a href="#fld-nag_zero_cont_func_halley.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-nag_zero_nonlin_eqns_newton">nag_zero_nonlin_eqns_newton</a> : {
    <a href="#fld-nag_zero_nonlin_eqns_newton.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_newton.jac">jac</a> : (RealVector.vector -&gt; RealVector.vector vector) option,
    <a href="#fld-nag_zero_nonlin_eqns_newton.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_newton.tol">tol</a> : real,
    <a href="#fld-nag_zero_nonlin_eqns_newton.maxiter">maxIter</a> : int
  } -&gt; sys_result
  val <a href="#val-nag_zero_nonlin_eqns_broyden">nag_zero_nonlin_eqns_broyden</a> : {
    <a href="#fld-nag_zero_nonlin_eqns_broyden.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_broyden.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_zero_nonlin_eqns_broyden.kind">kind</a> : broyden_kind,
    <a href="#fld-nag_zero_nonlin_eqns_broyden.tol">tol</a> : real,
    <a href="#fld-nag_zero_nonlin_eqns_broyden.maxiter">maxIter</a> : int
  } -&gt; sys_result
  val <a href="#val-nag_fixed_point_anderson">nag_fixed_point_anderson</a> : {
    <a href="#fld-nag_fixed_point_anderson.g">g</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_fixed_point_anderson.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_fixed_point_anderson.kind">kind</a> : anderson_kind,
    <a href="#fld-nag_fixed_point_anderson.m">m</a> : int,
    <a href="#fld-nag_fixed_point_anderson.beta">beta</a> : real,
    <a href="#fld-nag_fixed_point_anderson.tol">tol</a> : real,
    <a href="#fld-nag_fixed_point_anderson.maxiter">maxIter</a> : int
  } -&gt; sys_result
end
</pre>

## Re-exported domain types

### <a name="type-root_result"></a>`root_result`

```sml
type root_result = RootFind.root_result
```

Scalar 1D root-finding result ([`RootFind.root_result`](../../../math/float/sig/ROOT_FIND.md#type-root_result)).

### <a name="type-bracket_result"></a>`bracket_result`

```sml
type bracket_result = RootFind.bracket_result
```

Sign-changing bracket result ([`RootFind.bracket_result`](../../../math/float/sig/ROOT_FIND.md#type-bracket_result)).

### <a name="type-sys_result"></a>`sys_result`

```sml
type sys_result = RootFind.sys_result
```

Multivariate nonlinear system result ([`RootFind.sys_result`](../../../math/float/sig/ROOT_FIND.md#type-sys_result)).

### <a name="type-broyden_kind"></a>`broyden_kind`

```sml
type broyden_kind = RootFind.broyden_kind
```

Broyden update selector ([`RootFind.broyden_kind`](../../../math/float/sig/ROOT_FIND.md#type-broyden_kind)).

### <a name="type-anderson_kind"></a>`anderson_kind`

```sml
type anderson_kind = RootFind.anderson_kind
```

Anderson projection selector ([`RootFind.anderson_kind`](../../../math/float/sig/ROOT_FIND.md#type-anderson_kind)).

### <a name="type-lambert_branch"></a>`lambert_branch`

```sml
datatype lambert_branch =
    PrincipalBranch
  | LowerBranch
```

Real Lambert W branch selector for [`c05ba`](#val-c05ba).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-principalbranch"></a>`PrincipalBranch` |  | Principal branch `W_0(x)` for `x >= ~exp(~1)`. |
| <a name="con-lowerbranch"></a>`LowerBranch` |  | Lower real branch `W_{~1}(x)` for `~exp(~1) <= x <= 0`. |

## Pure immutable reverse-communication types (\`c05az\`)

### <a name="type-c05az_state"></a>`c05az_state`

```sml
type c05az_state
```

Pure immutable reverse-communication state for [`c05az`](#val-c05az).

### <a name="type-c05az_input"></a>`c05az_input`

```sml
datatype c05az_input =
    C05azStart of {
      a : real,
      b : real,
      tol : real,
      maxIter : int
    }
  | C05azEval of {
      state : c05az_state,
      fx : real
    }
```

Input step passed to [`c05az`](#val-c05az) ([`C05azStart`](#con-c05azstart) initializes; [`C05azEval`](#con-c05azeval) supplies `f x`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-c05azstart"></a>`C05azStart` | `{ a : real, b : real, tol : real, maxIter : int }` | Start a reverse-communication Brent/Bus-Dekker solve on bracket `[a, b]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azstart.a"></a>`a` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azstart.b"></a>`b` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azstart.tol"></a>`tol` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azstart.maxiter"></a>`maxIter` | `int` |  |
| <a name="con-c05azeval"></a>`C05azEval` | `{ state : c05az_state, fx : real }` | Supply function evaluation `fx = f x` for the previously requested abscissa. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azeval.state"></a>`state` | `c05az_state` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azeval.fx"></a>`fx` | `real` |  |

### <a name="type-c05az_step"></a>`c05az_step`

```sml
datatype c05az_step =
    C05azNeedEval of {
      x : real,
      state : c05az_state
    }
  | C05azDone of root_result
```

Output step returned by [`c05az`](#val-c05az), requesting an evaluation or reporting completion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-c05azneedeval"></a>`C05azNeedEval` | `{ x : real, state : c05az_state }` | Caller should evaluate `f x` and pass it back with `state`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azneedeval.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-c05azneedeval.state"></a>`state` | `c05az_state` |  |
| <a name="con-c05azdone"></a>`C05azDone` | `root_result` | Root-finding terminated with [`root_result`](#type-root_result). |

## Canonical NAG C05 short names

### <a name="val-c05ay"></a>`c05ay`

```sml
val c05ay : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> root_result
```

`c05ay spec` finds a 1D root on bracket `[a, b]` by safeguarded Brent/Bus-Dekker iteration.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `[a, b]` does not bracket a root or inputs are invalid.

**Equivalents** NAG [`c05ay`](#val-c05ay) ([`nag_zero_cont_func_bd_1`](#val-nag_zero_cont_func_bd_1)); [`RootFind.brent`](../../../math/float/sig/ROOT_FIND.md#val-brent).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05ay.f"></a>`f` | `real -> real` |  |
| <a name="fld-c05ay.a"></a>`a` | `real` |  |
| <a name="fld-c05ay.b"></a>`b` | `real` |  |
| <a name="fld-c05ay.tol"></a>`tol` | `real` |  |
| <a name="fld-c05ay.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-c05az"></a>`c05az`

```sml
val c05az : c05az_input -> c05az_step
```

`c05az input` advances a pure step-state reverse-communication Brent/Bus-Dekker solve.

Delegates every step to [`RootFind.brent`](../../../math/float/sig/ROOT_FIND.md#val-brent) via a persistent immutable evaluation table.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds/options, unbracketed endpoints, or non-finite `fx`.

**Equivalents** NAG [`c05az`](#val-c05az) ([`nag_zero_cont_func_bd_rcomm`](#val-nag_zero_cont_func_bd_rcomm)).

### <a name="val-c05azinit"></a>`c05azInit`

```sml
val c05azInit : {
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> c05az_step
```

`c05azInit spec` initializes a reverse-communication Brent/Bus-Dekker solve ([`c05az`](#val-c05az)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if bounds or tolerances are invalid.

**Equivalents** NAG [`c05az`](#val-c05az) (`irevcm = 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05azinit.a"></a>`a` | `real` |  |
| <a name="fld-c05azinit.b"></a>`b` | `real` |  |
| <a name="fld-c05azinit.tol"></a>`tol` | `real` |  |
| <a name="fld-c05azinit.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-c05azstep"></a>`c05azStep`

```sml
val c05azStep : c05az_state * real -> c05az_step
```

`c05azStep (state, fx)` feeds evaluation `fx` into reverse-communication state `state`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on unbracketed endpoints or non-finite `fx`.

**Equivalents** NAG [`c05az`](#val-c05az) (`irevcm = 1`).

### <a name="val-c05ba"></a>`c05ba`

```sml
val c05ba : lambert_branch * real -> real
```

`c05ba (branch, x)` evaluates the real Lambert W function on the chosen branch.

**Equivalents** NAG [`c05ba`](#val-c05ba) ([`nag_lambert_w`](#val-nag_lambert_w)); [`Special.lambertW0`](../../../math/float/sig/SPECIAL.md#val-lambertw0), [`Special.lambertWm1`](../../../math/float/sig/SPECIAL.md#val-lambertwm1).

### <a name="val-c05bb"></a>`c05bb`

```sml
val c05bb : int * Complex.t -> Complex.t
```

`c05bb (k, z)` evaluates the `k`\-th complex branch `W_k(z)` of the Lambert W function.

**Equivalents** NAG [`c05bb`](#val-c05bb) ([`nag_lambert_w_complex`](#val-nag_lambert_w_complex)); [`Special.lambertWComplex`](../../../math/float/sig/SPECIAL.md#val-lambertwcomplex).

### <a name="val-c05qb"></a>`c05qb`

```sml
val c05qb : {
  f : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  tol : real
} -> sys_result
```

`c05qb spec` solves a dense nonlinear system via derivative-free Powell hybrid dogleg (easy interface).

Automatically budgets `maxEval = 200 * (n + 1)` evaluations.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty `x0`, mismatched dimensions, invalid `tol`, or non-finite values.

**Equivalents** NAG [`c05qb`](#val-c05qb) ([`nag_zero_nonlin_eqns_hybrd_easy`](#val-nag_zero_nonlin_eqns_hybrd_easy)); [`RootFind.powellHybrid`](../../../math/float/sig/ROOT_FIND.md#val-powellhybrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05qb.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-c05qb.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-c05qb.tol"></a>`tol` | `real` |  |

### <a name="val-c05qc"></a>`c05qc`

```sml
val c05qc : {
  f : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  tol : real,
  maxEval : int
} -> sys_result
```

`c05qc spec` solves a dense nonlinear system via derivative-free Powell hybrid dogleg.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

**Equivalents** NAG [`c05qc`](#val-c05qc) ([`nag_zero_nonlin_eqns_hybrd`](#val-nag_zero_nonlin_eqns_hybrd)); [`RootFind.powellHybrid`](../../../math/float/sig/ROOT_FIND.md#val-powellhybrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05qc.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-c05qc.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-c05qc.tol"></a>`tol` | `real` |  |
| <a name="fld-c05qc.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-c05rb"></a>`c05rb`

```sml
val c05rb : {
  f : RealVector.vector -> RealVector.vector,
  jac : RealVector.vector -> RealVector.vector vector,
  x0 : RealVector.vector,
  tol : real
} -> sys_result
```

`c05rb spec` solves a dense nonlinear system via Powell hybrid dogleg with user Jacobian (easy interface).

Automatically budgets `maxEval = 100 * (n + 1)` evaluations.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty `x0`, mismatched dimensions, invalid `tol`, or non-finite values.

**Equivalents** NAG [`c05rb`](#val-c05rb) ([`nag_zero_nonlin_eqns_hybrj_easy`](#val-nag_zero_nonlin_eqns_hybrj_easy)); [`RootFind.powellHybrid`](../../../math/float/sig/ROOT_FIND.md#val-powellhybrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05rb.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-c05rb.jac"></a>`jac` | `RealVector.vector -> RealVector.vector vector` |  |
| <a name="fld-c05rb.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-c05rb.tol"></a>`tol` | `real` |  |

### <a name="val-c05rc"></a>`c05rc`

```sml
val c05rc : {
  f : RealVector.vector -> RealVector.vector,
  jac : RealVector.vector -> RealVector.vector vector,
  x0 : RealVector.vector,
  tol : real,
  maxEval : int
} -> sys_result
```

`c05rc spec` solves a dense nonlinear system via Powell hybrid dogleg with user Jacobian.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

**Equivalents** NAG [`c05rc`](#val-c05rc) ([`nag_zero_nonlin_eqns_hybrj`](#val-nag_zero_nonlin_eqns_hybrj)); [`RootFind.powellHybrid`](../../../math/float/sig/ROOT_FIND.md#val-powellhybrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05rc.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-c05rc.jac"></a>`jac` | `RealVector.vector -> RealVector.vector vector` |  |
| <a name="fld-c05rc.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-c05rc.tol"></a>`tol` | `real` |  |
| <a name="fld-c05rc.maxeval"></a>`maxEval` | `int` |  |

## Descriptive long-name aliases

### <a name="val-nag_zero_cont_func_bd_1"></a>`nag_zero_cont_func_bd_1`

```sml
val nag_zero_cont_func_bd_1 : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> root_result
```

`nag_zero_cont_func_bd_1 spec` finds a 1D bracketed root via Brent/Bus-Dekker ([`c05ay`](#val-c05ay)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `[a, b]` does not bracket a root or inputs are invalid.

**Equivalents** NAG [`c05ay`](#val-c05ay) ([`nag_zero_cont_func_bd_1`](#val-nag_zero_cont_func_bd_1)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_cont_func_bd_1.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.a"></a>`a` | `real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.b"></a>`b` | `real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_cont_func_bd_rcomm"></a>`nag_zero_cont_func_bd_rcomm`

```sml
val nag_zero_cont_func_bd_rcomm : c05az_input -> c05az_step
```

`nag_zero_cont_func_bd_rcomm input` advances reverse-communication 1D root finding ([`c05az`](#val-c05az)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds/options, unbracketed endpoints, or non-finite `fx`.

**Equivalents** NAG [`c05az`](#val-c05az) ([`nag_zero_cont_func_bd_rcomm`](#val-nag_zero_cont_func_bd_rcomm)).

### <a name="val-nag_lambert_w"></a>`nag_lambert_w`

```sml
val nag_lambert_w : lambert_branch * real -> real
```

`nag_lambert_w (branch, x)` evaluates the real Lambert W function ([`c05ba`](#val-c05ba)).

**Equivalents** NAG [`c05ba`](#val-c05ba) ([`nag_lambert_w`](#val-nag_lambert_w)).

### <a name="val-nag_lambert_w0"></a>`nag_lambert_w0`

```sml
val nag_lambert_w0 : real -> real
```

`nag_lambert_w0 x` evaluates the principal real branch `W_0(x)`.

**Equivalents** NAG [`c05ba`](#val-c05ba); [`Special.lambertW0`](../../../math/float/sig/SPECIAL.md#val-lambertw0).

### <a name="val-nag_lambert_wm1"></a>`nag_lambert_wm1`

```sml
val nag_lambert_wm1 : real -> real
```

`nag_lambert_wm1 x` evaluates the lower real branch `W_{~1}(x)`.

**Equivalents** NAG [`c05ba`](#val-c05ba); [`Special.lambertWm1`](../../../math/float/sig/SPECIAL.md#val-lambertwm1).

### <a name="val-nag_lambert_w_complex"></a>`nag_lambert_w_complex`

```sml
val nag_lambert_w_complex : int * Complex.t -> Complex.t
```

`nag_lambert_w_complex (k, z)` evaluates the `k`\-th complex Lambert W branch ([`c05bb`](#val-c05bb)).

**Equivalents** NAG [`c05bb`](#val-c05bb) ([`nag_lambert_w_complex`](#val-nag_lambert_w_complex)).

### <a name="val-nag_zero_nonlin_eqns_hybrd_easy"></a>`nag_zero_nonlin_eqns_hybrd_easy`

```sml
val nag_zero_nonlin_eqns_hybrd_easy : {
  f : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  tol : real
} -> sys_result
```

`nag_zero_nonlin_eqns_hybrd_easy spec` solves a dense nonlinear system without Jacobian ([`c05qb`](#val-c05qb)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite evaluations.

**Equivalents** NAG [`c05qb`](#val-c05qb).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_nonlin_eqns_hybrd_easy.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrd_easy.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrd_easy.tol"></a>`tol` | `real` |  |

### <a name="val-nag_zero_nonlin_eqns_hybrd"></a>`nag_zero_nonlin_eqns_hybrd`

```sml
val nag_zero_nonlin_eqns_hybrd : {
  f : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  tol : real,
  maxEval : int
} -> sys_result
```

`nag_zero_nonlin_eqns_hybrd spec` solves a dense nonlinear system without Jacobian ([`c05qc`](#val-c05qc)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite evaluations.

**Equivalents** NAG [`c05qc`](#val-c05qc) ([`nag_zero_nonlin_eqns_hybrd`](#val-nag_zero_nonlin_eqns_hybrd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_nonlin_eqns_hybrd.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrd.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrd.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrd.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-nag_zero_nonlin_eqns_hybrj_easy"></a>`nag_zero_nonlin_eqns_hybrj_easy`

```sml
val nag_zero_nonlin_eqns_hybrj_easy : {
  f : RealVector.vector -> RealVector.vector,
  jac : RealVector.vector -> RealVector.vector vector,
  x0 : RealVector.vector,
  tol : real
} -> sys_result
```

`nag_zero_nonlin_eqns_hybrj_easy spec` solves a dense nonlinear system with user Jacobian ([`c05rb`](#val-c05rb)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite evaluations.

**Equivalents** NAG [`c05rb`](#val-c05rb).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_nonlin_eqns_hybrj_easy.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj_easy.jac"></a>`jac` | `RealVector.vector -> RealVector.vector vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj_easy.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj_easy.tol"></a>`tol` | `real` |  |

### <a name="val-nag_zero_nonlin_eqns_hybrj"></a>`nag_zero_nonlin_eqns_hybrj`

```sml
val nag_zero_nonlin_eqns_hybrj : {
  f : RealVector.vector -> RealVector.vector,
  jac : RealVector.vector -> RealVector.vector vector,
  x0 : RealVector.vector,
  tol : real,
  maxEval : int
} -> sys_result
```

`nag_zero_nonlin_eqns_hybrj spec` solves a dense nonlinear system with user Jacobian ([`c05rc`](#val-c05rc)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite evaluations.

**Equivalents** NAG [`c05rc`](#val-c05rc) ([`nag_zero_nonlin_eqns_hybrj`](#val-nag_zero_nonlin_eqns_hybrj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_nonlin_eqns_hybrj.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj.jac"></a>`jac` | `RealVector.vector -> RealVector.vector vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_zero_nonlin_eqns_hybrj.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-nag_zero_bracket"></a>`nag_zero_bracket`

```sml
val nag_zero_bracket : {
  f : real -> real,
  a : real,
  b : real,
  factor : real,
  maxIter : int
} -> bracket_result option
```

`nag_zero_bracket spec` geometrically expands `[a, b]` to bracket a root.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, factor, or non-finite evaluations.

**Equivalents** [`RootFind.bracket`](../../../math/float/sig/ROOT_FIND.md#val-bracket).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_bracket.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_zero_bracket.a"></a>`a` | `real` |  |
| <a name="fld-nag_zero_bracket.b"></a>`b` | `real` |  |
| <a name="fld-nag_zero_bracket.factor"></a>`factor` | `real` |  |
| <a name="fld-nag_zero_bracket.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_cont_func_toms748"></a>`nag_zero_cont_func_toms748`

```sml
val nag_zero_cont_func_toms748 : {
  f : real -> real,
  a : real,
  b : real,
  absTol : real,
  relTol : real,
  maxIter : int
} -> root_result
```

`nag_zero_cont_func_toms748 spec` finds a bracketed 1D root via TOMS 748.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if unbracketed or inputs are invalid.

**Equivalents** [`RootFind.toms748`](../../../math/float/sig/ROOT_FIND.md#val-toms748).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_cont_func_toms748.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_toms748.a"></a>`a` | `real` |  |
| <a name="fld-nag_zero_cont_func_toms748.b"></a>`b` | `real` |  |
| <a name="fld-nag_zero_cont_func_toms748.abstol"></a>`absTol` | `real` |  |
| <a name="fld-nag_zero_cont_func_toms748.reltol"></a>`relTol` | `real` |  |
| <a name="fld-nag_zero_cont_func_toms748.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_cont_func_newton"></a>`nag_zero_cont_func_newton`

```sml
val nag_zero_cont_func_newton : {
  f : real -> real,
  df : real -> real,
  x0 : real,
  bracket : (real * real) option,
  absTol : real,
  relTol : real,
  maxIter : int
} -> root_result
```

`nag_zero_cont_func_newton spec` finds a 1D root via safeguarded Newton-Raphson.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid tolerances, bracket, or non-finite values.

**Equivalents** [`RootFind.newton1d`](../../../math/float/sig/ROOT_FIND.md#val-newton1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_cont_func_newton.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_newton.df"></a>`df` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_newton.x0"></a>`x0` | `real` |  |
| <a name="fld-nag_zero_cont_func_newton.bracket"></a>`bracket` | `(real * real) option` |  |
| <a name="fld-nag_zero_cont_func_newton.abstol"></a>`absTol` | `real` |  |
| <a name="fld-nag_zero_cont_func_newton.reltol"></a>`relTol` | `real` |  |
| <a name="fld-nag_zero_cont_func_newton.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_cont_func_halley"></a>`nag_zero_cont_func_halley`

```sml
val nag_zero_cont_func_halley : {
  f : real -> real,
  df : real -> real,
  d2f : real -> real,
  x0 : real,
  bracket : (real * real) option,
  absTol : real,
  relTol : real,
  maxIter : int
} -> root_result
```

`nag_zero_cont_func_halley spec` finds a 1D root via safeguarded Halley iteration.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid tolerances, bracket, or non-finite values.

**Equivalents** [`RootFind.halley1d`](../../../math/float/sig/ROOT_FIND.md#val-halley1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_cont_func_halley.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_halley.df"></a>`df` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_halley.d2f"></a>`d2f` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_halley.x0"></a>`x0` | `real` |  |
| <a name="fld-nag_zero_cont_func_halley.bracket"></a>`bracket` | `(real * real) option` |  |
| <a name="fld-nag_zero_cont_func_halley.abstol"></a>`absTol` | `real` |  |
| <a name="fld-nag_zero_cont_func_halley.reltol"></a>`relTol` | `real` |  |
| <a name="fld-nag_zero_cont_func_halley.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_nonlin_eqns_newton"></a>`nag_zero_nonlin_eqns_newton`

```sml
val nag_zero_nonlin_eqns_newton : {
  f : RealVector.vector -> RealVector.vector,
  jac : (RealVector.vector -> RealVector.vector vector) option,
  x0 : RealVector.vector,
  tol : real,
  maxIter : int
} -> sys_result
```

`nag_zero_nonlin_eqns_newton spec` solves a dense nonlinear system via Armijo damped Newton.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite values.

**Equivalents** [`RootFind.dampedNewton`](../../../math/float/sig/ROOT_FIND.md#val-dampednewton).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_nonlin_eqns_newton.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_newton.jac"></a>`jac` | `(RealVector.vector -> RealVector.vector vector) option` |  |
| <a name="fld-nag_zero_nonlin_eqns_newton.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_newton.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_zero_nonlin_eqns_newton.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_nonlin_eqns_broyden"></a>`nag_zero_nonlin_eqns_broyden`

```sml
val nag_zero_nonlin_eqns_broyden : {
  f : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  kind : broyden_kind,
  tol : real,
  maxIter : int
} -> sys_result
```

`nag_zero_nonlin_eqns_broyden spec` solves a dense nonlinear system via Broyden updates.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite values.

**Equivalents** [`RootFind.broyden`](../../../math/float/sig/ROOT_FIND.md#val-broyden).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_nonlin_eqns_broyden.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_broyden.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_zero_nonlin_eqns_broyden.kind"></a>`kind` | `broyden_kind` |  |
| <a name="fld-nag_zero_nonlin_eqns_broyden.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_zero_nonlin_eqns_broyden.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_fixed_point_anderson"></a>`nag_fixed_point_anderson`

```sml
val nag_fixed_point_anderson : {
  g : RealVector.vector -> RealVector.vector,
  x0 : RealVector.vector,
  kind : anderson_kind,
  m : int,
  beta : real,
  tol : real,
  maxIter : int
} -> sys_result
```

`nag_fixed_point_anderson spec` solves `g x = x` via Type-I or Type-II Anderson acceleration.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, or non-finite values.

**Equivalents** [`RootFind.anderson`](../../../math/float/sig/ROOT_FIND.md#val-anderson).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fixed_point_anderson.g"></a>`g` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_fixed_point_anderson.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_fixed_point_anderson.kind"></a>`kind` | `anderson_kind` |  |
| <a name="fld-nag_fixed_point_anderson.m"></a>`m` | `int` |  |
| <a name="fld-nag_fixed_point_anderson.beta"></a>`beta` | `real` |  |
| <a name="fld-nag_fixed_point_anderson.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_fixed_point_anderson.maxiter"></a>`maxIter` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_c05\_sig.sml; do not edit.</sub>
