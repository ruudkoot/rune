(* Typed Magma V2.30 mod-`p` Galois representation facade (`H102`), wrapping
   `MODP_GAL_REP` Breuil-Kisin modules, etale `phi`-modules, Wach modules,
   Fontaine-Laffaille modules, and crystalline/semistable reductions mod `p`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H102` (`Mod p Galois Representations`),
   `KisinModule`, `PhiModule`, `WachModule`, `FontaineLaffailleModule`,
   `ReductionModP`, `TameInertiaWeights`, `NewtonSlopes`. *)
signature MAGMA_MODP_GAL_REP =
sig
  (* ---- Types ---- *)

  (* Explicit algebra and representation budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Breuil-Kisin ring (`MODP_GAL_REP.kisin_ring`, refined via `where type`). *)
  type kisin_ring

  (* Breuil-Kisin series (`MODP_GAL_REP.kisin_series`, refined via `where type`). *)
  type kisin_series

  (* Breuil-Kisin module (`MODP_GAL_REP.bk_module`, refined via `where type`). *)
  type bk_module

  (* Etale `phi`-module (`MODP_GAL_REP.phi_module`, refined via `where type`). *)
  type phi_module

  (* Wach module (`MODP_GAL_REP.wach_module`, refined via `where type`). *)
  type wach_module

  (* Fontaine-Laffaille module (`MODP_GAL_REP.fl_module`, refined via `where type`). *)
  type fl_module

  (* Mod-`p` local Galois representation (`MODP_GAL_REP.modp_gal_rep`, refined via `where type`). *)
  type modp_rep

  (* Crystalline/semistable input specification matching `MODP_GAL_REP.crystalline_spec`. *)
  type crystalline_spec = {
    prime : IntInf.int,
    inertiaDeg : int,
    hodgeTateWeights : int list,
    frobCharPoly : Padic.t PolyCtx.poly,
    lInvariantOpt : Padic.t option
  }

  (* ---- Breuil-Kisin, Wach, Fontaine-Laffaille, and mod-p reduction intrinsics ---- *)

  (* `KisinRing {localField, pPrec, uPrec}` constructs truncated `W(k)[[u]]` for `localField`. *)
  val KisinRing : {localField : LocalField.field, pPrec : int, uPrec : int} -> kisin_ring

  (* `KisinModule {ring, rank, height, frobMat}` validates finite `E(u)`-height and constructs a Breuil-Kisin module. *)
  val KisinModule : {ring : kisin_ring, rank : int, height : int, frobMat : kisin_series MatCtx.mat} -> bk_module

  (* `PhiModuleFromKisin m` reduces Breuil-Kisin module `m` mod `p` and inverts `u` to form its etale `phi`-module. *)
  val PhiModuleFromKisin : bk_module -> phi_module

  (* `NewtonSlopes m` computes the Frobenius-Newton `(slope, multiplicity)` polygon of etale `phi`-module `m`. *)
  val NewtonSlopes : phi_module -> (Rational.t * int) list

  (* `WachModule args` constructs a validated Wach module over `W(k)[[pi]]`. *)
  val WachModule : {
    prime : IntInf.int,
    inertiaDeg : int,
    pPrec : int,
    uPrec : int,
    rank : int,
    height : int,
    frobMat : kisin_series MatCtx.mat,
    gammaMat : kisin_series MatCtx.mat
  } -> wach_module

  (* `FontaineLaffailleModule args` builds a validated Fontaine-Laffaille module for weights of spread `< p - 1`. *)
  val FontaineLaffailleModule : {
    prime : IntInf.int,
    inertiaDeg : int,
    pPrec : int,
    dim : int,
    weights : int list,
    phiDivMats : GaloisRing.elt MatCtx.mat list
  } -> fl_module

  (* `TameInertiaWeights m` extracts the tame inertial fundamental-character weights of `m`. *)
  val TameInertiaWeights : fl_module -> int list

  (* `ReductionModP bdg spec` computes the semisimplified mod-`p` reduction of crystalline/semistable `spec`. *)
  val ReductionModP : budget -> crystalline_spec -> modp_rep

  (* `IsIrreducible r` tests whether `r` is irreducible over `F_p-bar`. *)
  val IsIrreducible : modp_rep -> bool

  (* `RepTameWeights r` returns all tame inertial Serre weights of `r`. *)
  val RepTameWeights : modp_rep -> int list
end
