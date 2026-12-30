(* Typed Magma V2.30 Lie representation compatibility facade (`H114`:
   `MagmaLieReps`), wrapping `LIE_REPS` for highest-weight modules, Weyl
   dimension, Freudenthal multiplicities, tensor/plethysm/branching rules, and
   crystals.

   Area: Mathematics

   Equivalents: Magma V2.30 `H114` (`Representations of Lie Groups and
   Algebras`), `HighestWeightModule`, `HighestWeightRepresentation`,
   `RepresentationDimension`, `DominantWeights`, `WeightMultiplicity`,
   `Weights`, `LieRepresentationDecomposition`, `TensorProduct`, `DirectSum`,
   `Dual`, `AdamsOperator`, `SymmetricPower`, `ExteriorPower`, `Plethysm`,
   `Branch`, `CrystalGraph`. *)
signature MAGMA_LIE_REPS =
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
  type root_dtm

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Integral weight in fundamental-weight coordinates matching `LIE_REPS.weight`. *)
  type weight = IntInf.int vector

  (* Weight multiplicity record matching `LIE_REPS.weight_mult`. *)
  type weight_mult = {
    weight : weight,
    mult : IntInf.int
  }

  (* Formal representation decomposition handle (`LIE_REPS.rep_decomp`, refined via `where type`). *)
  type rep_decomp

  (* Explicit highest-weight module handle (`LIE_REPS.hw_module`, refined via `where type`). *)
  type 'k hw_module

  (* Subalgebra embedding handle (`LIE_REPS.subalgebra_embedding`, refined via `where type`). *)
  type subalgebra_embedding

  (* Crystal graph handle (`LIE_REPS.crystal_graph`, refined via `where type`). *)
  type crystal_graph

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Dimensions, weights, decompositions, plethysm, branching, and crystals ---- *)

  (* `RepresentationDimension (rd, lambda)` returns exact `dim V(lambda)` via the Weyl dimension formula.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `RepresentationDimension`. *)
  val RepresentationDimension : root_dtm * weight -> IntInf.int

  (* `DominantWeights bdg (rd, lambda)` computes dominant weights and exact Freudenthal multiplicities of `V(lambda)`. *)
  val DominantWeights : budget -> root_dtm * weight -> (weight_mult list, weight_mult list) MathError.decision

  (* `WeightMultiplicity bdg (rd, lambda, mu)` computes exact Freudenthal multiplicity of `mu` in `V(lambda)`. *)
  val WeightMultiplicity : budget -> root_dtm * weight * weight -> (IntInf.int, int) MathError.decision

  (* `Weights bdg (rd, lambda)` enumerates all weights of `V(lambda)` with exact multiplicities. *)
  val Weights : budget -> root_dtm * weight -> (weight_mult list, weight_mult list) MathError.decision

  (* `LieRepresentationDecomposition (rd, lambda)` constructs singleton formal decomposition `1 * V(lambda)`. *)
  val LieRepresentationDecomposition : root_dtm * weight -> rep_decomp

  (* `DecompositionDimension d` returns total dimension of formal decomposition `d`. *)
  val DecompositionDimension : rep_decomp -> IntInf.int

  (* `DirectSum (d1, d2)` computes `d1 (+) d2`. *)
  val DirectSum : rep_decomp * rep_decomp -> rep_decomp

  (* `Dual d` computes the contragredient dual decomposition of `d`. *)
  val Dual : rep_decomp -> rep_decomp

  (* `TensorProduct bdg (d1, d2)` decomposes `d1 (x) d2` via the Klimyk / Brauer-Klimyk formula. *)
  val TensorProduct : budget -> rep_decomp * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision

  (* `AdamsOperator bdg (d, k)` computes the `k`-th Adams operation `psi^k(d)`. *)
  val AdamsOperator : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision

  (* `SymmetricPower bdg (d, k)` decomposes `Sym^k(d)`. *)
  val SymmetricPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision

  (* `ExteriorPower bdg (d, k)` decomposes `Lambda^k(d)`. *)
  val ExteriorPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision

  (* `Plethysm bdg (d, partition)` decomposes Schur-functor plethysm `S_partition(d)`. *)
  val Plethysm : budget -> rep_decomp * int list -> (rep_decomp, rep_decomp) MathError.decision

  (* `RegularSubalgebras rd` returns Borel-de Siebenthal maximal regular subalgebra embeddings into `rd`. *)
  val RegularSubalgebras : root_dtm -> subalgebra_embedding list

  (* `MaximalSubalgebras rd` returns maximal regular and special subalgebra embeddings into `rd`. *)
  val MaximalSubalgebras : root_dtm -> subalgebra_embedding list

  (* `Branch bdg (emb, d)` branches representation decomposition `d` along subalgebra embedding `emb`. *)
  val Branch : budget -> subalgebra_embedding * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision

  (* `HighestWeightModule bdg (l, rd, lambda)` builds explicit matrix module `V(lambda)` over Lie algebra `l`. *)
  val HighestWeightModule : budget -> 'k lie_alg * root_dtm * weight -> ('k hw_module, int) MathError.decision

  (* `StandardRepresentation bdg (l, rd)` builds the natural/minimal faithful highest-weight module of `l`. *)
  val StandardRepresentation : budget -> 'k lie_alg * root_dtm -> ('k hw_module, int) MathError.decision

  (* `AdjointRepresentation (l, rd)` builds the adjoint highest-weight module of `l`. *)
  val AdjointRepresentation : 'k lie_alg * root_dtm -> 'k hw_module

  (* `CrystalGraph bdg (rd, lambda)` builds the Littelmann / Kashiwara crystal graph `B(lambda)`. *)
  val CrystalGraph : budget -> root_dtm * weight -> (crystal_graph, int) MathError.decision

  (* `CrystalE (cg, i, vId)` applies Kashiwara raising operator `e_i` to vertex `vId`. *)
  val CrystalE : crystal_graph * int * int -> int option

  (* `CrystalF (cg, i, vId)` applies Kashiwara lowering operator `f_i` to vertex `vId`. *)
  val CrystalF : crystal_graph * int * int -> int option

  (* `CrystalTensorProduct bdg (cg1, cg2)` forms the tensor product crystal `cg1 (x) cg2`. *)
  val CrystalTensorProduct : budget -> crystal_graph * crystal_graph -> (crystal_graph, int) MathError.decision
end
