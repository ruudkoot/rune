(* Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)` over `Q`, `C`, and
   generic `FieldCtx` domains.

   Supports Liu's genus-2 local/global reduction, Igusa invariants, minimal and
   extremal integral models, Stoll-Cremona reduction, Kedlaya-Harvey p-adic
   Frobenius and zeta characteristic polynomials, Molin-Neurohr complex period
   matrices, Stoll's rational-point sieve, automorphisms, and isomorphisms.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `genus2red`, `genus2igusa`, `genus2charpoly`,
   `hyperellred`, `hyperellminimalmodel`, `hyperellminimaldisc`,
   `hyperellextremalmodels`, `hyperellcharpoly`, `hyperelldisc`,
   `hyperellisoncurve`, `hyperellordinate`, `hyperellchangecurve`,
   `hyperellchangepoint`, `hyperellchangepointinv`, `hyperellchangecompose`,
   `hyperellchangeinvert`, `hyperellpadicfrobenius`, `hyperellperiods`,
   `hyperellratpoints`, `hyperellauto`, `hyperellisisom`; SageMath
   `HyperellipticCurve`. *)
signature HYPERELL =
sig
  (* ---- Types ---- *)

  (* Hyperelliptic curve model `y^2 + q(x)*y = p(x)` over coefficient type `'a`. *)
  type 'a curve = {p : 'a PolyCtx.poly, q : 'a PolyCtx.poly}

  (* Affine or infinity point on a hyperelliptic curve. *)
  datatype 'a point =
      InfPlus             (* Positive / unique point at infinity. *)
    | InfMinus            (* Negative point at infinity (even-degree models). *)
    | Affine of 'a * 'a   (* Affine point `(x, y)` on the curve. *)

  (* Projective coordinate change `(M in GL_2, e in K^*, H(x))` on `y^2 + Q*y = P`. *)
  type 'a change = {
    m00 : 'a, m01 : 'a, m10 : 'a, m11 : 'a,
    e : 'a,
    h : 'a PolyCtx.poly
  }

  (* Igusa-Clebsch / Igusa invariants `[J2, J4, J6, J8, J10]` of a genus-2 curve. *)
  type igusa_invs = {
    j2 : Rational.t,
    j4 : Rational.t,
    j6 : Rational.t,
    j8 : Rational.t,
    j10 : Rational.t
  }

  (* Liu's genus-2 reduction report (`genus2red`). *)
  type genus2_red = {
    conductor : IntInf.int,
    conductorFactor : FactorInt.factorization,
    minimalModel : Rational.t curve,
    localTypes : (IntInf.int * string * string) list
  }

  (* ---- Models, invariants, points, and coordinate changes ---- *)

  (* `discQ c` computes the exact discriminant of hyperelliptic curve `c / Q`.

     Equivalents: PARI/GP `hyperelldisc`. *)
  val discQ : Rational.t curve -> Rational.t

  (* `genus c` returns the arithmetic genus `g = floor((max(deg p, 2*deg q) - 1)/2)`. *)
  val genus : 'a curve -> int

  (* `isOnCurveCtx ctx (c, pt)` tests whether `pt` lies on `c`.

     Equivalents: PARI/GP `hyperellisoncurve`. *)
  val isOnCurveCtx : 'a RingCtx.field_ctx -> 'a curve * 'a point -> bool

  (* `ordinateQ (c, x)` computes all rational `y` with `(x, y)` on `c / Q`.

     Equivalents: PARI/GP `hyperellordinate`. *)
  val ordinateQ : Rational.t curve * Rational.t -> Rational.t list

  (* `changeCurveCtx ctx (c, ch)` transforms `c` under coordinate change `ch`.

     Equivalents: PARI/GP `hyperellchangecurve`. *)
  val changeCurveCtx : 'a RingCtx.field_ctx -> 'a curve * 'a change -> 'a curve

  (* `changePointCtx ctx (pt, ch)` transforms point `pt` under `ch`.

     Equivalents: PARI/GP `hyperellchangepoint`. *)
  val changePointCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changePointInvCtx ctx (pt, ch)` applies inverse transform of `ch` to `pt`.

     Equivalents: PARI/GP `hyperellchangepointinv`. *)
  val changePointInvCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changeComposeCtx ctx (c1, c2)` composes two hyperelliptic coordinate changes.

     Equivalents: PARI/GP `hyperellchangecompose`. *)
  val changeComposeCtx : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change

  (* `changeInvertCtx ctx ch` inverts coordinate change `ch`.

     Equivalents: PARI/GP `hyperellchangeinvert`. *)
  val changeInvertCtx : 'a RingCtx.field_ctx -> 'a change -> 'a change

  (* ---- Reduction, minimal models, and genus-2 invariants ---- *)

  (* `genus2Igusa c` computes Igusa invariants `[J2, J4, J6, J8, J10]` of genus-2 curve `c`.

     Equivalents: PARI/GP `genus2igusa`. *)
  val genus2Igusa : Rational.t curve -> igusa_invs

  (* `genus2Red (c, primeOpt)` runs Qing Liu's genus-2 reduction algorithm globally (`NONE`) or at `primeOpt`.

     Equivalents: PARI/GP `genus2red`. *)
  val genus2Red : Rational.t curve * IntInf.int option -> genus2_red

  (* `red c` reduces the binary form and coefficients of `c / Q` via Stoll-Cremona reduction.

     Equivalents: PARI/GP `hyperellred`. *)
  val red : Rational.t curve -> Rational.t curve * Rational.t change

  (* `minimalModel c` computes a global minimal integral model of `c / Q` and coordinate transform.

     Equivalents: PARI/GP `hyperellminimalmodel`. *)
  val minimalModel : Rational.t curve -> Rational.t curve * Rational.t change

  (* `minimalDisc c` returns the minimal integral discriminant of `c / Q`.

     Equivalents: PARI/GP `hyperellminimaldisc`. *)
  val minimalDisc : Rational.t curve -> IntInf.int

  (* `extremalModels (c, prime)` computes all extremal integral models of `c` at `prime`.

     Equivalents: PARI/GP `hyperellextremalmodels`. *)
  val extremalModels : Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list

  (* ---- Point counting, Kedlaya-Harvey p-adic Frobenius, periods, rational points, isomorphisms ---- *)

  (* `padicFrobenius (c, p, relPrec)` computes the `2g`-by-`2g` Frobenius matrix on Monsky-Washnitzer cohomology via Kedlaya-Harvey.

     Equivalents: PARI/GP `hyperellpadicfrobenius`. *)
  val padicFrobenius : Rational.t curve * IntInf.int * int -> Padic.t vector vector

  (* `charPoly (c, p)` computes the Frobenius characteristic polynomial `L_p(T)` of `c` at good odd prime `p`.

     Equivalents: PARI/GP `hyperellcharpoly`. *)
  val charPoly : Rational.t curve * IntInf.int -> IntPoly.t

  (* `genus2CharPoly (c, p)` computes the Frobenius characteristic polynomial of genus-2 curve `c` mod `p`.

     Equivalents: PARI/GP `genus2charpoly`. *)
  val genus2CharPoly : Rational.t curve * IntInf.int -> IntPoly.t

  (* `periods prec c` computes the `g`-by-`2g` big period matrix `(Omega_1 | Omega_2)` of `c / C` at `prec` bits.

     Equivalents: PARI/GP `hyperellperiods`. *)
  val periods : int -> ComplexBall.t curve -> BallLinAlg.complex_mat

  (* `ratPoints (c, heightBound)` finds all rational points on `c / Q` of naive x-height `<= heightBound`.

     Equivalents: PARI/GP `hyperellratpoints`. *)
  val ratPoints : Rational.t curve * IntInf.int -> Rational.t point list

  (* `auto c` computes the rational automorphism group of `c`.

     Equivalents: PARI/GP `hyperellauto`. *)
  val auto : Rational.t curve -> Rational.t change list

  (* `isIsom (c1, c2)` tests isomorphism between `c1` and `c2`, returning all isomorphisms `c1 -> c2`.

     Equivalents: PARI/GP `hyperellisisom`. *)
  val isIsom : Rational.t curve * Rational.t curve -> Rational.t change list
end
