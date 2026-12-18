(* libraries: test/unit test/property *)
(* QuickCheck property tests for lib/source (SourcePos).
   100% 6-host SML '97 portable. *)
structure SourceProps =
struct
  val nonNegInfGen : IntInf.int Gen.gen =
    Gen.map (fn (hi, lo) =>
      IntInf.+ (IntInf.* (IntInf.fromInt hi, IntInf.fromInt 100000), IntInf.fromInt lo))
      (Gen.pair (Gen.intRange (0, 100000), Gen.intRange (0, 99999)))

  val lineListGen : string list Gen.gen =
    Gen.list (Gen.map String.implode
      (Gen.listOf (Gen.intRange (0, 12)) (Gen.map Char.chr (Gen.intRange (97, 102)))))

  val bytesGen : Word8Vector.vector Gen.gen =
    Gen.map Word8Vector.fromList
      (Gen.listOf (Gen.intRange (0, 64)) (Gen.map Word8.fromInt (Gen.intRange (0, 255))))

  fun propByteRangeOrder () =
    Prop.forAllGen (Gen.pair (nonNegInfGen, nonNegInfGen),
                    fn (a, b) => IntInf.toString a ^ ".." ^ IntInf.toString b)
      (fn (a, b) =>
        let
          val sp = SourcePos.byteRange (SOME "x", a, b)
        in
          Prop.holds (
            #byteOffset (#startPos sp) = a
            andalso IntInf.>= (#byteOffset (#endPos sp), #byteOffset (#startPos sp))
          )
        end)

  fun propExtractLineRoundTrip () =
    Prop.forAllGen (Gen.pair (lineListGen, Gen.bool),
                    fn (ls, crlf) => "lines=" ^ Int.toString (List.length ls))
      (fn (ls, crlf) =>
        let
          val sep = if crlf then "\r\n" else "\n"
          val src = String.concatWith sep ls
          val n = List.length ls
          val allOk =
            if n = 0 then
              SourcePos.extractLine (src, 1) = SOME ""
              andalso SourcePos.extractLine (src, 2) = NONE
            else
              List.all (fn i =>
                SourcePos.extractLine (src, i + 1) = SOME (List.nth (ls, i)))
                (List.tabulate (n, fn i => i))
              andalso SourcePos.extractLine (src, n + 1) = NONE
        in
          Prop.holds allOk
        end)

  fun propHexDumpNonEmpty () =
    Prop.forAllGen (Gen.pair (bytesGen, Gen.intRange (~10, 80)),
                    fn (v, off) => "len=" ^ Int.toString (Word8Vector.length v) ^ " off=" ^ Int.toString off)
      (fn (v, off) =>
        let
          val out = SourcePos.formatHexDump (v, IntInf.fromInt off, 16)
        in
          Prop.holds (String.isSubstring "^^" out andalso String.size out > 0)
        end)

  val tests =
    Test.describe "source/props"
      [Test.property "byte-range-invariant" propByteRangeOrder,
       Test.property "extract-line-roundtrip" propExtractLineRoundTrip,
       Test.property "hex-dump-caret" propHexDumpNonEmpty]
end

structure SourcePropsMain = Main (struct val name = "source/props" val tests = SourceProps.tests end)
val () = SourcePropsMain.main ()
