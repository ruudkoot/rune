(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* SvgNum: finite ASCII '-' formatting, -0.0 canonicalization, precision &
   trailing-zero stripping, non-finite rejection, SVG/CSS <number> parsing,
   packed-sign / chained-decimal list and point-list codecs. *)
structure SvgNumTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun containsChar (c : char, s : string) : bool =
    let
      val n = String.size s
      fun go i = i < n andalso (String.sub (s, i) = c orelse go (i + 1))
    in
      go 0
    end

  fun raisesNumErr (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle SvgNum.SvgNumberError _ => true

  fun formattingBasics () =
    let
      val nan = 0.0 / 0.0
    in
      check ("defaultPrecision = 6", SvgNum.defaultPrecision = 6);
      check ("format zero", SvgNum.format 0.0 = "0");
      check ("format neg zero", SvgNum.format (~0.0) = "0");
      check ("format positive int real", SvgNum.format 42.0 = "42");
      check ("format negative int real", SvgNum.format (~42.0) = "-42");
      check ("format negative decimal", SvgNum.format (~12.5) = "-12.5");
      check ("format trims trailing zeros", SvgNum.format 12.300000000000001 = "12.3");
      check ("format cos(pi/2) noise -> 0", SvgNum.format (Math.cos (Math.pi / 2.0)) = "0");
      check ("format tiny negative -> 0", SvgNum.format (~1.0e~10) = "0");
      check ("format 1e-6", SvgNum.format 1.0e~6 = "0.000001");
      check ("format -1e-5", SvgNum.format (~1.0e~5) = "-0.00001");
      check ("format 0.9999999 rounds to 1", SvgNum.format 0.9999999 = "1");
      check ("formatWith 2 pi", SvgNum.formatWith 2 3.14159 = "3.14");
      check ("formatWith 0 positive", SvgNum.formatWith 0 3.7 = "4");
      check ("formatWith 0 negative", SvgNum.formatWith 0 (~7.6) = "-8");
      check ("formatWith 0 rounds -0.4 to 0", SvgNum.formatWith 0 (~0.4) = "0");
      check ("formatWith 0 preserves 100", SvgNum.formatWith 0 100.0 = "100");
      check ("formatWith 2 rounds -0.001 to 0", SvgNum.formatWith 2 (~0.001) = "0");
      check ("formatWith neg prec clamps to 0", SvgNum.formatWith (~3) 3.7 = "4");
      check ("formatWith huge prec clamps safely", SvgNum.formatWith 50 1.25 = "1.25");
      check ("format NaN raises", raisesNumErr (fn () => SvgNum.format nan));
      check ("format +inf raises", raisesNumErr (fn () => SvgNum.format Real.posInf));
      check ("format -inf raises", raisesNumErr (fn () => SvgNum.format Real.negInf));
      check ("formatWith NaN raises", raisesNumErr (fn () => SvgNum.formatWith 2 nan));
      check ("formatWith +inf raises", raisesNumErr (fn () => SvgNum.formatWith 2 Real.posInf));
      check ("formatWith -inf raises", raisesNumErr (fn () => SvgNum.formatWith 2 Real.negInf))
    end

  fun formattingExtremesAndInts () =
    let
      val bigPos = SvgNum.format 1.5e20
      val bigNeg = SvgNum.format (~1.25e20)
      val exactTen15 = SvgNum.format 1.0e15
      val maxF = SvgNum.format Real.maxFinite
      val negMaxF = SvgNum.format (~Real.maxFinite)
      val minP = SvgNum.format Real.minPos
      val minIntStr = SvgNum.formatInt (valOf Int.minInt)
      val maxIntStr = SvgNum.formatInt (valOf Int.maxInt)
      val samples = [bigPos, bigNeg, exactTen15, maxF, negMaxF, minP, minIntStr, maxIntStr]
    in
      check ("no tilde in any formatted string",
             List.all (fn s => not (containsChar (#"~", s))) samples);
      check ("1.5e20 formatted cleanly", bigPos = "1.5e20");
      check ("-1.25e20 formatted cleanly", bigNeg = "-1.25e20");
      check ("1e15 formatted cleanly", exactTen15 = "1e15");
      check ("maxFinite parses back",
             case SvgNum.parse maxF of
               SOME v => Real.isFinite v andalso Real.abs (v - Real.maxFinite) / Real.maxFinite < 1.0e~5
             | NONE => false);
      check ("-maxFinite starts with '-'", String.size negMaxF > 0 andalso String.sub (negMaxF, 0) = #"-");
      check ("minPos rounds to 0", minP = "0");
      check ("formatInt 0", SvgNum.formatInt 0 = "0");
      check ("formatInt positive", SvgNum.formatInt 12345 = "12345");
      check ("formatInt negative", SvgNum.formatInt (~42) = "-42");
      check ("formatInt minInt starts with '-'",
             String.size minIntStr > 1 andalso String.sub (minIntStr, 0) = #"-")
    end

  fun parsingSingle () =
    let
      fun expectVal (s, expected) =
        case SvgNum.parse s of
          SOME v => check ("parse " ^ s, approx (1.0e~12, v, expected))
        | NONE => check ("parse " ^ s ^ " unexpectedly NONE", false)
      fun expectNone s =
        check ("reject '" ^ s ^ "'", not (isSome (SvgNum.parse s)))
    in
      expectVal ("0", 0.0);
      expectVal ("-0", 0.0);
      expectVal ("+0.0", 0.0);
      expectVal ("42", 42.0);
      expectVal ("-42", ~42.0);
      expectVal ("+3.14", 3.14);
      expectVal (".5", 0.5);
      expectVal ("-.5", ~0.5);
      expectVal ("+.25", 0.25);
      expectVal ("1.", 1.0);
      expectVal ("-1.", ~1.0);
      expectVal ("1.e2", 100.0);
      expectVal ("5.E-1", 0.5);
      expectVal (".5e+2", 50.0);
      expectVal (" \t\n\r\f -3.5e2 \n ", ~350.0);
      expectVal ("1e-400", 0.0);
      expectNone "";
      expectNone "   ";
      expectNone "~1";
      expectNone "~0.5";
      expectNone "1e~2";
      expectNone ".";
      expectNone "+.";
      expectNone "-.";
      expectNone "+";
      expectNone "-";
      expectNone "1e";
      expectNone "1e+";
      expectNone "1e-";
      expectNone "1.2.3";
      expectNone "1..2";
      expectNone "1 2";
      expectNone "1px";
      expectNone "NaN";
      expectNone "nan";
      expectNone "inf";
      expectNone "-inf";
      expectNone "Infinity";
      expectNone "1e309";
      expectNone "-1e309"
    end

  fun parsingListsAndPoints () =
    let
      fun expectList (s, expected) =
        case SvgNum.parseList s of
          NONE => check ("parseList '" ^ s ^ "' unexpectedly NONE", false)
        | SOME xs =>
            check ("parseList '" ^ s ^ "'",
                   List.length xs = List.length expected
                   andalso ListPair.all (fn (a, b) => approx (1.0e~12, a, b)) (xs, expected))
      fun expectListNone s =
        check ("parseList rejects '" ^ s ^ "'", not (isSome (SvgNum.parseList s)))
      fun expectPts (s, expected) =
        case SvgNum.parsePointList s of
          NONE => check ("parsePointList '" ^ s ^ "' unexpectedly NONE", false)
        | SOME pts =>
            check ("parsePointList '" ^ s ^ "'",
                   List.length pts = List.length expected
                   andalso ListPair.all
                     (fn (p, q) => approx (1.0e~12, #x p, #x q) andalso approx (1.0e~12, #y p, #y q))
                     (pts, expected))
      val samplePts = [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.5, ~2.25), Geom2d.pt (~3.0, 4.125)]
      val formatted = SvgNum.formatPointList 6 samplePts
    in
      expectList ("", []);
      expectList ("  \t\n ", []);
      expectList ("10 20 30", [10.0, 20.0, 30.0]);
      expectList ("10,20,30", [10.0, 20.0, 30.0]);
      expectList (" 10 , 20  30 ", [10.0, 20.0, 30.0]);
      expectList ("10-20", [10.0, ~20.0]);
      expectList ("10-20+30", [10.0, ~20.0, 30.0]);
      expectList (".5.3", [0.5, 0.3]);
      expectList ("10-20.5.3", [10.0, ~20.5, 0.3]);
      expectList ("1.2.3.4", [1.2, 0.3, 0.4]);
      expectList ("1e-2-5", [0.01, ~5.0]);
      expectListNone ",10";
      expectListNone "10,";
      expectListNone "10, ";
      expectListNone "10,,20";
      expectListNone "10, ,20";
      expectListNone "10 ~20";
      expectListNone "10 abc";
      expectListNone "1e2e3";
      expectPts ("", []);
      expectPts ("1,2 3,4", [Geom2d.pt (1.0, 2.0), Geom2d.pt (3.0, 4.0)]);
      expectPts ("10-20 .5.3", [Geom2d.pt (10.0, ~20.0), Geom2d.pt (0.5, 0.3)]);
      expectPts ("0,0,10,-5,20,15", [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, ~5.0), Geom2d.pt (20.0, 15.0)]);
      check ("parsePointList rejects odd count 1", not (isSome (SvgNum.parsePointList "10")));
      check ("parsePointList rejects odd count 3", not (isSome (SvgNum.parsePointList "1 2 3")));
      check ("parsePointList rejects packed odd", not (isSome (SvgNum.parsePointList "10-20.5.3")));
      check ("formatPointList empty", SvgNum.formatPointList 2 [] = "");
      check ("formatPointList precision 2",
             SvgNum.formatPointList 2 [Geom2d.pt (1.234, ~0.0), Geom2d.pt (~5.678, 9.0)] = "1.23,0 -5.68,9");
      check ("formatPointList round-trip",
             case SvgNum.parsePointList formatted of
               SOME pts =>
                 List.length pts = List.length samplePts
                 andalso ListPair.all
                   (fn (p, q) => approx (1.0e~9, #x p, #x q) andalso approx (1.0e~9, #y p, #y q))
                   (pts, samplePts)
             | NONE => false);
      check ("formatPointList rejects NaN",
             raisesNumErr (fn () => SvgNum.formatPointList 2 [Geom2d.pt (0.0 / 0.0, 1.0)]))
    end

  val tests =
    Test.describe "svg/num"
      [Test.it "formatting-basics" formattingBasics,
       Test.it "formatting-extremes-and-ints" formattingExtremesAndInts,
       Test.it "parsing-single" parsingSingle,
       Test.it "parsing-lists-and-points" parsingListsAndPoints]
end

structure SvgNumTestsMain = Main (struct val name = "svg/num" val tests = SvgNumTests.tests end)
val () = SvgNumTestsMain.main ()
