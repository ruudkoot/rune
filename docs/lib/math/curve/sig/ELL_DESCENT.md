# signature ELL_DESCENT

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **ELL_DESCENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/ell\_descent\_sig.sml](../../../../../lib/math/curve/ell_descent_sig.sml) |

## Synopsis

```sml
signature ELL_DESCENT
structure EllDescent :> ELL_DESCENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`EllDescent`](../str/EllDescent.md) |  | [lib/math/curve/ell\_descent.sml](../../../../../lib/math/curve/ell_descent.sml) |

Higher descents, small-characteristic Satoh/AGM point counting, abelian
group structure, isogeny graphs, Cassels-Tate pairing, Mordell-Weil
saturation, and S-integral points on elliptic curves (Magma V2.30
H131-H133).

**Equivalents** Magma V2.30 H131-H133 `SEA`, `Satoh`, [`AbelianGroup`](../../algebra/str/AbelianGroup.md),
`IsogenyGraph`, `TwoIsogenyDescent`, `TwoDescent`, `ThreeDescent`,
`FourDescent`, `EightDescent`, `CasselsTatePairing`, `Saturation`,
`IntegralPoints`, `SIntegralPoints`, `HeegnerPoint`.

## Contents

[Types](#types) &middot;
[Small-characteristic finite fields (\`H131\`-\`H132\`)](#small-characteristic-finite-fields-h131-h132) &middot;
[Higher descents and Cassels-Tate pairing (\`H133\`)](#higher-descents-and-cassels-tate-pairing-h133) &middot;
[Mordell-Weil saturation, S-integral points, Heegner bridge, and lookup (\`H133\`)](#mordell-weil-saturation-s-integral-points-heegner-bridge-and-lookup-h133)

## Interface

<pre>
signature ELL_DESCENT =
sig
  type <a href="#type-small_char_result">small_char_result</a> = {
    <a href="#fld-small_char_result.order">order</a> : IntInf.int,
    <a href="#fld-small_char_result.trace">trace</a> : IntInf.int,
    <a href="#fld-small_char_result.isordinary">isOrdinary</a> : bool,
    <a href="#fld-small_char_result.method">method</a> : string
  }
  type <a href="#type-group_ff_result">group_ff_result</a> = {
    <a href="#fld-group_ff_result.group">group</a> : AbelianGroup.t,
    <a href="#fld-group_ff_result.gens">gens</a> : FiniteField.elt Ell.point list,
    <a href="#fld-group_ff_result.order">order</a> : IntInf.int
  }
  type <a href="#type-isogeny_graph_result">isogeny_graph_result</a> = {
    <a href="#fld-isogeny_graph_result.jinvariants">jInvariants</a> : FiniteField.elt vector,
    <a href="#fld-isogeny_graph_result.curves">curves</a> : FiniteField.elt Ell.weierstrass vector,
    <a href="#fld-isogeny_graph_result.edges">edges</a> : (int * int * int) list,
    <a href="#fld-isogeny_graph_result.ell">ell</a> : int,
    <a href="#fld-isogeny_graph_result.isordinary">isOrdinary</a> : bool,
    <a href="#fld-isogeny_graph_result.cratersize">craterSize</a> : int,
    <a href="#fld-isogeny_graph_result.volcanodepth">volcanoDepth</a> : int
  }
  type <a href="#type-binary_quartic">binary_quartic</a> = {
    <a href="#fld-binary_quartic.a">a</a> : Rational.t,
    <a href="#fld-binary_quartic.b">b</a> : Rational.t,
    <a href="#fld-binary_quartic.c">c</a> : Rational.t,
    <a href="#fld-binary_quartic.d">d</a> : Rational.t,
    <a href="#fld-binary_quartic.e">e</a> : Rational.t
  }
  type <a href="#type-ternary_cubic">ternary_cubic</a> = {
    <a href="#fld-ternary_cubic.a">a</a> : Rational.t,
    <a href="#fld-ternary_cubic.b">b</a> : Rational.t,
    <a href="#fld-ternary_cubic.c">c</a> : Rational.t,
    <a href="#fld-ternary_cubic.a2">a2</a> : Rational.t,
    <a href="#fld-ternary_cubic.a3">a3</a> : Rational.t,
    <a href="#fld-ternary_cubic.b1">b1</a> : Rational.t,
    <a href="#fld-ternary_cubic.b3">b3</a> : Rational.t,
    <a href="#fld-ternary_cubic.c1">c1</a> : Rational.t,
    <a href="#fld-ternary_cubic.c2">c2</a> : Rational.t,
    <a href="#fld-ternary_cubic.m">m</a> : Rational.t
  }
  type <a href="#type-quadric_intersection">quadric_intersection</a> = {
    <a href="#fld-quadric_intersection.q1">q1</a> : RatMat.t,
    <a href="#fld-quadric_intersection.q2">q2</a> : RatMat.t
  }
  type <a href="#type-two_isogeny_result">two_isogeny_result</a> = {
    <a href="#fld-two_isogeny_result.selmerphi">selmerPhi</a> : IntInf.int list,
    <a href="#fld-two_isogeny_result.selmerphihat">selmerPhiHat</a> : IntInf.int list,
    <a href="#fld-two_isogeny_result.coveringsphi">coveringsPhi</a> : binary_quartic list,
    <a href="#fld-two_isogeny_result.coveringsphihat">coveringsPhiHat</a> : binary_quartic list,
    <a href="#fld-two_isogeny_result.rankupper">rankUpper</a> : int,
    <a href="#fld-two_isogeny_result.pointsfound">pointsFound</a> : Rational.t Ell.point list,
    <a href="#fld-two_isogeny_result.dualcurve">dualCurve</a> : Ell.curve_q
  }
  type <a href="#type-two_descent_result">two_descent_result</a> = {
    <a href="#fld-two_descent_result.selmer2dim">selmer2Dim</a> : int,
    <a href="#fld-two_descent_result.twotorsiondim">twoTorsionDim</a> : int,
    <a href="#fld-two_descent_result.rankupper">rankUpper</a> : int,
    <a href="#fld-two_descent_result.coverings">coverings</a> : binary_quartic list,
    <a href="#fld-two_descent_result.selmerelements">selmerElements</a> : IntInf.int list,
    <a href="#fld-two_descent_result.pointsfound">pointsFound</a> : Rational.t Ell.point list,
    <a href="#fld-two_descent_result.hastwotorsion">hasTwoTorsion</a> : bool
  }
  type <a href="#type-three_descent_result">three_descent_result</a> = {
    <a href="#fld-three_descent_result.selmer3dim">selmer3Dim</a> : int,
    <a href="#fld-three_descent_result.threetorsiondim">threeTorsionDim</a> : int,
    <a href="#fld-three_descent_result.rankupper">rankUpper</a> : int,
    <a href="#fld-three_descent_result.coverings">coverings</a> : ternary_cubic list,
    <a href="#fld-three_descent_result.hasthreeisogeny">hasThreeIsogeny</a> : bool,
    <a href="#fld-three_descent_result.pointsfound">pointsFound</a> : Rational.t Ell.point list
  }
  type <a href="#type-four_descent_result">four_descent_result</a> = {
    <a href="#fld-four_descent_result.selmer4dim">selmer4Dim</a> : int,
    <a href="#fld-four_descent_result.rankupper">rankUpper</a> : int,
    <a href="#fld-four_descent_result.coverings">coverings</a> : quadric_intersection list,
    <a href="#fld-four_descent_result.pointsfound">pointsFound</a> : Rational.t Ell.point list,
    <a href="#fld-four_descent_result.obstructedcount">obstructedCount</a> : int
  }
  type <a href="#type-cassels_tate_result">cassels_tate_result</a> = {
    <a href="#fld-cassels_tate_result.generators">generators</a> : IntInf.int list,
    <a href="#fld-cassels_tate_result.matrix">matrix</a> : IntMat.t,
    <a href="#fld-cassels_tate_result.pairingrank">pairingRank</a> : int,
    <a href="#fld-cassels_tate_result.sha2lowerdim">sha2LowerDim</a> : int,
    <a href="#fld-cassels_tate_result.adjustedrankupper">adjustedRankUpper</a> : int
  }
  type <a href="#type-eight_descent_result">eight_descent_result</a> = {
    <a href="#fld-eight_descent_result.selmer8bound">selmer8Bound</a> : int,
    <a href="#fld-eight_descent_result.rankupper">rankUpper</a> : int,
    <a href="#fld-eight_descent_result.sha4lowerdim">sha4LowerDim</a> : int,
    <a href="#fld-eight_descent_result.proven">proven</a> : bool
  }
  type <a href="#type-saturation_result">saturation_result</a> = {
    <a href="#fld-saturation_result.generators">generators</a> : Rational.t Ell.point list,
    <a href="#fld-saturation_result.index">index</a> : IntInf.int,
    <a href="#fld-saturation_result.boundused">boundUsed</a> : int,
    <a href="#fld-saturation_result.regulator">regulator</a> : RealBall.t
  }
  type <a href="#type-integral_points_result">integral_points_result</a> = {
    <a href="#fld-integral_points_result.points">points</a> : Rational.t Ell.point list,
    <a href="#fld-integral_points_result.generators">generators</a> : Rational.t Ell.point list,
    <a href="#fld-integral_points_result.coeffbound">coeffBound</a> : IntInf.int,
    <a href="#fld-integral_points_result.proven">proven</a> : bool
  }
  type <a href="#type-lmfdb_entry">lmfdb_entry</a> = {
    <a href="#fld-lmfdb_entry.label">label</a> : string,
    <a href="#fld-lmfdb_entry.conductor">conductor</a> : IntInf.int,
    <a href="#fld-lmfdb_entry.model">model</a> : Rational.t Ell.weierstrass,
    <a href="#fld-lmfdb_entry.rank">rank</a> : int,
    <a href="#fld-lmfdb_entry.generators">generators</a> : Rational.t Ell.point list,
    <a href="#fld-lmfdb_entry.shaorder">shaOrder</a> : int
  }
  type <a href="#type-lmfdb_hook">lmfdb_hook</a> = string -&gt; lmfdb_entry option
  val <a href="#val-satohagmorder">satohAgmOrder</a> : FiniteField.field * FiniteField.elt Ell.weierstrass -&gt; small_char_result
  val <a href="#val-abeliangroupff">abelianGroupFF</a> : FiniteField.field * FiniteField.elt Ell.weierstrass -&gt; group_ff_result
  val <a href="#val-isogenygraph">isogenyGraph</a> : FiniteField.field * FiniteField.elt Ell.weierstrass * int * int -&gt; isogeny_graph_result
  val <a href="#val-evalbinaryquartic">evalBinaryQuartic</a> : binary_quartic * Rational.t * Rational.t -&gt; Rational.t
  val <a href="#val-evalternarycubic">evalTernaryCubic</a> : ternary_cubic * Rational.t * Rational.t * Rational.t -&gt; Rational.t
  val <a href="#val-islocallysolublequartic">isLocallySolubleQuartic</a> : binary_quartic -&gt; bool
  val <a href="#val-twoisogenydescent">twoIsogenyDescent</a> : Ell.curve_q -&gt; two_isogeny_result option
  val <a href="#val-twodescent">twoDescent</a> : Ell.curve_q -&gt; two_descent_result
  val <a href="#val-threedescent">threeDescent</a> : Ell.curve_q -&gt; three_descent_result
  val <a href="#val-fourdescent">fourDescent</a> : Ell.curve_q -&gt; four_descent_result
  val <a href="#val-casselstatepairing">casselsTatePairing</a> : Ell.curve_q * IntInf.int * IntInf.int -&gt; int
  val <a href="#val-casselstatematrix">casselsTateMatrix</a> : Ell.curve_q -&gt; cassels_tate_result
  val <a href="#val-eightdescent">eightDescent</a> : MathBudget.t * Ell.curve_q -&gt; (eight_descent_result, int) MathError.decision
  val <a href="#val-saturate">saturate</a> : Ell.curve_q * Rational.t Ell.point list * int -&gt; saturation_result
  val <a href="#val-integralpoints">integralPoints</a> :
      MathBudget.t * Ell.curve_q * Rational.t Ell.point list option
      -&gt; (integral_points_result, Rational.t Ell.point list) MathError.decision
  val <a href="#val-sintegralpoints">sIntegralPoints</a> :
      MathBudget.t * Ell.curve_q * IntInf.int list * Rational.t Ell.point list option
      -&gt; (integral_points_result, Rational.t Ell.point list) MathError.decision
  val <a href="#val-heegnerpoint">heegnerPoint</a> : int * Ell.curve_q -&gt; Rational.t Ell.point option
  val <a href="#val-lookupcurve">lookupCurve</a> : lmfdb_hook option * string -&gt; lmfdb_entry option
end
</pre>

## Types

### <a name="type-small_char_result"></a>`small_char_result`

```sml
type small_char_result = {
  order : IntInf.int,
  trace : IntInf.int,
  isOrdinary : bool,
  method : string
}
```

Result of small-characteristic point counting via Satoh/AGM canonical lift.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_char_result.order"></a>`order` | `IntInf.int` | Exact group order `#E(F_q)`. |
| <a name="fld-small_char_result.trace"></a>`trace` | `IntInf.int` | Exact Frobenius trace `a_q = q + 1 - #E(F_q)`. |
| <a name="fld-small_char_result.isordinary"></a>`isOrdinary` | `bool` | `true` when `j(E) <> 0`, `false` when supersingular. |
| <a name="fld-small_char_result.method"></a>`method` | `string` | Algorithm tag (`"satoh-agm-2"`, `"satoh-agm-3"`, `"supersingular"`, or `"ell-card"`). |

