(* Hypergeometric motives (`hgm*`): cyclotomic/gamma/alpha parameter
   representations, trace formulas, Euler factors, enumeration by degree,
   twists, and L-function construction (`lfunhgm`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `hgminit`, `hgmalpha`, `hgmgamma`, `hgmparams`,
   `hgmcyclo`, `hgmcoef`, `hgmcoefs`, `hgmeulerfactor`, `hgmbydegree`,
   `hgmtwist`, `hgmissymmetrical`, `lfunhgm`. *)
signature HGM =
sig
  (* Precomputed hypergeometric motive family `H(alpha, beta; t)`. *)
  type t

  (* ---- Construction and parameter conversions ---- *)

  (* `init (cycloA, cycloB)` initializes a hypergeometric motive from cyclotomic parameter lists `(A, B)`.

     Equivalents: PARI/GP `hgminit`. *)
  val init : int list * int list -> t

  (* `alpha h` returns the sorted rational parameter vectors `(alpha, beta)` in `(0, 1]^d`.

     Equivalents: PARI/GP `hgmalpha`. *)
  val alpha : t -> Rational.t vector * Rational.t vector

  (* `gamma h` returns the signed integer Gamma-factor exponents `gamma_v` (`sum v * gamma_v = 0`).

     Equivalents: PARI/GP `hgmgamma`. *)
  val gamma : t -> (int * int) list

  (* `cyclo h` returns the cyclotomic index lists `(A, B)`.

     Equivalents: PARI/GP `hgmcyclo`. *)
  val cyclo : t -> int list * int list

  (* `params h` returns `(degree, weight, HodgeVector, M_constant)` of `h`.

     Equivalents: PARI/GP `hgmparams`. *)
  val params : t -> {degree : int, weight : int, hodge : int vector, mConst : Rational.t}

  (* `isSymmetrical h` returns `true` iff `h` is self-twist symmetrical (`alpha + beta = 1` up to shift).

     Equivalents: PARI/GP `hgmissymmetrical`. *)
  val isSymmetrical : t -> bool

  (* `twist (h, d)` twists hypergeometric motive `h` by quadratic discriminant `d`.

     Equivalents: PARI/GP `hgmtwist`. *)
  val twist : t * IntInf.int -> t

  (* `byDegree (deg, weightOpt)` enumerates all irreducible hypergeometric motive families of degree `deg` (and optional weight).

     Equivalents: PARI/GP `hgmbydegree`. *)
  val byDegree : int * int option -> t list

  (* ---- Trace coefficients, Euler factors, and motivic L-functions ---- *)

  (* `coef (h, tVal, p)` computes the Frobenius trace `a_p(H(tVal))` at prime `p`.

     Equivalents: PARI/GP `hgmcoef`. *)
  val coef : t * Rational.t * IntInf.int -> IntInf.int

  (* `coefs (h, tVal, maxN)` computes `[a_1, ..., a_maxN]` of `H(tVal)`.

     Equivalents: PARI/GP `hgmcoefs`. *)
  val coefs : t * Rational.t * int -> IntInf.int vector

  (* `eulerFactor (h, tVal, p)` computes the local Euler factor `L_p(H(tVal), T) in Z[T]` at prime `p`.

     Equivalents: PARI/GP `hgmeulerfactor`. *)
  val eulerFactor : t * Rational.t * IntInf.int -> IntPoly.t

  (* `toLFun (h, tVal)` constructs the global motivic `LFun.t` of `H(tVal)` (with wild-prime conductor determination).

     Equivalents: PARI/GP `lfunhgm`. *)
  val toLFun : t * Rational.t -> LFun.t
end
