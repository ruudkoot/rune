(* libraries: test/unit test/property collections source pretty *)
(* QuickCheck property tests for lib/sexpr (SEXPR).
   100% 6-host SML '97 portable (pure ASCII). *)
structure SexprProps =
struct
  val atomCharGen : char Gen.gen =
    Gen.elements (Vector.fromList (String.explode "abcdefghijklmnopqrstuvwxyz0123456789_-+*/:."))

  val atomGen : string Gen.gen =
    Gen.map (fn cs => if null cs then "a" else String.implode cs)
      (Gen.listOf (Gen.intRange (1, 10)) atomCharGen)

  val byteCharGen : char Gen.gen =
    Gen.oneOf [
      Gen.map Char.chr (Gen.intRange (32, 126)),
      Gen.map Char.chr (Gen.intRange (0, 31)),
      Gen.map Char.chr (Gen.intRange (127, 255))
    ]

  val strGen : string Gen.gen =
    Gen.map String.implode (Gen.listOf (Gen.intRange (0, 24)) byteCharGen)

  val sexprGen : Sexpr.t Gen.gen =
    Gen.fix (fn self =>
      Gen.sized (fn sz =>
        if sz <= 0 then
          Gen.oneOf [Gen.map Sexpr.Atom atomGen, Gen.map Sexpr.Str strGen]
        else
          Gen.frequency [
            (2, Gen.map Sexpr.Atom atomGen),
            (2, Gen.map Sexpr.Str strGen),
            (2, Gen.map Sexpr.List (Gen.resize (sz div 2) (Gen.listOf (Gen.intRange (0, 4)) self)))
          ]))

  fun showSexpr x = Sexpr.toString x

  fun propToStringRoundTrip () =
    Prop.forAllGen (sexprGen, showSexpr)
      (fn x =>
        Prop.holds (Sexpr.parse (Sexpr.toString x) = x))

  fun propToPrettyRoundTrip () =
    Prop.forAllGen (Gen.pair (sexprGen, Gen.intRange (5, 80)),
                    fn (x, w) => "w=" ^ Int.toString w ^ " " ^ Sexpr.toString x)
      (fn (x, w) =>
        let val rendered = Pretty.render w (Sexpr.toPretty x)
        in Prop.holds (Sexpr.parse rendered = x) end)

  fun propSpannedStripRoundTrip () =
    Prop.forAllGen (sexprGen, showSexpr)
      (fn x =>
        let
          val txt = Sexpr.toString x
          val sp = Sexpr.parseSpannedWith Sexpr.defaultConfig (SOME "prop.sexpr") txt
        in
          Prop.holds (Sexpr.stripSpans sp = x)
        end)

  fun propEscapedStringRoundTrip () =
    Prop.forAllGen (strGen, fn s => "len=" ^ Int.toString (String.size s))
      (fn s =>
        let
          val b = CharBuf.new 32
          val () = Sexpr.pushEscapedString (b, s)
        in
          Prop.holds (Sexpr.parse (CharBuf.toString b) = Sexpr.Str s)
        end)

  fun propIntInfAsciiMinusRoundTrip () =
    Prop.forAllGen (Gen.pair (Gen.intRange (~100000, 100000), Gen.intRange (~100000, 100000)),
                    fn (hi, lo) => Int.toString hi ^ "," ^ Int.toString lo)
      (fn (hi, lo) =>
        let
          val z = IntInf.+ (IntInf.* (IntInf.fromInt hi, IntInf.fromInt 1000000), IntInf.fromInt lo)
          val b = CharBuf.new 32
          val () = Sexpr.pushIntInf (b, z)
          val txt = CharBuf.toString b
          val smlTxt = String.map (fn #"-" => #"~" | c => c) txt
        in
          Prop.holds (not (String.isSubstring "~" txt) andalso IntInf.fromString smlTxt = SOME z)
        end)

  fun propFiniteRealRoundTrip () =
    Prop.forAllGen (Gen.pair (Gen.intRange (~50000, 50000), Gen.intRange (~20, 20)),
                    fn (m, e) => Int.toString m ^ "e" ^ Int.toString e)
      (fn (m, e) =>
        let
          fun pow10 (0, acc) = acc
            | pow10 (k, acc) =
                if k > 0 then pow10 (k - 1, acc * 10.0)
                else pow10 (k + 1, acc / 10.0)
          val r = pow10 (e, Real.fromInt m)
          val b = CharBuf.new 32
          val () = Sexpr.pushReal (b, r)
          val txt = CharBuf.toString b
        in
          case Sexpr.decodeReal txt of
            SOME r' => Prop.holds (Real.== (r, r') andalso Real.signBit r = Real.signBit r')
          | NONE => Prop.holds false
        end)

  val tests =
    Test.describe "sexpr/props"
      [Test.property "toString-parse-roundtrip" propToStringRoundTrip,
       Test.property "toPretty-parse-roundtrip" propToPrettyRoundTrip,
       Test.property "spanned-stripSpans-roundtrip" propSpannedStripRoundTrip,
       Test.property "escaped-string-roundtrip" propEscapedStringRoundTrip,
       Test.property "intinf-ascii-minus-roundtrip" propIntInfAsciiMinusRoundTrip,
       Test.property "finite-real-roundtrip" propFiniteRealRoundTrip]
end

structure SexprPropsMain = Main (struct val name = "sexpr/props" val tests = SexprProps.tests end)
val () = SexprPropsMain.main ()
