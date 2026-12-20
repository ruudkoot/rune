(* libraries: test/unit compress *)
(* PDF M10 Security & Bomb-Protection tests: /Encrypt & /Crypt rejection,
   circular /Pages tree, circular /Prev chain, indirect ref cycles, deep COS
   nesting, FlateDecode decompression bombs, filter chain depth caps, maxPages
   and maxObjects caps, and out-of-range page indexing. *)
structure PdfSecurityTests =
struct
  val check = Expect.that

  fun expectError (label : string, expected : PdfCos.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle PdfCos.PdfError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun pad10 n =
    let val s = Int.toString n
    in CharVector.tabulate (10 - String.size s, fn _ => #"0") ^ s end

  fun buildClassicPdf (objs : (int * string) list, rootNum : int, extraTrailer : string)
      : Word8Vector.vector =
    let
      val hdr = "%PDF-1.7\n"
      fun buildBody ([], off, chunks, offs) = (off, String.concat (List.rev chunks), List.rev offs)
        | buildBody ((num, body) :: rest, off, chunks, offs) =
            let val s = Int.toString num ^ " 0 obj\n" ^ body ^ "\nendobj\n"
            in buildBody (rest, off + String.size s, s :: chunks, (num, off) :: offs) end
      val (xrefOff, bodyStr, offs) = buildBody (objs, String.size hdr, [], [])
      val maxNum = List.foldl (fn ((n, _), m) => Int.max (n, m)) 0 objs
      val xrefLines =
        "xref\n0 " ^ Int.toString (maxNum + 1) ^ "\n0000000000 65535 f \n"
        ^ String.concat (List.tabulate (maxNum, fn i =>
            case List.find (fn (n, _) => n = i + 1) offs of
              SOME (_, o') => pad10 o' ^ " 00000 n \n"
            | NONE => "0000000000 65535 f \n"))
      val trailer =
        "trailer\n<< /Size " ^ Int.toString (maxNum + 1)
        ^ " /Root " ^ Int.toString rootNum ^ " 0 R" ^ extraTrailer ^ " >>\n"
        ^ "startxref\n" ^ Int.toString xrefOff ^ "\n%%EOF\n"
    in
      Byte.stringToBytes (hdr ^ bodyStr ^ xrefLines ^ trailer)
    end

  fun testEncryptionRejection () =
    let
      val encPdf = buildClassicPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [] /Count 0 >>")
      ], 1, " /Encrypt << /Filter /Standard /V 4 >>")
      val () = expectError ("/Encrypt trailer -> EncryptedDocument", PdfCos.EncryptedDocument,
                            fn () => Pdf.parse encPdf)

      (* Non-Identity /Crypt stream filter *)
      val cryptDict = [
        ("Filter", PdfCos.Name "Crypt"),
        ("DecodeParms", PdfCos.Dict [("Name", PdfCos.Name "StdCF")])
      ]
      val () = expectError ("/Crypt /Name /StdCF -> EncryptedDocument", PdfCos.EncryptedDocument,
                            fn () => PdfFilter.decodeStream PdfFilter.defaultLimits
                                       (PdfCos.emptyStore, cryptDict, Byte.stringToBytes "secret"))
    in () end

  fun testCycleGuards () =
    let
      (* 1. Circular /Pages -> /Kids -> /Pages *)
      val cycPages = buildClassicPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, "<< /Type /Pages /Kids [2 0 R] /Count 1 >>")
      ], 1, "")
      val () = expectError ("circular /Pages /Kids -> CyclicReference", PdfCos.CyclicReference,
                            fn () => Pdf.parse cycPages)

      (* 2. Self-referential /Pages *)
      val selfPages = buildClassicPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [2 0 R] /Count 1 >>")
      ], 1, "")
      val () = expectError ("self-cyclic /Pages -> CyclicReference", PdfCos.CyclicReference,
                            fn () => Pdf.parse selfPages)

      (* 3. Indirect reference cycle in PdfCos.resolve *)
      val st0 = PdfCos.emptyStore
      val st1 = PdfCos.update (st0, {objNum = 1, gen = 0}, PdfCos.Ref {objNum = 2, gen = 0})
      val st2 = PdfCos.update (st1, {objNum = 2, gen = 0}, PdfCos.Ref {objNum = 1, gen = 0})
      val () = expectError ("2-node indirect cycle -> CyclicReference", PdfCos.CyclicReference,
                            fn () => PdfCos.resolve (st2, PdfCos.Ref {objNum = 1, gen = 0}))
    in () end

  fun testDecompressionAndNestingBombs () =
    let
      (* 1. FlateDecode decompression bomb: 256 KiB of zeros compresses to ~300 bytes,
         capped at maxStreamBytes = 4096 *)
      val zeros256k = Word8Vector.tabulate (256 * 1024, fn _ => 0w0)
      val bombStream = PdfFilter.flateEncode {level = Deflate.Best, predictor = NONE} zeros256k
      val () = check ("256 KiB zeros compresses under 1 KiB", Word8Vector.length bombStream < 1024)
      val d0 = Pdf.empty ()
      val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
      val st0 = Pdf.store d1
      val (st1, bombRef) = PdfCos.alloc (st0, PdfCos.Stream {
        dict = [("Filter", PdfCos.Name "FlateDecode"),
                ("Length", PdfCos.Int (Word8Vector.length bombStream))],
        rawData = bombStream
      })
      val pRef = PdfPage.pageRef (Pdf.getPage (d1, p0))
      val pDict = case PdfCos.lookup (st1, pRef) of SOME (PdfCos.Dict d) => d | _ => []
      val st2 = PdfCos.update (st1, pRef, PdfCos.Dict (PdfCos.dictSet (pDict, "Contents", PdfCos.Ref bombRef)))
      val bombPdfBytes = Pdf.writeWith {
        version = Pdf.Pdf2_0,
        xref = Pdf.XrefStream {useObjectStreams = false},
        compressStreams = false,
        deterministicId = false
      } (Pdf.withStore st2 d1)
      val tightStreamLim : Pdf.limits = {
        maxObjects = 1000, maxPages = 100,
        maxStreamBytes = 4096, maxFilterDepth = 8, maxRefDepth = 64
      }
      val () = expectError ("FlateDecode bomb > maxStreamBytes -> LimitExceeded",
                            PdfCos.LimitExceeded,
                            fn () => Pdf.parseWithLimits tightStreamLim bombPdfBytes)

      (* 2. Filter chain depth > maxFilterDepth *)
      val deepFilters = PdfCos.Array (Vector.tabulate (12, fn _ => PdfCos.Name "FlateDecode"))
      val () = expectError ("filter chain depth 12 > 8 -> LimitExceeded",
                            PdfCos.LimitExceeded,
                            fn () => PdfFilter.decodeStream PdfFilter.defaultLimits
                                       (PdfCos.emptyStore, [("Filter", deepFilters)], Word8Vector.fromList []))

      (* 3. Deep COS nesting bomb (> 128) *)
      val nested = Byte.stringToBytes (
        CharVector.tabulate (140, fn _ => #"[")
        ^ "1"
        ^ CharVector.tabulate (140, fn _ => #"]")
      )
      val () = expectError ("140-deep nested COS array -> LimitExceeded",
                            PdfCos.LimitExceeded,
                            fn () => PdfCos.parseSingleObject nested)

      (* 4. maxPages exceeded *)
      fun addN (0, d) = d
        | addN (k, d) = let val (d', _) = Pdf.addBlankPage (d, PdfPage.a4) in addN (k - 1, d') end
      val doc5 = addN (5, Pdf.empty ())
      val doc5Bytes = Pdf.write doc5
      val tightPageLim : Pdf.limits = {
        maxObjects = 1000, maxPages = 3,
        maxStreamBytes = 1024 * 1024, maxFilterDepth = 8, maxRefDepth = 64
      }
      val () = expectError ("5 pages > maxPages 3 -> LimitExceeded",
                            PdfCos.LimitExceeded,
                            fn () => Pdf.parseWithLimits tightPageLim doc5Bytes)

      (* 5. Out-of-bounds page access *)
      val () = expectError ("getPage out of bounds -> MissingObject",
                            PdfCos.MissingObject,
                            fn () => Pdf.getPage (doc5, 99))
      val () = expectError ("extractPages negative index -> MissingObject",
                            PdfCos.MissingObject,
                            fn () => PdfEdit.extractPages (doc5, [~1]))

      (* 6. B3/B4 Filter pre-allocation bombs via PdfFilter.decodeStream *)
      val tightFilterLim : PdfFilter.limits = {maxChainDepth = 8, maxOutputBytes = 4096}
      val predBombDict = [
        ("Filter", PdfCos.Name "FlateDecode"),
        ("DecodeParms", PdfCos.Dict [
          ("Predictor", PdfCos.Int 12),
          ("Columns", PdfCos.Int 50000000),
          ("Colors", PdfCos.Int 4)
        ])
      ]
      val predEmptyFlate = Deflate.compress Deflate.Default (Word8Vector.fromList [])
      val () = check ("PdfFilter Predictor empty input + huge Columns does not OOM",
        PdfFilter.decodeStream tightFilterLim (PdfCos.emptyStore, predBombDict, predEmptyFlate)
        = Word8Vector.fromList [])
      val ccittBombDict = [
        ("Filter", PdfCos.Name "CCITTFaxDecode"),
        ("DecodeParms", PdfCos.Dict [
          ("K", PdfCos.Int ~1),
          ("Columns", PdfCos.Int 5000000),
          ("Rows", PdfCos.Int 5000000)
        ])
      ]
      val () = expectError ("PdfFilter CCITTFaxDecode huge Columns*Rows -> LimitExceeded before alloc",
                            PdfCos.LimitExceeded,
                            fn () => PdfFilter.decodeStream tightFilterLim
                                       (PdfCos.emptyStore, ccittBombDict, Word8Vector.fromList [0w0]))
    in () end

  val tests =
    Test.describe "pdf/security"
      [Test.it "encryption-rejection" testEncryptionRejection,
       Test.it "cycle-guards" testCycleGuards,
       Test.it "decompression-and-nesting-bombs" testDecompressionAndNestingBombs]
end

structure PdfSecurityTestsMain =
  Main (struct val name = "pdf/security" val tests = PdfSecurityTests.tests end)
val () = PdfSecurityTestsMain.main ()
