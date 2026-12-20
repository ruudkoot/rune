(* Algebraic number fields `K = Q[x]/(T(x))`: maximal orders, discriminants,
   `polred*` reduction, element arithmetic, `modpr`, factoring, and subfields.

   Implements Round 2/4 maximal orders, certified Minkowski embeddings, local
   Hilbert symbols, Trager polynomial factorization, composita, splitting
   fields, Kluners-van Hoeij subfields, and Galois automorphisms.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `nfinit`, `nfbasis`, `nfdisc`, `nfdiscfactors`,
   `nfcertify`, `nfnewprec`, `polred`, `polredabs`, `polredbest`, `polredord`,
   `poltschirnhaus`, `nfalgtobasis`, `nfbasistoalg`, `matalgtobasis`,
   `matbasistoalg`, `nfelt*`, `nfmodpr*`, `nfkermodpr`, `nfsolvemodpr`,
   `nffactor`, `factornf`, `nfroots`, `nffactormod`, `nfpolsturm`, `nfhilbert`,
   `nfislocalpower`, `nfrootsof1`, `nfweilheight`, `nfisisom`, `nfisincl`,
   `nfcompositum`, `polcompositum`, `nfsplitting`, `nfsubfields*`,
   `nfgaloisconj`, `nfgaloisapply`, `modreverse`, `bestapprnf`, `conjvec`;
   FLINT `nf.h`, `nf_elem.h`; SageMath `NumberField`. *)
