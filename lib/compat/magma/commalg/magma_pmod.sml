(* Typed Magma V2.30 multivariate polynomial module facade (`H119`: `ModMPol`),
   dispatching directly to `PModule`.

   Implements: MAGMA_PMOD *)
structure MagmaPMod :> MAGMA_PMOD =
struct
  type 'a mod_mpol = 'a PModule.pmodule

  type betti_table = {
    minShift : int,
    maxShift : int,
    maxHomDeg : int,
    entries : int vector vector
  }

  type 'a free_res = {
    ranks : int vector,
    shifts : int vector vector,
    differentials : 'a MPoly.mpoly vector vector vector,
    betti : betti_table,
    isMinimal : bool
  }

  fun FreeModule (fctx : 'a RingCtx.field_ctx, vars : string vector, shifts : int vector)
        : 'a mod_mpol =
    PModule.free (fctx, {vars = vars}, PModule.TOP GroebnerCtx.GrevLex, shifts)

  fun Submodule (m : 'a mod_mpol, gens : 'a MPoly.mpoly vector list) : 'a mod_mpol =
    PModule.submodule (m, gens)

  fun QuotientModule (m : 'a mod_mpol, rels : 'a MPoly.mpoly vector list) : 'a mod_mpol =
    PModule.quotient (m, rels)

  fun SyzygyModule (bdg : MathBudget.t, m : 'a mod_mpol)
        : ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.syzygyModule (CommAlgBudget.fromMathBudget bdg) m

  fun MinimalFreeResolution (bdg : MathBudget.t, m : 'a mod_mpol)
        : ('a free_res, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.minimalFreeResolution (CommAlgBudget.fromMathBudget bdg) m

  fun BettiTable (bdg : MathBudget.t, m : 'a mod_mpol)
        : (betti_table, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.bettiTable (CommAlgBudget.fromMathBudget bdg) m

  fun Regularity (bdg : MathBudget.t, m : 'a mod_mpol)
        : (int, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.regularity (CommAlgBudget.fromMathBudget bdg) m

  fun HomologicalDimension (bdg : MathBudget.t, m : 'a mod_mpol)
        : (int, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.projectiveDimension (CommAlgBudget.fromMathBudget bdg) m

  fun Depth (bdg : MathBudget.t, m : 'a mod_mpol)
        : (int, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.depth (CommAlgBudget.fromMathBudget bdg) m

  fun Hom (bdg : MathBudget.t, m : 'a mod_mpol, n : 'a mod_mpol)
        : ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.homModule (CommAlgBudget.fromMathBudget bdg) (m, n)

  fun Ext (bdg : MathBudget.t, k : int, m : 'a mod_mpol, n : 'a mod_mpol)
        : ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.extModule (CommAlgBudget.fromMathBudget bdg) (k, m, n)

  fun Tor (bdg : MathBudget.t, k : int, m : 'a mod_mpol, n : 'a mod_mpol)
        : ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.torModule (CommAlgBudget.fromMathBudget bdg) (k, m, n)

  fun Annihilator (bdg : MathBudget.t, m : 'a mod_mpol)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.annihilator (CommAlgBudget.fromMathBudget bdg) m

  fun FittingIdeal (bdg : MathBudget.t, m : 'a mod_mpol, k : int)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision =
    PModule.fittingIdeal (CommAlgBudget.fromMathBudget bdg) (m, k)
end
