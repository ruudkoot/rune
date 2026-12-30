(* Artin braid groups `B_n` (`H82`) with Artin and BKL Garside normal forms,
   ultra-summit conjugacy, and Burau / Lawrence-Krammer representations.

   Supports left and right greedy normal forms (`CFP`), exact word problem,
   Elrifai-Morton / Gebhardt ultra-summit conjugacy and centralizers, and
   matrix representations over Laurent rings and arbitrary `RingCtx.ring_ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H82` (`Braid Groups`), `BraidGroup`, `CFP`,
   `LeftNormalForm`, `RightNormalForm`, `FundamentalElement`, `Infimum`,
   `Supremum`, `CanonicalLength`, `Cycle`, `Decycle`, `UltraSummitSet`,
   `IsConjugate`, `Centralizer`, `InducedPermutation`, `BurauRepresentation`,
   `LawrenceKrammerRepresentation`. *)
signature BRAID_GROUP =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Choice of Garside presentation for `B_n`. *)
  datatype presentation =
      Artin   (* Classic Artin presentation with `n - 1` generators `sigma_1, ..., sigma_{n-1}` and half-twist `Delta`. *)
    | Bkl     (* Birman-Ko-Lee dual presentation with band generators `a_{i,j}` and `delta`. *)

  (* Immutable braid group parent `B_n` on `n >= 2` strands. *)
  type t

  (* Immutable braid element stored in canonical left-greedy Garside normal form. *)
  eqtype braid

  (* Canonical Garside normal form `Delta^infimum * p_1 * ... * p_k` (canonical simple factors as permutations). *)
  type garside_nf = {
    infimum : int,
    factors : Perm.t list
  }

  (* Sparse Laurent polynomial in `Z[t, t^-1]` as strictly ascending `(exponent, nonzeroCoeff)` pairs. *)
  type laurent_poly = (int * IntInf.int) list

  (* Sparse bivariate Laurent polynomial in `Z[q, q^-1, t, t^-1]` as sorted `(qExp, tExp, nonzeroCoeff)` triples. *)
  type laurent2_poly = (int * int * IntInf.int) list

  (* ---- Construction and normal forms ---- *)

  (* `make (n, pres)` creates the braid group `B_n` (`n >= 2`) using presentation `pres`.

     Raises: `MathError.Error` with `Domain` if `n < 2`.

     Equivalents: Magma V2.30 `BraidGroup(n)`. *)
  val make : int * presentation -> t

  (* `strands g` returns the strand count `n`. *)
  val strands : t -> int

  (* `presentationKind g` returns `Artin` or `Bkl`. *)
  val presentationKind : t -> presentation

  (* `identity g` returns the trivial braid in `g`. *)
  val identity : t -> braid

  (* `fundamentalElement g` returns the Garside element `Delta` (Artin) or `delta` (BKL) of `g`.

     Equivalents: Magma V2.30 `FundamentalElement`. *)
  val fundamentalElement : t -> braid

  (* `artinGenerator (g, i)` returns the standard generator `sigma_i` (`1 <= i < strands g`).

     Raises: `MathError.Error` with `Domain` if `i < 1` or `i >= strands g`. *)
  val artinGenerator : t * int -> braid

  (* `artinGenerators g` returns `[sigma_1, ..., sigma_{n-1}]`. *)
  val artinGenerators : t -> braid list

  (* `bklGenerator (g, i, j)` returns the BKL band generator `a_{i,j}` (`1 <= i < j <= strands g`).

     Raises: `MathError.Error` with `Domain` if `i < 1`, `j <= i`, or `j > strands g`. *)
  val bklGenerator : t * int * int -> braid

  (* `fromArtinWord (g, word)` constructs a braid from signed 1-based Artin generator word `word`.

     Raises: `MathError.Error` with `Domain` if any entry is `0` or `|entry| >= strands g`. *)
  val fromArtinWord : t * int vector -> braid

  (* `toArtinWord (g, b)` returns a signed 1-based Artin generator word representing `b`. *)
  val toArtinWord : t * braid -> int vector

  (* `leftNormalForm (g, b)` extracts the canonical left-greedy Garside normal form of `b`.

     Equivalents: Magma V2.30 `CFP`, `LeftNormalForm`. *)
  val leftNormalForm : t * braid -> garside_nf

  (* `rightNormalForm (g, b)` extracts the canonical right-greedy Garside normal form of `b`.

     Equivalents: Magma V2.30 `RightNormalForm`. *)
  val rightNormalForm : t * braid -> garside_nf

  (* `infimum (g, b)` returns the Garside infimum `inf(b)`.

     Equivalents: Magma V2.30 `Infimum`. *)
  val infimum : t * braid -> int

  (* `supremum (g, b)` returns the Garside supremum `sup(b) = inf(b) + canonicalLength(b)`.

     Equivalents: Magma V2.30 `Supremum`. *)
  val supremum : t * braid -> int

  (* `canonicalLength (g, b)` returns the number of canonical simple factors `sup(b) - inf(b)`.

     Equivalents: Magma V2.30 `CanonicalLength`. *)
  val canonicalLength : t * braid -> int

  (* ---- Braid arithmetic and permutation projection ---- *)

  (* `mul (g, a, b)` multiplies braids `a * b` in `g`. *)
  val mul : t * braid * braid -> braid

  (* `inv (g, a)` computes `a^-1` in `g`. *)
  val inv : t * braid -> braid

  (* `pow (g, a, k)` computes `a^k` in `g`. *)
  val pow : t * braid * IntInf.int -> braid

  (* `conjugate (g, a, b)` computes `b^-1 * a * b` in `g`. *)
  val conjugate : t * braid * braid -> braid

  (* `commutator (g, a, b)` computes `a^-1 * b^-1 * a * b` in `g`. *)
  val commutator : t * braid * braid -> braid

  (* `inducedPerm (g, b)` computes the natural projection of `b` into the symmetric group `S_n`.

     Equivalents: Magma V2.30 `InducedPermutation`. *)
  val inducedPerm : t * braid -> Perm.t

  (* `isPure (g, b)` returns `true` iff `inducedPerm (g, b)` is the identity permutation. *)
  val isPure : t * braid -> bool

  (* `groupCtx g` exposes `g` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : t -> braid RingCtx.group_ctx

  (* ---- Ultra-summit conjugacy and centralizer (Elrifai-Morton / Gebhardt) ---- *)

  (* `cycling (g, b)` performs one Garside cycling step returning `(cycled, conjugator)`.

     Equivalents: Magma V2.30 `Cycle`. *)
  val cycling : t * braid -> braid * braid

  (* `decycling (g, b)` performs one Garside decycling step returning `(decycled, conjugator)`.

     Equivalents: Magma V2.30 `Decycle`. *)
  val decycling : t * braid -> braid * braid

  (* `ultraSummitSet bdg (g, b)` computes Gebhardt's ultra-summit set of `b` within `bdg`.

     Equivalents: Magma V2.30 `UltraSummitSet`. *)
  val ultraSummitSet : budget -> t * braid -> (braid list, int) MathError.decision

  (* `isConjugate bdg (g, u, v)` solves the conjugacy search problem returning `Decided (SOME c)` with `c^-1 * u * c = v`, `Decided NONE`, or `Undetermined`.

     Equivalents: Magma V2.30 `IsConjugate` on `GrpBrd`. *)
  val isConjugate : budget -> t * braid * braid -> (braid option, int) MathError.decision

  (* `centralizer bdg (g, b)` computes a generating set of `C_{B_n}(b)` from the ultra-summit graph.

     Equivalents: Magma V2.30 `Centralizer` on `GrpBrd`. *)
  val centralizer : budget -> t * braid -> (braid list, int) MathError.decision

  (* ---- Burau and Lawrence-Krammer matrix representations ---- *)

  (* `burauLaurent {reduced} (g, b)` evaluates the unreduced (`n x n`) or reduced (`(n-1) x (n-1)`) Burau matrix over `Z[t, t^-1]`.

     Equivalents: Magma V2.30 `BurauRepresentation`. *)
  val burauLaurent : {reduced : bool} -> t * braid -> laurent_poly MatCtx.mat

  (* `burauAt {reduced} ctx (g, b, tVal)` evaluates the Burau representation specialized at unit `tVal` in `ctx`.

     Raises: `MathError.Error` with `DivByZero` if `tVal` is not invertible in `ctx`. *)
  val burauAt : {reduced : bool} -> 'a RingCtx.ring_ctx -> t * braid * 'a -> 'a MatCtx.mat

  (* `lawrenceKrammerLaurent (g, b)` evaluates the faithful Lawrence-Krammer matrix over `Z[q^+-1, t^+-1]`.

     Equivalents: Magma V2.30 `LawrenceKrammerRepresentation`. *)
  val lawrenceKrammerLaurent : t * braid -> laurent2_poly MatCtx.mat

  (* `lawrenceKrammerAt ctx (g, b, qVal, tVal)` evaluates Lawrence-Krammer specialized at units `(qVal, tVal)` in `ctx`.

     Raises: `MathError.Error` with `DivByZero` if `qVal` or `tVal` is not invertible in `ctx`. *)
  val lawrenceKrammerAt : 'a RingCtx.ring_ctx -> t * braid * 'a * 'a -> 'a MatCtx.mat
end
