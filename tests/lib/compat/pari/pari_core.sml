(* libraries: test/unit rational random math/algebra math/realinf math/nt math/poly math/padic math/linalg math/ncalg compat/pari *)
(* M30 black-box acceptance tests for lib/compat/pari:
   PariGen and PariPart1 (PARI/GP 2.19.1 lower-domain compatibility). *)

structure PariCoreTest =
struct
  structure PG = PariGen
  structure PP = PariPart1

  val ctx0 : PG.ctx = PG.defaultCtx

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun gi (n : int) : PG.gen = PG.GInt (z n)

  fun gz (n : IntInf.int) : PG.gen = PG.GInt n

  fun gq (n : int, d : int) : PG.gen =
    let
      val r = Rational.make (z n, z d)
    in
      if Rational.isInt r then PG.GInt (Rational.num r)
      else PG.GFrac r
    end

  fun gs (s : string) : PG.gen = PG.GStr s

  fun gv (xs : PG.gen list) : PG.gen = PG.GVec (Vector.fromList xs)

  fun gc (xs : PG.gen list) : PG.gen = PG.GCol (Vector.fromList xs)

  fun gm (rows : PG.gen list list) : PG.gen =
    PG.GMat (Vector.fromList (List.map Vector.fromList rows))

  fun gvs (xs : int list) : PG.gen = PG.GVecSmall (Vector.fromList xs)

  fun gpol (v : string, cs : PG.gen list) : PG.gen =
    PG.GPol (v, Vector.fromList cs)

  fun gp (s : string) : PG.gen = PG.parseGen (ctx0, s)

  fun mkClosure1 (name : string, f : PG.ctx * PG.gen -> PG.gen) : PG.gen =
    PG.GClosure
      (fn (c, [x]) => f (c, x)
        | _ => MathError.raiseError (MathError.Domain, name, "expected 1 argument"))

  fun runAllChecks (checks : (string * (unit -> unit)) list) : unit =
    let
      val errs = ref ([] : string list)
      fun runOne (lbl, th) =
        (th ()
         handle MathError.Error {oper, msg, ...} =>
                  errs := (lbl ^ " raised MathError (" ^ oper ^ "): " ^ msg) :: !errs
              | exn =>
                  if exnName exn = "Failure" then
                    errs := (lbl ^ " failed") :: !errs
                  else
                    errs := (lbl ^ " raised " ^ exnName exn) :: !errs)
      val () = List.app runOne checks
    in
      case List.rev (!errs) of
          [] => ()
        | xs => Expect.fail (String.concatWith "; " xs)
    end

  fun gsub (c : PG.ctx, a : PG.gen, b : PG.gen) : PG.gen =
    PP.eval c [PG.GPol ("__t", Vector.fromList [a, gi (~1)]), b]

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun expectGen (label : string, expected : PG.gen, actual : PG.gen) : unit =
    if PG.equal (expected, actual) then
      Expect.that (label, true)
    else
      Expect.fail
        (label ^ ": expected " ^ PG.formatGen (ctx0, expected) ^
         " (" ^ PG.typeName expected ^ "), got " ^
         PG.formatGen (ctx0, actual) ^ " (" ^ PG.typeName actual ^ ")")

  fun expectParsed (label : string, expr : string, actual : PG.gen) : unit =
    expectGen (label, gp expr, actual)

  fun expectRealNear (c : PG.ctx, label : string, expected : PG.gen, actual : PG.gen, tolStr : string) : unit =
    let
      val diff = PP.abs c [gsub (c, actual, expected)]
      val tol = PG.parseGen (c, tolStr)
    in
      case PP.cmp c [diff, tol] of
          PG.GInt k =>
            if IntInf.< (k, z 0) then Expect.that (label, true)
            else Expect.fail
              (label ^ ": diff " ^ PG.formatGen (c, diff) ^
               " >= tol " ^ tolStr ^ " (got " ^ PG.formatGen (c, actual) ^
               ", expected " ^ PG.formatGen (c, expected) ^ ")")
        | other =>
            Expect.fail (label ^ ": cmp returned " ^ PG.formatGen (c, other))
    end

  fun expectComplexNear (c : PG.ctx, label : string, expected : PG.gen, actual : PG.gen, tolStr : string) : unit =
    let
      val diff = PP.abs c [gsub (c, actual, expected)]
      val tol = PG.parseGen (c, tolStr)
    in
      case PP.cmp c [diff, tol] of
          PG.GInt k =>
            if IntInf.< (k, z 0) then Expect.that (label, true)
            else Expect.fail
              (label ^ ": |diff| " ^ PG.formatGen (c, diff) ^
               " >= tol " ^ tolStr ^ " (got " ^ PG.formatGen (c, actual) ^
               ", expected " ^ PG.formatGen (c, expected) ^ ")")
        | other =>
            Expect.fail (label ^ ": cmp returned " ^ PG.formatGen (c, other))
    end

  fun runExpectRoundTrip (c : PG.ctx, label : string, g : PG.gen, expectedType : string) : string * (unit -> unit) =
    (label, fn () =>
      let
        val tn = PG.typeName g
        val txt = PG.formatGen (c, g)
        val g2 = PG.parseGen (c, txt)
          handle MathError.Error {oper, msg, ...} =>
            MathError.raiseError (MathError.Domain, oper, msg ^ " [formatted=" ^ txt ^ "]")
      in
        Expect.eq (fn s => s) (label ^ "-type", expectedType, fn () => tn);
        Expect.eq (fn s => s) (label ^ "-rt-type", expectedType, fn () => PG.typeName g2);
        expectGen (label ^ "-rt-eq", g, g2)
      end)

  (* ---- 1. PariGen: context, types, round-trip, expressions, extractors ---- *)

  fun testPariGenContext () =
    let
      val c1 = PG.withBitPrec (ctx0, 256)
      val c2 = PG.withSeriesPrec (c1, 24)
      val c3 = PG.withFactorProven (c2, true)
      val c4 = PG.withDataDir (c3, SOME "/tmp/pari_data_dir")
      val c5 = PG.withDataDir (c4, NONE)
      val c6 = PG.withExtraPrimes (c5, [z 101, z 103])
      val c7 = PG.withSeed (c6, Word64.fromInt 424242)
    in
      Expect.eq Int.toString ("ctx-default-bitPrec", 128, fn () => #bitPrec ctx0);
      Expect.eq Int.toString ("ctx-default-seriesPrec", 16, fn () => #seriesPrec ctx0);
      Expect.eq Bool.toString ("ctx-default-factorProven", false, fn () => #factorProven ctx0);
      Expect.eq Int.toString ("ctx-withBitPrec", 256, fn () => #bitPrec c1);
      Expect.eq Int.toString ("ctx-withSeriesPrec", 24, fn () => #seriesPrec c2);
      Expect.eq Bool.toString ("ctx-withFactorProven", true, fn () => #factorProven c3);
      Expect.that ("ctx-withExtraPrimes",
        List.length (#extraPrimes c6) >= 2 andalso
        List.exists (fn p => p = z 101) (#extraPrimes c6));
      Expect.eq Int.toString ("ctx-withSeed-preserved", 256, fn () => #bitPrec c7);
      Expect.eq Int.toString ("ctx-withDataDir-preserved", 24, fn () => #seriesPrec c4);
      Expect.eq Int.toString ("ctx-withDataDir-none-preserved", 24, fn () => #seriesPrec c5)
    end

  fun testPariGenTypesAndRoundTrip () =
    let
      val znRing = Zn.make (z 13)
      val gInt = gi ~42
      val gBig = gz (IntInf.* (z 1000000007, z 1000000009))
      val gFrac = gq (~22, 7)
      val gReal0 = gp "0."
      val gReal1 = gp "3.1415926535"
      val gCplx = gp "2 + 3*I"
      val gMod = PG.GIntMod (znRing, Zn.ofInt (znRing, z 5))
      val gPadic = gp "17 + O(5^4)"
      val gQfb = PP.Qfb ctx0 [gi 1, gi 1, gi 1]
      val gQuad = PG.GQuad (gpol ("w", [gi ~1, gi 0, gi 1]), gi 1, gi 2)
      val gPol = gpol ("x", [gi 5, gi ~2, gi 0, gi 1])
      val gSer = PG.GSer ("x", ~1, Vector.fromList [gi 1, gi 2, gi 3, gi 0])
      val gRFrac = PG.GRFrac ("x", gpol ("x", [gi 1, gi 0, gi 1]), gpol ("x", [gi ~1, gi 1]))
      val gVec = gv [gi 1, gq (1, 2), gs "ok"]
      val gCol = gc [gi 10, gi 20, gi 30]
      val gMat = gm [[gi 1, gi 2], [gi 3, gi 4]]
      val gStr = gs "hello"
      val gVecSm = gvs [3, 1, 4, 1, 5]
      val gList = PG.GList [gi 7, gi 8, gi 9]
      val gMap = PG.GMap [(gs "a", gi 1), (gs "b", gi 2)]
      val gInfP = PG.GInf 1
      val gInfN = PG.GInf ~1
      val gPolMod = PG.GPolMod ("x", gpol ("x", [gi 1, gi 1]), gpol ("x", [gi 1, gi 0, gi 1]))
    in
      runAllChecks
        [runExpectRoundTrip (ctx0, "rt-int", gInt, "t_INT"),
         runExpectRoundTrip (ctx0, "rt-bigint", gBig, "t_INT"),
         runExpectRoundTrip (ctx0, "rt-frac", gFrac, "t_FRAC"),
         ("rt-real0", fn () =>
           (Expect.eq (fn s => s) ("rt-real0-type", "t_REAL", fn () => PG.typeName gReal0);
            Expect.eq (fn s => s) ("rt-real0-rt-type", "t_REAL",
              fn () => PG.typeName (PG.parseGen (ctx0, PG.formatGen (ctx0, gReal0)))))),
         ("rt-real1", fn () =>
           (Expect.eq (fn s => s) ("rt-real1-type", "t_REAL", fn () => PG.typeName gReal1);
            Expect.eq (fn s => s) ("rt-real1-rt-type", "t_REAL",
              fn () => PG.typeName (PG.parseGen (ctx0, PG.formatGen (ctx0, gReal1)))))),
         runExpectRoundTrip (ctx0, "rt-complex", gCplx, "t_COMPLEX"),
         runExpectRoundTrip (ctx0, "rt-intmod", gMod, "t_INTMOD"),
         runExpectRoundTrip (ctx0, "rt-padic", gPadic, "t_PADIC"),
         runExpectRoundTrip (ctx0, "rt-quad", gQuad, "t_QUAD"),
         runExpectRoundTrip (ctx0, "rt-pol", gPol, "t_POL"),
         runExpectRoundTrip (ctx0, "rt-ser", gSer, "t_SER"),
         runExpectRoundTrip (ctx0, "rt-rfrac", gRFrac, "t_RFRAC"),
         runExpectRoundTrip (ctx0, "rt-vec", gVec, "t_VEC"),
         runExpectRoundTrip (ctx0, "rt-col", gCol, "t_COL"),
         runExpectRoundTrip (ctx0, "rt-mat", gMat, "t_MAT"),
         runExpectRoundTrip (ctx0, "rt-qfb", gQfb, "t_QFB"),
         runExpectRoundTrip (ctx0, "rt-str", gStr, "t_STR"),
         runExpectRoundTrip (ctx0, "rt-vecsmall", gVecSm, "t_VECSMALL"),
         runExpectRoundTrip (ctx0, "rt-list", gList, "t_LIST"),
         runExpectRoundTrip (ctx0, "rt-map", gMap, "t_MAP"),
         runExpectRoundTrip (ctx0, "rt-inf-pos", gInfP, "t_INFINITY"),
         runExpectRoundTrip (ctx0, "rt-inf-neg", gInfN, "t_INFINITY"),
         runExpectRoundTrip (ctx0, "rt-polmod", gPolMod, "t_POLMOD"),
         runExpectRoundTrip (ctx0, "rt-padic-prec20", gp "17 + O(5^20)", "t_PADIC"),
         ("rt-padic-prec20-val", fn () =>
           expectGen ("rt-padic-prec20-val", gi 20, PP.padicprec ctx0 [gp "17 + O(5^20)", gi 5])),
         runExpectRoundTrip (ctx0, "rt-padic-negval", gp "5^-1 + 2 + O(5^3)", "t_PADIC"),
         runExpectRoundTrip (ctx0, "rt-ser-1px", gp "1 + O(x)", "t_SER"),
         runExpectRoundTrip (ctx0, "rt-padic-1pO5", gp "1 + O(5)", "t_PADIC"),
         runExpectRoundTrip (ctx0, "rt-pol-modcoeff", gp "Mod(2, 5)*x + 1", "t_POL")]
    end

  fun testPariGenExprsAndExtractors () =
    let
      val rb = PG.toRealBall (ctx0, gq (1, 2))
      val cb = PG.toComplexBall (ctx0, gp "3 + 4*I")
      fun chkExpr (lbl, expG, s) = (lbl, fn () => expectGen (lbl, expG, gp s))
    in
      runAllChecks
        [chkExpr ("expr-add-mul", gi 14, "2 + 3 * 4"),
         chkExpr ("expr-sub", gi ~5, "3 - 8"),
         chkExpr ("expr-div", gq (3, 4), "6 / 8"),
         chkExpr ("expr-idiv", gi 3, "7 \\ 2"),
         chkExpr ("expr-mod", gi 1, "7 % 3"),
         chkExpr ("expr-pow", gi 1024, "2^10"),
         chkExpr ("expr-unary-neg", gi ~9, "-(4 + 5)"),
         chkExpr ("expr-cmp-lt", gi 1, "3 < 5"),
         chkExpr ("expr-cmp-le", gi 1, "5 <= 5"),
         chkExpr ("expr-cmp-gt", gi 0, "3 > 5"),
         chkExpr ("expr-cmp-ge", gi 1, "5 >= 5"),
         chkExpr ("expr-cmp-eq", gi 1, "2 + 2 == 4"),
         chkExpr ("expr-cmp-ne", gi 1, "2 + 2 != 5"),
         chkExpr ("expr-vec-idx", gi 20, "[10, 20, 30][2]"),
         chkExpr ("expr-mat-idx", gi 3, "[1, 2; 3, 4][2, 1]"),
         ("expr-malformed", fn () =>
           expectMathError ("expr-malformed", MathError.Domain, fn () => PG.parseGen (ctx0, "1 + * 2"))),
         ("equal-same", fn () => Expect.that ("equal-same", PG.equal (gi 5, gi 5))),
         ("equal-diff", fn () => Expect.that ("equal-diff", not (PG.equal (gi 5, gi 6)))),
         ("toIntOpt-some", fn () => Expect.that ("toIntOpt-some", PG.toIntOpt (gi 17) = SOME (z 17))),
         ("toIntOpt-none", fn () => Expect.that ("toIntOpt-none", PG.toIntOpt (gq (1, 2)) = NONE)),
         ("toRatOpt-int", fn () =>
           Expect.that ("toRatOpt-int",
             case PG.toRatOpt (gi 7) of SOME r => Rational.num r = z 7 andalso Rational.den r = z 1 | NONE => false)),
         ("toRatOpt-frac", fn () =>
           Expect.that ("toRatOpt-frac",
             case PG.toRatOpt (gq (3, 5)) of SOME r => Rational.num r = z 3 andalso Rational.den r = z 5 | NONE => false)),
         ("toRatOpt-str-none", fn () => Expect.that ("toRatOpt-str-none", PG.toRatOpt (gs "x") = NONE)),
         ("toRealBall-finite", fn () =>
           Expect.that ("toRealBall-finite",
             PG.equal (PP.round ctx0 [PP.eval ctx0 [gpol ("x", [gi 0, gi 2]), PG.GReal rb]], gi 1))),
         ("toComplexBall-abs", fn () =>
           Expect.that ("toComplexBall-abs",
             PG.equal (PP.round ctx0 [PP.abs ctx0 [PG.GComplex cb]], gi 5)))]
    end

  (* ---- 2. PariPart1: Combinatorics ---- *)

  fun testCombinatorics () =
    let
      val pList = PP.partitions ctx0 [gi 4]
      val perm = PP.numtoperm ctx0 [gi 4, gi 5]
    in
      expectGen ("comb-binomial", gi 252, PP.binomial ctx0 [gi 10, gi 5]);
      expectGen ("comb-binomial-neg", gi ~4, PP.binomial ctx0 [gi ~2, gi 3]);
      expectGen ("comb-factorial", gi 3628800, PP.factorial ctx0 [gi 10]);
      expectGen ("comb-fibonacci", gi 6765, PP.fibonacci ctx0 [gi 20]);
      expectGen ("comb-fibonacci-neg", gi ~8, PP.fibonacci ctx0 [gi ~6]);
      expectGen ("comb-numbpart", gi 42, PP.numbpart ctx0 [gi 10]);
      expectGen ("comb-partitions-len", gi 5, PP.length ctx0 [pList]);
      expectGen ("comb-stirling-1", gi ~50, PP.stirling ctx0 [gi 5, gi 2, gi 1]);
      expectGen ("comb-stirling-2", gi 15, PP.stirling ctx0 [gi 5, gi 2, gi 2]);
      expectGen ("comb-bernfrac-0", gi 1, PP.bernfrac ctx0 [gi 0]);
      expectGen ("comb-bernfrac-2", gq (1, 6), PP.bernfrac ctx0 [gi 2]);
      expectGen ("comb-bernfrac-3", gi 0, PP.bernfrac ctx0 [gi 3]);
      expectGen ("comb-bernfrac-6", gq (1, 42), PP.bernfrac ctx0 [gi 6]);
      expectParsed ("comb-bernpol-2", "x^2 - x + 1/6", PP.bernpol ctx0 [gi 2]);
      expectGen ("comb-eulerfrac-0", gi 1, PP.eulerfrac ctx0 [gi 0]);
      expectGen ("comb-eulerfrac-4", gi 5, PP.eulerfrac ctx0 [gi 4]);
      expectGen ("comb-eulerfrac-6", gi ~61, PP.eulerfrac ctx0 [gi 6]);
      expectParsed ("comb-eulerpol-2", "x^2 - x", PP.eulerpol ctx0 [gi 2]);
      expectParsed ("comb-eulerianpol-3", "x^2 + 4*x + 1", PP.eulerianpol ctx0 [gi 3]);
      expectGen ("comb-bernvec-len", gi 4, PP.length ctx0 [PP.bernvec ctx0 [gi 3]]);
      expectGen ("comb-eulervec-len", gi 4, PP.length ctx0 [PP.eulervec ctx0 [gi 3]]);
      expectRealNear (ctx0, "comb-bernreal-2", gq (1, 6), PP.bernreal ctx0 [gi 2], "1e-20");
      expectRealNear (ctx0, "comb-eulerreal-4", gi 5, PP.eulerreal ctx0 [gi 4], "1e-20");
      expectGen ("comb-hammingweight", gi 5, PP.hammingweight ctx0 [gi 55]);
      expectGen ("comb-harmonic-4", gq (25, 12), PP.harmonic ctx0 [gi 4]);
      expectGen ("comb-permtonum-inv", gi 5, PP.permtonum ctx0 [perm]);
      expectGen ("comb-permorder", gi 3, PP.permorder ctx0 [gvs [2, 3, 1]]);
      expectGen ("comb-permsign", gi 1, PP.permsign ctx0 [gvs [2, 3, 1]]);
      expectGen ("comb-permcycles-len", gi 1, PP.length ctx0 [PP.permcycles ctx0 [gvs [2, 3, 1]]])
    end

  (* ---- 3. PariPart1: Number Theory ---- *)

  fun testNumberTheory () =
    let
      val f60 = PP.factor ctx0 [gi 60]
      val fBack = PP.factorback ctx0 [f60]
      val cert = PP.primecert ctx0 [gi 1000003]
    in
      expectGen ("nt-isprime-true", gi 1, PP.isprime ctx0 [gi 104729]);
      expectGen ("nt-isprime-false", gi 0, PP.isprime ctx0 [gi 561]);
      expectGen ("nt-ispseudoprime", gi 1, PP.ispseudoprime ctx0 [gi 104729]);
      expectGen ("nt-isprimepower", gi 4, PP.isprimepower ctx0 [gi 81]);
      expectGen ("nt-ispseudoprimepower", gi 3, PP.ispseudoprimepower ctx0 [gi 125]);
      expectGen ("nt-prime-10", gi 29, PP.prime ctx0 [gi 10]);
      expectParsed ("nt-primes-5", "[2, 3, 5, 7, 11]", PP.primes ctx0 [gi 5]);
      expectGen ("nt-primepi-100", gi 25, PP.primepi ctx0 [gi 100]);
      expectGen ("nt-nextprime", gi 101, PP.nextprime ctx0 [gi 100]);
      expectGen ("nt-precprime", gi 97, PP.precprime ctx0 [gi 100]);
      expectGen ("nt-primecert-valid", gi 1, PP.primecertisvalid ctx0 [cert]);
      expectParsed ("nt-factor-60", "[2, 2; 3, 1; 5, 1]", f60);
      expectGen ("nt-factorback-60", gi 60, fBack);
      expectParsed ("nt-divisors-12", "[1, 2, 3, 4, 6, 12]", PP.divisors ctx0 [gi 12]);
      expectGen ("nt-eulerphi-36", gi 12, PP.eulerphi ctx0 [gi 36]);
      expectGen ("nt-moebius-30", gi ~1, PP.moebius ctx0 [gi 30]);
      expectGen ("nt-moebius-12", gi 0, PP.moebius ctx0 [gi 12]);
      expectGen ("nt-numdiv-60", gi 12, PP.numdiv ctx0 [gi 60]);
      expectGen ("nt-sigma-12", gi 28, PP.sigma ctx0 [gi 12]);
      expectGen ("nt-sigma-12-k2", gi 210, PP.sigma ctx0 [gi 12, gi 2]);
      expectGen ("nt-omega-60", gi 3, PP.omega ctx0 [gi 60]);
      expectGen ("nt-bigomega-60", gi 4, PP.bigomega ctx0 [gi 60]);
      expectGen ("nt-core-72", gi 2, PP.core ctx0 [gi 72]);
      expectGen ("nt-coredisc-neg12", gi ~3, PP.coredisc ctx0 [gi ~12]);
      expectGen ("nt-isfundamental-neg7", gi 1, PP.isfundamental ctx0 [gi ~7]);
      expectGen ("nt-isfundamental-neg12", gi 0, PP.isfundamental ctx0 [gi ~12]);
      expectGen ("nt-ispowerful-72", gi 1, PP.ispowerful ctx0 [gi 72]);
      expectGen ("nt-issquarefree-30", gi 1, PP.issquarefree ctx0 [gi 30]);
      expectGen ("nt-issquare-144", gi 1, PP.issquare ctx0 [gi 144]);
      expectGen ("nt-ispower-64", gi 6, PP.ispower ctx0 [gi 64]);
      expectGen ("nt-istotient-8", gi 1, PP.istotient ctx0 [gi 8]);
      expectGen ("nt-kronecker", gi ~1, PP.kronecker ctx0 [gi 2, gi 5]);
      expectGen ("nt-hilbert", gi 1, PP.hilbert ctx0 [gi 2, gi 5, gi 7]);
      expectGen ("nt-sqrtint", gi 10, PP.sqrtint ctx0 [gi 105]);
      expectGen ("nt-sqrtnint", gi 4, PP.sqrtnint ctx0 [gi 100, gi 3]);
      expectGen ("nt-logint", gi 3, PP.logint ctx0 [gi 1000, gi 10]);
      expectGen ("nt-sumdigits", gi 15, PP.sumdigits ctx0 [gi 12345]);
      expectGen ("nt-gcd", gi 6, PP.gcd ctx0 [gi 54, gi 24]);
      expectGen ("nt-lcm", gi 216, PP.lcm ctx0 [gi 54, gi 24]);
      expectParsed ("nt-gcdext", "[-1, 2, 3]", PP.gcdext ctx0 [gi 15, gi 9]);
      expectParsed ("nt-bezout", "[-1, 2, 3]", PP.bezout ctx0 [gi 15, gi 9]);
      expectParsed ("nt-chinese", "Mod(23, 35)",
        PP.chinese ctx0 [gp "Mod(3, 5)", gp "Mod(2, 7)"]);
      expectParsed ("nt-contfrac", "[3, 7, 16]", PP.contfrac ctx0 [gq (355, 113)]);
      expectGen ("nt-bestappr", gq (22, 7), PP.bestappr ctx0 [gp "3.14159265", gi 10]);
      expectGen ("nt-ramanujantau-2", gi ~24, PP.ramanujantau ctx0 [gi 2]);
      expectGen ("nt-ramanujantau-3", gi 252, PP.ramanujantau ctx0 [gi 3]);
      expectGen ("nt-sumdedekind", gq (1, 5), PP.sumdedekind ctx0 [gi 1, gi 5]);
      runAllChecks
        [("nt-qfbclassno-neg23", fn () =>
           expectGen ("nt-qfbclassno-neg23", gi 3, PP.qfbclassno ctx0 [gi ~23])),
         ("nt-qfbhclassno-4", fn () =>
           expectGen ("nt-qfbhclassno-4", gq (1, 2), PP.qfbhclassno ctx0 [gi 4])),
         ("nt-dirmul", fn () =>
           expectParsed ("nt-dirmul", "[1, 3, 4, 7]",
             PP.dirmul ctx0 [gv [gi 1, gi 1, gi 1, gi 1], gv [gi 1, gi 2, gi 3, gi 4]]))]
    end

  (* ---- 4. PariPart1: ZnStar & Dirichlet characters ---- *)

  fun testZnStar () =
    let
      val g15 = PP.znstar ctx0 [gi 15, gi 1]
      val pr = PP.znprimroot ctx0 [gi 7]
      val chi = PP.znconreychar ctx0 [g15, gi 2]
      val chiCond = PP.znconreyconductor ctx0 [g15, gi 2]
      val chiPrim = PP.znchartoprimitive ctx0 [g15, chi]
      val gauss = PP.znchargauss ctx0 [g15, chi, gi 1]
      val dec = PP.znchardecompose ctx0 [g15, chi, gi 3]
    in
      runAllChecks
        [("zn-no", fn () => expectGen ("zn-no", gi 8, PP.m_no ctx0 g15)),
         ("zn-cyc", fn () => expectParsed ("zn-cyc", "[4, 2]", PP.m_cyc ctx0 g15)),
         ("zn-gen", fn () => expectGen ("zn-gen-len", gi 2, PP.length ctx0 [PP.m_gen ctx0 g15])),
         ("zn-orders", fn () => expectParsed ("zn-orders", "[4, 2]", PP.m_orders ctx0 g15)),
         ("zn-group", fn () => expectGen ("zn-group-len", gi 3, PP.length ctx0 [PP.m_group ctx0 g15])),
         ("zn-mod", fn () => expectGen ("zn-mod", gi 15, PP.m_mod ctx0 g15)),
         ("zn-primroot-7", fn () => expectGen ("zn-primroot-7", gp "Mod(3, 7)", pr)),
         ("zn-order-3-mod7", fn () => expectGen ("zn-order-3-mod7", gi 6, PP.znorder ctx0 [pr])),
         ("zn-log-2-mod7", fn () => expectGen ("zn-log-2-mod7", gi 2, PP.znlog ctx0 [gp "Mod(2, 7)", pr])),
         ("zn-coppersmith", fn () => expectParsed ("zn-coppersmith", "[-2, 2]",
           PP.zncoppersmith ctx0 [gp "x^2 - 4", gi 35, gi 5])),
         ("zn-char", fn () => expectGen ("zn-char-order", gi 4,
           PP.charorder ctx0 [g15, PP.znchar ctx0 [g15, gv [gi 1, gi 0]]])),
         ("zn-charconductor", fn () => expectGen ("zn-charconductor", gi 15, chiCond)),
         ("zn-charcond-fn", fn () => expectGen ("zn-charcond-fn", gi 15, PP.zncharconductor ctx0 [g15, chi])),
         ("zn-charisodd", fn () => expectGen ("zn-charisodd", gi 0, PP.zncharisodd ctx0 [g15, chi])),
         ("zn-charorder", fn () => expectGen ("zn-charorder", gi 4, PP.charorder ctx0 [g15, chi])),
         ("zn-char-prim-len", fn () => expectGen ("zn-char-prim-len", gi 2, PP.length ctx0 [chiPrim])),
         ("zn-chardecompose-len", fn () => expectGen ("zn-chardecompose-len", gi 2, PP.length ctx0 [dec])),
         ("zn-charinduce", fn () =>
           let
             val g30 = PP.znstar ctx0 [gi 30, gi 1]
             val ind = PP.zncharinduce ctx0 [g15, chi, gi 30]
           in
             expectGen ("zn-charinduce-cond", gi 15, PP.zncharconductor ctx0 [g30, ind])
           end),
         ("zn-charpow-4", fn () =>
           expectGen ("zn-charpow-4-ord", gi 1, PP.charorder ctx0 [g15, PP.charpow ctx0 [g15, chi, gi 4]])),
         ("zn-chardiv", fn () =>
           expectGen ("zn-chardiv-ord", gi 1, PP.charorder ctx0 [g15, PP.chardiv ctx0 [g15, chi, chi]])),
         ("zn-charker", fn () =>
           Expect.that ("zn-charker-mat", PG.typeName (PP.charker ctx0 [g15, chi]) = "t_MAT")),
         ("zn-chargalois", fn () =>
           Expect.that ("zn-chargalois-vec", PG.typeName (PP.chargalois ctx0 [g15, chi]) = "t_VEC")),
         ("zn-subgp-gens", fn () =>
           Expect.that ("zn-subgp-gens", PG.typeName (PP.znsubgroupgenerators ctx0 [g15, gp "[2, 0; 0, 1]"]) = "t_VEC")),
         ("zn-chareval-1", fn () => expectGen ("zn-chareval-1", gi 0, PP.chareval ctx0 [g15, chi, gi 1])),
         ("zn-char-mul-conj", fn () =>
           expectGen ("zn-char-mul-conj", gi 0,
             PP.chareval ctx0 [g15, PP.charmul ctx0 [g15, chi, PP.charconj ctx0 [g15, chi]], gi 2])),
         ("zn-gauss-abs-sq", fn () => expectRealNear (ctx0, "zn-gauss-abs-sq", gi 15,
           PP.norm ctx0 [gauss], "1e-18")),
         ("zn-conreyexp", fn () =>
           let val ce = PP.znconreyexp ctx0 [g15, PP.znconreylog ctx0 [g15, gi 7]]
           in expectGen ("zn-conreyexp (got " ^ PG.formatGen (ctx0, ce) ^ ")", gi 7, ce) end),
         ("zn-big-pow2-135", fn () =>
           let
             val mBig = gz (IntInf.pow (z 2, 135))
             val gBig = PP.znstar ctx0 [mBig, gi 1]
             val chiBig = PP.znconreychar ctx0 [gBig, gi 5]
             val ev1 = PP.chareval ctx0 [gBig, chiBig, gi 1]
             val evProd = PP.chareval ctx0 [gBig, PP.charmul ctx0 [gBig, chiBig, PP.charconj ctx0 [gBig, chiBig]], gi 13]
             val ceBig = PP.znconreyexp ctx0 [gBig, PP.znconreylog ctx0 [gBig, gi 13]]
           in
             expectGen ("zn-big-chareval-1", gi 0, ev1);
             expectGen ("zn-big-charmul-conj", gi 0, evProd);
             expectGen ("zn-big-conreyexp-13", gi 13, ceBig)
           end),
         ("zn-znchar-vec", fn () => expectGen ("zn-znchar-vec", PP.m_cyc ctx0 g15,
           PP.m_cyc ctx0 (PP.znstar ctx0 [gi 15, gi 1]))),
         ("zn-kronecker-type", fn () => expectGen ("zn-kronecker-type", gs "t_INT",
           PG.GStr (PG.typeName (PP.znchartokronecker ctx0 [g15, PP.znconreychar ctx0 [g15, gi 14]]))))]
    end

  (* ---- 5. PariPart1: Qfb ---- *)

  fun testQfb () =
    let
      val f1 = PP.Qfb ctx0 [gi 2, gi 1, gi 3]
      val f2 = PP.Qfb ctx0 [gi 3, gi 1, gi 2]
      val pf = PP.qfbprimeform ctx0 [gi ~23, gi 2]
      val fBig = PP.Qfb ctx0 [gi 5, gi 13, gi 9]
      val red = PP.qfbred ctx0 [fBig]
      val redSl2 = PP.qfbredsl2 ctx0 [fBig]
      val p3 = PP.qfbpow ctx0 [pf, gi 3]
      val nu3 = PP.qfbnupow ctx0 [pf, gi 3]
    in
      expectGen ("qfb-type", gs "t_QFB", PG.GStr (PG.typeName f1));
      expectGen ("qfb-comp-id", PP.qfbred ctx0 [PP.qfbcomp ctx0 [f1, f2]],
        PP.Qfb ctx0 [gi 1, gi 1, gi 6]);
      expectGen ("qfb-compraw-type", gs "t_QFB",
        PG.GStr (PG.typeName (PP.qfbcompraw ctx0 [f1, f2])));
      expectGen ("qfb-nucomp-type", gs "t_QFB",
        PG.GStr (PG.typeName (PP.qfbnucomp ctx0 [f1, f2, gi 10])));
      expectGen ("qfb-pow-3-id", PP.qfbred ctx0 [p3], PP.Qfb ctx0 [gi 1, gi 1, gi 6]);
      expectGen ("qfb-nupow-3-id", PP.qfbred ctx0 [nu3], PP.Qfb ctx0 [gi 1, gi 1, gi 6]);
      expectGen ("qfb-powraw-type", gs "t_QFB",
        PG.GStr (PG.typeName (PP.qfbpowraw ctx0 [pf, gi 2])));
      expectGen ("qfb-red", PP.Qfb ctx0 [gi 1, gi 1, gi 3], red);
      expectGen ("qfb-redsl2-len", gi 2, PP.length ctx0 [redSl2]);
      expectParsed ("qfb-cornacchia", "[5, 2]", PP.qfbcornacchia ctx0 [gi 1, gi 29]);
      expectGen ("qfb-solve-len", gi 2,
        PP.length ctx0 [PP.qfbsolve ctx0 [PP.Qfb ctx0 [gi 1, gi 0, gi 1], gi 29]])
    end

  (* ---- 6. PariPart1: Conversions, Operators & 12 Math Iterators ---- *)

  fun testConversionsAndOperators () =
    let
      val m = PP.Mod ctx0 [gi 17, gi 5]
      val zc = gp "3 + 4*I"
    in
      runAllChecks
        [("conv-mod", fn () => expectParsed ("conv-mod", "Mod(2, 5)", m)),
         ("conv-mod-polmod", fn () => expectParsed ("conv-mod-polmod", "Mod(-x, x^2 + 1)",
           PP.Mod ctx0 [gp "x^3", gp "x^2 + 1"])),
         ("conv-mod-pol-int", fn () => expectParsed ("conv-mod-pol-int", "Mod(1, 5)*x^2 + Mod(1, 5)",
           PP.Mod ctx0 [gp "x^2 + 1", gi 5])),
         ("conv-lift", fn () => expectGen ("conv-lift", gi 2, PP.lift ctx0 [m])),
         ("conv-liftall", fn () => expectParsed ("conv-liftall", "[2, 1]",
           PP.liftall ctx0 [gv [m, gi 1]])),
         ("conv-liftint", fn () => expectGen ("conv-liftint", gi 2, PP.liftint ctx0 [m])),
         ("conv-liftpol", fn () => expectParsed ("conv-liftpol", "x + 1",
           PP.liftpol ctx0 [PG.GPolMod ("x", gpol ("x", [gi 1, gi 1]), gpol ("x", [gi 1, gi 0, gi 1]))])),
         ("conv-centerlift", fn () => expectGen ("conv-centerlift", gi ~2, PP.centerlift ctx0 [PP.Mod ctx0 [gi 3, gi 5]])),
         ("conv-centerlift-vec", fn () => expectParsed ("conv-centerlift-vec", "[-2, -1]",
           PP.centerlift ctx0 [gp "[Mod(3, 5), Mod(4, 5)]"])),
         ("conv-mat-length", fn () => expectGen ("conv-mat-length", gi 2,
           PP.length ctx0 [gp "[1, 2; 3, 4; 5, 6]"])),
         ("conv-char", fn () => expectGen ("conv-char", gi 5, PP.characteristic ctx0 [m])),
         ("conv-real", fn () => expectRealNear (ctx0, "conv-real", gi 3, PP.real ctx0 [zc], "1e-25")),
         ("conv-imag", fn () => expectRealNear (ctx0, "conv-imag", gi 4, PP.imag ctx0 [zc], "1e-25")),
         ("conv-conj", fn () => expectParsed ("conv-conj", "3 - 4*I", PP.conj ctx0 [zc])),
         ("conv-norm", fn () => expectRealNear (ctx0, "conv-norm", gi 25, PP.norm ctx0 [zc], "1e-25")),
         ("conv-abs", fn () => expectRealNear (ctx0, "conv-abs", gi 5, PP.abs ctx0 [zc], "1e-25")),
         ("conv-sign-neg", fn () => expectGen ("conv-sign-neg", gi ~1, PP.sign ctx0 [gi ~7])),
         ("conv-sign-zero", fn () => expectGen ("conv-sign-zero", gi 0, PP.sign ctx0 [gi 0])),
         ("conv-floor", fn () => expectGen ("conv-floor", gi 2, PP.floor ctx0 [gq (7, 3)])),
         ("conv-ceil", fn () => expectGen ("conv-ceil", gi 3, PP.ceil ctx0 [gq (7, 3)])),
         ("conv-round", fn () => expectGen ("conv-round", gi 2, PP.round ctx0 [gq (7, 3)])),
         ("conv-truncate", fn () => expectGen ("conv-truncate", gi ~2, PP.truncate ctx0 [gq (~7, 3)])),
         ("conv-frac", fn () => expectGen ("conv-frac", gq (1, 3), PP.frac ctx0 [gq (7, 3)])),
         ("conv-num", fn () => expectGen ("conv-num", gi 7, PP.numerator ctx0 [gq (7, 3)])),
         ("conv-den", fn () => expectGen ("conv-den", gi 3, PP.denominator ctx0 [gq (7, 3)])),
         ("conv-pol", fn () => expectParsed ("conv-pol", "x^2 + 2*x + 3", PP.Pol ctx0 [gv [gi 1, gi 2, gi 3]])),
         ("conv-polrev", fn () => expectParsed ("conv-polrev", "3*x^2 + 2*x + 1", PP.Polrev ctx0 [gv [gi 1, gi 2, gi 3]])),
         ("conv-vec", fn () => expectParsed ("conv-vec", "[1, 2, 3]", PP.Vec ctx0 [gc [gi 1, gi 2, gi 3]])),
         ("conv-col", fn () => expectParsed ("conv-col", "[1, 2, 3]~", PP.Col ctx0 [gv [gi 1, gi 2, gi 3]])),
         ("conv-vecrev", fn () => expectParsed ("conv-vecrev", "[3, 2, 1]", PP.Vecrev ctx0 [gv [gi 1, gi 2, gi 3]])),
         ("conv-mat", fn () => expectParsed ("conv-mat", "[1, 2; 3, 4]", PP.Mat ctx0 [gv [gc [gi 1, gi 3], gc [gi 2, gi 4]]])),
         ("conv-vecsmall", fn () => expectGen ("conv-vecsmall-type", gs "t_VECSMALL",
           PG.GStr (PG.typeName (PP.Vecsmall ctx0 [gv [gi 1, gi 2]])))),
         ("conv-list", fn () => expectGen ("conv-list-type", gs "t_LIST",
           PG.GStr (PG.typeName (PP.List ctx0 [gv [gi 1, gi 2]])))),
         ("conv-set", fn () => expectParsed ("conv-set", "[1, 2]",
           PP.Set ctx0 [gv [gi 2, gi 1, gi 2]])),
         ("conv-str", fn () => expectGen ("conv-str", gs "42", PP.Str ctx0 [gi 42])),
         ("conv-ser-type", fn () => expectGen ("conv-ser-type", gs "t_SER",
           PG.GStr (PG.typeName (PP.Ser ctx0 [gv [gi 1, gi 2, gi 3]])))),
         ("op-bitand", fn () => expectGen ("op-bitand", gi 10, PP.bitand ctx0 [gi 14, gi 11])),
         ("op-bitor", fn () => expectGen ("op-bitor", gi 15, PP.bitor ctx0 [gi 14, gi 11])),
         ("op-bitxor", fn () => expectGen ("op-bitxor", gi 5, PP.bitxor ctx0 [gi 14, gi 11])),
         ("op-bitneg", fn () => expectGen ("op-bitneg", gi ~6, PP.bitneg ctx0 [gi 5])),
         ("op-bitnegimply", fn () => expectGen ("op-bitnegimply", gi 4, PP.bitnegimply ctx0 [gi 14, gi 11])),
         ("op-bitset", fn () => expectGen ("op-bitset", gi 13, PP.bitset ctx0 [gi 5, gi 3])),
         ("op-bitclear", fn () => expectGen ("op-bitclear", gi 1, PP.bitclear ctx0 [gi 5, gi 2])),
         ("op-bitflip", fn () => expectGen ("op-bitflip", gi 7, PP.bitflip ctx0 [gi 5, gi 1])),
         ("op-bittest", fn () => expectGen ("op-bittest", gi 1, PP.bittest ctx0 [gi 5, gi 2])),
         ("op-binary", fn () => expectParsed ("op-binary", "[1, 0, 1]", PP.binary ctx0 [gi 5])),
         ("op-shift-pos", fn () => expectGen ("op-shift-pos", gi 40, PP.shift ctx0 [gi 5, gi 3])),
         ("op-shift-neg", fn () => expectGen ("op-shift-neg", gi 2, PP.shift ctx0 [gi 20, gi ~3])),
         ("op-shiftmul", fn () => expectGen ("op-shiftmul", gi 40, PP.shiftmul ctx0 [gi 5, gi 3])),
         ("op-digits", fn () => expectParsed ("op-digits", "[1, 0, 1, 1]", PP.digits ctx0 [gi 11, gi 2])),
         ("op-fromdigits", fn () => expectGen ("op-fromdigits", gi 11, PP.fromdigits ctx0 [gv [gi 1, gi 0, gi 1, gi 1], gi 2])),
         ("op-divrem", fn () => expectParsed ("op-divrem", "[3, 2]~", PP.divrem ctx0 [gi 17, gi 5])),
         ("op-cmp", fn () => expectGen ("op-cmp", gi ~1, PP.cmp ctx0 [gi 3, gi 5])),
         ("op-lex", fn () => expectGen ("op-lex", gi ~1, PP.lex ctx0 [gv [gi 1, gi 2], gv [gi 1, gi 3]])),
         ("op-min", fn () => expectGen ("op-min", gi 3, PP.min ctx0 [gi 3, gi 5])),
         ("op-max", fn () => expectGen ("op-max", gi 5, PP.max ctx0 [gi 3, gi 5])),
         ("op-vecmin", fn () => expectGen ("op-vecmin", gi 2, PP.vecmin ctx0 [gv [gi 5, gi 2, gi 9]])),
         ("op-vecmax", fn () => expectGen ("op-vecmax", gi 9, PP.vecmax ctx0 [gv [gi 5, gi 2, gi 9]])),
         ("op-content", fn () => expectGen ("op-content", gi 3, PP.content ctx0 [gp "6*x^2 + 9*x"])),
         ("op-bitprecision", fn () =>
           let val bp = PP.bitprecision ctx0 [PP.Pi ctx0 []]
           in
             Expect.that ("op-bitprecision-pi (got " ^ PG.formatGen (ctx0, bp) ^ ")",
               case PG.toIntOpt bp of SOME k => IntInf.>= (k, z 64) | NONE => false)
           end),
         ("op-exponent", fn () => expectGen ("op-exponent", gi 3, PP.exponent ctx0 [gi 10]))]
    end

  fun testIterators () =
    let
      val primesAcc = ref ([] : int list)
      val compAcc = ref ([] : int list)
      val divAcc = ref ([] : int list)
      val partCnt = ref 0
      val subCnt = ref 0
      val permCnt = ref 0
      val vecCnt = ref 0
      val qfCnt = ref 0
      val sfAcc = ref ([] : int list)
      val pstepAcc = ref ([] : int list)
      val factAcc = ref ([] : int list)
      val divFactCnt = ref 0
      fun toInt (lbl : string, g : PG.gen) : int =
        case PG.toIntOpt g of
            SOME k => IntInf.toInt k
          | NONE =>
              (Expect.fail (lbl ^ ": expected t_INT, got " ^ PG.formatGen (ctx0, g) ^ " (" ^ PG.typeName g ^ ")");
               0)
    in
      PP.forprime ctx0 [gi 2, gi 15] (fn g => primesAcc := toInt ("forprime", g) :: !primesAcc);
      PP.forcomposite ctx0 [gi 4, gi 12] (fn g => compAcc := toInt ("forcomposite", g) :: !compAcc);
      PP.fordiv ctx0 [gi 12] (fn g => divAcc := toInt ("fordiv", g) :: !divAcc);
      PP.forpart ctx0 [gi 4] (fn _ => partCnt := !partCnt + 1);
      PP.forsubset ctx0 [gi 4, gi 2] (fn _ => subCnt := !subCnt + 1);
      PP.forperm ctx0 [gi 3] (fn _ => permCnt := !permCnt + 1);
      PP.forvec ctx0 [gv [gv [gi 1, gi 2], gv [gi 1, gi 3]]] (fn _ => vecCnt := !vecCnt + 1);
      ignore (PP.forqfvec ctx0
        [gm [[gi 1, gi 0], [gi 0, gi 1]], gi 2,
         mkClosure1 ("forqfvec", fn (_, v) => (qfCnt := !qfCnt + 1; v))]);
      PP.forsquarefree ctx0 [gi 1, gi 10] (fn g =>
        case g of
            PG.GVec v => sfAcc := toInt ("forsquarefree", Vector.sub (v, 0)) :: !sfAcc
          | _ => Expect.fail ("forsquarefree: got " ^ PG.formatGen (ctx0, g)));
      PP.forprimestep ctx0 [gi 2, gi 30, gi 3] (fn g => pstepAcc := toInt ("forprimestep", g) :: !pstepAcc);
      PP.forfactored ctx0 [gi 2, gi 6] (fn g =>
        case g of
            PG.GVec v => factAcc := toInt ("forfactored", Vector.sub (v, 0)) :: !factAcc
          | _ => Expect.fail ("forfactored: got " ^ PG.formatGen (ctx0, g)));
      PP.fordivfactored ctx0 [gi 12] (fn _ => divFactCnt := !divFactCnt + 1);

      Expect.that ("iter-forprime", List.rev (!primesAcc) = [2, 3, 5, 7, 11, 13]);
      Expect.that ("iter-forcomposite", List.rev (!compAcc) = [4, 6, 8, 9, 10, 12]);
      Expect.that ("iter-fordiv", List.rev (!divAcc) = [1, 2, 3, 4, 6, 12]);
      Expect.eq Int.toString ("iter-forpart", 5, fn () => !partCnt);
      Expect.eq Int.toString ("iter-forsubset", 6, fn () => !subCnt);
      Expect.eq Int.toString ("iter-forperm", 6, fn () => !permCnt);
      Expect.eq Int.toString ("iter-forvec", 6, fn () => !vecCnt);
      Expect.that ("iter-forqfvec", !qfCnt > 0);
      Expect.that ("iter-forsquarefree", List.rev (!sfAcc) = [1, 2, 3, 5, 6, 7, 10]);
      Expect.that ("iter-forprimestep", List.rev (!pstepAcc) = [2, 5, 11, 17, 23, 29]);
      Expect.that ("iter-forfactored", List.rev (!factAcc) = [2, 3, 4, 5, 6]);
      Expect.eq Int.toString ("iter-fordivfactored", 6, fn () => !divFactCnt)
    end

  (* ---- 7. PariPart1: Polynomials, Series & Rational Functions ---- *)

  fun testPolySeriesAndRFrac () =
    let
      val p = gp "x^3 - 6*x^2 + 11*x - 6"
      val q = gp "x^2 - 1"
      val rootsC = PP.polroots ctx0 [gp "x^2 + 1"]
      val rootsR = PP.polrootsreal ctx0 [gp "x^2 - 2", gv [gi 1, gi 2]]
      val rootsMod = PP.polrootsmod ctx0 [gp "x^2 + 1", gi 5]
      val sSin = PP.Ser ctx0 [gp "x - x^3/6 + x^5/120"]
      val sExp = PP.Ser ctx0 [gp "1 + x + x^2/2 + x^3/6 + x^4/24"]
      val pade = PP.bestapprPade ctx0 [sExp]
    in
      expectGen ("poly-degree", gi 3, PP.poldegree ctx0 [p]);
      expectGen ("poly-lead", gi 1, PP.pollead ctx0 [p]);
      expectGen ("poly-coeff-1", gi 11, PP.polcoeff ctx0 [p, gi 1]);
      expectGen ("poly-deriv", gp "3*x^2 - 12*x + 11", PP.deriv ctx0 [p]);
      expectGen ("poly-intformal-deriv", p,
        PP.deriv ctx0 [PP.intformal ctx0 [p]]);
      expectGen ("poly-intformal-exact", gp "1/4*x^4 - 2*x^3 + 11/2*x^2 - 6*x",
        PP.intformal ctx0 [p]);
      expectGen ("poly-resultant", gi 0, PP.polresultant ctx0 [p, gp "x - 2"]);
      expectGen ("poly-disc", gi 4, PP.poldisc ctx0 [p]);
      expectGen ("poly-gcd", gp "x - 1", PP.gcd ctx0 [p, q]);
      expectGen ("poly-sturm-all", gi 3, PP.polsturm ctx0 [p]);
      expectGen ("poly-sturm-interval", gi 3, PP.polsturm ctx0 [p, gi 1, gi 3]);
      expectGen ("poly-roots-len", gi 2, PP.length ctx0 [rootsC]);
      expectGen ("poly-rootsreal-len", gi 1, PP.length ctx0 [rootsR]);
      expectParsed ("poly-rootsmod", "[Mod(2, 5), Mod(3, 5)]~", rootsMod);
      expectParsed ("poly-factor-z", "[3, 2]",
        PP.matsize ctx0 [PP.factor ctx0 [p]]);
      expectParsed ("poly-factor-q", "[2, 2]",
        PP.matsize ctx0 [PP.factor ctx0 [gp "x^2 - 1/4"]]);
      expectParsed ("poly-factormod-f5", "[2, 2]",
        PP.matsize ctx0 [PP.factormod ctx0 [gp "x^2 + 1", gi 5]]);
      expectGen ("poly-isirreducible", gi 1,
        PP.polisirreducible ctx0 [gp "x^2 + 1"]);
      expectParsed ("poly-cyclo-6", "x^2 - x + 1", PP.polcyclo ctx0 [gi 6]);
      expectParsed ("poly-chebyshev-3", "4*x^3 - 3*x", PP.polchebyshev ctx0 [gi 3]);
      expectParsed ("poly-legendre-2", "3/2*x^2 - 1/2", PP.pollegendre ctx0 [gi 2]);
      expectParsed ("poly-hermite-3", "8*x^3 - 12*x", PP.polhermite ctx0 [gi 3]);
      expectParsed ("poly-laguerre-2", "1/2*x^2 - 2*x + 1", PP.pollaguerre ctx0 [gi 2]);
      expectGen ("poly-subcyclo-deg", gi 3,
        PP.poldegree ctx0 [PP.polsubcyclo ctx0 [gi 7, gi 3]]);
      expectGen ("poly-subcyclo-vec-len", gi 3,
        PP.length ctx0 [PP.polsubcyclo ctx0 [gi 15, gi 2]]);
      expectParsed ("poly-class-neg4", "x - 1728", PP.polclass ctx0 [gi ~4]);
      expectGen ("poly-modular-2-deg", gi 3,
        PP.poldegree ctx0 [PP.polmodular ctx0 [gi 2]]);
      expectGen ("ser-reverse-type", gs "t_SER",
        PG.GStr (PG.typeName (PP.serreverse ctx0 [sSin])));
      expectGen ("ser-convol-type", gs "t_SER",
        PG.GStr (PG.typeName (PP.serconvol ctx0 [sExp, sExp])));
      expectGen ("ser-laplace-type", gs "t_SER",
        PG.GStr (PG.typeName (PP.serlaplace ctx0 [sExp])));
      expectGen ("ser-taylor-type", gs "t_SER",
        PG.GStr (PG.typeName (PP.taylor ctx0 [gp "1/(1 - x)", gs "x", gi 6])));
      expectGen ("ser-bestapprPade-type", gs "t_RFRAC",
        PG.GStr (PG.typeName pade));
      expectGen ("lat-algdep", gp "x^2 - 2",
        PP.algdep ctx0 [PP.sqrt ctx0 [gi 2], gi 2]);
      expectGen ("lat-lindep-len", gi 3,
        PP.length ctx0 [PP.lindep ctx0 [gv [gi 1, gp "0.5", gp "1.5"]]])
    end

  (* ---- 8. PariPart1: p-adics ---- *)

  fun testPadics () =
    let
      val c = PG.withBitPrec (ctx0, 128)
      val x5 = PG.parseGen (c, "5 + O(5^5)")
      val one5 = PG.parseGen (c, "1 + O(5^5)")
      val two5 = PG.parseGen (c, "2 + O(5^5)")
      val polyPadic = gp "x^2 + 1"
    in
      runAllChecks
        [("padic-prec", fn () => expectGen ("padic-prec", gi 5, PP.padicprec ctx0 [x5, gi 5])),
         ("padic-prec-zero", fn () => expectGen ("padic-prec-zero", gi 4, PP.padicprec ctx0 [gp "O(5^4)", gi 5])),
         ("padic-val-1arg", fn () => expectGen ("padic-val-1arg", gi 1, PP.valuation ctx0 [x5])),
         ("padic-val-2arg", fn () => expectGen ("padic-val-2arg", gi 1, PP.valuation ctx0 [x5, gi 5])),
         ("padic-teich", fn () =>
           expectGen ("padic-teich-type", gs "t_PADIC",
             PG.GStr (PG.typeName (PP.teichmuller ctx0 [two5])))),
         ("padic-appr", fn () =>
           let val r = PP.padicappr ctx0 [polyPadic, two5]
           in
             Expect.that ("padic-appr-nonempty (got " ^ PG.formatGen (c, r) ^ ")",
               case PP.length ctx0 [r] of PG.GInt k => IntInf.> (k, z 0) | _ => false);
             expectGen ("padic-appr-len", gi 1, PP.length ctx0 [r])
           end),
         ("padic-appr-multi", fn () =>
           expectParsed ("padic-appr-multi", "[1 + O(5^5), 1 + 5 + O(5^5)]~",
             PP.padicappr ctx0 [gp "(x - 1)*(x - 6)", gp "11 + O(5^5)"])),
         ("padic-appr-reject", fn () =>
           expectParsed ("padic-appr-reject", "[]~",
             PP.padicappr ctx0 [gp "x^2 + 1", gp "1 + O(5^5)"])),
         ("padic-roots", fn () =>
           expectGen ("padic-roots-len", gi 2, PP.length ctx0 [PP.polrootspadic ctx0 [polyPadic, gi 5, gi 4]])),
         ("padic-factor", fn () =>
           let val fac5 = PP.factorpadic ctx0 [gp "x^2 - 1", gi 5, gi 4]
           in
             expectGen ("padic-factor-rows", gi 2,
               Vector.sub (case PP.matsize ctx0 [fac5] of PG.GVec v => v | _ => Vector.fromList [gi 0], 0))
           end),
         ("padic-fields", fn () =>
           let val fld5 = PP.padicfields ctx0 [gi 5, gi 2]
           in
             Expect.that ("padic-fields-nonempty",
               case PP.length ctx0 [fld5] of PG.GInt k => IntInf.> (k, z 0) | _ => false)
           end),
         ("padic-gamma", fn () =>
           let val g1 = PP.gamma ctx0 [one5]
           in
             expectGen ("padic-gamma-1", PG.parseGen (c, "-1 + O(5^5)"), g1);
             expectGen ("padic-gamma-2", one5, PP.gamma ctx0 [two5])
           end),
         ("padic-lngamma", fn () =>
           expectGen ("padic-lngamma-1-type", gs "t_PADIC",
             PG.GStr (PG.typeName (PP.lngamma ctx0 [one5]))))]
    end

  (* ---- 9. PariPart1: Linear Algebra, Lattices & Quadratic Forms ---- *)

  fun testLinearAlgebra () =
    let
      val a = gp "[1, 2; 3, 4]"
      val b = gp "[5; 11]"
      val sym = gp "[2, 1; 1, 2]"
      val hnfMat = gp "[2, 4; 6, 8]"
      val lllBasis = gp "[1, 0; 100, 1]"
      val gram = gp "[2, 1; 1, 2]"
      val diagQ = gp "[1, 0; 0, -1]"
    in
      runAllChecks
        [("la-matsize", fn () => expectParsed ("la-matsize", "[2, 2]", PP.matsize ctx0 [a])),
         ("la-matdet", fn () => expectGen ("la-matdet", gi ~2, PP.matdet ctx0 [a])),
         ("la-matrank", fn () => expectGen ("la-matrank", gi 2, PP.matrank ctx0 [a])),
         ("la-matker-full", fn () => expectParsed ("la-matker-full", "[2, 0]", PP.matsize ctx0 [PP.matker ctx0 [a]])),
         ("la-matkerint-rank1", fn () => expectParsed ("la-matkerint-rank1", "[2, 1]",
           PP.matsize ctx0 [PP.matkerint ctx0 [gp "[1, 2; 2, 4]"]])),
         ("la-matsolve", fn () => expectParsed ("la-matsolve", "[1; 2]", PP.matsolve ctx0 [a, b])),
         ("la-matinverseimage", fn () => expectParsed ("la-matinverseimage", "[1; 2]", PP.matinverseimage ctx0 [a, b])),
         ("la-mathnf-det", fn () => expectGen ("la-mathnf-det", gi 8,
           PP.matdet ctx0 [PP.mathnf ctx0 [hnfMat]])),
         ("la-matsnf", fn () => expectParsed ("la-matsnf", "[4, 2]", PP.matsnf ctx0 [hnfMat])),
         ("la-charpoly", fn () => expectParsed ("la-charpoly", "x^2 - 5*x - 2", PP.charpoly ctx0 [a])),
         ("la-minpoly", fn () => expectParsed ("la-minpoly", "x^2 - 5*x - 2", PP.minpoly ctx0 [a])),
         ("la-matfrobenius-type", fn () => expectGen ("la-matfrobenius-type", gs "t_MAT",
           PG.GStr (PG.typeName (PP.matfrobenius ctx0 [a])))),
         ("la-mathess-type", fn () => expectGen ("la-mathess-type", gs "t_MAT",
           PG.GStr (PG.typeName (PP.mathess ctx0 [a])))),
         ("la-matpascal-2", fn () => expectParsed ("la-matpascal-2", "[1, 0, 0; 1, 1, 0; 1, 2, 1]", PP.matpascal ctx0 [gi 2])),
         ("la-mathilbert-2", fn () => expectParsed ("la-mathilbert-2", "[1, 1/2; 1/2, 1/3]", PP.mathilbert ctx0 [gi 2])),
         ("la-qflll-cols", fn () => expectGen ("la-qflll-cols", gi 2, PP.length ctx0 [PP.qflll ctx0 [lllBasis]])),
         ("la-qflllgram-cols", fn () => expectGen ("la-qflllgram-cols", gi 2, PP.length ctx0 [PP.qflllgram ctx0 [gram]])),
         ("la-qfminim-len", fn () => expectGen ("la-qfminim-len", gi 3, PP.length ctx0 [PP.qfminim ctx0 [gram, gi 4]])),
         ("la-qfrep-len", fn () => expectGen ("la-qfrep-len", gi 4, PP.length ctx0 [PP.qfrep ctx0 [gram, gi 4]])),
         ("la-qfgaussred-type", fn () => expectGen ("la-qfgaussred-type", gs "t_MAT",
           PG.GStr (PG.typeName (PP.qfgaussred ctx0 [gram])))),
         ("la-qfsign", fn () => expectParsed ("la-qfsign", "[1, 1]", PP.qfsign ctx0 [diagQ])),
         ("la-qfjacobi-len", fn () => expectGen ("la-qfjacobi-len", gi 2, PP.length ctx0 [PP.qfjacobi ctx0 [sym]])),
         ("la-qfsolve-nonempty", fn () => expectGen ("la-qfsolve-nonempty", gs "t_COL",
           PG.GStr (PG.typeName (PP.qfsolve ctx0 [gp "[1, 0, 0; 0, 1, 0; 0, 0, -1]"])))),
         ("la-qfparam-type", fn () =>
           let
             val qfp = PP.qfparam ctx0 [gp "[1, 0, 0; 0, 1, 0; 0, 0, -1]", gv [gi 1, gi 0, gi 1]]
           in
             Expect.that ("la-qfparam-type", PG.typeName qfp = "t_VEC");
             expectGen ("la-qfparam-len", gi 3, PP.length ctx0 [qfp])
           end),
         ("la-matqr-len", fn () => expectGen ("la-matqr-len", gi 2, PP.length ctx0 [PP.matqr ctx0 [a]])),
         ("la-mateigen-type", fn () => expectGen ("la-mateigen-type", gs "t_MAT", PG.GStr (PG.typeName (PP.mateigen ctx0 [sym])))),
         ("la-qfeval", fn () => expectGen ("la-qfeval", gi 14,
           PP.qfeval ctx0 [gram, gv [gi 1, gi 2]])),
         ("la-norml2", fn () => expectRealNear (ctx0, "la-norml2", gi 14, PP.norml2 ctx0 [gv [gi 1, gi 2, gi 3]], "1e-20")),
         ("la-normlp", fn () => expectRealNear (ctx0, "la-normlp", gi 6, PP.normlp ctx0 [gv [gi 1, gi ~2, gi 3], gi 1], "1e-20"))]
    end

  (* ---- 10. PariPart1: Transcendentals, Sums & LSeries ---- *)

  fun testTranscendentals () =
    let
      val c = PG.withBitPrec (ctx0, 128)
      val half = gq (1, 2)
      val one = gi 1
      val two = gi 2
      val piG = PP.Pi c []
      val exp1 = PP.exp c [one]
      val zeta2 = PP.zeta c [two]
      val piSq6 = PP.eval c [gpol ("x", [gi 0, gi 0, gq (1, 6)]), piG]
    in
      runAllChecks
        [("tr-exp-log", fn () => expectRealNear (c, "tr-exp-log", one, PP.log c [exp1], "1e-25")),
         ("tr-sin-cos-id", fn () => expectRealNear (c, "tr-sin-cos-id", one,
           PP.eval c [gpol ("x", [PP.sqr c [PP.cos c [half]], gi 0, gi 1]), PP.sin c [half]], "1e-25")),
         ("tr-tan-half", fn () => expectRealNear (c, "tr-tan-half", PP.tan c [half],
           PP.eval c [PG.GRFrac ("t", gpol ("t", [gi 0, gi 1]), gpol ("t", [PP.cos c [half]])), PP.sin c [half]], "1e-25")),
         ("tr-asin", fn () => expectRealNear (c, "tr-asin", half, PP.sin c [PP.asin c [half]], "1e-25")),
         ("tr-acos", fn () => expectRealNear (c, "tr-acos", half, PP.cos c [PP.acos c [half]], "1e-25")),
         ("tr-atan", fn () => expectRealNear (c, "tr-atan", half, PP.tan c [PP.atan c [half]], "1e-25")),
         ("tr-sinh-cosh", fn () => expectRealNear (c, "tr-sinh-cosh", one,
           gsub (c, PP.sqr c [PP.cosh c [half]], PP.sqr c [PP.sinh c [half]]), "1e-25")),
         ("tr-tanh", fn () => expectRealNear (c, "tr-tanh", half, PP.tanh c [PP.atanh c [half]], "1e-25")),
         ("tr-gamma-5", fn () => expectRealNear (c, "tr-gamma-5", gi 24, PP.gamma c [gi 5], "1e-20")),
         ("tr-lngamma-4", fn () => expectRealNear (c, "tr-lngamma-4", PP.log c [gi 6], PP.lngamma c [gi 4], "1e-20")),
         ("tr-psi-1", fn () => expectRealNear (c, "tr-psi-1", gsub (c, gi 0, PP.Euler c []), PP.psi c [one], "1e-20")),
         ("tr-zeta-2", fn () => expectRealNear (c, "tr-zeta-2", piSq6, zeta2, "1e-20")),
         ("tr-zetahurwitz", fn () => expectRealNear (c, "tr-zetahurwitz", gsub (c, zeta2, one), PP.zetahurwitz c [two, two], "1e-20")),
         ("tr-polylog-2-half", fn () => expectRealNear (c, "tr-polylog-2-half",
           gsub (c, PP.eval c [gpol ("x", [gi 0, gi 0, gq (1, 12)]), piG],
                    PP.eval c [gpol ("x", [gi 0, gi 0, gq (1, 2)]), PP.log c [two]]),
           PP.polylog c [two, half], "1e-18")),
         ("tr-erfc-0", fn () => expectRealNear (c, "tr-erfc-0", one, PP.erfc c [gi 0], "1e-20")),
         ("tr-erfc-sym", fn () => expectRealNear (c, "tr-erfc-sym", two,
           PP.eval c [gpol ("x", [PP.erfc c [one], gi 1]), PP.erfc c [gi ~1]], "1e-20")),
         ("tr-eint1-pos", fn () => Expect.that ("tr-eint1-pos",
           case PP.cmp c [PP.eint1 c [one], gi 0] of PG.GInt k => IntInf.> (k, z 0) | _ => false)),
         ("tr-besselj-0", fn () => expectRealNear (c, "tr-besselj-0", one, PP.besselj c [gi 0, gi 0], "1e-20")),
         ("tr-bessely-type", fn () => Expect.that ("tr-bessely-type", PG.typeName (PP.bessely c [gi 0, one]) = "t_REAL")),
         ("tr-besseli-0", fn () => expectRealNear (c, "tr-besseli-0", one, PP.besseli c [gi 0, gi 0], "1e-20")),
         ("tr-besselk-type", fn () => Expect.that ("tr-besselk-type", PG.typeName (PP.besselk c [gi 0, one]) = "t_REAL")),
         ("tr-airy", fn () =>
           let
             val av = PP.airy c [one]
             val ai1 = PG.parseGen (c, "0.1352924163128814155241474235154663062")
             val bi1 = PG.parseGen (c, "1.207423594952871259436378817028286995")
           in
             expectGen ("tr-airy-len", gi 2, PP.length ctx0 [av]);
             case av of
                 PG.GVec v =>
                   (expectRealNear (c, "tr-airy-ai1", ai1, Vector.sub (v, 0), "1e-15");
                    expectRealNear (c, "tr-airy-bi1", bi1, Vector.sub (v, 1), "1e-15"))
               | _ => Expect.fail ("tr-airy: expected t_VEC, got " ^ PG.typeName av)
           end),
         ("tr-lambertw-e", fn () => expectRealNear (c, "tr-lambertw-e", one, PP.lambertw c [exp1], "1e-20")),
         ("tr-hyperu", fn () => expectRealNear (c, "tr-hyperu", gq (1, 2), PP.hyperu c [one, two, two], "1e-15"))]
    end

  fun testSums () =
    let
      val cNum = PG.withBitPrec (ctx0, 53)
      val half = gq (1, 2)
      val two = gi 2
      val piNum = PP.Pi cNum []
      val zeta2Num = PP.zeta cNum [two]
    in
      runAllChecks
        [("sum-intnum", fn () =>
           let val intSin = PP.intnum cNum [gi 0, piNum, mkClosure1 ("intSin", fn (cc, x) => PP.sin cc [x])]
           in expectRealNear (cNum, "sum-intnum-sin", two, intSin, "1e-10") end),
         ("sum-sumalt", fn () =>
           let
             val sumAltLn2 = PP.sumalt cNum [gi 1,
               mkClosure1 ("sumAlt", fn (_, n) =>
                 let
                   val k = Option.valOf (PG.toIntOpt n)
                   val s = if IntInf.mod (k, z 2) = z 1 then z 1 else z ~1
                 in PG.GFrac (Rational.make (s, k)) end)]
           in expectRealNear (cNum, "sum-sumalt-ln2", PP.log cNum [two], sumAltLn2, "1e-10") end),
         ("sum-sumpos", fn () =>
           let
             val sumPosZ2 = PP.sumpos cNum [gi 1,
               mkClosure1 ("sumPos", fn (_, n) =>
                 let val k = Option.valOf (PG.toIntOpt n)
                 in PG.GFrac (Rational.make (z 1, IntInf.* (k, k))) end)]
           in expectRealNear (cNum, "sum-sumpos-zeta2", zeta2Num, sumPosZ2, "1e-8") end),
         ("sum-prodeuler", fn () =>
           let
             val prodEulerRes = PP.prodeuler cNum [gi 2, gi 50,
               mkClosure1 ("prodEuler", fn (cc, p) =>
                 let
                   val p2 = PP.sqr cc [p]
                   val inv = PP.eval cc [PG.GRFrac ("t", gpol ("t", [gi 1]), gpol ("t", [gi 0, gi 1])), p2]
                 in gsub (cc, gi 1, inv) end)]
           in
             expectRealNear (cNum, "sum-prodeuler-invzeta2",
               PP.eval cNum [PG.GRFrac ("t", gpol ("t", [gi 1]), gpol ("t", [gi 0, gi 1])), zeta2Num],
               prodEulerRes, "1e-2")
           end),
         ("sum-solve", fn () =>
           let val rootCos = PP.solve cNum [gi 1, gi 2, mkClosure1 ("solveCos", fn (cc, x) => PP.cos cc [x])]
           in expectRealNear (cNum, "sum-solve-pi2", PP.eval cNum [gpol ("x", [gi 0, gq (1, 2)]), piNum], rootCos, "1e-10") end),
         ("sum-intcirc", fn () =>
           let
             val intC = PP.intcirc cNum [gi 0, half,
               mkClosure1 ("intC", fn (cc, x) => PP.cos cc [x])]
           in expectComplexNear (cNum, "sum-intcirc-holo", gi 0, intC, "1e-10") end)]
    end

  fun testProdInf () =
    runAllChecks
      [("sum-prodinf-euler", fn () =>
         let
           val cNum = PG.withBitPrec (ctx0, 53)
           val cHi = PG.withBitPrec (ctx0, 128)
           val calls = ref 0
           val negLn2 = gsub (cHi, gi 0, PP.log cHi [gi 2])
           val prodInfRes = PP.prodinf cNum [gi 1,
             mkClosure1 ("prodInf", fn (_, n) =>
               (calls := !calls + 1;
                if !calls > 2000 then
                  MathError.raiseError (MathError.Precision, "testProdInf",
                    "exceeded 2000 calls at n=" ^ PG.formatGen (cHi, n))
                else
                  gsub (cHi, gi 1, PP.exp cHi [PP.eval cHi [gpol ("x", [gi 0, negLn2]), n]])))]
           val expectedProd = PG.parseGen (cNum, "0.288788095086602421278899721929230780")
         in
           expectRealNear (cNum, "sum-prodinf-euler", expectedProd, prodInfRes, "1e-10")
         end)]

  fun testSumNum () =
    let
      val cNum = PG.withBitPrec (ctx0, 53)
      val zeta2Num = PP.zeta cNum [gi 2]
      val sumNumZ2 = PP.sumnum cNum [gi 1,
        mkClosure1 ("sumNum", fn (cc, n) =>
          PP.eval cc [PG.GRFrac ("t", gpol ("t", [gi 1]), gpol ("t", [gi 0, gi 0, gi 1])), n])]
    in
      expectRealNear (cNum, "sum-sumnum-zeta2", zeta2Num, sumNumZ2, "1e-8")
    end

  fun testLSeries () =
    let
      val cNum = PG.withBitPrec (ctx0, 53)
      val half = gq (1, 2)
      val two = gi 2
      val zeta2Num = PP.zeta cNum [two]
      val lZeta = PP.lfuninit cNum [gi 1, gv [half, gi 2, gi 5]]
    in
      runAllChecks
        [("lfun-zeta-2", fn () =>
           expectRealNear (cNum, "lfun-zeta-2", zeta2Num, PP.lfun cNum [lZeta, two], "1e-10")),
         ("lfun-checkfeq", fn () =>
           let val feq = PP.lfuncheckfeq cNum [lZeta]
           in
             Expect.that ("lfun-checkfeq (got " ^ PG.formatGen (cNum, feq) ^ ")",
               case PP.cmp cNum [feq, gi ~20] of PG.GInt k => IntInf.<= (k, z 0) | _ => false)
           end),
         ("lfun-orderzero-half", fn () =>
           expectGen ("lfun-orderzero-half", gi 0, PP.lfunorderzero cNum [lZeta])),
         ("lfun-hardy-real", fn () =>
           Expect.that ("lfun-hardy-real",
             PG.typeName (PP.lfunhardy cNum [lZeta, gi 4]) = "t_REAL")),
         ("lfun-zeros", fn () =>
           let val lZetaZ = PP.lfuninit cNum [gi 1, gv [half, gi 1, gi 16]]
           in
             Expect.that ("lfun-zeros-nonempty",
               case PP.length ctx0 [PP.lfunzeros cNum [lZetaZ, gi 16]] of
                   PG.GInt k => IntInf.> (k, z 0)
                 | _ => false)
           end)]
    end

  (* ---- Audit regression tests (Wave 14 Slice A) ---- *)

  fun testAuditPariGenRegressions () =
    let
      val c = PG.withBitPrec (ctx0, 128)
      val c53 = PG.withBitPrec (ctx0, 53)
      val sinPi = PP.sin c53 [PP.Pi c53 []]
      val sinPiTxt = PG.formatGen (c53, sinPi)
      val m1 = PG.GMap [(gi 1, gi 2)]
      val m1Txt = PG.formatGen (ctx0, m1)
      val m2a = PG.GMap [(gi 1, gi 10), (gi 2, gi 20)]
      val m2b = PG.GMap [(gi 2, gi 20), (gi 1, gi 10)]
      val zeroColMat = PG.GMat (Vector.fromList [Vector.fromList [], Vector.fromList []])
      val deepParens = String.concat (List.tabulate (520, fn _ => "(")) ^ "1" ^
                       String.concat (List.tabulate (520, fn _ => ")"))
      fun containsSub (hay : string, needle : string) : bool =
        let
          val nh = String.size hay
          val nn = String.size needle
          fun loop i =
            if i + nn > nh then false
            else if String.substring (hay, i, nn) = needle then true
            else loop (i + 1)
        in
          loop 0
        end
    in
      runAllChecks
        [("gen-sinpi-no-bracket", fn () =>
           (Expect.that ("sin(Pi) format has no '[': " ^ sinPiTxt, not (containsSub (sinPiTxt, "[")));
            Expect.that ("sin(Pi) format has no '~': " ^ sinPiTxt, not (containsSub (sinPiTxt, "~")));
            ignore (PG.parseGen (c53, sinPiTxt)))),
         ("gen-lowacc-complex-fmt", fn () =>
           let
             val tinyNeg = RealBall.fromMidRad (BigFloat.neg (BigFloat.from2Exp (z ~60)), Mag.from2Exp (z ~55))
             val zVal = PG.GComplex (ComplexBall.rect (RealBall.fromInt 1, tinyNeg))
             val txt = PG.formatGen (c53, zVal)
           in
             Expect.that ("complex format has no '+ -': " ^ txt, not (containsSub (txt, "+ -")));
             Expect.that ("complex format has no '~': " ^ txt, not (containsSub (txt, "~")))
           end),
         ("gen-zerocol-mat-fmt", fn () =>
           (Expect.eq (fn s => s) ("zero-col-mat-fmt", "[;]", fn () => PG.formatGen (ctx0, zeroColMat));
            ignore (PG.parseGen (ctx0, PG.formatGen (ctx0, zeroColMat))))),
         ("gen-1entry-map-rt", fn () =>
           (Expect.eq (fn s => s) ("map1-fmt", "Map(Mat([1, 2]))", fn () => m1Txt);
            expectGen ("map1-rt", m1, PG.parseGen (ctx0, m1Txt)))),
         ("gen-map-eq-order", fn () =>
           Expect.that ("map-order-insensitive-eq", PG.equal (m2a, m2b))),
         ("gen-equal-cross-num", fn () =>
           (Expect.that ("equal-int-real-zero", PG.equal (gi 0, PG.GReal RealBall.zero));
            Expect.that ("equal-int-real-5", PG.equal (gi 5, PG.GReal (RealBall.fromInt 5))))),
         ("gen-mat-transpose-lit", fn () =>
           expectParsed ("mat-transpose-lit", "[1, 3; 2, 4]", gp "[1, 2; 3, 4]~")),
         ("gen-mat-ragged-err", fn () =>
           expectMathError ("mat-ragged", MathError.Domain, fn () => gp "[1, 2; 3]")),
         ("gen-padic-mul-div-pow", fn () =>
           (expectParsed ("padic-mul-2", "2 + O(5^4)", gp "(1 + O(5^4)) * 2");
            expectGen ("padic-mul-0", gi 0, gp "(1 + O(5^4)) * 0");
            expectParsed ("padic-div-2", "3 + 2*5 + 2*5^2 + 2*5^3 + O(5^4)", gp "(1 + O(5^4)) / 2");
            expectParsed ("padic-pow-2", "4 + O(5^3)", gp "(2 + O(5^3))^2"))),
         ("gen-padic-factor-rt", fn () =>
           let
             val fac = PP.factorpadic ctx0 [gp "x^2 - 1", gi 5, gi 4]
             val txt = PG.formatGen (ctx0, fac)
             val rt = PG.parseGen (ctx0, txt)
           in
             expectGen ("padic-factor-rt", fac, rt)
           end),
         ("gen-ser-arith-norm", fn () =>
           (expectParsed ("ser-add", "1 + 2*x + O(x^3)", gp "(1 + x + O(x^3)) + (x + O(x^4))");
            expectParsed ("ser-cancel", "x + O(x^3)", gp "(1 + x + O(x^3)) - 1");
            expectParsed ("ser-mul", "1 + 2*x + x^2 + O(x^3)", gp "(1 + x + O(x^3)) * (1 + x + O(x^3))"))),
         ("gen-intmod-gcd-neg", fn () =>
           (expectParsed ("intmod-gcd", "Mod(0, 2)", gp "Mod(3, 6) + Mod(1, 4)");
            expectParsed ("intmod-neg-mod", "Mod(2, 3)", gp "Mod(5, -3)"))),
         ("gen-inf-arith-cmp", fn () =>
           (expectGen ("inf-lt", gi 1, gp "-oo < 0");
            expectGen ("inf-gt", gi 1, gp "oo > 100");
            expectGen ("inf-add", PG.GInf 1, gp "oo + 1");
            expectMathError ("inf-sub-undef", MathError.Domain, fn () => gp "oo - oo"))),
         ("gen-dos-and-divzero", fn () =>
           (expectMathError ("pow-int-budget", MathError.Budget, fn () => gp "2^10000000");
            expectMathError ("pow-frac-budget", MathError.Budget, fn () => gp "(1/2)^10000000");
            expectMathError ("pow-pol-budget", MathError.Budget, fn () => gp "(x + 1)^10000");
            expectMathError ("pow-zero-neg", MathError.DivByZero, fn () => gp "(0/1)^(-1)");
            expectMathError ("intmod-nonunit-div", MathError.DivByZero, fn () => gp "Mod(1, 6) / Mod(2, 6)");
            expectMathError ("pol-zero-div", MathError.DivByZero, fn () => gp "1 / (x - x)");
            expectMathError ("deep-nesting", MathError.Domain, fn () => PG.parseGen (c, deepParens));
            expectMathError ("huge-index", MathError.Domain, fn () => gp "[1, 2][9999999999999999999999]")))]
    end

  fun testAuditConversionsAndOperators () =
    let
      val c53 = PG.withBitPrec (ctx0, 53)
    in
      runAllChecks
        [("conv-round-half-up", fn () =>
           (expectGen ("round-neg-half", gi 0, PP.round ctx0 [gq (~1, 2)]);
            expectGen ("round-neg-3half", gi ~1, PP.round ctx0 [gq (~3, 2)]);
            expectGen ("round-pos-half", gi 1, PP.round ctx0 [gq (1, 2)]);
            expectGen ("round-pos-3half", gi 2, PP.round ctx0 [gq (3, 2)]);
            expectGen ("round-real-neg-half", gi 0, PP.round c53 [PG.parseGen (c53, "-0.5")]);
            expectGen ("round-real-neg-3half", gi ~1, PP.round c53 [PG.parseGen (c53, "-1.5")]);
            expectParsed ("round-vec", "[1, 0]", PP.round ctx0 [gv [gq (1, 2), gq (~1, 2)]]))),
         ("conv-floor-ceil-trunc", fn () =>
           (expectParsed ("floor-vec", "[1, -2]", PP.floor ctx0 [gv [gq (3, 2), gq (~3, 2)]]);
            expectParsed ("ceil-vec", "[2, -1]", PP.ceil ctx0 [gv [gq (3, 2), gq (~3, 2)]]);
            expectParsed ("trunc-rfrac", "x + 1", PP.truncate ctx0 [gp "(x^2 + 1)/(x - 1)"]))),
         ("conv-exponent-edges", fn () =>
           (expectGen ("exp-0", PG.GInf ~1, PP.exponent ctx0 [gi 0]);
            expectGen ("exp-quarter", gi ~2, PP.exponent ctx0 [gq (1, 4)]);
            expectGen ("exp-8", gi 3, PP.exponent ctx0 [gi 8]);
            expectGen ("exp-complex", gi 2, PP.exponent ctx0 [gp "3 + 4*I"]))),
         ("conv-mmod-padic", fn () =>
           expectGen ("mmod-padic", gi 625, PP.m_mod ctx0 (gp "5 + O(5^5)"))),
         ("conv-padicprec-serprec", fn () =>
           (expectMathError ("padicprec-mismatch", MathError.RingMismatch,
              fn () => PP.padicprec ctx0 [gp "5 + O(5^5)", gi 7]);
            expectGen ("serprec-other-var", PG.GInf 1, PP.serprec ctx0 [gp "1 + O(x^3)", gs "y"]);
            expectGen ("serprec-same-var", gi 3, PP.serprec ctx0 [gp "1 + O(x^3)", gs "x"]))),
         ("conv-valuation-poly", fn () =>
           expectGen ("val-poly", gi 2, PP.valuation ctx0 [gp "x^3 + x^2", gp "x"])),
         ("conv-denom-vec", fn () =>
           expectGen ("denom-vec", gi 6, PP.denominator ctx0 [gv [gq (1, 2), gq (1, 3)]])),
         ("conv-mod-intmod", fn () =>
           (expectParsed ("mod-intmod-div", "Mod(5, 6)", PP.Mod ctx0 [gp "Mod(5, 12)", gi 6]);
            expectParsed ("mod-intmod-gcd", "Mod(1, 4)", PP.Mod ctx0 [gp "Mod(5, 12)", gi 8]))),
         ("conv-hamming-vecsmall", fn () =>
           expectGen ("hamming-vecsmall", gi 2, PP.hammingweight ctx0 [gvs [0, 3, 0, ~5]])),
         ("conv-binomial-rat", fn () =>
           (expectGen ("binom-half-3", gq (1, 16), PP.binomial ctx0 [gq (1, 2), gi 3]);
            expectGen ("binom-neg3-2", gi 6, PP.binomial ctx0 [gi ~3, gi 2]))),
         ("op-gcd-lcm-extended", fn () =>
           (expectGen ("gcd-1arg", gi 1, PP.gcd ctx0 [gv [gi 6, gi 10, gi 15]]);
            expectGen ("gcd-empty", gi 0, PP.gcd ctx0 [gv []]);
            expectGen ("gcd-int-pol", gi 2, PP.gcd ctx0 [gi 6, gp "2*x + 4"]);
            expectGen ("gcd-diff-vars", gi 1, PP.gcd ctx0 [gp "x^2 - 1", gp "y - 1"]);
            expectParsed ("gcd-modpol", "Mod(1, 5)*x + Mod(4, 5)",
              PP.gcd ctx0 [gp "Mod(1, 5)*x^2 - 1", gp "Mod(1, 5)*x - 1"]);
            expectGen ("lcm-1arg", gi 60, PP.lcm ctx0 [gv [gi 4, gi 6, gi 10]]);
            expectGen ("lcm-empty", gi 1, PP.lcm ctx0 [gv []]);
            expectGen ("lcm-frac", gi 4, PP.lcm ctx0 [gq (2, 3), gq (4, 5)]);
            expectParsed ("lcm-int-pol", "6*x + 12", PP.lcm ctx0 [gi 6, gp "2*x + 4"]))),
         ("op-chinese-polmod", fn () =>
           expectParsed ("chinese-polmod", "Mod(x, x^2 - 3*x + 2)",
             PP.chinese ctx0 [gp "Mod(1, x - 1)", gp "Mod(2, x - 2)"])),
         ("op-cmp-vs-lex", fn () =>
           (expectGen ("cmp-len-first", gi 1, PP.cmp ctx0 [gv [gi 1, gi 2, gi 3], gv [gi 2]]);
            expectGen ("lex-elem-first", gi ~1, PP.lex ctx0 [gv [gi 1, gi 2, gi 3], gv [gi 2]]))),
         ("op-content-containers", fn () =>
           (expectGen ("content-empty", gi 0, PP.content ctx0 [gv []]);
            expectGen ("content-col", gi 2, PP.content ctx0 [gc [gi 2, gi 4]]);
            expectGen ("content-mat", gi 2, PP.content ctx0 [gp "[2, 4; 6, 8]"]))),
         ("op-contfracpnqn-gp", fn () =>
           (expectParsed ("pnqn-default", "[17, 7; 12, 5]", PP.contfracpnqn ctx0 [gv [gi 1, gi 2, gi 2, gi 2]]);
            expectParsed ("pnqn-n0", "[1; 1]", PP.contfracpnqn ctx0 [gv [gi 1, gi 2, gi 2, gi 2], gi 0]);
            expectParsed ("pnqn-n2", "[1, 3, 7; 1, 2, 5]", PP.contfracpnqn ctx0 [gv [gi 1, gi 2, gi 2, gi 2], gi 2]);
            expectParsed ("pnqn-empty", "[1, 0; 0, 1]", PP.contfracpnqn ctx0 [gv []]);
            expectMathError ("contfrac-neg-nmax", MathError.Domain, fn () => PP.contfrac ctx0 [gq (7, 5), gi ~1]))),
         ("op-shift-shiftmul-gp", fn () =>
           (expectParsed ("shift-pol-pos", "4*x + 4", PP.shift ctx0 [gp "x + 1", gi 2]);
            expectParsed ("shift-pol-neg", "3/2*x + 5/2", PP.shift ctx0 [gp "3*x + 5", gi ~1]);
            expectGen ("shift-neg-int", gi ~2, PP.shift ctx0 [gi ~5, gi ~1]);
            expectGen ("shiftmul-neg", gq (5, 4), PP.shiftmul ctx0 [gi 5, gi ~2]);
            expectMathError ("shift-budget", MathError.Budget, fn () => PP.shift ctx0 [gi 1, gi 10000000]))),
         ("op-vecmax-vecmin-mat", fn () =>
           (expectGen ("vecmax-mat", gi 9, PP.vecmax ctx0 [gp "[1, 9; 3, 2]"]);
            expectGen ("vecmin-mat", gi 1, PP.vecmin ctx0 [gp "[1, 9; 3, 2]"])))]
    end

  fun testAuditNTPolyAndLinearAlgebra () =
    let
      val c53 = PG.withBitPrec (ctx0, 53)
      val f9Gen = PP.ffgen ctx0 [gp "Mod(1, 3)*x^2 + Mod(1, 3)"]
      val f9Frob = PP.fffrobenius ctx0 [f9Gen, gi 1]
      val frobMap = gv [f9Gen, f9Frob]
      val invFrob = PP.ffinvmap ctx0 [frobMap]
      val iterCnt = ref 0
    in
      runAllChecks
        [("nt-factorint-flag", fn () =>
           expectParsed ("factorint-flag-1", "[2, 2; 3, 1; 5, 1]", PP.factorint ctx0 [gi 60, gi 1])),
         ("nt-factor-pol-gp", fn () =>
           (expectParsed ("factor-neg6", "[x - 1, 1; x + 1, 1]", PP.factor ctx0 [gp "-6*x^2 + 6"]);
            expectParsed ("factor-rat-clear", "[2*x - 1, 1; 2*x + 1, 1]", PP.factor ctx0 [gp "3*x^2 - 3/4"]);
            expectGen ("factor-pol-zero", gm [[gpol ("x", []), gi 1]], PP.factor ctx0 [PP.Pol ctx0 [gi 0]]))),
         ("nt-factorback-neg", fn () =>
           (expectGen ("factorback-frac", gq (9, 2), PP.factorback ctx0 [gv [gi 2, gi 3], gv [gi ~1, gi 2]]);
            expectParsed ("factorback-rfrac", "1/x", PP.factorback ctx0 [gm [[gp "x", gi ~1]]]))),
         ("nt-factormod-flag1", fn () =>
           expectParsed ("factormod-flag1", "[1, 1; 1, 1; 1, 1; 1, 1]", PP.factormod ctx0 [gp "x^4 - 1", gi 5, gi 1])),
         ("nt-factormod-intmod-coeffs", fn () =>
           expectParsed ("polrootsmod-intmod", "[Mod(2, 5), Mod(3, 5)]~",
             PP.polrootsmod ctx0 [gp "Mod(1, 5)*x^2 + Mod(1, 5)", gi 5])),
         ("nt-ffnbirred-fl1", fn () =>
           expectGen ("ffnbirred-fl1", gi 5, PP.ffnbirred ctx0 [gi 2, gi 3, gi 1])),
         ("nt-ffinvmap-ffmaprel", fn () =>
           (expectGen ("ffinvmap-frob-a", f9Gen, PP.ffmap ctx0 [invFrob, f9Frob]);
            expectGen ("ffinvmap-frob-inv", f9Frob, PP.ffmap ctx0 [invFrob, f9Gen]);
            expectGen ("ffmaprel-frob", gpol ("t", [f9Frob, PP.ffmap ctx0 [frobMap, PP.sqr ctx0 [f9Gen]]]),
              PP.ffmaprel ctx0 [frobMap, gpol ("t", [f9Gen, PP.sqr ctx0 [f9Gen]])]))),
         ("nt-ispower-gp", fn () =>
           (expectGen ("ispower-8-3", gi 1, PP.ispower ctx0 [gi 8, gi 3]);
            expectGen ("ispower-8-2", gi 0, PP.ispower ctx0 [gi 8, gi 2]);
            expectGen ("ispower-4-9", gi 2, PP.ispower ctx0 [gq (4, 9)]);
            expectGen ("ispower-neg1-8", gi 3, PP.ispower ctx0 [gq (~1, 8)]);
            expectGen ("ispower-neg1-4", gi 0, PP.ispower ctx0 [gq (~1, 4)]);
            expectGen ("ispower-1-8-3", gi 1, PP.ispower ctx0 [gq (1, 8), gi 3]);
            expectMathError ("ispower-k0", MathError.Domain, fn () => PP.ispower ctx0 [gi 5, gi 0]))),
         ("iter-neginf-empty", fn () =>
           (iterCnt := 0;
            PP.forprime ctx0 [gi 2, PG.GInf ~1] (fn _ => iterCnt := !iterCnt + 1);
            PP.forcomposite ctx0 [gi 4, PG.GInf ~1] (fn _ => iterCnt := !iterCnt + 1);
            Expect.eq Int.toString ("neginf-iters", 0, fn () => !iterCnt))),
         ("zn-znchar-kronecker", fn () =>
           let
             fun checkDisc d =
               let val ch = PP.znchar ctx0 [gi d]
               in expectGen ("znchar-kron-" ^ Int.toString d, gi d, PP.znchartokronecker ctx0 [ch]) end
           in
             checkDisc ~4; checkDisc 5; checkDisc ~3; checkDisc 8;
             expectMathError ("znchar-bad-disc", MathError.Domain, fn () => PP.znchar ctx0 [gi 2]);
             expectGen ("chareval-noncoprime-zvec", gi 0,
               PP.chareval ctx0 [PP.znstar ctx0 [gi 15], gv [gi 1, gi 0], gi 3, gv [gi 1, gi ~1]])
           end),
         ("poly-var-ops", fn () =>
           (expectGen ("O-x3-val", gi 3, PP.valuation ctx0 [PP.O ctx0 [gp "x^3"]]);
            expectGen ("deriv-other-var", gi 0, PP.deriv ctx0 [gp "x^2 + 3*x", gs "y"]);
            expectGen ("subst-other-var", gp "x^2 + 1", PP.subst ctx0 [gp "x^2 + 1", gs "y", gi 5]);
            expectParsed ("substpol-int", "y^2 + y + 1", PP.substpol ctx0 [gp "x^4 + x^2 + 1", gp "x^2", gp "y"]);
            expectParsed ("substpol-rat", "1/2*y^2 + 1/3*y + 1", PP.substpol ctx0 [gp "1/2*x^4 + 1/3*x^2 + 1", gp "x^2", gp "y"]);
            expectGen ("poldeg-rfrac", gi 1, PP.poldegree ctx0 [gp "(x^2 + 1)/(x - 1)"]);
            expectGen ("polcoef-other-0", gp "x^2 + 3*x", PP.polcoef ctx0 [gp "x^2 + 3*x", gi 0, gs "y"]);
            expectGen ("polcoef-other-1", gi 0, PP.polcoef ctx0 [gp "x^2 + 3*x", gi 1, gs "y"]))),
         ("poly-rat-ops", fn () =>
           (expectParsed ("polrecip-rat", "5*x^2 + 3*x + 1/2", PP.polrecip ctx0 [gp "1/2*x^2 + 3*x + 5"]);
            expectParsed ("poltomonic-rat", "x^2 + 3*x + 2", PP.poltomonic ctx0 [gp "1/2*x^2 + 3/4*x + 1/4"]);
            expectParsed ("polgraeffe-rat", "1/4*x^2 - 8*x + 1", PP.polgraeffe ctx0 [gp "1/2*x^2 + 3*x + 1"]);
            expectParsed ("polsym-nonmonic", "[2, 3/2, 5/4, 9/8]~", PP.polsym ctx0 [gp "2*x^2 - 3*x + 1", gi 3]))),
         ("poly-roots-inf-and-ff", fn () =>
           (expectGen ("polrootsreal-neginf-len", gi 1,
              PP.length c53 [PP.polrootsreal c53 [gp "x^2 - 2", gv [PG.GInf ~1, gi 1]]]);
            expectGen ("polsturm-neginf", gi 1, PP.polsturm ctx0 [gp "x^2 - 2", gv [PG.GInf ~1, gi 1]]);
            expectGen ("polsturm-posinf", gi 1, PP.polsturm ctx0 [gp "x^2 - 2", gi 0, PG.GInf 1]);
            Expect.eq (fn s => s) ("polrootspadic-type", "t_COL",
              fn () => PG.typeName (PP.polrootspadic ctx0 [gp "x^2 + 1", gi 5, gi 4]));
            expectGen ("polrootsff-3arg-len", gi 2,
              PP.length ctx0 [PP.polrootsff ctx0 [gp "x^2 + 1", gi 3, gp "y^2 + 1"]]))),
         ("la-companion-adjoint-multodiag", fn () =>
           (expectParsed ("matcompanion-nonmonic", "[0, -1/2; 1, -3/2]", PP.matcompanion ctx0 [gp "2*x^2 + 3*x + 1"]);
            expectParsed ("matmultodiag-mat", "[7, 0; 0, 22]",
              PP.matmultodiagonal ctx0 [gp "[1, 2; 3, 4]", gp "[1, 2; 3, 4]"]);
            expectParsed ("matadjoint-rat", "[2, -1; 0, 1/2]", PP.matadjoint ctx0 [gp "[1/2, 1; 0, 2]"]);
            expectParsed ("matadjoint-fl1", "[4, -2; -3, 1]", PP.matadjoint ctx0 [gp "[1, 2; 3, 4]", gi 1]))),
         ("la-snf-frobenius-invimg", fn () =>
           let
             val rectM = gp "[2, 0, 0; 0, 6, 0]"
             val snf1 = PP.matsnf ctx0 [rectM, gi 1]
             val dMat = case snf1 of PG.GVec v => Vector.sub (v, 2) | _ => gi 0
             val frob2 = PP.matfrobenius ctx0 [gp "[0, 1; 2, 3]", gi 2]
             val frobF = case frob2 of PG.GVec v => Vector.sub (v, 0) | _ => gi 0
             val frobP = case frob2 of PG.GVec v => Vector.sub (v, 1) | _ => gi 0
             val gAsym = gp "[2, 1; 1, 6]"
             val pScr = gp "[1, 2; 0, 1]"
             val gScram = PP.qfeval ctx0 [gAsym, pScr]
             val autAsym = PP.qfauto ctx0 [gAsym]
             val autGens = case autAsym of PG.GVec v => Vector.sub (v, 1) | _ => gv []
             val autGenList = case autGens of PG.GVec v => Vector.foldr op :: [] v | _ => []
             val isoU = PP.qfisom ctx0 [gAsym, gScram]
             val orbsAsym = PP.qforbits ctx0 [autAsym, gv [gc [gi 0, gi 1], gc [gi 1, gi ~1], gc [gi 0, gi ~1], gc [gi ~1, gi 1]]]
           in
             expectParsed ("ffinit-5-1", "Mod(1, 5)*x", PP.ffinit ctx0 [gi 5, gi 1]);
             expectParsed ("mathnfmod-gp", "[4, 2; 0, 2]", PP.mathnfmod ctx0 [gp "[2, 4; 6, 8]", gi 8]);
             expectParsed ("mathnfmodid-gp", "[2, 1; 0, 3]", PP.mathnfmodid ctx0 [gp "[2, 1; 0, 3]", gi 6]);
             expectParsed ("matsnf-fl4", "[6]", PP.matsnf ctx0 [gp "[1, 0; 0, 6]", gi 4]);
             expectParsed ("matsnf-sing", "[0, 1]", PP.matsnf ctx0 [gp "[2, 4; 1, 2]"]);
             expectParsed ("matsnf-rect-d-size", "[2, 3]", PP.matsize ctx0 [dMat]);
             expectParsed ("matsnf-rect-d-val", "[0, 6, 0; 0, 0, 2]", dMat);
             expectGen ("snfrank-desc-r2", gi 2, PP.snfrank ctx0 [gv [gi 6, gi 2, gi 1], gi 2]);
             expectParsed ("matimage-col", "[1; 2]", PP.matimage ctx0 [gp "[1, 2, 3; 2, 4, 6]"]);
             expectGen ("matimagecompl-col", gvs [2, 3], PP.matimagecompl ctx0 [gp "[1, 2, 3; 2, 4, 6]"]);
             expectParsed ("matintersect-col-size", "[3, 1]",
               PP.matsize ctx0 [PP.matintersect ctx0 [gp "[1, 0; 0, 1; 0, 0]", gp "[0, 0; 1, 0; 0, 1]"]]);
             expectParsed ("matsupplement-col", "[1, 0, 0; 0, 1, 0; 0, 0, 1]",
               PP.matsupplement ctx0 [gp "[1; 0; 0]"]);
             expectParsed ("matfrobenius-fl0", "[0, 2; 1, 3]", PP.matfrobenius ctx0 [gp "[0, 1; 2, 3]", gi 0]);
             expectParsed ("matfrobenius-fl1", "[x^2 - 3*x - 2]", PP.matfrobenius ctx0 [gp "[0, 1; 2, 3]", gi 1]);
             expectGen ("matfrobenius-fl2-len", gi 2, PP.length ctx0 [frob2]);
             expectParsed ("matfrobenius-fl2-F", "[0, 2; 1, 3]", frobF);
             expectParsed ("matfrobenius-fl2-P", "[1, 0; 0, 1/2]", frobP);
             expectParsed ("matrixqz-0", "[1, 0; 0, 1]", PP.matrixqz ctx0 [gp "[2, 4; 6, 8]", gi 0]);
             expectParsed ("matkermod-rect", "[4, 3; 1, 0; 0, 1]", PP.matkermod ctx0 [gp "[2, 4, 6; 1, 2, 3]", gi 6]);
             expectParsed ("matimagemod-rect", "[2; 1]", PP.matimagemod ctx0 [gp "[2, 4, 6; 1, 2, 3]", gi 6]);
             expectParsed ("matmodhnf-rect", "[2; 1]", PP.matmodhnf ctx0 [gp "[2, 4, 6; 1, 2, 3]", gi 6]);
             expectParsed ("matsolvemod-all", "[[1, 1]~, [3, 2; 0, 2]]",
               PP.matsolvemod ctx0 [gp "[2, 1; 0, 3]", gc [gi 6, gi 6], gc [gi 3, gi 3], gi 1]);
             expectParsed ("qflll-col-red", "[1, 0; 0, 1]",
               PP.qfeval ctx0 [gp "[1, 100; 100, 10001]", PP.qflll ctx0 [gp "[1, 100; 0, 1]"]]);
             expectParsed ("qflllgram-red", "[1, 0; 0, 1]",
               PP.qfeval ctx0 [gp "[10001, 100; 100, 1]", PP.qflllgram ctx0 [gp "[10001, 100; 100, 1]"]]);
             Expect.that ("qfauto-col-congruence",
               List.all (fn u => PG.equal (PP.qfeval ctx0 [gAsym, u], gAsym)) autGenList);
             expectGen ("qfisom-col-congruence", gScram, PP.qfeval ctx0 [gAsym, isoU]);
             expectGen ("qforbits-left-action", gi 1, PP.length ctx0 [orbsAsym]);
             Expect.eq (fn s => s) ("matinvimg-mat-empty-type", "t_MAT",
               fn () => PG.typeName (PP.matinverseimage ctx0 [gp "[1, 0; 0, 0]", gp "[0, 1; 1, 0]"]))
           end),
         ("la-powers-qfnorm-bounds", fn () =>
           (expectParsed ("powers-mat-0", "[1, 0; 0, 1]",
              case PP.powers ctx0 [gp "[1, 1; 0, 1]", gi 3] of PG.GVec v => Vector.sub (v, 0) | _ => gi 0);
            expectParsed ("powers-3arg", "[5, 10, 20, 40]", PP.powers ctx0 [gi 2, gi 3, gi 5]);
            expectGen ("qfnorm-2arg", gi 14, PP.qfnorm ctx0 [gc [gi 1, gi 2], gp "[2, 0; 0, 3]"]);
            expectGen ("qfnorm-1arg", gi 5, PP.qfnorm ctx0 [gc [gi 1, gi 2]]);
            expectMathError ("trace-nonsquare", MathError.DimensionMismatch, fn () => PP.trace ctx0 [gp "[1, 2, 3; 4, 5, 6]"]);
            expectMathError ("matrix-neg", MathError.Budget, fn () => PP.matrix ctx0 [gi ~1, gi 2]))),
         ("vec-sort-search-extract-concat", fn () =>
           (expectGen ("vecsort-fl1", gvs [2, 4, 3, 1], PP.vecsort ctx0 [gv [gi 3, gi 1, gi 2, gi 1], gi 0, gi 1]);
            expectParsed ("vecsort-fl4", "[3, 2, 1, 1]", PP.vecsort ctx0 [gv [gi 3, gi 1, gi 2, gi 1], gi 0, gi 4]);
            expectParsed ("vecsort-fl8", "[1, 2, 3]", PP.vecsort ctx0 [gv [gi 3, gi 1, gi 2, gi 1], gi 0, gi 8]);
            expectParsed ("vecsort-fl12", "[3, 2, 1]", PP.vecsort ctx0 [gv [gi 3, gi 1, gi 2, gi 1], gi 0, gi 12]);
            expectGen ("vecsearch-key", gi 2, PP.vecsearch ctx0 [gp "[[1, 9], [2, 5], [3, 1]]", gp "[2, 99]", gi 1]);
            expectParsed ("vecextract-range", "[20, 30]", PP.vecextract ctx0 [gv [gi 10, gi 20, gi 30, gi 40], gs "2..3"]);
            expectParsed ("vecextract-rev", "[30, 20, 10]", PP.vecextract ctx0 [gv [gi 10, gi 20, gi 30, gi 40], gs "3..1"]);
            expectParsed ("vecextract-neg", "[10, 20, 30]", PP.vecextract ctx0 [gv [gi 10, gi 20, gi 30, gi 40], gs "..-2"]);
            expectGen ("vecextract-vs", gvs [20, 40], PP.vecextract ctx0 [gvs [10, 20, 30, 40], gv [gi 2, gi 4]]);
            expectParsed ("vecextract-mat-2arg", "[2, 3; 5, 6]", PP.vecextract ctx0 [gp "[1, 2, 3; 4, 5, 6]", gs "2..3"]);
            expectMathError ("vecextract-neg-mask", MathError.Domain, fn () => PP.vecextract ctx0 [gv [gi 1, gi 2], gi ~1]);
            expectMathError ("vecextract-oob", MathError.Domain, fn () => PP.vecextract ctx0 [gv [gi 1, gi 2], gv [gi 5]]);
            expectParsed ("concat-mat-col", "[1, 2, 5; 3, 4, 6]", PP.concat ctx0 [gp "[1, 2; 3, 4]", gc [gi 5, gi 6]]);
            expectGen ("concat-str-list", gs "abc", PP.concat ctx0 [gv [gs "a", gs "b", gs "c"]])))]
    end

  fun testAuditTranscendentalsAndSums () =
    let
      val c = PG.withBitPrec (ctx0, 53)
      val half = gq (1, 2)
    in
      runAllChecks
        [("tr-ellK-modulus", fn () =>
           expectRealNear (c, "ellK(0.5)", PG.parseGen (c, "1.68575035481259604"), PP.ellK c [half], "1e-10")),
         ("tr-ellE-modulus", fn () =>
           expectRealNear (c, "ellE(0.5)", PG.parseGen (c, "1.46746220933942716"), PP.ellE c [half], "1e-10")),
         ("tr-theta-z-not-piz", fn () =>
           (expectRealNear (c, "theta(0.1,0.5)", PG.parseGen (c, "0.52798360545644741"),
              PP.theta c [gq (1, 10), half], "1e-10");
            expectGen ("theta-q0", PG.GReal RealBall.zero, PP.theta c [gi 0, half]))),
         ("tr-eta-flags", fn () =>
           (expectRealNear (c, "eta(I,0)", PG.parseGen (c, "0.99812906992595851"), PP.eta c [PG.GComplex ComplexBall.i], "1e-10");
            expectRealNear (c, "eta(I,1)", PG.parseGen (c, "0.76822542232605666"), PP.eta c [PG.GComplex ComplexBall.i, gi 1], "1e-10"))),
         ("tr-lerchzeta-arg-order", fn () =>
           (expectRealNear (c, "lerchzeta(2,0.5,1)", PG.parseGen (c, "4.93480220054467931"),
              PP.lerchzeta c [gi 2, half, gi 1], "1e-10");
            expectRealNear (c, "lerchzeta(2,1,0.5)", PG.parseGen (c, "0.82246703342411322"),
              PP.lerchzeta c [gi 2, gi 1, half], "1e-10"))),
         ("tr-sumeulerrat-prodeulerrat", fn () =>
           (expectRealNear (c, "sumeulerrat(1/x,2)", PG.parseGen (c, "0.4522474200410655"),
              PP.sumeulerrat c [gp "1/x", gi 2], "1e-8");
            expectRealNear (c, "sumeulerrat(1/x,2,3)", PG.parseGen (c, "0.2022474200410655"),
              PP.sumeulerrat c [gp "1/x", gi 2, gi 3], "1e-8");
            expectRealNear (c, "prodeulerrat(1-1/x,2)", PG.parseGen (c, "0.6079271018540266"),
              PP.prodeulerrat c [gp "1 - 1/x", gi 2], "1e-8");
            expectRealNear (c, "prodeulerrat(1-1/x,2,3)", PG.parseGen (c, "0.8105694691387022"),
              PP.prodeulerrat c [gp "1 - 1/x", gi 2, gi 3], "1e-8"))),
         ("tr-zetahurwitz-der1", fn () =>
           expectRealNear (c, "zetahurwitz(2,1,1)", PG.parseGen (c, "-0.93754825431584376"),
              PP.zetahurwitz c [gi 2, gi 1, gi 1], "1e-7")),
         ("tr-polylogmult-1arg", fn () =>
           expectRealNear (c, "polylogmult([2,1])", PG.parseGen (c, "1.20205690315959429"),
              PP.polylogmult c [gv [gi 2, gi 1]], "1e-9")),
         ("tr-rootsof1-col", fn () =>
           let val r4 = PP.rootsof1 c [gi 4]
           in
             Expect.eq (fn s => s) ("rootsof1-type", "t_COL", fn () => PG.typeName r4);
             expectGen ("rootsof1-len", gi 4, PP.length c [r4]);
             expectMathError ("rootsof1-zero", MathError.Domain, fn () => PP.rootsof1 c [gi 0])
           end),
         ("sum-sumdivmult-1arg", fn () =>
           expectGen ("sumdivmult-12", gi 28, PP.sumdivmult ctx0 [gi 12, mkClosure1 ("id", fn (_, d) => d)])),
         ("tr-sqr-sqrt-sqrtn-abs", fn () =>
           (expectParsed ("sqr-pol", "x^2 + 2*x + 1", PP.sqr ctx0 [gp "x + 1"]);
            expectParsed ("sqr-intmod", "Mod(4, 5)", PP.sqr ctx0 [gp "Mod(3, 5)"]);
            expectGen ("sqrt-ser-c1", gq (1, 2), PP.polcoef ctx0 [PP.sqrt ctx0 [gp "1 + x + O(x^4)"], gi 1]);
            expectGen ("sqrt-ser-c2", gq (~1, 8), PP.polcoef ctx0 [PP.sqrt ctx0 [gp "1 + x + O(x^4)"], gi 2]);
            expectMathError ("sqrtn-0", MathError.Domain, fn () => PP.sqrtn ctx0 [gi 8, gi 0]);
            expectGen ("abs-neginf", PG.GInf 1, PP.abs ctx0 [PG.GInf ~1]))),
         ("sum-budget-and-lfun-disc", fn () =>
           (expectMathError ("sum-budget", MathError.Budget,
              fn () => PP.sum ctx0 [gi 1, PG.GInt (IntInf.* (z 100000, z 100000)), mkClosure1 ("id", fn (_, k) => k)]);
            expectMathError ("lfun-bad-disc", MathError.Domain, fn () => PP.lfuncreate c [gi 2])))]
    end

  val tests =
    Test.describe "compat/pari/pari_core"
      [Test.it "pari-gen-context" testPariGenContext,
       Test.it "pari-gen-types-roundtrip" testPariGenTypesAndRoundTrip,
       Test.it "pari-gen-exprs-extractors" testPariGenExprsAndExtractors,
       Test.it "pari-part1-combinatorics" testCombinatorics,
       Test.it "pari-part1-number-theory" testNumberTheory,
       Test.it "pari-part1-znstar" testZnStar,
       Test.it "pari-part1-qfb" testQfb,
       Test.it "pari-part1-conversions-operators" testConversionsAndOperators,
       Test.it "pari-part1-iterators" testIterators,
       Test.it "pari-part1-poly-series-rfrac" testPolySeriesAndRFrac,
       Test.it "pari-part1-padics" testPadics,
       Test.it "pari-part1-linear-algebra" testLinearAlgebra,
       Test.it "pari-part1-transcendentals" testTranscendentals,
       Test.it "pari-part1-sums" testSums,
       Test.it "pari-part1-sumnum" testSumNum,
       Test.it "pari-part1-lseries" testLSeries,
       Test.it "pari-part1-prodinf" testProdInf,
       Test.it "audit-pari-gen-regressions" testAuditPariGenRegressions,
       Test.it "audit-conversions-operators" testAuditConversionsAndOperators,
       Test.it "audit-nt-poly-linalg" testAuditNTPolyAndLinearAlgebra,
       Test.it "audit-transcendentals-sums" testAuditTranscendentalsAndSums]
end

structure PariCoreTestMain =
  Main (struct val name = "compat/pari/pari_core" val tests = PariCoreTest.tests end)
val () = PariCoreTestMain.main ()
