(* libraries: test/unit *)
(* CaseFold against the Unicode Character Database files copied to
   tests/lib/unicode:
   - CaseFolding.txt: every code point 0..0x10FFFF for foldCodePoint (C+S)
     and foldCodePointFull (C+F), excluding Turkic T mappings;
   - SpecialCasing.txt + UnicodeData.txt: every scalar value for
     toUpperCodes, toLowerCodes, and toTitleCodes in isolation;
   - Final_Sigma context rules (Cased and Case_Ignorable), word-boundary
     titlecasing, compareCI/equalCI, invalid UTF-8 replacement, and Chr on
     non-scalar inputs in *Codes.
   Run from the top of the tree. *)
structure CaseFoldTest =
struct
  structure CF = CaseFold

  fun hex s = valOf (StringCvt.scanString (Int.scan StringCvt.HEX) s)
  fun u c = "U+" ^ StringCvt.padLeft #"0" 4 (Int.fmt StringCvt.HEX c)
  val top = 0x110000

  fun showVec v =
    "[" ^ String.concatWith ", " (Vector.foldr (fn (c, acc) => u c :: acc) [] v) ^ "]"

  fun eqStr (label, got, want) =
    Expect.eq (fn s => "\"" ^ String.toString s ^ "\"") (label, want, fn () => got)

  fun eqVec (label, got, want) =
    Expect.eq showVec (label, want, fn () => got)

  fun lines file =
    let
      val f = TextIO.openIn ("tests/lib/unicode/" ^ file)
      fun trim s = String.concatWith " " (String.tokens Char.isSpace s)
      fun loop acc =
        case TextIO.inputLine f of
          NONE => rev acc
        | SOME l =>
            let
              val l = case String.fields (fn c => c = #"#") l of b :: _ => trim b | [] => ""
            in
              if l = "" then loop acc
              else loop (map trim (String.fields (fn c => c = #";") l) :: acc)
            end
    in
      loop [] before TextIO.closeIn f
    end

  val simpleFold = Array.tabulate (top, fn c => c)
  val fullFold = Array.tabulate (top, fn c => [c])
  val () =
    List.app
      (fn (cp :: status :: mapping :: _) =>
          let
            val c = hex cp
            val ms = map hex (String.tokens Char.isSpace mapping)
          in
            if status = "C" then
              (Array.update (simpleFold, c, hd ms);
               Array.update (fullFold, c, ms))
            else if status = "S" then
              Array.update (simpleFold, c, hd ms)
            else if status = "F" then
              Array.update (fullFold, c, ms)
            else ()
          end
        | _ => raise Fail "invalid CaseFolding.txt line")
      (lines "CaseFolding.txt")

  val specUpper = Array.tabulate (top, fn c => [c])
  val specLower = Array.tabulate (top, fn c => [c])
  val specTitle = Array.tabulate (top, fn c => [c])
  val () =
    List.app
      (fn (code :: _ :: _ :: f) =>
          let
            val c = hex code
            val up = List.nth (f, 9)
            val lo = List.nth (f, 10)
            val ti = List.nth (f, 11)
            val uVal = if up = "" then c else hex up
            val lVal = if lo = "" then c else hex lo
            val tVal = if ti = "" then uVal else hex ti
          in
            Array.update (specUpper, c, [uVal]);
            Array.update (specLower, c, [lVal]);
            Array.update (specTitle, c, [tVal])
          end
        | _ => raise Fail "invalid UnicodeData.txt line")
      (lines "UnicodeData.txt")
  val () =
    List.app
      (fn (code :: lo :: ti :: up :: cond :: _) =>
          if cond = "" then
            let val c = hex code
            in
              Array.update (specLower, c, map hex (String.tokens Char.isSpace lo));
              Array.update (specTitle, c, map hex (String.tokens Char.isSpace ti));
              Array.update (specUpper, c, map hex (String.tokens Char.isSpace up))
            end
          else ()
        | _ => raise Fail "invalid SpecialCasing.txt line")
      (lines "SpecialCasing.txt")

  fun checkAll (what, ok) () =
    let
      fun go (c, bad) =
        if c >= top orelse length bad >= 10 then rev bad
        else go (c + 1, if ok c then bad else c :: bad)
      val bad = go (0, [])
    in
      List.app (fn c => Expect.that (what ^ ": " ^ u c, false)) bad;
      Expect.that (what ^ ", for every code point", null bad)
    end

  fun checkScalars (what, ok) () =
    let
      fun go (c, bad) =
        if c >= top orelse length bad >= 10 then rev bad
        else if c = 0xD800 then go (0xE000, bad)
        else go (c + 1, if ok c then bad else c :: bad)
      val bad = go (0, [])
    in
      List.app (fn c => Expect.that (what ^ ": " ^ u c, false)) bad;
      Expect.that (what ^ ", for every scalar", null bad)
    end

  fun checkBeyond () =
    let
      val big = case Int.maxInt of SOME m => [m] | NONE => []
      val small = case Int.minInt of SOME m => [m] | NONE => []
      val ns = [~1, ~0x41, 0xD800, 0xDFFF, top, top + 0x41] @ big @ small
    in
      Expect.that ("foldCodePoint identity beyond scalars", List.all (fn n => CF.foldCodePoint n = n) ns);
      Expect.that ("foldCodePointFull singleton beyond scalars", List.all (fn n => CF.foldCodePointFull n = [n]) ns)
    end

  fun checkFinalSigma () =
    let
      val cases =
        [("isolated sigma", "\206\163", "\207\131"),
         ("final sigma", "\206\159\206\163", "\206\191\207\130"),
         ("medial sigma", "\206\159\206\163\206\145", "\206\191\207\131\206\177"),
         ("apostrophe before sigma", "\206\159'\206\163", "\206\191'\207\130"),
         ("combining mark before sigma", "\206\159\204\129\206\163", "\206\191\204\129\207\130"),
         ("apostrophe after final sigma", "\206\159\206\163'", "\206\191\207\130'"),
         ("apostrophes both sides medial", "\206\159'\206\163'\206\145", "\206\191'\207\131'\206\177"),
         ("period after final sigma", "\206\159\206\163.", "\206\191\207\130."),
         ("period before cased medial", "\206\159\206\163.\206\145", "\206\191\207\131.\206\177"),
         ("hyphen breaks before sigma", "\206\159-\206\163", "\206\191-\207\131"),
         ("leading apostrophe before sigma", "'\206\163", "'\207\131"),
         ("initial sigma", "\206\163\206\145", "\207\131\206\177"),
         ("space breaks sigma", "\206\159\206\163 \206\163", "\206\191\207\130 \207\131"),
         ("ypogegrammeni before sigma", "\206\177\205\133\206\163", "\206\177\205\133\207\130"),
         ("ypogegrammeni after sigma", "\206\163\205\133", "\207\131\205\133"),
         (* Cased + Case_Ignorable overlap (U+0345 ypogegrammeni, U+02B0 modifier h):
            Case_Ignorable must be skipped possessively per Unicode 3.13 Table 3-17 *)
         ("alpha + sigma + ypogegrammeni is final sigma",
          "\206\145\206\163\205\133", "\206\177\207\130\205\133"),
         ("ypogegrammeni + sigma alone is regular sigma",
          "\205\133\206\163", "\205\133\207\131"),
         ("alpha + sigma + modifier h is final sigma",
          "\206\145\206\163\202\176", "\206\177\207\130\202\176"),
         ("modifier h + sigma alone is regular sigma",
          "\202\176\206\163", "\202\176\207\131"),
         ("alpha + sigma + ypogegrammeni + alpha is medial sigma",
          "\206\145\206\163\205\133\206\145", "\206\177\207\131\205\133\206\177"),
         ("I dot above", "\196\176", "i\204\135")]
    in
      List.app
        (fn (label, inp, want) =>
           (eqStr (label ^ " (string)", CF.toLowerString inp, want);
            eqVec (label ^ " (codes)",
                   CF.toLowerCodes (Vector.fromList (Utf8.explode inp)),
                   Vector.fromList (Utf8.explode want))))
        cases
    end

  fun checkUpperAndFold () =
    let
      val upperCases =
        [("empty", "", ""),
         ("ascii", "Hello, World! 123", "HELLO, WORLD! 123"),
         ("sharp s", "Fu\195\159", "FUSS"),
         ("capital sharp s", "\225\186\158", "\225\186\158"),
         ("ligature fi", "\239\172\129ne", "FINE"),
         ("ligature ffl", "\239\172\132", "FFL"),
         ("greek upsilon dialytika tonos", "\206\176", "\206\165\204\136\204\129"),
         ("greek alpha psili ypogegrammeni", "\225\190\128", "\225\188\136\206\153"),
         ("greek alpha psili prosgegrammeni", "\225\190\136", "\225\188\136\206\153")]
      val foldCases =
        [("empty", "", ""),
         ("ascii", "Hello, World! 123", "hello, world! 123"),
         ("sharp s", "Fu\195\159", "fuss"),
         ("capital sharp s", "FU\225\186\158", "fuss"),
         ("I dot above", "\196\176", "i\204\135"),
         ("turkic I excluded", "I", "i"),
         ("micro sign", "\194\181", "\206\188"),
         ("sigmas", "\206\163\207\131\207\130", "\207\131\207\131\207\131"),
         ("ligature ffi", "\239\172\131", "ffi")]
    in
      List.app
        (fn (label, inp, want) =>
           (eqStr ("upper " ^ label ^ " (string)", CF.toUpperString inp, want);
            eqVec ("upper " ^ label ^ " (codes)",
                   CF.toUpperCodes (Vector.fromList (Utf8.explode inp)),
                   Vector.fromList (Utf8.explode want))))
        upperCases;
      List.app
        (fn (label, inp, want) =>
           (eqStr ("fold " ^ label ^ " (string)", CF.foldString inp, want);
            eqVec ("fold " ^ label ^ " (codes)",
                   CF.foldCodes (Vector.fromList (Utf8.explode inp)),
                   Vector.fromList (Utf8.explode want))))
        foldCases
    end

  fun checkTitle () =
    let
      val cases =
        [("empty", "", ""),
         ("spaces", "  --  ", "  --  "),
         ("two words", "hello world", "Hello World"),
         ("all caps", "HELLO WORLD", "Hello World"),
         ("apostrophe", "don't stop", "Don't Stop"),
         ("right single quote", "O\226\128\153BRIEN", "O\226\128\153brien"),
         ("hyphen", "foo-bar", "Foo-Bar"),
         ("digits", "123abc", "123Abc"),
         ("a digit within a word", "A1B", "A1b"),
         ("an underscore within a word", "foo_bar", "Foo_bar"),
         ("a number with a point", "x 1.5B", "X 1.5B"),
         ("a digit within a word, not ASCII", "\195\1371B", "\195\1371b"),
         ("a letter of no case within a word", "a\215\144B", "A\215\144b"),
         ("sharp s alone", "\195\159", "Ss"),
         ("sharp s prefix", "\195\159a", "Ssa"),
         ("ligature fi", "\239\172\129le", "File"),
         ("digraph dz", "\199\134a", "\199\133a"),
         ("two digraphs", "\199\132\199\132", "\199\133\199\134"),
         ("greek final sigma", "\206\159\206\163", "\206\159\207\130"),
         ("greek medial sigma", "\206\159\206\163\206\145", "\206\159\207\131\206\177"),
         ("greek apostrophe final sigma", "\206\159'\206\163", "\206\159'\207\130"),
         ("greek apostrophe medial sigma", "\206\159'\206\163'\206\145", "\206\159'\207\131'\206\177"),
         ("greek alpha sigma ypogegrammeni title", "\206\145\206\163\205\133", "\206\145\207\130\205\133"),
         ("modifier h + sigma title is regular sigma", "\202\176\206\163", "\202\176\207\131")]
    in
      List.app
        (fn (label, inp, want) =>
           (eqStr ("title " ^ label ^ " (string)", CF.toTitleString inp, want);
            eqVec ("title " ^ label ^ " (codes)",
                   CF.toTitleCodes (Vector.fromList (Utf8.explode inp)),
                   Vector.fromList (Utf8.explode want))))
        cases
    end

  fun checkCompare () =
    let
      val eqs =
        [("empty", "", ""),
         ("ascii", "Hello", "hELLO"),
         ("sharp s", "Fu\195\159", "FUSS"),
         ("capital sharp s", "Fu\225\186\158", "fuss"),
         ("sigmas", "\206\163", "\207\130"),
         ("I dot above", "\196\176", "i\204\135")]
      val ords =
        [("a < B", "a", "B", LESS),
         ("B > a", "B", "a", GREATER),
         ("prefix", "ab", "ABC", LESS),
         ("longer", "abc", "AB", GREATER),
         ("turkic I <> dotless i", "I", "\196\177", LESS),
         ("invalid utf8 equal", "a\255b", "A\239\191\189B", EQUAL)]
    in
      List.app
        (fn (label, a, b) =>
           (Expect.that ("equalCI " ^ label, CF.equalCI (a, b));
            Expect.that ("compareCI " ^ label, CF.compareCI (a, b) = EQUAL)))
        eqs;
      List.app
        (fn (label, a, b, want) =>
           (Expect.that ("compareCI " ^ label, CF.compareCI (a, b) = want);
            Expect.that ("not equalCI " ^ label, CF.equalCI (a, b) = (want = EQUAL))))
        ords
    end

  fun checkErrorsAndUtf8 () =
    let
      val badUtf8 = [("bare 0xFF", "A\255b", "a\239\191\189b", "A\239\191\189B", "A\239\191\189B"),
                     ("truncated", "a\226\130b", "a\239\191\189b", "A\239\191\189B", "A\239\191\189B"),
                     ("overlong", "\192\128", "\239\191\189\239\191\189", "\239\191\189\239\191\189", "\239\191\189\239\191\189"),
                     ("surrogate bytes", "\237\160\128", "\239\191\189\239\191\189\239\191\189", "\239\191\189\239\191\189\239\191\189", "\239\191\189\239\191\189\239\191\189")]
      val isChr = fn Chr => true | _ => false
      val badVecs =
        [("negative", Vector.fromList [0x41, ~1]),
         ("surrogate low", Vector.fromList [0xD800]),
         ("surrogate high", Vector.fromList [0x41, 0xDFFF]),
         ("above max", Vector.fromList [0x110000])]
    in
      List.app
        (fn (label, inp, wantFold, wantUp, wantTitle) =>
           (eqStr ("bad utf8 fold " ^ label, CF.foldString inp, wantFold);
            eqStr ("bad utf8 lower " ^ label, CF.toLowerString inp, wantFold);
            eqStr ("bad utf8 upper " ^ label, CF.toUpperString inp, wantUp);
            eqStr ("bad utf8 title " ^ label, CF.toTitleString inp, wantTitle)))
        badUtf8;
      List.app
        (fn (label, v) =>
           (Expect.raises ("foldCodes " ^ label, isChr, fn () => CF.foldCodes v);
            Expect.raises ("toUpperCodes " ^ label, isChr, fn () => CF.toUpperCodes v);
            Expect.raises ("toLowerCodes " ^ label, isChr, fn () => CF.toLowerCodes v);
            Expect.raises ("toTitleCodes " ^ label, isChr, fn () => CF.toTitleCodes v)))
        badVecs
    end

  fun checkEquivClass () =
    (Expect.that ("equivClass K", CF.equivClass 0x4B = [0x4B, 0x6B, 0x212A]);
     Expect.that ("equivClass k", CF.equivClass 0x6B = [0x4B, 0x6B, 0x212A]);
     Expect.that ("equivClass Kelvin", CF.equivClass 0x212A = [0x4B, 0x6B, 0x212A]);
     Expect.that ("equivClass Sigma", CF.equivClass 0x03A3 = [0x03A3, 0x03C2, 0x03C3]);
     Expect.that ("equivClass sharp s C+S", CF.equivClass 0x00DF = [0x00DF, 0x1E9E, 0x1DF95]);
     Expect.that ("equivClass digit", CF.equivClass 0x30 = [0x30]);
     Expect.that ("equivClass invalid", CF.equivClass ~1 = [~1]);
     Expect.that ("hasCaseVariants",
       CF.hasCaseVariants 0x41 andalso CF.hasCaseVariants 0x61
       andalso CF.hasCaseVariants 0x212A andalso not (CF.hasCaseVariants 0x30));
     Expect.that ("expandCaseRanges A",
       CF.expandCaseRanges [(0x41, 0x41)] = [(0x41, 0x41), (0x61, 0x61)]);
     Expect.that ("expandCaseRanges K",
       CF.expandCaseRanges [(0x4B, 0x4B)] = [(0x4B, 0x4B), (0x6B, 0x6B), (0x212A, 0x212A)]);
     Expect.that ("expandCaseRanges drops inverted ranges",
       CF.expandCaseRanges [(0x5A, 0x41)] = []);
     Expect.that ("expandCaseRanges full Unicode range stays compact",
       CF.expandCaseRanges [(0, 0x10FFFF)] = [(0, 0x10FFFF)]);
     (case Int.maxInt of
        SOME m => Expect.that ("expandCaseRanges handles Int.maxInt without overflow",
                               CF.expandCaseRanges [(m, m)] = [(m, m)])
      | NONE => ()))

  val tests =
    Test.describe "unicode/case-fold"
      [Test.it "version" (fn () => Expect.that ("18.0.0", CF.version = "18.0.0")),
       Test.it "foldCodePoint" (checkAll ("foldCodePoint", fn c => CF.foldCodePoint c = Array.sub (simpleFold, c))),
       Test.it "foldCodePointFull" (checkAll ("foldCodePointFull", fn c => CF.foldCodePointFull c = Array.sub (fullFold, c))),
       Test.it "idempotence" (checkAll ("fold idempotence", fn c =>
         CF.foldCodePoint (CF.foldCodePoint c) = CF.foldCodePoint c
         andalso List.concat (map CF.foldCodePointFull (CF.foldCodePointFull c)) = CF.foldCodePointFull c)),
       Test.it "equivClass-all" (checkAll ("equivClass consistency", fn c =>
         let
           val cls = CF.equivClass c
           val target = Array.sub (simpleFold, c)
           fun strictAsc [] = true
             | strictAsc [_] = true
             | strictAsc (a :: (rest as b :: _)) = a < b andalso strictAsc rest
         in
           strictAsc cls
           andalso List.exists (fn x => x = c) cls
           andalso List.all (fn x => Array.sub (simpleFold, x) = target) cls
         end)),
       Test.it "equivClass-vectors" checkEquivClass,
       Test.it "toUpperCodes-all" (checkScalars ("toUpperCodes", fn c =>
         CF.toUpperCodes (Vector.fromList [c]) = Vector.fromList (Array.sub (specUpper, c)))),
       Test.it "toLowerCodes-all" (checkScalars ("toLowerCodes", fn c =>
         CF.toLowerCodes (Vector.fromList [c]) = Vector.fromList (Array.sub (specLower, c)))),
       Test.it "toTitleCodes-all" (checkScalars ("toTitleCodes", fn c =>
         CF.toTitleCodes (Vector.fromList [c]) = Vector.fromList (Array.sub (specTitle, c)))),
       Test.it "beyond" checkBeyond,
       Test.it "final-sigma" checkFinalSigma,
       Test.it "upper-and-fold" checkUpperAndFold,
       Test.it "title" checkTitle,
       Test.it "compareCI" checkCompare,
       Test.it "errors-and-utf8" checkErrorsAndUtf8]
end

structure CaseFoldMain = Main (struct val name = "unicode/case-fold" val tests = CaseFoldTest.tests end)
val () = CaseFoldMain.main ()
