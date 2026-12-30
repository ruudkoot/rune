(* libraries: test/unit rational random math/algebra math/realinf math/nt math/poly math/padic math/linalg math/ncalg compat/pari *)
(* Unit tests for PariRepl: print_options, setPrintOptions/getPrintOptions,
   depth truncation, and PariGen.t REPL formatting. *)
structure PariReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testPariRepl () =
    let
      val saved = PariRepl.getPrintOptions ()
      val gFrac = PariGen.GFrac (Rational.make (IntInf.fromInt 3, IntInf.fromInt 7))
      val gPol = PariGen.GPol ("x", Vector.fromList [PariGen.GInt (IntInf.fromInt 1), PariGen.GInt (IntInf.fromInt 2)])
      val gVec = PariGen.GVec (Vector.tabulate (40, fn i => PariGen.GInt (IntInf.fromInt i)))
    in
      Expect.that ("default-bitPrec", #bitPrec PariRepl.defaultOptions = 128);
      Expect.eq (fn s => s) ("depth-0", "...", fn () => render (PariRepl.prettyPariGen 0 () gFrac));
      Expect.eq (fn s => s) ("frac", "3/7", fn () => render (PariRepl.prettyPariGen 10 () gFrac));
      Expect.eq (fn s => s) ("pol", "2*x + 1", fn () => render (PariRepl.prettyPariGen 10 () gPol));
      PariRepl.setPrintOptions {bitPrec = 64, seriesPrec = 8, maxChars = 24};
      let
        val s24 = render (PariRepl.prettyPariGen 10 () gVec)
      in
        Expect.that ("summarized-vec-suffix", String.isSuffix "..." s24);
        Expect.that ("summarized-vec-len", String.size s24 <= 24)
      end;
      (* Small maxChars (< 19) must still respect maxChars strictly *)
      PariRepl.setPrintOptions {bitPrec = 64, seriesPrec = 8, maxChars = 10};
      let
        val s10 = render (PariRepl.prettyPariGen 10 () gVec)
      in
        Expect.that ("maxChars-10-suffix", String.isSuffix "..." s10);
        Expect.that ("maxChars-10-len", String.size s10 <= 10)
      end;
      PariRepl.setPrintOptions {bitPrec = 64, seriesPrec = 8, maxChars = 2};
      Expect.eq (fn s => s) ("maxChars-2", "..", fn () => render (PariRepl.prettyPariGen 10 () gVec));
      (* Out-of-budget seriesPrec / bitPrec must clamp cleanly without raising Budget *)
      PariRepl.setPrintOptions {bitPrec = 100000000, seriesPrec = 100000, maxChars = 64};
      Expect.eq (fn s => s) ("clamped-budget-opts", "3/7",
        fn () => render (PariRepl.prettyPariGen 10 () gFrac));
      (* Control character & ANSI escape sanitization (C0, DEL, UTF-8 C1 CSI) *)
      PariRepl.setPrintOptions {bitPrec = 64, seriesPrec = 8, maxChars = 256};
      let
        val gAnsi = PariGen.GStr ("\027[31mred\007\127\194\15532m")
        val sAnsi = render (PariRepl.prettyPariGen 10 () gAnsi)
        val hasRawCtl =
          CharVector.exists (fn ch => Char.ord ch < 32 orelse Char.ord ch = 127) sAnsi
        val gPolAnsi = PariGen.GPol ("\027[2J", Vector.fromList [PariGen.GInt (IntInf.fromInt 1), PariGen.GInt (IntInf.fromInt 2)])
        val sPolAnsi = render (PariRepl.prettyPariGen 10 () gPolAnsi)
        val hasRawPolCtl =
          CharVector.exists (fn ch => Char.ord ch < 32 orelse Char.ord ch = 127) sPolAnsi
      in
        Expect.that ("ansi-sanitized-str", not hasRawCtl);
        Expect.that ("ansi-esc-escaped", String.isSubstring "\\x1b" sAnsi);
        Expect.that ("ansi-c1-escaped", String.isSubstring "\\u009b" sAnsi);
        Expect.that ("ansi-sanitized-pol", not hasRawPolCtl)
      end;
      (* Int.minInt in GVecSmall must not raise Overflow or leak SML tilde *)
      (case Int.minInt of
           SOME m =>
             let
               val sMin = render (PariRepl.prettyPariGen 10 () (PariGen.GVecSmall (Vector.fromList [m, ~1, 0])))
             in
               Expect.that ("vecsmall-minint-no-tilde", not (CharVector.exists (fn ch => ch = #"~") sMin));
               Expect.that ("vecsmall-minint-prefix", String.isPrefix "Vecsmall([-" sMin)
             end
         | NONE => ());
      (* Huge vector with small maxChars must stay bounded and fast *)
      PariRepl.setPrintOptions {bitPrec = 64, seriesPrec = 8, maxChars = 48};
      let
        val huge = PariGen.GVec (Vector.tabulate (50000, fn i => PariGen.GInt (IntInf.fromInt i)))
        val sHuge = render (PariRepl.prettyPariGen 10 () huge)
      in
        Expect.that ("huge-vec-len", String.size sHuge <= 48);
        Expect.that ("huge-vec-suffix", String.isSuffix "..." sHuge)
      end;
      (* Nested depth truncation *)
      let
        fun nest 0 = PariGen.GInt (IntInf.fromInt 7)
          | nest k = PariGen.GVec (Vector.fromList [nest (k - 1)])
        val sNest = render (PariRepl.prettyPariGen 2 () (nest 10))
      in
        Expect.eq (fn s => s) ("nested-depth-2", "[[...]]", fn () => sNest)
      end;
      PariRepl.installPrinters ();
      PariRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "compat/pari/repl"
      [Test.it "pretty-and-options" testPariRepl]
end

structure PariReplTestMain =
  Main (struct val name = "compat/pari/repl" val tests = PariReplTest.tests end)
val () = PariReplTestMain.main ()
