# signature MATHML_EVAL

[MathML Content Evaluation](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_EVAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/mathml/eval/mathml\_eval\_sig.sml](../../../../lib/mathml/eval/mathml_eval_sig.sml) |

## Synopsis

```sml
signature MATHML_EVAL
structure MathmlEval :> MATHML_EVAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlEval`](../str/MathmlEval.md) | MathmlEval: Multi-domain exact/certified Content MathML evaluator over Rational, Complex, RealBall (lib/math/realinf), vectors/matrices/sets/logic, lexical closures, plus symbolic differentiation and simplification (docs/plans/lib/mathml.md, M5). | [lib/mathml/eval/mathml\_eval.sml](../../../../lib/mathml/eval/mathml_eval.sml) |

Symbolic and certified multi-domain Content MathML evaluator bridging
`lib/rational` ([`Rational`](../../rational/str/Rational.md)), `lib/math/float` ([`Complex`](../../math/float/str/Complex.md)), `lib/math/realinf`
([`RealBall`](../../math/realinf/str/RealBall.md) arbitrary-precision ball arithmetic), and boolean logic, plus
symbolic differentiation and algebraic simplification.

## Interface

<pre>
signature MATHML_EVAL =
sig
  datatype <a href="#type-value">value</a> =
      <a href="#con-vbool">VBool</a> of bool
    | <a href="#con-vint">VInt</a> of IntInf.int
    | <a href="#con-vrat">VRat</a> of Rational.t
    | <a href="#con-vreal">VReal</a> of real
    | <a href="#con-vcomplex">VComplex</a> of Complex.t
    | <a href="#con-vball">VBall</a> of RealBall.t
    | <a href="#con-vvector">VVector</a> of value list
    | <a href="#con-vmatrix">VMatrix</a> of value list list
    | <a href="#con-vset">VSet</a> of value list
  type <a href="#type-eval_config">eval_config</a> = {
    <a href="#fld-eval_config.env">env</a> : (string * value) list,
    <a href="#fld-eval_config.precisionbits">precisionBits</a> : int,
    <a href="#fld-eval_config.limits">limits</a> : MathmlLimits.limits
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : eval_config
  val <a href="#val-eval">eval</a> : eval_config -&gt; MathmlTypes.node -&gt; value
  val <a href="#val-evalball">evalBall</a> : {<a href="#fld-evalball.env">env</a> : (string * RealBall.t) list, <a href="#fld-evalball.precisionbits">precisionBits</a> : int, <a href="#fld-evalball.limits">limits</a> : MathmlLimits.limits} -&gt; MathmlTypes.node -&gt; RealBall.t
  val <a href="#val-toreal">toReal</a> : value -&gt; real option
  val <a href="#val-diff">diff</a> : {<a href="#fld-diff.var">var</a> : string} -&gt; MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-simplify">simplify</a> : MathmlTypes.node -&gt; MathmlTypes.node
end
</pre>

### <a name="type-value"></a>`value`

```sml
datatype value =
    VBool of bool
  | VInt of IntInf.int
  | VRat of Rational.t
  | VReal of real
  | VComplex of Complex.t
  | VBall of RealBall.t
  | VVector of value list
  | VMatrix of value list list
  | VSet of value list
```

Evaluation result spanning exact integers/rationals, IEEE reals/complex, certified [`RealBall`](../../math/realinf/str/RealBall.md), vectors, matrices, sets, and booleans.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vbool"></a>`VBool` | `bool` |  |
| <a name="con-vint"></a>`VInt` | `IntInf.int` |  |
| <a name="con-vrat"></a>`VRat` | `Rational.t` |  |
| <a name="con-vreal"></a>`VReal` | `real` |  |
| <a name="con-vcomplex"></a>`VComplex` | `Complex.t` |  |
| <a name="con-vball"></a>`VBall` | `RealBall.t` |  |
| <a name="con-vvector"></a>`VVector` | `value list` |  |
| <a name="con-vmatrix"></a>`VMatrix` | `value list list` |  |
| <a name="con-vset"></a>`VSet` | `value list` |  |

### <a name="type-eval_config"></a>`eval_config`

```sml
type eval_config = {
  env : (string * value) list,
  precisionBits : int,
  limits : MathmlLimits.limits
}
```

Evaluation configuration: variable environment, ball precision in bits (`0` \= exact/IEEE mode, `> 0` \= certified [`RealBall`](../../math/realinf/str/RealBall.md) mode), and step cap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eval_config.env"></a>`env` | `(string * value) list` |  |
| <a name="fld-eval_config.precisionbits"></a>`precisionBits` | `int` |  |
| <a name="fld-eval_config.limits"></a>`limits` | `MathmlLimits.limits` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : eval_config
```

Default evaluation configuration (empty environment, exact/IEEE mode, [`MathmlLimits.defaults`](../../mathml/sig/MATHML_LIMITS.md#val-defaults)).

### <a name="val-eval"></a>`eval`

```sml
val eval : eval_config -> MathmlTypes.node -> value
```

`eval cfg node` evaluates a Strict or Pragmatic Content MathML expression under `cfg`.

**Raises** [`MathmlError.Error`](../../mathml/sig/MATHML_ERROR.md#exn-error) (`EvalError` or `LimitExceeded`) on unbound variables, domain errors, or step-budget breach.

### <a name="val-evalball"></a>`evalBall`

```sml
val evalBall : {env : (string * RealBall.t) list, precisionBits : int, limits : MathmlLimits.limits} -> MathmlTypes.node -> RealBall.t
```

`evalBall {env, precisionBits, limits} node` evaluates `node` directly into a certified [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) enclosure at `precisionBits` bits of precision.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evalball.env"></a>`env` | `(string * RealBall.t) list` |  |
| <a name="fld-evalball.precisionbits"></a>`precisionBits` | `int` |  |
| <a name="fld-evalball.limits"></a>`limits` | `MathmlLimits.limits` |  |

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : value -> real option
```

`toReal v` projects numeric `v` ([`VInt`](#con-vint), [`VRat`](#con-vrat), [`VReal`](#con-vreal), [`VBall`](#con-vball)) to an IEEE [`real`](../../basis/sig/REAL.md#val-fromint) approximation.

### <a name="val-diff"></a>`diff`

```sml
val diff : {var : string} -> MathmlTypes.node -> MathmlTypes.node
```

`diff {var} node` computes the symbolic derivative `d/d(var)` of Content MathML expression `node`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff.var"></a>`var` | `string` |  |

### <a name="val-simplify"></a>`simplify`

```sml
val simplify : MathmlTypes.node -> MathmlTypes.node
```

`simplify node` applies algebraic identities and constant folding to Content MathML expression `node`.

## See also

`MATHML_CONTENT`, `MATHML_TYPES`, `RATIONAL`, `REAL_BALL`

---

<sub>Generated by runedoc from lib/mathml/eval/mathml\_eval\_sig.sml; do not edit.</sub>
