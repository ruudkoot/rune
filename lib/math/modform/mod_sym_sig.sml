(* Modular symbols on `Gamma_0(N)` (Manin symbols, Farey symbols, Hecke and
   Atkin-Lehner operators, eigenform splitting, q-expansions, elliptic Weil
   curves) and Pollack-Stevens overconvergent p-adic modular symbols & p-adic
   L-functions (`mspadic*`, `ellpadicL`, `ellpadicbsd`, `ellpadiclambdamu`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `msinit`, `msdim`, `mscuspidal`, `mseisenstein`,
   `msnew`, `mshecke`, `msatkinlehner`, `msstar`, `mssplit`, `mslattice`,
   `msqexpansion`, `mspetersson`, `msfromell`, `msfromhecke`, `msfromcusp`,
   `mseval`, `msissymbol`, `msgetlevel`, `msgetsign`, `msgetweight`,
   `mscosets`, `msfarey`, `mspolygon`, `mspathgens`, `mspathlog`, `mstooms`,
   `msomseval`, `mspadicinit`, `mspadicL`, `mspadicmoments`, `mspadicseries`,
   `ellweilcurve`, `ellpadicL`, `ellpadiclambdamu`, `ellpadicbsd`; SageMath
   `ModularSymbols`. *)
signature MOD_SYM =
sig
  (* ---- Types ---- *)

  (* Modular symbol space `M = Hom_{Gamma_0(N)}(Delta_0, V_{k-2})` with sign `0`, `+1`, or `~1`. *)
  type space

  (* Subspace represented by a rational basis matrix in `space`. *)
  type subspace

  (* Modular symbol element in `space`. *)
  type sym

  (* Overconvergent p-adic modular symbol (`mstooms` / Pollack-Stevens). *)
  type oms

  (* Precomputed p-adic L-function context (`mspadicinit`). *)
  type padic_ctx

  (* Precomputed p-adic moments (`mspadicmoments`). *)
  type padic_moments

  (* Farey symbol / hyperbolic polygon of `Gamma_0(N)`. *)
  type farey_poly = {
    cusps : Rational.t option vector,
    pairing : int vector,
    gens : Qfb.sl2 vector
  }

  (* ---- Initialization, spaces, and Farey geometry ---- *)

  (* `init {level, weight, sign}` constructs the modular symbols space of level `level`, weight `weight >= 2`, and sign in `{~1, 0, 1}`.

     Equivalents: PARI/GP `msinit`. *)
  val init : {level : int, weight : int, sign : int} -> space

  (* `getLevel m` returns the level `N`.

     Equivalents: PARI/GP `msgetlevel`. *)
  val getLevel : space -> int

  (* `getWeight m` returns the weight `k`.

     Equivalents: PARI/GP `msgetweight`. *)
  val getWeight : space -> int

  (* `getSign m` returns the involution sign in `{~1, 0, 1}`.

     Equivalents: PARI/GP `msgetsign`. *)
  val getSign : space -> int

  (* `dim m` returns the total dimension of `m`.

     Equivalents: PARI/GP `msdim`. *)
  val dim : space -> int

  (* `cuspidal m` returns the cuspidal subspace `S` (and optionally Eisenstein complement).

     Equivalents: PARI/GP `mscuspidal`. *)
  val cuspidal : space -> subspace

  (* `eisenstein m` returns the Eisenstein subspace `E` of `m`.

     Equivalents: PARI/GP `mseisenstein`. *)
  val eisenstein : space -> subspace

  (* `newSpace m` returns the cuspidal new subspace `S^{new}` of `m`.

     Equivalents: PARI/GP `msnew`. *)
  val newSpace : space -> subspace

  (* `cosets m` returns coset representatives of `Gamma_0(N)` in `SL_2(Z)`.

     Equivalents: PARI/GP `mscosets`. *)
  val cosets : space -> Qfb.sl2 vector

  (* `farey level` computes the Kulkarni Farey symbol of `Gamma_0(level)`.

     Equivalents: PARI/GP `msfarey`. *)
  val farey : int -> farey_poly

  (* `polygon level` computes the fundamental hyperbolic polygon of `Gamma_0(level)`.

     Equivalents: PARI/GP `mspolygon`. *)
  val polygon : int -> farey_poly

  (* `pathGens m` returns generators of `H_1(X_0(N), cusps; Z)` and their relations.

     Equivalents: PARI/GP `mspathgens`. *)
  val pathGens : space -> Qfb.sl2 vector * IntMat.t

  (* `pathLog (m, gamma)` expresses `gamma in Gamma_0(N)` as a word in `pathGens m`.

     Equivalents: PARI/GP `mspathlog`. *)
  val pathLog : space * Qfb.sl2 -> int list

  (* ---- Hecke operators, splitting, evaluation, and elliptic Weil curves ---- *)

  (* `hecke (m, p, subOpt)` computes the matrix of Hecke operator `T_p` on `m` (or `subOpt`).

     Equivalents: PARI/GP `mshecke`. *)
  val hecke : space * int * subspace option -> RatMat.t

  (* `atkinLehner (m, q, subOpt)` computes the matrix of Atkin-Lehner involution `W_q`.

     Equivalents: PARI/GP `msatkinlehner`. *)
  val atkinLehner : space * int * subspace option -> RatMat.t

  (* `star (m, subOpt)` computes the matrix of the complex-conjugation involution `*`.

     Equivalents: PARI/GP `msstar`. *)
  val star : space * subspace option -> RatMat.t

  (* `split (m, subOpt, dimBoundOpt)` splits `m` into Hecke-irreducible eigenspaces.

     Equivalents: PARI/GP `mssplit`. *)
  val split : space * subspace option * int option -> subspace list

  (* `lattice (m, sub)` computes a canonical integral lattice basis of subspace `sub`.

     Equivalents: PARI/GP `mslattice`. *)
  val lattice : space * subspace -> IntMat.t

  (* `qExpansion (m, sub, maxTerms)` extracts the normalized eigenform q-expansion `sum a_n q^n` from eigenspace `sub`.

     Equivalents: PARI/GP `msqexpansion`. *)
  val qExpansion : space * subspace * int -> RatPoly.t vector

  (* `petersson (m, s1, s2)` computes the algebraic intersection / Petersson pairing of modular symbols `s1, s2`.

     Equivalents: PARI/GP `mspetersson`. *)
  val petersson : space * sym * sym -> Rational.t

  (* `fromEll (e, sign)` constructs the modular symbol space and symbol attached to elliptic curve `e / Q`.

     Equivalents: PARI/GP `msfromell`. *)
  val fromEll : Ell.curve_q * int -> space * sym

  (* `fromHecke (m, constraints)` locates the eigenspace matching Hecke constraints `[(p_i, poly_i)]`.

     Equivalents: PARI/GP `msfromhecke`. *)
  val fromHecke : space * (int * IntPoly.t) list -> subspace

  (* `fromCusp (m, cusp)` constructs the Eisenstein symbol associated with `cusp`.

     Equivalents: PARI/GP `msfromcusp`. *)
  val fromCusp : space * Rational.t option -> sym

  (* `eval (m, s, pathOpt)` evaluates modular symbol `s` on unimodular path `[a, b]` (default `[0, oo]`).

     Equivalents: PARI/GP `mseval`. *)
  val eval : space * sym * (Rational.t option * Rational.t option) option -> RatPoly.t

  (* `isSymbol (m, s)` verifies that `s` satisfies all Manin modular-symbol relations.

     Equivalents: PARI/GP `msissymbol`. *)
  val isSymbol : space * sym -> bool

  (* `ellWeilCurve e` computes all curves in the isogeny class of `e / Q` together with the strong Weil curve via modular symbols.

     Equivalents: PARI/GP `ellweilcurve`. *)
  val ellWeilCurve : Ell.curve_q -> {strongWeil : Ell.curve_q, classCurves : Ell.curve_q list, periods : ComplexBall.t list}

  (* ---- Pollack-Stevens overconvergent modular symbols and p-adic L-functions ---- *)

  (* `padicInit (m, p, relPrec, slopeOpt)` initializes Pollack-Stevens p-adic modular symbols at prime `p` to `relPrec` digits.

     Equivalents: PARI/GP `mspadicinit`. *)
  val padicInit : space * IntInf.int * int * int option -> padic_ctx

  (* `toOms (ctx, eigSym)` lifts classical eigensymbol `eigSym` to an overconvergent modular symbol `oms`.

     Equivalents: PARI/GP `mstooms`. *)
  val toOms : padic_ctx * sym -> oms

  (* `omsEval (ctx, phi, path)` evaluates overconvergent modular symbol `phi` on path `[a, b]`.

     Equivalents: PARI/GP `msomseval`. *)
  val omsEval : padic_ctx * oms * (Rational.t option * Rational.t option) -> Padic.t vector

  (* `padicMoments (ctx, eigSym, twistDiscOpt)` precomputes p-adic distribution moments for `eigSym`.

     Equivalents: PARI/GP `mspadicmoments`. *)
  val padicMoments : padic_ctx * sym * IntInf.int option -> padic_moments

  (* `padicSeries (moments, derivOrder)` returns the Amice/Iwasawa power series `L_p(f, T)` in `Z_p[[T]]`.

     Equivalents: PARI/GP `mspadicseries`. *)
  val padicSeries : padic_moments * int -> Padic.t PowerSeries.ser

  (* `padicL (moments, charOpt, derivOrder)` evaluates `L_p^(derivOrder)(f, chi, s)` at character `charOpt`.

     Equivalents: PARI/GP `mspadicL`. *)
  val padicL : padic_moments * int option * int -> Padic.t

  (* `ellPadicL (e, p, relPrec, derivOrder, twistDiscOpt)` computes the p-adic L-function derivative `L_p^(derivOrder)(E, D, 1)` for `e / Q`.

     Equivalents: PARI/GP `ellpadicL`. *)
  val ellPadicL : Ell.curve_q * IntInf.int * int * int * IntInf.int option -> Padic.t

  (* `ellPadicLambdaMu (e, p, twistDiscOpt)` computes the Iwasawa invariants `(lambda, mu)` of `L_p(E, D, T)`.

     Equivalents: PARI/GP `ellpadiclambdamu`. *)
  val ellPadicLambdaMu : Ell.curve_q * IntInf.int * IntInf.int option -> int * int

  (* `ellPadicBsd (e, p, relPrec, twistDiscOpt)` computes the Mazur-Tate-Teitelbaum p-adic BSD analytic rank and leading term.

     Equivalents: PARI/GP `ellpadicbsd`. *)
  val ellPadicBsd : Ell.curve_q * IntInf.int * int * IntInf.int option -> {rank : int, leadingTerm : Padic.t}
end
