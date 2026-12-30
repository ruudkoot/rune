(* Arbitrary finite fields `F_{p^n}` with canonical Conway-polynomial default
   construction (Magma/GAP compatible subfield embedding lattice), pure lookup
   hook for external Conway tables, sparse irreducible option, Frobenius,
   discrete logarithms, subfield embeddings, extensions, and `FiniteFieldCtx`
   adapters.

   Area: Mathematics

   Equivalents: Magma `GF`, `FiniteField`, `ConwayPolynomial`, `Embed`,
   `PrimitiveElement`, `Frobenius`, `Log`; PARI/GP `ffinit`, `ffgen`,
   `ffprimroot`, `fforder`, `fflog`, `fffrobenius`, `ffnbirred`, `ffmap`,
   `ffcompomap`, `ffinvmap`, `ffembed`, `ffextend`, `ffmaprel`; FLINT
   `fq_default`; SageMath `GF`. *)
signature FINITE_FIELD_MOD =
sig
  (* ---- Types ---- *)

  (* Handle for a finite field `F_{p^n} = F_p[t]/(P(t))`. *)
  type field

  (* Element of a finite field `F_{p^n}`. *)
  eqtype elt

  (* Field homomorphism `sigma : F_{p^m} -> F_{p^n}` (`m | n`). *)
  type morphism

  (* Pure lookup hook supplying ascending coefficients of the Conway polynomial `C_{p,n}(t)`. *)
  type conway_hook = IntInf.int * int -> IntInf.int vector option

  (* ---- Construction and inspection ---- *)

  (* `init (p, n)` constructs `F_{p^n}` using the built-in Conway polynomial when tabulated, falling back to a deterministic monic irreducible over `F_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `n < 1`.

     Equivalents: Magma `GF(p, n)`, `FiniteField(p, n)`; FLINT `fq_ctx_init`; SageMath `GF(p^n)`. *)
  val init : IntInf.int * int -> field

  (* `initWithHook hook (p, n)` consults `hook (p, n)` for a Conway polynomial before falling back to built-in tables or deterministic construction.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `NotIrreducible`. *)
  val initWithHook : conway_hook -> IntInf.int * int -> field

  (* `initSparse (p, n)` constructs `F_{p^n}` using a deterministic sparse monic irreducible polynomial over `F_p` (PARI `ffinit` convention).

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `n < 1`.

     Equivalents: PARI/GP `ffinit`. *)
  val initSparse : IntInf.int * int -> field

  (* `fromPoly (p, coeffs)` constructs `F_p[t]/(P)` from ascending `F_p` coefficients `coeffs` of monic irreducible `P`.

     Raises: `MathError.Error` with `NotPrime` or `NotIrreducible` if invalid.

     Equivalents: Magma `ext<GF(p) | P>`; PARI/GP `ffgen(T)`. *)
  val fromPoly : IntInf.int * IntInf.int vector -> field

  (* `isConway f` returns `true` iff the defining polynomial of `f` is certified to be the Conway polynomial `C_{p,n}`.

     Equivalents: Magma `ExistsConwayPolynomial`. *)
  val isConway : field -> bool

  (* `prime f` returns the prime characteristic `p` of `f`. *)
  val prime : field -> IntInf.int

  (* `degree f` returns the extension degree `n = [f : F_p]`. *)
  val degree : field -> int

  (* `order f` returns the cardinality `q = p^n`. *)
  val order : field -> IntInf.int

  (* `modulusPoly f` returns the defining monic irreducible polynomial coefficients over `F_p` (ascending). *)
  val modulusPoly : field -> IntInf.int vector

  (* `gen f` returns the canonical generator `t mod P(t)` of `f`.

     Equivalents: Magma `Generator`; PARI/GP `ffgen`. *)
  val gen : field -> elt

  (* `nbIrred (p, n)` returns the exact number of monic irreducible polynomials of degree `n` over `F_p`.

     Equivalents: PARI/GP `ffnbirred`. *)
  val nbIrred : IntInf.int * int -> IntInf.int

  (* ---- Element conversions and arithmetic ---- *)

  (* `zero f` returns `0` in `f`. *)
  val zero : field -> elt

  (* `one f` returns `1` in `f`. *)
  val one : field -> elt

  (* `ofInt (f, k)` embeds integer `k` into `f`. *)
  val ofInt : field * IntInf.int -> elt

  (* `fromCoeffs (f, cs)` creates an element from ascending `F_p` coefficients reduced modulo `modulusPoly f`. *)
  val fromCoeffs : field * IntInf.int vector -> elt

  (* `toCoeffs (f, x)` returns the canonical ascending `F_p` coefficient vector of length `<= degree f`. *)
  val toCoeffs : field * elt -> IntInf.int vector

  (* `isZero x` tests whether `x = 0`. *)
  val isZero : elt -> bool

  (* `add (f, a, b)` computes `a + b` in `f`. *)
  val add : field * elt * elt -> elt

  (* `sub (f, a, b)` computes `a - b` in `f`. *)
  val sub : field * elt * elt -> elt

  (* `neg (f, a)` computes `-a` in `f`. *)
  val neg : field * elt -> elt

  (* `mul (f, a, b)` computes `a * b` in `f`. *)
  val mul : field * elt * elt -> elt

  (* `inv (f, a)` computes `a^-1` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : field * elt -> elt

  (* `divF (f, a, b)` computes `a / b` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : field * elt * elt -> elt

  (* `pow (f, a, e)` computes `a^e` in `f` for any integer `e`. *)
  val pow : field * elt * IntInf.int -> elt

  (* ---- Frobenius, multiplicative group, and discrete logarithm ---- *)

  (* `frobenius (f, x, k)` computes `x^(p^k)` for integer `k` (supporting negative `k` mod `degree f`).

     Equivalents: Magma `Frobenius`; PARI/GP `fffrobenius`; FLINT `fq_frobenius`. *)
  val frobenius : field * elt * int -> elt

  (* `trace (f, x)` returns the absolute trace `Tr_{F_q/F_p}(x)` in `[0, p)`. *)
  val trace : field * elt -> IntInf.int

  (* `norm (f, x)` returns the absolute norm `N_{F_q/F_p}(x)` in `[0, p)`. *)
  val norm : field * elt -> IntInf.int

  (* `minPoly (f, x)` returns the monic minimal polynomial of `x` over `F_p` (ascending coefficients). *)
  val minPoly : field * elt -> IntInf.int vector

  (* `charPoly (f, x)` returns the monic characteristic polynomial of `x` over `F_p` (ascending coefficients). *)
  val charPoly : field * elt -> IntInf.int vector

  (* `primRoot f` returns a multiplicative generator of `F_q^*` along with the factorization of `q - 1`.

     Equivalents: Magma `PrimitiveElement`; PARI/GP `ffprimroot`. *)
  val primRoot : field -> {gen : elt, groupOrderFactors : (IntInf.int * int) list}

  (* `elemOrder (f, x, orderOpt)` computes the exact multiplicative order of nonzero `x` in `F_q^*`.

     Raises: `MathError.Error` with `Domain` if `isZero x`.

     Equivalents: Magma `Order`; PARI/GP `fforder`. *)
  val elemOrder : field * elt * (IntInf.int * int) list option -> IntInf.int

  (* `dlog (f, x, base, baseOrderOpt)` computes the discrete logarithm `e >= 0` such that `base^e = x`, or `NONE` if no solution exists.

     Equivalents: Magma `Log`; PARI/GP `fflog`. *)
  val dlog : field * elt * elt * (IntInf.int * int) list option -> IntInf.int option

  (* `sqrtOpt (f, x)` returns `SOME r` with `r^2 = x` in `f`, or `NONE` if `x` is a non-square. *)
  val sqrtOpt : field * elt -> elt option

  (* `toString (f, varName, x)` formats `x` as a polynomial in `varName`. *)
  val toString : field * string * elt -> string

  (* ---- Field morphisms, embeddings, and extensions ---- *)

  (* `embed (src, dst)` constructs a canonical embedding `src -> dst` whenever `prime src = prime dst` and `degree src | degree dst`.

     When both fields are Conway, the embedding respects the Conway compatibility lattice `gen_src |-> gen_dst^((q_dst-1)/(q_src-1))`.

     Raises: `MathError.Error` with `Domain` if no embedding exists.

     Equivalents: Magma `Embed`; PARI/GP `ffembed`. *)
  val embed : field * field -> morphism

  (* `extend (base, relPoly)` constructs an extension `L/base` defined by irreducible `relPoly` over `base`, returning `(L, embedding)`.

     Raises: `MathError.Error` with `NotIrreducible` if `relPoly` is reducible over `base`.

     Equivalents: Magma `ext<base | relPoly>`; PARI/GP `ffextend`. *)
  val extend : field * elt vector -> field * morphism

  (* `applyMap (m, x)` evaluates morphism `m` at `x`.

     Equivalents: PARI/GP `ffmap`. *)
  val applyMap : morphism * elt -> elt

  (* `compoMap (m1, m2)` returns the composite morphism `m1 o m2`.

     Raises: `MathError.Error` with `RingMismatch` if codomain of `m2` differs from domain of `m1`.

     Equivalents: PARI/GP `ffcompomap`. *)
  val compoMap : morphism * morphism -> morphism

  (* `invMap m` returns the partial inverse (or full inverse for isomorphisms) of `m`.

     Equivalents: PARI/GP `ffinvmap`. *)
  val invMap : morphism -> morphism

  (* `mapRel (m, relPoly)` computes the relative polynomial of `codomain m` over `image m` or expresses elements via `m`.

     Equivalents: PARI/GP `ffmaprel`. *)
  val mapRel : morphism * elt vector -> elt vector

  (* `toMathHom m` lifts finite-field morphism `m` into a first-class `MathMap.hom`. *)
  val toMathHom : morphism -> (elt, elt) MathMap.hom

  (* ---- Runtime algebraic contexts ---- *)

  (* `fieldCtx f` exposes `f` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : field -> elt RingCtx.field_ctx

  (* `finiteFieldCtx f` exposes `f` as a first-class `RingCtx.finite_field_ctx`. *)
  val finiteFieldCtx : field -> elt RingCtx.finite_field_ctx
end
