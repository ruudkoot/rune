(* Relative number field extensions `L / K` and Dedekind pseudo-matrices:
   HNF/SNF over `O_K`, pseudo-bases, Steinitz classes, relative discriminants,
   conductors, Kummer extensions, relative norm equations, and relative ideal
   arithmetic.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `nfhnf`, `nfhnfmod`, `nfsnf`, `nfdetint`, `rnfinit`,
   `rnfequation`, `rnfbasis`, `rnfhnfbasis`, `rnfpseudobasis`, `rnfsteinitz`,
   `rnfdisc`, `rnfdet`, `rnfdedekind`, `rnfconductor`, `rnfisabelian`,
   `rnfisfree`, `rnfislocalcyclo`, `rnfkummer`, `rnfisnorminit`, `rnfisnorm`,
   `rnfnormgroup`, `rnfeltabstorel`, `rnfeltreltoabs`, `rnfeltup`, `rnfeltdown`,
   `rnfeltnorm`, `rnfelttrace`, `rnfalgtobasis`, `rnfbasistoalg`, `rnfcharpoly`,
   `rnfidealabstorel`, `rnfidealreltoabs`, `rnfidealup`, `rnfidealdown`,
   `rnfidealhnf`, `rnfidealmul`, `rnfidealfactor`, `rnfidealprimedec`,
   `rnfidealnormabs`, `rnfidealnormrel`, `rnfidealtwoelt`, `rnfpolred`,
   `rnfpolredabs`, `rnfpolredbest`, `rnflllgram`. *)
