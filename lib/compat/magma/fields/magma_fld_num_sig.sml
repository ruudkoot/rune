(* Magma V2.30 typed compatibility facades for Number Fields (`H36`),
   Quadratic Fields (`H37`), and Cyclotomic Fields (`H38`).

   Wraps `Nf`, `Rnf`, `NfExt`, `QuadField`, and `CycField` with exact Magma
   V2.30 intrinsic names and tuple returns.

   Area: Mathematics

   Equivalents: Magma V2.30 `H36` (`Number Fields`), `H37` (`Quadratic Fields`),
   `H38` (`Cyclotomic Fields`). *)

(* Magma V2.30 Number Fields compatibility facade (`H36`).

   Area: Mathematics

   Equivalents: Magma V2.30 H36 `NumberField`, `Degree`, `Signature`,
   `Discriminant`, `DefiningPolynomial`, `IntegralBasis`, `Embeddings`,
   `Automorphisms`, `IsSubfield`, `IsIsomorphic`, `Compositum`,
   `SplittingField`, `Subfields`, `RelativeField`, `Norm`, `Trace`,
   `MinimalPolynomial`, `Roots`, `Factorization`, `RootsOfUnity`,
   `OptimizedRepresentation`. *)
signature MAGMA_FLD_NUM =
sig
  (* Number field handle (`Nf.t`, refined via `where type`). *)
  type fld

  (* Number field element (`Nf.elt`, refined via `where type`). *)
  eqtype elt

  (* Compositum descriptor matching `NfExt.compositum_entry`. *)
  type compositum_entry = NfExt.compositum_entry

  (* Relative number field tower matching `NfExt.relative_tower`. *)
  type relative_tower = NfExt.relative_tower

  (* `NumberField poly` constructs the number field `Q[x]/(poly)` at default precision `128`.

     Raises: `MathError.Error` with `NotIrreducible` if `poly` is reducible over `Q`. *)
  val NumberField : IntPoly.t -> fld

  (* `NumberFieldWithPrec (poly, prec)` constructs `Q[x]/(poly)` at `prec` bits of complex precision. *)
  val NumberFieldWithPrec : IntPoly.t * int -> fld

  (* `Degree k` returns `[k : Q]`. *)
  val Degree : fld -> int

  (* `Signature k` returns `(r1, r2)` counting real and complex conjugate pairs of embeddings. *)
  val Signature : fld -> int * int

  (* `Discriminant k` returns the field discriminant `disc(O_k)`. *)
  val Discriminant : fld -> IntInf.int

  (* `DefiningPolynomial k` returns the defining polynomial `T(x) in Z[x]` of `k`. *)
  val DefiningPolynomial : fld -> IntPoly.t

  (* `IntegralBasis k` returns the integral basis of `O_k` as polynomials in `Q[x]`. *)
  val IntegralBasis : fld -> RatPoly.t vector

  (* `Generator k` returns the primitive element `theta = x mod T(x)` in `k`. *)
  val Generator : fld -> elt

  (* `FromPoly (k, p)` converts rational polynomial `p(theta)` into an element of `k`. *)
  val FromPoly : fld * RatPoly.t -> elt

  (* `ToPoly (k, x)` expresses `x in k` as a polynomial in `theta`. *)
  val ToPoly : fld * elt -> RatPoly.t

  (* `Add (k, a, b)` returns `a + b` in `k`. *)
  val Add : fld * elt * elt -> elt

  (* `Sub (k, a, b)` returns `a - b` in `k`. *)
  val Sub : fld * elt * elt -> elt

  (* `Mul (k, a, b)` returns `a * b` in `k`. *)
  val Mul : fld * elt * elt -> elt

  (* `ExactQuotient (k, a, b)` returns `a / b` in `k`.

     Equivalents: Magma V2.30 `ExactQuotient`, `/` (`FldNum`). *)
  val ExactQuotient : fld * elt * elt -> elt

  (* `Pow (k, a, e)` returns `a^e` in `k`. *)
  val Pow : fld * elt * IntInf.int -> elt

  (* `Norm (k, a)` computes the absolute field norm `N_{k/Q}(a)`. *)
  val Norm : fld * elt -> Rational.t

  (* `Trace (k, a)` computes the absolute field trace `Tr_{k/Q}(a)`. *)
  val Trace : fld * elt -> Rational.t

  (* `Conjugates prec (k, a)` returns the `r1 + r2` complex embeddings of `a` at `prec` bits. *)
  val Conjugates : int -> fld * elt -> ComplexBall.t vector

  (* `RootsOfUnity k` returns `(w, zeta)` giving the torsion unit group of `k`. *)
  val RootsOfUnity : fld -> int * elt

  (* `Roots (k, poly)` computes all roots of `poly in k[y]` lying in `k`. *)
  val Roots : fld * elt PolyCtx.poly -> elt list

  (* `Factorization (k, poly)` factors `poly in k[y]` into `(leadCoeff, [(irred, mult)])`. *)
  val Factorization : fld * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list

  (* `Embeddings (k1, k2)` returns all field embeddings `k1 -> k2` as `MathMap.hom` values. *)
  val Embeddings : fld * fld -> (elt, elt) MathMap.hom list

  (* `Automorphisms k` returns all Q-automorphisms of `k` as `MathMap.iso` values. *)
  val Automorphisms : fld -> (elt, elt) MathMap.iso list

  (* `IsSubfield (k1, k2)` returns `(true, SOME emb)` if `k1` embeds into `k2`, else `(false, NONE)`. *)
  val IsSubfield : fld * fld -> bool * (elt, elt) MathMap.hom option

  (* `IsIsomorphic (k1, k2)` returns `(true, SOME iso)` if `k1` and `k2` are Q-isomorphic, else `(false, NONE)`. *)
  val IsIsomorphic : fld * fld -> bool * (elt, elt) MathMap.iso option

  (* `Compositum (k1, k2)` returns all irreducible composita of `k1` and `k2` with embeddings. *)
  val Compositum : fld * fld -> compositum_entry list

  (* `SplittingField poly` returns a defining polynomial for the splitting field of `poly` over `Q`. *)
  val SplittingField : IntPoly.t -> IntPoly.t

  (* `Subfields k` returns all subfields `(definingPoly, embedding)` of `k`. *)
  val Subfields : fld -> (IntPoly.t * RatPoly.t) list

  (* `RelativeField (base, relPoly)` constructs the relative tower `L = base[y]/(relPoly)`. *)
  val RelativeField : fld * elt PolyCtx.poly -> relative_tower

  (* `OptimizedRepresentation poly` computes a reduced defining polynomial and reverse map via `Nf.polRedBest`. *)
  val OptimizedRepresentation : IntPoly.t -> IntPoly.t * RatPoly.t

  (* `FieldContext k` exposes `k` as a `RingCtx.field_ctx`. *)
  val FieldContext : fld -> elt RingCtx.field_ctx