signature NF =
sig
  (* ---- Types ---- *)

  (* Precomputed number field structure `K = Q[x]/(T)` with maximal order `O_K`, signature `(r1, r2)`, roots, and embeddings. *)
  type t

  (* Algebraic element of `K` stored in the integral basis `Z_K` (length `n = deg T`). *)
  eqtype elt

  (* Prime ideal `pr` of `O_K` (lying above rational prime `p`, with ramification `e`, inertia `f`, two-element gens). *)
  type prime_ideal = {
    p : IntInf.int,
    gen : elt,
    e : int,
    f : int,
    antiUniformizer : elt
  }

  (* Precomputed residue field reduction context `O_K / pr` (`nfmodprinit`). *)
  type modpr

  (* ---- Maximal orders, discriminants, initialization, and polynomial reduction ---- *)

  (* `basis {poly, maxPrimeOpt}` computes an integral basis of `O_K` via Round 2 / Round 4 (`NONE` = full factorization).

     Equivalents: PARI/GP `nfbasis`. *)
  val basis : {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} -> RatPoly.t vector

  (* `disc {poly, maxPrimeOpt}` computes the exact field discriminant `d_K` of `Q[x]/(poly)`.

     Equivalents: PARI/GP `nfdisc`. *)
  val disc : {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} -> IntInf.int

  (* `discFactors poly` returns `(d_K, factorization)` of the field discriminant.

     Equivalents: PARI/GP `nfdiscfactors`. *)
  val discFactors : IntPoly.t -> IntInf.int * FactorInt.factorization

  (* `init {poly, prec, partialMaxOrder}` initializes a full `Nf.t` structure at `prec` bits of complex precision.

     Raises: `MathError.Error` with `NotIrreducible` if `poly` is reducible over `Q`.

     Equivalents: PARI/GP `nfinit`; FLINT `nf_init`; SageMath `NumberField`. *)
  val init : {poly : IntPoly.t, prec : int, partialMaxOrder : bool} -> t

  (* `certify k` verifies that the cached maximal order of `k` is unconditionally maximal (returns empty list if certified, else composite factors to re-check).

     Equivalents: PARI/GP `nfcertify`. *)
  val certify : t -> IntInf.int list

  (* `newPrec (k, prec)` recomputes complex embeddings, roots, and `T_2` matrix of `k` to `prec` bits.

     Equivalents: PARI/GP `nfnewprec`. *)
  val newPrec : t * int -> t

  (* `pol k` returns the defining monic irreducible polynomial `T(x) in Z[x]`.

     Equivalents: PARI/GP `.pol`. *)
  val pol : t -> IntPoly.t

  (* `degree k` returns `n = [K : Q]`. *)
  val degree : t -> int

  (* `sign k` returns `(r1, r2)` (real and pairs of complex embeddings).

     Equivalents: PARI/GP `.sign`, `.r1`, `.r2`. *)
  val sign : t -> int * int

  (* `fieldDisc k` returns the field discriminant `d_K`.

     Equivalents: PARI/GP `.disc`. *)
  val fieldDisc : t -> IntInf.int

  (* `index k` returns the equation-order index `[O_K : Z[theta]]`.

     Equivalents: PARI/GP `.index`. *)
  val index : t -> IntInf.int

  (* `zk k` returns the integral basis `[w_1, ..., w_n]` as polynomials in `Q[x]`.

     Equivalents: PARI/GP `.zk`. *)
  val zk : t -> RatPoly.t vector

  (* `roots k` returns the `r1` real roots followed by `r2` upper-half-plane complex roots of `T`.

     Equivalents: PARI/GP `.roots`. *)
  val roots : t -> ComplexBall.t vector

  (* `t2Matrix k` returns the real positive-definite `T_2` Gram matrix of `O_K`.

     Equivalents: PARI/GP `.t2`. *)
  val t2Matrix : t -> BallLinAlg.real_mat

  (* `diff k` returns the different ideal `D_K` as a column HNF integer matrix.

     Equivalents: PARI/GP `.diff`. *)
  val diff : t -> IntMat.t

  (* `codiff k` returns the codifferent ideal `D_K^(-1)` as a rational HNF matrix.

     Equivalents: PARI/GP `.codiff`. *)
  val codiff : t -> RatMat.t

  (* `polRed poly` computes small defining polynomials for `Q[x]/(poly)` and its subfields via LLL on `T_2`.

     Equivalents: PARI/GP `polred`. *)
  val polRed : IntPoly.t -> IntPoly.t list

  (* `polRedAbs poly` computes the canonical minimal-`T_2` defining polynomial of `Q[x]/(poly)` and change-of-variable map.

     Equivalents: PARI/GP `polredabs`. *)
  val polRedAbs : IntPoly.t -> IntPoly.t * RatPoly.t

  (* `polRedBest poly` computes a strongly reduced (polynomial-time) defining polynomial and reverse map.

     Equivalents: PARI/GP `polredbest`. *)
  val polRedBest : IntPoly.t -> IntPoly.t * RatPoly.t

  (* `polRedOrd poly` computes reduced defining polynomials for the equation order `Z[x]/(poly)`.

     Equivalents: PARI/GP `polredord`. *)
  val polRedOrd : IntPoly.t -> IntPoly.t list

  (* `polTschirnhaus (rng, poly)` applies a random Tschirnhausen transformation to `poly`.

     Equivalents: PARI/GP `poltschirnhaus`. *)
  val polTschirnhaus : Random.gen * IntPoly.t -> IntPoly.t * Random.gen

  (* ---- Element conversions, arithmetic, and residue fields ---- *)

  (* `algToBasis (k, p)` converts algebraic expression `p(theta)` into `Z_K`-basis coordinates.

     Equivalents: PARI/GP `nfalgtobasis`. *)
  val algToBasis : t * RatPoly.t -> elt

  (* `basisToAlg (k, x)` converts `Z_K`-basis coordinates `x` back to `RatPoly.t` modulo `T`.

     Equivalents: PARI/GP `nfbasistoalg`. *)
  val basisToAlg : t * elt -> RatPoly.t

  (* `matAlgToBasis (k, m)` applies `algToBasis` entrywise to a matrix of `RatPoly.t`.

     Equivalents: PARI/GP `matalgtobasis`. *)
  val matAlgToBasis : t * RatPoly.t vector vector -> elt vector vector

  (* `matBasisToAlg (k, m)` applies `basisToAlg` entrywise to a matrix of `elt`.

     Equivalents: PARI/GP `matbasistoalg`. *)
  val matBasisToAlg : t * elt vector vector -> RatPoly.t vector vector

  (* `fromCoords cs` builds an `elt` from `Z_K`-basis rational coordinates. *)
  val fromCoords : Rational.t vector -> elt

  (* `toCoords x` returns the `Z_K`-basis rational coordinates of `x`. *)
  val toCoords : elt -> Rational.t vector

  (* `zero k` returns `0 in K`. *)
  val zero : t -> elt

  (* `one k` returns `1 in K`. *)
  val one : t -> elt

  (* `eltAdd (k, a, b)` returns `a + b` in `K`.

     Equivalents: PARI/GP `nfeltadd`. *)
  val eltAdd : t * elt * elt -> elt

  (* `eltSub (k, a, b)` returns `a - b` in `K`. *)
  val eltSub : t * elt * elt -> elt

  (* `eltMul (k, a, b)` returns `a * b` in `K`.

     Equivalents: PARI/GP `nfeltmul`. *)
  val eltMul : t * elt * elt -> elt

  (* `eltDiv (k, a, b)` returns `a / b` in `K`.

     Equivalents: PARI/GP `nfeltdiv`. *)
  val eltDiv : t * elt * elt -> elt

  (* `eltPow (k, a, e)` returns `a^e` for signed integer `e`.

     Equivalents: PARI/GP `nfeltpow`. *)
  val eltPow : t * elt * IntInf.int -> elt

  (* `eltDivRem (k, a, b)` returns `(q, r)` with `q in O_K`, `a = q * b + r` and small `r`.

     Equivalents: PARI/GP `nfeltdivrem`, `nfeltdiveuc`, `nfeltmod`. *)
  val eltDivRem : t * elt * elt -> elt * elt

  (* `eltReduce (k, a, idealHnf)` reduces `a` modulo integral ideal `idealHnf`.

     Equivalents: PARI/GP `nfeltreduce`. *)
  val eltReduce : t * elt * IntMat.t -> elt

  (* `eltNorm (k, a)` computes the absolute norm `N_{K/Q}(a)`.

     Equivalents: PARI/GP `nfeltnorm`. *)
  val eltNorm : t * elt -> Rational.t

  (* `eltTrace (k, a)` computes the absolute trace `Tr_{K/Q}(a)`.

     Equivalents: PARI/GP `nfelttrace`. *)
  val eltTrace : t * elt -> Rational.t

  (* `eltEmbed prec (k, a)` returns the `r1 + r2` archimedean embeddings of `a` (`conjVec`).

     Equivalents: PARI/GP `nfeltembed`, `conjvec`. *)
  val eltEmbed : int -> t * elt -> ComplexBall.t vector

  (* `eltSign (k, a)` returns the signs in `{~1, 0, 1}` of `a` at all `r1` real places of `k`.

     Equivalents: PARI/GP `nfeltsign`. *)
  val eltSign : t * elt -> int vector

  (* `eltVal (k, a, pr)` returns the `pr`-adic valuation `v_pr(a)` (`NONE` if `a = 0`).

     Equivalents: PARI/GP `nfeltval`. *)
  val eltVal : t * elt * prime_ideal -> int option

  (* `eltIsSquare (k, a)` returns `SOME s` if `a = s^2` in `K`, or `NONE`.

     Equivalents: PARI/GP `nfeltissquare`. *)
  val eltIsSquare : t * elt -> elt option

  (* `eltIsPower (k, a, n)` returns `SOME r` if `a = r^n` in `K`, or `NONE`.

     Equivalents: PARI/GP `nfeltispower`. *)
  val eltIsPower : t * elt * int -> elt option

  (* `modPrInit (k, pr)` initializes the residue field `O_K / pr`.

     Equivalents: PARI/GP `nfmodprinit`. *)
  val modPrInit : t * prime_ideal -> modpr

  (* `modPr (k, a, mp)` reduces `pr`-integral `a` into `O_K / pr`.

     Equivalents: PARI/GP `nfmodpr`, `nfeltreducemodpr`. *)
  val modPr : t * elt * modpr -> FiniteField.elt

  (* `modPrLift (k, x, mp)` lifts an element of `O_K / pr` back to `O_K`.

     Equivalents: PARI/GP `nfmodprlift`. *)
  val modPrLift : t * FiniteField.elt * modpr -> elt

  (* `eltMulModPr (k, a, b, mp)` multiplies two elements modulo `pr`.

     Equivalents: PARI/GP `nfeltmulmodpr`. *)
  val eltMulModPr : t * elt * elt * modpr -> elt

  (* `eltDivModPr (k, a, b, mp)` divides `a` by `b` modulo `pr`.

     Equivalents: PARI/GP `nfeltdivmodpr`. *)
  val eltDivModPr : t * elt * elt * modpr -> elt

  (* `eltPowModPr (k, a, e, mp)` computes `a^e mod pr`.

     Equivalents: PARI/GP `nfeltpowmodpr`. *)
  val eltPowModPr : t * elt * IntInf.int * modpr -> elt

  (* `kerModPr (k, mat, mp)` computes the kernel of `mat` over `O_K / pr`.

     Equivalents: PARI/GP `nfkermodpr`. *)
  val kerModPr : t * elt vector vector * modpr -> elt vector vector

  (* `solveModPr (k, mat, rhs, mp)` solves `mat * x = rhs` over `O_K / pr`.

     Equivalents: PARI/GP `nfsolvemodpr`. *)
  val solveModPr : t * elt vector vector * elt vector * modpr -> elt vector option

  (* ---- Polynomials, local symbols, roots of unity, subfields, and morphisms ---- *)

  (* `factorPoly (k, poly)` factors `poly in K[y]` into irreducible factors over `K`.

     Equivalents: PARI/GP `nffactor`, `factornf`. *)
  val factorPoly : t * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list

  (* `factorPolyMod (k, poly, pr)` factors `poly in O_K[y]` modulo prime ideal `pr`.

     Equivalents: PARI/GP `nffactormod`. *)
  val factorPolyMod : t * elt PolyCtx.poly * prime_ideal -> (elt PolyCtx.poly * int) list

  (* `rootsPoly (k, poly)` returns all roots of `poly` lying in `K`.

     Equivalents: PARI/GP `nfroots`. *)
  val rootsPoly : t * elt PolyCtx.poly -> elt list

  (* `polSturm (k, poly, rangeOpt)` counts real roots of `poly in K[y]` at each real embedding of `K`.

     Equivalents: PARI/GP `nfpolsturm`. *)
  val polSturm : t * elt PolyCtx.poly * (Rational.t * Rational.t) option -> int vector

  (* `hilbert (k, a, b, prOpt)` computes the local Hilbert symbol `(a, b)_pr` in `K` (or at real place `idx` when `NONE`).

     Equivalents: PARI/GP `nfhilbert`. *)
  val hilbert : t * elt * elt * prime_ideal option -> int

  (* `isLocalPower (k, pr, a, n)` tests whether `a` is an `n`-th power in the completion `K_pr`.

     Equivalents: PARI/GP `nfislocalpower`. *)
  val isLocalPower : t * prime_ideal * elt * int -> bool

  (* `rootsOf1 k` computes the cyclic torsion subgroup of roots of unity in `K^*`: `(order, generator)`.

     Equivalents: PARI/GP `nfrootsof1`. *)
  val rootsOf1 : t -> int * elt

  (* `weilHeight prec (k, a)` computes the absolute logarithmic Weil height `h(a)` of `a in K`.

     Equivalents: PARI/GP `nfweilheight`. *)
  val weilHeight : int -> t * elt -> RealBall.t

  (* `isIsom (k1, k2)` returns all field isomorphisms `K_1 -> K_2` (images of generator `theta_1` in `K_2`).

     Equivalents: PARI/GP `nfisisom`. *)
  val isIsom : t * t -> RatPoly.t list

  (* `isIncl (k1, k2)` returns all field embeddings `K_1 -> K_2`.

     Equivalents: PARI/GP `nfisincl`. *)
  val isIncl : t * t -> RatPoly.t list

  (* `compositum (p1, p2)` computes all irreducible composita of `Q[x]/(p1)` and `Q[x]/(p2)` with embeddings.

     Equivalents: PARI/GP `nfcompositum`, `polcompositum`. *)
  val compositum : IntPoly.t * IntPoly.t -> {poly : IntPoly.t, emb1 : RatPoly.t, emb2 : RatPoly.t, k : int} list

  (* `splittingField (poly, degBoundOpt)` computes a defining polynomial of the splitting field of `poly` over `Q`.

     Equivalents: PARI/GP `nfsplitting`. *)
  val splittingField : IntPoly.t * int option -> IntPoly.t

  (* `subfields (k, degOpt)` returns all subfields `(definingPoly, embedding)` of `K` (of degree `d` when `SOME d`).

     Equivalents: PARI/GP `nfsubfields`. *)
  val subfields : t * int option -> (IntPoly.t * RatPoly.t) list

  (* `subfieldsMax k` returns all maximal proper subfields of `K`.

     Equivalents: PARI/GP `nfsubfieldsmax`. *)
  val subfieldsMax : t -> (IntPoly.t * RatPoly.t) list

  (* `subfieldsCm k` returns the maximal CM subfield of `K`, or `NONE` if none exists.

     Equivalents: PARI/GP `nfsubfieldscm`. *)
  val subfieldsCm : t -> (IntPoly.t * RatPoly.t) option

  (* `galoisConj k` returns all `Q`-automorphisms of `K` as polynomials in `theta`.

     Equivalents: PARI/GP `nfgaloisconj`. *)
  val galoisConj : t -> RatPoly.t list

  (* `galoisApply (k, auto, x)` applies automorphism `auto` to element `x in K`.

     Equivalents: PARI/GP `nfgaloisapply`. *)
  val galoisApply : t * RatPoly.t * elt -> elt

  (* `modReverse (a, modulus)` computes the reverse polynomial `Q` such that `Q(a(x)) = x mod modulus`.

     Equivalents: PARI/GP `modreverse`. *)
  val modReverse : RatPoly.t * RatPoly.t -> RatPoly.t

  (* `bestApprNf prec (k, z, bound)` finds an algebraic number in `K` of bounded height closest to `z`.

     Equivalents: PARI/GP `bestapprnf`. *)
  val bestApprNf : int -> t * ComplexBall.t * IntInf.int -> elt

  (* `fieldCtx k` exposes `K` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : t -> elt RingCtx.field_ctx
end
