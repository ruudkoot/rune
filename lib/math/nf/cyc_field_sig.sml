(* Dedicated cyclotomic number fields `Q(zeta_m)` with dense and sparse
   arithmetic, conductor minimization, complex conjugation, Galois automorphisms,
   certified complex embeddings, real subfields, and `Nf` / `RingCtx` bridges.

   Implements exact arithmetic modulo the `m`-th cyclotomic polynomial
   `Phi_m(x)` (`SpecialPoly.cyclo m`), exact minimal conductor computation via
   Galois fixed-field subgroups of `(Z/mZ)^*`, canonical embeddings
   `Q(zeta_m) -> Q(zeta_{m*n})`, maximal totally real subfields
   `Q(zeta_m + zeta_m^-1)`, and certified `ComplexBall` evaluations via
   `RealElem.sinCosPi`.

   Area: Mathematics

   Equivalents: Magma V2.30 H38 `CyclotomicField`, `Conductor`,
   `ComplexConjugate`, `Automorphisms`, `RealSubfield`, `IsReal`, `Norm`,
   `Trace`, `MinimalPolynomial`; GAP `CF`, `E`, `Conductor`, `GaloisCyc`,
   `ComplexConjugate`; PARI/GP `polcyclo`. *)
signature CYC_FIELD =
sig
  (* ---- Types ---- *)

  (* Handle for a cyclotomic field `Q(zeta_m)` with defining polynomial `Phi_m(x)`. *)
  type field

  (* Exact element of `Q(zeta_m)` stored reduced modulo `Phi_m(x)`. *)
  eqtype elt

  (* Maximal totally real subfield `Q(zeta_m + zeta_m^-1)` with embedding into `Q(zeta_m)`. *)
  type real_subfield = {
    poly : IntPoly.t,                (* Monic irreducible defining polynomial of `zeta_m + zeta_m^-1`. *)
    nf : Nf.t,                       (* Number field handle for `Q(zeta_m + zeta_m^-1)`. *)
    generator : elt,                 (* Image `zeta_m + zeta_m^-1` in `Q(zeta_m)`. *)
    embed : (Nf.elt, elt) MathMap.hom (* Canonical field embedding `Q(zeta_m)^+ -> Q(zeta_m)`. *)
  }

  (* ---- Field construction and inspection ---- *)

  (* `init m` constructs the cyclotomic field `Q(zeta_m)` for `m >= 1`.

     Raises: `MathError.Error` with `Domain` if `m < 1`.

     Equivalents: Magma V2.30 H38 `CyclotomicField`; GAP `CF`. *)
  val init : int -> field

  (* `order cf` returns the cyclotomic order `m` of `cf = Q(zeta_m)`.

     Equivalents: Magma V2.30 H38 `CyclotomicOrder`. *)
  val order : field -> int

  (* `fieldConductor cf` returns the canonical conductor of `cf` (`m div 2` when `m mod 4 = 2`, else `m`).

     Equivalents: Magma V2.30 H38 `Conductor`; GAP `Conductor`. *)
  val fieldConductor : field -> int

  (* `degree cf` returns `[Q(zeta_m) : Q] = phi(m)`. *)
  val degree : field -> int

  (* `cycloPoly cf` returns the defining cyclotomic polynomial `Phi_m(x)` in `Z[x]`.

     Equivalents: PARI/GP `polcyclo`. *)
  val cycloPoly : field -> IntPoly.t

  (* ---- Element construction, conversions, and predicates ---- *)

  (* `zero cf` returns `0` in `cf`. *)
  val zero : field -> elt

  (* `one cf` returns `1` in `cf`. *)
  val one : field -> elt

  (* `zeta cf` returns the canonical primitive `m`-th root of unity `zeta_m = exp(2*pi*i/m)`.

     Equivalents: GAP `E`. *)
  val zeta : field -> elt

  (* `zetaPow (cf, k)` returns `zeta_m^k` for any signed integer `k`. *)
  val zetaPow : field * int -> elt

  (* `fromInt (cf, n)` embeds integer `n` into `cf`. *)
  val fromInt : field * IntInf.int -> elt

  (* `fromRat (cf, q)` embeds rational `q` into `cf`. *)
  val fromRat : field * Rational.t -> elt

  (* `fromPoly (cf, p)` constructs `p(zeta_m)` reduced modulo `Phi_m(x)`. *)
  val fromPoly : field * RatPoly.t -> elt

  (* `fromSparse (cf, terms)` constructs `sum c_k * zeta_m^k` from sparse `(exponent, coeff)` pairs. *)
  val fromSparse : field * (int * Rational.t) list -> elt

  (* `toPoly a` returns the canonical polynomial representative of `a` of degree `< phi(m)`. *)
  val toPoly : elt -> RatPoly.t

  (* `toSparse a` returns the nonzero `(exponent, coeff)` terms of `a` in ascending exponent order. *)
  val toSparse : elt -> (int * Rational.t) list

  (* `isZero a` returns `true` iff `a = 0`. *)
  val isZero : elt -> bool

  (* `equal (a, b)` tests exact equality of two elements of the same cyclotomic field. *)
  val equal : elt * elt -> bool

  (* `compare (a, b)` compares two elements of the same cyclotomic field deterministically. *)
  val compare : elt * elt -> order

  (* `toString (cf, a)` formats `a` in canonical ASCII notation using `zeta_m`. *)
  val toString : field * elt -> string

  (* ---- Field arithmetic ---- *)

  (* `add (cf, a, b)` computes `a + b` in `cf`. *)
  val add : field * elt * elt -> elt

  (* `sub (cf, a, b)` computes `a - b` in `cf`. *)
  val sub : field * elt * elt -> elt

  (* `neg (cf, a)` computes `-a` in `cf`. *)
  val neg : field * elt -> elt

  (* `scale (cf, q, a)` computes `q * a` for rational scalar `q`. *)
  val scale : field * Rational.t * elt -> elt

  (* `mul (cf, a, b)` computes `a * b` in `cf`. *)
  val mul : field * elt * elt -> elt

  (* `inv (cf, a)` computes `a^-1` in `cf`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : field * elt -> elt

  (* `divF (cf, a, b)` computes `a / b` in `cf`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : field * elt * elt -> elt

  (* `pow (cf, a, e)` computes `a^e` for any signed integer `e`.

     Raises: `MathError.Error` with `DivByZero` if `e < 0` and `isZero a`. *)
  val pow : field * elt * IntInf.int -> elt

  (* ---- Conjugation, Galois automorphisms, norms, traces, and conductors ---- *)

  (* `complexConjugate (cf, a)` applies complex conjugation `zeta_m |-> zeta_m^-1` to `a`.

     Equivalents: Magma V2.30 H38 `ComplexConjugate`; GAP `ComplexConjugate`. *)
  val complexConjugate : field * elt -> elt

  (* `galoisAut (cf, k)` returns the Galois automorphism `sigma_k : zeta_m |-> zeta_m^k` for `gcd (k, m) = 1`.

     Raises: `MathError.Error` with `Domain` if `gcd (k, m) <> 1`.

     Equivalents: Magma V2.30 H38 `Automorphisms`; GAP `GaloisCyc`. *)
  val galoisAut : field * int -> elt -> elt

  (* `galoisAutHom (cf, k)` exposes `sigma_k` as a first-class `FieldHom` `MathMap.hom`.

     Raises: `MathError.Error` with `Domain` if `gcd (k, m) <> 1`. *)
  val galoisAutHom : field * int -> (elt, elt) MathMap.hom

  (* `galoisGroupExps cf` returns all residues `k in [1, m]` with `gcd (k, m) = 1` in ascending order. *)
  val galoisGroupExps : field -> int list

  (* `isReal (cf, a)` returns `true` iff `a` equals its complex conjugate.

     Equivalents: Magma V2.30 H38 `IsReal`. *)
  val isReal : field * elt -> bool

  (* `isRational (cf, a)` returns `true` iff `a` belongs to `Q`. *)
  val isRational : field * elt -> bool

  (* `toRationalOpt (cf, a)` returns `SOME q` if `a = q in Q`, else `NONE`. *)
  val toRationalOpt : field * elt -> Rational.t option

  (* `conductor (cf, a)` returns the minimal conductor `m'` (`m' mod 4 <> 2`) such that `a in Q(zeta_{m'})`.

     Equivalents: Magma V2.30 H38 `Conductor`; GAP `Conductor`. *)
  val conductor : field * elt -> int

  (* `minimizeConductor (cf, a)` lowers `a` into its minimal cyclotomic field `(Q(zeta_{m'}), a')`.

     Equivalents: GAP `Conductor`. *)
  val minimizeConductor : field * elt -> field * elt

  (* `trace (cf, a)` computes the absolute trace `Tr_{Q(zeta_m)/Q}(a)`.

     Equivalents: Magma V2.30 H38 `Trace`. *)
  val trace : field * elt -> Rational.t

  (* `norm (cf, a)` computes the absolute norm `N_{Q(zeta_m)/Q}(a)`.

     Equivalents: Magma V2.30 H38 `Norm`. *)
  val norm : field * elt -> Rational.t

  (* `charPoly (cf, a)` computes the characteristic polynomial of `a` over `Q`.

     Equivalents: Magma V2.30 H38 `CharacteristicPolynomial`. *)
  val charPoly : field * elt -> RatPoly.t

  (* `minPoly (cf, a)` computes the monic minimal polynomial of `a` over `Q`.

     Equivalents: Magma V2.30 H38 `MinimalPolynomial`. *)
  val minPoly : field * elt -> RatPoly.t

  (* ---- Subfields, embeddings, complex balls, and domain adapters ---- *)

  (* `realSubfield (cf, prec)` constructs the maximal totally real subfield `Q(zeta_m + zeta_m^-1)`.

     Equivalents: Magma V2.30 H38 `RealSubfield`. *)
  val realSubfield : field * int -> real_subfield

  (* `embedInHigher (src, dst)` builds the canonical embedding `Q(zeta_{m1}) -> Q(zeta_{m2})` when `fieldConductor src | order dst`.

     Raises: `MathError.Error` with `Domain` if `src` does not embed into `dst`. *)
  val embedInHigher : field * field -> (elt, elt) MathMap.hom

  (* `embedElem (src, dst, a)` embeds `a in src` into `dst` via `embedInHigher (src, dst)`.

     Raises: `MathError.Error` with `Domain` if `src` does not embed into `dst`. *)
  val embedElem : field * field * elt -> elt

  (* `complexEmbedding prec (cf, k, a)` evaluates `a` at `exp(2*pi*i*k/m)` as a certified `ComplexBall.t`.

     Raises: `MathError.Error` with `Domain` if `gcd (k, m) <> 1`. *)
  val complexEmbedding : int -> field * int * elt -> ComplexBall.t

  (* `allComplexEmbeddings prec (cf, a)` returns certified `ComplexBall.t` conjugates `(k, sigma_k(a))` for all `gcd (k, m) = 1`. *)
  val allComplexEmbeddings : int -> field * elt -> (int * ComplexBall.t) list

  (* `toNf (cf, prec)` converts `cf = Q(zeta_m)` to an `Nf.t` with explicit isomorphism `MathMap.iso`. *)
  val toNf : field * int -> {nf : Nf.t, iso : (elt, Nf.elt) MathMap.iso}

  (* `fieldCtx cf` exposes `Q(zeta_m)` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : field -> elt RingCtx.field_ctx
end
