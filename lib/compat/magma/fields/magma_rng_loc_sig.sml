(* Magma V2.30 typed compatibility facades for p-Adic Rings and Extensions
   (`H49`), General Local Fields (`H50`), Series Rings over p-Adic Rings
   (`H57`), and Local Galois Representations (`H58`).

   Wraps `Padic`, `PadicPoly`, `PadicExt`, `LocalField`, `SlopeRing`, and
   `LocalGalRep` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H49` (`p-Adic Rings and Their Extensions`), `H50`
   (`General Local Fields`), `H57` (`Series Rings over p-Adic Rings`), `H58`
   (`Local Galois Representations`). *)

(* Magma V2.30 p-Adic Rings and Extensions compatibility facade (`H49`).

   Area: Mathematics

   Equivalents: Magma V2.30 H49 `pAdicField`, `UnramifiedExtension`,
   `TotallyRamifiedExtension`, `UniformizingElement`, `ResidueClassField`,
   `TeichmullerLift`, `FrobeniusImage`, `Norm`, `Trace`, `MinimalPolynomial`,
   `Roots`, `Factorization`, `HilbertSymbol`, `IsLocalNorm`. *)
signature MAGMA_RNG_LOC =
sig
  (* Precision mode (`PadicExt.prec_mode`). *)
  type prec_mode = PadicExt.prec_mode

  (* Local field tower handle (`PadicExt.ext`). *)
  type ext

  (* Local field element (`PadicExt.elt`). *)
  eqtype elt

  (* Local Artin symbol (`PadicExt.artin_symbol`). *)
  type artin_symbol = PadicExt.artin_symbol

  (* `pAdicField (p, prec)` constructs `Q_p` at fixed precision `prec`. *)
  val pAdicField : IntInf.int * int -> ext

  (* `pAdicFieldWithMode (p, mode)` constructs `Q_p` with explicit precision mode `mode`. *)
  val pAdicFieldWithMode : IntInf.int * prec_mode -> ext

  (* `pAdicBaseField p` constructs a raw `Padic.field` handle for `Q_p`. *)
  val pAdicBaseField : IntInf.int -> Padic.field

  (* `UnramifiedExtension (p, f, mode)` constructs the Conway unramified extension `Q_{p^f}`. *)
  val UnramifiedExtension : IntInf.int * int * prec_mode -> ext

  (* `UnramifiedExtensionFromPoly (p, poly, mode)` constructs an unramified extension from `poly`. *)
  val UnramifiedExtensionFromPoly : IntInf.int * IntPoly.t * prec_mode -> ext

  (* `TotallyRamifiedExtension (base, eisenPoly)` constructs an Eisenstein totally ramified extension. *)
  val TotallyRamifiedExtension : ext * IntPoly.t -> ext

  (* `TotallyRamifiedExtensionOver (base, eisenPoly)` constructs a totally ramified extension over `base`. *)
  val TotallyRamifiedExtensionOver : ext * elt PolyCtx.poly -> ext

  (* `Prime k` returns `p`. *)
  val Prime : ext -> IntInf.int

  (* `RamificationIndex k` returns `e`. *)
  val RamificationIndex : ext -> int

  (* `InertiaDegree k` returns `f`. *)
  val InertiaDegree : ext -> int

  (* `Degree k` returns `e * f`. *)
  val Degree : ext -> int

  (* `UniformizingElement k` returns `pi`. *)
  val UniformizingElement : ext -> elt

  (* `ResidueClassField k` returns `F_{p^f}`. *)
  val ResidueClassField : ext -> FiniteField.field

  (* `FromInt (k, n)` embeds `n` into `k`. *)
  val FromInt : ext * IntInf.int -> elt

  (* `FromRat (k, r)` embeds `r` into `k`. *)
  val FromRat : ext * Rational.t -> elt

  (* `Add (k, a, b)` returns `a + b`. *)
  val Add : ext * elt * elt -> elt

  (* `Sub (k, a, b)` returns `a - b`. *)
  val Sub : ext * elt * elt -> elt

  (* `Mul (k, a, b)` returns `a * b`. *)
  val Mul : ext * elt * elt -> elt

  (* `ExactQuotient (k, a, b)` returns `a / b`.

     Equivalents: Magma V2.30 `ExactQuotient`, `/` (`RngLoc`). *)
  val ExactQuotient : ext * elt * elt -> elt

  (* `Valuation x` returns `v_k(x)`. *)
  val Valuation : elt -> int

  (* `RelativePrecision x` returns significant uniformizer digits of `x`. *)
  val RelativePrecision : elt -> int

  (* `AbsolutePrecision x` returns `Valuation x + RelativePrecision x`. *)
  val AbsolutePrecision : elt -> int

  (* `ChangePrecision (k, x, newRelPrec)` adjusts relative precision of `x`. *)
  val ChangePrecision : ext * elt * int -> elt

  (* `TeichmullerLift (k, x)` returns the `(p^f - 1)`-st root of unity congruent to `x mod pi`. *)
  val TeichmullerLift : ext * elt -> elt

  (* `FrobeniusImage (k, x, m)` applies the `m`-th Frobenius power to `x`. *)
  val FrobeniusImage : ext * elt * int -> elt

  (* `Norm (k, x)` returns `N_{k/Q_p}(x)`. *)
  val Norm : ext * elt -> Padic.t

  (* `Trace (k, x)` returns `Tr_{k/Q_p}(x)`. *)
  val Trace : ext * elt -> Padic.t

  (* `MinimalPolynomial (k, x)` returns the minimal polynomial of `x` over `Q_p`. *)
  val MinimalPolynomial : ext * elt -> Padic.t PolyCtx.poly

  (* `CharacteristicPolynomial (k, x)` returns the characteristic polynomial of `x` over `Q_p`. *)
  val CharacteristicPolynomial : ext * elt -> Padic.t PolyCtx.poly

  (* `Roots (k, poly)` returns all roots of `poly` in `k` with multiplicities. *)
  val Roots : ext * elt PolyCtx.poly -> (elt * int) list

  (* `Factorization (k, poly)` factors `poly` over `k[x]`. *)
  val Factorization : ext * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list

  (* `NewtonPolygon (poly, p)` returns the `p`-adic Newton polygon slopes of `poly`. *)
  val NewtonPolygon : IntPoly.t * IntInf.int -> Rational.t list

  (* `HilbertSymbol (k, a, b)` returns `(a, b)_k in {~1, 1}`. *)
  val HilbertSymbol : ext * elt * elt -> int

  (* `IsLocalNorm (k, x)` tests whether `x in N_{k/Q_p}(k^x)`. *)
  val IsLocalNorm : ext * Padic.t -> bool

  (* `LocalConductor k` returns the conductor exponent `c` of `k^ab / Q_p`. *)
  val LocalConductor : ext -> int

  (* `LocalArtinSymbol (k, x)` evaluates the local Artin reciprocity symbol `theta_k(x)`. *)
  val LocalArtinSymbol : ext * Padic.t -> artin_symbol

  (* `PadicFields (p, deg)` enumerates all degree-`deg` extensions of `Q_p`. *)
  val PadicFields : IntInf.int * int -> PadicPoly.local_ext list

  (* `ValuationRingContext k` exposes `O_k` as a `RingCtx.euclidean_ctx`. *)
  val ValuationRingContext : ext -> elt RingCtx.euclidean_ctx
end

(* Magma V2.30 General Local Fields compatibility facade (`H50`).

   Area: Mathematics

   Equivalents: Magma V2.30 H50 `LocalField`, `Degree`, `RamificationDegree`,
   `InertiaDegree`, `Discriminant`, `Different`, `UniformizingElement`,
   `ResidueClassField`, `IntegralBasis`, `AutomorphismGroup`,
   `RamificationFiltration`, `Subfields`, `IsIsomorphic`, `Completion`. *)
signature MAGMA_RNG_LOC_A =
sig
  (* General local field handle (`LocalField.field`). *)
  type fld

  (* Local field element (`LocalField.elt`). *)
  eqtype elt

  (* Automorphism group descriptor (`LocalField.auto_group`). *)
  type auto_group = LocalField.auto_group

  (* Ramification filtration descriptor (`LocalField.ram_filtration`). *)
  type ram_filtration = LocalField.ram_filtration

  (* Subfield descriptor (`LocalField.subfield_info`). *)
  type subfield_info = LocalField.subfield_info

  (* Completion descriptor (`LocalField.completion_info`). *)
  type completion_info = LocalField.completion_info

  (* `LocalField (p, poly, mode)` constructs `Q_p[x]/(poly)` from an integer polynomial. *)
  val LocalField : IntInf.int * IntPoly.t * PadicExt.prec_mode -> fld

  (* `LocalFieldRat (p, poly, mode)` constructs `Q_p[x]/(poly)` from a rational polynomial. *)
  val LocalFieldRat : IntInf.int * RatPoly.t * PadicExt.prec_mode -> fld

  (* `LocalFieldPadic (qp, poly, mode)` constructs `Q_p[x]/(poly)` from a `Q_p`-polynomial. *)
  val LocalFieldPadic : Padic.field * Padic.t PolyCtx.poly * PadicExt.prec_mode -> fld

  (* `LocalFieldFromTower ext` wraps a `PadicExt.ext` as a `LocalField.field`. *)
  val LocalFieldFromTower : PadicExt.ext -> fld

  (* `Prime k` returns `p`. *)
  val Prime : fld -> IntInf.int

  (* `Degree k` returns `[k : Q_p]`. *)
  val Degree : fld -> int

  (* `RamificationDegree k` returns `e`. *)
  val RamificationDegree : fld -> int

  (* `InertiaDegree k` returns `f`. *)
  val InertiaDegree : fld -> int

  (* `Discriminant k` returns `v_p(Disc(k / Q_p))`. *)
  val Discriminant : fld -> int

  (* `Different k` returns `v_k(D_{k / Q_p})`. *)
  val Different : fld -> int

  (* `DefiningPolynomial k` returns the defining polynomial of `k` over `Q_p`. *)
  val DefiningPolynomial : fld -> RatPoly.t

  (* `ResidueClassField k` returns `F_{p^f}`. *)
  val ResidueClassField : fld -> FiniteField.field

  (* `UniformizingElement k` returns the canonical uniformizer `pi`. *)
  val UniformizingElement : fld -> elt

  (* `IntegralBasis k` returns a `Z_p`-basis of `O_k`. *)
  val IntegralBasis : fld -> RatPoly.t vector

  (* `Valuation x` returns `v_k(x)`. *)
  val Valuation : elt -> int

  (* `Norm (k, x)` returns `N_{k / Q_p}(x)`. *)
  val Norm : fld * elt -> Padic.t

  (* `Trace (k, x)` returns `Tr_{k / Q_p}(x)`. *)
  val Trace : fld * elt -> Padic.t

  (* `MinimalPolynomial (k, x)` returns the minimal polynomial of `x` over `Q_p`. *)
  val MinimalPolynomial : fld * elt -> Padic.t PolyCtx.poly

  (* `AutomorphismGroup k` computes `Aut(k / Q_p)`. *)
  val AutomorphismGroup : fld -> auto_group

  (* `RamificationFiltration k` computes the lower and upper ramification filtrations of `k`. *)
  val RamificationFiltration : fld -> ram_filtration

  (* `HerbrandPhi (k, u)` evaluates Herbrand's function `phi(u)`. *)
  val HerbrandPhi : fld * Rational.t -> Rational.t

  (* `HerbrandPsi (k, v)` evaluates inverse Herbrand function `psi(v)`. *)
  val HerbrandPsi : fld * Rational.t -> Rational.t

  (* `UpperRamificationSubgroup (k, v)` returns the 0-based indices of `G^v`. *)
  val UpperRamificationSubgroup : fld * Rational.t -> int list

  (* `Subfields k` computes all intermediate subfields `Q_p <= M <= k`. *)
  val Subfields : fld -> subfield_info list

  (* `IsIsomorphic (k1, k2)` returns `(true, SOME iso)` if `k1` and `k2` are `Q_p`-isomorphic, else `(false, NONE)`. *)
  val IsIsomorphic : fld * fld -> bool * (elt, elt) MathMap.iso option

  (* `Completion (poly, p, mode)` computes all local completions of `Q[x]/(poly)` at prime `p`. *)
  val Completion : IntPoly.t * IntInf.int * PadicExt.prec_mode -> completion_info list
end

(* Magma V2.30 Series Rings over p-Adic Rings compatibility facade (`H57`).

   Area: Mathematics

   Equivalents: Magma V2.30 H57 `SlopeRing`, `Valuation`, `WeierstrassDegree`,
   `NewtonPolygon`, `WeierstrassPreparation`, `WeierstrassDivision`,
   `Factorization`, `Roots`. *)
signature MAGMA_RNG_SLOPE =
sig
  (* Slope ring handle (`SlopeRing.ring`). *)
  type ring

  (* Series element (`SlopeRing.elt`). *)
  eqtype elt

  (* Weierstrass preparation result (`SlopeRing.weierstrass_prep`). *)
  type weierstrass_prep = SlopeRing.weierstrass_prep

  (* Weierstrass division result (`SlopeRing.weierstrass_div`). *)
  type weierstrass_div = SlopeRing.weierstrass_div

  (* Slope factorization result (`SlopeRing.slope_factor`). *)
  type slope_factor = SlopeRing.slope_factor

  (* `SlopeRing (p, slope, prec)` constructs `S^slope` over `Q_p`. *)
  val SlopeRing : IntInf.int * Rational.t * int -> ring

  (* `Prime r` returns `p`. *)
  val Prime : ring -> IntInf.int

  (* `Slope r` returns the disc slope `nu`. *)
  val Slope : ring -> Rational.t

  (* `FromIntPoly (r, poly, relPrec)` embeds `poly in Z[x]` into `r`. *)
  val FromIntPoly : ring * IntPoly.t * int -> elt

  (* `FromRatPoly (r, poly, relPrec)` embeds `poly in Q[x]` into `r`. *)
  val FromRatPoly : ring * RatPoly.t * int -> elt

  (* `FromPadicPoly (r, poly, absPrec)` embeds `poly in Q_p[x]` into `r`. *)
  val FromPadicPoly : ring * Padic.t PolyCtx.poly * Rational.t -> elt

  (* `Valuation (r, f)` returns `SOME (v_nu(f))` or `NONE`. *)
  val Valuation : ring * elt -> Rational.t option

  (* `WeierstrassDegree (r, f)` returns the Weierstrass degree of `f`. *)
  val WeierstrassDegree : ring * elt -> int

  (* `IsUnit (r, f)` tests invertibility of `f` in `r`. *)
  val IsUnit : ring * elt -> bool

  (* `Add (r, a, b)` returns `a + b`. *)
  val Add : ring * elt * elt -> elt

  (* `Mul (r, a, b)` returns `a * b`. *)
  val Mul : ring * elt * elt -> elt

  (* `Evaluate (r, f, x)` evaluates `f(x)` for `v_p(x) >= Slope r`. *)
  val Evaluate : ring * elt * Padic.t -> Padic.t

  (* `NewtonPolygon (r, f)` returns the `p`-adic Newton polygon of `f`. *)
  val NewtonPolygon : ring * elt -> NewtonPoly.polygon

  (* `SlopesInDisc (r, f)` returns all Newton slopes `<= ~nu` with multiplicities. *)
  val SlopesInDisc : ring * elt -> (Rational.t * int) list

  (* `WeierstrassPreparation (r, f)` factors `f = unit * distPoly`. *)
  val WeierstrassPreparation : ring * elt -> weierstrass_prep

  (* `WeierstrassDivision (r, g, f)` computes `{quot, rem}` with `g = quot * f + rem`. *)
  val WeierstrassDivision : ring * elt * elt -> weierstrass_div

  (* `Factorization (r, f)` computes the Hensel factorization of `f` in `r`. *)
  val Factorization : ring * elt -> slope_factor

  (* `Roots (r, f)` returns all `Q_p`-roots of `f` in the convergence disc. *)
  val Roots : ring * elt -> Padic.t list

  (* `RingContext r` exposes `r` as a `RingCtx.ring_ctx`. *)
  val RingContext : ring -> elt RingCtx.ring_ctx
end

(* Magma V2.30 Local Galois Representations compatibility facade (`H58`).

   Area: Mathematics

   Equivalents: Magma V2.30 H58 `GaloisRepresentation`, `UnramifiedCharacter`,
   `PrincipalSeries`, `SP`, `DirectSum`, `TensorProduct`, `Dual`,
   `Determinant`, `Semisimplification`, `InertiaInvariants`,
   `ConductorExponent`, `EulerFactor`, `EpsilonFactor`, `RootNumber`. *)
signature MAGMA_GAL_REP =
sig
  (* Local Weil-Deligne representation (`LocalGalRep.rep`). *)
  type rep

  (* Inertia invariants record (`LocalGalRep.inertia_invariants`). *)
  type inertia_invariants = LocalGalRep.inertia_invariants

  (* `TrivialRepresentation p` constructs the 1-dimensional trivial representation of `W_{Q_p}`. *)
  val TrivialRepresentation : IntInf.int -> rep

  (* `UnramifiedCharacter (p, frobVal)` constructs the unramified 1D character `Frob_p^-1 |-> frobVal`. *)
  val UnramifiedCharacter : IntInf.int * ComplexBall.t -> rep

  (* `CyclotomicCharacter (p, k)` constructs `|.|_p^k`. *)
  val CyclotomicCharacter : IntInf.int * int -> rep

  (* `TameCharacter (p, frobVal, orderM, expK)` constructs a tame 1D character. *)
  val TameCharacter : IntInf.int * ComplexBall.t * int * int -> rep

  (* `LocalCharacter (p, frobVal, znGroup, unitChar)` constructs a smooth 1D character of `Q_p^*`. *)
  val LocalCharacter : IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -> rep

  (* `FromDirichletCharAtPrime (p, znGroup, dirChar)` constructs the local component `chi_p`. *)
  val FromDirichletCharAtPrime : IntInf.int * ZnStar.group * ZnStar.dchar -> rep

  (* `PrincipalSeries (chi1, chi2)` constructs `chi1 (+) chi2`. *)
  val PrincipalSeries : rep * rep -> rep

  (* `SP (p, n)` constructs the `n`-dimensional Steinberg representation `Sp(n)`. *)
  val SP : IntInf.int * int -> rep

  (* `SpecialRepresentation (n, baseRep)` constructs `Sp(n) (x) baseRep`. *)
  val SpecialRepresentation : int * rep -> rep

  (* `InducedQuadraticUnramified (quadField, frobVal)` constructs `Ind_{E/Q_p}(chi)` for unramified `chi`. *)
  val InducedQuadraticUnramified : LocalField.field * ComplexBall.t -> rep

  (* `InducedQuadraticTame spec` constructs `Ind_{E/Q_p}(chi)` for tame `chi`. *)
  val InducedQuadraticTame : {quadField : LocalField.field, frobVal : ComplexBall.t, orderM : int, expK : int} -> rep

  (* `FromLocalFieldRegular lf` constructs `C[Gal(lf / Q_p)]`. *)
  val FromLocalFieldRegular : LocalField.field -> rep

  (* `DirectSum (r1, r2)` returns `r1 (+) r2`. *)
  val DirectSum : rep * rep -> rep

  (* `TensorProduct (r1, r2)` returns `r1 (x) r2`. *)
  val TensorProduct : rep * rep -> rep

  (* `Dual r` returns `r^v`. *)
  val Dual : rep -> rep

  (* `Twist (r, chi)` returns `r (x) chi`. *)
  val Twist : rep * rep -> rep

  (* `Determinant r` returns `det(r)`. *)
  val Determinant : rep -> rep

  (* `Semisimplification r` returns the Frobenius semisimplification of `r`. *)
  val Semisimplification : rep -> rep

  (* `Degree r` returns `dim(r)`. *)
  val Degree : rep -> int

  (* `IsUnramified r` tests `ConductorExponent r = 0`. *)
  val IsUnramified : rep -> bool

  (* `IsTamelyRamified r` tests `SwanConductor r = 0`. *)
  val IsTamelyRamified : rep -> bool

  (* `IsSemisimple r` tests whether geometric Frobenius acts semisimply. *)
  val IsSemisimple : rep -> bool

  (* `InertiaInvariants prec r` computes `V^I`, `V^{I, N=0}`, and Frobenius eigenvalues. *)
  val InertiaInvariants : int -> rep -> inertia_invariants

  (* `ConductorExponent r` returns the exact Artin conductor exponent `a(r)`. *)
  val ConductorExponent : rep -> int

  (* `SwanConductor r` returns the exact Swan conductor exponent `sw(r)`. *)
  val SwanConductor : rep -> int

  (* `EulerFactor prec r` computes `P_p(T)` at `prec` bits. *)
  val EulerFactor : int -> rep -> ComplexBall.t PolyCtx.poly

  (* `EulerFactorRational r` returns `SOME P_p(T)` if rational, else `NONE`. *)
  val EulerFactorRational : rep -> RatPoly.t option

  (* `EpsilonFactor prec r` computes Deligne's local constant `epsilon(r, psi_p, dx)`. *)
  val EpsilonFactor : int -> rep -> ComplexBall.t

  (* `RootNumber prec r` computes the normalized local root number `w(r)`. *)
  val RootNumber : int -> rep -> ComplexBall.t
end
