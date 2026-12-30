(* libraries: test/unit test/property rational random math/algebra math/nt math/poly math/realinf math/linalg *)
(* QuickCheck property laws for lib/math/linalg (P0.M4a Magma/GAP row-vector conventions):
   1. IntMat and RatMat transpose/product (A*B)^T = B^T*A^T and det(A*B) = det(A)*det(B).
   2. IntMat.hnfWithTransform unimodular row-HNF invariant T*A = H, |det T| = 1, plus colHnfWithTransform A*U = Hc.
   3. IntMat.snfWithTransforms U*A*V = diag(d), |det U| = |det V| = 1, ascending divisibility d_i | d_{i+1}, elementaryDivisors.
   4. Lattice.lllGram size-reduced and Lovasz invariants under T*G*T^T plus det(Gram) preservation.
   5. Pfaffian (IntMat & MatCtx) pf(A)^2 = det(A), congruence pf(B*A*B^T) = det(B)*pf(A), plus kronecker/directSum det & trace.
   6. RatMat.echelonForm (transform*A = echelon), left ker / rightKer, row image / colSpace rank-nullity laws.
   7. MatCtx.hnfEuclidean & MatCtx.snfEuclidean over F_5[x] (T*A = H, U*A*V = diag(d), monic ascending divisibility).
   8. Lattice.bkz, Lattice.seysen, and Lattice.dualGram invariants on full-rank row bases. *)