### <a name="type-group_ff_result"></a>`group_ff_result`

```sml
type group_ff_result = {
  group : AbelianGroup.t,
  gens : FiniteField.elt Ell.point list,
  order : IntInf.int
}
```

Abelian group decomposition `E(F_q) ~= Z/n_1 x Z/n_2` (`n_1 | n_2`) with explicit generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-group_ff_result.group"></a>`group` | `AbelianGroup.t` | Canonical finite abelian group structure. |
| <a name="fld-group_ff_result.gens"></a>`gens` | `FiniteField.elt Ell.point list` | Generating points matching `AbelianGroup.invariants group`. |
| <a name="fld-group_ff_result.order"></a>`order` | `IntInf.int` | Total group cardinality `#E(F_q)`. |

### <a name="type-isogeny_graph_result"></a>`isogeny_graph_result`

```sml
type isogeny_graph_result = {
  jInvariants : FiniteField.elt vector,
  curves : FiniteField.elt Ell.weierstrass vector,
  edges : (int * int * int) list,
  ell : int,
  isOrdinary : bool,
  craterSize : int,
  volcanoDepth : int
}
```

Finite `ell`\-isogeny graph / volcano component around an elliptic curve over `F_q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isogeny_graph_result.jinvariants"></a>`jInvariants` | `FiniteField.elt vector` | Distinct `j`\-invariants of discovered vertices. |
| <a name="fld-isogeny_graph_result.curves"></a>`curves` | `FiniteField.elt Ell.weierstrass vector` | Representative Weierstrass models for each vertex. |
| <a name="fld-isogeny_graph_result.edges"></a>`edges` | `(int * int * int) list` | Directed edges `(srcIdx, dstIdx, multiplicity)`. |
| <a name="fld-isogeny_graph_result.ell"></a>`ell` | `int` | Prime isogeny degree `ell`. |
| <a name="fld-isogeny_graph_result.isordinary"></a>`isOrdinary` | `bool` | `true` for an ordinary isogeny volcano, `false` for supersingular. |
| <a name="fld-isogeny_graph_result.cratersize"></a>`craterSize` | `int` | Number of vertices on the surface / crater. |
| <a name="fld-isogeny_graph_result.volcanodepth"></a>`volcanoDepth` | `int` | Height of the volcano (`0` for supersingular or flat crater). |

### <a name="type-binary_quartic"></a>`binary_quartic`

```sml
type binary_quartic = {
  a : Rational.t,
  b : Rational.t,
  c : Rational.t,
  d : Rational.t,
  e : Rational.t
}
```

Binary quartic genus-1 model `y^2 = a*x^4 + b*x^3*z + c*x^2*z^2 + d*x*z^3 + e*z^4`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binary_quartic.a"></a>`a` | `Rational.t` |  |
| <a name="fld-binary_quartic.b"></a>`b` | `Rational.t` |  |
| <a name="fld-binary_quartic.c"></a>`c` | `Rational.t` |  |
| <a name="fld-binary_quartic.d"></a>`d` | `Rational.t` |  |
| <a name="fld-binary_quartic.e"></a>`e` | `Rational.t` |  |

### <a name="type-ternary_cubic"></a>`ternary_cubic`

```sml
type ternary_cubic = {
  a : Rational.t,
  b : Rational.t,
  c : Rational.t,
  a2 : Rational.t,
  a3 : Rational.t,
  b1 : Rational.t,
  b3 : Rational.t,
  c1 : Rational.t,
  c2 : Rational.t,
  m : Rational.t
}
```

Plane ternary cubic 3-covering `a*x^3 + b*y^3 + c*z^3 + a2*x^2*y + a3*x^2*z + b1*y^2*x + b3*y^2*z + c1*z^2*x + c2*z^2*y + m*x*y*z = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ternary_cubic.a"></a>`a` | `Rational.t` |  |
| <a name="fld-ternary_cubic.b"></a>`b` | `Rational.t` |  |
| <a name="fld-ternary_cubic.c"></a>`c` | `Rational.t` |  |
| <a name="fld-ternary_cubic.a2"></a>`a2` | `Rational.t` |  |
| <a name="fld-ternary_cubic.a3"></a>`a3` | `Rational.t` |  |
| <a name="fld-ternary_cubic.b1"></a>`b1` | `Rational.t` |  |
| <a name="fld-ternary_cubic.b3"></a>`b3` | `Rational.t` |  |
| <a name="fld-ternary_cubic.c1"></a>`c1` | `Rational.t` |  |
| <a name="fld-ternary_cubic.c2"></a>`c2` | `Rational.t` |  |
| <a name="fld-ternary_cubic.m"></a>`m` | `Rational.t` |  |