signature RNF =
sig
  (* ---- Types ---- *)

  (* Relative extension `L = K[y]/(P(y))` over base number field `K`. *)
  type t

  (* Element of `L` in relative `O_K`-pseudo-basis or polynomial coordinates. *)
  eqtype rel_elt

  (* Dedekind pseudo-matrix `(A, [I_1, ..., I_m])` over `O_K`. *)
  type pseudo_mat = {
    mat : Nf.elt vector vector,
    ideals : Ideal.t vector
  }

  (* Relative fractional ideal of `O_L` as a pseudo-matrix over `O_K`. *)
  type rel_ideal = pseudo_mat

  (* Precomputed norm-equation context for `L / K` (`rnfisnorminit`). *)
  type norm_ctx

  (* ---- Dedekind pseudo-matrix HNF / SNF over `O_K` ---- *)

  (* `nfHnf (k, pm)` computes the Hermite Normal Form of pseudo-matrix `pm` over `O_K`.

     Equivalents: PARI/GP `nfhnf`. *)
  val nfHnf : Nf.t * pseudo_mat -> pseudo_mat

  (* `nfHnfMod (k, pm, detIdeal)` computes modular HNF of `pm` given a multiple `detIdeal` of its determinant ideal.

     Equivalents: PARI/GP `nfhnfmod`. *)
  val nfHnfMod : Nf.t * pseudo_mat * Ideal.t -> pseudo_mat

  (* `nfSnf (k, pm)` computes the Smith Normal Form invariant ideals of `pm` over `O_K`.

     Equivalents: PARI/GP `nfsnf`. *)
  val nfSnf : Nf.t * pseudo_mat -> Ideal.t list

  (* `nfDetInt (k, pm)` computes an integral ideal multiple of the determinant ideal of `pm`.

     Equivalents: PARI/GP `nfdetint`. *)
  val nfDetInt : Nf.t * pseudo_mat -> Ideal.t

  (* ---- Relative extension construction and invariants ---- *)

  (* `init (baseNf, relPoly)` initializes relative extension `L = K[y]/(relPoly)`.

     Equivalents: PARI/GP `rnfinit`. *)
  val init : Nf.t * Nf.elt PolyCtx.poly -> t

  (* `baseNf r` returns the base field `K`. *)
  val baseNf : t -> Nf.t

  (* `absNf r` returns the absolute number field `L / Q`. *)
  val absNf : t -> Nf.t

  (* `equation (baseNf, relPoly)` computes an absolute defining polynomial `P_abs(x) in Z[x]` for `L / Q` and the shift `k`.

     Equivalents: PARI/GP `rnfequation`. *)
  val equation : Nf.t * Nf.elt PolyCtx.poly -> {absPoly : IntPoly.t, baseRoot : RatPoly.t, shift : int}

  (* `pseudoBasis r` returns the pseudo-basis of `O_L` as a projective `O_K`-module.

     Equivalents: PARI/GP `rnfpseudobasis`. *)
  val pseudoBasis : t -> pseudo_mat

  (* `steinitz (baseBnf, relPoly)` returns the Steinitz class of `O_L` over `O_K` in `Cl(K)`.

     Equivalents: PARI/GP `rnfsteinitz`. *)
  val steinitz : Bnf.t * Nf.elt PolyCtx.poly -> pseudo_mat * Ideal.t

  (* `isFree (baseBnf, relPoly)` returns `true` iff `O_L` is a free `O_K`-module.

     Equivalents: PARI/GP `rnfisfree`. *)
  val isFree : Bnf.t * Nf.elt PolyCtx.poly -> bool

  (* `basis (baseBnf, relPoly)` returns an explicit `O_K`-basis of `O_L` when `O_L` is free over `O_K`.

     Equivalents: PARI/GP `rnfbasis`. *)
  val basis : Bnf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly vector option

  (* `hnfBasis (baseBnf, relPoly)` returns the HNF `O_K`-basis of `O_L` when free, else `NONE`.

     Equivalents: PARI/GP `rnfhnfbasis`. *)
  val hnfBasis : Bnf.t * Nf.elt PolyCtx.poly -> Nf.elt vector vector option

  (* `disc (baseNf, relPoly)` returns `(relDiscIdeal, relDiscElem)` of `L / K`.

     Equivalents: PARI/GP `rnfdisc`. *)
  val disc : Nf.t * Nf.elt PolyCtx.poly -> Ideal.t * Nf.elt

  (* `det (baseNf, relPoly)` returns the determinant ideal of the relative order `O_L` over `O_K`.

     Equivalents: PARI/GP `rnfdet`. *)
  val det : Nf.t * Nf.elt PolyCtx.poly -> Ideal.t

  (* `dedekind (baseNf, relPoly, pr)` applies the relative Dedekind criterion at prime ideal `pr` of `O_K`.

     Equivalents: PARI/GP `rnfdedekind`. *)
  val dedekind : Nf.t * Nf.elt PolyCtx.poly * Nf.prime_ideal -> {isMaximal : bool, factor : Nf.elt PolyCtx.poly, valDisc : int}

  (* `isAbelian (baseNf, relPoly)` tests whether `L / K` is an abelian Galois extension.

     Equivalents: PARI/GP `rnfisabelian`. *)
  val isAbelian : Nf.t * Nf.elt PolyCtx.poly -> bool

  (* `conductor (baseBnf, relPoly)` computes the Artin conductor, ray class group, and norm subgroup of abelian `L / K`.

     Equivalents: PARI/GP `rnfconductor`. *)
  val conductor : Bnf.t * Nf.elt PolyCtx.poly -> {modulus : Ideal.modulus, normSubgroup : AbelianGroup.subgroup} option

  (* `isLocalCyclo r` tests whether `L / K` is locally cyclotomic everywhere.

     Equivalents: PARI/GP `rnfislocalcyclo`. *)
  val isLocalCyclo : t -> bool

  (* `kummer (baseBnf, modl, normSubgroup)` constructs a Kummer defining polynomial for a prime-degree cyclic extension of `K`.

     Equivalents: PARI/GP `rnfkummer`. *)
  val kummer : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -> Nf.elt PolyCtx.poly

  (* `normGroup (baseBnf, modl, relPoly)` returns the HNF norm subgroup of `L / K` inside the ray class group modulo `modl`.

     Equivalents: PARI/GP `rnfnormgroup`. *)
  val normGroup : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -> AbelianGroup.subgroup

  (* `isNormInit (baseNf, relPoly, prove)` precomputes data to solve relative norm equations `N_{L/K}(y) = x`.

     Equivalents: PARI/GP `rnfisnorminit`. *)
  val isNormInit : Nf.t * Nf.elt PolyCtx.poly * bool -> norm_ctx

  (* `isNorm (ctx, x)` solves `N_{L/K}(y) = x` returning `(y, obstruction)`.

     Equivalents: PARI/GP `rnfisnorm`. *)
  val isNorm : norm_ctx * Nf.elt -> rel_elt * Nf.elt

  (* ---- Relative elements, ideals, and reduction ---- *)

  (* `eltAbsToRel (r, x)` converts absolute element `x in L` to relative representation over `K`.

     Equivalents: PARI/GP `rnfeltabstorel`. *)
  val eltAbsToRel : t * Nf.elt -> rel_elt

  (* `eltRelToAbs (r, y)` converts relative element `y` to absolute representation in `absNf r`.

     Equivalents: PARI/GP `rnfeltreltoabs`. *)
  val eltRelToAbs : t * rel_elt -> Nf.elt

  (* `eltUp (r, a)` lifts base element `a in K` into `L`.

     Equivalents: PARI/GP `rnfeltup`. *)
  val eltUp : t * Nf.elt -> rel_elt

  (* `eltDown (r, y)` projects `y in L` down to `K`, or `NONE` if `y` is not in `K`.

     Equivalents: PARI/GP `rnfeltdown`. *)
  val eltDown : t * rel_elt -> Nf.elt option

  (* `eltNorm (r, y)` computes the relative norm `N_{L/K}(y) in K`.

     Equivalents: PARI/GP `rnfeltnorm`. *)
  val eltNorm : t * rel_elt -> Nf.elt

  (* `eltTrace (r, y)` computes the relative trace `Tr_{L/K}(y) in K`.

     Equivalents: PARI/GP `rnfelttrace`. *)
  val eltTrace : t * rel_elt -> Nf.elt

  (* `algToBasis (r, p)` converts relative polynomial `p(y)` to pseudo-basis coordinates.

     Equivalents: PARI/GP `rnfalgtobasis`. *)
  val algToBasis : t * Nf.elt PolyCtx.poly -> rel_elt

  (* `basisToAlg (r, y)` converts relative coordinates `y` to a polynomial in `K[y]`.

     Equivalents: PARI/GP `rnfbasistoalg`. *)
  val basisToAlg : t * rel_elt -> Nf.elt PolyCtx.poly

  (* `charPoly (baseNf, relPoly, elem)` computes the relative characteristic polynomial of `elem` over `K`.

     Equivalents: PARI/GP `rnfcharpoly`. *)
  val charPoly : Nf.t * Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly

  (* `idealAbsToRel (r, idl)` converts an absolute ideal of `O_L` to a relative pseudo-matrix ideal.

     Equivalents: PARI/GP `rnfidealabstorel`. *)
  val idealAbsToRel : t * Ideal.t -> rel_ideal

  (* `idealRelToAbs (r, ridl)` converts a relative ideal of `O_L` to an absolute HNF ideal.

     Equivalents: PARI/GP `rnfidealreltoabs`. *)
  val idealRelToAbs : t * rel_ideal -> Ideal.t

  (* `idealUp (r, idl)` lifts an ideal of `O_K` to `idl * O_L`.

     Equivalents: PARI/GP `rnfidealup`. *)
  val idealUp : t * Ideal.t -> rel_ideal

  (* `idealDown (r, ridl)` computes `ridl cap O_K`.

     Equivalents: PARI/GP `rnfidealdown`. *)
  val idealDown : t * rel_ideal -> Ideal.t

  (* `idealHnf (r, ridl)` normalizes a relative ideal into HNF over `O_K`.

     Equivalents: PARI/GP `rnfidealhnf`. *)
  val idealHnf : t * rel_ideal -> rel_ideal

  (* `idealMul (r, i1, i2)` multiplies two relative ideals of `O_L`.

     Equivalents: PARI/GP `rnfidealmul`. *)
  val idealMul : t * rel_ideal * rel_ideal -> rel_ideal

  (* `idealPrimeDec (r, pr)` factors `pr * O_L` into relative prime ideals.

     Equivalents: PARI/GP `rnfidealprimedec`. *)
  val idealPrimeDec : t * Nf.prime_ideal -> (Nf.prime_ideal * int * int) list

  (* `idealFactor (r, ridl)` factors a relative ideal into prime ideals of `O_L`.

     Equivalents: PARI/GP `rnfidealfactor`. *)
  val idealFactor : t * rel_ideal -> (Nf.prime_ideal * int) list

  (* `idealNormAbs (r, ridl)` computes the absolute rational norm `N_{L/Q}(ridl)`.

     Equivalents: PARI/GP `rnfidealnormabs`. *)
  val idealNormAbs : t * rel_ideal -> Rational.t

  (* `idealNormRel (r, ridl)` computes the relative norm ideal `N_{L/K}(ridl)` in `O_K`.

     Equivalents: PARI/GP `rnfidealnormrel`. *)
  val idealNormRel : t * rel_ideal -> Ideal.t

  (* `idealTwoElt (r, ridl)` returns a two-element relative representation of `ridl`.

     Equivalents: PARI/GP `rnfidealtwoelt`. *)
  val idealTwoElt : t * rel_ideal -> rel_elt * rel_elt

  (* `polRed (baseNf, relPoly)` computes reduced relative defining polynomials for `L / K`.

     Equivalents: PARI/GP `rnfpolred`. *)
  val polRed : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly list

  (* `polRedAbs (baseNf, relPoly)` computes a canonical minimal relative defining polynomial for `L / K`.

     Equivalents: PARI/GP `rnfpolredabs`. *)
  val polRedAbs : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly

  (* `polRedBest (baseNf, relPoly)` computes a fast strongly reduced relative polynomial for `L / K`.

     Equivalents: PARI/GP `rnfpolredbest`. *)
  val polRedBest : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly

  (* `lllGram (baseNf, relPoly, gram)` performs relative LLL reduction on a Hermitian/Gram matrix over `K`.

     Equivalents: PARI/GP `rnflllgram`. *)
  val lllGram : Nf.t * Nf.elt PolyCtx.poly * BallLinAlg.real_mat -> pseudo_mat
end