structure LinalgPropsTests =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun mkIntMat (r : int, c : int, seed : int, salt : int) : IntMat.t =
    IntMat.tabulate (r, c, fn (i, j) =>
      let val v = ((seed * 41 + salt * 19 + i * 73 + j * 53 + 7) mod 21) - 10
      in z v end)

  fun mkRatMat (r : int, c : int, seed : int, salt : int) : RatMat.t =
    RatMat.fromIntMat (mkIntMat (r, c, seed, salt))

  fun isRowHnf (h : IntMat.t) : bool =
    let
      val r = IntMat.rows h
      val c = IntMat.cols h
      fun firstNzCol i =
        let
          fun go j =
            if j >= c then NONE
            else if IntMat.sub (h, i, j) <> z 0 then SOME j
            else go (j + 1)
        in
          go 0
        end
      fun checkRows (i, prevPiv, seenZero) =
        if i >= r then true
        else
          case firstNzCol i of
            NONE => checkRows (i + 1, prevPiv, true)
          | SOME pCol =>
              if seenZero orelse pCol <= prevPiv then false
              else
                let
                  val piv = IntMat.sub (h, i, pCol)
                  val aboveOk =
                    List.all (fn k =>
                      let val v = IntMat.sub (h, k, pCol) in
                        v >= z 0 andalso v < piv
                      end) (List.tabulate (i, fn k => k))
                in
                  piv > z 0 andalso aboveOk andalso checkRows (i + 1, pCol, false)
                end
    in
      checkRows (0, ~1, false)
    end

  fun isRrefRat (e : RatMat.t, pivs : int vector, rk : int) : bool =
    let
      val m = RatMat.rows e
      val n = RatMat.cols e
    in
      Vector.length pivs = rk andalso
      rk <= m andalso rk <= n andalso
      List.all (fn i =>
        let
          val pCol = Vector.sub (pivs, i)
          val incOk = i = 0 orelse Vector.sub (pivs, i - 1) < pCol
          val beforeZero =
            List.all (fn j => R.isZero (RatMat.sub (e, i, j)))
              (List.tabulate (pCol, fn j => j))
          val colUnit =
            List.all (fn k =>
              if k = i then RatMat.sub (e, k, pCol) = R.one
              else R.isZero (RatMat.sub (e, k, pCol)))
              (List.tabulate (m, fn k => k))
        in
          incOk andalso beforeZero andalso colUnit
        end) (List.tabulate (rk, fn i => i)) andalso
      List.all (fn i =>
        List.all (fn j => R.isZero (RatMat.sub (e, i, j)))
          (List.tabulate (n, fn j => j)))
        (List.tabulate (m - rk, fn k => rk + k))
    end

  (* Exact rational Gram-Schmidt & LLL verification for symmetric PD Gram matrix G *)
  fun isLllReducedGram (delta : R.t, g : IntMat.t) : bool =
    let
      val n = IntMat.rows g
      val gRat = RatMat.fromIntMat g
      val mu = Array.tabulate (n, fn _ => Array.array (n, R.zero))
      val bNorm = Array.array (n, R.zero)
      fun compute i =
        if i >= n then true
        else
          let
            fun loopJ j =
              if j >= i then ()
              else
                let
                  val gij = RatMat.sub (gRat, i, j)
                  fun sumK (k, acc) =
                    if k >= j then acc
                    else
                      let
                        val mik = Array.sub (Array.sub (mu, i), k)
                        val mjk = Array.sub (Array.sub (mu, j), k)
                        val nk = Array.sub (bNorm, k)
                      in
                        sumK (k + 1, R.+ (acc, R.* (R.* (mik, mjk), nk)))
                      end
                  val nj = Array.sub (bNorm, j)
                  val mij = R./ (R.- (gij, sumK (0, R.zero)), nj)
                in
                  Array.update (Array.sub (mu, i), j, mij);
                  loopJ (j + 1)
                end
            val () = loopJ 0
            fun sumDiag (k, acc) =
              if k >= i then acc
              else
                let
                  val mik = Array.sub (Array.sub (mu, i), k)
                  val nk = Array.sub (bNorm, k)
                in
                  sumDiag (k + 1, R.+ (acc, R.* (R.* (mik, mik), nk)))
                end
            val ni = R.- (RatMat.sub (gRat, i, i), sumDiag (0, R.zero))
          in
            if R.<= (ni, R.zero) then false
            else (Array.update (bNorm, i, ni); compute (i + 1))
          end
      val half = R.make (z 1, z 2)
    in
      compute 0 andalso
      List.all (fn i =>
        List.all (fn j =>
          R.<= (R.abs (Array.sub (Array.sub (mu, i), j)), half))
          (List.tabulate (i, fn j => j)))
        (List.tabulate (n, fn i => i)) andalso
      List.all (fn k =>
        let
          val mkk1 = Array.sub (Array.sub (mu, k), k - 1)
          val lhs = R.* (delta, Array.sub (bNorm, k - 1))
          val rhs = R.+ (Array.sub (bNorm, k), R.* (R.* (mkk1, mkk1), Array.sub (bNorm, k - 1)))
        in
          R.<= (lhs, rhs)
        end) (List.tabulate (Int.max (0, n - 1), fn k => k + 1))
    end

  fun seysenDefect (bRows : IntMat.t) : R.t =
    let
      val g = IntMat.mul (bRows, IntMat.transpose bRows)
      val gInv = Lattice.dualGram g
      val n = IntMat.rows g
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val gii = R.fromIntInf (IntMat.sub (g, i, i))
            val hii = RatMat.sub (gInv, i, i)
          in
            loop (i + 1, R.+ (acc, R.* (gii, hii)))
          end
    in
      loop (0, R.zero)
    end

  val f5FieldCtx : IntInf.int RingCtx.field_ctx =
    let
      val p = z 5
      fun norm x = IntInf.mod (x, p)
      fun inv x =
        case IntInf.toInt (norm x) of
          1 => z 1
        | 2 => z 3
        | 3 => z 2
        | 4 => z 4
        | _ => raise MathError.Error {kind = MathError.DivByZero, oper = "f5Inv", msg = "zero"}
      val ring : IntInf.int RingCtx.ring_ctx = {
        add = fn (a, b) => norm (IntInf.+ (a, b)),
        characteristic = p,
        compare = IntInf.compare,
        equal = fn (a, b) => norm a = norm b,
        fromInt = norm,
        invOpt = fn a => if norm a = z 0 then NONE else SOME (inv a),
        isCommutative = true,
        isZero = fn a => norm a = z 0,
        mul = fn (a, b) => norm (IntInf.* (a, b)),
        name = "F_5",
        neg = fn a => norm (IntInf.- (p, a)),
        one = z 1,
        sub = fn (a, b) => norm (IntInf.- (a, b)),
        toString = IntInf.toString,
        zero = z 0
      }
    in
      {divF = fn (a, b) => norm (IntInf.* (a, inv b)),
       fromRational = fn qv => norm (IntInf.* (norm (R.num qv), inv (R.den qv))),
       inv = inv,
       ring = ring}
    end

  val f5PolyEucCtx : IntInf.int PolyCtx.poly RingCtx.euclidean_ctx =
    PolyCtx.polyEuclideanCtx f5FieldCtx

  (* Law 1: IntMat & RatMat transpose-mul and det-mul *)
  fun lawMatTransposeAndDet () =
    let
      val gen = Gen.pair (Gen.triple (Gen.intRange (1, 5), Gen.intRange (1, 5), Gen.intRange (1, 5)),
                          Gen.intRange (1, 100000))
      fun show ((r, k, c), seed) =
        Int.toString r ^ "x" ^ Int.toString k ^ "x" ^ Int.toString c ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-mat-transpose-det", 100,
        Prop.forAllGen (gen, show) (fn ((r, k, c), seed) =>
          let
            val aI = mkIntMat (r, k, seed, 1)
            val bI = mkIntMat (k, c, seed, 2)
            val tOkI =
              IntMat.transpose (IntMat.mul (aI, bI)) =
              IntMat.mul (IntMat.transpose bI, IntMat.transpose aI)
            val s1I = mkIntMat (r, r, seed, 3)
            val s2I = mkIntMat (r, r, seed, 4)
            val dOkI = IntMat.det (IntMat.mul (s1I, s2I)) = IntInf.* (IntMat.det s1I, IntMat.det s2I)

            val aQ = RatMat.scale (R.make (z 1, z 3), mkRatMat (r, k, seed, 5))
            val bQ = RatMat.scale (R.make (z 1, z 2), mkRatMat (k, c, seed, 6))
            val tOkQ =
              RatMat.transpose (RatMat.mul (aQ, bQ)) =
              RatMat.mul (RatMat.transpose bQ, RatMat.transpose aQ)
            val s1Q = RatMat.scale (R.make (z 1, z 3), mkRatMat (r, r, seed, 7))
            val s2Q = RatMat.scale (R.make (z 1, z 5), mkRatMat (r, r, seed, 8))
            val dOkQ = RatMat.det (RatMat.mul (s1Q, s2Q)) = R.* (RatMat.det s1Q, RatMat.det s2Q)
          in
            Prop.holds (tOkI andalso dOkI andalso tOkQ andalso dOkQ)
          end))
    end

  (* Law 2: IntMat.hnfWithTransform unimodular row-HNF invariant T*A = H, plus colHnfWithTransform *)
  fun lawHnfUnimodularInvariant () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 5), Gen.intRange (1, 5)), Gen.intRange (1, 100000))
      fun show ((r, c), seed) = Int.toString r ^ "x" ^ Int.toString c ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-hnf-unimodular", 80,
        Prop.forAllGen (gen, show) (fn ((r, c), seed) =>
          let
            val a = mkIntMat (r, c, seed, 11)
            val {h, t} = IntMat.hnfWithTransform a
            val hOnly = IntMat.hnf a
            val rowEqOk = IntMat.mul (t, a) = h andalso h = hOnly
            val rowUnimodOk = IntInf.abs (IntMat.det t) = z 1
            val rowCanonOk = isRowHnf h
            val {h = hc, u = uc} = IntMat.colHnfWithTransform a
            val hcOnly = IntMat.colHnf a
            val off = IntMat.cols hc - IntMat.cols hcOnly
            val colMatches =
              off >= 0 andalso IntMat.rows hcOnly = r andalso
              List.all (fn i =>
                List.all (fn j =>
                  if j < off then IntMat.sub (hc, i, j) = z 0
                  else IntMat.sub (hc, i, j) = IntMat.sub (hcOnly, i, j - off))
                  (List.tabulate (c, fn j => j)))
                (List.tabulate (r, fn i => i))
            val colOk = IntMat.mul (a, uc) = hc andalso IntInf.abs (IntMat.det uc) = z 1 andalso colMatches
          in
            Prop.holds (rowEqOk andalso rowUnimodOk andalso rowCanonOk andalso colOk)
          end))
    end

  (* Law 3: IntMat.snfWithTransforms unimodularity, U*A*V = diag(d), ascending divisibility, elementaryDivisors *)
  fun lawSnfDivisibility () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 5), Gen.intRange (1, 5)), Gen.intRange (1, 100000))
      fun show ((r, c), seed) = Int.toString r ^ "x" ^ Int.toString c ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-snf-divisibility", 80,
        Prop.forAllGen (gen, show) (fn ((r, c), seed) =>
          let
            val a = mkIntMat (r, c, seed, 23)
            val {u, v, d} = IntMat.snfWithTransforms a
            val dOnly = IntMat.snf a
            val eds = IntMat.elementaryDivisors a
            val prod = IntMat.mul (u, IntMat.mul (a, v))
            val unimodOk =
              IntInf.abs (IntMat.det u) = z 1 andalso IntInf.abs (IntMat.det v) = z 1
            val k = Int.min (r, c)
            val diagOk =
              d = dOnly andalso
              Vector.length d = k andalso
              List.all (fn i =>
                List.all (fn j =>
                  if i = j then IntMat.sub (prod, i, j) = Vector.sub (d, i)
                  else IntMat.sub (prod, i, j) = z 0)
                  (List.tabulate (c, fn j => j)))
                (List.tabulate (r, fn i => i))
            val divOk =
              List.all (fn i => Vector.sub (d, i) >= z 0) (List.tabulate (k, fn i => i)) andalso
              List.all (fn i =>
                let
                  val dCur = Vector.sub (d, i)
                  val dNext = Vector.sub (d, i + 1)
                in
                  if dCur = z 0 then dNext = z 0
                  else dNext = z 0 orelse IntInf.rem (dNext, dCur) = z 0
                end) (List.tabulate (Int.max (0, k - 1), fn i => i))
            val posList =
              List.filter (fn x => x > z 0) (List.tabulate (k, fn i => Vector.sub (d, i)))
            val edsOk = eds = posList
          in
            Prop.holds (unimodOk andalso diagOk andalso divOk andalso edsOk)
          end))
    end

  (* Law 4: Lattice.lllGram Lovasz / size-reduced invariants under T*G*T^T and det(Gram) preservation *)
  fun lawLatticeLllGram () =
    let
      val gen = Gen.pair (Gen.intRange (2, 4), Gen.intRange (1, 100000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-lll-gram", 60,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            val b = mkIntMat (n, n, seed, 37)
            val gram = IntMat.add (IntMat.mul (b, IntMat.transpose b), IntMat.identity n)
            val delta = R.make (z 99, z 100)
            val t = Lattice.lllGram {delta = delta} gram
            val gRed = IntMat.mul (t, IntMat.mul (gram, IntMat.transpose t))
            val unimodOk = IntInf.abs (IntMat.det t) = z 1
            val detOk = IntMat.det gRed = IntMat.det gram
            val lllOk = isLllReducedGram (delta, gRed)
          in
            Prop.holds (unimodOk andalso detOk andalso lllOk)
          end))
    end

  (* Law 5: Pfaffian (IntMat & MatCtx) + Kronecker / directSum det & trace laws *)
  fun lawPfaffianAndKronecker () =
    let
      val gen = Gen.pair (Gen.intRange (1, 3), Gen.intRange (1, 100000))
      fun show (halfN, seed) = "2k=" ^ Int.toString (2 * halfN) ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-pfaffian-kronecker", 60,
        Prop.forAllGen (gen, show) (fn (halfN, seed) =>
          let
            val n = 2 * halfN
            val m = mkIntMat (n, n, seed, 43)
            val skew = IntMat.subMat (m, IntMat.transpose m)
            val pf = IntMat.pfaffian skew
            val pfCtx = MatCtx.pfaffian RingCtx.intRingCtx (IntMat.toRows skew)
            val detSkew = IntMat.det skew
            val bMat = IntMat.tabulate (n, n, fn (i, j) =>
              z (((seed * 17 + i * 29 + j * 13 + 3) mod 7) - 3))
            val cong = IntMat.mul (bMat, IntMat.mul (skew, IntMat.transpose bMat))
            val pfOk =
              pf = pfCtx andalso
              IntInf.* (pf, pf) = detSkew andalso
              IntMat.pfaffian cong = IntInf.* (IntMat.det bMat, pf)

            val na = (seed mod 2) + 2
            val nb = ((seed div 2) mod 2) + 2
            val a = mkIntMat (na, na, seed, 51)
            val b = mkIntMat (nb, nb, seed, 57)
            val kr = IntMat.kronecker (a, b)
            val ds = IntMat.directSum [a, b]
            val krOk =
              IntMat.trace kr = IntInf.* (IntMat.trace a, IntMat.trace b) andalso
              IntMat.det kr = IntInf.* (IntInf.pow (IntMat.det a, nb), IntInf.pow (IntMat.det b, na)) andalso
              IntMat.det ds = IntInf.* (IntMat.det a, IntMat.det b) andalso
              IntMat.trace ds = IntInf.+ (IntMat.trace a, IntMat.trace b)
          in
            Prop.holds (pfOk andalso krOk)
          end))
    end

  (* Law 6: RatMat.echelonForm, left ker / rightKer, row image / colSpace rank-nullity *)
  fun lawRatMatRowSpaceAndEchelon () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 4), Gen.intRange (1, 4)), Gen.intRange (1, 100000))
      fun show ((r, c), seed) = Int.toString r ^ "x" ^ Int.toString c ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-ratmat-echelon-ker", 80,
        Prop.forAllGen (gen, show) (fn ((r, c), seed) =>
          let
            val a = RatMat.scale (R.make (z 1, z 2), mkRatMat (r, c, seed, 61))
            val {echelon, transform, pivots, rank} = RatMat.echelonForm a
            val echOk =
              RatMat.mul (transform, a) = echelon andalso
              not (R.isZero (RatMat.det transform)) andalso
              rank = RatMat.rank a andalso
              isRrefRat (echelon, pivots, rank)
            val kLeft = RatMat.ker a
            val kRight = RatMat.rightKer a
            val imRow = RatMat.image a
            val imCol = RatMat.colSpace a
            val leftOk =
              RatMat.rows kLeft = r - rank andalso
              RatMat.cols kLeft = r andalso
              (r - rank = 0 orelse RatMat.mul (kLeft, a) = RatMat.fromIntMat (IntMat.zero (r - rank, c)))
            val rightOk =
              RatMat.rows kRight = c andalso
              RatMat.cols kRight = c - rank andalso
              (c - rank = 0 orelse RatMat.mul (a, kRight) = RatMat.fromIntMat (IntMat.zero (r, c - rank)))
            val spOk =
              RatMat.rows imRow = rank andalso RatMat.cols imRow = c andalso
              RatMat.rows imCol = r andalso RatMat.cols imCol = rank
          in
            Prop.holds (echOk andalso leftOk andalso rightOk andalso spOk)
          end))
    end

  (* Law 7: MatCtx.hnfEuclidean & snfEuclidean over F_5[x] *)
  fun lawEuclideanPolyHnfSnf () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (2, 3), Gen.intRange (2, 3)), Gen.intRange (1, 100000))
      fun show ((r, c), seed) = Int.toString r ^ "x" ^ Int.toString c ^ " seed=" ^ Int.toString seed
      val pRing = #ring f5PolyEucCtx
      fun mkPoly (seed, salt) =
        PolyCtx.normalize (#ring f5FieldCtx)
          (Vector.fromList [z ((seed + salt * 7) mod 5), z ((seed * 3 + salt * 11) mod 5), z ((seed + salt) mod 2)])
      fun eqPolyMat (a, b) =
        Vector.length a = Vector.length b andalso
        List.all (fn i =>
          let val ra = Vector.sub (a, i) val rb = Vector.sub (b, i) in
            Vector.length ra = Vector.length rb andalso
            List.all (fn j => #equal pRing (Vector.sub (ra, j), Vector.sub (rb, j)))
              (List.tabulate (Vector.length ra, fn j => j))
          end) (List.tabulate (Vector.length a, fn i => i))
      fun isMonicPoly (p : IntInf.int PolyCtx.poly) =
        let val d = PolyCtx.degree p in
          d >= 0 andalso Vector.sub (p, d) = z 1
        end
    in
      runProp ("linalg-euclidean-poly-hnf-snf", 50,
        Prop.forAllGen (gen, show) (fn ((r, c), seed) =>
          let
            val a = Vector.tabulate (r, fn i =>
              Vector.tabulate (c, fn j => mkPoly (seed, i * 13 + j * 5 + 1)))
            val {h, t} = MatCtx.hnfEuclidean f5PolyEucCtx a
            val hnfProdOk = eqPolyMat (MatCtx.mul pRing (t, a), h)
            fun checkPolyHnf (i, prevPiv, seenZero) =
              if i >= r then true
              else
                let
                  val row = Vector.sub (h, i)
                  fun findPiv j =
                    if j >= c then NONE
                    else if not (#isZero pRing (Vector.sub (row, j))) then SOME j
                    else findPiv (j + 1)
                in
                  case findPiv 0 of
                    NONE => checkPolyHnf (i + 1, prevPiv, true)
                  | SOME pCol =>
                      if seenZero orelse pCol <= prevPiv then false
                      else
                        let
                          val piv = Vector.sub (row, pCol)
                          val dp = PolyCtx.degree piv
                          val aboveOk =
                            List.all (fn k =>
                              PolyCtx.degree (Vector.sub (Vector.sub (h, k), pCol)) < dp)
                              (List.tabulate (i, fn k => k))
                        in
                          isMonicPoly piv andalso aboveOk andalso checkPolyHnf (i + 1, pCol, false)
                        end
                end
            val hnfShapeOk = checkPolyHnf (0, ~1, false)

            val {u, v, d} = MatCtx.snfEuclidean f5PolyEucCtx a
            val prod = MatCtx.mul pRing (u, MatCtx.mul pRing (a, v))
            val k = Int.min (r, c)
            val snfDiagOk =
              Vector.length d = k andalso
              List.all (fn i =>
                List.all (fn j =>
                  if i = j then #equal pRing (Vector.sub (Vector.sub (prod, i), j), Vector.sub (d, i))
                  else #isZero pRing (Vector.sub (Vector.sub (prod, i), j)))
                  (List.tabulate (c, fn j => j)))
                (List.tabulate (r, fn i => i))
            val snfDivOk =
              List.all (fn i =>
                let val di = Vector.sub (d, i) in
                  #isZero pRing di orelse isMonicPoly di
                end) (List.tabulate (k, fn i => i)) andalso
              List.all (fn i =>
                let
                  val dCur = Vector.sub (d, i)
                  val dNext = Vector.sub (d, i + 1)
                in
                  if #isZero pRing dCur then #isZero pRing dNext
                  else if #isZero pRing dNext then true
                  else Option.isSome (#exactDiv f5PolyEucCtx (dNext, dCur))
                end) (List.tabulate (Int.max (0, k - 1), fn i => i))
          in
            Prop.holds (hnfProdOk andalso hnfShapeOk andalso snfDiagOk andalso snfDivOk)
          end))
    end

  (* Law 8: Lattice.bkz, Lattice.seysen, and Lattice.dualGram on full-rank row bases *)
  fun lawLatticeBkzSeysenDual () =
    let
      val gen = Gen.pair (Gen.intRange (2, 4), Gen.intRange (1, 100000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-bkz-seysen-dual", 40,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            (* Construct full-rank skewed row basis via unimodular shears on diagonal *)
            val base = IntMat.tabulate (n, n, fn (i, j) =>
              if i = j then z (((seed + i * 7) mod 4) + 1)
              else if i < j then z (((seed * 13 + i * 5 + j * 11) mod 7) - 3)
              else z 0)
            val shear = IntMat.tabulate (n, n, fn (i, j) =>
              if i = j then z 1
              else if i > j then z (((seed * 19 + i * 3 + j * 17) mod 5) - 2)
              else z 0)
            val b = IntMat.mul (shear, base)
            val hOrig = IntMat.hnf b
            val delta = R.make (z 99, z 100)

            val tBkz = Lattice.bkz {blockSize = n, delta = delta} b
            val bBkz = IntMat.mul (tBkz, b)
            val gBkz = IntMat.mul (bBkz, IntMat.transpose bBkz)
            val bkzOk =
              IntInf.abs (IntMat.det tBkz) = z 1 andalso
              IntMat.hnf bBkz = hOrig andalso
              isLllReducedGram (delta, gBkz) andalso
              List.all (fn i => IntMat.sub (gBkz, 0, 0) <= IntMat.sub (gBkz, i, i))
                (List.tabulate (n, fn i => i))

            val tSey = Lattice.seysen b
            val bSey = IntMat.mul (tSey, b)
            val seyOk =
              IntInf.abs (IntMat.det tSey) = z 1 andalso
              IntMat.hnf bSey = hOrig andalso
              R.<= (seysenDefect bSey, seysenDefect b)

            val gOrig = IntMat.mul (b, IntMat.transpose b)
            val dual = Lattice.dualGram gOrig
            val dualOk =
              RatMat.transpose dual = dual andalso
              RatMat.mul (RatMat.fromIntMat gOrig, dual) = RatMat.identity n
          in
            Prop.holds (bkzOk andalso seyOk andalso dualOk)
          end))
    end

  val tests =
    Test.describe "math/linalg/props"
      [Test.it "law-mat-transpose-det" lawMatTransposeAndDet,
       Test.it "law-hnf-unimodular" lawHnfUnimodularInvariant,
       Test.it "law-snf-divisibility" lawSnfDivisibility,
       Test.it "law-lll-gram" lawLatticeLllGram,
       Test.it "law-pfaffian-kronecker" lawPfaffianAndKronecker,
       Test.it "law-ratmat-echelon-ker" lawRatMatRowSpaceAndEchelon,
       Test.it "law-euclidean-poly-hnf-snf" lawEuclideanPolyHnfSnf,
       Test.it "law-bkz-seysen-dual" lawLatticeBkzSeysenDual]
end

structure LinalgPropsTestsMain =
  Main (struct val name = "math/linalg/props" val tests = LinalgPropsTests.tests end)
val () = LinalgPropsTestsMain.main ()
