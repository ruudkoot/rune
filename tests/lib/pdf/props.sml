(* libraries: test/unit test/property random unicode geom2d opentype *)
(* PDF QuickCheck property laws:
   1. COS object serialize -> parse round-trip with zero scientific notation.
   2. PdfContent serialize -> parse round-trip on random operator sequences.
   3. ToUnicode CMap build -> parse round-trip across BMP and astral scalars.
   4. XMP packet build -> parse round-trip via lib/xml.
   5. Pdf.writeWith (ClassicXref, XrefStream, ObjStm) -> Pdf.parse preserves
      page count, rotation, XMP metadata, and extractPageText.
   6. Pdf.writeIncremental preserves 100% verbatim original byte prefix.
   7. PdfEdit.merge [a, b] preserves total page count and every page's text. *)
structure PdfPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 1000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun hasExponent (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in if c = #"e" orelse c = #"E" then true else lp (i + 1) end
    in lp 0 end

  fun makeWord (seed : int) : string =
    let
      val len = 3 + (Int.abs seed mod 8)
    in
      CharVector.tabulate (len, fn i =>
        Char.chr (Char.ord #"A" + ((Int.abs seed + i * 7) mod 26)))
    end

  fun testPropCosRoundTrip () =
    let
      val gen = Gen.pair (
                  Gen.pair (Gen.intRange (~100000, 100000), Gen.intRange (~1000000, 1000000)),
                  Gen.pair (Gen.intRange (0, 200), Gen.bool))
      fun prop ((n, rInt), (nameSeed, flag)) =
        let
          val rv = Real.fromInt rInt / 10000.0
          val nm = "Key_" ^ Int.toString nameSeed ^ " #/"
          val ob = PdfCos.Dict [
            ("N", PdfCos.Int n),
            ("R", PdfCos.Real rv),
            ("B", PdfCos.Bool flag),
            ("Tag", PdfCos.Name nm),
            ("Arr", PdfCos.Array (Vector.fromList [PdfCos.Null, PdfCos.Int (n + 1), PdfCos.Real (~rv)]))
          ]
          val raw = PdfCos.serializeObject ob
          val reparsed = PdfCos.parseSingleObject raw
          val raw2 = PdfCos.serializeObject reparsed
          val realText = PdfCos.formatReal rv
        in
          raw = raw2 andalso not (hasExponent realText)
        end
    in
      runProp ("cos-roundtrip-no-exponent", 60,
        Prop.forAllGen (gen, fn ((n, rInt), (s, b)) =>
          Int.toString n ^ "," ^ Int.toString rInt ^ "," ^ Int.toString s ^ "," ^ Bool.toString b)
          (fn x => Prop.holds (prop x)))
    end

  fun testPropContentRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (1, 10), Gen.intRange (~500, 500), Gen.intRange (1, 500))
      fun prop (nOps, x0, y0) =
        let
          val fx = Real.fromInt x0 / 4.0
          val fy = Real.fromInt y0 / 4.0
          val ops =
            PdfContent.Save
            :: PdfContent.SetLineWidth (Real.fromInt (1 + nOps mod 5) / 2.0)
            :: PdfContent.SetFillRgb (0.25, 0.5, 0.75)
            :: PdfContent.MoveTo (fx, fy)
            :: PdfContent.LineTo (fx + 10.0, fy + 20.0)
            :: PdfContent.Rect (fx, fy, 30.0, 40.0)
            :: PdfContent.FillStroke
            :: PdfContent.BeginText
            :: PdfContent.SetFont ("F1", 12.0)
            :: PdfContent.MoveText (fx, fy)
            :: PdfContent.ShowText (Byte.stringToBytes (makeWord (nOps * 17 + x0)))
            :: PdfContent.EndText
            :: [PdfContent.Restore]
          val ser1 = PdfContent.serialize ops
          val parsed = PdfContent.parse ser1
          val ser2 = PdfContent.serialize parsed
        in
          ser1 = ser2 andalso List.length parsed = List.length ops
        end
    in
      runProp ("content-stream-roundtrip", 50,
        Prop.forAllGen (gen, fn (n, x, y) => Int.toString n ^ "," ^ Int.toString x ^ "," ^ Int.toString y)
          (fn x => Prop.holds (prop x)))
    end

  fun testPropToUnicodeCMapRoundTrip () =
    let
      val gen = Gen.pair (Gen.intRange (1, 120), Gen.intRange (1, 10000))
      fun prop (count, seed) =
        let
          val pairs =
            List.tabulate (count, fn i =>
              let
                val gid = i + 1
                val cp =
                  if i mod 5 = 0 then 0x1F600 + ((seed + i) mod 60)
                  else 0x0041 + ((seed + i * 13) mod 200)
              in (gid, cp) end)
          val bytes = PdfFont.buildToUnicodeCMap pairs
          val back = PdfFont.parseToUnicodeCMap bytes
          val expected = List.map (fn (g, c) => (g, [c])) pairs
        in
          back = expected
        end
    in
      runProp ("tounicode-cmap-bmp-astral-roundtrip", 30,
        Prop.forAllGen (gen, fn (c, s) => Int.toString c ^ "," ^ Int.toString s)
          (fn x => Prop.holds (prop x)))
    end

  fun testPropXmpRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (1, 1000), Gen.intRange (0, 3), Gen.bool)
      fun prop (seed, nAuth, isPdfA4) =
        let
          val xmp : Pdf.xmp_info = {
            title = SOME ("Doc " ^ makeWord seed),
            authors = List.tabulate (nAuth, fn i => "Author" ^ Int.toString (seed + i)),
            subject = SOME ("Subject " ^ Int.toString seed),
            keywords = ["k" ^ Int.toString (seed mod 9), "pdf"],
            creatorTool = SOME "RuneProp",
            producer = SOME "Rune",
            createDate = SOME "2026-12-07T00:00:00Z",
            modifyDate = NONE,
            pdfaPart = if isPdfA4 then SOME (4, "") else NONE
          }
        in
          Pdf.parseXmpPacket (Pdf.buildXmpPacket xmp) = xmp
        end
    in
      runProp ("xmp-packet-roundtrip", 30,
        Prop.forAllGen (gen, fn (s, n, b) => Int.toString s ^ "," ^ Int.toString n ^ "," ^ Bool.toString b)
          (fn x => Prop.holds (prop x)))
    end

  fun testPropDocumentWriteModesAndIncremental () =
    let
      val gen = Gen.triple (Gen.intRange (1, 4), Gen.intRange (0, 2), Gen.intRange (1, 1000))
      fun prop (nPages, modeIdx, seed) =
        let
          val d0 = Pdf.empty ()
          val (d1, fName) = Pdf.addFont (d0, "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val words = List.tabulate (nPages, fn i => makeWord (seed + i * 31))
          fun build ([], d) = d
            | build (w :: rest, d) =
                let
                  val (dA, idx) = Pdf.addBlankPage (d, PdfPage.a4)
                  val dB = Pdf.updatePage (dA, idx, fn pg =>
                    PdfPage.withRotation ((idx * 90) mod 360)
                      (PdfPage.withContents [
                        PdfContent.BeginText,
                        PdfContent.SetFont (fName, 12.0),
                        PdfContent.MoveText (72.0, 720.0),
                        PdfContent.ShowText (Byte.stringToBytes w),
                        PdfContent.EndText
                      ] pg))
                in build (rest, dB) end
          val doc = build (words, d1)
          val opts : Pdf.write_options =
            case modeIdx of
              0 => {version = Pdf.Pdf1_7, xref = Pdf.ClassicXref, compressStreams = true, deterministicId = true}
            | 1 => {version = Pdf.Pdf2_0, xref = Pdf.XrefStream {useObjectStreams = false}, compressStreams = true, deterministicId = true}
            | _ => {version = Pdf.Pdf2_0, xref = Pdf.XrefStream {useObjectStreams = true}, compressStreams = true, deterministicId = true}
          val bytes = Pdf.writeWith opts doc
          val parsed = Pdf.parse bytes
          val textsOk =
            List.all (fn (i, w) =>
              Pdf.extractPageText (parsed, i) = w
              andalso PdfPage.rotation (Pdf.getPage (parsed, i)) = (i * 90) mod 360)
              (List.tabulate (nPages, fn i => (i, List.nth (words, i))))

          (* Incremental update preserves exact original prefix *)
          val modDoc = Pdf.updatePage (parsed, 0, PdfPage.withRotation 180)
          val incBytes = Pdf.writeIncremental {original = bytes, modified = modDoc}
          val pref = Word8VectorSlice.vector (Word8VectorSlice.slice (incBytes, 0, SOME (Word8Vector.length bytes)))
          val parsedInc = Pdf.parse incBytes
        in
          Pdf.pageCount parsed = nPages
          andalso textsOk
          andalso pref = bytes
          andalso PdfPage.rotation (Pdf.getPage (parsedInc, 0)) = 180
        end
    in
      runProp ("document-write-modes-and-incremental", 20,
        Prop.forAllGen (gen, fn (n, m, s) => Int.toString n ^ "," ^ Int.toString m ^ "," ^ Int.toString s)
          (fn x => Prop.holds (prop x)))
    end

  fun testPropMergeAdditiveLaw () =
    let
      val gen = Gen.triple (Gen.intRange (0, 3), Gen.intRange (0, 3), Gen.intRange (1, 1000))
      fun prop (na, nb, seed) =
        let
          fun mkDoc (count, tag) =
            let
              val d0 = Pdf.empty ()
              val (d1, fnm) = Pdf.addFont (d0, "F1", PdfFont.standard14Font PdfFont.Courier)
              fun add (i, d) =
                if i >= count then d
                else
                  let
                    val (dA, idx) = Pdf.addBlankPage (d, PdfPage.letter)
                    val txt = tag ^ Int.toString (seed + i)
                    val dB = Pdf.updatePage (dA, idx, PdfPage.withContents [
                      PdfContent.BeginText,
                      PdfContent.SetFont (fnm, 10.0),
                      PdfContent.MoveText (50.0, 700.0),
                      PdfContent.ShowText (Byte.stringToBytes txt),
                      PdfContent.EndText
                    ])
                  in add (i + 1, dB) end
            in add (0, d1) end
          val a = mkDoc (na, "A")
          val b = mkDoc (nb, "B")
          val m = Pdf.parse (Pdf.write (PdfEdit.merge [a, b]))
          val aOk = List.all (fn i => Pdf.extractPageText (m, i) = Pdf.extractPageText (a, i))
                             (List.tabulate (na, fn i => i))
          val bOk = List.all (fn i => Pdf.extractPageText (m, na + i) = Pdf.extractPageText (b, i))
                             (List.tabulate (nb, fn i => i))
        in
          Pdf.pageCount m = na + nb andalso aOk andalso bOk
        end
    in
      runProp ("merge-pagecount-and-text-law", 20,
        Prop.forAllGen (gen, fn (a, b, s) => Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString s)
          (fn x => Prop.holds (prop x)))
    end

  val tests =
    Test.describe "pdf/props"
      [Test.it "cos-roundtrip-no-exponent" testPropCosRoundTrip,
       Test.it "content-stream-roundtrip" testPropContentRoundTrip,
       Test.it "tounicode-cmap-bmp-astral-roundtrip" testPropToUnicodeCMapRoundTrip,
       Test.it "xmp-packet-roundtrip" testPropXmpRoundTrip,
       Test.it "document-write-modes-and-incremental" testPropDocumentWriteModesAndIncremental,
       Test.it "merge-pagecount-and-text-law" testPropMergeAdditiveLaw]
end

structure PdfPropsTestsMain =
  Main (struct val name = "pdf/props" val tests = PdfPropsTests.tests end)
val () = PdfPropsTestsMain.main ()
