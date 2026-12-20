# signature ZN

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **ZN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/zn\_sig.sml](../../../../../lib/math/algebra/zn_sig.sml) |

## Synopsis

```sml
signature ZN
structure Zn :> ZN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Zn`](../str/Zn.md) |  | [lib/math/algebra/zn.sml](../../../../../lib/math/algebra/zn.sml) |

Modular integer rings `Z/nZ` with runtime modulus `n >= 1`, Chinese
Remainder Theorem, centered lifting, and first-class [`RingCtx`](../str/RingCtx.md) / `FieldCtx`
adapters.

**Equivalents** PARI/GP `Mod`, [`lift`](#val-lift), `liftint`, `centerlift`, [`chinese`](#val-chinese),
[`characteristic`](#val-characteristic); FLINT `fmpz_mod`; SageMath `IntegerModRing`.

## Contents

[Types](#types) &middot;
[Ring construction and inspection](#ring-construction-and-inspection) &middot;
[Elements and lifting](#elements-and-lifting) &middot;
[Arithmetic](#arithmetic) &middot;
[Chinese Remainder Theorem](#chinese-remainder-theorem) &middot;
[Runtime algebraic contexts](#runtime-algebraic-contexts)

## Interface

<pre>
signature ZN =
sig
  type <a href="#type-ring">ring</a>
  eqtype <a href="#type-elem">elem</a>
  val <a href="#val-make">make</a> : IntInf.int -&gt; ring
  val <a href="#val-modulus">modulus</a> : ring -&gt; IntInf.int
  val <a href="#val-characteristic">characteristic</a> : ring -&gt; IntInf.int
  val <a href="#val-ofint">ofInt</a> : ring * IntInf.int -&gt; elem
  val <a href="#val-lift">lift</a> : elem -&gt; IntInf.int
  val <a href="#val-centerlift">centerLift</a> : ring * elem -&gt; IntInf.int
  val <a href="#val-zero">zero</a> : ring -&gt; elem
  val <a href="#val-one">one</a> : ring -&gt; elem
  val <a href="#val-iszero">isZero</a> : elem -&gt; bool
  val <a href="#val-add">add</a> : ring * elem * elem -&gt; elem
  val <a href="#val-sub">sub</a> : ring * elem * elem -&gt; elem
  val <a href="#val-neg">neg</a> : ring * elem -&gt; elem
  val <a href="#val-mul">mul</a> : ring * elem * elem -&gt; elem
  val <a href="#val-invopt">invOpt</a> : ring * elem -&gt; elem option
  val <a href="#val-divopt">divOpt</a> : ring * elem * elem -&gt; elem option
  val <a href="#val-pow">pow</a> : ring * elem * IntInf.int -&gt; elem
  val <a href="#val-chinese">chinese</a> : (ring * elem) * (ring * elem) -&gt; (ring * elem) option
  val <a href="#val-chineselist">chineseList</a> : (ring * elem) list -&gt; (ring * elem) option
  val <a href="#val-ringctx">ringCtx</a> : ring -&gt; elem RingCtx.ring_ctx
  val <a href="#val-fieldctxopt">fieldCtxOpt</a> : ring -&gt; elem RingCtx.field_ctx option
end
</pre>

## Types

### <a name="type-ring"></a>`ring`

```sml
type ring
```

Handle for the residue ring `Z/nZ` (`n >= 1`).

### <a name="type-elem"></a>`elem`

```sml
eqtype elem
```

Canonical residue class in `[0, n)` relative to a [`ring`](#type-ring).

## Ring construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : IntInf.int -> ring
```

`make n` constructs the residue ring `Z/nZ` for `n >= 1`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n <= 0`.

**Equivalents** PARI/GP `Mod`; FLINT `fmpz_mod_ctx_init`; SageMath `Zmod`.

### <a name="val-modulus"></a>`modulus`

```sml
val modulus : ring -> IntInf.int
```

`modulus r` returns the positive modulus `n` of `r`.

**Equivalents** PARI/GP [`characteristic`](#val-characteristic), `.mod`; SageMath `IntegerModRing.order`.

### <a name="val-characteristic"></a>`characteristic`

```sml
val characteristic : ring -> IntInf.int
```

`characteristic r` returns `modulus r` (with `Z/1Z` having characteristic `1`).

## Elements and lifting

### <a name="val-ofint"></a>`ofInt`

```sml
val ofInt : ring * IntInf.int -> elem
```

`ofInt (r, a)` reduces `a` to its canonical residue in `[0, modulus r)`.

**Equivalents** PARI/GP `Mod(a, n)`; FLINT `fmpz_mod_set_fmpz`.

### <a name="val-lift"></a>`lift`

```sml
val lift : elem -> IntInf.int
```

`lift x` returns the canonical non-negative representative in `[0, n)`.

**Equivalents** PARI/GP [`lift`](#val-lift), `liftint`; SageMath `IntegerMod.lift`.

### <a name="val-centerlift"></a>`centerLift`

```sml
val centerLift : ring * elem -> IntInf.int
```

`centerLift (r, x)` returns the unique representative in `(-n/2, n/2]`.

**Equivalents** PARI/GP `centerlift`; SageMath `IntegerMod.lift_centered`.

## Arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : ring -> elem
```

`zero r` returns `0 mod n`.

### <a name="val-one"></a>`one`

```sml
val one : ring -> elem
```

`one r` returns `1 mod n`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elem -> bool
```

`isZero x` returns `true` iff `x` represents `0 mod n`.

### <a name="val-add"></a>`add`

```sml
val add : ring * elem * elem -> elem
```

`add (r, a, b)` returns `(a + b) mod n`.

### <a name="val-sub"></a>`sub`

```sml
val sub : ring * elem * elem -> elem
```

`sub (r, a, b)` returns `(a - b) mod n`.

### <a name="val-neg"></a>`neg`

```sml
val neg : ring * elem -> elem
```

`neg (r, a)` returns `(-a) mod n`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ring * elem * elem -> elem
```

`mul (r, a, b)` returns `(a * b) mod n`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : ring * elem -> elem option
```

`invOpt (r, a)` returns `SOME (a^-1 mod n)` if `gcd (a, n) = 1`, or `NONE` otherwise.

### <a name="val-divopt"></a>`divOpt`

```sml
val divOpt : ring * elem * elem -> elem option
```

`divOpt (r, a, b)` returns `SOME (a * b^-1 mod n)` when `b` is a unit, or `NONE`.

### <a name="val-pow"></a>`pow`

```sml
val pow : ring * elem * IntInf.int -> elem
```

`pow (r, a, e)` computes `a^e mod n` for any signed integer `e`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `e < 0` and `a` is not a unit.

## Chinese Remainder Theorem

### <a name="val-chinese"></a>`chinese`

```sml
val chinese : (ring * elem) * (ring * elem) -> (ring * elem) option
```

`chinese ((r1, a1), (r2, a2))` solves `x = a1 (mod n1)` and `x = a2 (mod n2)`, returning `SOME (Z/lcm, x)` when consistent or `NONE` if incompatible.

**Equivalents** PARI/GP [`chinese`](#val-chinese); FLINT `fmpz_CRT`; SageMath `crt`; Mathematica `ChineseRemainder`; SymPy `crt`.

### <a name="val-chineselist"></a>`chineseList`

```sml
val chineseList : (ring * elem) list -> (ring * elem) option
```

`chineseList eqs` solves a list of simultaneous congruences `(r_i, a_i)`, returning `NONE` if inconsistent.

## Runtime algebraic contexts

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : ring -> elem RingCtx.ring_ctx
```

`ringCtx r` exposes `Z/nZ` as a first-class [`RingCtx.ring_ctx`](../sig/RING_CTX.md#type-ring_ctx).

### <a name="val-fieldctxopt"></a>`fieldCtxOpt`

```sml
val fieldCtxOpt : ring -> elem RingCtx.field_ctx option
```

`fieldCtxOpt r` returns `SOME ctx` if `modulus r` is prime (checked via BPSW/trial), else `NONE`.

---

<sub>Generated by runedoc from lib/math/algebra/zn\_sig.sml; do not edit.</sub>
