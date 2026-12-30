(* Divisors `Div(F)` and differentials `Omega_F` of algebraic function fields:
   free abelian divisor group arithmetic, principal/zero/pole/different/
   canonical divisors, differentials, exact local residues via series expansion
   (satisfying the Residue Theorem), and the Cartier operator in char `p`.

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `Divisor`, `Degree`, `Support`, `Valuation`,
   `GCD`, `LCM`, `CanonicalDivisor`, `DifferentDivisor`, `Differential`,
   `Residue`, `Cartier`. *)
signature DIVISOR =
sig
  (* ---- Types ---- *)

  (* Element `sum n_P * P` of the free abelian divisor group `Div(F)`. *)
  type 'a divisor

  (* Algebraic differential `w = f * dx` in `Omega_F`. *)
  type 'a differential

  (* ---- Divisor construction and inspection ---- *)

  (* `zero f` returns the zero divisor of `f`. *)
  val zero : 'a AlgFunField.field -> 'a divisor

  (* `fromPlace p` returns the prime divisor `1 * p`. *)
  val fromPlace : 'a Places.place -> 'a divisor

  (* `fromList (f, terms)` constructs a canonical divisor by combining duplicate places and dropping zero coefficients. *)
  val fromList : 'a AlgFunField.field * ('a Places.place * int) list -> 'a divisor

  (* `toList d` returns the canonical sorted list of `(place, multiplicity)` pairs with nonzero multiplicity. *)
  val toList : 'a divisor -> ('a Places.place * int) list

  (* `field d` returns the parent algebraic function field of `d`. *)
  val field : 'a divisor -> 'a AlgFunField.field

  (* `support d` returns the sorted list of places appearing with nonzero coefficient in `d`.

     Equivalents: Magma V2.30 H46 `Support`. *)
  val support : 'a divisor -> 'a Places.place list

  (* `valuation (d, p)` returns the coefficient `v_P(d)` of place `p` in `d`.

     Equivalents: Magma V2.30 H46 `Valuation`. *)
  val valuation : 'a divisor * 'a Places.place -> int

  (* `degree d` returns `sum n_P * deg(P)` over the exact constant field.

     Equivalents: Magma V2.30 H46 `Degree`. *)
  val degree : 'a divisor -> int

  (* `degreeOverBase d` returns `sum n_P * deg_K(P)` over the defining base field `K`. *)
  val degreeOverBase : 'a divisor -> int

  (* `isZero d` returns `true` iff `d` has empty support. *)
  val isZero : 'a divisor -> bool

  (* `isEffective d` returns `true` iff `v_P(d) >= 0` for every place `P`.

     Equivalents: Magma V2.30 H46 `IsEffective`. *)
  val isEffective : 'a divisor -> bool

  (* `equal (d1, d2)` tests exact equality `d1 = d2`. *)
  val equal : 'a divisor * 'a divisor -> bool

  (* `compare (d1, d2)` returns a canonical total ordering on divisors. *)
  val compare : 'a divisor * 'a divisor -> order

  (* `leq (d1, d2)` returns `true` iff `v_P(d1) <= v_P(d2)` for every place `P`. *)
  val leq : 'a divisor * 'a divisor -> bool

  (* `toString d` formats `d` in concise ASCII notation. *)
  val toString : 'a divisor -> string

  (* ---- Divisor arithmetic ---- *)

  (* `add (d1, d2)` returns `d1 + d2`. *)
  val add : 'a divisor * 'a divisor -> 'a divisor

  (* `sub (d1, d2)` returns `d1 - d2`. *)
  val sub : 'a divisor * 'a divisor -> 'a divisor

  (* `neg d` returns `-d`. *)
  val neg : 'a divisor -> 'a divisor

  (* `scale (k, d)` returns `k * d`. *)
  val scale : int * 'a divisor -> 'a divisor

  (* `gcd (d1, d2)` returns the pointwise minimum divisor `sum min(v_P(d1), v_P(d2)) * P`.

     Equivalents: Magma V2.30 H46 `GCD`. *)
  val gcd : 'a divisor * 'a divisor -> 'a divisor

  (* `lcm (d1, d2)` returns the pointwise maximum divisor `sum max(v_P(d1), v_P(d2)) * P`.

     Equivalents: Magma V2.30 H46 `LCM`. *)
  val lcm : 'a divisor * 'a divisor -> 'a divisor

  (* `effectivePart d` returns the positive part `d_+ = sum max(v_P(d), 0) * P`.

     Equivalents: Magma V2.30 H46 `Numerator`. *)
  val effectivePart : 'a divisor -> 'a divisor

  (* `polePart d` returns the effective pole divisor `d_- = sum max(-v_P(d), 0) * P` satisfying `d = d_+ - d_-`.

     Equivalents: Magma V2.30 H46 `Denominator`. *)
  val polePart : 'a divisor -> 'a divisor

  (* `finitePart d` restricts `d` to finite places. *)
  val finitePart : 'a divisor -> 'a divisor

  (* `infinitePart d` restricts `d` to infinite places. *)
  val infinitePart : 'a divisor -> 'a divisor

  (* ---- Principal, different, and canonical divisors ---- *)

  (* `principalDivisor (f, a)` computes `div(a) = sum v_P(a) * P` for nonzero `a in F` (always of degree `0`).

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `Divisor(a)`. *)
  val principalDivisor : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor

  (* `zeroDivisor (f, a)` computes the effective zero divisor `div_0(a)` of nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `ZeroDivisor`. *)
  val zeroDivisor : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor

  (* `poleDivisor (f, a)` computes the effective pole divisor `div_oo(a)` of nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `PoleDivisor`. *)
  val poleDivisor : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor

  (* `differentDivisor f` computes the ramification different divisor `Diff(F / K(x))` from the finite and infinite maximal order differents.

     Equivalents: Magma V2.30 H46 `DifferentDivisor`. *)
  val differentDivisor : 'a AlgFunField.field -> 'a divisor

  (* `canonicalDivisor f` computes the canonical divisor `K_F = div(dx) = Diff(F / K(x)) - 2 * div_oo(x)` (of degree `2*g - 2`).

     Equivalents: Magma V2.30 H46 `CanonicalDivisor`. *)
  val canonicalDivisor : 'a AlgFunField.field -> 'a divisor

  (* `divisorFromIdeals (f, idlFin, idlInf)` constructs the divisor whose finite part comes from `idlFin` and infinite part from `idlInf`.

     Equivalents: Magma V2.30 H46 `Divisor(I, J)`. *)
  val divisorFromIdeals : 'a AlgFunField.field * 'a FunOrder.ideal * 'a FunOrder.ideal -> 'a divisor

  (* ---- Differentials `Omega_F`, residues, and Cartier operator ---- *)

  (* `differential (f, a)` constructs the differential `a * dx` in `Omega_F`.

     Equivalents: Magma V2.30 H46 `Differential`. *)
  val differential : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a differential

  (* `exactDifferential (f, a)` constructs the exact differential `da = (da/dx) * dx`.

     Raises: `MathError.Error` with `Unsupported` if `f` is inseparable over `K(x)`.

     Equivalents: Magma V2.30 H46 `Differential(a)`. *)
  val exactDifferential : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a differential

  (* `differentialFromPair (f, a, b)` constructs `a * db = (a * db/dx) * dx`.

     Raises: `MathError.Error` with `Unsupported` if `f` is inseparable over `K(x)`. *)
  val differentialFromPair : 'a AlgFunField.field * 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a differential

  (* `differentialField w` returns the parent function field of `w`. *)
  val differentialField : 'a differential -> 'a AlgFunField.field

  (* `differentialCoeff w` returns `a in F` such that `w = a * dx`. *)
  val differentialCoeff : 'a differential -> 'a AlgFunField.elt

  (* `differentialIsZero w` returns `true` iff `w = 0`. *)
  val differentialIsZero : 'a differential -> bool

  (* `differentialEqual (w1, w2)` tests exact equality `w1 = w2`. *)
  val differentialEqual : 'a differential * 'a differential -> bool

  (* `differentialAdd (w1, w2)` returns `w1 + w2`. *)
  val differentialAdd : 'a differential * 'a differential -> 'a differential

  (* `differentialSub (w1, w2)` returns `w1 - w2`. *)
  val differentialSub : 'a differential * 'a differential -> 'a differential

  (* `differentialNeg w` returns `-w`. *)
  val differentialNeg : 'a differential -> 'a differential

  (* `differentialScale (a, w)` returns `a * w` for `a in F`. *)
  val differentialScale : 'a AlgFunField.elt * 'a differential -> 'a differential

  (* `differentialRatio (w1, w2)` returns `a in F` such that `w1 = a * w2`.

     Raises: `MathError.Error` with `DivByZero` if `w2 = 0`. *)
  val differentialRatio : 'a differential * 'a differential -> 'a AlgFunField.elt

  (* `divisorOfDifferential w` computes `div(w) = div(a) + div(dx)` for nonzero `w = a * dx`.

     Raises: `MathError.Error` with `DivByZero` if `w = 0`.

     Equivalents: Magma V2.30 H46 `Divisor(w)`. *)
  val divisorOfDifferential : 'a differential -> 'a divisor

  (* `differentialValuation (w, p)` computes `v_P(w)` for nonzero `w`.

     Raises: `MathError.Error` with `DivByZero` if `w = 0`.

     Equivalents: Magma V2.30 H46 `Valuation(w, P)`. *)
  val differentialValuation : 'a differential * 'a Places.place -> int

  (* `residue (w, p)` computes the exact local residue `res_P(w) in kappa(P)` via local Laurent series expansion.

     Equivalents: Magma V2.30 H46 `Residue`. *)
  val residue : 'a differential * 'a Places.place -> 'a Places.res_elt

  (* `residueTrace (w, p)` computes `Tr_{kappa(P)/K}(res_P(w)) in K` (summing to `0` over all places by the Residue Theorem). *)
  val residueTrace : 'a differential * 'a Places.place -> 'a

  (* `cartier w` applies the Cartier operator `C(w)` in positive characteristic `p > 0` over a perfect finite constant field.

     Raises: `MathError.Error` with `Unsupported` if `char(K) = 0`, `F` is inseparable, or base field lacks Frobenius.

     Equivalents: Magma V2.30 H46 `Cartier`. *)
  val cartier : 'a differential -> 'a differential

  (* `cartierPower (w, r)` computes the `r`-fold Cartier iterate `C^r(w)` (`r >= 0`).

     Raises: `MathError.Error` with `Domain` if `r < 0` or `Unsupported` when `cartier` is unavailable.

     Equivalents: Magma V2.30 H46 `Cartier(w, r)`. *)
  val cartierPower : 'a differential * int -> 'a differential
end
