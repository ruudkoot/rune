# signature ELL

[Elliptic &amp; Hyperelliptic Curves](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **ELL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 64 of 64 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/ell\_sig.sml](../../../../../lib/math/curve/ell_sig.sml) |

## Synopsis

```sml
signature ELL
structure Ell :> ELL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ell`](../str/Ell.md) |  | [lib/math/curve/ell.sml](../../../../../lib/math/curve/ell.sml) |

Elliptic curves over `Q`, number fields `K`, finite fields `F_q`, and generic
`FieldCtx` domains: Weierstrass models, group law, torsion, pairings, Velu
isogenies, Tate local/global reduction, and SEA point counting.

**Equivalents** PARI/GP `ellinit`, `ellfromj`, `ellfromeqn`, `ellchangecurve`,
`ellchangepoint`, `ellchangepointinv`, `ellchangecompose`,
`ellchangeinvert`, `ellisoncurve`, `ellordinate`, `elladd`, `ellsub`,
`ellneg`, `ellmul`, `ellpow`, `elldivpol`, `ellxn`, `ellisdivisible`,
`ellnonsingularmultiple`, `elltors`, `ellorder`, `elllog`, `ellweilpairing`,
`elltatepairing`, `ellisogeny`, `ellisogenyapply`, `ellisomat`, `ellisotree`,
`ellisisom`, `elliscm`, `ellissupersingular`, `ellsupersingularj`,
`elllocalred`, `ellglobalred`, `ellminimalmodel`, `ellminimaldisc`,
`ellintegralmodel`, `ellminimaltwist`, `elltamagawa`, `ellrootno`,
`elltwist`, `ellap`, `ellak`, `ellan`, `ellcard`, `ellsea`, `ellgroup`,
`ellcharpoly`, `elltrace`, `ellmodulareqn`; SageMath `EllipticCurve`.

## Contents

