(* General motivic L-functions built on `LSeries`: constructors for Riemann
   zeta, Dirichlet L-functions, Dedekind zeta, Hecke L-functions, Artin
   L-functions, elliptic curves, genus-2 curves, modular forms, eta quotients,
   quadratic forms, twists, symmetric powers, large-height evaluation, and
   reconstruction of modular forms from L-functions (`mffromlfun`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `lfuncreate`, `lfuninit`, `lfun`, `lfunan`,
   `lfunlambda`, `lfunhardy`, `lfunzeros`, `lfunorderzero`, `lfuncheckfeq`,
   `lfunconductor`, `lfunrootres`, `lfuncost`, `lfunparams`, `lfuntheta`,
   `lfunthetainit`, `lfunthetacost`, `lfunmul`, `lfundiv`, `lfundual`,
   `lfunshift`, `lfuntwist`, `lfunsympow`, `lfunartin`, `lfunetaquo`,
   `lfungenus2`, `lfunmf`, `lfunmfspec`, `lfunqf`, `lfunlarge`, `mffromlfun`. *)
signature LFUN =
sig
  (* High-level motivic L-function object wrapping `LSeries.spec` with arithmetic metadata. *)
  type t

  (* ---- Motivic constructors ---- *)

  (* `create spec` wraps a user-supplied functional-equation `LSeries.spec` as an `LFun.t`.

     Equivalents: PARI/GP `lfuncreate`. *)
  val create : LSeries.spec -> t

  (* `riemannZeta ()` returns the Riemann zeta L-function `zeta(s)`. *)
  val riemannZeta : unit -> t

  (* `fromDirichlet (g, chi)` constructs the Dirichlet L-function `L(s, chi)`. *)
  val fromDirichlet : ZnStar.group * ZnStar.dchar -> t

  (* `fromNf k` constructs the Dedekind zeta function `zeta_K(s)` of number field `k`. *)
  val fromNf : Nf.t -> t

  (* `fromHecke (bnr, chi)` constructs the Hecke L-function `L(s, chi)` of ray class character `chi`. *)
  val fromHecke : Bnr.t * Bnr.ray_char -> t

  (* `fromGChar (gc, chi)` constructs the Hecke Grossencharacter L-function `L(s, chi)`. *)
  val fromGChar : GChar.t * GChar.chi -> t

  (* `fromEll e` constructs the Hasse-Weil L-function `L(E, s)` of elliptic curve `e / Q`. *)
  val fromEll : Ell.curve_q -> t

  (* `fromGenus2 c` constructs the Hasse-Weil L-function `L(C, s)` of genus-2 curve `c / Q`.

     Equivalents: PARI/GP `lfungenus2`. *)
  val fromGenus2 : Rational.t Hyperell.curve -> t

  (* `fromMf (s, f)` constructs the L-function `L(f, s)` of modular eigenform `f`.

     Equivalents: PARI/GP `lfunmf`. *)
  val fromMf : ModForm.space * ModForm.form -> t

  (* `fromEtaQuo pairs` constructs the L-function attached to an eigenform eta quotient.

     Equivalents: PARI/GP `lfunetaquo`. *)
  val fromEtaQuo : (int * int) list -> t

  (* `fromQf gram` constructs the Epstein zeta function `Z_Q(s)` of positive-definite quadratic form `gram`.

     Equivalents: PARI/GP `lfunqf`. *)
  val fromQf : IntMat.t -> t

  (* `fromArtin (k, gal, repMatrices, order)` constructs the Artin L-function `L(rho, s)` of representation `rho` of `Gal(K/Q)`.

     Equivalents: PARI/GP `lfunartin`. *)
  val fromArtin : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -> t

  (* ---- Algebraic L-function operations ---- *)

  (* `mul (l1, l2)` returns `L_1(s) * L_2(s)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val mul : t * t -> t

  (* `divL (l1, l2)` returns `L_1(s) / L_2(s)`.

     Equivalents: PARI/GP `lfundiv`. *)
  val divL : t * t -> t

  (* `dual l` returns the dual L-function `L*(s)`.

     Equivalents: PARI/GP `lfundual`. *)
  val dual : t -> t

  (* `shift (l, d)` returns `L(s - d)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val shift : t * Rational.t -> t

  (* `twist (l, g, chi)` twists `l` by primitive Dirichlet character `chi`.

     Equivalents: PARI/GP `lfuntwist`. *)
  val twist : t * ZnStar.group * ZnStar.dchar -> t

  (* `symPow (l, m)` constructs the `m`-th symmetric power L-function `L(Sym^m, s)` (for elliptic curves / GL_2 forms).

     Equivalents: PARI/GP `lfunsympow`. *)
  val symPow : t * int -> t

  (* ---- Evaluation, inspection, large-t, and modular-form reconstruction ---- *)

  (* `toSpec l` returns the underlying `LSeries.spec`. *)
  val toSpec : t -> LSeries.spec

  (* `an prec (l, n)` returns `[a_1, ..., a_n]` of `l`.

     Equivalents: PARI/GP `lfunan`. *)
  val an : int -> t * int -> ComplexBall.t vector

  (* `params l` returns `(conductor, weight, gammaShifts, rootNumber)` of `l`.

     Equivalents: PARI/GP `lfunparams`. *)
  val params : t -> {conductor : RealBall.t, weight : int, gammaShifts : ComplexBall.t list, rootNumber : ComplexBall.t option}

  (* `conductor prec (l, setOpt)` numerically identifies an unknown integer conductor `N` of `l` from its functional equation.

     Equivalents: PARI/GP `lfunconductor`. *)
  val conductor : int -> t * (IntInf.int * IntInf.int) option -> IntInf.int option

  (* `large prec (l, s)` evaluates `L(s)` at large imaginary height `|Im(s)|` via approximate functional equation / Riemann-Siegel.

     Equivalents: PARI/GP `lfunlarge`. *)
  val large : int -> t * ComplexBall.t -> ComplexBall.t BallAnalysis.approx

  (* `mfSpec prec (l, s)` computes even and odd critical-value period polynomials of a modular-form L-function.

     Equivalents: PARI/GP `lfunmfspec`. *)
  val mfSpec : int -> t * ModForm.space -> ComplexBall.t vector * ComplexBall.t vector

  (* `mfFromLfun (l, space)` reconstructs a modular form `f` in `space` matching the Dirichlet coefficients of `l`.

     Equivalents: PARI/GP `mffromlfun`. *)
  val mfFromLfun : t * ModForm.space -> ModForm.form option
end
