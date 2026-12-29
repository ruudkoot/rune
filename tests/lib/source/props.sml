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

  val utf8PieceGen : string Gen.gen =
    Gen.oneOf [
      Gen.return "a",
      Gen.return "z",
      Gen.return "\195\169",
      Gen.return "\228\184\173",
      Gen.return "\240\159\152\128"
    ]

  val utf8TextGen : string Gen.gen =
    Gen.map String.concat
      (Gen.listOf (Gen.intRange (0, 24))
        (Gen.frequency [
          (4, utf8PieceGen),
          (1, Gen.return "\n"),
          (1, Gen.return "\r\n")
        ]))

  fun propLineTableInvariants () =
    Prop.forAllGen (Gen.triple (utf8TextGen, Gen.intRange (0, 64), Gen.intRange (0, 64)),
                    fn (src, a, b) => "bytes=" ^ Int.toString (String.size src))
      (fn (src, a, b) =>
        let
          val tbl = LineTable.build src
          val n = String.size src
          val o1 = Int.min (a, b)
          val o2 = Int.max (a, b)
          val (l1, c1) = LineTable.lineCol (tbl, o1)
          val (l2, c2) = LineTable.lineCol (tbl, o2)
          val (ul1, uc1) = LineTable.utf8Col (tbl, o1)
          val (ul2, uc2) = LineTable.utf8Col (tbl, o2)
          val p = LineTable.posAt (tbl, o1)
          val sp = LineTable.spanOf (tbl, SOME "p.sml", o1, o2)
          val mono = l1 < l2 orelse (l1 = l2 andalso c1 <= c2)
          val uMono = ul1 < ul2 orelse (ul1 = ul2 andalso uc1 <= uc2)
        in
          Prop.holds (
            LineTable.lineCount tbl >= 1
            andalso l1 >= 1 andalso l1 <= LineTable.lineCount tbl
            andalso c1 >= 1 andalso ul1 = l1 andalso uc1 >= 1 andalso uc1 <= c1
            andalso ul2 = l2 andalso uc2 >= 1 andalso uc2 <= c2
            andalso mono andalso uMono
            andalso #bitOffset p = 0
            andalso #line p = ul1 andalso #column p = uc1
            andalso #source sp = SOME "p.sml"
            andalso #startPos sp = LineTable.posAt (tbl, o1)
            andalso #endPos sp = LineTable.posAt (tbl, o2)
          )
        end)

  fun propEscapeFileNameNoControls () =
    Prop.forAllGen
      (Gen.map String.implode
        (Gen.listOf (Gen.intRange (0, 20))
          (Gen.oneOf [Gen.map Char.chr (Gen.intRange (0, 31)),
                      Gen.map Char.chr (Gen.intRange (32, 127))])),
       fn s => "len=" ^ Int.toString (String.size s))
      (fn s =>
        let val esc = LineTable.escapeFileName s
        in
          Prop.holds (List.all (fn c => Char.ord c >= 32 andalso Char.ord c <> 127) (String.explode esc))
        end)

  val tests =
    Test.describe "source/props"
      [Test.property "byte-range-invariant" propByteRangeOrder,
       Test.property "extract-line-roundtrip" propExtractLineRoundTrip,
       Test.property "hex-dump-caret" propHexDumpNonEmpty,
       Test.property "line-table-invariants" propLineTableInvariants,
       Test.property "escape-file-name-no-controls" propEscapeFileNameNoControls]
end

structure SourcePropsMain = Main (struct val name = "source/props" val tests = SourceProps.tests end)
val () = SourcePropsMain.main ()