[Types](#types) &middot;
[Generic curve arithmetic over any \`FieldCtx\`](#generic-curve-arithmetic-over-any-fieldctx) &middot;
[Elliptic curves over \`Q\`](#elliptic-curves-over-q) &middot;
[Finite fields \`F\_q\`, \`ellap\`, \`ellsea\`, Tate pairing](#finite-fields-fq-ellap-ellsea-tate-pairing) &middot;
[Number-field curves \`E / K\`](#number-field-curves-e--k)

## Interface

<pre>
signature ELL =
sig
  type 'a <a href="#type-weierstrass">weierstrass</a> = {<a href="#fld-weierstrass.a1">a1</a> : 'a, <a href="#fld-weierstrass.a2">a2</a> : 'a, <a href="#fld-weierstrass.a3">a3</a> : 'a, <a href="#fld-weierstrass.a4">a4</a> : 'a, <a href="#fld-weierstrass.a6">a6</a> : 'a}
  datatype 'a <a href="#type-point">point</a> =
      <a href="#con-inf">Inf</a>
    | <a href="#con-affine">Affine</a> of 'a * 'a
  type 'a <a href="#type-change">change</a> = {<a href="#fld-change.u">u</a> : 'a, <a href="#fld-change.r">r</a> : 'a, <a href="#fld-change.s">s</a> : 'a, <a href="#fld-change.t">t</a> : 'a}
  type <a href="#type-curve_q">curve_q</a>
  type <a href="#type-curve_nf">curve_nf</a>
  type <a href="#type-curve_ff">curve_ff</a>
  type <a href="#type-local_red">local_red</a> = {
    <a href="#fld-local_red.condexp">condExp</a> : int,
    <a href="#fld-local_red.kodairacode">kodairaCode</a> : string,
    <a href="#fld-local_red.change">change</a> : Rational.t change,
    <a href="#fld-local_red.tamagawa">tamagawa</a> : int
  }
  type <a href="#type-global_red">global_red</a> = {
    <a href="#fld-global_red.conductor">conductor</a> : IntInf.int,
    <a href="#fld-global_red.change">change</a> : Rational.t change,
    <a href="#fld-global_red.tamagawaprod">tamagawaProd</a> : IntInf.int,
    <a href="#fld-global_red.localreds">localReds</a> : (IntInf.int * local_red) list
  }
  type 'a <a href="#type-isogeny_map">isogeny_map</a> = {
    <a href="#fld-isogeny_map.degree">degree</a> : int,
    <a href="#fld-isogeny_map.target">target</a> : 'a weierstrass,
    <a href="#fld-isogeny_map.mapx">mapX</a> : 'a RatFunc.rfrac,
    <a href="#fld-isogeny_map.mapy">mapY</a> : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly
  }
  val <a href="#val-invariantsctx">invariantsCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass -&gt; {
    <a href="#fld-invariantsctx.b2">b2</a> : 'a, <a href="#fld-invariantsctx.b4">b4</a> : 'a, <a href="#fld-invariantsctx.b6">b6</a> : 'a, <a href="#fld-invariantsctx.b8">b8</a> : 'a, <a href="#fld-invariantsctx.c4">c4</a> : 'a, <a href="#fld-invariantsctx.c6">c6</a> : 'a, <a href="#fld-invariantsctx.disc">disc</a> : 'a, <a href="#fld-invariantsctx.j">j</a> : 'a
  }
  val <a href="#val-fromjctx">fromJCtx</a> : 'a RingCtx.field_ctx -&gt; 'a -&gt; 'a weierstrass
  val <a href="#val-isoncurvectx">isOnCurveCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point -&gt; bool
  val <a href="#val-addctx">addCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * 'a point -&gt; 'a point
  val <a href="#val-negctx">negCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point -&gt; 'a point
  val <a href="#val-subctx">subCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * 'a point -&gt; 'a point
  val <a href="#val-mulctx">mulCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * IntInf.int -&gt; 'a point
  val <a href="#val-changecurvectx">changeCurveCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a change -&gt; 'a weierstrass
  val <a href="#val-changepointctx">changePointCtx</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-changepointinvctx">changePointInvCtx</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-changecomposectx">changeComposeCtx</a> : 'a RingCtx.field_ctx -&gt; 'a change * 'a change -&gt; 'a change
  val <a href="#val-changeinvertctx">changeInvertCtx</a> : 'a RingCtx.field_ctx -&gt; 'a change -&gt; 'a change
  val <a href="#val-divpolctx">divPolCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * int -&gt; 'a PolyCtx.poly
  val <a href="#val-xnctx">xnCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * int -&gt; 'a PolyCtx.poly * 'a PolyCtx.poly
  val <a href="#val-isogenyctx">isogenyCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a PolyCtx.poly -&gt; 'a isogeny_map
  val <a href="#val-isogenyapplyctx">isogenyApplyCtx</a> : 'a RingCtx.field_ctx -&gt; 'a isogeny_map * 'a point -&gt; 'a point
  val <a href="#val-weilpairingctx">weilPairingCtx</a> : 'a RingCtx.field_ctx -&gt; 'a weierstrass * 'a point * 'a point * IntInf.int -&gt; 'a
  val <a href="#val-initq">initQ</a> : {<a href="#fld-initq.model">model</a> : Rational.t weierstrass, <a href="#fld-initq.prec">prec</a> : int} -&gt; curve_q
  val <a href="#val-fromeqn">fromEqn</a> : Rational.t vector * (Rational.t * Rational.t) option -&gt; Rational.t weierstrass
  val <a href="#val-modelq">modelQ</a> : curve_q -&gt; Rational.t weierstrass
  val <a href="#val-ordinateq">ordinateQ</a> : curve_q * Rational.t -&gt; Rational.t list
  val <a href="#val-localred">localRed</a> : curve_q * IntInf.int -&gt; local_red
  val <a href="#val-globalred">globalRed</a> : curve_q -&gt; global_red
  val <a href="#val-minimalmodel">minimalModel</a> : curve_q -&gt; curve_q * Rational.t change
  val <a href="#val-minimaldisc">minimalDisc</a> : curve_q -&gt; IntInf.int
  val <a href="#val-integralmodel">integralModel</a> : curve_q -&gt; curve_q * Rational.t change
  val <a href="#val-minimaltwist">minimalTwist</a> : curve_q -&gt; IntInf.int
  val <a href="#val-tamagawa">tamagawa</a> : curve_q * IntInf.int option -&gt; IntInf.int
  val <a href="#val-rootno">rootNo</a> : curve_q * IntInf.int option -&gt; int
  val <a href="#val-twist">twist</a> : curve_q * IntInf.int -&gt; curve_q
  val <a href="#val-torsq">torsQ</a> : curve_q -&gt; {<a href="#fld-torsq.group">group</a> : AbelianGroup.t, <a href="#fld-torsq.gens">gens</a> : Rational.t point list}
  val <a href="#val-orderq">orderQ</a> : curve_q * Rational.t point -&gt; int option
  val <a href="#val-isdivisible">isDivisible</a> : curve_q * Rational.t point * int -&gt; Rational.t point option
  val <a href="#val-nonsingularmultiple">nonSingularMultiple</a> : curve_q * Rational.t point * IntInf.int -&gt; int
  val <a href="#val-isisomq">isIsomQ</a> : curve_q * curve_q -&gt; Rational.t change option
  val <a href="#val-iscmq">isCmQ</a> : curve_q -&gt; IntInf.int option
  val <a href="#val-isomatq">isomatQ</a> : curve_q -&gt; {<a href="#fld-isomatq.curves">curves</a> : curve_q list, <a href="#fld-isomatq.degrees">degrees</a> : IntMat.t}
  val <a href="#val-isotreeq">isotreeQ</a> : curve_q -&gt; {<a href="#fld-isotreeq.curves">curves</a> : curve_q list, <a href="#fld-isotreeq.edges">edges</a> : (int * int * int) list}
  val <a href="#val-initff">initFf</a> : FiniteField.field * FiniteField.elt weierstrass -&gt; curve_ff
  val <a href="#val-cardff">cardFf</a> : MathData.config * curve_ff -&gt; IntInf.int
  val <a href="#val-traceff">traceFf</a> : MathData.config * curve_ff -&gt; IntInf.int
  val <a href="#val-charpolyff">charPolyFf</a> : MathData.config * curve_ff -&gt; IntPoly.t
  val <a href="#val-groupff">groupFf</a> : MathData.config * curve_ff -&gt; {<a href="#fld-groupff.group">group</a> : AbelianGroup.t, <a href="#fld-groupff.gens">gens</a> : FiniteField.elt point list}
  val <a href="#val-logff">logFf</a> : MathData.config * curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int option -&gt; IntInf.int option
  val <a href="#val-tatepairingff">tatePairingFf</a> : curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int -&gt; FiniteField.elt
  val <a href="#val-issupersingularff">isSupersingularFf</a> : curve_ff -&gt; bool
  val <a href="#val-supersingularj">supersingularJ</a> : IntInf.int -&gt; FiniteField.field * FiniteField.elt
  val <a href="#val-ap">ap</a> : curve_q * IntInf.int -&gt; IntInf.int
  val <a href="#val-ak">ak</a> : curve_q * IntInf.int -&gt; IntInf.int
  val <a href="#val-an">an</a> : curve_q * int -&gt; IntInf.int vector
  val <a href="#val-modulareqn">modularEqn</a> : MathData.config * int -&gt; IntPoly.t vector
  val <a href="#val-initnf">initNf</a> : Nf.t * Nf.elt weierstrass -&gt; curve_nf
  val <a href="#val-torsnf">torsNf</a> : curve_nf -&gt; {<a href="#fld-torsnf.group">group</a> : AbelianGroup.t, <a href="#fld-torsnf.gens">gens</a> : Nf.elt point list}
  val <a href="#val-localrednf">localRedNf</a> : curve_nf * Nf.prime_ideal -&gt; {<a href="#fld-localrednf.condexp">condExp</a> : int, <a href="#fld-localrednf.kodairacode">kodairaCode</a> : string, <a href="#fld-localrednf.tamagawa">tamagawa</a> : int}
  val <a href="#val-globalrednf">globalRedNf</a> : Bnf.t * curve_nf -&gt; {<a href="#fld-globalrednf.conductor">conductor</a> : Ideal.t, <a href="#fld-globalrednf.tamagawaprod">tamagawaProd</a> : IntInf.int}
end
</pre>

## Types

### <a name="type-weierstrass"></a>`weierstrass`

```sml
type 'a weierstrass = {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}
```

General Weierstrass coefficients `[a1, a2, a3, a4, a6]` over coefficient type `'a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrass.a1"></a>`a1` | `'a` |  |
| <a name="fld-weierstrass.a2"></a>`a2` | `'a` |  |
| <a name="fld-weierstrass.a3"></a>`a3` | `'a` |  |
| <a name="fld-weierstrass.a4"></a>`a4` | `'a` |  |
| <a name="fld-weierstrass.a6"></a>`a6` | `'a` |  |

### <a name="type-point"></a>`point`

```sml
datatype 'a point =
    Inf
  | Affine of 'a * 'a
```

Affine or projective point on an elliptic curve over `'a`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inf"></a>`Inf` |  | Point at infinity `O`. |
| <a name="con-affine"></a>`Affine` | `'a * 'a` | Affine point `(x, y)` on the curve. |

### <a name="type-change"></a>`change`

```sml
type 'a change = {u : 'a, r : 'a, s : 'a, t : 'a}
```

Admissible Weierstrass coordinate change `[u, r, s, t]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-change.u"></a>`u` | `'a` |  |
| <a name="fld-change.r"></a>`r` | `'a` |  |
| <a name="fld-change.s"></a>`s` | `'a` |  |
| <a name="fld-change.t"></a>`t` | `'a` |  |

### <a name="type-curve_q"></a>`curve_q`

```sml
type curve_q
```

Precomputed elliptic curve over `Q` (with invariants `b2..b8`, `c4`, `c6`, `disc`, `j`).

### <a name="type-curve_nf"></a>`curve_nf`

```sml
type curve_nf
```

Precomputed elliptic curve over a number field `K`.

### <a name="type-curve_ff"></a>`curve_ff`

```sml
type curve_ff
```

Precomputed elliptic curve over a finite field `F_q`.

### <a name="type-local_red"></a>`local_red`

```sml
type local_red = {
  condExp : int,
  kodairaCode : string,
  change : Rational.t change,
  tamagawa : int
}
```

Tate local reduction data at a prime `p` (`elllocalred`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_red.condexp"></a>`condExp` | `int` | Exponent `f_p` of `p` in conductor `N`. |
| <a name="fld-local_red.kodairacode"></a>`kodairaCode` | `string` | Kodaira fiber type (`I0`, `In`, `II`, `III`, `IV`, `I*n`, `IV*`, `III*`, `II*`). |
| <a name="fld-local_red.change"></a>`change` | `Rational.t change` |  |
| <a name="fld-local_red.tamagawa"></a>`tamagawa` | `int` | Local Tamagawa number `c_p`. |

### <a name="type-global_red"></a>`global_red`

```sml
type global_red = {
  conductor : IntInf.int,
  change : Rational.t change,
  tamagawaProd : IntInf.int,
  localReds : (IntInf.int * local_red) list
}
```

Global minimal reduction data over `Q` (`ellglobalred`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-global_red.conductor"></a>`conductor` | `IntInf.int` |  |
| <a name="fld-global_red.change"></a>`change` | `Rational.t change` |  |
| <a name="fld-global_red.tamagawaprod"></a>`tamagawaProd` | `IntInf.int` |  |
| <a name="fld-global_red.localreds"></a>`localReds` | `(IntInf.int * local_red) list` |  |

### <a name="type-isogeny_map"></a>`isogeny_map`

```sml
type 'a isogeny_map = {
  degree : int,
  target : 'a weierstrass,
  mapX : 'a RatFunc.rfrac,
  mapY : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly
}
```

Isogeny map `(numX, denX, numY, denY)` of degree `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isogeny_map.degree"></a>`degree` | `int` |  |
| <a name="fld-isogeny_map.target"></a>`target` | `'a weierstrass` |  |
| <a name="fld-isogeny_map.mapx"></a>`mapX` | `'a RatFunc.rfrac` |  |
| <a name="fld-isogeny_map.mapy"></a>`mapY` | `'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly` |  |

## Generic curve arithmetic over any \`FieldCtx\`

### <a name="val-invariantsctx"></a>`invariantsCtx`

```sml
val invariantsCtx : 'a RingCtx.field_ctx -> 'a weierstrass -> {
  b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a
}
```

`invariantsCtx ctx w` computes `(b2, b4, b6, b8, c4, c6, disc, j)` for Weierstrass model `w`.

**Equivalents** PARI/GP `.b2`, `.b4`, `.b6`, `.b8`, `.c4`, `.c6`, `.disc`, `.j`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invariantsctx.b2"></a>`b2` | `'a` |  |
| <a name="fld-invariantsctx.b4"></a>`b4` | `'a` |  |
| <a name="fld-invariantsctx.b6"></a>`b6` | `'a` |  |
| <a name="fld-invariantsctx.b8"></a>`b8` | `'a` |  |
| <a name="fld-invariantsctx.c4"></a>`c4` | `'a` |  |
| <a name="fld-invariantsctx.c6"></a>`c6` | `'a` |  |
| <a name="fld-invariantsctx.disc"></a>`disc` | `'a` |  |
| <a name="fld-invariantsctx.j"></a>`j` | `'a` |  |

### <a name="val-fromjctx"></a>`fromJCtx`

```sml
val fromJCtx : 'a RingCtx.field_ctx -> 'a -> 'a weierstrass
```

`fromJCtx ctx j` constructs a Weierstrass model over `ctx` with j-invariant `j`.

**Equivalents** PARI/GP `ellfromj`.

### <a name="val-isoncurvectx"></a>`isOnCurveCtx`

```sml
val isOnCurveCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> bool
```

`isOnCurveCtx ctx (w, p)` tests whether point `p` lies on `w`.

**Equivalents** PARI/GP `ellisoncurve`.

### <a name="val-addctx"></a>`addCtx`

```sml
val addCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point
```

`addCtx ctx (w, p, q)` computes `p + q` in the chord-and-tangent group law.

**Equivalents** PARI/GP `elladd`.

### <a name="val-negctx"></a>`negCtx`

```sml
val negCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> 'a point
```

`negCtx ctx (w, p)` computes `-p`.

**Equivalents** PARI/GP `ellneg`.

### <a name="val-subctx"></a>`subCtx`

```sml
val subCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point
```

`subCtx ctx (w, p, q)` computes `p - q`.

**Equivalents** PARI/GP `ellsub`.

### <a name="val-mulctx"></a>`mulCtx`

```sml
val mulCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * IntInf.int -> 'a point
```

`mulCtx ctx (w, p, n)` computes `[n]p` by double-and-add (`n in Z`).

**Equivalents** PARI/GP `ellmul`, `ellpow`.

### <a name="val-changecurvectx"></a>`changeCurveCtx`

```sml
val changeCurveCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a change -> 'a weierstrass
```

`changeCurveCtx ctx (w, ch)` transforms Weierstrass model `w` by `ch = [u, r, s, t]`.

**Equivalents** PARI/GP `ellchangecurve`.

### <a name="val-changepointctx"></a>`changePointCtx`

```sml
val changePointCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`changePointCtx ctx (p, ch)` transforms point `p` under `ch`.

**Equivalents** PARI/GP `ellchangepoint`.

### <a name="val-changepointinvctx"></a>`changePointInvCtx`

```sml
val changePointInvCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`changePointInvCtx ctx (p, ch)` applies the inverse coordinate change to `p`.

**Equivalents** PARI/GP `ellchangepointinv`.

### <a name="val-changecomposectx"></a>`changeComposeCtx`

```sml
val changeComposeCtx : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change
```

`changeComposeCtx ctx (c1, c2)` composes two coordinate changes.

**Equivalents** PARI/GP `ellchangecompose`.

### <a name="val-changeinvertctx"></a>`changeInvertCtx`

```sml
val changeInvertCtx : 'a RingCtx.field_ctx -> 'a change -> 'a change
```

`changeInvertCtx ctx c` inverts coordinate change `c`.

**Equivalents** PARI/GP `ellchangeinvert`.

### <a name="val-divpolctx"></a>`divPolCtx`

```sml
val divPolCtx : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly
```

`divPolCtx ctx (w, n)` computes the `n`\-th division polynomial `psi_n(x)` over `ctx`.

**Equivalents** PARI/GP `elldivpol`.

### <a name="val-xnctx"></a>`xnCtx`

```sml
val xnCtx : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly * 'a PolyCtx.poly
```

`xnCtx ctx (w, n)` returns `(phi_n(x), psi_n^2(x))` giving the x-coordinate of `[n]P`.

**Equivalents** PARI/GP `ellxn`.

### <a name="val-isogenyctx"></a>`isogenyCtx`

```sml
val isogenyCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a PolyCtx.poly -> 'a isogeny_map
```

`isogenyCtx ctx (w, kernelPoly)` computes the Velu isogeny with kernel polynomial `kernelPoly`.

**Equivalents** PARI/GP `ellisogeny`.

### <a name="val-isogenyapplyctx"></a>`isogenyApplyCtx`

```sml
val isogenyApplyCtx : 'a RingCtx.field_ctx -> 'a isogeny_map * 'a point -> 'a point
```

`isogenyApplyCtx ctx (iso, p)` evaluates isogeny `iso` at point `p`.

**Equivalents** PARI/GP `ellisogenyapply`.

### <a name="val-weilpairingctx"></a>`weilPairingCtx`

```sml
val weilPairingCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point * IntInf.int -> 'a
```

`weilPairingCtx ctx (w, p, q, m)` computes the Weil pairing `e_m(p, q)` for `m`\-torsion points `p, q`.

**Equivalents** PARI/GP `ellweilpairing`.

## Elliptic curves over \`Q\`

### <a name="val-initq"></a>`initQ`

```sml
val initQ : {model : Rational.t weierstrass, prec : int} -> curve_q
```

`initQ {model, prec}` initializes an elliptic curve over `Q` (with real/complex periods to `prec` bits).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if discriminant is zero.

**Equivalents** PARI/GP `ellinit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initq.model"></a>`model` | `Rational.t weierstrass` |  |
| <a name="fld-initq.prec"></a>`prec` | `int` |  |

### <a name="val-fromeqn"></a>`fromEqn`

```sml
val fromEqn : Rational.t vector * (Rational.t * Rational.t) option -> Rational.t weierstrass
```

`fromEqn (cubicCoeffs, basePointOpt)` converts a genus-1 cubic or quartic plane equation to a Weierstrass model.

**Equivalents** PARI/GP `ellfromeqn`.

### <a name="val-modelq"></a>`modelQ`

```sml
val modelQ : curve_q -> Rational.t weierstrass
```

`modelQ e` returns the Weierstrass coefficients `[a1, a2, a3, a4, a6]`.

**Equivalents** PARI/GP `.a1`, `.a2`, `.a3`, `.a4`, `.a6`.

### <a name="val-ordinateq"></a>`ordinateQ`

```sml
val ordinateQ : curve_q * Rational.t -> Rational.t list
```

`ordinateQ (e, x)` returns all rational `y` with `(x, y)` on `e`.

**Equivalents** PARI/GP `ellordinate`.

### <a name="val-localred"></a>`localRed`

```sml
val localRed : curve_q * IntInf.int -> local_red
```

`localRed (e, p)` runs Tate's algorithm at rational prime `p`.

**Equivalents** PARI/GP `elllocalred`.

### <a name="val-globalred"></a>`globalRed`

```sml
val globalRed : curve_q -> global_red
```

`globalRed e` computes the conductor, minimal-model transform, and Tamagawa numbers of `e / Q`.

**Equivalents** PARI/GP `ellglobalred`.

### <a name="val-minimalmodel"></a>`minimalModel`

```sml
val minimalModel : curve_q -> curve_q * Rational.t change
```

`minimalModel e` returns `(minCurve, change)` for the global minimal Weierstrass model of `e`.

**Equivalents** PARI/GP `ellminimalmodel`.

### <a name="val-minimaldisc"></a>`minimalDisc`

```sml
val minimalDisc : curve_q -> IntInf.int
```

`minimalDisc e` returns the minimal discriminant `Delta_min` of `e / Q`.

**Equivalents** PARI/GP `ellminimaldisc`.

### <a name="val-integralmodel"></a>`integralModel`

```sml
val integralModel : curve_q -> curve_q * Rational.t change
```

`integralModel e` returns `(intCurve, change)` with integer Weierstrass coefficients.

**Equivalents** PARI/GP `ellintegralmodel`.

### <a name="val-minimaltwist"></a>`minimalTwist`

```sml
val minimalTwist : curve_q -> IntInf.int
```

`minimalTwist e` returns the fundamental discriminant `D` of the quadratic twist of minimal conductor.

**Equivalents** PARI/GP `ellminimaltwist`.

### <a name="val-tamagawa"></a>`tamagawa`

```sml
val tamagawa : curve_q * IntInf.int option -> IntInf.int
```

`tamagawa (e, pOpt)` returns local Tamagawa number `c_p` (`SOME p`) or global product (`NONE`).

**Equivalents** PARI/GP `elltamagawa`.

### <a name="val-rootno"></a>`rootNo`

```sml
val rootNo : curve_q * IntInf.int option -> int
```

`rootNo (e, pOpt)` returns the local (`SOME p`) or global (`NONE`) root number in `{~1, 1}`.

**Equivalents** PARI/GP `ellrootno`.

### <a name="val-twist"></a>`twist`

```sml
val twist : curve_q * IntInf.int -> curve_q
```

`twist (e, disc)` returns the quadratic twist of `e` by discriminant `disc`.

**Equivalents** PARI/GP `elltwist`.

### <a name="val-torsq"></a>`torsQ`

```sml
val torsQ : curve_q -> {group : AbelianGroup.t, gens : Rational.t point list}
```

`torsQ e` computes the rational torsion subgroup `E(Q)_tors` (Mazur's theorem).

**Equivalents** PARI/GP `elltors`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torsq.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-torsq.gens"></a>`gens` | `Rational.t point list` |  |

### <a name="val-orderq"></a>`orderQ`

```sml
val orderQ : curve_q * Rational.t point -> int option
```

`orderQ (e, p)` returns `SOME m` if `p` is a torsion point of order `m`, or `NONE` if infinite order.

**Equivalents** PARI/GP `ellorder`.

### <a name="val-isdivisible"></a>`isDivisible`

```sml
val isDivisible : curve_q * Rational.t point * int -> Rational.t point option
```

`isDivisible (e, p, n)` returns `SOME q` with `[n]q = p` over `Q`, or `NONE`.

**Equivalents** PARI/GP `ellisdivisible`.

### <a name="val-nonsingularmultiple"></a>`nonSingularMultiple`

```sml
val nonSingularMultiple : curve_q * Rational.t point * IntInf.int -> int
```

`nonSingularMultiple (e, p, pPrime)` returns the smallest `m >= 1` such that `[m]p` reduces to a nonsingular point mod `pPrime`.

**Equivalents** PARI/GP `ellnonsingularmultiple`.

### <a name="val-isisomq"></a>`isIsomQ`

```sml
val isIsomQ : curve_q * curve_q -> Rational.t change option
```

`isIsomQ (e1, e2)` returns `SOME ch` if `e1 ~= e2` over `Q`, else `NONE`.

**Equivalents** PARI/GP `ellisisom`.

### <a name="val-iscmq"></a>`isCmQ`

```sml
val isCmQ : curve_q -> IntInf.int option
```

`isCmQ e` returns `SOME D` (CM order discriminant `< 0`) if `e` has complex multiplication, else `NONE`.

**Equivalents** PARI/GP `elliscm`.

### <a name="val-isomatq"></a>`isomatQ`

```sml
val isomatQ : curve_q -> {curves : curve_q list, degrees : IntMat.t}
```

`isomatQ e` computes the complete `Q`\-isogeny class of `e`, isogeny degree matrix, and maps.

**Equivalents** PARI/GP `ellisomat`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isomatq.curves"></a>`curves` | `curve_q list` |  |
| <a name="fld-isomatq.degrees"></a>`degrees` | `IntMat.t` |  |

### <a name="val-isotreeq"></a>`isotreeQ`

```sml
val isotreeQ : curve_q -> {curves : curve_q list, edges : (int * int * int) list}
```

`isotreeQ e` returns the isogeny graph/tree of `e`.

**Equivalents** PARI/GP `ellisotree`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isotreeq.curves"></a>`curves` | `curve_q list` |  |
| <a name="fld-isotreeq.edges"></a>`edges` | `(int * int * int) list` |  |

## Finite fields \`F\_q\`, \`ellap\`, \`ellsea\`, Tate pairing

### <a name="val-initff"></a>`initFf`

```sml
val initFf : FiniteField.field * FiniteField.elt weierstrass -> curve_ff
```

`initFf (f, w)` initializes an elliptic curve over finite field `f`.

**Equivalents** PARI/GP `ellinit(E, ffgen)`.

### <a name="val-cardff"></a>`cardFf`

```sml
val cardFf : MathData.config * curve_ff -> IntInf.int
```

`cardFf (dataCfg, e)` computes `#E(F_q)` via Baby-Step Giant-Step / Schoof-Elkies-Atkin (`seadata`).

**Equivalents** PARI/GP `ellcard`, `ellsea`.

### <a name="val-traceff"></a>`traceFf`

```sml
val traceFf : MathData.config * curve_ff -> IntInf.int
```

`traceFf (dataCfg, e)` returns the Frobenius trace `a_q = q + 1 - #E(F_q)`.

**Equivalents** PARI/GP `elltrace`.

### <a name="val-charpolyff"></a>`charPolyFf`

```sml
val charPolyFf : MathData.config * curve_ff -> IntPoly.t
```

`charPolyFf (dataCfg, e)` returns the Frobenius characteristic polynomial `x^2 - a_q * x + q`.

**Equivalents** PARI/GP `ellcharpoly`.

### <a name="val-groupff"></a>`groupFf`

```sml
val groupFf : MathData.config * curve_ff -> {group : AbelianGroup.t, gens : FiniteField.elt point list}
```

`groupFf (dataCfg, e)` computes the finite abelian group structure and generators of `E(F_q)`.

**Equivalents** PARI/GP `ellgroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupff.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-groupff.gens"></a>`gens` | `FiniteField.elt point list` |  |

### <a name="val-logff"></a>`logFf`

```sml
val logFf : MathData.config * curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int option -> IntInf.int option
```

`logFf (dataCfg, e, p, base, orderOpt)` computes the discrete logarithm `k` with `[k]base = p` in `E(F_q)`.

**Equivalents** PARI/GP `elllog`.

### <a name="val-tatepairingff"></a>`tatePairingFf`

```sml
val tatePairingFf : curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int -> FiniteField.elt
```

`tatePairingFf (e, p, q, m)` computes the reduced Tate pairing `t_m(p, q)` in `F_q^*`.

**Equivalents** PARI/GP `elltatepairing`.

### <a name="val-issupersingularff"></a>`isSupersingularFf`

```sml
val isSupersingularFf : curve_ff -> bool
```

`isSupersingularFf e` tests whether `e / F_q` is supersingular.

**Equivalents** PARI/GP `ellissupersingular`.

### <a name="val-supersingularj"></a>`supersingularJ`

```sml
val supersingularJ : IntInf.int -> FiniteField.field * FiniteField.elt
```

`supersingularJ p` returns a supersingular j-invariant in `F_{p^2}` for prime `p`.

**Equivalents** PARI/GP `ellsupersingularj`.

### <a name="val-ap"></a>`ap`

```sml
val ap : curve_q * IntInf.int -> IntInf.int
```

`ap (e, p)` computes the Frobenius trace `a_p` of `e / Q` at prime `p`.

**Equivalents** PARI/GP `ellap`.

### <a name="val-ak"></a>`ak`

```sml
val ak : curve_q * IntInf.int -> IntInf.int
```

`ak (e, n)` computes the `n`\-th L-series coefficient `a_n` of `e / Q`.

**Equivalents** PARI/GP `ellak`.

### <a name="val-an"></a>`an`

```sml
val an : curve_q * int -> IntInf.int vector
```

`an (e, maxN)` returns `[a_1, ..., a_maxN]` for `e / Q`.

**Equivalents** PARI/GP `ellan`.

### <a name="val-modulareqn"></a>`modularEqn`

```sml
val modularEqn : MathData.config * int -> IntPoly.t vector
```

`modularEqn (dataCfg, level)` returns the classical modular polynomial `Phi_level(x, y)` for SEA.

**Equivalents** PARI/GP `ellmodulareqn`.

## Number-field curves \`E / K\`

### <a name="val-initnf"></a>`initNf`

```sml
val initNf : Nf.t * Nf.elt weierstrass -> curve_nf
```

`initNf (k, w)` initializes an elliptic curve over number field `k`.

### <a name="val-torsnf"></a>`torsNf`

```sml
val torsNf : curve_nf -> {group : AbelianGroup.t, gens : Nf.elt point list}
```

`torsNf e` computes the torsion subgroup `E(K)_tors` over number field `K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torsnf.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-torsnf.gens"></a>`gens` | `Nf.elt point list` |  |

### <a name="val-localrednf"></a>`localRedNf`

```sml
val localRedNf : curve_nf * Nf.prime_ideal -> {condExp : int, kodairaCode : string, tamagawa : int}
```

`localRedNf (e, pr)` runs Tate's algorithm at prime ideal `pr` of `O_K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-localrednf.condexp"></a>`condExp` | `int` |  |
| <a name="fld-localrednf.kodairacode"></a>`kodairaCode` | `string` |  |
| <a name="fld-localrednf.tamagawa"></a>`tamagawa` | `int` |  |

### <a name="val-globalrednf"></a>`globalRedNf`

```sml
val globalRedNf : Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}
```

`globalRedNf (b, e)` computes conductor ideal and global reduction over [`Bnf.t`](../../nf/sig/BNF.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-globalrednf.conductor"></a>`conductor` | `Ideal.t` |  |
| <a name="fld-globalrednf.tamagawaprod"></a>`tamagawaProd` | `IntInf.int` |  |

---

<sub>Generated by runedoc from lib/math/curve/ell\_sig.sml; do not edit.</sub>