### <a name="type-quadric_intersection"></a>`quadric_intersection`

```sml
type quadric_intersection = {
  q1 : RatMat.t,
  q2 : RatMat.t
}
```

Quadric intersection 4-covering `x^T * q1 * x = x^T * q2 * x = 0` in `P^3`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadric_intersection.q1"></a>`q1` | `RatMat.t` |  |
| <a name="fld-quadric_intersection.q2"></a>`q2` | `RatMat.t` |  |

### <a name="type-two_isogeny_result"></a>`two_isogeny_result`

```sml
type two_isogeny_result = {
  selmerPhi : IntInf.int list,
  selmerPhiHat : IntInf.int list,
  coveringsPhi : binary_quartic list,
  coveringsPhiHat : binary_quartic list,
  rankUpper : int,
  pointsFound : Rational.t Ell.point list,
  dualCurve : Ell.curve_q
}
```

Outcome of 2-isogeny descent on `E / Q` with a rational 2-torsion point.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-two_isogeny_result.selmerphi"></a>`selmerPhi` | `IntInf.int list` | Squarefree classes in `Sel^(phi)(E / Q)`. |
| <a name="fld-two_isogeny_result.selmerphihat"></a>`selmerPhiHat` | `IntInf.int list` | Squarefree classes in `Sel^(phi_hat)(E' / Q)`. |
| <a name="fld-two_isogeny_result.coveringsphi"></a>`coveringsPhi` | `binary_quartic list` | Locally soluble 2-covering binary quartics for `phi`. |
| <a name="fld-two_isogeny_result.coveringsphihat"></a>`coveringsPhiHat` | `binary_quartic list` | Locally soluble 2-covering binary quartics for `phi_hat`. |
| <a name="fld-two_isogeny_result.rankupper"></a>`rankUpper` | `int` | Proven upper bound `dim Sel^(phi) + dim Sel^(phi_hat) - 2`. |
| <a name="fld-two_isogeny_result.pointsfound"></a>`pointsFound` | `Rational.t Ell.point list` | Independent non-torsion rational points lifted from coverings. |
| <a name="fld-two_isogeny_result.dualcurve"></a>`dualCurve` | `Ell.curve_q` | 2-isogenous dual curve `E'`. |

