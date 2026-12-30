(* Typed Magma V2.30 Groebner basis facade (`H115`: `GB`), wrapping
   `GroebnerCtx`, `F4`, `Fglm`, `GbWalk`, and `HilbertGb`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H115 (`GroebnerBasis`, `Faugere`,
   `FGLM`, `Walk`, `HilbertDriven`). *)
signature MAGMA_GB =
sig
  (* Engine selection option mirroring Magma `:` parameters (`Faugere`, `FGLM`, `Walk`, `Hilbert`). *)
  datatype gb_engine =
      AutoEngine
    | BuchbergerEngine
    | F4Engine
    | FglmEngine
    | WalkEngine
    | HilbertEngine

  (* Optional parameters for `GroebnerBasis`. *)
  type gb_options = {
    engine : gb_engine,
    budget : MathBudget.t
  }

  (* Default `GroebnerBasis` options (`AutoEngine`, `MathBudget.default`). *)
  val defaultOptions : gb_options

  (* `GroebnerBasis (opts, fctx, r, gens)` computes the reduced Groebner basis of `<gens>` in `r`.

     Equivalents: Magma V2.30 `GroebnerBasis`. *)
  val GroebnerBasis :
      gb_options * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list
      -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision

  (* `GroebnerBasisZ (opts, r, gens)` computes a strong Groebner basis of `<gens>` over `Z`.

     Equivalents: Magma V2.30 `GroebnerBasis` over `IntegerRing()`. *)
  val GroebnerBasisZ :
      gb_options * GroebnerCtx.ring * IntInf.int MPoly.mpoly list
      -> (IntInf.int MPoly.mpoly list, IntInf.int MPoly.mpoly list) MathError.decision

  (* `NormalForm (fctx, r, f, gb)` reduces `f` modulo `gb` in `r`.

     Equivalents: Magma V2.30 `NormalForm`. *)
  val NormalForm :
      'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly * 'a MPoly.mpoly list
      -> 'a MPoly.mpoly

  (* `ChangeOrder (opts, fctx, {sourceRing, sourceGb, targetOrder})` converts `sourceGb` to `targetOrder` via FGLM, Walk, or Hilbert-driven GB.

     Equivalents: Magma V2.30 `ChangeOrder`. *)
  val ChangeOrder :
      gb_options * 'a RingCtx.field_ctx
      * {sourceRing : GroebnerCtx.ring, sourceGb : 'a MPoly.mpoly list, targetOrder : GroebnerCtx.mono_order}
      -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision

  (* `EliminationIdeal (opts, fctx, r, gens, keepFromIdx)` computes the elimination ideal `<gens> cap K[x_{keepFromIdx}, ...]`.

     Equivalents: Magma V2.30 `EliminationIdeal`. *)
  val EliminationIdeal :
      gb_options * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list * int
      -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
end
