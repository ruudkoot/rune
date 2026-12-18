(* libraries: test/unit binary xml calendar zip opc *)
(* Deterministic benchmark suite for -O2 --count baselines across OPC, CFB,
   Agile encryption, DOCX surgical edit, XLSX streaming + formula eval, and PPTX. *)
structure OoxmlBench =
struct
  val check = Expect.that

  fun runBench () =
    let
      (* 1. DOCX create + surgical edit *)
      val dEd = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = List.app (fn i =>
        OoxmlDocx.appendParagraph dEd (OoxmlDocx.simpleParagraph ("Paragraph number " ^ Int.toString i ^ " with sample text.")))
        (List.tabulate (50, fn i => i))
      val docxB = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions dEd
      val () = OoxmlDocx.closeEditor dEd
      val dEd2 = OoxmlDocx.editBytes docxB
      val nRep = OoxmlDocx.replaceText dEd2 {find = "sample", replace = "bench"}
      val docxB2 = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions dEd2
      val () = OoxmlDocx.closeEditor dEd2

      (* 2. XLSX 500-row streaming write + streaming foldRows *)
      val (sw, doneSw) = OoxmlXlsxStream.writeToBytes {
        conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900, zipOptions = Zip.reproducibleWriteOptions
      }
      val shw = OoxmlXlsxStream.beginSheet sw "Bench"
      val () = List.app (fn r =>
        OoxmlXlsxStream.writeRow shw {rowIndex = r, cells = [
          (0, OoxmlXlsx.CString ("item-" ^ Int.toString r)),
          (1, OoxmlXlsx.CNumber (Real.fromInt r)),
          (2, OoxmlXlsx.CNumber (Real.fromInt (r * 2)))
        ]}) (List.tabulate (500, fn i => i))
      val () = OoxmlXlsxStream.endSheet shw
      val () = OoxmlXlsxStream.finishWriter sw
      val wb = OoxmlXlsx.openBytes (doneSw ())
      val sh = Option.valOf (OoxmlXlsx.findSheet (wb, "Bench"))
      val rows = OoxmlXlsxStream.foldRows (wb, sh) (fn (_, n) => n + 1) 0
      val () = OoxmlXlsx.close wb

      (* 3. PPTX 10-slide deck + Agile AES-256-CBC encrypt/decrypt (50 spins) *)
      val pEd = OoxmlPptx.createEditor {conformance = OoxmlNs.Transitional, width = #width OoxmlPptx.size16x9, height = #height OoxmlPptx.size16x9}
      val () = List.app (fn i => ignore (OoxmlPptx.addTitleAndBodySlide pEd {title = "Slide " ^ Int.toString i, body = ["Point A", "Point B"]}))
        (List.tabulate (10, fn i => i))
      val pptxB = OoxmlPptx.commitToBytes Opc.reproducibleWriteOptions pEd
      val () = OoxmlPptx.closeEditor pEd
      val enc = OpcCrypto.encryptBytes {
        scheme = OpcCrypto.Agile {keyBits = 256, hashAlg = OpcCrypto.Sha512, spinCount = 50},
        rngSeed = SOME 0w7
      } {packageBytes = pptxB, password = "bench"}
      val dec = OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = enc, password = "bench"}
    in
      check ("bench docx", nRep = 50 andalso Word8Vector.length docxB2 > 0);
      check ("bench xlsx stream", rows = 500);
      check ("bench pptx agile roundtrip", dec = pptxB)
    end

  val tests = Test.describe "ooxml/bench" [Test.it "deterministic-workload" runBench]
end

structure OoxmlBenchMain = Main (struct val name = "ooxml/bench" val tests = OoxmlBench.tests end)
val () = OoxmlBenchMain.main ()
