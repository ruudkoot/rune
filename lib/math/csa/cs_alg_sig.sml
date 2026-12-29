(* Central simple, cyclic, and quaternion algebras over number fields:
   Hasse invariants, Schur index, ramified places, splitting and Skolem-Noether
   isomorphisms, Eichler orders, residue reductions (`algmodpr`), and full
   order/lattice arithmetic (`alglat*`).

   Area: Mathematics

   Equivalents: PARI/GP `alginit`, `algdegree`, `algdisc`, `algaut`, `algb`,
   `algbasis`, `alginvbasis`, `algrelmultable`, `algalgtobasis`,
   `algbasistoalg`, `algeltfromnf`, `algisquatalg`, `algquattobasis`,
   `algbasistoquat`, `alghasse`, `alghassef`, `alghassei`, `algindex`,
   `algisramified`, `algramifiedplaces`, `algissplit`, `algsplit`,
   `algsplittingdata`, `algsplittingfield`, `algskolemnoether`,
   `algeichlerbasis`, `algmakeintegral`, `algnewprec`, `algmodprinit`,
   `algmodpr`, `algmodprlift`, `alglatadd`, `alglatcontains`, `alglatelement`,
   `alglathnf`, `alglatindex`, `alglatinter`, `alglatlefttransporter`,
   `alglatrighttransporter`, `alglatmul`, `alglatsubset`; Magma `AlgAss`,
   `AlgQuat`. *)
