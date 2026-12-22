(* Sparse multivariate polynomials over any `RingCtx`, multivariate
   substitution, differential operators (`diffop`), and multivariate integer
   factorization.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `substvec`, `diffop`, `variables`, `factor`
   (multivariate); FLINT `fmpz_mpoly.h`, `fmpq_mpoly.h`; SageMath
   `MPolynomialRing`. *)
signature MPOLY_CTX =
sig
  (* Sparse canonical multivariate polynomial over coefficient type `'a`. *)
  type 'a mpoly

  (* Monomial exponent tuple `[e_0, ..., e_{n-1}]`. *)
  type mono = int vector

  (* Variable ordering descriptor. *)
  type ring_spec = {vars : string vector}

  (* `zero spec` returns the zero multivariate polynomial in `spec`. *)
  val zero : ring_spec -> 'a mpoly

  (* `const ctx (spec, c)` returns the constant polynomial `c`. *)
  val const : 'a RingCtx.ring_ctx -> ring_spec * 'a -> 'a mpoly

  (* `var ctx (spec, idx)` returns the `idx`-th indeterminate `x_idx`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of bounds. *)
  val var : 'a RingCtx.ring_ctx -> ring_spec * int -> 'a mpoly

  (* `fromTerms ctx (spec, terms)` builds a canonical multivariate polynomial from `(coeff, mono)` terms.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on invalid monomials. *)
  val fromTerms : 'a RingCtx.ring_ctx -> ring_spec * ('a * mono) list -> 'a mpoly

  (* `toTerms p` extracts canonical sorted `(coeff, mono)` pairs. *)
  val toTerms : 'a mpoly -> ('a * mono) list

  (* `variables p` returns the list of variable names appearing with positive degree in `p`.

     Equivalents: PARI/GP `variables`. *)
  val variables : 'a mpoly -> string list

  (* `add ctx (a, b)` returns `a + b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val add : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `sub ctx (a, b)` returns `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val sub : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `mul ctx (a, b)` returns `a * b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `deriv ctx (p, varIdx)` computes the partial derivative `dp / dx_{varIdx}`.

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly

  (* `eval ctx (p, vals)` evaluates `p` at point `vals`.

     Raises: `MathError.Error` with `DimensionMismatch` if `vals` length mismatches `p`. *)
  val eval : 'a RingCtx.ring_ctx -> 'a mpoly * 'a vector -> 'a

  (* `substVec ctx (p, varIndices, replacements)` performs simultaneous parallel substitution of multiple variables.

     Raises: `MathError.Error` with `DimensionMismatch`, `Domain`, or `RingMismatch` on invalid inputs.

     Equivalents: PARI/GP `substvec`. *)
  val substVec : 'a RingCtx.ring_ctx -> 'a mpoly * int vector * 'a mpoly vector -> 'a mpoly

  (* `diffOp ctx {expr, derivs, order}` applies the derivation `D = sum derivs_i * d/dx_i` `order` times to `expr`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `RingMismatch` on invalid inputs.

     Equivalents: PARI/GP `diffop`. *)
  val diffOp : 'a RingCtx.ring_ctx -> {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} -> 'a mpoly

  (* `factorIntMPoly p` completely factors a multivariate integer polynomial over `Z[x_1, ..., x_n]`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `factor` on multivariate polynomials; FLINT `fmpz_mpoly_factor`. *)
  val factorIntMPoly : IntInf.int mpoly -> IntInf.int * (IntInf.int mpoly * int) list
end
