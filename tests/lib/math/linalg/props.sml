(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/realinf math/linalg *)
(* QuickCheck property laws for lib/math/linalg:
   1. IntMat and RatMat transpose/product (A*B)^T = B^T*A^T and det(A*B) = det(A)*det(B).
   2. IntMat.hnfWithTransform unimodular column-space invariant A*U = H, |det U| = 1.
   3. IntMat.snfWithTransforms U*A*V = diag(d), |det U| = |det V| = 1, and divisibility chain.
   4. Lattice.lllGram size-reduced and Lovasz invariants plus det(Gram) preservation. *)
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

  (* Law 2: IntMat.hnfWithTransform unimodular column-space invariant A*U = H *)
  fun lawHnfUnimodularInvariant () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (1, 5), Gen.intRange (1, 5)), Gen.intRange (1, 100000))
      fun show ((r, c), seed) = Int.toString r ^ "x" ^ Int.toString c ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-hnf-unimodular", 80,
        Prop.forAllGen (gen, show) (fn ((r, c), seed) =>
          let
            val a = mkIntMat (r, c, seed, 11)
            val {h, u} = IntMat.hnfWithTransform a
            val hOnly = IntMat.hnf a
            val off = IntMat.cols h - IntMat.cols hOnly
            val hMatchesHnf =
              off >= 0 andalso
              IntMat.rows hOnly = r andalso
              List.all (fn i =>
                List.all (fn j =>
                  if j < off then IntMat.sub (h, i, j) = z 0
                  else IntMat.sub (h, i, j) = IntMat.sub (hOnly, i, j - off))
                  (List.tabulate (c, fn j => j)))
                (List.tabulate (r, fn i => i))
            val eqOk = IntMat.mul (a, u) = h andalso hMatchesHnf
            val unimodOk = IntInf.abs (IntMat.det u) = z 1
            val sqCanonOk =
              if r <> c orelse IntMat.det a = z 0 then true
              else
                List.all (fn i =>
                  IntMat.sub (h, i, i) > z 0 andalso
                  List.all (fn j =>
                    if i > j then IntMat.sub (h, i, j) = z 0
                    else if i < j then
                      IntMat.sub (h, i, j) >= z 0 andalso IntMat.sub (h, i, j) < IntMat.sub (h, i, i)
                    else true) (List.tabulate (c, fn j => j)))
                  (List.tabulate (r, fn i => i))
          in
            Prop.holds (eqOk andalso unimodOk andalso sqCanonOk)
          end))
    end

  (* Law 3: IntMat.snfWithTransforms unimodularity, U*A*V = diag(d), and divisibility *)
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
                  dNext = z 0 orelse IntInf.rem (dCur, dNext) = z 0
                end) (List.tabulate (Int.max (0, k - 1), fn i => i))
          in
            Prop.holds (unimodOk andalso diagOk andalso divOk)
          end))
    end

  (* Law 4: Lattice.lllGram Lovasz / size-reduced invariants and det(Gram) preservation *)
  fun lawLatticeLllGram () =
    let
      val gen = Gen.pair (Gen.intRange (2, 4), Gen.intRange (1, 100000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("linalg-lll-gram", 60,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            val b = mkIntMat (n, n, seed, 37)
            val gram = IntMat.add (IntMat.mul (IntMat.transpose b, b), IntMat.identity n)
            val delta = R.make (z 99, z 100)
            val u = Lattice.lllGram {delta = delta} gram
            val gRed = IntMat.mul (IntMat.transpose u, IntMat.mul (gram, u))
            val unimodOk = IntInf.abs (IntMat.det u) = z 1
            val detOk = IntMat.det gRed = IntMat.det gram
            val lllOk = isLllReducedGram (delta, gRed)
          in
            Prop.holds (unimodOk andalso detOk andalso lllOk)
          end))
    end

  val tests =
    Test.describe "math/linalg/props"
      [Test.it "law-mat-transpose-det" lawMatTransposeAndDet,
       Test.it "law-hnf-unimodular" lawHnfUnimodularInvariant,
       Test.it "law-snf-divisibility" lawSnfDivisibility,
       Test.it "law-lll-gram" lawLatticeLllGram]
end

structure LinalgPropsTestsMain =
  Main (struct val name = "math/linalg/props" val tests = LinalgPropsTests.tests end)
val () = LinalgPropsTestsMain.main ()
