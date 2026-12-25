(* Multivariate polynomial Groebner bases (Buchberger with Gebauer-Moller
   criteria, Sugar selection, reduced bases, cofactor certificates, and ideal
   operations) over `FIELD`, `RingCtx.field_ctx`, `MPoly.mono`,
   `MathError.Error`, and `MathBudget.t`.

   Area: Mathematics, time, and finance

   Equivalents: Singular `std`/`groebner`; SageMath `Ideal.groebner_basis`;
   SymPy `sympy.polys.polytools.groebner`; Magma `GroebnerBasis`. *)
signature GROEBNER =
sig
  (* Coefficient field element type. *)
  type coeff

  (* Monomial exponent tuple shared directly with `MPoly.mono`. *)
  type mono = MPoly.mono

  (* Monomial ordering over `n` indeterminates. *)
  datatype mono_order =
      Lex                                    (* Pure lexicographic order (`x_0 > x_1 > ...`). *)
    | GrLex                                  (* Graded lexicographic order. *)
    | GrevLex                                (* Graded reverse lexicographic order. *)
    | Block of int * mono_order * mono_order (* Elimination block order over first `k` variables. *)
    | Weighted of int vector * mono_order    (* Positive weight vector with tie-breaking order. *)

  (* Sparse canonical multivariate polynomial sorted descending by `mono_order`. *)
  type poly

  (* Polynomial ring descriptor pairing `MPoly.ring_spec` variables with a monomial order. *)
  type ring = {spec : MPoly.ring_spec, order : mono_order}

  (* Explicit Buchberger resource ceilings derived from or paired with `MathBudget.t`. *)
  type budget = {
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Checkable ideal-membership certificate `dividend = sum_i q_i * g_i + remainder`. *)
  type cofactor_cert = {
    dividend : poly,
    divisors : poly list,
    quotients : poly list,
    remainder : poly
  }

  (* Outcome of Buchberger's algorithm. *)
  datatype basis_result =
      ReducedBasis of {
        basis : poly list,
        sPolysReduced : int,
        pairsSkipped : int
      }
    | BudgetExhausted of {
        partialBasis : poly list,
        sPolysReduced : int,
        reason : string
      }

  (* Default workstation Buchberger budget. *)
  val defaultBudget : budget

  (* `fromMPoly (r, p)` converts an `MPoly.mpoly` into `poly` ordered under `r`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs disagree. *)
  val fromMPoly : ring * coeff MPoly.mpoly -> poly

  (* `toMPoly (ctx, p)` converts `p` back to an `MPoly.mpoly` over `ctx`. *)
  val toMPoly : coeff RingCtx.ring_ctx * poly -> coeff MPoly.mpoly

  (* `fromTerms (r, terms)` builds a canonical sorted polynomial in `r`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on invalid monomials. *)
  val fromTerms : ring * (coeff * mono) list -> poly

  (* `toTerms p` extracts descending `(coeff, mono)` pairs. *)
  val toTerms : poly -> (coeff * mono) list

  (* `zero r` returns the zero polynomial in `r`. *)
  val zero : ring -> poly

  (* `one r` returns the multiplicative identity polynomial in `r`. *)
  val one : ring -> poly

  (* `isZero p` returns `true` iff `p` has no non-zero terms. *)
  val isZero : poly -> bool

  (* `add (a, b)` returns `a + b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val add : poly * poly -> poly

  (* `sub (a, b)` returns `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val sub : poly * poly -> poly

  (* `mul (a, b)` returns `a * b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val mul : poly * poly -> poly

  (* `divMod (f, gs)` performs multivariate division with remainder, returning a checkable `cofactor_cert`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val divMod : poly * poly list -> cofactor_cert

  (* `verifyCofactor cert` independently checks `dividend = sum_i q_i * g_i + remainder`. *)
  val verifyCofactor : cofactor_cert -> bool

  (* `groebnerWith bdg (r, gens)` computes the reduced Groebner basis of `<gens>` in `r` under `bdg`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain`. *)
  val groebnerWith : budget -> ring * poly list -> basis_result

  (* `groebner (r, gens)` computes the reduced Groebner basis using `defaultBudget`. *)
  val groebner : ring * poly list -> basis_result

  (* `isMember (gb, f)` tests whether `f` lies in `<gb>` given reduced Groebner basis `gb`. *)
  val isMember : poly list * poly -> bool

  (* `eliminateWith bdg (r, gens, elimCount)` computes the elimination ideal `<gens> intersect K[x_elimCount, ..., x_{n-1}]`. *)
  val eliminateWith : budget -> ring * poly list * int -> basis_result

  (* `toString p` formats `p` in canonical ASCII notation. *)
  val toString : poly -> string
end
