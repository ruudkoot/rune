(* Exact coefficient field abstraction, multivariate polynomial rings, and
   Buchberger's Groebner basis algorithm with Gebauer-Moller criteria, Sugar
   selection, reduced bases, cofactor certificates, and ideal operations.

   Area: Logic and solvers *)
signature COEFF_FIELD =
sig
  (* Exact field element type. *)
  eqtype t

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `fromInt n` embeds integer `n` into the field.

     Example: `isZero (fromInt 0)` *)
  val fromInt : IntInf.int -> t

  (* `isZero x` returns `true` iff `x = zero`. *)
  val isZero : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `inv a` returns the multiplicative inverse `a^-1`.

     Raises: `Signature.LogicError` if `a = zero`. *)
  val inv : t -> t

  (* `divF (a, b)` returns `a * inv b`.

     Raises: `Signature.LogicError` if `b = zero`. *)
  val divF : t * t -> t

  (* `toString a` renders `a` in canonical ASCII form. *)
  val toString : t -> string

  (* `compare (a, b)` defines a deterministic total order on field elements. *)
  val compare : t * t -> order
end

(* Multivariate polynomial arithmetic and Buchberger's Groebner basis engine
   parameterized over an exact `COEFF_FIELD`.

   Area: Logic and solvers *)
signature GROEBNER =
sig
  (* Coefficient field element type. *)
  eqtype coeff

  (* Dense non-negative exponent tuple `[e_0, ..., e_{n-1}]` representing `x_0^e_0 ... x_{n-1}^e_{n-1}`. *)
  type mono = int vector

  (* Monomial ordering over `n` indeterminates. *)
  datatype mono_order =
      Lex                                          (* Pure lexicographic order (`x_0 > x_1 > ...`). *)
    | GrLex                                        (* Graded lexicographic order (total degree, then Lex). *)
    | GrevLex                                      (* Graded reverse lexicographic order (best for Buchberger). *)
    | Block of int * mono_order * mono_order       (* Elimination block order separating first `k` vars. *)
    | Weighted of int vector * mono_order          (* Positive weight vector with tie-breaking `mono_order`. *)

  (* Sparse canonical multivariate polynomial sorted descending by its `mono_order`. *)
  type poly

  (* Polynomial ring environment naming its ordered indeterminates and monomial order. *)
  type ring = {vars : string vector, order : mono_order}

  (* Resource caps preventing doubly-exponential Buchberger blowup. *)
  type budget = {
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Checkable division/ideal-membership cofactor certificate `dividend = sum_i q_i * g_i + remainder`. *)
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
        criteriaSkipped : int
      } (* Unique canonical monic reduced Groebner basis. *)
    | BasisBudgetExhausted of {
        partialBasis : poly list,
        sPolysReduced : int,
        reason : string
      } (* Stopped cleanly upon hitting a resource bound. *)

  (* Ring signature mapping for bidirectional `Term.t <-> poly` conversion. *)
  type ring_encoding = {
    sign : Signature.t,
    ringSort : Signature.sort_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id,
    addSym : Signature.symbol_id,
    negSym : Signature.symbol_id option,
    subSym : Signature.symbol_id option,
    mulSym : Signature.symbol_id
  }

  (* Default Buchberger budget (`5000` S-polynomials, `256` basis polys, max degree `64`, `20000` terms). *)
  val defaultBudget : budget

  (* `zeroPoly r` returns the zero polynomial in `r`. *)
  val zeroPoly : ring -> poly

  (* `constPoly (r, c)` returns the constant polynomial `c` in `r`. *)
  val constPoly : ring * coeff -> poly

  (* `varPoly (r, idx)` returns the single indeterminate `x_idx` in `r`. *)
  val varPoly : ring * int -> poly

  (* `fromTerms (r, terms)` builds a canonical normalized polynomial from `(coeff * mono)` pairs. *)
  val fromTerms : ring * (coeff * mono) list -> poly

  (* `toTerms p` returns the canonical descending `(coeff * mono)` list of `p`. *)
  val toTerms : poly -> (coeff * mono) list

  (* `isZeroPoly p` returns `true` iff `p` is the zero polynomial.

     Example: `isZeroPoly (zeroPoly {vars = Vector.fromList ["x"], order = GrevLex})` *)
  val isZeroPoly : poly -> bool

  (* `equalPoly (p, q)` tests exact polynomial equality in the same ring. *)
  val equalPoly : poly * poly -> bool

  (* `totalDegree p` returns the maximum total degree of `p` (`~1` for the zero polynomial). *)
  val totalDegree : poly -> int

  (* `leadingTerm p` returns `SOME (lc, lm)` for nonzero `p`, or `NONE` for zero. *)
  val leadingTerm : poly -> (coeff * mono) option

  (* `addPoly (p, q)` returns `p + q`. *)
  val addPoly : poly * poly -> poly

  (* `subPoly (p, q)` returns `p - q`. *)
  val subPoly : poly * poly -> poly

  (* `negPoly p` returns `-p`. *)
  val negPoly : poly -> poly

  (* `mulPoly (p, q)` returns `p * q`. *)
  val mulPoly : poly * poly -> poly

  (* `scalePoly (c, p)` returns `c * p`. *)
  val scalePoly : coeff * poly -> poly

  (* `makeMonic p` divides nonzero `p` by its leading coefficient so `lc = 1`. *)
  val makeMonic : poly -> poly

  (* `sPolynomial (p, q)` computes the S-polynomial `S(p, q)` of two nonzero polynomials. *)
  val sPolynomial : poly * poly -> poly

  (* `divmodWithCofactors (f, gs)` divides `f` by `gs`, returning a checkable `cofactor_cert`. *)
  val divmodWithCofactors : poly * poly list -> cofactor_cert

  (* `verifyCofactorCert cert` independently checks `dividend = sum_i q_i * g_i + remainder`. *)
  val verifyCofactorCert : cofactor_cert -> bool

  (* `groebnerBasis bdg (r, gens)` computes the reduced Groebner basis via Gebauer-Moller + Sugar. *)
  val groebnerBasis : budget -> ring * poly list -> basis_result

  (* `idealMembership bdg (r, gens, f)` tests `f in <gens>` and returns `(isMember, cert)`. *)
  val idealMembership : budget -> ring * poly list * poly -> bool * cofactor_cert option

  (* `idealEqual bdg (r, gens1, gens2)` checks `<gens1> = <gens2>` via canonical reduced bases. *)
  val idealEqual : budget -> ring * poly list * poly list -> bool option

  (* `eliminationIdeal bdg (r, k, gens)` eliminates the first `k` variables via a `Block` order. *)
  val eliminationIdeal : budget -> ring * int * poly list -> basis_result

  (* `idealIntersection bdg (r, gens1, gens2)` computes `<gens1> cap <gens2>` via auxiliary variable `t`. *)
  val idealIntersection : budget -> ring * poly list * poly list -> basis_result

  (* `radicalMembership bdg (r, gens, f)` tests `f in sqrt(<gens>)` via Rabinowitsch's trick. *)
  val radicalMembership : budget -> ring * poly list * poly -> bool option

  (* `fromTerm (r, enc, tm)` converts a ring `Term.t` into a canonical `poly`. *)
  val fromTerm : ring * ring_encoding * Term.t -> poly

  (* `toTerm (enc, p)` converts a canonical `poly` back into a ring `Term.t`. *)
  val toTerm : ring_encoding * poly -> Term.t

  (* `formatPoly p` renders `p` in readable algebraic notation (e.g. `x^2*y - 3*z + 1`). *)
  val formatPoly : poly -> string
end