end

(* Magma V2.30 Quadratic Fields compatibility facade (`H37`).

   Area: Mathematics

   Equivalents: Magma V2.30 H37 `QuadraticField`, `FundamentalDiscriminant`,
   `DefiningPolynomial`, `FundamentalUnit`, `UnitNorm`, `Regulator`,
   `ClassGroup`, `ClassNumber`, `ContinuedFraction`, `NormEquation`,
   `HilbertClassField`, `RayClassField`. *)
signature MAGMA_FLD_QUAD =
sig
  (* Quadratic integer element (`QuadField.quad_elt`). *)
  eqtype quad_elt

  (* Periodic continued fraction record (`NfExt.quad_cf`). *)
  type quad_cf = NfExt.quad_cf

  (* Fundamental unit descriptor (`NfExt.quad_fund_unit`). *)
  type quad_fund_unit = NfExt.quad_fund_unit

  (* Quadratic class-unit record (`QuadField.class_unit`). *)
  type class_unit = QuadField.class_unit

  (* `QuadraticField d` initializes the quadratic number field `Q(sqrt(d))` as an `Nf.t`. *)
  val QuadraticField : IntInf.int -> Nf.t

  (* `FundamentalDiscriminant x` returns the fundamental discriminant of `Q(sqrt(x))`. *)
  val FundamentalDiscriminant : Rational.t -> IntInf.int

  (* `DefiningPolynomial d` returns the canonical quadratic polynomial of discriminant `d`. *)
  val DefiningPolynomial : IntInf.int -> IntPoly.t

  (* `Generator d` returns the canonical quadratic integer generator `w_d`. *)
  val Generator : IntInf.int -> quad_elt

  (* `FundamentalUnit d` returns the fundamental unit descriptor for real quadratic discriminant `d > 0`. *)
  val FundamentalUnit : IntInf.int -> quad_fund_unit

  (* `UnitNorm d` returns the norm `N(epsilon)` in `{~1, 1}` of the fundamental unit for `d > 0`. *)
  val UnitNorm : IntInf.int -> int

  (* `Regulator prec d` computes the regulator `ln(epsilon)` at `prec` bits for `d > 0`. *)
  val Regulator : int -> IntInf.int -> RealBall.t

  (* `ClassGroup prec d` computes the class group, generators, and regulator for discriminant `d`. *)
  val ClassGroup : int -> IntInf.int -> class_unit

  (* `ClassNumber prec d` returns the class number `h(d)`. *)
  val ClassNumber : int -> IntInf.int -> IntInf.int

  (* `ContinuedFraction d` computes the exact periodic continued fraction of `w_d` for `d > 0`. *)
  val ContinuedFraction : IntInf.int -> quad_cf

  (* `NormEquation (d, m)` finds all integral solutions (up to units) to `N(alpha) = m` for fundamental discriminant `d`. *)
  val NormEquation : IntInf.int * IntInf.int -> {field : Nf.t, solutions : Nf.elt list}

  (* `HilbertClassField d` returns a defining polynomial over `Q` of the Hilbert class field of `Q(sqrt(d))`. *)
  val HilbertClassField : IntInf.int -> IntPoly.t

  (* `RayClassField (d, conductor)` returns a defining polynomial of the ray class field modulo `conductor`. *)
  val RayClassField : IntInf.int * IntInf.int -> IntPoly.t