### <a name="type-two_descent_result"></a>`two_descent_result`

```sml
type two_descent_result = {
  selmer2Dim : int,
  twoTorsionDim : int,
  rankUpper : int,
  coverings : binary_quartic list,
  selmerElements : IntInf.int list,
  pointsFound : Rational.t Ell.point list,
  hasTwoTorsion : bool
}
```

Outcome of general 2-descent on `E / Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-two_descent_result.selmer2dim"></a>`selmer2Dim` | `int` | `F_2`\-dimension of `Sel^(2)(E / Q)`. |
| <a name="fld-two_descent_result.twotorsiondim"></a>`twoTorsionDim` | `int` | `F_2`\-dimension of `E(Q)[2]`. |
| <a name="fld-two_descent_result.rankupper"></a>`rankUpper` | `int` | Proven upper bound `selmer2Dim - twoTorsionDim`. |
| <a name="fld-two_descent_result.coverings"></a>`coverings` | `binary_quartic list` | Locally soluble binary quartic 2-coverings. |
| <a name="fld-two_descent_result.selmerelements"></a>`selmerElements` | `IntInf.int list` | Representative integers for `Sel^(phi)` or cubic-field norms. |
| <a name="fld-two_descent_result.pointsfound"></a>`pointsFound` | `Rational.t Ell.point list` | Non-torsion rational points discovered during descent. |
| <a name="fld-two_descent_result.hastwotorsion"></a>`hasTwoTorsion` | `bool` | `true` when `E(Q)[2] <> 0`. |

### <a name="type-three_descent_result"></a>`three_descent_result`

```sml
type three_descent_result = {
  selmer3Dim : int,
  threeTorsionDim : int,
  rankUpper : int,
  coverings : ternary_cubic list,
  hasThreeIsogeny : bool,
  pointsFound : Rational.t Ell.point list
}
```

Outcome of 3-descent / 3-isogeny descent on `E / Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-three_descent_result.selmer3dim"></a>`selmer3Dim` | `int` | `F_3`\-dimension upper bound of `Sel^(3)(E / Q)`. |
| <a name="fld-three_descent_result.threetorsiondim"></a>`threeTorsionDim` | `int` | `F_3`\-dimension of `E(Q)[3]`. |
| <a name="fld-three_descent_result.rankupper"></a>`rankUpper` | `int` | Upper bound on Mordell-Weil rank from 3-descent. |
| <a name="fld-three_descent_result.coverings"></a>`coverings` | `ternary_cubic list` | Locally soluble ternary cubic 3-coverings in `P^2`. |
| <a name="fld-three_descent_result.hasthreeisogeny"></a>`hasThreeIsogeny` | `bool` | `true` when `E` admits a rational 3-isogeny. |
| <a name="fld-three_descent_result.pointsfound"></a>`pointsFound` | `Rational.t Ell.point list` | Non-torsion rational points discovered from 3-coverings. |

