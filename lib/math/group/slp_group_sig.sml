(* Straight-line program (SLP) groups (`H85`) representing group elements as
   immutable DAGs of products, inverses, powers, conjugates, and commutators.

   Provides exact DAG construction, dead-code and common-subexpression
   compression, evaluation into any `RingCtx.group_ctx`, SLP composition, and
   homomorphisms for black-box and composition-tree constructive membership.

   Area: Mathematics

   Equivalents: Magma V2.30 `H85` (`Groups of Straight-Line Programs`),
   `SLPGroup`, `Evaluate`, `Length`, `NumberOfGenerators`; GAP 4.12.1
   `StraightLineProgram`, `ResultOfStraightLineProgram`. *)
signature SLP_GROUP =
sig
  (* ---- Types ---- *)

  (* Straight-line program parent group of fixed generator rank `n >= 0`. *)
  type group

  (* Immutable DAG straight-line program element over its parent rank. *)
  type slp

  (* Single primitive instruction node in an SLP DAG (0-based node indices). *)
  datatype step =
      Identity               (* Constant group identity element. *)
    | Gen of int             (* Input generator `i` (`0 <= i < rank`). *)
    | Inv of int             (* Inverse `node[a]^-1`. *)
    | Mul of int * int       (* Product `node[a] * node[b]`. *)
    | Pow of int * IntInf.int (* Integer power `node[a]^k`. *)
    | Conj of int * int      (* Right-action conjugate `node[b]^-1 * node[a] * node[b]`. *)
    | Comm of int * int      (* Right-action commutator `[node[a], node[b]]`. *)

  (* ---- Parent construction and inspection ---- *)

  (* `makeGroup n` creates an SLP parent group on `n` generators (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `SLPGroup`. *)
  val makeGroup : int -> group

  (* `rank g` returns the number of generators of `g`.

     Equivalents: Magma V2.30 `Ngens`. *)
  val rank : group -> int

  (* `identity g` returns the identity SLP of `g`. *)
  val identity : group -> slp

  (* `generator (g, i)` returns the `i`-th generator SLP (`1 <= i <= rank g`, 1-based).

     Raises: `MathError.Error` with `Domain` if `i < 1` or `i > rank g`. *)
  val generator : group * int -> slp

  (* `generators g` returns all `rank g` generator SLPs in order. *)
  val generators : group -> slp list

  (* `fromSteps (g, steps, outIdx)` validates and builds an acyclic SLP DAG outputting `steps[outIdx]`.

     Raises: `MathError.Error` with `Domain` if any node index references a future or out-of-range node. *)
  val fromSteps : group * step vector * int -> slp

  (* `toSteps p` exposes the validated DAG steps and output node index of `p`. *)
  val toSteps : slp -> {rank : int, steps : step vector, output : int}

  (* `slpRank p` returns the generator rank of `p`. *)
  val slpRank : slp -> int

  (* `length p` returns the number of DAG instructions in `p`.

     Equivalents: Magma V2.30 `Length`. *)
  val length : slp -> int

  (* ---- DAG algebra and compression ---- *)

  (* `mul (a, b)` constructs the DAG for `a * b`.

     Raises: `MathError.Error` with `DimensionMismatch` if generator ranks differ. *)
  val mul : slp * slp -> slp

  (* `inv a` constructs the DAG for `a^-1`. *)
  val inv : slp -> slp

  (* `pow (a, k)` constructs the DAG for `a^k`. *)
  val pow : slp * IntInf.int -> slp

  (* `conjugate (a, b)` constructs the DAG for `b^-1 * a * b`. *)
  val conjugate : slp * slp -> slp

  (* `commutator (a, b)` constructs the DAG for `a^-1 * b^-1 * a * b`. *)
  val commutator : slp * slp -> slp

  (* `compose (p, substs)` substitutes input generator `i` of `p` with `substs[i]`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length substs <> slpRank p`. *)
  val compose : slp * slp vector -> slp

  (* `compress p` eliminates dead nodes and merges identical subexpressions in `p`. *)
  val compress : slp -> slp

  (* ---- Evaluation, word conversion, and homomorphisms ---- *)

  (* `evaluate ctx (p, gens)` evaluates `p` at generator tuple `gens` in `ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length gens <> slpRank p`.

     Equivalents: Magma V2.30 `Evaluate`. *)
  val evaluate : 'g RingCtx.group_ctx -> slp * 'g vector -> 'g

  (* `evaluateMany ctx (ps, gens)` evaluates a vector of SLPs sharing common generator images `gens`. *)
  val evaluateMany : 'g RingCtx.group_ctx -> slp vector * 'g vector -> 'g vector

  (* `fromWord (g, word)` converts signed 1-based word `word` (`+i` gen, `~i` inv) into an SLP.

     Raises: `MathError.Error` with `Domain` if any entry is `0` or exceeds `rank g`. *)
  val fromWord : group * int vector -> slp

  (* `toWordOpt maxLen p` expands `p` to a signed 1-based word if its length is `<= maxLen`, else `NONE`. *)
  val toWordOpt : int -> slp -> int vector option

  (* `homFromImages (g, dst, gens)` constructs the evaluation homomorphism `slp -> dst`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length gens <> rank g`. *)
  val homFromImages : group * 'g RingCtx.group_ctx * 'g vector -> (slp, 'g) MathMap.hom
end
