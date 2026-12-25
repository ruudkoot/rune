(* Named families of exact number-theoretic, orthogonal, and modular
   polynomials.

   Covers cyclotomic, subcyclotomic, Chebyshev, Legendre, Hermite, Laguerre,
   Bernoulli, Euler, Eulerian, Zagier, Hilbert class polynomials, and
   classical / Weber / Atkin modular polynomials (`seadata` + on-the-fly
   `q`-expansion / CRT).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `polcyclo`, `polcyclofactors`, `poliscyclo`,
   `poliscycloprod`, `polsubcyclo`, `polsubcyclofast`, `polchebyshev`,
   `poltchebi`, `pollegendre`, `polhermite`, `pollaguerre`, `bernpol`,
   `eulerpol`, `eulerianpol`, `polzagier`, `polclass`, `polisclass`,
   `polmodular`. *)
signature SPECIAL_POLY =
sig
  (* Modular invariant family for `hilbertClassPoly`, `isClassPoly`, and `modularPoly`. *)
  datatype modular_inv =
      InvJ           (* Classical j-invariant (`0`). *)
    | InvWeberF      (* Weber `f` function (`1`). *)
    | InvDoubleEta   (* Double eta quotient / Atkin canonical invariant. *)
    | InvCode of int (* Explicit PARI invariant code `inv`. *)

  (* ---- Cyclotomic and subcyclotomic polynomials ---- *)

  (* `cyclo n` computes the `n`-th cyclotomic polynomial `Phi_n(x) in Z[x]` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: PARI/GP `polcyclo`; FLINT `fmpz_poly_cyclotomic`; Mathematica `Cyclotomic`. *)
  val cyclo : int -> IntPoly.t

  (* `cycloFactors p` returns all irreducible cyclotomic factors `Phi_d` dividing `p in Z[x]`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `polcyclofactors`. *)
  val cycloFactors : IntPoly.t -> IntPoly.t list

  (* `isCyclo p` returns `SOME n` if `p = Phi_n(x)`, or `NONE`.

     Equivalents: PARI/GP `poliscyclo`. *)
  val isCyclo : IntPoly.t -> int option

  (* `isCycloProd p` returns `true` iff `p` is a monic product of cyclotomic polynomials of degree >= 1.

     Equivalents: PARI/GP `poliscycloprod`. *)
  val isCycloProd : IntPoly.t -> bool

  (* `subcyclo (n, d)` returns defining polynomials of all subfields of `Q(zeta_n)` of degree `d`.

     Raises: `MathError.Error` with `Domain` if `n < 1` or `d < 1`.

     Equivalents: PARI/GP `polsubcyclo`. *)
  val subcyclo : IntInf.int * int -> IntPoly.t list

  (* `subcycloFast (p, d)` rapidly computes the unique degree-`d` subfield polynomial of `Q(zeta_p)` for prime `p` (`d | p - 1`).

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `d < 1` or `d` does not divide `p - 1`.

     Equivalents: PARI/GP `polsubcyclofast`. *)
  val subcycloFast : IntInf.int * int -> IntPoly.t

  (* ---- Classical orthogonal, Bernoulli, Euler, and Zagier polynomials ---- *)

  (* `chebyshev (n, kind)` computes Chebyshev `T_n(x)` (`kind = 1`) or `U_n(x)` (`kind = 2`) in `Z[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `kind` is not `1` or `2`.

     Equivalents: PARI/GP `polchebyshev`, `poltchebi`; FLINT `fmpz_poly_chebyshev_t`. *)
  val chebyshev : int * int -> IntPoly.t

  (* `legendre n` computes the `n`-th Legendre polynomial `P_n(x) in Q[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `pollegendre`; FLINT `fmpq_poly_legendre_p`. *)
  val legendre : int -> RatPoly.t

  (* `hermite n` computes the physicist's Hermite polynomial `H_n(x) in Z[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `polhermite`. *)
  val hermite : int -> IntPoly.t

  (* `laguerre (n, alphaOpt)` computes the generalized Laguerre polynomial `L_n^(alpha)(x)` (`alpha = 0` when `NONE`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `pollaguerre`. *)
  val laguerre : int * Rational.t option -> RatPoly.t

  (* `bernPol n` computes the `n`-th Bernoulli polynomial `B_n(x) in Q[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `bernpol`. *)
  val bernPol : int -> RatPoly.t

  (* `eulerPol n` computes the `n`-th Euler polynomial `E_n(x) in Q[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `eulerpol`. *)
  val eulerPol : int -> RatPoly.t

  (* `eulerianPol n` computes the `n`-th Eulerian polynomial `A_n(x) in Z[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `eulerianpol`. *)
  val eulerianPol : int -> IntPoly.t

  (* `zagier (n, m)` computes Zagier's polynomial `P_n^(m)(x) in Q[x]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `polzagier`. *)
  val zagier : int * int -> RatPoly.t

  (* ---- Hilbert class polynomials and modular polynomials ---- *)

  (* `hilbertClassPoly {disc, inv}` computes the Hilbert or class-invariant polynomial `H_D(x) in Z[x]` for `disc < 0`.

     Raises: `MathError.Error` with `Domain` if `disc >= 0`, `disc mod 4` not in `{0, 1}`, or `inv` is incompatible with `disc`.

     Equivalents: PARI/GP `polclass`; FLINT `acb_modular_hilbert_class_poly`. *)
  val hilbertClassPoly : {disc : IntInf.int, inv : modular_inv} -> IntPoly.t

  (* `isClassPoly (p, discOpt)` tests whether `p` is a class polynomial and returns `SOME (D, inv)` when identified.

     Equivalents: PARI/GP `polisclass`. *)
  val isClassPoly : IntPoly.t * IntInf.int option -> (IntInf.int * modular_inv) option

  (* `modularPoly {level, inv, seadataHook}` computes the symmetric bivariate modular polynomial `Phi_level(X, Y)`.

     Consults `seadataHook` when provided or computes on the fly via exact `q`-expansion.
     Returns ascending coefficients in `X` as polynomials in `Y`.

     Raises: `MathError.Error` with `Domain` or `NotPrime` if `level` is not a compatible prime.

     Equivalents: PARI/GP `polmodular`. *)
  val modularPoly : {
    level : int,
    inv : modular_inv,
    seadataHook : (int -> IntInf.int vector vector option) option
  } -> IntPoly.t vector
end