### <a name="type-four_descent_result"></a>`four_descent_result`

```sml
type four_descent_result = {
  selmer4Dim : int,
  rankUpper : int,
  coverings : quadric_intersection list,
  pointsFound : Rational.t Ell.point list,
  obstructedCount : int
}
```

Outcome of 4-descent lifting locally soluble 2-coverings to quadric intersections in `P^3`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-four_descent_result.selmer4dim"></a>`selmer4Dim` | `int` | `F_2`\-dimension of `2 * Sel^(4)(E / Q)` image inside `Sel^(2)`. |
| <a name="fld-four_descent_result.rankupper"></a>`rankUpper` | `int` | Refined Mordell-Weil rank upper bound after 4-descent. |
| <a name="fld-four_descent_result.coverings"></a>`coverings` | `quadric_intersection list` | Locally soluble quadric-intersection 4-coverings in `P^3`. |
| <a name="fld-four_descent_result.pointsfound"></a>`pointsFound` | `Rational.t Ell.point list` | Non-torsion rational points lifted from 4-coverings. |
| <a name="fld-four_descent_result.obstructedcount"></a>`obstructedCount` | `int` | Number of 2-Selmer coverings obstructed at the 4-descent level. |

### <a name="type-cassels_tate_result"></a>`cassels_tate_result`

