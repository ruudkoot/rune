(* Faugere's F4 Groebner basis algorithm over `SparseExactCore` CSR Macaulay
   matrices, supporting arbitrary `RingCtx.field_ctx`, finite fields `F_q`,
   and modular CRT-reconstructed `Q` with exact verification.

   Area: Mathematics

   Equivalents: Magma `GroebnerBasis` (F4 engine); Singular `groebner`;
   SageMath `Ideal.groebner_basis`. *)
signature F4 =
sig
  (* Commutative algebra resource budget matching `COMM_ALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Critical-pair batch selection strategy for each F4 round. *)
  datatype selection_strategy =
      Normal        (* Select all pairs of minimal LCM degree (Faugere normal strategy). *)
    | Sugar         (* Select all pairs of minimal sugar degree. *)
    | Homogeneous   (* Homogeneous degree-by-degree selection. *)

  (* Configuration flags controlling F4 preprocessing and modular lifting. *)
  type options = {
    strategy : selection_strategy,
    useModularQ : bool,
    verifyModular : bool,
    interReduce : bool
  }

  (* Completed F4 Groebner basis and reduction statistics. *)
  type 'a stats = {
    basis : 'a GroebnerCtx.poly list,
    rounds : int,
    pairsProcessed : int,
    pairsSkipped : int,
    maxMatrixRows : int,
    maxMatrixCols : int
  }

  (* Partial F4 state returned cleanly when a budget ceiling is reached. *)
  type 'a partial = {
    partialBasis : 'a GroebnerCtx.poly list,
    rounds : int,
    pairsProcessed : int
  }

  (* Default F4 options (`Normal`, verified modular `Q`, full inter-reduction). *)
  val defaultOptions : options

  (* `groebner bdg opts fctx (r, gens)` computes the reduced Groebner basis of `<gens>` in `r` via Faugere F4.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if inputs are invalid or order is non-global.

     Equivalents: Magma `GroebnerBasis`. *)
  val groebner :
      budget -> options -> 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a GroebnerCtx.poly list
      -> ('a stats, 'a partial) MathError.decision

  (* `groebnerQ bdg opts (r, gens)` computes the reduced Groebner basis over `Q` using verified multi-prime CRT F4.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on invalid inputs. *)
  val groebnerQ :
      budget -> options -> GroebnerCtx.ring * Rational.t GroebnerCtx.poly list
      -> (Rational.t stats, Rational.t partial) MathError.decision

  (* `groebnerFiniteField bdg opts ffctx (r, gens)` computes the reduced Groebner basis over finite field `ffctx` via F4.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on invalid inputs. *)
  val groebnerFiniteField :
      budget -> options -> 'a RingCtx.finite_field_ctx -> GroebnerCtx.ring * 'a GroebnerCtx.poly list
      -> ('a stats, 'a partial) MathError.decision

  (* `symbolicPreprocess bdg fctx {ring, basis, pairs}` builds the F4 Macaulay CSR matrix and descending column monomial vector for one round.

     Raises: `MathError.Error` with `Budget` if matrix size exceeds `bdg`. *)
  val symbolicPreprocess :
      budget -> 'a RingCtx.field_ctx
      -> {ring : GroebnerCtx.ring, basis : 'a GroebnerCtx.poly list, pairs : (int * int) list}
      -> {matrix : 'a SparseExactCore.csr, colMonos : MPoly.mono vector}

  (* `reduceMacaulayMatrix bdg fctx {ring, matrix, colMonos}` computes exact sparse RREF via `SparseExactCore.echelonForm` and extracts reduced polynomials. *)
  val reduceMacaulayMatrix :
      budget -> 'a RingCtx.field_ctx
      -> {ring : GroebnerCtx.ring, matrix : 'a SparseExactCore.csr, colMonos : MPoly.mono vector}
      -> 'a GroebnerCtx.poly list
end
