(* Higher descents, small-characteristic Satoh/AGM point counting, abelian
   group structure, isogeny graphs, Cassels-Tate pairing, Mordell-Weil
   saturation, and S-integral points on elliptic curves (Magma V2.30
   H131-H133).

   Area: Mathematics

   Equivalents: Magma V2.30 H131-H133 `SEA`, `Satoh`, `AbelianGroup`,
   `IsogenyGraph`, `TwoIsogenyDescent`, `TwoDescent`, `ThreeDescent`,
   `FourDescent`, `EightDescent`, `CasselsTatePairing`, `Saturation`,
   `IntegralPoints`, `SIntegralPoints`, `HeegnerPoint`. *)
signature ELL_DESCENT =
sig
  (* ---- Types ---- *)

  (* Result of small-characteristic point counting via Satoh/AGM canonical lift. *)
  type small_char_result = {
    order : IntInf.int,     (* Exact group order `#E(F_q)`. *)
    trace : IntInf.int,     (* Exact Frobenius trace `a_q = q + 1 - #E(F_q)`. *)
    isOrdinary : bool,      (* `true` when `j(E) <> 0`, `false` when supersingular. *)
    method : string         (* Algorithm tag (`"satoh-agm-2"`, `"satoh-agm-3"`, `"supersingular"`, or `"ell-card"`). *)
  }

  (* Abelian group decomposition `E(F_q) ~= Z/n_1 x Z/n_2` (`n_1 | n_2`) with explicit generators. *)
  type group_ff_result = {
    group : AbelianGroup.t,                (* Canonical finite abelian group structure. *)
    gens : FiniteField.elt Ell.point list, (* Generating points matching `AbelianGroup.invariants group`. *)
    order : IntInf.int                     (* Total group cardinality `#E(F_q)`. *)
  }

  (* Finite `ell`-isogeny graph / volcano component around an elliptic curve over `F_q`. *)
  type isogeny_graph_result = {
    jInvariants : FiniteField.elt vector,           (* Distinct `j`-invariants of discovered vertices. *)
    curves : FiniteField.elt Ell.weierstrass vector, (* Representative Weierstrass models for each vertex. *)
    edges : (int * int * int) list,                 (* Directed edges `(srcIdx, dstIdx, multiplicity)`. *)
    ell : int,                                      (* Prime isogeny degree `ell`. *)
    isOrdinary : bool,                              (* `true` for an ordinary isogeny volcano, `false` for supersingular. *)
    craterSize : int,                               (* Number of vertices on the surface / crater. *)
    volcanoDepth : int                              (* Height of the volcano (`0` for supersingular or flat crater). *)
  }

  (* Binary quartic genus-1 model `y^2 = a*x^4 + b*x^3*z + c*x^2*z^2 + d*x*z^3 + e*z^4`. *)
  type binary_quartic = {
    a : Rational.t,
    b : Rational.t,
    c : Rational.t,
    d : Rational.t,
    e : Rational.t
  }

  (* Plane ternary cubic 3-covering `a*x^3 + b*y^3 + c*z^3 + a2*x^2*y + a3*x^2*z + b1*y^2*x + b3*y^2*z + c1*z^2*x + c2*z^2*y + m*x*y*z = 0`. *)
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

  (* Quadric intersection 4-covering `x^T * q1 * x = x^T * q2 * x = 0` in `P^3`. *)
  type quadric_intersection = {
    q1 : RatMat.t,
    q2 : RatMat.t
  }

  (* Outcome of 2-isogeny descent on `E / Q` with a rational 2-torsion point. *)
  type two_isogeny_result = {
    selmerPhi : IntInf.int list,             (* Squarefree classes in `Sel^(phi)(E / Q)`. *)
    selmerPhiHat : IntInf.int list,          (* Squarefree classes in `Sel^(phi_hat)(E' / Q)`. *)
    coveringsPhi : binary_quartic list,      (* Locally soluble 2-covering binary quartics for `phi`. *)
    coveringsPhiHat : binary_quartic list,   (* Locally soluble 2-covering binary quartics for `phi_hat`. *)
    rankUpper : int,                         (* Proven upper bound `dim Sel^(phi) + dim Sel^(phi_hat) - 2`. *)
    pointsFound : Rational.t Ell.point list, (* Independent non-torsion rational points lifted from coverings. *)
    dualCurve : Ell.curve_q                  (* 2-isogenous dual curve `E'`. *)
  }

  (* Outcome of general 2-descent on `E / Q`. *)
  type two_descent_result = {
    selmer2Dim : int,                        (* `F_2`-dimension of `Sel^(2)(E / Q)`. *)
    twoTorsionDim : int,                     (* `F_2`-dimension of `E(Q)[2]`. *)
    rankUpper : int,                         (* Proven upper bound `selmer2Dim - twoTorsionDim`. *)
    coverings : binary_quartic list,         (* Locally soluble binary quartic 2-coverings. *)
    selmerElements : IntInf.int list,        (* Representative integers for `Sel^(phi)` or cubic-field norms. *)
    pointsFound : Rational.t Ell.point list, (* Non-torsion rational points discovered during descent. *)
    hasTwoTorsion : bool                     (* `true` when `E(Q)[2] <> 0`. *)
  }

  (* Outcome of 3-descent / 3-isogeny descent on `E / Q`. *)
  type three_descent_result = {
    selmer3Dim : int,                        (* `F_3`-dimension upper bound of `Sel^(3)(E / Q)`. *)
    threeTorsionDim : int,                   (* `F_3`-dimension of `E(Q)[3]`. *)
    rankUpper : int,                         (* Upper bound on Mordell-Weil rank from 3-descent. *)
    coverings : ternary_cubic list,          (* Locally soluble ternary cubic 3-coverings in `P^2`. *)
    hasThreeIsogeny : bool,                  (* `true` when `E` admits a rational 3-isogeny. *)
    pointsFound : Rational.t Ell.point list  (* Non-torsion rational points discovered from 3-coverings. *)
  }

  (* Outcome of 4-descent lifting locally soluble 2-coverings to quadric intersections in `P^3`. *)
  type four_descent_result = {
    selmer4Dim : int,                        (* `F_2`-dimension of `2 * Sel^(4)(E / Q)` image inside `Sel^(2)`. *)
    rankUpper : int,                         (* Refined Mordell-Weil rank upper bound after 4-descent. *)
    coverings : quadric_intersection list,   (* Locally soluble quadric-intersection 4-coverings in `P^3`. *)
    pointsFound : Rational.t Ell.point list, (* Non-torsion rational points lifted from 4-coverings. *)
    obstructedCount : int                    (* Number of 2-Selmer coverings obstructed at the 4-descent level. *)
  }

  (* Cassels-Tate skew-symmetric bilinear pairing matrix on 2-Selmer generators. *)
  type cassels_tate_result = {
    generators : IntInf.int list,            (* Basis representatives of the 2-Selmer / 2-isogeny Selmer group. *)
    matrix : IntMat.t,                       (* Skew-symmetric `F_2` pairing matrix (`0` = `+1`, `1` = `~1`). *)
    pairingRank : int,                       (* Even `F_2`-rank of the Cassels-Tate pairing matrix. *)
    sha2LowerDim : int,                      (* Proven lower bound on `dim_{F_2} Sha(E / Q)[2]`. *)
    adjustedRankUpper : int                  (* Rank upper bound sharpened by subtracting `pairingRank`. *)
  }

  (* Outcome of 8-descent rank and `Sha[4]` refinement. *)
  type eight_descent_result = {
    selmer8Bound : int,                      (* Upper bound on `dim_{F_2} (4 * Sel^(8)(E / Q)) / tors`. *)
    rankUpper : int,                         (* Refined rank upper bound after 8-descent. *)
    sha4LowerDim : int,                      (* Lower bound on `dim_{F_2} Sha(E / Q)[2]` / `2*Sha[4]`. *)
    proven : bool                            (* `true` when rank upper bound matches known lower bound. *)
  }

  (* Outcome of Mordell-Weil saturation. *)
  type saturation_result = {
    generators : Rational.t Ell.point list,  (* Saturated Mordell-Weil basis. *)
    index : IntInf.int,                      (* Enlargement index `[M_sat : M_orig]`. *)
    boundUsed : int,                         (* Largest prime tested during saturation. *)
    regulator : RealBall.t                   (* Neron-Tate regulator determinant of `generators`. *)
  }

  (* Outcome of integral or `S`-integral point enumeration via elliptic logarithms and LLL. *)
  type integral_points_result = {
    points : Rational.t Ell.point list,      (* Complete list of integral / `S`-integral affine points (both `+/- y`). *)
    generators : Rational.t Ell.point list,  (* Mordell-Weil basis used for linear forms in elliptic logarithms. *)
    coeffBound : IntInf.int,                 (* Final LLL-reduced linear-combination coefficient bound `N`. *)
    proven : bool                            (* `true` when generators are proved saturated and bound is certified. *)
  }

  (* Built-in or external LMFDB / Cremona curve descriptor. *)
  type lmfdb_entry = {
    label : string,                          (* Cremona or LMFDB curve label such as `"389a1"` or `"571a1"`. *)
    conductor : IntInf.int,                  (* Curve conductor `N`. *)
    model : Rational.t Ell.weierstrass,      (* Minimal Weierstrass model over `Q`. *)
    rank : int,                              (* Mordell-Weil rank `r`. *)
    generators : Rational.t Ell.point list,  (* Known Mordell-Weil generators. *)
    shaOrder : int                           (* Analytic / proven order of `Sha(E / Q)`. *)
  }

  (* Pure external LMFDB lookup hook mapping a curve label to an optional `lmfdb_entry`. *)
  type lmfdb_hook = string -> lmfdb_entry option

  (* ---- Small-characteristic finite fields (`H131`-`H132`) ---- *)

  (* `satohAgmOrder (f, w)` counts `#E(F_q)` via Mestre/Satoh canonical lift in char 2 and 3 (or SEA for `p >= 5`).

     Raises: `MathError.Error` with `Singular` if `w` defines a singular curve over `f`.

     Equivalents: Magma V2.30 H132 `Order`, `TraceOfFrobenius`, `Satoh`. *)
  val satohAgmOrder : FiniteField.field * FiniteField.elt Ell.weierstrass -> small_char_result

  (* `abelianGroupFF (f, w)` computes the exact group structure `E(F_q) ~= Z/n_1 x Z/n_2` and generators using the Weil pairing.

     Raises: `MathError.Error` with `Singular` if `w` is singular over `f`.

     Equivalents: Magma V2.30 H132 `AbelianGroup`. *)
  val abelianGroupFF : FiniteField.field * FiniteField.elt Ell.weierstrass -> group_ff_result

  (* `isogenyGraph (f, w, ell, maxNodes)` builds the `ell`-isogeny volcano / graph component of `w / f` up to `maxNodes` vertices.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Singular` on invalid prime `ell`, `maxNodes < 1`, or singular `w`.

     Equivalents: Magma V2.30 H132 `IsogenyGraph`. *)
  val isogenyGraph : FiniteField.field * FiniteField.elt Ell.weierstrass * int * int -> isogeny_graph_result

  (* ---- Higher descents and Cassels-Tate pairing (`H133`) ---- *)

  (* `evalBinaryQuartic (q, x, z)` evaluates homogeneous binary quartic `q` at `(x, z)`. *)
  val evalBinaryQuartic : binary_quartic * Rational.t * Rational.t -> Rational.t

  (* `evalTernaryCubic (c, x, y, z)` evaluates homogeneous plane ternary cubic `c` at `(x, y, z)`. *)
  val evalTernaryCubic : ternary_cubic * Rational.t * Rational.t * Rational.t -> Rational.t

  (* `isLocallySolubleQuartic q` decides whether `y^2 = q(x, z)` has points in `R` and `Q_p` for every prime `p`.

     Equivalents: Magma V2.30 H133 `IsLocallySolvable`. *)
  val isLocallySolubleQuartic : binary_quartic -> bool

  (* `twoIsogenyDescent e` runs exact 2-isogeny descent on `e / Q` when `E(Q)[2] <> 0`, returning `NONE` if `E(Q)[2] = 0`.

     Equivalents: Magma V2.30 H133 `TwoIsogenySelmerGroups`, `DescentInformation`. *)
  val twoIsogenyDescent : Ell.curve_q -> two_isogeny_result option

  (* `twoDescent e` performs general 2-descent on `e / Q`, returning 2-Selmer rank, binary quartic 2-coverings, and points.

     Equivalents: Magma V2.30 H133 `TwoDescent`, `TwoSelmerGroup`. *)
  val twoDescent : Ell.curve_q -> two_descent_result

  (* `threeDescent e` performs 3-isogeny / 3-descent on `e / Q`, returning 3-Selmer upper bound and ternary cubic 3-coverings.

     Equivalents: Magma V2.30 H133 `ThreeDescent`, `ThreeIsogenyDescent`, `ThreeSelmerGroup`. *)
  val threeDescent : Ell.curve_q -> three_descent_result

  (* `fourDescent e` lifts locally soluble 2-coverings of `e / Q` to quadric intersections in `P^3` and tests local solubility.

     Equivalents: Magma V2.30 H133 `FourDescent`. *)
  val fourDescent : Ell.curve_q -> four_descent_result

  (* `casselsTatePairing (e, d1, d2)` evaluates the local Hilbert-symbol Cassels-Tate pairing `<d1, d2>_CT` in `{~1, 1}` on two 2-Selmer classes.

     Raises: `MathError.Error` with `Domain` if `d1` or `d2` is zero or not locally soluble on `e`.

     Equivalents: Magma V2.30 H133 `CasselsTatePairing`. *)
  val casselsTatePairing : Ell.curve_q * IntInf.int * IntInf.int -> int

  (* `casselsTateMatrix e` computes the full Cassels-Tate pairing matrix on 2-Selmer generators of `e / Q`, detecting nontrivial `Sha[2]`.

     Equivalents: Magma V2.30 H133 `CasselsTatePairing`. *)
  val casselsTateMatrix : Ell.curve_q -> cassels_tate_result

  (* `eightDescent (bdg, e)` bounds the 8-Selmer rank and `Sha[4]` of `e / Q` within resource budget `bdg`.

     Equivalents: Magma V2.30 H133 `EightDescent`. *)
  val eightDescent : MathBudget.t * Ell.curve_q -> (eight_descent_result, int) MathError.decision

  (* ---- Mordell-Weil saturation, S-integral points, Heegner bridge, and lookup (`H133`) ---- *)

  (* `saturate (e, pts, maxPrime)` saturates independent points `pts` in `E(Q)` at all primes up to `maxPrime`.

     Raises: `MathError.Error` with `Domain` if `maxPrime < 2`.

     Equivalents: Magma V2.30 H133 `Saturation`. *)
  val saturate : Ell.curve_q * Rational.t Ell.point list * int -> saturation_result

  (* `integralPoints (bdg, e, gensOpt)` enumerates all integral points on `e / Q` using elliptic logarithms and LLL reduction.

     Equivalents: Magma V2.30 H133 `IntegralPoints`. *)
  val integralPoints :
      MathBudget.t * Ell.curve_q * Rational.t Ell.point list option
      -> (integral_points_result, Rational.t Ell.point list) MathError.decision

  (* `sIntegralPoints (bdg, e, primesS, gensOpt)` enumerates all `S`-integral points on `e / Q` with denominators supported on `primesS`.

     Raises: `MathError.Error` with `NotPrime` if any entry of `primesS` is not prime.

     Equivalents: Magma V2.30 H133 `SIntegralPoints`. *)
  val sIntegralPoints :
      MathBudget.t * Ell.curve_q * IntInf.int list * Rational.t Ell.point list option
      -> (integral_points_result, Rational.t Ell.point list) MathError.decision

  (* `heegnerPoint (prec, e)` computes a non-torsion Heegner point on analytic-rank-1 curve `e / Q` at `prec` bits, or `NONE`.

     Equivalents: Magma V2.30 H133 `HeegnerPoint`. *)
  val heegnerPoint : int * Ell.curve_q -> Rational.t Ell.point option

  (* `lookupCurve (hookOpt, label)` looks up curve `label` via `hookOpt` or the built-in Cremona/LMFDB table.

     Equivalents: Magma V2.30 H133 `EllipticCurve("label")`. *)
  val lookupCurve : lmfdb_hook option * string -> lmfdb_entry option
end