```sml
type cassels_tate_result = {
  generators : IntInf.int list,
  matrix : IntMat.t,
  pairingRank : int,
  sha2LowerDim : int,
  adjustedRankUpper : int
}
```

Cassels-Tate skew-symmetric bilinear pairing matrix on 2-Selmer generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cassels_tate_result.generators"></a>`generators` | `IntInf.int list` | Basis representatives of the 2-Selmer / 2-isogeny Selmer group. |
| <a name="fld-cassels_tate_result.matrix"></a>`matrix` | `IntMat.t` | Skew-symmetric `F_2` pairing matrix (`0` \= `+1`, `1` \= `~1`). |
| <a name="fld-cassels_tate_result.pairingrank"></a>`pairingRank` | `int` | Even `F_2`\-rank of the Cassels-Tate pairing matrix. |
| <a name="fld-cassels_tate_result.sha2lowerdim"></a>`sha2LowerDim` | `int` | Proven lower bound on `dim_{F_2} Sha(E / Q)[2]`. |
| <a name="fld-cassels_tate_result.adjustedrankupper"></a>`adjustedRankUpper` | `int` | Rank upper bound sharpened by subtracting `pairingRank`. |

### <a name="type-eight_descent_result"></a>`eight_descent_result`

```sml
type eight_descent_result = {
  selmer8Bound : int,
  rankUpper : int,
  sha4LowerDim : int,
  proven : bool
}
```

Outcome of 8-descent rank and `Sha[4]` refinement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eight_descent_result.selmer8bound"></a>`selmer8Bound` | `int` | Upper bound on `dim_{F_2} (4 * Sel^(8)(E / Q)) / tors`. |
| <a name="fld-eight_descent_result.rankupper"></a>`rankUpper` | `int` | Refined rank upper bound after 8-descent. |
| <a name="fld-eight_descent_result.sha4lowerdim"></a>`sha4LowerDim` | `int` | Lower bound on `dim_{F_2} Sha(E / Q)[2]` / `2*Sha[4]`. |
| <a name="fld-eight_descent_result.proven"></a>`proven` | `bool` | `true` when rank upper bound matches known lower bound. |

### <a name="type-saturation_result"></a>`saturation_result`

```sml
type saturation_result = {
  generators : Rational.t Ell.point list,
  index : IntInf.int,
  boundUsed : int,
  regulator : RealBall.t
}
```

Outcome of Mordell-Weil saturation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-saturation_result.generators"></a>`generators` | `Rational.t Ell.point list` | Saturated Mordell-Weil basis. |
| <a name="fld-saturation_result.index"></a>`index` | `IntInf.int` | Enlargement index `[M_sat : M_orig]`. |
| <a name="fld-saturation_result.boundused"></a>`boundUsed` | `int` | Largest prime tested during saturation. |
| <a name="fld-saturation_result.regulator"></a>`regulator` | `RealBall.t` | Neron-Tate regulator determinant of `generators`. |

### <a name="type-integral_points_result"></a>`integral_points_result`

```sml
type integral_points_result = {
  points : Rational.t Ell.point list,
  generators : Rational.t Ell.point list,
  coeffBound : IntInf.int,
  proven : bool
}
```

Outcome of integral or `S`\-integral point enumeration via elliptic logarithms and LLL.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-integral_points_result.points"></a>`points` | `Rational.t Ell.point list` | Complete list of integral / `S`\-integral affine points (both `+/- y`). |
| <a name="fld-integral_points_result.generators"></a>`generators` | `Rational.t Ell.point list` | Mordell-Weil basis used for linear forms in elliptic logarithms. |
| <a name="fld-integral_points_result.coeffbound"></a>`coeffBound` | `IntInf.int` | Final LLL-reduced linear-combination coefficient bound `N`. |
| <a name="fld-integral_points_result.proven"></a>`proven` | `bool` | `true` when generators are proved saturated and bound is certified. |

