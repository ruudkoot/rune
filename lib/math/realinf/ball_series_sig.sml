(* Truncated power series (automatic differentiation jets) and dense polynomials
   over `RealBall.t` and `ComplexBall.t`.

   Area: Mathematics, time, and finance

   Equivalents: FLINT `arb_poly_t`, `acb_poly_t`. *)
signature BALL_SERIES =
sig
  (* ---- Types ---- *)

  (* Truncated real power series `sum_{k = 0}^{n - 1} a_k x^k mod x^n`. *)
  type real_series

  (* Truncated complex power series `sum_{k = 0}^{n - 1} a_k z^k mod z^n`. *)
  type complex_series

  (* ---- Real power series and polynomials ---- *)

  (* Zero real series of truncation length `0`. *)
  val realZero : real_series

  (* `realConst c` builds the degree-0 real series `c`. *)
  val realConst : RealBall.t -> real_series

  (* `realVar x0` builds the linear jet `x0 + 1*t` for automatic differentiation at `x0`. *)
  val realVar : RealBall.t -> real_series

  (* `realFromList coeffs` builds a real series `[a_0, a_1, ..., a_{n-1}]`.

     Example: `realLength (realFromList [RealBall.one, RealBall.zero]) = 2` *)
  val realFromList : RealBall.t list -> real_series

  (* `realToList s` extracts the coefficient list `[a_0, ..., a_{n-1}]`. *)
  val realToList : real_series -> RealBall.t list

  (* `realLength s` returns the truncation length `n` of `s`. *)
  val realLength : real_series -> int

  (* `realCoeff (s, k)` returns coefficient `a_k`, or `RealBall.zero` if `k >= realLength s`.

     Raises: `MathError.Error` with `Domain` if `k < 0`. *)
  val realCoeff : real_series * int -> RealBall.t

  (* `realTruncate (n, s)` truncates `s` to length `min (n, realLength s)`. *)
  val realTruncate : int * real_series -> real_series

  (* `realAdd prec (a, b)` computes `a + b` over `RealBall.t`. *)
  val realAdd : int -> real_series * real_series -> real_series

  (* `realSub prec (a, b)` computes `a - b` over `RealBall.t`. *)
  val realSub : int -> real_series * real_series -> real_series

  (* `realNeg a` negates every coefficient of `a`. *)
  val realNeg : real_series -> real_series

  (* `realScale prec (c, a)` scales every coefficient of `a` by `c`. *)
  val realScale : int -> RealBall.t * real_series -> real_series

  (* `realMul prec (n, a, b)` computes `a * b mod x^n` using schoolbook/Karatsuba multiplication. *)
  val realMul : int -> int * real_series * real_series -> real_series

  (* `realInv prec (n, a)` computes `1 / a mod x^n` via Newton series inversion. *)
  val realInv : int -> int * real_series -> real_series

  (* `realDivide prec (n, a, b)` computes `a / b mod x^n`. *)
  val realDivide : int -> int * real_series * real_series -> real_series

  (* `realDeriv prec a` computes the formal derivative `a'(x)`. *)
  val realDeriv : int -> real_series -> real_series

  (* `realIntegral prec a` computes the formal antiderivative `integral_0^x a(t) dt`. *)
  val realIntegral : int -> real_series -> real_series

  (* `realCompose prec (n, f, g)` computes `f (g (x)) mod x^n` (requires `g(0) = 0` or finite `f`). *)
  val realCompose : int -> int * real_series * real_series -> real_series

  (* `realRevert prec (n, f)` computes the compositional inverse `f^(-1)(x) mod x^n` (`f(0)=0`, `f'(0)<>0`). *)
  val realRevert : int -> int * real_series -> real_series

  (* `realSqrt prec (n, a)` computes `sqrt (a(x)) mod x^n` via Newton iteration. *)
  val realSqrt : int -> int * real_series -> real_series

  (* `realExp prec (n, a)` computes `exp (a(x)) mod x^n` via Newton iteration. *)
  val realExp : int -> int * real_series -> real_series

  (* `realLn prec (n, a)` computes `ln (a(x)) mod x^n`. *)
  val realLn : int -> int * real_series -> real_series

  (* `realSinCos prec (n, a)` computes `(sin (a(x)), cos (a(x))) mod x^n`. *)
  val realSinCos : int -> int * real_series -> real_series * real_series

  (* `realAtan prec (n, a)` computes `atan (a(x)) mod x^n`. *)
  val realAtan : int -> int * real_series -> real_series

  (* `realEval prec (p, x)` evaluates polynomial `p` at `x` via Horner / Paterson-Stockmeyer splitting. *)
  val realEval : int -> real_series * RealBall.t -> RealBall.t

  (* `realEvalDeriv prec (p, x)` evaluates `(p(x), p'(x))` simultaneously. *)
  val realEvalDeriv : int -> real_series * RealBall.t -> RealBall.t * RealBall.t

  (* ---- Complex power series and polynomials ---- *)

  (* Zero complex series of truncation length `0`. *)
  val complexZero : complex_series

  (* `complexConst c` builds the degree-0 complex series `c`. *)
  val complexConst : ComplexBall.t -> complex_series

  (* `complexVar z0` builds the linear jet `z0 + 1*t` for complex automatic differentiation at `z0`. *)
  val complexVar : ComplexBall.t -> complex_series

  (* `complexFromList coeffs` builds a complex series `[a_0, a_1, ..., a_{n-1}]`. *)
  val complexFromList : ComplexBall.t list -> complex_series

  (* `complexToList s` extracts the coefficient list `[a_0, ..., a_{n-1}]`. *)
  val complexToList : complex_series -> ComplexBall.t list

  (* `complexLength s` returns the truncation length `n` of `s`. *)
  val complexLength : complex_series -> int

  (* `complexCoeff (s, k)` returns coefficient `a_k`, or `ComplexBall.zero` if `k >= complexLength s`. *)
  val complexCoeff : complex_series * int -> ComplexBall.t

  (* `complexTruncate (n, s)` truncates `s` to length `min (n, complexLength s)`. *)
  val complexTruncate : int * complex_series -> complex_series

  (* `complexAdd prec (a, b)` computes `a + b` over `ComplexBall.t`. *)
  val complexAdd : int -> complex_series * complex_series -> complex_series

  (* `complexSub prec (a, b)` computes `a - b` over `ComplexBall.t`. *)
  val complexSub : int -> complex_series * complex_series -> complex_series

  (* `complexNeg a` negates every coefficient of `a`. *)
  val complexNeg : complex_series -> complex_series

  (* `complexScale prec (c, a)` scales every coefficient of `a` by `c`. *)
  val complexScale : int -> ComplexBall.t * complex_series -> complex_series

  (* `complexMul prec (n, a, b)` computes `a * b mod z^n`. *)
  val complexMul : int -> int * complex_series * complex_series -> complex_series

  (* `complexInv prec (n, a)` computes `1 / a mod z^n` via Newton iteration. *)
  val complexInv : int -> int * complex_series -> complex_series

  (* `complexDivide prec (n, a, b)` computes `a / b mod z^n`. *)
  val complexDivide : int -> int * complex_series * complex_series -> complex_series

  (* `complexDeriv prec a` computes the formal derivative `a'(z)`. *)
  val complexDeriv : int -> complex_series -> complex_series

  (* `complexIntegral prec a` computes the formal antiderivative `integral_0^z a(t) dt`. *)
  val complexIntegral : int -> complex_series -> complex_series

  (* `complexCompose prec (n, f, g)` computes `f (g (z)) mod z^n`. *)
  val complexCompose : int -> int * complex_series * complex_series -> complex_series

  (* `complexRevert prec (n, f)` computes the compositional inverse `f^(-1)(z) mod z^n`. *)
  val complexRevert : int -> int * complex_series -> complex_series

  (* `complexSqrt prec (n, a)` computes `sqrt (a(z)) mod z^n`. *)
  val complexSqrt : int -> int * complex_series -> complex_series

  (* `complexExp prec (n, a)` computes `exp (a(z)) mod z^n`. *)
  val complexExp : int -> int * complex_series -> complex_series

  (* `complexLn prec (n, a)` computes `ln (a(z)) mod z^n`. *)
  val complexLn : int -> int * complex_series -> complex_series

  (* `complexSinCos prec (n, a)` computes `(sin (a(z)), cos (a(z))) mod z^n`. *)
  val complexSinCos : int -> int * complex_series -> complex_series * complex_series

  (* `complexAtan prec (n, a)` computes `atan (a(z)) mod z^n`. *)
  val complexAtan : int -> int * complex_series -> complex_series

  (* `complexEval prec (p, z)` evaluates complex polynomial `p` at `z`. *)
  val complexEval : int -> complex_series * ComplexBall.t -> ComplexBall.t

  (* `complexEvalDeriv prec (p, z)` evaluates `(p(z), p'(z))` simultaneously. *)
  val complexEvalDeriv : int -> complex_series * ComplexBall.t -> ComplexBall.t * ComplexBall.t
end
