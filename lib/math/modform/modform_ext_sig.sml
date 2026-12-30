(* Magma H144-H145 extensions over `ModForm` and `ModSym`: half-integral weight
   forms, Kohnen plus-space, Shimura lift, Pollack-Stevens truncated
   distributions `D_k(p^M)` with explicit `U_p`, winding elements, and modular
   degree.

   Area: Mathematics

   Equivalents: Magma V2.30 H144 `HalfIntegralWeightForms`, `KohnenPlusSpace`,
   `ShimuraLift`, `CohenEisenstein`; Magma V2.30 H145 `OverconvergentModularSymbols`,
   `WindingElement`, `ModularDegree`, `IntersectionPairing`. *)
signature MODFORM_EXT =
sig
  (* ---- Types ---- *)

  (* Half-integral weight modular form space `M_{k+1/2}(Gamma_0(4N), chi)` (or cuspidal / Kohnen plus-space). *)
  type half_space

  (* Pollack-Stevens truncated p-adic distribution in `D_k(p^M)` stored by its first `M` moments. *)
  type dist

  (* Ambient Pollack-Stevens overconvergent modular symbols context at level `N`, weight `k`, prime `p`, precision `M`. *)
  type oms_space

  (* Overconvergent modular symbol `Phi` valued in truncated distributions `D_k(p^M)` on `Gamma_0(lcm(N, p))`. *)
  type oms

  (* ---- Half-integral weight modular forms, Kohnen plus-space, and Shimura lift (H144) ---- *)

  (* `halfWeightSpace {level4N, twoWeight, nebentypusOpt, cuspidal}` initializes `M_{twoWeight/2}(Gamma_0(level4N), chi)`.

     Requires `level4N >= 4` divisible by `4` and odd `twoWeight >= 1`. Uses trivial character when `nebentypusOpt = NONE`.

     Raises: `MathError.Error` with `Domain` on invalid level, weight, or character.

     Equivalents: Magma V2.30 H144 `HalfIntegralWeightForms`. *)
  val halfWeightSpace : {
    level4N : int,
    twoWeight : int,
    nebentypusOpt : (ZnStar.group * ZnStar.dchar) option,
    cuspidal : bool
  } -> half_space

  (* `halfWeightDim hs` returns the exact dimension of half-integral weight space `hs`. *)
  val halfWeightDim : half_space -> int

  (* `halfWeightBasis hs` returns a basis of `ModForm.form` spanning `hs`. *)
  val halfWeightBasis : half_space -> ModForm.form list

  (* `jacobiTheta ()` returns the classical weight-`1/2` Jacobi theta series `theta(z) = 1 + 2*sum_{n>=1} q^{n^2}`. *)
  val jacobiTheta : unit -> ModForm.form

  (* `cohenEisenstein twoWeight` constructs Cohen's half-integral weight Eisenstein series `H_{twoWeight/2}` for odd `twoWeight >= 3`.

     Raises: `MathError.Error` with `Domain` if `twoWeight < 3` or even.

     Equivalents: Magma V2.30 H144 `CohenEisenstein`; PARI/GP `mfEH`. *)
  val cohenEisenstein : int -> ModForm.form

  (* `kohnenPlusDim {level4N, twoWeight, cuspidal}` returns the exact dimension of the Kohnen plus-space `M^+` or `S^+` on `Gamma_0(level4N)`.

     Requires `4 | level4N` with `level4N / 4` squarefree and odd `twoWeight >= 3`.

     Raises: `MathError.Error` with `Domain` on invalid parameters.

     Equivalents: Magma V2.30 H144 `KohnenPlusSpace`. *)
  val kohnenPlusDim : {level4N : int, twoWeight : int, cuspidal : bool} -> int

  (* `kohnenPlusBasis hs` computes a basis of the Kohnen plus-space inside `hs`.

     For `cuspidal = true`, computes `S^+_{k+1/2}(4N, chi)`; for `cuspidal = false`, includes Cohen-Eisenstein plus-space forms.

     Raises: `MathError.Error` with `Domain` if `twoWeight < 3` or character does not admit a Kohnen plus-space.

     Equivalents: Magma V2.30 H144 `KohnenPlusSpace`; PARI/GP `mfkohnenbasis`. *)
  val kohnenPlusBasis : half_space -> ModForm.form list

  (* `shimuraLift (hs, f, disc)` computes the Shimura lift of `f in hs` at positive squarefree `disc` to integer weight `2k`.

     Raises: `MathError.Error` with `Domain` if `disc < 1` is not squarefree or `twoWeight < 3`.

     Equivalents: Magma V2.30 H144 `ShimuraLift`; PARI/GP `mfshimura`. *)
  val shimuraLift : half_space * ModForm.form * IntInf.int -> ModForm.space * ModForm.form

  (* `shimuraCoefs (f, twoWeight, disc, maxN)` directly computes `[b_1, ..., b_maxN]` of the Shimura lift at squarefree `disc`.

     Raises: `MathError.Error` with `Domain` if `twoWeight < 3` is even, `disc < 1` is not squarefree, or `maxN < 0`. *)
  val shimuraCoefs : ModForm.form * int * IntInf.int * int -> RatPoly.t vector

  (* ---- Pollack-Stevens truncated distributions `D_k(p^M)` and `U_p` (H145) ---- *)

  (* `distZero {prime, weight, prec}` returns the zero distribution in `D_weight(prime^prec)`.

     Raises: `MathError.Error` with `NotPrime` if `prime` is not prime or `Domain` if `weight < 2` or `prec < 1`. *)
  val distZero : {prime : IntInf.int, weight : int, prec : int} -> dist

  (* `distFromMoments {prime, weight, prec, moments}` constructs a truncated distribution in `D_weight(prime^prec)` from integer moments.

     Moment `j` (`0 <= j < prec`) is reduced modulo `prime^(prec - j)` (Pollack-Stevens filtration `Fil^prec`).

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `DimensionMismatch` on invalid arguments. *)
  val distFromMoments : {prime : IntInf.int, weight : int, prec : int, moments : IntInf.int vector} -> dist

  (* `distMoments d` returns the canonical filtration-reduced moment vector `[mu_0, ..., mu_{M-1}]` of `d`. *)
  val distMoments : dist -> IntInf.int vector

  (* `distAdd (d1, d2)` adds two truncated distributions in the same `D_k(p^M)`.

     Raises: `MathError.Error` with `RingMismatch` if `(prime, weight, prec)` differ. *)
  val distAdd : dist * dist -> dist

  (* `distScale (c, d)` scales truncated distribution `d` by integer `c`. *)
  val distScale : IntInf.int * dist -> dist

  (* `distAct (d, g)` applies the right Pollack-Stevens action of `g in Sigma_0(p)` (`p nmid a`, `p | c`) to `d`.

     Raises: `MathError.Error` with `Domain` if `g` is not in `Sigma_0(p)`. *)
  val distAct : dist * Qfb.sl2 -> dist

  (* `distSpecialize d` projects `d in D_k(p^M)` onto its classical degree-`(k-2)` polynomial moments `[mu_0, ..., mu_{k-2}]`. *)
  val distSpecialize : dist -> IntInf.int vector

  (* `omsInit {level, weight, prime, prec}` initializes Pollack-Stevens overconvergent modular symbols on `Gamma_0(lcm(level, prime))`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` on invalid parameters.

     Equivalents: Magma V2.30 H145 `OverconvergentModularSymbols`; PARI/GP `mspadicinit`. *)
  val omsInit : {level : int, weight : int, prime : IntInf.int, prec : int} -> oms_space

  (* `omsLiftClassical (sp, eigSym)` lifts classical `T_p`-eigensymbol `eigSym` to the unique overconvergent `U_p`-eigensymbol in `sp`.

     Returns `{symbol, upEigenvalue, slope}` where `symbol` satisfies `U_p(symbol) = upEigenvalue * symbol` to precision `M`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if `eigSym` is not a valid non-critical eigensymbol for `sp`.

     Equivalents: PARI/GP `mstooms`. *)
  val omsLiftClassical : oms_space * ModSym.sym -> {
    symbol : oms,
    upEigenvalue : Padic.t,
    slope : int
  }

  (* `omsEval (sp, phi, path)` evaluates overconvergent modular symbol `phi` on unimodular path `(a, b)` as a distribution in `D_k(p^M)`.

     Equivalents: PARI/GP `msomseval`. *)
  val omsEval : oms_space * oms * (Rational.t option * Rational.t option) -> dist

  (* `omsApplyUp (sp, phi)` directly applies the Pollack-Stevens `U_p` operator `sum_{a=0}^{p-1} phi | [1, a; 0, p]` to `phi`. *)
  val omsApplyUp : oms_space * oms -> oms

  (* `omsIsUpEigen (sp, phi, alpha)` checks whether `omsApplyUp (sp, phi)` agrees with `alpha * phi` on all paths to precision `M`. *)
  val omsIsUpEigen : oms_space * oms * Padic.t -> bool

  (* ---- Winding elements and algebraic modular degree (H145) ---- *)

  (* `windingEval (m, s)` evaluates modular symbol `s` at the winding element `{0, oo}` of `m`.

     Equivalents: Magma V2.30 H145 `WindingElement`. *)
  val windingEval : ModSym.space * ModSym.sym -> RatPoly.t

  (* `windingElement (m, subOpt)` returns the winding element `{0, oo}` as a rational coordinate vector on the cuspidal `+1` lattice.

     For weight `2` and `sign = 1`, computes the Manin-Drinfeld projection whose denominator gives the cuspidal order of `[0] - [oo]`.

     Raises: `MathError.Error` with `Domain` if `ModSym.getWeight m <> 2` or `ModSym.getSign m <> 1`.

     Equivalents: Magma V2.30 H145 `WindingElement`. *)
  val windingElement : ModSym.space * ModSym.subspace option -> {
    coords : Rational.t vector,
    cuspidalOrder : IntInf.int
  }

  (* `intersectionPairing (m, subOpt)` returns the skew-symmetric integer intersection pairing matrix on `H_1(X_0(N), Z)` (or `subOpt`).

     Requires `ModSym.getWeight m = 2` and `ModSym.getSign m = 0`.

     Raises: `MathError.Error` with `Domain` if `ModSym.getWeight m <> 2` or `ModSym.getSign m <> 0`.

     Equivalents: Magma V2.30 H145 `IntersectionPairing`. *)
  val intersectionPairing : ModSym.space * ModSym.subspace option -> IntMat.t

  (* `modularDegree (m, eigSub)` computes the exact algebraic modular degree of optimal quotient `eigSub` in weight-2 `sign = 0` space `m`.

     Raises: `MathError.Error` with `Domain` if `ModSym.getWeight m <> 2`, `ModSym.getSign m <> 0`, or `eigSub` is zero.

     Equivalents: Magma V2.30 H145 `ModularDegree`. *)
  val modularDegree : ModSym.space * ModSym.subspace -> IntInf.int
end
