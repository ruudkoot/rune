(* p-adic polynomial operations: Newton polygons, Hensel root lifting,
   p-adic root finding, and Round-4 / Montes factorization over `Q_p[x]`.

   Also provides Teichmuller polynomials and local field enumeration
   (`padicfields`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `newtonpoly`, `padicappr`, `polrootspadic`,
   `factorpadic`, `polteichmuller`, `padicfields`. *)
signature PADIC_POLY =
sig
  (* Local field extension descriptor returned by `padicFields`. *)
  type local_ext = {
    definingPoly : IntPoly.t,  (* Monic irreducible integer polynomial defining the extension over `Q_p`. *)
    ramIndex : int,            (* Ramification index `e = [L : K]`. *)
    inertiaDeg : int,          (* Residue field inertia degree `f = [K : Q_p]`. *)
    discVal : int,             (* `p`-adic valuation `v_p(Disc(L / Q_p))` of the field discriminant. *)
    numAuto : int              (* Number of `Q_p`-automorphisms `|Aut(L / Q_p)|`. *)
  }

  (* `newtonPoly (poly, p)` computes the lower convex hull slopes `[s_1, ..., s_d]` of the `p`-adic Newton polygon of `poly`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: PARI/GP `newtonpoly`. *)
  val newtonPoly : IntPoly.t * IntInf.int -> Rational.t list

  (* `rootsPadic (f, poly, relPrec)` computes all roots of `poly` in `Q_p` to `relPrec` digits.

     Raises: `MathError.Error` with `Domain` if `poly` is zero, or `Precision` if `relPrec < 1`.

     Equivalents: PARI/GP `polrootspadic`. *)
  val rootsPadic : Padic.field * IntPoly.t * int -> Padic.t list

  (* `padicAppr (f, poly, approxRoot, relPrec)` refines an approximate root `approxRoot` of `poly` in `Q_p` to `relPrec` digits via Hensel lifting.

     Raises: `MathError.Error` with `Domain` if `poly` is zero, or `Precision` if `relPrec < 1`.

     Equivalents: PARI/GP `padicappr`. *)
  val padicAppr : Padic.field * IntPoly.t * Padic.t * int -> Padic.t list

  (* `factorPadic (f, poly, relPrec)` factors `poly` over `Q_p[x]` to `relPrec` p-adic digits via Round-4 / Montes algorithm.

     Raises: `MathError.Error` with `Domain` if `poly` is zero, or `Precision` if `relPrec < 1`.

     Equivalents: PARI/GP `factorpadic`. *)
  val factorPadic : Padic.field * IntPoly.t * int -> (Padic.t PolyCtx.poly * int) list

  (* `polTeichmuller (p, deg, relPrec)` computes the monic Teichmuller polynomial of degree `deg` over `Q_p`.

     The roots of the returned polynomial are `(p^deg - 1)`-st roots of unity
     lifted modulo `p^relPrec`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime, `Domain` if `deg < 1`, or `Precision` if `relPrec < 1`.

     Equivalents: PARI/GP `polteichmuller`. *)
  val polTeichmuller : IntInf.int * int * int -> IntPoly.t

  (* `padicFields (p, deg, onlyPols)` enumerates defining polynomials (and invariants) of all isomorphism classes of degree-`deg` extensions of `Q_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `deg < 1`.

     Equivalents: PARI/GP `padicfields`. *)
  val padicFields : IntInf.int * int * bool -> local_ext list
end
