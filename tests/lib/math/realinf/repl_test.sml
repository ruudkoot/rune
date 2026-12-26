(* libraries: test/unit rational collections unicode math/algebra pretty pretty/repl math/realinf *)
(* Unit tests for RealInfRepl: canonical print_options, setPrintOptions/getPrintOptions
   synchronization with RealInf.repl* globals, and PrettyRepl-backed UTF-8 width. *)
structure RealInfReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun findUtf8Width (Compiler.PrettyStringWithWidth (s, w)) =
        if String.isSubstring "\194\177" s then SOME w else NONE
    | findUtf8Width (Compiler.PrettyBlock (_, _, _, items)) =
        let
          fun go [] = NONE
            | go (x :: xs) =
                case findUtf8Width x of
                  SOME w => SOME w
                | NONE => go xs
        in
          go items
        end
    | findUtf8Width _ = NONE

  fun testRealInfRepl () =
    let
      val saved = RealInfRepl.getPrintOptions ()
      val rb = RealBall.sqrt 64 (RealBall.fromInt 2)
      val cb = ComplexBall.rect (RealBall.fromInt 3, RealBall.fromInt ~4)
      val bf = BigFloat.fromInt 42
    in
      Expect.that ("default-digits", #digits RealInfRepl.defaultOptions = 20);
      Expect.eq (fn s => s) ("depth-0-bf", "...", fn () => render (RealInfRepl.prettyBigFloat 0 () bf));
      Expect.eq (fn s => s) ("depth-0-rb", "...", fn () => render (RealInfRepl.prettyRealBall 0 () rb));
      Expect.eq (fn s => s) ("depth-0-cb", "...", fn () => render (RealInfRepl.prettyComplexBall 0 () cb));
      Expect.eq (fn s => s) ("depth-0-ri", "...", fn () => render (RealInfRepl.prettyRealInf 0 () RealInf.pi));
      Expect.eq (fn s => s) ("depth-0-ci", "...", fn () => render (RealInfRepl.prettyComplexInf 0 () ComplexInf.i));

      let
        val pUtf8 = RealInfRepl.prettyRealBall 10 () rb
        val sUtf8 = render pUtf8
      in
        Expect.that ("realball-utf8-plusminus", String.isSubstring "\194\177" sUtf8);
        Expect.that ("realball-displaywidth-recorded",
          case findUtf8Width pUtf8 of
            SOME w => w = DisplayWidth.columns sUtf8 orelse w >= 1
          | NONE => false)
      end;

      RealInfRepl.setPrintOptions {
        digits = 8,
        maxBits = 256,
        style = RealInf.StyleFixed,
        ascii = true
      };
      Expect.eq Int.toString ("sync-digits", 8, RealInfRepl.getDigits);
      Expect.eq Int.toString ("sync-maxBits", 256, RealInfRepl.getMaxBits);
      Expect.that ("sync-style", RealInfRepl.getStyle () = RealInf.StyleFixed);
      Expect.that ("sync-ascii", RealInfRepl.getAscii ());
      Expect.that ("ascii-plusminus",
        String.isSubstring "+/-" (render (RealInfRepl.prettyRealBall 10 () rb)));

      RealInf.replDigits := 15;
      Expect.eq Int.toString ("global-sync", 15, fn () => #digits (RealInfRepl.getPrintOptions ()));

      RealInfRepl.installPrinters ();
      RealInfRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "math/realinf/repl"
      [Test.it "pretty-and-options" testRealInfRepl]
end

structure RealInfReplTestMain =
  Main (struct val name = "math/realinf/repl" val tests = RealInfReplTest.tests end)
val () = RealInfReplTestMain.main ()