end

(* Magma V2.30 Cyclotomic Fields compatibility facade (`H38`).

   Area: Mathematics

   Equivalents: Magma V2.30 H38 `CyclotomicField`, `CyclotomicOrder`,
   `Conductor`, `Degree`, `CyclotomicPolynomial`, `RootOfUnity`,
   `ComplexConjugate`, `Automorphisms`, `IsReal`, `RealSubfield`, `Norm`,
   `Trace`, `MinimalPolynomial`, `CharacteristicPolynomial`, `Embed`. *)
signature MAGMA_FLD_CYC =
sig
  (* Cyclotomic field handle (`CycField.field`, refined via `where type`). *)
  type fld

  (* Cyclotomic field element (`CycField.elt`, refined via `where type`). *)
  eqtype elt

  (* Maximal totally real subfield descriptor (`CycField.real_subfield`). *)
  type real_subfield = CycField.real_subfield

  (* `CyclotomicField m` constructs `Q(zeta_m)` for `m >= 1`. *)
  val CyclotomicField : int -> fld

  (* `CyclotomicOrder cf` returns `m`. *)
  val CyclotomicOrder : fld -> int

  (* `Conductor cf` returns the canonical conductor of `cf`. *)
  val Conductor : fld -> int

  (* `Degree cf` returns `phi(m)`. *)
  val Degree : fld -> int

  (* `CyclotomicPolynomial cf` returns `Phi_m(x)`. *)
  val CyclotomicPolynomial : fld -> IntPoly.t

  (* `RootOfUnity cf` returns `zeta_m`. *)
  val RootOfUnity : fld -> elt

  (* `RootOfUnityPower (cf, k)` returns `zeta_m^k`. *)
  val RootOfUnityPower : fld * int -> elt

  (* `FromRat (cf, q)` embeds rational `q` into `cf`. *)
  val FromRat : fld * Rational.t -> elt

  (* `FromPoly (cf, p)` constructs `p(zeta_m)` in `cf`. *)
  val FromPoly : fld * RatPoly.t -> elt

  (* `FromSparse (cf, terms)` constructs `sum c_k * zeta_m^k`. *)
  val FromSparse : fld * (int * Rational.t) list -> elt

  (* `Add (cf, a, b)` returns `a + b`. *)
  val Add : fld * elt * elt -> elt

  (* `Sub (cf, a, b)` returns `a - b`. *)
  val Sub : fld * elt * elt -> elt

  (* `Mul (cf, a, b)` returns `a * b`. *)
  val Mul : fld * elt * elt -> elt

  (* `ExactQuotient (cf, a, b)` returns `a / b`.

     Equivalents: Magma V2.30 `ExactQuotient`, `/` (`FldCyc`). *)
  val ExactQuotient : fld * elt * elt -> elt

  (* `Pow (cf, a, e)` returns `a^e`. *)
  val Pow : fld * elt * IntInf.int -> elt

  (* `ComplexConjugate (cf, a)` applies `zeta_m |-> zeta_m^-1`. *)
  val ComplexConjugate : fld * elt -> elt

  (* `Automorphism (cf, k)` returns `sigma_k : zeta_m |-> zeta_m^k` as a `MathMap.hom`. *)
  val Automorphism : fld * int -> (elt, elt) MathMap.hom

  (* `Automorphisms cf` returns all Galois automorphisms of `cf`. *)
  val Automorphisms : fld -> (elt, elt) MathMap.hom list

  (* `IsReal (cf, a)` tests whether `a` equals its complex conjugate. *)
  val IsReal : fld * elt -> bool

  (* `IsRational (cf, a)` tests whether `a` lies in `Q`. *)
  val IsRational : fld * elt -> bool

  (* `ElementConductor (cf, a)` returns the minimal conductor `m'` with `a in Q(zeta_{m'})`. *)
  val ElementConductor : fld * elt -> int

  (* `MinimizeConductor (cf, a)` lowers `a` into its minimal cyclotomic field. *)
  val MinimizeConductor : fld * elt -> fld * elt

  (* `Norm (cf, a)` returns `N_{Q(zeta_m)/Q}(a)`. *)
  val Norm : fld * elt -> Rational.t

  (* `Trace (cf, a)` returns `Tr_{Q(zeta_m)/Q}(a)`. *)
  val Trace : fld * elt -> Rational.t

  (* `MinimalPolynomial (cf, a)` returns the monic minimal polynomial of `a` over `Q`. *)
  val MinimalPolynomial : fld * elt -> RatPoly.t

  (* `CharacteristicPolynomial (cf, a)` returns the characteristic polynomial of `a` over `Q`. *)
  val CharacteristicPolynomial : fld * elt -> RatPoly.t

  (* `RealSubfield cf` returns the maximal totally real subfield `Q(zeta_m + zeta_m^-1)`. *)
  val RealSubfield : fld -> real_subfield

  (* `Embed (src, dst)` builds the canonical field embedding `src -> dst`. *)
  val Embed : fld * fld -> (elt, elt) MathMap.hom

  (* `Conjugates prec (cf, a)` returns all complex embeddings `(k, sigma_k(a))` at `prec` bits. *)
  val Conjugates : int -> fld * elt -> (int * ComplexBall.t) list

  (* `NumberField cf` converts `cf` to an `Nf.t` with explicit isomorphism. *)
  val NumberField : fld -> {nf : Nf.t, iso : (elt, Nf.elt) MathMap.iso}

  (* `FieldContext cf` exposes `cf` as a `RingCtx.field_ctx`. *)
  val FieldContext : fld -> elt RingCtx.field_ctx
end
