(* Faugere-Gianni-Lazard-Mora (FGLM) exact linear-algebra Groebner basis order
   conversion for zero-dimensional polynomial ideals, converting a `GrevLex`
   Groebner basis to `Lex` or any target global monomial order in `O(n D^3)`.

   Area: Mathematics

   Equivalents: Magma `GroebnerBasis` (FGLM conversion); Singular `fglm`;
   SageMath `Ideal.transformed_basis`. *)
signature FGLM =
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

  (* Outcome of FGLM basis conversion including quotient basis and multiplication matrices. *)
  type 'a fglm_result = {
    basis : 'a GroebnerCtx.poly list,
    normalMonos : MPoly.mono list,
    quotientDim : int,
    multMatrices : 'a MatCtx.mat vector
  }

  (* `isZeroDimensional gb` tests whether the ideal `<gb>` has finite vector-space dimension `dim_K K[x]/<gb> < oo`. *)
  val isZeroDimensional : 'a GroebnerCtx.poly list -> bool

  (* `quotientBasis gb` enumerates the standard monomial basis of `K[x]/<gb>`, returning `NONE` if positive-dimensional. *)
  val quotientBasis : 'a GroebnerCtx.poly list -> MPoly.mono list option

  (* `convert bdg fctx {sourceGb, targetOrder}` converts zero-dimensional Groebner basis `sourceGb` to `targetOrder` via FGLM.

     Raises: `MathError.Error` with `Domain` if `sourceGb` is not zero-dimensional or `targetOrder` is not global.

     Equivalents: Singular `fglm`. *)
  val convert :
      budget -> 'a RingCtx.field_ctx
      -> {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order}
      -> ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision

  (* `convertToLex bdg fctx sourceGb` converts zero-dimensional Groebner basis `sourceGb` directly to pure `Lex` order.

     Raises: `MathError.Error` with `Domain` if `sourceGb` is not zero-dimensional. *)
  val convertToLex :
      budget -> 'a RingCtx.field_ctx -> 'a GroebnerCtx.poly list
      -> ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision
end
