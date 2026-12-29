(* libraries: test/unit rational random math/algebra math/realinf math/nt *)
(* M8 black-box acceptance tests for lib/math/nt:
   ArithFn, ZnStar, Comb, MathIter, and Qfb. *)

structure ArithZnStarQfbTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intVecShow (v : int vector) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString (vecToList v)) ^ "]"

  fun infVecShow (v : IntInf.int vector) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList v)) ^ "]"

  fun intListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun ratVecShow (v : R.t vector) : string =
    "[" ^ String.concatWith ", " (List.map R.toString (vecToList v)) ^ "]"

  fun infPairShow (a : IntInf.int, b : IntInf.int) : string =
    "(" ^ IntInf.toString a ^ ", " ^ IntInf.toString b ^ ")"

  fun powMod (a0 : IntInf.int, e0 : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base, e, acc) =
        if e = z 0 then acc
        else
          let
            val acc' = if IntInf.rem (e, z 2) = z 1 then IntInf.mod (IntInf.* (acc, base), m) else acc
            val base' = IntInf.mod (IntInf.* (base, base), m)
          in
            go (base', IntInf.quot (e, z 2), acc')
          end
    in
      if m = z 1 then z 0 else go (IntInf.mod (a0, m), e0, z 1)
    end

  fun ballEnclosesRational (label : string, prec : int, b : RB.t, expected : R.t) : unit =
    let
      val target = RB.fromRational prec expected
    in
      Expect.that (label ^ "-finite", RB.isFinite b);
      Expect.that (label ^ "-overlaps", RB.overlaps (b, target));
      Expect.that (label ^ "-accurate",
        RB.isExact b orelse RB.relAccuracyBits b >= prec div 2 orelse
        (R.isZero expected andalso
         (case RB.absAccuracyBits b of SOME bits => bits >= prec div 2 | NONE => false)))
    end

  fun cballEnclosesExact (label : string, prec : int, actual : CB.t, expected : CB.t) : unit =
    (Expect.that (label ^ "-finite", CB.isFinite actual);
     Expect.that (label ^ "-overlaps", CB.overlaps (actual, expected));
     Expect.that (label ^ "-accurate",
       CB.isExact actual orelse CB.relAccuracyBits actual >= prec div 2))

  (* ---- 1. ArithFn ---- *)
  fun testArithFn () =
    let
      (* Classical multiplicative arithmetic functions *)
      val () = List.app
        (fn (n, phi, mu, d, om, bigOm) =>
          let
            val tag = IntInf.toString n
          in
            Expect.eq IntInf.toString ("eulerPhi-" ^ tag, phi, fn () => ArithFn.eulerPhi n);
            Expect.eq Int.toString ("moebius-" ^ tag, mu, fn () => ArithFn.moebius n);
            Expect.eq IntInf.toString ("numDiv-" ^ tag, d, fn () => ArithFn.numDiv n);
            Expect.eq Int.toString ("omega-" ^ tag, om, fn () => ArithFn.omega n);
            Expect.eq Int.toString ("bigOmega-" ^ tag, bigOm, fn () => ArithFn.bigOmega n)
          end)
        [(z 1, z 1, 1, z 1, 0, 0),
         (z 2, z 1, ~1, z 2, 1, 1),
         (z 4, z 2, 0, z 3, 1, 2),
         (z 6, z 2, 1, z 4, 2, 2),
         (z 12, z 4, 0, z 6, 2, 3),
         (z 30, z 8, ~1, z 8, 3, 3),
         (z 36, z 12, 0, z 9, 2, 4),
         (z 360, z 96, 0, z 24, 3, 6),
         (z 997, z 996, ~1, z 2, 1, 1),
         (z 2310, z 480, ~1, z 32, 5, 5),
         (z ~12, z 4, 0, z 6, 2, 3)]

      (* isTotient: totients and nontotients *)
      val () = List.app
        (fn t =>
          case ArithFn.isTotient t of
            NONE => Expect.fail ("isTotient-expected-SOME-" ^ IntInf.toString t)
          | SOME k =>
              (Expect.that ("isTotient-pos-" ^ IntInf.toString t, IntInf.> (k, z 0));
               Expect.eq IntInf.toString ("isTotient-phi-" ^ IntInf.toString t, t,
                 fn () => ArithFn.eulerPhi k)))
        [z 1, z 2, z 4, z 6, z 8, z 12, z 24, z 72, z 96]

      val () = List.app
        (fn nt =>
          Expect.that ("isTotient-NONE-" ^ IntInf.toString nt,
            ArithFn.isTotient nt = NONE))
        [z ~4, z 0, z 3, z 5, z 7, z 14, z 26, z 34, z 38, z 50, z 62, z 68, z 74]

      (* sigma *)
      val () = List.app
        (fn (n, k, expected) =>
          Expect.eq IntInf.toString
            ("sigma(" ^ IntInf.toString n ^ "," ^ Int.toString k ^ ")",
             expected, fn () => ArithFn.sigma (n, k)))
        [(z 12, 0, z 6),
         (z 12, 1, z 28),
         (z 12, 2, z 210),
         (z 12, 3, z 2044),
         (z 28, 1, z 56),
         (z 496, 1, z 992),
         (z 1, 5, z 1)]

      (* core, coreDisc, isFundamental, isSquareFree, isPowerful *)
      val () = List.app
        (fn (n, expC, expF) =>
          Expect.equal (fn (a, b) => a = b, infPairShow)
            ("core-" ^ IntInf.toString n, (expC, expF), fn () => ArithFn.core n))
        [(z 1, z 1, z 1),
         (z 12, z 3, z 2),
         (z ~12, z ~3, z 2),
         (z 72, z 2, z 6),
         (z 30, z 30, z 1),
         (z ~98, z ~2, z 7)]

      val () = List.app
        (fn (n, expD, expF) =>
          Expect.equal (fn (a, b) => a = b, infPairShow)
            ("coreDisc-" ^ IntInf.toString n, (expD, expF), fn () => ArithFn.coreDisc n))
        [(z 12, z 12, z 1),
         (z ~12, z ~3, z 2),
         (z 5, z 5, z 1),
         (z 8, z 8, z 1),
         (z ~3, z ~3, z 1),
         (z 20, z 5, z 2),
         (z ~28, z ~7, z 2)]

      val () = List.app
        (fn (d, expected) =>
          Expect.eq Bool.toString ("isFundamental-" ^ IntInf.toString d, expected,
            fn () => ArithFn.isFundamental d))
        [(z 1, true), (z ~3, true), (z ~4, true), (z ~7, true), (z ~8, true),
         (z 5, true), (z 8, true), (z 12, true), (z ~12, false),
         (z 0, false), (z 2, false), (z 3, false), (z ~1, false), (z ~2, false)]

      val () = List.app
        (fn (n, sf, pw) =>
          let
            val tag = IntInf.toString n
          in
            Expect.eq Bool.toString ("isSquareFree-" ^ tag, sf, fn () => ArithFn.isSquareFree n);
            Expect.eq Bool.toString ("isPowerful-" ^ tag, pw, fn () => ArithFn.isPowerful n)
          end)
        [(z 0, false, true),
         (z 1, true, true),
         (z ~1, true, true),
         (z 4, false, true),
         (z 6, true, false),
         (z 8, false, true),
         (z 12, false, false),
         (z 36, false, true),
         (z 72, false, true),
         (z ~30, true, false)]

      (* kronecker symbol *)
      val () = List.app
        (fn (a, b, expected) =>
          Expect.eq Int.toString
            ("kronecker(" ^ IntInf.toString a ^ "," ^ IntInf.toString b ^ ")",
             expected, fn () => ArithFn.kronecker (a, b)))
        [(z ~1, z 2, 1),
         (z 2, z 3, ~1),
         (z 2, z 7, 1),
         (z ~3, z 5, ~1),
         (z 5, z ~1, 1),
         (z ~5, z ~1, ~1),
         (z 0, z 1, 1),
         (z 0, z ~1, 1),
         (z 0, z 2, 0),
         (z 6, z 0, 0),
         (z 1, z 0, 1),
         (z ~1, z 0, 1),
         (z 15, z 21, 0),
         (z 13, z ~24, ~1),
         (z ~23, z 2, 1),
         (z ~23, z 3, 1),
         (z 5, z 2, ~1)]

      (* hilbert symbol and Hilbert product formula: prod_v (a, b)_v = 1 *)
      val () = List.app
        (fn (a, b, pOpt, expected, tag) =>
          Expect.eq Int.toString ("hilbert-" ^ tag, expected,
            fn () => ArithFn.hilbert (a, b, pOpt)))
        [(R.fromInt 2, R.fromInt 3, SOME (z 2), ~1, "2-3-at-2"),
         (R.fromInt 3, R.fromInt 5, SOME (z 2), 1, "3-5-at-2"),
         (R.fromInt 2, R.fromInt 6, SOME (z 3), ~1, "2-6-at-3"),
         (R.fromInt ~1, R.fromInt ~1, SOME (z 2), ~1, "-1--1-at-2"),
         (R.fromInt ~1, R.fromInt ~1, NONE, ~1, "-1--1-at-oo"),
         (q (3, 5), q (~7, 11), SOME (z 2), ~1, "rat-at-2"),
         (q (3, 5), q (~7, 11), SOME (z 3), 1, "rat-at-3"),
         (q (3, 5), q (~7, 11), SOME (z 5), ~1, "rat-at-5"),
         (q (3, 5), q (~7, 11), SOME (z 7), 1, "rat-at-7"),
         (q (3, 5), q (~7, 11), SOME (z 11), 1, "rat-at-11"),
         (q (3, 5), q (~7, 11), NONE, 1, "rat-at-oo")]

      val () = List.app
        (fn (a, b, primes, tag) =>
          let
            val prodFinite =
              List.foldl (fn (p, acc) => acc * ArithFn.hilbert (a, b, SOME p)) 1 primes
            val prodAll = prodFinite * ArithFn.hilbert (a, b, NONE)
          in
            Expect.eq Int.toString ("hilbert-product-formula-" ^ tag, 1, fn () => prodAll)
          end)
        [(R.fromInt ~1, R.fromInt ~1, [z 2, z 3, z 5, z 7], "neg1-neg1"),
         (q (3, 5), q (~7, 11), [z 2, z 3, z 5, z 7, z 11, z 13], "3/5--7/11"),
         (q (~14, 15), q (26, 35), [z 2, z 3, z 5, z 7, z 13], "-14/15-26/35"),
         (q (~17, 6), q (~21, 10), [z 2, z 3, z 5, z 7, z 17], "-17/6--21/10")]

      val () = expectMathError ("hilbert-a0", MathError.Domain,
        fn () => ArithFn.hilbert (R.zero, R.one, NONE))
      val () = expectMathError ("hilbert-b0", MathError.Domain,
        fn () => ArithFn.hilbert (R.one, R.zero, SOME (z 2)))
      val () = expectMathError ("hilbert-nonprime", MathError.Domain,
        fn () => ArithFn.hilbert (R.fromInt 2, R.fromInt 3, SOME (z 15)))

      (* sumDedekind and Dedekind reciprocity law *)
      val () = List.app
        (fn (h, k, expected) =>
          Expect.eq R.toString
            ("sumDedekind(" ^ IntInf.toString h ^ "," ^ IntInf.toString k ^ ")",
             expected, fn () => ArithFn.sumDedekind (h, k)))
        [(z 1, z 1, R.zero),
         (z 1, z 6, q (5, 18)),
         (z 3, z 7, q (~1, 14)),
         (z 17, z 29, R.zero),
         (z ~5, z 13, R.zero),
         (z 7, z 19, q (3, 38))]

      val () = List.app
        (fn (h, k) =>
          let
            val lhs = R.+ (ArithFn.sumDedekind (h, k), ArithFn.sumDedekind (k, h))
            val rhs =
              R.+ (q (~1, 4),
                   R.* (q (1, 12),
                        R.+ (R.make (h, k), R.+ (R.make (k, h), R.make (z 1, IntInf.* (h, k))))))
          in
            Expect.eq R.toString
              ("dedekind-reciprocity-" ^ IntInf.toString h ^ "-" ^ IntInf.toString k,
               rhs, fn () => lhs)
          end)
        [(z 3, z 7), (z 7, z 19), (z 11, z 29), (z 17, z 43)]

      val () = expectMathError ("sumDedekind-k0", MathError.Domain, fn () => ArithFn.sumDedekind (z 1, z 0))
      val () = expectMathError ("sumDedekind-noncoprime", MathError.Domain, fn () => ArithFn.sumDedekind (z 6, z 9))

      (* ramanujanTau: tau(1..12), tau(5003), multiplicativity, Hecke relation *)
      val tau12 = [
        (1, z 1), (2, z ~24), (3, z 252), (4, z ~1472),
        (5, z 4830), (6, z ~6048), (7, z ~16744), (8, z 84480),
        (9, z ~113643), (10, z ~115920), (11, z 534612), (12, z ~370944)
      ]
      val () = List.app
        (fn (n, expected) =>
          Expect.eq IntInf.toString ("ramanujanTau-" ^ Int.toString n, expected,
            fn () => ArithFn.ramanujanTau (z n)))
        tau12

      val () = Expect.eq IntInf.toString ("ramanujanTau-5003", zs "93262719856903191252",
        fn () => ArithFn.ramanujanTau (z 5003))
      val () = Expect.eq IntInf.toString ("ramanujanTau-mult-5-7",
        IntInf.* (ArithFn.ramanujanTau (z 5), ArithFn.ramanujanTau (z 7)),
        fn () => ArithFn.ramanujanTau (z 35))
      val () = Expect.eq IntInf.toString ("ramanujanTau-mult-11-13",
        IntInf.* (ArithFn.ramanujanTau (z 11), ArithFn.ramanujanTau (z 13)),
        fn () => ArithFn.ramanujanTau (z 143))
      val () = List.app
        (fn p =>
          let
            val tp = ArithFn.ramanujanTau p
            val rhs = IntInf.- (IntInf.* (tp, tp), IntInf.pow (p, 11))
          in
            Expect.eq IntInf.toString ("ramanujanTau-hecke-" ^ IntInf.toString p, rhs,
              fn () => ArithFn.ramanujanTau (IntInf.* (p, p)))
          end)
        [z 2, z 3, z 5, z 7]
      val () = expectMathError ("ramanujanTau-0", MathError.Domain, fn () => ArithFn.ramanujanTau (z 0))
    in
      (* sumDiv & sumDivMult *)
      let
        val intCtx = RingCtx.intRingCtx
        val ratCtx = RingCtx.ratFieldCtx
      in
        Expect.eq IntInf.toString ("sumDiv-phi-360", z 360,
          fn () => ArithFn.sumDiv intCtx (z 360, ArithFn.eulerPhi));
        Expect.eq IntInf.toString ("sumDiv-sigma2-12", z 210,
          fn () => ArithFn.sumDiv intCtx (z 12, fn d => IntInf.* (d, d)));
        Expect.eq IntInf.toString ("sumDivMult-sigma1-360", ArithFn.sigma (z 360, 1),
          fn () => ArithFn.sumDivMult intCtx (z 360, fn (p, e) => IntInf.pow (p, e)));
        Expect.eq R.toString ("sumDivMult-rat-72",
          ArithFn.sumDiv (#ring ratCtx) (z 72, fn d => R.make (z 1, d)),
          fn () => ArithFn.sumDivMult (#ring ratCtx) (z 72, fn (p, e) => R.make (z 1, IntInf.pow (p, e))))
      end;

      (* dirMul, dirDiv, dirEuler *)
      let
        val intCtx = RingCtx.intRingCtx
        val a = Vector.fromList [z 1, z 2, z 3, z 4, z 5, z 6]
        val ones = Vector.fromList [z 1, z 1, z 1, z 1, z 1, z 1]
        val prod = ArithFn.dirMul intCtx (a, ones)
        val quot = ArithFn.dirDiv intCtx (prod, ones)
        val muVec = Vector.tabulate (8, fn i => z (ArithFn.moebius (z (i + 1))))
        val ones8 = Vector.tabulate (8, fn _ => z 1)
        val delta8 = Vector.tabulate (8, fn i => if i = 0 then z 1 else z 0)
        (* Euler product prod_p 1/(1 - p*p^(-s)) = sum_{n>=1} n * n^(-s) *)
        val idEuler = ArithFn.dirEuler intCtx (fn p => Vector.fromList [z 1, IntInf.~ p], 12)
        (* Euler product prod_p 1/(1 - p^(-s)) = sum_{n>=1} 1 * n^(-s) *)
        val zetaEuler = ArithFn.dirEuler intCtx (fn _ => Vector.fromList [z 1, z ~1], 10)
      in
        Expect.equal (fn (x, y) => x = y, infVecShow) ("dirMul-id*1",
          Vector.fromList [z 1, z 3, z 4, z 7, z 6, z 12], fn () => prod);
        Expect.equal (fn (x, y) => x = y, infVecShow) ("dirDiv-roundtrip", a, fn () => quot);
        Expect.equal (fn (x, y) => x = y, infVecShow) ("dirMul-mu*1=delta",
          delta8, fn () => ArithFn.dirMul intCtx (muVec, ones8));
        Expect.equal (fn (x, y) => x = y, infVecShow) ("dirDiv-1/1=delta",
          delta8, fn () => ArithFn.dirDiv intCtx (ones8, ones8));
        Expect.equal (fn (x, y) => x = y, infVecShow) ("dirEuler-id",
          Vector.tabulate (12, fn i => z (i + 1)), fn () => idEuler);
        Expect.equal (fn (x, y) => x = y, infVecShow) ("dirEuler-zeta",
          Vector.tabulate (10, fn _ => z 1), fn () => zetaEuler);
        expectMathError ("dirDiv-b1-zero", MathError.DivByZero,
          fn () => ArithFn.dirDiv intCtx (ones, Vector.fromList [z 0, z 1]))
      end;

      (* dirPowers & dirPowersSum *)
      let
        val prec = 128
        val pw2 = ArithFn.dirPowers prec (5, CB.fromInt 2)
        val pwNeg1 = ArithFn.dirPowers prec (4, CB.fromInt ~1)
        val sumSq = ArithFn.dirPowersSum prec (10, CB.fromInt 2, NONE)
        val sumH4 = ArithFn.dirPowersSum prec (4, CB.fromInt ~1, NONE)
        val sC = CB.rect (RB.fromInt 1, RB.fromInt 1)
        val pwC = ArithFn.dirPowers prec (6, sC)
        val manualSumC =
          List.foldl
            (fn (k, acc) =>
              let
                val fk = CB.fromInt (ArithFn.moebius (z (k + 1)))
                val term = CB.mul prec (fk, Vector.sub (pwC, k))
              in
                CB.add prec (acc, term)
              end)
            CB.zero
            [0, 1, 2, 3, 4, 5]
        val apiSumC =
          ArithFn.dirPowersSum prec (6, sC, SOME (fn k => CB.fromInt (ArithFn.moebius k)))
      in
        Expect.eq Int.toString ("dirPowers-len", 5, fn () => Vector.length pw2);
        cballEnclosesExact ("dirPowers-2-elem4", prec, Vector.sub (pw2, 3), CB.fromInt 16);
        cballEnclosesExact ("dirPowers-neg1-elem3", prec, Vector.sub (pwNeg1, 2), CB.fromRational prec (q (1, 3)));
        cballEnclosesExact ("dirPowersSum-sq10", prec, sumSq, CB.fromInt 385);
        cballEnclosesExact ("dirPowersSum-H4", prec, sumH4, CB.fromRational prec (q (25, 12)));
        Expect.that ("dirPowersSum-complex-weighted-overlaps", CB.overlaps (apiSumC, manualSumC))
      end
    end

  (* ---- 1b. ArithFn: continued fractions & shared exact integer LLL ---- *)
  fun testArithCfAndLll () =
    let
      fun pairListShow ps =
        "[" ^ String.concatWith ", " (List.map infPairShow ps) ^ "]"
      fun dotArr (a : IntInf.int array, b : IntInf.int array) : IntInf.int =
        let
          val n = Array.length a
          fun go (i, acc) =
            if i >= n then acc
            else go (i + 1, IntInf.+ (acc, IntInf.* (Array.sub (a, i), Array.sub (b, i))))
        in
          go (0, z 0)
        end
      fun matMul (a : IntInf.int array array, b : IntInf.int array array) : IntInf.int array array =
        let
          val r = Array.length a
          val kLen = Array.length b
          val c = if kLen = 0 then 0 else Array.length (Array.sub (b, 0))
        in
          Array.tabulate (r, fn i =>
            Array.tabulate (c, fn j =>
              let
                fun go (k, acc) =
                  if k >= kLen then acc
                  else go (k + 1, IntInf.+ (acc, IntInf.* (Array.sub (Array.sub (a, i), k),
                                                           Array.sub (Array.sub (b, k), j))))
              in
                go (0, z 0)
              end))
        end
      fun transpose (a : IntInf.int array array) : IntInf.int array array =
        let
          val r = Array.length a
          val c = if r = 0 then 0 else Array.length (Array.sub (a, 0))
        in
          Array.tabulate (c, fn j =>
            Array.tabulate (r, fn i => Array.sub (Array.sub (a, i), j)))
        end
      fun matEq (a : IntInf.int array array, b : IntInf.int array array) : bool =
        let
          val r = Array.length a
        in
          r = Array.length b andalso
          let
            fun checkRow i =
              if i >= r then true
              else
                let
                  val ra = Array.sub (a, i)
                  val rb = Array.sub (b, i)
                  val c = Array.length ra
                  fun checkCol j =
                    if j >= c then true
                    else Array.sub (ra, j) = Array.sub (rb, j) andalso checkCol (j + 1)
                in
                  c = Array.length rb andalso checkCol 0 andalso checkRow (i + 1)
                end
          in
            checkRow 0
          end
        end
    in
      (* contFracRat & contFracPnqn *)
      Expect.equal (fn (x, y) => x = y, intListShow) ("cf-0", [z 0],
        fn () => ArithFn.contFracRat R.zero);
      Expect.equal (fn (x, y) => x = y, intListShow) ("cf-5", [z 5],
        fn () => ArithFn.contFracRat (R.fromInt 5));
      Expect.equal (fn (x, y) => x = y, intListShow) ("cf-neg3", [z ~3],
        fn () => ArithFn.contFracRat (R.fromInt ~3));
      Expect.equal (fn (x, y) => x = y, intListShow) ("cf-355/113", [z 3, z 7, z 16],
        fn () => ArithFn.contFracRat (q (355, 113)));
      Expect.equal (fn (x, y) => x = y, intListShow) ("cf-415/93", [z 4, z 2, z 6, z 7],
        fn () => ArithFn.contFracRat (q (415, 93)));
      Expect.equal (fn (x, y) => x = y, intListShow) ("cf-neg7/3", [z ~3, z 1, z 2],
        fn () => ArithFn.contFracRat (q (~7, 3)));
      Expect.equal (fn (x, y) => x = y, pairListShow) ("pnqn-empty", [],
        fn () => ArithFn.contFracPnqn ([], true));
      Expect.equal (fn (x, y) => x = y, pairListShow) ("pnqn-3-7-15-1-all",
        [(z 3, z 1), (z 22, z 7), (z 333, z 106), (z 355, z 113)],
        fn () => ArithFn.contFracPnqn ([z 3, z 7, z 15, z 1], true));
      Expect.equal (fn (x, y) => x = y, pairListShow) ("pnqn-3-7-15-1-last",
        [(z 355, z 113)],
        fn () => ArithFn.contFracPnqn ([z 3, z 7, z 15, z 1], false));
      List.app
        (fn r =>
          let
            val cf = ArithFn.contFracRat r
          in
            case ArithFn.contFracPnqn (cf, false) of
              [(p, qv)] =>
                Expect.eq R.toString ("cf-pnqn-roundtrip-" ^ R.toString r, r, fn () => R.make (p, qv))
            | _ => Expect.fail ("cf-pnqn-roundtrip-unexpected-len-" ^ R.toString r)
          end)
        [R.zero, R.one, R.fromInt ~7, q (1, 13), q (~29, 17), q (104348, 33215)];

      (* integralLll: empty, single row, full-rank 3x3 with delta=3/4 and 99/100, rank-deficient *)
      let
        val d34 = q (3, 4)
        val d99 = q (99, 100)
        val (eRows, eD) = ArithFn.integralLll {delta = d34} []
        val (sRows, sD) = ArithFn.integralLll {delta = d34} [[z 3, z 4]]
        val rows3 = [[z 1, z 1, z 1], [z ~1, z 0, z 2], [z 3, z 5, z 6]]
        val (red34, dArr34) = ArithFn.integralLll {delta = d34} rows3
        val (red99, dArr99) = ArithFn.integralLll {delta = d99} rows3
        val rankDef = [[z 1, z 2, z 3], [z 2, z 4, z 6], [z 0, z 1, z 1]]
        val (redDef, dDef) = ArithFn.integralLll {delta = d34} rankDef
      in
        Expect.eq Int.toString ("integralLll-empty-rows", 0, fn () => Array.length eRows);
        Expect.eq IntInf.toString ("integralLll-empty-d0", z 1, fn () => Array.sub (eD, 0));
        Expect.eq IntInf.toString ("integralLll-single-d1", z 25, fn () => Array.sub (sD, 1));
        Expect.eq IntInf.toString ("integralLll-3x3-34-detSq", z 9, fn () => Array.sub (dArr34, 3));
        Expect.eq IntInf.toString ("integralLll-3x3-99-detSq", z 9, fn () => Array.sub (dArr99, 3));
        Expect.that ("integralLll-3x3-reduced-norm",
          IntInf.<= (dotArr (Array.sub (red34, 0), Array.sub (red34, 0)), z 2)
          andalso IntInf.<= (dotArr (Array.sub (red99, 0), Array.sub (red99, 0)), z 2));
        (* Rank-deficient: first row is zero, remaining two are nonzero and orthogonal/short *)
        Expect.eq IntInf.toString ("integralLll-rankDef-row0", z 0,
          fn () => dotArr (Array.sub (redDef, 0), Array.sub (redDef, 0)));
        Expect.that ("integralLll-rankDef-nonzero",
          IntInf.> (dotArr (Array.sub (redDef, 1), Array.sub (redDef, 1)), z 0)
          andalso IntInf.> (Array.sub (dDef, 3), z 0))
      end;

      (* lllGramCore: empty, full-rank Gram, rank-deficient PSD Gram, error validation *)
      let
        val d34 = q (3, 4)
        val res0 = ArithFn.lllGramCore {delta = d34} (Array.fromList [])
        val gram3 =
          Array.fromList
            [Array.fromList [z 3, z 1, z 14],
             Array.fromList [z 1, z 5, z 9],
             Array.fromList [z 14, z 9, z 70]]
        val res3 = ArithFn.lllGramCore {delta = d34} gram3
        val gRed3 = matMul (transpose (#u res3), matMul (gram3, #u res3))
        val gramRank1 =
          Array.fromList
            [Array.fromList [z 4, z 2, z 6],
             Array.fromList [z 2, z 1, z 3],
             Array.fromList [z 6, z 3, z 9]]
        val resR1 = ArithFn.lllGramCore {delta = d34} gramRank1
        val gRedR1 = matMul (transpose (#u resR1), matMul (gramRank1, #u resR1))
      in
        Expect.eq Int.toString ("lllGramCore-empty-z", 0, fn () => #zeroCount res0);
        Expect.eq Int.toString ("lllGramCore-3x3-z", 0, fn () => #zeroCount res3);
        Expect.that ("lllGramCore-3x3-reduced-diag",
          IntInf.<= (Array.sub (Array.sub (gRed3, 0), 0), z 5));
        Expect.eq IntInf.toString ("lllGramCore-3x3-d1-matches-g00",
          Array.sub (Array.sub (gRed3, 0), 0), fn () => Array.sub (#d res3, 1));
        Expect.eq Int.toString ("lllGramCore-rank1-z", 2, fn () => #zeroCount resR1);
        Expect.eq IntInf.toString ("lllGramCore-rank1-g22", z 1,
          fn () => Array.sub (Array.sub (gRedR1, 2), 2));
        Expect.that ("lllGramCore-rank1-zeroCols",
          Array.sub (Array.sub (gRedR1, 0), 0) = z 0
          andalso Array.sub (Array.sub (gRedR1, 1), 1) = z 0);
        Expect.that ("lllGramCore-does-not-mutate-input",
          matEq (gram3,
            Array.fromList
              [Array.fromList [z 3, z 1, z 14],
               Array.fromList [z 1, z 5, z 9],
               Array.fromList [z 14, z 9, z 70]]))
      end;

      (* LLL validation errors *)
      expectMathError ("integralLll-delta-1/4", MathError.Domain,
        fn () => ArithFn.integralLll {delta = q (1, 4)} []);
      expectMathError ("integralLll-delta-5/4", MathError.Domain,
        fn () => ArithFn.integralLll {delta = q (5, 4)} []);
      expectMathError ("integralLll-ragged", MathError.DimensionMismatch,
        fn () => ArithFn.integralLll {delta = q (3, 4)} [[z 1, z 2], [z 3]]);
      expectMathError ("lllGramCore-nonSquare", MathError.DimensionMismatch,
        fn () => ArithFn.lllGramCore {delta = q (3, 4)} (Array.fromList [Array.fromList [z 1, z 2]]));
      expectMathError ("lllGramCore-asym", MathError.Domain,
        fn () => ArithFn.lllGramCore {delta = q (3, 4)}
                   (Array.fromList [Array.fromList [z 1, z 2], Array.fromList [z 3, z 4]]));
      expectMathError ("lllGramCore-nonPSD", MathError.Domain,
        fn () => ArithFn.lllGramCore {delta = q (3, 4)}
                   (Array.fromList [Array.fromList [z 1, z 2], Array.fromList [z 2, z 1]]))
    end

  (* ---- 2. ZnStar ---- *)
  fun testZnStar () =
    let
      (* Group structures for N = 1, 8, 15, 24, 360 *)
      val () = List.app
        (fn (n, expOrder, expInvs) =>
          let
            val g = ZnStar.init n
            val ab = ZnStar.abelianGroup g
            val gs = ZnStar.gens g
            val tag = IntInf.toString n
          in
            Expect.eq IntInf.toString ("znstar-mod-" ^ tag, n, fn () => ZnStar.modulus g);
            Expect.eq IntInf.toString ("znstar-ord-" ^ tag, expOrder, fn () => AbelianGroup.order ab);
            Expect.equal (fn (a, b) => a = b, intListShow) ("znstar-invariants-" ^ tag,
              expInvs, fn () => AbelianGroup.invariants ab);
            Expect.eq Int.toString ("znstar-gens-len-" ^ tag, List.length expInvs, fn () => List.length gs);
            Expect.that ("znstar-gens-orders-" ^ tag,
              ListPair.all (fn (x, d) => ZnStar.elemOrder (x, n, NONE) = d) (gs, expInvs));
            Expect.that ("znstar-gens-coprime-" ^ tag,
              List.all (fn x => FactorInt.gcd (x, n) = z 1 andalso
                                IntInf.>= (x, z 0) andalso IntInf.< (x, n)) gs)
          end)
        [(z 1, z 1, []),
         (z 8, z 4, [z 2, z 2]),
         (z 15, z 8, [z 2, z 4]),
         (z 24, z 8, [z 2, z 2, z 2]),
         (z 360, z 96, [z 2, z 2, z 2, z 12])]

      val () = expectMathError ("znstar-init-0", MathError.Domain, fn () => ZnStar.init (z 0))

      (* primRoot *)
      val () = List.app
        (fn (n, expectedOpt) =>
          let
            val tag = IntInf.toString n
          in
            case (ZnStar.primRoot n, expectedOpt) of
              (NONE, NONE) => Expect.that ("primRoot-NONE-" ^ tag, true)
            | (SOME r, SOME expR) =>
                (Expect.eq IntInf.toString ("primRoot-" ^ tag, expR, fn () => r);
                 Expect.eq IntInf.toString ("primRoot-order-" ^ tag, ArithFn.eulerPhi n,
                   fn () => ZnStar.elemOrder (r, n, NONE)))
            | _ => Expect.fail ("primRoot-mismatch-" ^ tag)
          end)
        [(z 1, SOME (z 0)),
         (z 2, SOME (z 1)),
         (z 4, SOME (z 3)),
         (z 8, NONE),
         (z 9, SOME (z 2)),
         (z 12, NONE),
         (z 15, NONE),
         (z 24, NONE),
         (z 25, SOME (z 2)),
         (z 50, SOME (z 3)),
         (z 54, SOME (z 5))]

      (* elemOrder *)
      val () = List.app
        (fn (a, n, expected) =>
          Expect.eq IntInf.toString
            ("elemOrder(" ^ IntInf.toString a ^ "," ^ IntInf.toString n ^ ")",
             expected, fn () => ZnStar.elemOrder (a, n, NONE)))
        [(z 3, z 10, z 4),
         (z 2, z 17, z 8),
         (z 5, z 24, z 2),
         (z 7, z 360, z 12),
         (z 1, z 1, z 1)]
      val () = expectMathError ("elemOrder-noncoprime", MathError.Domain,
        fn () => ZnStar.elemOrder (z 6, z 15, NONE))

      val () = List.app
        (fn (x, b, n, expectedOpt, tag) =>
          case (ZnStar.dlog (x, b, n, NONE), expectedOpt) of
            (NONE, NONE) => Expect.that ("dlog-NONE-" ^ tag, true)
          | (SOME e, SOME expE) =>
              (Expect.eq IntInf.toString ("dlog-val-" ^ tag, expE, fn () => e);
               Expect.eq IntInf.toString ("dlog-check-" ^ tag, IntInf.mod (x, n),
                 fn () => powMod (b, e, n)))
          | _ => Expect.fail ("dlog-mismatch-" ^ tag))
        [(z 7, z 3, z 17, SOME (z 11), "3^e=7mod17"),
         (z 10, z 2, z 27, SOME (z 6), "2^e=10mod27"),
         (z 118, z 7, z 125, SOME (z 11), "7^e=118mod125"),
         (z 103, z 7, z 120, SOME (z 3), "7^e=103mod120"),
         (z 157, z 13, z 360, SOME (z 7), "13^e=157mod360"),
         (z 1, z 1, z 5, SOME (z 0), "1^e=1mod5"),
         (z 2, z 1, z 5, NONE, "1^e=2mod5-NONE"),
         (z 11, z 4, z 15, NONE, "4^e=11mod15-NONE"),
         (z 4, z 4, z 15, SOME (z 1), "4^e=4mod15"),
         (z 19, z 7, z 125, NONE, "none-7-mod125"),
         (z 13, z 7, z 120, NONE, "none-7-mod120"),
         (z 5, z 3, z 81, NONE, "none-mod81"),
         (z 7, z 5, z 24, NONE, "none-mod24"),
         (z 7, z 13, z 360, NONE, "none-mod360")]
    in
      (* Coppersmith small roots mod N and mod divisor b >= N^beta *)
      let
        (* Case 1: (x + 5)^2 = x^2 + 10x + 25 = 0 (mod 10000), root -5 *)
        val roots1 = ZnStar.coppersmith {
          polyCoeffs = Vector.fromList [z 25, z 10, z 1],
          modulus = z 10000,
          xBound = z 10,
          betaOpt = NONE
        }
        (* Case 2: x^2 - 7x - 30 = (x - 10)(x + 3) = 0 (mod 1000003), roots ~3 and 10 *)
        val roots2 = ZnStar.coppersmith {
          polyCoeffs = Vector.fromList [z ~30, z ~7, z 1],
          modulus = z 1000003,
          xBound = z 15,
          betaOpt = NONE
        }
        (* Case 3: RSA/factoring-style partial divisor b >= N^(1/2).
           N = p * q with p = 1000000033 > N^(1/2) > q = 1000000007.
           P(x) = x + (p - 7): at x = 7, P(7) = p = 0 (mod p).
           Modulo q, P(x) = x + 19 has root x = -19 which is outside xBound = 10.
           Also check P2(x) = x + (q - 7) with xBound = 100: at x = 33, P2(33) = p = 0 (mod p). *)
        val cp = zs "1000000033"
        val cq = zs "1000000007"
        val cN = IntInf.* (cp, cq)
        val rootsDiv1 = ZnStar.coppersmith {
          polyCoeffs = Vector.fromList [IntInf.- (cp, z 7), z 1],
          modulus = cN,
          xBound = z 10,
          betaOpt = SOME (q (1, 2))
        }
        val rootsDiv2 = ZnStar.coppersmith {
          polyCoeffs = Vector.fromList [IntInf.- (cq, z 7), z 1],
          modulus = cN,
          xBound = z 100,
          betaOpt = SOME (q (1, 2))
        }
        (* Case 4: non-monic gcd(leadC, n) > 1 regression cases *)
        val rootsNonMonic = ZnStar.coppersmith {
          polyCoeffs = Vector.fromList [z ~14, z ~3, z 5],
          modulus = z 35,
          xBound = z 3,
          betaOpt = SOME (q (1, 2))
        }
      in
        Expect.equal (fn (a, b) => a = b, intListShow) ("coppersmith-modN-double-root",
          [z ~5], fn () => roots1);
        Expect.equal (fn (a, b) => a = b, intListShow) ("coppersmith-modP-two-roots",
          [z ~3, z 10], fn () => roots2);
        Expect.equal (fn (a, b) => a = b, intListShow) ("coppersmith-divisor-beta-1/2-root7",
          [z 7], fn () => rootsDiv1);
        Expect.equal (fn (a, b) => a = b, intListShow) ("coppersmith-divisor-beta-1/2-root33",
          [z 33], fn () => rootsDiv2);
        Expect.that ("coppersmith-nonmonic-5x2-3x-14-mod35-has-2",
          List.exists (fn r => r = z 2) rootsNonMonic);
        expectMathError ("coppersmith-nonmonic-fRed-empty", MathError.Domain,
          fn () => ZnStar.coppersmith {
            polyCoeffs = Vector.fromList [z 0, z 0, z 5],
            modulus = z 25,
            xBound = z 3,
            betaOpt = SOME (q (1, 2))
          });
        expectMathError ("coppersmith-nonmonic-const-dEff0", MathError.Domain,
          fn () => ZnStar.coppersmith {
            polyCoeffs = Vector.fromList [z 1, z 0, z 5],
            modulus = z 25,
            xBound = z 3,
            betaOpt = SOME (q (1, 2))
          });
        expectMathError ("coppersmith-nonmonic-multistep-beta", MathError.Domain,
          fn () => ZnStar.coppersmith {
            polyCoeffs = Vector.fromList [z 1, z 3, z 8],
            modulus = z 80,
            xBound = z 3,
            betaOpt = SOME (q (1, 2))
          })
      end;

      (* Dirichlet characters, Conrey numbering, conductor, primitive, induce, decompose *)
      let
        val g15 = ZnStar.init (z 15)
        val g24 = ZnStar.init (z 24)
        val g12 = ZnStar.init (z 12)
        val chi4 = ZnStar.conreyChar (g15, z 4)
        val chi7 = ZnStar.conreyChar (g15, z 7)
        val chi14 = ZnStar.conreyChar (g15, z 14)
        val chi11 = ZnStar.conreyChar (g15, z 11)
        val (g0, prim7) = ZnStar.charToPrimitive (g15, chi7)
        val (g45, ind7) = ZnStar.charInduce (g15, chi7, z 45)
        val (chi3Part, chi5Part) = ZnStar.charDecompose (g15, chi7, z 3)
        val prec = 128
        val gSum = ZnStar.charGauss prec (g15, chi7, z 1)
        val gSumSq = CB.absSq prec gSum
        val gPrim = ZnStar.charGauss prec (g0, prim7, z 1)
        val gPrimSq = CB.absSq prec gPrim
        val cProd = ZnStar.charMul (g15, chi7, chi11)
        val cDiv = ZnStar.charDiv (g15, cProd, chi11)
        val cConj = ZnStar.charConj (g15, chi7)
        val cPow3 = ZnStar.charPow (g15, chi7, z 3)
        val ker7 = ZnStar.charKer (g15, chi7)
        val kerGens = ZnStar.subgroupGenerators (g15, ker7)
        val galois7 = ZnStar.charGalois (g15, chi7)
      in
        Expect.eq IntInf.toString ("conreyExp-roundtrip", z 7, fn () => ZnStar.conreyExp (g15, chi7));
        Expect.eq IntInf.toString ("conreyConductor-15-7", z 5, fn () => ZnStar.conreyConductor (g15, z 7));
        Expect.eq IntInf.toString ("charConductor-15-7", z 5, fn () => ZnStar.charConductor (g15, chi7));
        Expect.eq IntInf.toString ("charToPrimitive-mod", z 5, fn () => ZnStar.modulus g0);
        Expect.eq IntInf.toString ("charToPrimitive-cond", z 5, fn () => ZnStar.charConductor (g0, prim7));
        Expect.eq IntInf.toString ("charInduce-mod", z 45, fn () => ZnStar.modulus g45);
        Expect.eq IntInf.toString ("charInduce-cond", z 5, fn () => ZnStar.charConductor (g45, ind7));
        Expect.eq IntInf.toString ("charOrder-15-7", z 4, fn () => ZnStar.charOrder (g15, chi7));
        Expect.eq Bool.toString ("charIsOdd-15-4", false, fn () => ZnStar.charIsOdd (g15, chi4));
        Expect.eq Bool.toString ("charIsOdd-15-7", true, fn () => ZnStar.charIsOdd (g15, chi7));
        Expect.eq Bool.toString ("charIsOdd-15-11", true, fn () => ZnStar.charIsOdd (g15, chi11));
        Expect.eq Bool.toString ("charIsOdd-15-14", true, fn () => ZnStar.charIsOdd (g15, chi14));

        (* conreyLog / conreyFromLog round-trip and charFromVec / charExps round-trip *)
        Expect.equal (fn (a, b) => a = b, intListShow) ("conreyLog-24-7",
          [z 1, z 0, z 0], fn () => ZnStar.conreyLog (g24, z 7));
        Expect.equal (fn (a, b) => a = b, intListShow) ("conreyLog-24-11",
          [z 1, z 1, z 1], fn () => ZnStar.conreyLog (g24, z 11));
        Expect.equal (fn (a, b) => a = b, intListShow) ("conreyLog-24-13",
          [z 0, z 1, z 0], fn () => ZnStar.conreyLog (g24, z 13));
        List.app
          (fn m =>
            Expect.eq IntInf.toString ("conreyFromLog-24-" ^ IntInf.toString m, m,
              fn () => ZnStar.conreyFromLog (g24, ZnStar.conreyLog (g24, m))))
          [z 1, z 5, z 7, z 11, z 13, z 17, z 19, z 23];
        Expect.eq IntInf.toString ("conreyFromLog-mod1", z 1,
          fn () => ZnStar.conreyFromLog (ZnStar.init (z 1), []));
        expectMathError ("conreyFromLog-dim-mismatch", MathError.DimensionMismatch,
          fn () => ZnStar.conreyFromLog (g24, [z 0, z 1]));
        let
          val g15Gens = ZnStar.gens g15
          val g15Invs = AbelianGroup.invariants (ZnStar.abelianGroup g15)
          val cVec = ZnStar.charFromVec (g15, [z 1, z 1])
          val chi7Exps = ZnStar.charExps (g15, chi7)
        in
          Expect.eq IntInf.toString ("charFromVec-15-order", z 4, fn () => ZnStar.charOrder (g15, cVec));
          Expect.equal (fn (a, b) => a = b, intListShow) ("charExps-15-1-1",
            [z 1, z 1], fn () => ZnStar.charExps (g15, cVec));
          Expect.eq IntInf.toString ("charExps-roundtrip-chi7", z 7,
            fn () => ZnStar.conreyExp (g15, ZnStar.charFromVec (g15, chi7Exps)));
          expectMathError ("charExps-dim-mismatch", MathError.DimensionMismatch,
            fn () => ZnStar.charExps (g24, chi7));
          Expect.that ("charFromVec-15-eval-gen0",
            CB.overlaps (ZnStar.charEval prec (g15, cVec, List.nth (g15Gens, 0)),
              if List.nth (g15Invs, 0) = z 4 then CB.i else CB.fromInt ~1));
          Expect.that ("charFromVec-15-eval-gen1",
            CB.overlaps (ZnStar.charEval prec (g15, cVec, List.nth (g15Gens, 1)),
              if List.nth (g15Invs, 1) = z 4 then CB.i else CB.fromInt ~1))
        end;

        (* Decomposition check: chi = chi_3 * chi_5 *)
        Expect.eq IntInf.toString ("charDecompose-recombine", z 7,
          fn () => ZnStar.conreyExp (g15, ZnStar.charMul (g15, chi3Part, chi5Part)));
        Expect.that ("charDecompose-cond-q",
          IntInf.rem (z 3, ZnStar.charConductor (g15, chi3Part)) = z 0);
        Expect.that ("charDecompose-cond-coprime",
          FactorInt.gcd (z 3, ZnStar.charConductor (g15, chi5Part)) = z 1);

        (* charToKronecker *)
        Expect.that ("charToKronecker-order4-NONE", ZnStar.charToKronecker (g15, chi7) = NONE);
        (case ZnStar.charToKronecker (g15, chi14) of
           NONE => Expect.fail "charToKronecker-15-14-expected-SOME"
         | SOME d =>
             (Expect.that ("charToKronecker-15-14-fundamental", ArithFn.isFundamental d);
              Expect.eq IntInf.toString ("charToKronecker-15-14-val", z ~15, fn () => d)));
        (case ZnStar.charToKronecker (g12, ZnStar.conreyChar (g12, z 5)) of
           NONE => Expect.fail "charToKronecker-12-5-expected-SOME"
         | SOME d =>
             (Expect.that ("charToKronecker-12-5-fundamental", ArithFn.isFundamental d);
              Expect.that ("charToKronecker-12-5-kronecker-match",
                List.all (fn x =>
                  if FactorInt.gcd (x, z 12) = z 1 then
                    CB.overlaps (ZnStar.charEval prec (g12, ZnStar.conreyChar (g12, z 5), x),
                                 CB.fromInt (ArithFn.kronecker (d, x)))
                  else true)
                  [z 1, z 5, z 7, z 11])));

        (* charEval & charEvalRat: chi7(1)=1, chi7(2)=i, chi7(4)=-1, chi7(8)=-i, chi7(3)=0 *)
        Expect.eq R.toString ("charEvalRat-chi7-1", R.zero,
          fn () => ZnStar.charEvalRat (g15, chi7, z 1));
        Expect.eq R.toString ("charEvalRat-chi7-2", q (1, 4),
          fn () => ZnStar.charEvalRat (g15, chi7, z 2));
        Expect.eq R.toString ("charEvalRat-chi7-4", q (1, 2),
          fn () => ZnStar.charEvalRat (g15, chi7, z 4));
        Expect.eq R.toString ("charEvalRat-chi7-8", q (3, 4),
          fn () => ZnStar.charEvalRat (g15, chi7, z 8));
        Expect.eq R.toString ("charEvalRat-chi7-14", q (1, 2),
          fn () => ZnStar.charEvalRat (g15, chi7, z 14));
        expectMathError ("charEvalRat-chi7-3-Domain", MathError.Domain,
          fn () => ZnStar.charEvalRat (g15, chi7, z 3));
        expectMathError ("charEvalRat-chi7-5-Domain", MathError.Domain,
          fn () => ZnStar.charEvalRat (g15, chi7, z 5));
        cballEnclosesExact ("charEval-chi7-2", prec,
          ZnStar.charEval prec (g15, chi7, z 2), CB.i);
        cballEnclosesExact ("charEval-chi7-3-zero", prec,
          ZnStar.charEval prec (g15, chi7, z 3), CB.zero);
        cballEnclosesExact ("charEval-chi7-14", prec,
          ZnStar.charEval prec (g15, chi7, z 14), CB.fromInt ~1);
        Expect.that ("charEval-mult-2*4=8",
          CB.overlaps (
            CB.mul prec (ZnStar.charEval prec (g15, chi7, z 2),
                         ZnStar.charEval prec (g15, chi7, z 4)),
            ZnStar.charEval prec (g15, chi7, z 8)));
        Expect.that ("charEval-induce-agrees",
          CB.overlaps (
            ZnStar.charEval prec (g15, chi7, z 2),
            ZnStar.charEval prec (g45, ind7, z 2)));

        (* charGauss: |tau(prim_chi)|^2 = f = 5 *)
        ballEnclosesRational ("charGauss-prim-normSq-5", prec, gPrimSq, R.fromInt 5);
        Expect.that ("charGauss-nonprim-15-nonzero", not (RB.containsZero gSumSq));

        (* Character group ops: mul/div/conj/pow/ker/galois *)
        Expect.eq IntInf.toString ("charDiv-roundtrip", z 7, fn () => ZnStar.conreyExp (g15, cDiv));
        Expect.eq IntInf.toString ("charConj=charPow3",
          ZnStar.conreyExp (g15, cConj), fn () => ZnStar.conreyExp (g15, cPow3));
        Expect.eq IntInf.toString ("charPow-4-is-1", z 1,
          fn () => ZnStar.conreyExp (g15, ZnStar.charPow (g15, chi7, z 4)));
        Expect.that ("charKer-index=order", #index ker7 = SOME (z 4));
        Expect.that ("charKer-gens-eval-to-1",
          List.all (fn x => CB.overlaps (ZnStar.charEval prec (g15, chi7, x), CB.one)) kerGens);
        let
          fun subgroupSize (nMod : IntInf.int, gensH : IntInf.int list) : int =
            let
              fun bfs ([], seen) = List.length seen
                | bfs (u :: q, seen) =
                    let
                      val (q', seen') =
                        List.foldl
                          (fn (gh, (qa, sa)) =>
                            let val v = IntInf.mod (IntInf.* (u, gh), nMod)
                            in
                              if List.exists (fn y => y = v) sa then (qa, sa)
                              else (v :: qa, v :: sa)
                            end)
                          (q, seen) gensH
                    in
                      bfs (q', seen')
                    end
            in
              bfs ([z 1], [z 1])
            end
          val allSubs15 =
            AbelianGroup.subgroupList {bound = NONE, exactIndex = false} (ZnStar.abelianGroup g15)
          val g360 = ZnStar.init (z 360)
          val chi360 = ZnStar.conreyChar (g360, z 7)
          val ker360 = ZnStar.charKer (g360, chi360)
          val kerGens360 = ZnStar.subgroupGenerators (g360, ker360)
          val ord360 = ZnStar.charOrder (g360, chi360)
        in
          Expect.eq Int.toString ("znstar-15-subgroup-count", 8, fn () => List.length allSubs15);
          Expect.that ("znstar-15-subgroupGenerators-exact-orders",
            List.all (fn sub =>
              case #index sub of
                NONE => false
              | SOME idx =>
                  IntInf.* (IntInf.fromInt (subgroupSize (z 15, ZnStar.subgroupGenerators (g15, sub))), idx) = z 8)
              allSubs15);
          Expect.that ("znstar-360-charKer-index", #index ker360 = SOME ord360);
          Expect.eq IntInf.toString ("znstar-360-charKer-size",
            IntInf.quot (z 96, ord360), fn () => IntInf.fromInt (subgroupSize (z 360, kerGens360)));
          Expect.that ("znstar-360-charKer-eval-1",
            List.all (fn x => ZnStar.charEvalRat (g360, chi360, x) = R.zero) kerGens360)
        end;
        Expect.eq Int.toString ("charGalois-size=phi(4)=2", 2, fn () => List.length galois7);
        expectMathError ("conreyChar-noncoprime", MathError.Domain,
          fn () => ZnStar.conreyChar (g15, z 5));
        expectMathError ("charInduce-nonmultiple", MathError.Domain,
          fn () => ZnStar.charInduce (g15, chi7, z 20))
      end
    end

  (* ---- 3. Comb ---- *)
  fun testComb () =
    let
      val prec = 128
    in
      (* factorial *)
      Expect.eq IntInf.toString ("factorial-0", z 1, fn () => Comb.factorial 0);
      Expect.eq IntInf.toString ("factorial-1", z 1, fn () => Comb.factorial 1);
      Expect.eq IntInf.toString ("factorial-10", z 3628800, fn () => Comb.factorial 10);
      Expect.eq IntInf.toString ("factorial-20", zs "2432902008176640000", fn () => Comb.factorial 20);
      expectMathError ("factorial-neg", MathError.Domain, fn () => Comb.factorial ~1);

      (* binomial & binomialRow *)
      Expect.eq IntInf.toString ("binomial-0-0", z 1, fn () => Comb.binomial (z 0, 0));
      Expect.eq IntInf.toString ("binomial-10-3", z 120, fn () => Comb.binomial (z 10, 3));
      Expect.eq IntInf.toString ("binomial--5-3", z ~35, fn () => Comb.binomial (z ~5, 3));
      Expect.eq IntInf.toString ("binomial-5--1", z 0, fn () => Comb.binomial (z 5, ~1));
      Expect.eq IntInf.toString ("binomial-5-7", z 0, fn () => Comb.binomial (z 5, 7));
      Expect.equal (fn (a, b) => a = b, infVecShow) ("binomialRow-5",
        Vector.fromList [z 1, z 5, z 10, z 10, z 5, z 1], fn () => Comb.binomialRow 5);

      (* fibonacci positive and negative *)
      Expect.equal (fn (a, b) => a = b, intListShow) ("fibonacci--6..6",
        [z ~8, z 5, z ~3, z 2, z ~1, z 1, z 0, z 1, z 1, z 2, z 3, z 5, z 8],
        fn () => List.tabulate (13, fn i => Comb.fibonacci (i - 6)));
      Expect.eq IntInf.toString ("fibonacci-100", zs "354224848179261915075",
        fn () => Comb.fibonacci 100);

      (* stirling1 & stirling2 *)
      Expect.equal (fn (a, b) => a = b, intListShow) ("stirling1-5",
        [z 0, z 24, z ~50, z 35, z ~10, z 1],
        fn () => List.tabulate (6, fn k => Comb.stirling1 (5, k)));
      Expect.equal (fn (a, b) => a = b, intListShow) ("stirling2-5",
        [z 0, z 1, z 15, z 25, z 10, z 1],
        fn () => List.tabulate (6, fn k => Comb.stirling2 (5, k)));
      Expect.eq IntInf.toString ("stirling1-7-3", z 1624, fn () => Comb.stirling1 (7, 3));
      Expect.eq IntInf.toString ("stirling2-7-3", z 301, fn () => Comb.stirling2 (7, 3));

      (* harmonic *)
      Expect.eq R.toString ("harmonic-0-1", R.zero, fn () => Comb.harmonic (0, 1));
      Expect.eq R.toString ("harmonic-5-1", q (137, 60), fn () => Comb.harmonic (5, 1));
      Expect.eq R.toString ("harmonic-5-2", q (5269, 3600), fn () => Comb.harmonic (5, 2));
      Expect.eq R.toString ("harmonic-5-3", q (256103, 216000), fn () => Comb.harmonic (5, 3));
      Expect.eq R.toString ("harmonic-10-1", q (7381, 2520), fn () => Comb.harmonic (10, 1));

      (* Bernoulli and Euler numbers *)
      Expect.eq R.toString ("bernFrac-0", R.one, fn () => Comb.bernFrac 0);
      Expect.eq R.toString ("bernFrac-1", q (~1, 2), fn () => Comb.bernFrac 1);
      Expect.eq R.toString ("bernFrac-2", q (1, 6), fn () => Comb.bernFrac 2);
      Expect.eq R.toString ("bernFrac-3", R.zero, fn () => Comb.bernFrac 3);
      Expect.eq R.toString ("bernFrac-12", q (~691, 2730), fn () => Comb.bernFrac 12);
      Expect.eq R.toString ("bernFrac-16", q (~3617, 510), fn () => Comb.bernFrac 16);
      Expect.equal (fn (a, b) => a = b, ratVecShow) ("bernVec-4",
        Vector.fromList [R.one, q (1, 6), q (~1, 30), q (1, 42), q (~1, 30)],
        fn () => Comb.bernVec 4);
      ballEnclosesRational ("bernReal-12", prec, Comb.bernReal prec 12, Comb.bernFrac 12);

      Expect.eq IntInf.toString ("eulerFrac-0", z 1, fn () => Comb.eulerFrac 0);
      Expect.eq IntInf.toString ("eulerFrac-1", z 0, fn () => Comb.eulerFrac 1);
      Expect.eq IntInf.toString ("eulerFrac-2", z ~1, fn () => Comb.eulerFrac 2);
      Expect.eq IntInf.toString ("eulerFrac-4", z 5, fn () => Comb.eulerFrac 4);
      Expect.eq IntInf.toString ("eulerFrac-6", z ~61, fn () => Comb.eulerFrac 6);
      Expect.eq IntInf.toString ("eulerFrac-12", z 2702765, fn () => Comb.eulerFrac 12);
      Expect.equal (fn (a, b) => a = b, infVecShow) ("eulerVec-4",
        Vector.fromList [z 1, z ~1, z 5, z ~61, z 1385],
        fn () => Comb.eulerVec 4);
      ballEnclosesRational ("eulerReal-12", prec, Comb.eulerReal prec 12,
        R.fromIntInf (Comb.eulerFrac 12));

      (* numbPart: 0, 1, 5, 10, 100, 1000, 10000 verified against PARI *)
      Expect.eq IntInf.toString ("numbPart-0", z 1, fn () => Comb.numbPart 0);
      Expect.eq IntInf.toString ("numbPart-1", z 1, fn () => Comb.numbPart 1);
      Expect.eq IntInf.toString ("numbPart-5", z 7, fn () => Comb.numbPart 5);
      Expect.eq IntInf.toString ("numbPart-10", z 42, fn () => Comb.numbPart 10);
      Expect.eq IntInf.toString ("numbPart-100", zs "190569292", fn () => Comb.numbPart 100);
      Expect.eq IntInf.toString ("numbPart-1000",
        zs "24061467864032622473692149727991", fn () => Comb.numbPart 1000);
      Expect.eq IntInf.toString ("numbPart-10000",
        zs "36167251325636293988820471890953695495016030339315650422081868605887952568754066420592310556052906916435144",
        fn () => Comb.numbPart 10000);

      (* partitions: unconstrained, constrained, and Budget rejection *)
      let
        val p5 = Comb.partitions Comb.unconstrainedPart 5
        val pConstrained = Comb.partitions
          {minPart = SOME 2, maxPart = SOME 4, minLen = SOME 2, maxLen = SOME 3} 6
        fun sumVec v = Vector.foldl (op +) 0 v
      in
        Expect.eq Int.toString ("partitions-5-count", 7, fn () => List.length p5);
        Expect.that ("partitions-5-all-sum5", List.all (fn v => sumVec v = 5) p5);
        Expect.eq Int.toString ("partitions-constrained-6-count", 3, fn () => List.length pConstrained);
        Expect.that ("partitions-constrained-6-valid",
          List.all (fn v =>
            sumVec v = 6 andalso Vector.length v >= 2 andalso Vector.length v <= 3 andalso
            List.all (fn x => x >= 2 andalso x <= 4) (vecToList v))
            pConstrained);
        expectMathError ("partitions-budget-huge", MathError.Budget,
          fn () => Comb.partitions Comb.unconstrainedPart 200)
      end
    end

  (* ---- 4. MathIter ---- *)
  fun testMathIter () =
    let
      val first5Primes = MathIter.take (5, MathIter.primes (z 10, NONE))
      val primesTo20 = MathIter.take (100, MathIter.primes (z 2, SOME (z 20)))
      val stepPrimes = MathIter.take (5, MathIter.primeStep (z 2, NONE, z 3, z 4))
      val first6Composites = MathIter.take (6, MathIter.composites (z 4, NONE))
      val compTo15 = MathIter.take (100, MathIter.composites (z 4, SOME (z 15)))
      val divs12 = MathIter.take (100, MathIter.divisors (z 12))
      val divFac12 = MathIter.take (100, MathIter.divisorsFactored (z 12))
      val fac10to15 = MathIter.take (100, MathIter.factored (z 10, z 15))
      val sf1to12 = MathIter.take (100, MathIter.squareFree (z 1, z 12))
      val parts5 = MathIter.take (100, MathIter.parts (Comb.unconstrainedPart, 5))
      val perms3 = MathIter.take (100, MathIter.perms 3)
      val sub42 = MathIter.take (100, MathIter.subsets (4, SOME 2))
      val subAll3 = MathIter.take (100, MathIter.subsets (3, NONE))
      val ab = AbelianGroup.fromInvariants (0, [z 2, z 4])
      val subsStream = MathIter.take (100, MathIter.subgroups {bound = NONE, exactIndex = false} ab)
      val subsList = AbelianGroup.subgroupList {bound = NONE, exactIndex = false} ab
      val bnds0 = Vector.fromList [(z 0, z 1), (z 1, z 2)]
      val bnds12 = Vector.fromList [(z 0, z 2), (z 0, z 2)]
      val vec0 = MathIter.take (100, MathIter.vecs {bounds = bnds0, ordering = 0})
      val vec1 = MathIter.take (100, MathIter.vecs {bounds = bnds12, ordering = 1})
      val vec2 = MathIter.take (100, MathIter.vecs {bounds = bnds12, ordering = 2})
      val sumDivs = MathIter.fold (fn (d, acc) => IntInf.+ (d, acc)) (z 0) (MathIter.divisors (z 12))
      val appCount = ref 0
      val () = MathIter.app (fn _ => appCount := !appCount + 1) (MathIter.subsets (4, SOME 2))
    in
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-primes-inf",
        [z 11, z 13, z 17, z 19, z 23], fn () => first5Primes);
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-primes-2..20",
        [z 2, z 3, z 5, z 7, z 11, z 13, z 17, z 19], fn () => primesTo20);
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-primeStep-3mod4",
        [z 3, z 7, z 11, z 19, z 23], fn () => stepPrimes);
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-composites-inf",
        [z 4, z 6, z 8, z 9, z 10, z 12], fn () => first6Composites);
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-composites-4..15",
        [z 4, z 6, z 8, z 9, z 10, z 12, z 14, z 15], fn () => compTo15);
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-divisors-12",
        [z 1, z 2, z 3, z 4, z 6, z 12], fn () => divs12);
      Expect.eq IntInf.toString ("iter-fold-divisors-12", z 28, fn () => sumDivs);
      Expect.eq Int.toString ("iter-divisorsFactored-12-len", 6, fn () => List.length divFac12);
      Expect.that ("iter-divisorsFactored-12-valid",
        List.all (fn (d, f) => FactorInt.factorBack f = d) divFac12);
      Expect.eq Int.toString ("iter-factored-10..15-len", 6, fn () => List.length fac10to15);
      Expect.that ("iter-factored-10..15-valid",
        List.all (fn (n, f) => FactorInt.factorBack f = n) fac10to15);
      Expect.equal (fn (a, b) => a = b, intListShow) ("iter-squareFree-1..12",
        [z 1, z 2, z 3, z 5, z 6, z 7, z 10, z 11],
        fn () => List.map #1 sf1to12);
      Expect.that ("iter-squareFree-1..12-valid",
        List.all (fn (n, f) => FactorInt.factorBack f = n) sf1to12);
      Expect.eq Int.toString ("iter-parts-5-len", 7, fn () => List.length parts5);
      Expect.eq Int.toString ("iter-perms-3-len", 6, fn () => List.length perms3);
      Expect.eq Int.toString ("iter-perms-3-rank0", 0,
        fn () => IntInf.toInt (Perm.permToNum (hd perms3)));
      Expect.eq Int.toString ("iter-subsets-4-2-len", 6, fn () => List.length sub42);
      Expect.eq Int.toString ("iter-app-subsets-4-2", 6, fn () => !appCount);
      Expect.eq Int.toString ("iter-subsets-3-all-len", 8, fn () => List.length subAll3);
      Expect.eq Int.toString ("iter-subgroups-Z4xZ2-len", List.length subsList,
        fn () => List.length subsStream);
      Expect.eq Int.toString ("iter-vecs-ord0-len", 4, fn () => List.length vec0);
      Expect.eq Int.toString ("iter-vecs-ord1-len", 6, fn () => List.length vec1);
      Expect.that ("iter-vecs-ord1-monotone",
        List.all (fn v => IntInf.<= (Vector.sub (v, 0), Vector.sub (v, 1))) vec1);
      Expect.eq Int.toString ("iter-vecs-ord2-len", 3, fn () => List.length vec2);
      Expect.that ("iter-vecs-ord2-strict",
        List.all (fn v => IntInf.< (Vector.sub (v, 0), Vector.sub (v, 1))) vec2)
    end

  (* ---- 5. Qfb ---- *)
  fun testQfb () =
    let
      fun checkRedSl2 (label : string, f : Qfb.t) : unit =
        let
          val (r, m) = Qfb.redSl2 f
          val det = IntInf.- (IntInf.* (#u00 m, #u11 m), IntInf.* (#u01 m, #u10 m))
          val (x, y) = (z 3, z ~5)
          val x1 = IntInf.+ (IntInf.* (#u00 m, x), IntInf.* (#u01 m, y))
          val y1 = IntInf.+ (IntInf.* (#u10 m, x), IntInf.* (#u11 m, y))
        in
          Expect.eq IntInf.toString (label ^ "-det1", z 1, fn () => det);
          Expect.eq IntInf.toString (label ^ "-disc-preserved", Qfb.disc f, fn () => Qfb.disc r);
          Expect.eq IntInf.toString (label ^ "-eval-3,-5",
            Qfb.eval (r, x, y), fn () => Qfb.eval (f, x1, y1));
          Expect.eq IntInf.toString (label ^ "-eval-1,2",
            Qfb.eval (r, z 1, z 2),
            fn () => Qfb.eval (f, IntInf.+ (#u00 m, IntInf.* (z 2, #u01 m)),
                                  IntInf.+ (#u10 m, IntInf.* (z 2, #u11 m))))
        end

      val qNeg = Qfb.make (z 2, z 3, z 4)    (* D = -23 *)
      val qNegRed = Qfb.red qNeg
      val qPos = Qfb.make (z 3, z 6, z 2)    (* D = 12 *)
      val qPosRed = Qfb.red qPos
      val pNeg2 = Option.valOf (Qfb.primeForm (z ~23, z 2))
      val pNeg2Conj = Qfb.make (z 2, z ~1, z 3)
      val qId23 = Qfb.make (z 1, z 1, z 6)
      val p71_2 = Option.valOf (Qfb.primeForm (z ~71, z 2))
      val l71 = z 2   (* floor((71/4)^(1/4)) = 2 *)
      val f71_a = Qfb.pow (p71_2, z 3)
      val f71_b = Qfb.pow (p71_2, z 4)
    in
      (* Construction, inspection, Domain errors *)
      Expect.eq IntInf.toString ("qfb-disc--23", z ~23, fn () => Qfb.disc qNeg);
      Expect.eq Bool.toString ("qfb-posDef--23", true, fn () => Qfb.isPositiveDefinite qNeg);
      Expect.eq Bool.toString ("qfb-posDef-+12", false, fn () => Qfb.isPositiveDefinite qPos);
      Expect.eq IntInf.toString ("qfb-eval", z 36, fn () => Qfb.eval (qNeg, z 2, z 2));
      expectMathError ("qfb-make-disc0", MathError.Domain, fn () => Qfb.make (z 1, z 2, z 1));
      expectMathError ("qfb-make-squareD", MathError.Domain, fn () => Qfb.make (z 1, z 0, z ~4));

      (* red & redSl2 for D < 0 and D > 0 *)
      Expect.that ("qfb-red--23", Qfb.coeffs qNegRed = (z 2, z ~1, z 3));
      Expect.that ("qfb-red-+12", Qfb.coeffs qPosRed = (z 2, z 2, z ~1));
      checkRedSl2 ("qfb-redSl2--23", qNeg);
      checkRedSl2 ("qfb-redSl2-big-neg", Qfb.make (z 10, z 17, z 9));
      checkRedSl2 ("qfb-redSl2-+12", qPos);
      checkRedSl2 ("qfb-redSl2-+229", Qfb.make (z 5, z 19, z 6));

      (* comp, compRaw, nucomp, pow, powRaw, nupow, primeForm *)
      Expect.that ("qfb-primeForm--23-2", Qfb.coeffs pNeg2 = (z 2, z 1, z 3));
      Expect.that ("qfb-primeForm--23-5-NONE", Qfb.primeForm (z ~23, z 5) = NONE);
      Expect.that ("qfb-comp-inverse-id", Qfb.comp (pNeg2, pNeg2Conj) = qId23);
      Expect.that ("qfb-compRaw-disc", Qfb.disc (Qfb.compRaw (pNeg2, pNeg2)) = z ~23);
      Expect.that ("qfb-red-compRaw=comp",
        Qfb.red (Qfb.compRaw (pNeg2, pNeg2)) = Qfb.comp (pNeg2, pNeg2));
      Expect.that ("qfb-pow--23-ord3", Qfb.pow (pNeg2, z 3) = qId23);
      Expect.that ("qfb-pow--23-neg1", Qfb.pow (pNeg2, z ~1) = pNeg2Conj);
      Expect.that ("qfb-powRaw-red=pow",
        Qfb.red (Qfb.powRaw (pNeg2, z 5)) = Qfb.pow (pNeg2, z 5));
      Expect.that ("qfb-nucomp--71",
        Qfb.red (Qfb.nucomp (f71_a, f71_b, l71)) = Qfb.make (z 1, z 1, z 18));
      Expect.that ("qfb-nupow--71-7",
        Qfb.red (Qfb.nupow (p71_2, z 7, l71)) = Qfb.make (z 1, z 1, z 18));
      expectMathError ("qfb-comp-RingMismatch", MathError.RingMismatch,
        fn () => Qfb.comp (qNeg, qPos));

      (* classNo for D < 0 and D > 0 *)
      List.app
        (fn (d, expected) =>
          Expect.eq IntInf.toString ("qfb-classNo-" ^ IntInf.toString d, expected,
            fn () => Qfb.classNo d))
        [(z ~3, z 1), (z ~4, z 1), (z ~23, z 3), (z ~71, z 7),
         (z ~163, z 1), (z ~4027, z 9),
         (z 5, z 1), (z 8, z 1), (z 12, z 1), (z 13, z 1),
         (z 21, z 1), (z 40, z 2), (z 229, z 3)];
      expectMathError ("qfb-classNo-invalidD", MathError.Domain, fn () => Qfb.classNo (z ~5));

      (* hurwitzClassNo *)
      List.app
        (fn (n, expected) =>
          Expect.eq R.toString ("qfb-hurwitzClassNo-" ^ IntInf.toString n, expected,
            fn () => Qfb.hurwitzClassNo n))
        [(z 0, q (~1, 12)),
         (z 3, q (1, 3)),
         (z 4, q (1, 2)),
         (z 7, R.one),
         (z 8, R.one),
         (z 11, R.one),
         (z 12, q (4, 3)),
         (z 15, R.fromInt 2),
         (z 16, q (3, 2)),
         (z 20, R.fromInt 2),
         (z 23, R.fromInt 3)];
      expectMathError ("qfb-hurwitzClassNo-neg", MathError.Domain,
        fn () => Qfb.hurwitzClassNo (z ~1));

      (* cornacchia & cornacchia4 *)
      Expect.that ("qfb-cornacchia-1-29", Qfb.cornacchia (z 1, z 29) = SOME (z 5, z 2));
      Expect.that ("qfb-cornacchia-5-29", Qfb.cornacchia (z 5, z 29) = SOME (z 3, z 2));
      Expect.that ("qfb-cornacchia-2-19", Qfb.cornacchia (z 2, z 19) = SOME (z 1, z 3));
      Expect.that ("qfb-cornacchia-1-3-NONE", Qfb.cornacchia (z 1, z 3) = NONE);
      Expect.that ("qfb-cornacchia4-3-7", Qfb.cornacchia4 (z 3, z 7) = SOME (z 5, z 1));
      Expect.that ("qfb-cornacchia4-11-5", Qfb.cornacchia4 (z 11, z 5) = SOME (z 3, z 1));
      Expect.that ("qfb-cornacchia4-7-2", Qfb.cornacchia4 (z 7, z 2) = SOME (z 1, z 1));

      (* solve: D < 0 and D > 0, allFlag false and true *)
      let
        val sNegOne = Qfb.solve (pNeg2, z 2, false)
        val sNegAll = Qfb.solve (Qfb.make (z 1, z 0, z 1), z 25, true)
        val sNegNone = Qfb.solve (Qfb.make (z 1, z 0, z 1), z 3, true)
        val sPosOne = Qfb.solve (Qfb.make (z 1, z 0, z ~2), z 7, false)
        val sPosAll = Qfb.solve (Qfb.make (z 1, z 0, z ~2), z 7, true)
        val sPos11 = Qfb.solve (Qfb.make (z 1, z 1, z ~1), z 11, true)
      in
        Expect.eq Int.toString ("qfb-solve-neg-one-len", 1, fn () => List.length sNegOne);
        Expect.that ("qfb-solve-neg-one-valid",
          List.all (fn (x, y) => Qfb.eval (pNeg2, x, y) = z 2) sNegOne);
        Expect.that ("qfb-solve-neg-25-all-len", List.length sNegAll >= 2);
        Expect.that ("qfb-solve-neg-25-all-valid",
          List.all (fn (x, y) => Qfb.eval (Qfb.make (z 1, z 0, z 1), x, y) = z 25) sNegAll);
        Expect.that ("qfb-solve-neg-3-empty", sNegNone = []);
        Expect.eq Int.toString ("qfb-solve-pos-one-len", 1, fn () => List.length sPosOne);
        Expect.that ("qfb-solve-pos-one-valid",
          List.all (fn (x, y) => Qfb.eval (Qfb.make (z 1, z 0, z ~2), x, y) = z 7) sPosOne);
        Expect.eq Int.toString ("qfb-solve-pos-all-len", 2, fn () => List.length sPosAll);
        Expect.that ("qfb-solve-pos-all-valid",
          List.all (fn (x, y) => Qfb.eval (Qfb.make (z 1, z 0, z ~2), x, y) = z 7) sPosAll);
        Expect.eq Int.toString ("qfb-solve-pos-11-len", 2, fn () => List.length sPos11);
        Expect.that ("qfb-solve-pos-11-valid",
          List.all (fn (x, y) => Qfb.eval (Qfb.make (z 1, z 1, z ~1), x, y) = z 11) sPos11)
      end
    end

  (* ---- 6. Audit regression tests ---- *)
  fun testAuditRegressions () =
    let
      val prec = 96

      (* Qfb: sqrtModTwoPower off-by-one at 2^7 = 128 -> cornacchia, cornacchia4, solve *)
      val () = Expect.that ("qfb-cornacchia-119-128", Qfb.cornacchia (z 119, z 128) = SOME (z 3, z 1))
      val () = Expect.that ("qfb-cornacchia4-7-32", Qfb.cornacchia4 (z 7, z 32) = SOME (z 11, z 1))
      val q107 = Qfb.make (z 1, z 0, z 7)
      val sols32 = Qfb.solve (q107, z 32, true)
      val () = Expect.that ("qfb-solve-32-nonempty", not (List.null sols32))
      val () = Expect.that ("qfb-solve-32-valid",
        List.all (fn (x, y) => Qfb.eval (q107, x, y) = z 32 andalso FactorInt.gcd (x, y) = z 1) sols32)
      val sols64 = Qfb.solve (q107, z 64, true)
      val () = Expect.that ("qfb-solve-64-nonempty", not (List.null sols64))
      val () = Expect.that ("qfb-solve-64-valid",
        List.all (fn (x, y) => Qfb.eval (q107, x, y) = z 64 andalso FactorInt.gcd (x, y) = z 1) sols64)

      (* Qfb.primeForm rejects non-primitive forms when p divides conductor *)
      val () = Expect.that ("qfb-primeForm--12-2-NONE", Qfb.primeForm (z ~12, z 2) = NONE)
      val () = Expect.that ("qfb-primeForm--16-2-NONE", Qfb.primeForm (z ~16, z 2) = NONE)
      val () = Expect.that ("qfb-primeForm--27-3-NONE", Qfb.primeForm (z ~27, z 3) = NONE)
      val () = Expect.that ("qfb-primeForm--8-2-prim",
        case Qfb.primeForm (z ~8, z 2) of SOME f => Qfb.coeffs f = (z 2, z 0, z 1) | NONE => false)
      val () = Expect.that ("qfb-primeForm--4-2-prim",
        case Qfb.primeForm (z ~4, z 2) of SOME f => Qfb.coeffs f = (z 2, z 2, z 1) | NONE => false)

      (* Qfb.classNo on non-cyclic negative discriminants |d| > 20000 (previously crashed) *)
      val () = List.app
        (fn (d, expected) =>
          Expect.eq IntInf.toString ("qfb-classNo-noncyc-" ^ IntInf.toString d, expected,
            fn () => Qfb.classNo d))
        [(z ~20020, z 32),
         (z ~60060, z 96),
         (z ~92820, z 128),
         (z ~120120, z 128)]

      (* Qfb.classNo on large positive discriminants with small regulator (Lavrik exact L(1, chi)) *)
      val () = List.app
        (fn (d, expected) =>
          Expect.eq IntInf.toString ("qfb-classNo-poslarge-" ^ IntInf.toString d, expected,
            fn () => Qfb.classNo d))
        [(z 251005, z 36),
         (z 25010005, z 344),
         (z 100020005, z 216)]

      (* ZnStar.elemOrder rejects invalid order hints instead of looping or returning bogus order *)
      val () = expectMathError ("elemOrder-hint-p1", MathError.Domain,
        fn () => ZnStar.elemOrder (z 3, z 17, SOME [(z 1, 1)]))
      val () = expectMathError ("elemOrder-hint-negexp", MathError.Domain,
        fn () => ZnStar.elemOrder (z 3, z 17, SOME [(z 2, ~1)]))
      val () = expectMathError ("elemOrder-hint-not-mult", MathError.Domain,
        fn () => ZnStar.elemOrder (z 3, z 17, SOME [(z 2, 1)]))

      (* ZnStar.dlog non-membership in large prime subgroup (ell > 2.5e9) returns NONE immediately *)
      val () = Expect.that ("dlog-nonmember-large-ell",
        ZnStar.dlog (z 5, z 4, zs "5000001023", SOME [(zs "2500000511", 1)]) = NONE)

      (* ZnStar.charGauss on prime powers (p=2, odd p) and composite moduli, a=0 and a<>0 *)
      val g4 = ZnStar.init (z 4)
      val chi4_3 = ZnStar.conreyChar (g4, z 3)
      val () = cballEnclosesExact ("charGauss-4-3-1", prec,
        ZnStar.charGauss prec (g4, chi4_3, z 1), CB.rect (RB.zero, RB.fromInt 2))
      val () = cballEnclosesExact ("charGauss-4-3-3", prec,
        ZnStar.charGauss prec (g4, chi4_3, z 3), CB.rect (RB.zero, RB.fromInt ~2))
      val () = cballEnclosesExact ("charGauss-4-3-0", prec,
        ZnStar.charGauss prec (g4, chi4_3, z 0), CB.zero)

      val g16 = ZnStar.init (z 16)
      val chi16_5 = ZnStar.conreyChar (g16, z 5)
      val () = ballEnclosesRational ("charGauss-16-5-normSq-16", prec,
        CB.absSq prec (ZnStar.charGauss prec (g16, chi16_5, z 1)), R.fromInt 16)
      val g25 = ZnStar.init (z 25)
      val chi25_2 = ZnStar.conreyChar (g25, z 2)
      val () = ballEnclosesRational ("charGauss-25-2-normSq-25", prec,
        CB.absSq prec (ZnStar.charGauss prec (g25, chi25_2, z 1)), R.fromInt 25)
      val g24 = ZnStar.init (z 24)
      val chi24_5 = ZnStar.conreyChar (g24, z 5)
      val () = cballEnclosesExact ("charGauss-24-5-a0", prec,
        ZnStar.charGauss prec (g24, chi24_5, z 0), CB.zero)

      (* ZnStar.coppersmith with large-denominator beta avoids IntInf.toInt overflow / OOM *)
      val cp = zs "1000000033"
      val cq = zs "1000000007"
      val cN = IntInf.* (cp, cq)
      val bigBeta = R.make (zs "10000000001", zs "20000000003")
      val rootsBigBeta = ZnStar.coppersmith {
        polyCoeffs = Vector.fromList [IntInf.- (cp, z 7), z 1],
        modulus = cN,
        xBound = z 10,
        betaOpt = SOME bigBeta
      }
      val () = Expect.equal (fn (a, b) => a = b, intListShow) ("coppersmith-large-den-beta",
        [z 7], fn () => rootsBigBeta)

      (* ArithFn.dirEuler fast multiples path (c0 = 1) and general path (c0 = 2) *)
      val ratRing = #ring RingCtx.ratFieldCtx
      val zeta200 = ArithFn.dirEuler ratRing (fn _ => Vector.fromList [R.one, R.fromInt ~1], 200)
      val () = Expect.that ("dirEuler-zeta-200-all-ones",
        List.all (fn x => x = R.one) (vecToList zeta200))
      val scaled8 = ArithFn.dirEuler ratRing (fn _ => Vector.fromList [R.fromInt 2, R.fromInt ~2], 8)
      (* 4 primes <= 8: 2, 3, 5, 7 -> each divides by 2 => 1/16 * zeta *)
      val () = Expect.that ("dirEuler-nonunit-c0-8",
        List.all (fn x => x = q (1, 16)) (vecToList scaled8))

      (* Comb.eulerFrac 242 and high-precision Comb.eulerReal 2000 242 (no hang/overflow) *)
      val e242 = Comb.eulerFrac 242
      val () = Expect.that ("eulerFrac-242-neg", IntInf.< (e242, z 0))
      val () = Expect.eq IntInf.toString ("eulerFrac-242-mod", z 950057220,
        fn () => IntInf.mod (e242, z 1000000007))
      val () = Expect.eq IntInf.toString ("eulerFrac-242-low18", zs "993354569944533201",
        fn () => IntInf.rem (IntInf.abs e242, zs "1000000000000000000"))
      val e242Ball = Comb.eulerReal 2000 242
      val () = Expect.that ("eulerReal-2000-242-exact", RB.isExact e242Ball)
      val () = Expect.that ("eulerReal-2000-242-matches",
        RB.roundInt e242Ball = SOME e242)

      (* Comb.partitions & MathIter.parts tight minLen/maxLen pruning *)
      val pOpts : Comb.part_opts =
        {minPart = SOME 2, maxPart = SOME 4, minLen = SOME 2, maxLen = SOME 3}
      val pList8 = Comb.partitions pOpts 8
      val pStream8 = MathIter.take (100, MathIter.parts (pOpts, 8))
      val () = Expect.eq Int.toString ("partitions-8-constrained-count", 3, fn () => List.length pList8)
      val () = Expect.that ("parts-8-matches-partitions", pList8 = pStream8)
    in
      ()
    end

  val tests =
    Test.describe "math/nt/arith_znstar_qfb"
      [Test.it "arith-fn" testArithFn,
       Test.it "arith-cf-lll" testArithCfAndLll,
       Test.it "zn-star" testZnStar,
       Test.it "comb" testComb,
       Test.it "math-iter" testMathIter,
       Test.it "qfb" testQfb,
       Test.it "audit-regressions" testAuditRegressions]
end

structure ArithZnStarQfbTestMain =
  Main (struct val name = "math/nt/arith_znstar_qfb" val tests = ArithZnStarQfbTest.tests end)
val () = ArithZnStarQfbTestMain.main ()