### <a name="type-lmfdb_entry"></a>`lmfdb_entry`

```sml
type lmfdb_entry = {
  label : string,
  conductor : IntInf.int,
  model : Rational.t Ell.weierstrass,
  rank : int,
  generators : Rational.t Ell.point list,
  shaOrder : int
}
```

Built-in or external LMFDB / Cremona curve descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmfdb_entry.label"></a>`label` | `string` | Cremona or LMFDB curve label such as `"389a1"` or `"571a1"`. |
| <a name="fld-lmfdb_entry.conductor"></a>`conductor` | `IntInf.int` | Curve conductor `N`. |
| <a name="fld-lmfdb_entry.model"></a>`model` | `Rational.t Ell.weierstrass` | Minimal Weierstrass model over `Q`. |
| <a name="fld-lmfdb_entry.rank"></a>`rank` | `int` | Mordell-Weil rank `r`. |
| <a name="fld-lmfdb_entry.generators"></a>`generators` | `Rational.t Ell.point list` | Known Mordell-Weil generators. |
| <a name="fld-lmfdb_entry.shaorder"></a>`shaOrder` | `int` | Analytic / proven order of `Sha(E / Q)`. |

### <a name="type-lmfdb_hook"></a>`lmfdb_hook`

```sml
type lmfdb_hook = string -> lmfdb_entry option
```

