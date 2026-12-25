(* Certified arbitrary-precision numerical calculus: adaptive Gauss-Legendre
   and tanh-sinh quadrature, Euler-Maclaurin summation, and certified roots.

   Area: Mathematics, time, and finance

   Equivalents: FLINT `arb_calc`, `acb_calc`; PARI/GP `intnumgauss`, `polrootsreal`. *)
signature BALL_CALC =
sig
  (* ---- Configuration types ---- *)

  (* Resource and accuracy options for certified numerical quadrature. *)
  type quad_opts = {
    relTolBits : int,
    absTolBits : int,
    maxEvals : int,
    maxDepth : int
  }

  (* Resource and accuracy options for certified root finding and polishing. *)
  type root_opts = {
    tolBits : int,
    maxIters : int
  }

  (* Outcome of certified root isolation / polishing. *)
  datatype 'a root_result =
      UniqueRoot of 'a    (* Certified existence and uniqueness of a simple root inside the ball. *)
    | Uncertified of 'a   (* Enclosing ball narrowed to budget without a uniqueness proof. *)
    | NoRoot              (* Proven that no root lies in the initial search region. *)

  (* Default quadrature options (`relTolBits = 100`, `absTolBits = 100`, `maxEvals = 16384`, `maxDepth = 16`). *)
  val defaultQuadOpts : quad_opts

  (* Default root-finding options (`tolBits = 100`, `maxIters = 128`). *)
  val defaultRootOpts : root_opts

  (* ---- Certified quadrature and summation ---- *)

  (* `integrateReal prec opts (f, a, b)` computes a certified enclosure of `integral_a^b f(t) dt` via Gauss-Legendre.

     The integrand `f` accepts a `ComplexBall.t` so Cauchy holomorphic bounds on Bernstein ellipses certify error. *)
  val integrateReal : int -> quad_opts -> (int -> ComplexBall.t -> ComplexBall.t) * RealBall.t * RealBall.t -> RealBall.t

  (* `integrateRealTanhSinh prec opts (f, a, b)` integrates `f` on `[a, b]` using tanh-sinh quadrature for endpoint singularities. *)
  val integrateRealTanhSinh : int -> quad_opts -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t

  (* `integrateComplex prec opts (f, a, b)` computes a certified complex line integral along segment `[a, b]`. *)
  val integrateComplex : int -> quad_opts -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `sumEulerMaclaurin prec {maxTerms} {term, tailBound, start, order}` certifies `sum_{k >= start} term(k)`. *)
  val sumEulerMaclaurin : int -> {maxTerms : int} ->
                          {term : int -> BallSeries.real_series -> BallSeries.real_series,
                           tailBound : int -> int -> RealBall.t,
                           start : int,
                           order : int} -> RealBall.t

  (* ---- Certified root finding and exact-polynomial root isolation ---- *)

  (* `findRootReal prec opts (fJet, bracket)` certifies a simple real root inside `bracket` via interval Newton. *)
  val findRootReal : int -> root_opts -> (int -> RealBall.t -> RealBall.t * RealBall.t) * RealBall.t -> RealBall.t root_result

  (* `findRootComplex prec opts (fJet, box)` certifies a simple complex root inside `box` via Krawczyk iteration. *)
  val findRootComplex : int -> root_opts -> (int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t) * ComplexBall.t ->
                        ComplexBall.t root_result

  (* `refinePolyRootReal prec opts (coeffs, bracket)` polishes a real root of exact polynomial `sum c_k x^k`. *)
  val refinePolyRootReal : int -> root_opts -> Rational.t list * RealBall.t -> RealBall.t root_result

  (* `refinePolyRootComplex prec opts (coeffs, box)` polishes a complex root of exact polynomial `sum c_k z^k`. *)
  val refinePolyRootComplex : int -> root_opts -> Rational.t list * ComplexBall.t -> ComplexBall.t root_result

  (* `isolateRealPolyRoots prec coeffs` isolates all distinct real roots of exact polynomial `sum c_k x^k` in ascending order.

     Example: `List.length (isolateRealPolyRoots 64 [Rational.fromInt ~2, Rational.zero, Rational.one]) = 2` *)
  val isolateRealPolyRoots : int -> Rational.t list -> RealBall.t list
end
