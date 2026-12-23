(* Shallow dynamic GP value model (`PariGen.gen`) and immutable GP context.

   Every `PariGen` value is a thin wrapper around Rune's strongly typed Layer 1
   `lib/math/*` values. No Rune library under `lib/` may ever depend on
   `lib/compat/*`. Wave-C domain constructors (`Nf`, `Ell`, `ModForm`, ...)
   are wired when those upper-domain libraries are integrated.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `GEN`, `t_INT`..`t_MAP`, `type`, `default`. *)
signature PARI_GEN =
sig
  (* ---- Dynamic GP value sum type ---- *)

  (* Variable identifier for GP polynomials and power series (`"x"`, `"y"`, ...). *)
  type var_name = string

  (* Immutable execution context replacing GP's mutable global defaults (`realbitprecision`, `seriesprecision`, `factor_proven`, `datadir`, `addprimes`, `setrand`). *)
  type ctx = {
    bitPrec : int,
    seriesPrec : int,
    factorProven : bool,
    extraPrimes : IntInf.int list,
    varOrder : var_name list,
    dataCfg : MathData.config,
    budget : MathBudget.t,
    rng : Random.gen
  }

  (* Shallow dynamic GP value wrapping Rune's strongly typed `lib/math/*` objects. *)
  datatype gen =
      GInt of IntInf.int                                (* Exact integer (`t_INT`). *)
    | GReal of RealBall.t                               (* Certified real ball (`t_REAL`). *)
    | GIntMod of Zn.ring * Zn.elem                      (* Modular integer (`t_INTMOD`). *)
    | GFrac of Rational.t                               (* Exact rational (`t_FRAC`). *)
    | GFfElt of FiniteField.field * FiniteField.elt     (* Finite field element (`t_FFELT`). *)
    | GComplex of ComplexBall.t                         (* Certified complex ball (`t_COMPLEX`). *)
    | GPadic of Padic.field * Padic.t                   (* p-adic number (`t_PADIC`). *)
    | GQuad of gen * gen * gen                          (* Quadratic number `(pol, c0, c1)` (`t_QUAD`). *)
    | GPolMod of var_name * gen * gen                   (* Polynomial modulo polynomial (`t_POLMOD`). *)
    | GPol of var_name * gen vector                     (* Univariate polynomial (`t_POL`). *)
    | GSer of var_name * int * gen vector               (* Power/Laurent series `(var, valn, coeffs)` (`t_SER`). *)
    | GRFrac of var_name * gen * gen                    (* Rational function `(var, num, den)` (`t_RFRAC`). *)
    | GQfb of Qfb.t                                     (* Binary quadratic form (`t_QFB`). *)
    | GVec of gen vector                                (* Row vector (`t_VEC`). *)
    | GCol of gen vector                                (* Column vector (`t_COL`). *)
    | GMat of gen vector vector                         (* Matrix (`t_MAT`). *)
    | GList of gen list                                 (* Mutable-style list value (`t_LIST`). *)
    | GStr of string                                    (* String literal (`t_STR`). *)
    | GVecSmall of int vector                           (* Machine-integer vector (`t_VECSMALL`). *)
    | GInf of int                                       (* Signed infinity (`+1` for `+oo`, `~1` for `-oo`, `t_INFINITY`). *)
    | GMap of (gen * gen) list                          (* Association map (`t_MAP`). *)
    | GClosure of ctx * gen list -> gen                 (* GP function closure (`t_CLOSURE`). *)
    | GZnStar of ZnStar.group                           (* Multiplicative group `(Z/NZ)^*` handle. *)
    | GLData of LSeries.ldata                           (* Analytic L-series evaluation handle. *)
    | GLTheta of LSeries.theta_data                     (* Analytic L-series theta-series handle. *)
    | GPrimeCert of Prime.cert                          (* Primality certificate handle. *)
    | GIntNumTab of BallAnalysis.intnum_tab             (* Double-exponential quadrature table. *)
    | GGaussTab of BallAnalysis.gauss_tab               (* Gauss-Legendre quadrature table. *)
    | GIntFuncTab of BallAnalysis.intfunc_tab           (* Function-sampling quadrature table. *)
    | GSumNumTab of BallAnalysis.sumnum_tab             (* Infinite-summation weight table. *)
    | GCfTab of BallAnalysis.cf_tab                     (* Continued-fraction evaluation table. *)
    | GGammaMellin of SpecialBall.gamma_mellin_data     (* Inverse Mellin Gamma-product table. *)
    | GIsomData of Lattice.isom_data                    (* Lattice isomorphism invariant handle. *)

  (* Alias for `gen` (`PariGen.t`). *)
  type t = gen

  (* ---- Context management ---- *)

  (* Default immutable GP compatibility context (`bitPrec = 128`, `seriesPrec = 16`, `factorProven = false`). *)
  val defaultCtx : ctx

  (* `withBitPrec (c, bits)` returns `c` with `bitPrec = bits`. *)
  val withBitPrec : ctx * int -> ctx

  (* `withSeriesPrec (c, n)` returns `c` with `seriesPrec = n`. *)
  val withSeriesPrec : ctx * int -> ctx

  (* `withFactorProven (c, flag)` returns `c` with `factorProven = flag`. *)
  val withFactorProven : ctx * bool -> ctx

  (* `withDataDir (c, dirOpt)` returns `c` with explicit PARI external data directory `dirOpt`. *)
  val withDataDir : ctx * string option -> ctx

  (* `withExtraPrimes (c, ps)` returns `c` with extra primes `ps` appended. *)
  val withExtraPrimes : ctx * IntInf.int list -> ctx

  (* `withSeed (c, seed)` returns `c` with PRNG reseeded to `seed`. *)
  val withSeed : ctx * Word64.word -> ctx

  (* ---- Inspection, type tags, and GP text interchange ---- *)

  (* `typeName g` returns the exact PARI/GP type string (`"t_INT"`, `"t_FRAC"`, `"t_POL"`, ...).

     Equivalents: PARI/GP `type`. *)
  val typeName : gen -> string

  (* `equal (a, b)` tests mathematical equality of two `gen` values. *)
  val equal : gen * gen -> bool

  (* `formatGen (c, g)` formats `g` in canonical PARI/GP syntax suitable for differential testing against `gp 2.19.1`. *)
  val formatGen : ctx * gen -> string

  (* `parseGen (c, text)` parses a PARI/GP output literal expression into `gen`.

     Raises: `MathError.Error` with `Domain` on malformed input. *)
  val parseGen : ctx * string -> gen

  (* `toIntOpt g` extracts `SOME n` if `g = GInt n`, else `NONE`. *)
  val toIntOpt : gen -> IntInf.int option

  (* `toRatOpt g` extracts `SOME r` if `g` is `GInt` or `GFrac`, else `NONE`. *)
  val toRatOpt : gen -> Rational.t option

  (* `toRealBall (c, g)` converts numeric `g` into a `RealBall.t` at `#bitPrec c` bits. *)
  val toRealBall : ctx * gen -> RealBall.t

  (* `toComplexBall (c, g)` converts numeric `g` into a `ComplexBall.t` at `#bitPrec c` bits. *)
  val toComplexBall : ctx * gen -> ComplexBall.t
end
