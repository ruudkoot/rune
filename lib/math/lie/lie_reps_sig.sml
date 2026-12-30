(* Representations of Lie groups and Lie algebras (`H114`): highest-weight
   modules `V(lambda)`, Weyl dimension formula, Freudenthal multiplicities,
   Klimyk tensor decompositions, symmetric/exterior powers, plethysm, branching
   rules, and Kashiwara / Littelmann crystal graphs.

   All weight enumerations, tensor/plethysm expansions, explicit module
   constructions, and crystal graphs enforce `#maxWeightDim` from
   `LIE_BUDGET.t` with `MathError.decision` bounds.

   Area: Mathematics

   Equivalents: Magma V2.30 `H114` (`Representations of Lie Groups and
   Algebras`), `HighestWeightModule`, `HighestWeightRepresentation`,
   `RepresentationDimension`, `DominantWeights`, `WeightMultiplicity`,
   `Weights`, `LieRepresentationDecomposition`, `TensorProduct`,
   `SymmetricPower`, `ExteriorPower`, `AdamsOperator`, `Plethysm`, `Branch`,
   `CrystalGraph`; GAP 4.12.1 `HighestWeightModule`. *)
signature LIE_REPS =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Integral weight in fundamental-weight coordinates `[w_1, ..., w_r]`. *)
  type weight = IntInf.int vector

  (* Weight paired with its exact multiplicity inside a finite-dimensional representation. *)
  type weight_mult = {
    weight : weight,
    mult : IntInf.int
  }

  (* Formal Lie representation decomposition `sum m_i * V(lambda_i)` over `rootDatum`. *)
  type rep_decomp = {
    rootDatum : root_datum,
    summands : (weight * IntInf.int) list
  }

  (* Explicit finite-dimensional highest-weight Lie algebra module `V(highestWeight)` with generator action matrices. *)
  type 'k hw_module = {
    rootDatum : root_datum,
    field : 'k RingCtx.field_ctx,
    highestWeight : weight,
    dim : int,
    weights : weight vector,
    actionMatrices : 'k MatCtx.mat vector
  }

  (* Embedding of a regular or maximal Lie subalgebra defined by weight projection matrix `projMatrix`. *)
  type subalgebra_embedding = {
    parent : root_datum,
    sub : root_datum,
    projMatrix : IntMat.t,
    isRegular : bool,
    label : string
  }

  (* Vertex of a Littelmann / Kashiwara crystal graph `B(lambda)` with Kashiwara operators `e_i`, `f_i`. *)
  type crystal_vertex = {
    id : int,
    weight : weight,
    label : string,
    eArrows : (int * int) list,
    fArrows : (int * int) list,
    epsilon : int vector,
    phi : int vector
  }

  (* Complete Kashiwara / Littelmann crystal graph `B(highestWeight)` over `rootDatum`. *)
  type crystal_graph = {
    rootDatum : root_datum,
    highestWeight : weight,
    vertices : crystal_vertex vector
  }

  (* ---- Weyl dimension, Freudenthal multiplicities, and formal characters ---- *)

  (* `isDominant (rd, w)` returns `true` iff every fundamental-weight coordinate of `w` is non-negative. *)
  val isDominant : root_datum * weight -> bool

  (* `weylDimension (rd, lambda)` evaluates the exact Weyl dimension formula for irreducible `V(lambda)`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral for `rd`.

     Equivalents: Magma V2.30 `RepresentationDimension`. *)
  val weylDimension : root_datum * weight -> IntInf.int

  (* `casimirEigenvalue (rd, lambda)` evaluates the quadratic Casimir scalar `(lambda + 2*rho | lambda)` on `V(lambda)`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral for `rd`. *)
  val casimirEigenvalue : root_datum * weight -> Rational.t

  (* `dominantWeights bdg (rd, lambda)` computes all dominant weights of `V(lambda)` and exact Freudenthal multiplicities.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `DominantWeights`. *)
  val dominantWeights : budget -> root_datum * weight -> (weight_mult list, weight_mult list) MathError.decision

  (* `weightMultiplicity bdg (rd, lambda, mu)` computes the exact Freudenthal multiplicity of weight `mu` in `V(lambda)`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `WeightMultiplicity`. *)
  val weightMultiplicity : budget -> root_datum * weight * weight -> (IntInf.int, int) MathError.decision

  (* `allWeights bdg (rd, lambda)` enumerates every weight in `V(lambda)` (expanding Weyl orbits) with exact multiplicities.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `Weights`. *)
  val allWeights : budget -> root_datum * weight -> (weight_mult list, weight_mult list) MathError.decision

  (* `highestWeightDecomp (rd, lambda)` constructs the singleton formal decomposition `1 * V(lambda)`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `LieRepresentationDecomposition`. *)
  val highestWeightDecomp : root_datum * weight -> rep_decomp

  (* `decompDim d` computes the total exact dimension `sum m_i * dim V(lambda_i)`. *)
  val decompDim : rep_decomp -> IntInf.int

  (* `decompAdd (d1, d2)` forms the direct sum `d1 (+) d2` of formal decompositions over the same root datum.

     Raises: `MathError.Error` with `Domain` if root data differ. *)
  val decompAdd : rep_decomp * rep_decomp -> rep_decomp

  (* `decompScale (k, d)` scales all multiplicities in `d` by `k`. *)
  val decompScale : IntInf.int * rep_decomp -> rep_decomp

  (* `decompEqual (d1, d2)` tests exact equality of canonicalized formal decompositions `d1` and `d2`. *)
  val decompEqual : rep_decomp * rep_decomp -> bool

  (* `dualDecomp d` computes the contragredient dual decomposition `V(-w_0 lambda)` of `d`. *)
  val dualDecomp : rep_decomp -> rep_decomp

  (* `isSelfDual (rd, lambda)` returns `true` iff `V(lambda)` is isomorphic to its dual `V(-w_0 lambda)`. *)
  val isSelfDual : root_datum * weight -> bool

  (* `frobeniusSchurIndicator (rd, lambda)` returns `+1` (orthogonal), `~1` (symplectic), or `0` (complex/non-self-dual). *)
  val frobeniusSchurIndicator : root_datum * weight -> int

  (* ---- Tensor products (Klimyk), powers, plethysm, and branching ---- *)

  (* `tensorProduct bdg (d1, d2)` decomposes `d1 (x) d2` via the Klimyk / Brauer-Klimyk formula.

     Raises: `MathError.Error` with `Domain` if root data differ.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : budget -> rep_decomp * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision

  (* `tensorProductWeights bdg (rd, lambda, mu)` decomposes `V(lambda) (x) V(mu)` directly.

     Raises: `MathError.Error` with `Domain` if `lambda` or `mu` is not dominant integral. *)
  val tensorProductWeights :
      budget -> root_datum * weight * weight -> (rep_decomp, rep_decomp) MathError.decision

  (* `adamsOperation bdg (d, k)` applies the `k`-th Adams operation `psi^k(d)` (`k >= 1`) to formal character `d`.

     Raises: `MathError.Error` with `Domain` if `k < 1`.

     Equivalents: Magma V2.30 `AdamsOperator`. *)
  val adamsOperation : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision

  (* `symmetricPower bdg (d, k)` decomposes the `k`-th symmetric power `Sym^k(d)` (`k >= 0`).

     Raises: `MathError.Error` with `Domain` if `k < 0`.

     Equivalents: Magma V2.30 `SymmetricPower`. *)
  val symmetricPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision

  (* `exteriorPower bdg (d, k)` decomposes the `k`-th exterior power `Lambda^k(d)` (`k >= 0`).

     Raises: `MathError.Error` with `Domain` if `k < 0`.

     Equivalents: Magma V2.30 `ExteriorPower`. *)
  val exteriorPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision

  (* `plethysm bdg (d, partition)` decomposes Schur-functor plethysm `S_partition(d)` via Adams operations.

     Raises: `MathError.Error` with `Domain` if `partition` is not a valid integer partition.

     Equivalents: Magma V2.30 `Plethysm`. *)
  val plethysm : budget -> rep_decomp * int list -> (rep_decomp, rep_decomp) MathError.decision

  (* `regularSubalgebraEmbeddings rd` returns Borel-de Siebenthal maximal regular subalgebra embeddings into `rd`. *)
  val regularSubalgebraEmbeddings : root_datum -> subalgebra_embedding list

  (* `maximalSubalgebraEmbeddings rd` returns maximal regular and special subalgebra embeddings into `rd`. *)
  val maximalSubalgebraEmbeddings : root_datum -> subalgebra_embedding list

  (* `branch bdg (emb, d)` restricts `d` along subalgebra embedding `emb` and decomposes into subalgebra irreducibles.

     Raises: `MathError.Error` with `Domain` if `#rootDatum d` differs from `#parent emb`.

     Equivalents: Magma V2.30 `Branch`. *)
  val branch : budget -> subalgebra_embedding * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision

  (* `branchWeight bdg (emb, lambda)` restricts irreducible `V(lambda)` along `emb`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral for `#parent emb`. *)
  val branchWeight : budget -> subalgebra_embedding * weight -> (rep_decomp, rep_decomp) MathError.decision

  (* ---- Explicit highest-weight modules and Kashiwara / Littelmann crystal graphs ---- *)

  (* `highestWeightModule bdg (l, rd, lambda)` constructs explicit matrix module `V(lambda)` over Lie algebra `l` via UEA / Verma quotient.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `HighestWeightModule`, `HighestWeightRepresentation`. *)
  val highestWeightModule :
      budget -> 'k lie_alg * root_datum * weight -> ('k hw_module, int) MathError.decision

  (* `standardModule bdg (l, rd)` constructs the natural/minimal faithful highest-weight module of split Lie algebra `l`. *)
  val standardModule : budget -> 'k lie_alg * root_datum -> ('k hw_module, int) MathError.decision

  (* `adjointModule (l, rd)` constructs the adjoint highest-weight module of split Lie algebra `l`. *)
  val adjointModule : 'k lie_alg * root_datum -> 'k hw_module

  (* `crystalGraph bdg (rd, lambda)` constructs the Littelmann / Kashiwara crystal graph `B(lambda)` with operators `e_i`, `f_i`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `CrystalGraph`. *)
  val crystalGraph : budget -> root_datum * weight -> (crystal_graph, int) MathError.decision

  (* `crystalE (cg, i, vId)` evaluates Kashiwara raising operator `e_i` (`1 <= i <= rank`) on vertex `vId`.

     Raises: `MathError.Error` with `Domain` if `i` or `vId` is out of range. *)
  val crystalE : crystal_graph * int * int -> int option

  (* `crystalF (cg, i, vId)` evaluates Kashiwara lowering operator `f_i` (`1 <= i <= rank`) on vertex `vId`.

     Raises: `MathError.Error` with `Domain` if `i` or `vId` is out of range. *)
  val crystalF : crystal_graph * int * int -> int option

  (* `crystalTensorProduct bdg (cg1, cg2)` forms the Kashiwara tensor product crystal `cg1 (x) cg2`.

     Raises: `MathError.Error` with `Domain` if root data differ. *)
  val crystalTensorProduct : budget -> crystal_graph * crystal_graph -> (crystal_graph, int) MathError.decision

  (* `crystalHighestWeights cg` returns the weights of all highest-weight vertices (`e_i(v) = NONE` for all `i`) in `cg`. *)
  val crystalHighestWeights : crystal_graph -> weight list
end