Pure external LMFDB lookup hook mapping a curve label to an optional [`lmfdb_entry`](#type-lmfdb_entry).

## Small-characteristic finite fields (\`H131\`-\`H132\`)

### <a name="val-satohagmorder"></a>`satohAgmOrder`

```sml
val satohAgmOrder : FiniteField.field * FiniteField.elt Ell.weierstrass -> small_char_result
```

`satohAgmOrder (f, w)` counts `#E(F_q)` via Mestre/Satoh canonical lift in char 2 and 3 (or SEA for `p >= 5`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `w` defines a singular curve over `f`.

**Equivalents** Magma V2.30 H132 `Order`, `TraceOfFrobenius`, `Satoh`.

### <a name="val-abeliangroupff"></a>`abelianGroupFF`

```sml
val abelianGroupFF : FiniteField.field * FiniteField.elt Ell.weierstrass -> group_ff_result
```

`abelianGroupFF (f, w)` computes the exact group structure `E(F_q) ~= Z/n_1 x Z/n_2` and generators using the Weil pairing.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `w` is singular over `f`.

**Equivalents** Magma V2.30 H132 [`AbelianGroup`](../../algebra/str/AbelianGroup.md).

### <a name="val-isogenygraph"></a>`isogenyGraph`

```sml
val isogenyGraph : FiniteField.field * FiniteField.elt Ell.weierstrass * int * int -> isogeny_graph_result
```

`isogenyGraph (f, w, ell, maxNodes)` builds the `ell`\-isogeny volcano / graph component of `w / f` up to `maxNodes` vertices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Singular` on invalid prime `ell`, `maxNodes < 1`, or singular `w`.

**Equivalents** Magma V2.30 H132 `IsogenyGraph`.

## Higher descents and Cassels-Tate pairing (\`H133\`)

### <a name="val-evalbinaryquartic"></a>`evalBinaryQuartic`

```sml
val evalBinaryQuartic : binary_quartic * Rational.t * Rational.t -> Rational.t
```

`evalBinaryQuartic (q, x, z)` evaluates homogeneous binary quartic `q` at `(x, z)`.

### <a name="val-evalternarycubic"></a>`evalTernaryCubic`

```sml
val evalTernaryCubic : ternary_cubic * Rational.t * Rational.t * Rational.t -> Rational.t
```

`evalTernaryCubic (c, x, y, z)` evaluates homogeneous plane ternary cubic `c` at `(x, y, z)`.

### <a name="val-islocallysolublequartic"></a>`isLocallySolubleQuartic`

```sml
val isLocallySolubleQuartic : binary_quartic -> bool
```

`isLocallySolubleQuartic q` decides whether `y^2 = q(x, z)` has points in `R` and `Q_p` for every prime `p`.

**Equivalents** Magma V2.30 H133 `IsLocallySolvable`.

### <a name="val-twoisogenydescent"></a>`twoIsogenyDescent`

```sml
val twoIsogenyDescent : Ell.curve_q -> two_isogeny_result option
```

`twoIsogenyDescent e` runs exact 2-isogeny descent on `e / Q` when `E(Q)[2] <> 0`, returning `NONE` if `E(Q)[2] = 0`.

**Equivalents** Magma V2.30 H133 `TwoIsogenySelmerGroups`, `DescentInformation`.

### <a name="val-twodescent"></a>`twoDescent`

```sml
val twoDescent : Ell.curve_q -> two_descent_result
```

`twoDescent e` performs general 2-descent on `e / Q`, returning 2-Selmer rank, binary quartic 2-coverings, and points.

**Equivalents** Magma V2.30 H133 `TwoDescent`, `TwoSelmerGroup`.

### <a name="val-threedescent"></a>`threeDescent`

```sml
val threeDescent : Ell.curve_q -> three_descent_result
```

`threeDescent e` performs 3-isogeny / 3-descent on `e / Q`, returning 3-Selmer upper bound and ternary cubic 3-coverings.

**Equivalents** Magma V2.30 H133 `ThreeDescent`, `ThreeIsogenyDescent`, `ThreeSelmerGroup`.

### <a name="val-fourdescent"></a>`fourDescent`

```sml
val fourDescent : Ell.curve_q -> four_descent_result
```

`fourDescent e` lifts locally soluble 2-coverings of `e / Q` to quadric intersections in `P^3` and tests local solubility.

**Equivalents** Magma V2.30 H133 `FourDescent`.

### <a name="val-casselstatepairing"></a>`casselsTatePairing`

```sml
val casselsTatePairing : Ell.curve_q * IntInf.int * IntInf.int -> int
```

`casselsTatePairing (e, d1, d2)` evaluates the local Hilbert-symbol Cassels-Tate pairing `<d1, d2>_CT` in `{~1, 1}` on two 2-Selmer classes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d1` or `d2` is zero or not locally soluble on `e`.

**Equivalents** Magma V2.30 H133 `CasselsTatePairing`.

### <a name="val-casselstatematrix"></a>`casselsTateMatrix`

```sml
val casselsTateMatrix : Ell.curve_q -> cassels_tate_result
```

`casselsTateMatrix e` computes the full Cassels-Tate pairing matrix on 2-Selmer generators of `e / Q`, detecting nontrivial `Sha[2]`.

**Equivalents** Magma V2.30 H133 `CasselsTatePairing`.

### <a name="val-eightdescent"></a>`eightDescent`

```sml
val eightDescent : MathBudget.t * Ell.curve_q -> (eight_descent_result, int) MathError.decision
```

`eightDescent (bdg, e)` bounds the 8-Selmer rank and `Sha[4]` of `e / Q` within resource budget `bdg`.

**Equivalents** Magma V2.30 H133 `EightDescent`.

## Mordell-Weil saturation, S-integral points, Heegner bridge, and lookup (\`H133\`)

### <a name="val-saturate"></a>`saturate`

```sml
val saturate : Ell.curve_q * Rational.t Ell.point list * int -> saturation_result
```

`saturate (e, pts, maxPrime)` saturates independent points `pts` in `E(Q)` at all primes up to `maxPrime`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxPrime < 2`.

**Equivalents** Magma V2.30 H133 `Saturation`.

### <a name="val-integralpoints"></a>`integralPoints`

```sml
val integralPoints :
    MathBudget.t * Ell.curve_q * Rational.t Ell.point list option
    -> (integral_points_result, Rational.t Ell.point list) MathError.decision
```

`integralPoints (bdg, e, gensOpt)` enumerates all integral points on `e / Q` using elliptic logarithms and LLL reduction.

**Equivalents** Magma V2.30 H133 `IntegralPoints`.

### <a name="val-sintegralpoints"></a>`sIntegralPoints`

```sml
val sIntegralPoints :
    MathBudget.t * Ell.curve_q * IntInf.int list * Rational.t Ell.point list option
    -> (integral_points_result, Rational.t Ell.point list) MathError.decision
```

`sIntegralPoints (bdg, e, primesS, gensOpt)` enumerates all `S`\-integral points on `e / Q` with denominators supported on `primesS`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if any entry of `primesS` is not prime.

**Equivalents** Magma V2.30 H133 `SIntegralPoints`.

### <a name="val-heegnerpoint"></a>`heegnerPoint`

```sml
val heegnerPoint : int * Ell.curve_q -> Rational.t Ell.point option
```

`heegnerPoint (prec, e)` computes a non-torsion Heegner point on analytic-rank-1 curve `e / Q` at `prec` bits, or `NONE`.

**Equivalents** Magma V2.30 H133 `HeegnerPoint`.

### <a name="val-lookupcurve"></a>`lookupCurve`

```sml
val lookupCurve : lmfdb_hook option * string -> lmfdb_entry option
```

`lookupCurve (hookOpt, label)` looks up curve `label` via `hookOpt` or the built-in Cremona/LMFDB table.

**Equivalents** Magma V2.30 H133 `EllipticCurve("label")`.

---

<sub>Generated by runedoc from lib/math/curve/ell\_descent\_sig.sml; do not edit.</sub>
