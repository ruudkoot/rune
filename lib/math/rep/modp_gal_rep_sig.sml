(* Mod-`p` local Galois representations (`H102`): finite-height `phi`-modules,
   Breuil-Kisin modules over `W(k)[[u]]`, Wach modules, Fontaine-Laffaille
   correspondences, and mod-`p` reductions of crystalline/semistable reps.

   Built directly over `lib/math/padic` (`Padic`, `PadicExt`, `LocalField`,
   `LocalGalRep`) and `GaloisRing` / `FiniteField` with zero mutable state.

   Area: Mathematics

   Equivalents: Magma V2.30 `H102` (`Mod p Galois Representations`),
   `KisinModule`, `PhiModule`, `WachModule`, `FontaineLaffailleModule`,
   `ReductionModP`, `TameInertiaWeights`, `NewtonSlopes`. *)
signature MODP_GAL_REP =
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

  (* Truncated Breuil-Kisin ring `S = W(k)[[u]] / (p^pPrec, u^uPrec)` with Eisenstein polynomial `E(u)`. *)
  type kisin_ring

  (* Element of `kisin_ring` stored as ascending `u`-power coefficients in `GaloisRing.elt`. *)
  type kisin_series

  (* Breuil-Kisin module `(M, phi_M)` of rank `d` and `E(u)`-height `<= h` over `kisin_ring`. *)
  type bk_module

  (* Etale `phi`-module `(M, phi_M)` of rank `d` over `k((u))` for finite residue field `k = F_{p^f}`. *)
  type phi_module

  (* Wach module `(N, phi_N, Gamma)` over `W(k)[[pi]]` for crystalline representations of `G_{K_0}`. *)
  type wach_module

  (* Fontaine-Laffaille module `(M, Fil^i M, phi_i)` over `W(k)/(p^n)` for Hodge-Tate weights of spread `< p - 1`. *)
  type fl_module

  (* Filtered `phi`-module / crystalline or semistable local representation specification over `Q_{p^f}`. *)
  type crystalline_spec = {
    prime : IntInf.int,
    inertiaDeg : int,
    hodgeTateWeights : int list,
    frobCharPoly : Padic.t PolyCtx.poly,
    lInvariantOpt : Padic.t option
  }

  (* Irreducible constituent descriptor of a semisimplified mod-`p` local Galois representation. *)
  type modp_constituent = {
    dim : int,
    tameWeights : int list,
    unramifiedEigenvalue : FiniteField.elt,
    residueField : FiniteField.field
  }

  (* Mod-`p` local Galois representation `rho_bar : G_K -> GL_d(F_p-bar)` with tame inertial weights. *)
  type modp_gal_rep

  (* ---- Breuil-Kisin ring `W(k)[[u]]` ---- *)

  (* `makeKisinRing {localField, pPrec, uPrec}` builds `W(k)[[u]]` truncated to `(pPrec, uPrec)` for `localField`.

     Raises: `MathError.Error` with `Precision` if `pPrec < 1` or `uPrec < 1`. *)
  val makeKisinRing : {localField : LocalField.field, pPrec : int, uPrec : int} -> kisin_ring

  (* `makeUnramifiedKisinRing {prime, inertiaDeg, pPrec, uPrec}` builds `W(F_{p^f})[[u]]` with `E(u) = u + p`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Precision`. *)
  val makeUnramifiedKisinRing : {prime : IntInf.int, inertiaDeg : int, pPrec : int, uPrec : int} -> kisin_ring

  (* `kisinPrime r` returns the prime `p` of `r`. *)
  val kisinPrime : kisin_ring -> IntInf.int

  (* `kisinInertiaDeg r` returns the residue extension degree `f = [k : F_p]`. *)
  val kisinInertiaDeg : kisin_ring -> int

  (* `kisinRamIndex r` returns the Eisenstein degree `e = deg E(u)`. *)
  val kisinRamIndex : kisin_ring -> int

  (* `kisinCoeffRing r` returns the truncated Witt ring `W(k)/(p^pPrec)` as a `GaloisRing.ring`. *)
  val kisinCoeffRing : kisin_ring -> GaloisRing.ring

  (* `kisinResidueField r` returns the finite residue field `k = F_{p^f}`. *)
  val kisinResidueField : kisin_ring -> FiniteField.field

  (* `kisinEisenstein r` returns the defining Eisenstein polynomial `E(u)` in `r`. *)
  val kisinEisenstein : kisin_ring -> kisin_series

  (* `kisinFromCoeffs (r, cs)` builds a truncated `u`-series from ascending `GaloisRing.elt` coefficients. *)
  val kisinFromCoeffs : kisin_ring * GaloisRing.elt vector -> kisin_series

  (* `kisinToCoeffs s` returns the ascending `GaloisRing.elt` coefficients of `s`. *)
  val kisinToCoeffs : kisin_series -> GaloisRing.elt vector

  (* `kisinAdd (r, a, b)` computes `a + b` in `r`. *)
  val kisinAdd : kisin_ring * kisin_series * kisin_series -> kisin_series

  (* `kisinSub (r, a, b)` computes `a - b` in `r`. *)
  val kisinSub : kisin_ring * kisin_series * kisin_series -> kisin_series

  (* `kisinMul (r, a, b)` computes `a * b` in `r`. *)
  val kisinMul : kisin_ring * kisin_series * kisin_series -> kisin_series

  (* `kisinFrobenius (r, s)` applies the ring endomorphism `phi(sum c_n u^n) = sum phi_W(c_n) * u^(p*n)`. *)
  val kisinFrobenius : kisin_ring * kisin_series -> kisin_series

  (* ---- Breuil-Kisin modules and etale `phi`-modules ---- *)

  (* `makeBkModule {ring, rank, height, frobMat}` validates finite `E(u)`-height `<= height` and builds a Breuil-Kisin module.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `frobMat` has wrong size or exceeds `E(u)`-height.

     Equivalents: Magma V2.30 `KisinModule`. *)
  val makeBkModule : {
    ring : kisin_ring,
    rank : int,
    height : int,
    frobMat : kisin_series MatCtx.mat
  } -> bk_module

  (* `bkRing m` returns the base `kisin_ring` of `m`. *)
  val bkRing : bk_module -> kisin_ring

  (* `bkRank m` returns the free rank `d` of `m`. *)
  val bkRank : bk_module -> int

  (* `bkHeight m` returns the validated `E(u)`-height bound `h` of `m`. *)
  val bkHeight : bk_module -> int

  (* `bkFrobMatrix m` returns the Frobenius matrix `Phi` of `m`. *)
  val bkFrobMatrix : bk_module -> kisin_series MatCtx.mat

  (* `bkChangeBasis (m, p)` applies semilinear basis change `Phi |-> P * Phi * phi(P)^-1` for invertible `p`.

     Raises: `MathError.Error` with `Singular` or `DimensionMismatch` if `p` is not invertible over `kisin_ring`. *)
  val bkChangeBasis : bk_module * kisin_series MatCtx.mat -> bk_module

  (* `bkToEtalePhiModule m` reduces `m` modulo `p` and inverts `u` to obtain its etale `phi`-module over `k((u))`.

     Equivalents: Magma V2.30 `PhiModule`. *)
  val bkToEtalePhiModule : bk_module -> phi_module

  (* `makeEtalePhiModule {residueField, uPrec, rank, frobMat}` validates invertibility over `k((u))` and constructs an etale `phi`-module.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular`.

     Equivalents: Magma V2.30 `PhiModule`. *)
  val makeEtalePhiModule : {
    residueField : FiniteField.field,
    uPrec : int,
    rank : int,
    frobMat : FiniteField.elt PowerSeries.ser MatCtx.mat
  } -> phi_module

  (* `phiRank m` returns the rank `d` of `m`. *)
  val phiRank : phi_module -> int

  (* `phiResidueField m` returns the residue finite field `k = F_{p^f}` of `m`. *)
  val phiResidueField : phi_module -> FiniteField.field

  (* `phiFrobMatrix m` returns the Frobenius matrix of `m` over `k((u))`. *)
  val phiFrobMatrix : phi_module -> FiniteField.elt PowerSeries.ser MatCtx.mat

  (* `phiDirectSum (m1, m2)` forms the direct sum of compatible etale `phi`-modules. *)
  val phiDirectSum : phi_module * phi_module -> phi_module

  (* `phiTensor (m1, m2)` forms the tensor product of compatible etale `phi`-modules. *)
  val phiTensor : phi_module * phi_module -> phi_module

  (* `phiDual m` constructs the contragredient dual `(Phi^-1)^T` of etale `phi`-module `m`. *)
  val phiDual : phi_module -> phi_module

  (* `phiNewtonSlopes m` computes the Frobenius-Newton `(slope, multiplicity)` polygon of `m`.

     Equivalents: Magma V2.30 `NewtonSlopes`. *)
  val phiNewtonSlopes : phi_module -> (Rational.t * int) list

  (* ---- Wach modules and Fontaine-Laffaille modules ---- *)

  (* `makeWachModule args` validates Wach compatibility `phi o gamma = gamma o phi` and builds a Wach module.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `NotPrime`.

     Equivalents: Magma V2.30 `WachModule`. *)
  val makeWachModule : {
    prime : IntInf.int,
    inertiaDeg : int,
    pPrec : int,
    uPrec : int,
    rank : int,
    height : int,
    frobMat : kisin_series MatCtx.mat,
    gammaMat : kisin_series MatCtx.mat
  } -> wach_module

  (* `verifyWachCompatibility w` verifies Frobenius-Gamma commutation and `(gamma - 1)(N) <= pi * N`. *)
  val verifyWachCompatibility : wach_module -> bool

  (* `wachToBkModule w` converts Wach module `w` into its associated Breuil-Kisin module. *)
  val wachToBkModule : wach_module -> bk_module

  (* `makeFontaineLaffaille args` constructs a validated Fontaine-Laffaille module with Hodge-Tate weights in `[a, b]` (`b - a < p - 1`).

     Raises: `MathError.Error` with `Domain`, `NotPrime`, or `DimensionMismatch` if admissibility fails.

     Equivalents: Magma V2.30 `FontaineLaffailleModule`. *)
  val makeFontaineLaffaille : {
    prime : IntInf.int,
    inertiaDeg : int,
    pPrec : int,
    dim : int,
    weights : int list,
    phiDivMats : GaloisRing.elt MatCtx.mat list
  } -> fl_module

  (* `flIsAdmissible m` checks the Fontaine-Laffaille strong divisibility and weight-spread condition `b - a < p - 1`. *)
  val flIsAdmissible : fl_module -> bool

  (* `flTameInertiaWeights m` returns the fundamental-character Serre weights on tame inertia `I_t`.

     Equivalents: Magma V2.30 `TameInertiaWeights`. *)
  val flTameInertiaWeights : fl_module -> int list

  (* ---- Mod-p reduction of crystalline and semistable Galois representations ---- *)

  (* `crystallineToFl spec` constructs the associated Fontaine-Laffaille module when weight spread `< p - 1`, else `NONE`. *)
  val crystallineToFl : crystalline_spec -> fl_module option

  (* `reduceCrystallineModP bdg spec` computes the semisimplified mod-`p` reduction `rho_bar^ss` of crystalline `spec`.

     Uses Fontaine-Laffaille correspondence for low weights and Berger-Li-Zhu / Breuil-Kisin reduction beyond `p - 1`.

     Raises: `MathError.Error` with `Domain`, `NotPrime`, `Unsupported`, or `Budget`.

     Equivalents: Magma V2.30 `ReductionModP`. *)
  val reduceCrystallineModP : budget -> crystalline_spec -> modp_gal_rep

  (* `reduceSemistableModP bdg spec` computes the semisimplified mod-`p` reduction of a semistable rep with `L`-invariant.

     Raises: `MathError.Error` with `Domain`, `NotPrime`, `Unsupported`, or `Budget`.

     Equivalents: Magma V2.30 `ReductionModP`. *)
  val reduceSemistableModP : budget -> crystalline_spec -> modp_gal_rep

  (* `fromWeilDeligneSpec {wdRep, hodgeTateWeights}` lifts a Pillar 5 `LocalGalRep.rep` with Hodge-Tate weights into `crystalline_spec`.

     Raises: `MathError.Error` with `Domain` if weight count differs from `LocalGalRep.dimension wdRep`. *)
  val fromWeilDeligneSpec : {wdRep : LocalGalRep.rep, hodgeTateWeights : int list} -> crystalline_spec

  (* `repPrime r` returns the residue characteristic prime `p`. *)
  val repPrime : modp_gal_rep -> IntInf.int

  (* `repDim r` returns the dimension `d` of `r`. *)
  val repDim : modp_gal_rep -> int

  (* `repIsIrreducible r` returns `true` iff `r` has a single irreducible constituent. *)
  val repIsIrreducible : modp_gal_rep -> bool

  (* `repConstituents r` returns the irreducible mod-`p` constituents of `r^ss`. *)
  val repConstituents : modp_gal_rep -> modp_constituent list

  (* `repTameWeights r` returns all tame inertial fundamental-character weights of `r^ss`. *)
  val repTameWeights : modp_gal_rep -> int list

  (* `repToString r` formats `r` in concise readable ASCII notation. *)
  val repToString : modp_gal_rep -> string
end