signature CS_ALG =
sig
  (* ---- Types ---- *)

  (* Central simple / cyclic / quaternion algebra `A` over a center number field `K` with a maximal order `O_A`. *)
  type t

  (* Element in algebraic (cyclic) or `Z`-basis coordinates of `O_A`. *)
  eqtype elt

  (* Full `Z`-lattice (or fractional order/ideal) inside `A` stored in HNF. *)
  eqtype lattice

  (* Residue algebra reduction `O_A / pr * O_A` (`algmodprinit`). *)
  type modpr

  (* Place of center field `K` (finite prime ideal or 0-based real embedding index). *)
  datatype place =
      FinitePlace of Nf.prime_ideal    (* Finite prime ideal `pr` of `O_K`. *)
    | RealPlace of int                 (* 0-based real embedding index in `[0, r1)`. *)

  (* ---- Initialization (cyclic, quaternion, and Hasse-invariant) ---- *)

  (* `initCyclic {center, relPoly, aut, b, maxOrder}` constructs cyclic algebra `(L/K, aut, b)`.

     Equivalents: PARI/GP `alginit(nf, [P, aut, b])`. *)
  val initCyclic : {center : Nf.t, relPoly : Nf.elt PolyCtx.poly, aut : Nf.elt PolyCtx.poly, b : Nf.elt, maxOrder : bool} -> t

  (* `initQuaternion {center, a, b, maxOrder}` constructs quaternion algebra `(a, b)_K`.

     Equivalents: PARI/GP `alginit(nf, [a, b])`. *)
  val initQuaternion : {center : Nf.t, a : Nf.elt, b : Nf.elt, maxOrder : bool} -> t

  (* `initFromHasse {center, degree, finiteHasse, realHasse, maxOrder}` constructs a CSA over `center` with prescribed local Hasse invariants.

     Equivalents: PARI/GP `alginit(nf, [d, hf, hi])`. *)
  val initFromHasse : {center : Nf.t, degree : int, finiteHasse : (Nf.prime_ideal * int) list, realHasse : int vector, maxOrder : bool} -> t

  (* `newPrec (a, prec)` increases numerical precision of the underlying center/splitting fields of `a`.

     Equivalents: PARI/GP `algnewprec`. *)
  val newPrec : t * int -> t

  (* ---- Structure invariants, bases, and conversions ---- *)

  (* `centerNf a` returns the center number field `K`. *)
  val centerNf : t -> Nf.t

  (* `degree a` returns the degree `d` (`dim_K A = d^2`).

     Equivalents: PARI/GP `algdegree`. *)
  val degree : t -> int

  (* `disc a` returns the discriminant of the maximal order `O_A`.

     Equivalents: PARI/GP `algdisc`. *)
  val disc : t -> IntInf.int

  (* `aut a` returns the cyclic Galois automorphism `sigma` of `L/K`.

     Equivalents: PARI/GP `algaut`. *)
  val aut : t -> Nf.elt PolyCtx.poly

  (* `bElem a` returns the cyclic parameter `b in K^*`.

     Equivalents: PARI/GP `algb`. *)
  val bElem : t -> Nf.elt

  (* `basis a` returns the `Z`-basis matrix of the maximal order `O_A`.

     Equivalents: PARI/GP `algbasis`. *)
  val basis : t -> RatMat.t

  (* `invBasis a` returns the inverse of `basis a`.

     Equivalents: PARI/GP `alginvbasis`. *)
  val invBasis : t -> RatMat.t

  (* `relMulTable a` returns the relative multiplication table of `A` over its center `K`.

     Equivalents: PARI/GP `algrelmultable`. *)
  val relMulTable : t -> Nf.elt vector vector vector

  (* `algToBasis (a, x)` converts cyclic/algebraic element `x` into `O_A` basis coordinates.

     Equivalents: PARI/GP `algalgtobasis`. *)
  val algToBasis : t * elt -> Rational.t vector

  (* `basisToAlg (a, coords)` converts `O_A` basis coordinates back to algebraic form.

     Equivalents: PARI/GP `algbasistoalg`. *)
  val basisToAlg : t * Rational.t vector -> elt

  (* `eltFromNf (a, x)` embeds a center-field element `x in K` into `A`.

     Equivalents: PARI/GP `algeltfromnf`. *)
  val eltFromNf : t * Nf.elt -> elt

  (* `isQuatAlg a` returns `SOME (x, y)` if `a` is isomorphic to quaternion algebra `(x, y)_K`, else `NONE`.

     Equivalents: PARI/GP `algisquatalg`. *)
  val isQuatAlg : t -> (Nf.elt * Nf.elt) option

  (* `quatToBasis (a, qCoords)` converts quaternion `(1, i, j, k)` coordinates to `O_A` basis.

     Equivalents: PARI/GP `algquattobasis`. *)
  val quatToBasis : t * Nf.elt vector -> Rational.t vector

  (* `basisToQuat (a, coords)` converts `O_A` basis coordinates to quaternion `(1, i, j, k)` coordinates.

     Equivalents: PARI/GP `algbasistoquat`. *)
  val basisToQuat : t * Rational.t vector -> Nf.elt vector

  (* `makeIntegral (mulTables, maxOrder)` constructs an integral multiplication table representation.

     Equivalents: PARI/GP `algmakeintegral`. *)
  val makeIntegral : RatMat.t vector * bool -> IntMat.t vector * IntInf.int

  (* ---- Element arithmetic, norms, traces, and characteristic polynomials ---- *)

  (* `zero a` returns the additive identity `0` of `a`. *)
  val zero : t -> elt

  (* `one a` returns the multiplicative identity `1` of `a`. *)
  val one : t -> elt

  (* `add (a, x, y)` returns `x + y` in `a`.

     Equivalents: PARI/GP `algadd`. *)
  val add : t * elt * elt -> elt

  (* `sub (a, x, y)` returns `x - y` in `a`.

     Equivalents: PARI/GP `algsub`. *)
  val sub : t * elt * elt -> elt

  (* `neg (a, x)` returns `-x` in `a`.

     Equivalents: PARI/GP `algneg`. *)
  val neg : t * elt -> elt

  (* `mul (a, x, y)` returns `x * y` in `a`.

     Equivalents: PARI/GP `algmul`. *)
  val mul : t * elt * elt -> elt

  (* `sqr (a, x)` returns `x^2` in `a`.

     Equivalents: PARI/GP `algsqr`. *)
  val sqr : t * elt -> elt

  (* `pow (a, x, n)` returns `x^n` in `a` for signed integer `n`.

     Equivalents: PARI/GP `algpow`. *)
  val pow : t * elt * IntInf.int -> elt

  (* `invOpt (a, x)` returns `SOME (x^-1)` if `x` is invertible in `a`, else `NONE`.

     Equivalents: PARI/GP `alginv`, `algisinv`. *)
  val invOpt : t * elt -> elt option

  (* `norm (a, x)` returns the reduced norm `nrd_{A/K}(x) in K`.

     Equivalents: PARI/GP `algnorm`. *)
  val norm : t * elt -> Nf.elt

  (* `trace (a, x)` returns the reduced trace `trd_{A/K}(x) in K`.

     Equivalents: PARI/GP `algtrace`. *)
  val trace : t * elt -> Nf.elt

  (* `charPoly (a, x)` returns the reduced characteristic polynomial of `x` over `K`.

     Equivalents: PARI/GP `algcharpoly`. *)
  val charPoly : t * elt -> Nf.elt PolyCtx.poly

  (* ---- Hasse invariants, splitting, Skolem-Noether, Eichler orders, and `modpr` ---- *)

  (* `hasse (a, pl)` computes the local Hasse invariant `inv_pl(A) in Q/Z` at place `pl`.

     Equivalents: PARI/GP `alghasse`. *)
  val hasse : t * place -> Rational.t

  (* `hasseFinite a` returns all non-trivial finite-place Hasse invariants `[(pr, h_pr)]`.

     Equivalents: PARI/GP `alghassef`. *)
  val hasseFinite : t -> (Nf.prime_ideal * Rational.t) list

  (* `hasseInf a` returns the Hasse invariants at all real embeddings of `K`.

     Equivalents: PARI/GP `alghassei`. *)
  val hasseInf : t -> Rational.t vector

  (* `index (a, plOpt)` returns the global Schur index (when `NONE`) or local index at `pl` (when `SOME pl`).

     Equivalents: PARI/GP `algindex`. *)
  val index : t * place option -> int

  (* `isRamified (a, pl)` returns `true` iff `A` is ramified at `pl`.

     Equivalents: PARI/GP `algisramified`. *)
  val isRamified : t * place -> bool

  (* `ramifiedPlaces a` lists all finite and infinite places where `A` ramifies.

     Equivalents: PARI/GP `algramifiedplaces`. *)
  val ramifiedPlaces : t -> place list

  (* `isSplit a` returns `true` iff `A ~= M_d(K)` is globally split.

     Equivalents: PARI/GP `algissplit`. *)
  val isSplit : t -> bool

  (* `split a` computes an explicit isomorphism `A -> M_d(K)` when `A` is split, or `NONE`.

     Equivalents: PARI/GP `algsplit`. *)
  val split : t -> (elt -> Nf.elt vector vector) option

  (* `splittingData a` returns the cyclic splitting extension data `(L, sigma, b)`.

     Equivalents: PARI/GP `algsplittingdata`. *)
  val splittingData : t -> Rnf.t * Nf.elt PolyCtx.poly * Nf.elt

  (* `splittingField a` returns the cyclic splitting field `L` of `A`.

     Equivalents: PARI/GP `algsplittingfield`. *)
  val splittingField : t -> Rnf.t

  (* `skolemNoether (a, subAlgEmbed)` finds an invertible `u in A^*` realizing an automorphism/embedding by conjugation `x |-> u*x*u^-1`.

     Equivalents: PARI/GP `algskolemnoether`. *)
  val skolemNoether : t * (elt -> elt) -> elt

  (* `eichlerBasis (a, levelIdeal)` computes a basis of an Eichler order of level `levelIdeal` inside `O_A`.

     Equivalents: PARI/GP `algeichlerbasis`. *)
  val eichlerBasis : t * Ideal.t -> lattice

  (* `modPrInit (a, pr)` initializes the residue matrix algebra `O_A / pr * O_A ~= M_d(F_q)` at unramified `pr`.

     Equivalents: PARI/GP `algmodprinit`. *)
  val modPrInit : t * Nf.prime_ideal -> modpr

  (* `modPr (a, x, mp)` reduces an integral element `x in O_A` into `M_d(F_q)`.

     Equivalents: PARI/GP `algmodpr`. *)
  val modPr : t * elt * modpr -> FiniteField.elt vector vector

  (* `modPrLift (a, m, mp)` lifts a matrix in `M_d(F_q)` back to `O_A`.

     Equivalents: PARI/GP `algmodprlift`. *)
  val modPrLift : t * FiniteField.elt vector vector * modpr -> elt

  (* ---- Lattice and order arithmetic (`alglat*`) ---- *)

  (* `latHnf (a, mat)` constructs a canonical HNF `Z`-lattice in `A` from column generators.

     Equivalents: PARI/GP `alglathnf`. *)
  val latHnf : t * RatMat.t -> lattice

  (* `latAdd (a, l1, l2)` returns the sum lattice `l1 + l2`.

     Equivalents: PARI/GP `alglatadd`. *)
  val latAdd : t * lattice * lattice -> lattice

  (* `latInter (a, l1, l2)` returns the intersection lattice `l1 cap l2`.

     Equivalents: PARI/GP `alglatinter`. *)
  val latInter : t * lattice * lattice -> lattice

  (* `latMul (a, l1, l2)` returns the product lattice `l1 * l2`.

     Equivalents: PARI/GP `alglatmul`. *)
  val latMul : t * lattice * lattice -> lattice

  (* `latContains (a, l, x)` tests membership `x in l`, returning `SOME coords` if so.

     Equivalents: PARI/GP `alglatcontains`. *)
  val latContains : t * lattice * elt -> IntInf.int vector option

  (* `latElement (a, l, coords)` reconstructs the element of `l` from integer lattice coordinates.

     Equivalents: PARI/GP `alglatelement`. *)
  val latElement : t * lattice * IntInf.int vector -> elt

  (* `latIndex (a, l1, l2)` computes the generalized index `[l2 : l1] = det(l1) / det(l2) in Q_{>0}`.

     Equivalents: PARI/GP `alglatindex`. *)
  val latIndex : t * lattice * lattice -> Rational.t

  (* `latSubset (a, l1, l2)` returns `SOME index` if `l1 <= l2`, else `NONE`.

     Equivalents: PARI/GP `alglatsubset`. *)
  val latSubset : t * lattice * lattice -> IntInf.int option

  (* `latLeftTransporter (a, l1, l2)` computes `{x in A : x * l2 <= l1}` (left order when `l1 = l2`).

     Equivalents: PARI/GP `alglatlefttransporter`. *)
  val latLeftTransporter : t * lattice * lattice -> lattice

  (* `latRightTransporter (a, l1, l2)` computes `{x in A : l2 * x <= l1}` (right order when `l1 = l2`).

     Equivalents: PARI/GP `alglatrighttransporter`. *)
  val latRightTransporter : t * lattice * lattice -> lattice

  (* ---- Relative quaternion hook for `AssocAlg` ---- *)

  (* Pure number-field hook for `AssocAlg.isDivisionWithHook` and `AssocAlg.isIsomWithHook` on relative quaternion algebras.

     Handles algebras with number-field center (`dim Z > 1`, `d = 4 * dim Z`). *)
  val relQuatHook : AssocAlg.rel_quat_hook
end
