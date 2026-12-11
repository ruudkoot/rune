(* libraries: test/unit html encoding *)
(* Unit tests for HTML encoding sniffing (§13.2.3.2): BOM detection, 1024-byte
   <meta> prescan, UTF-16 meta mapping to UTF-8, and fallback handling. *)

structure HtmlEncodingSniffTests =
struct
  val check = Expect.that

  fun collectChars r =
    String.concat
      (List.rev
        (HtmlStream.fold
          (fn (HtmlStream.Characters s, _, acc) => s :: acc
            | (_, _, acc) => acc)
          [] r))

  fun testBomSniffing () =
    let
      val cfg = HtmlConfig.default

      (* UTF-8 BOM followed by <p>hello</p> *)
      val utf8BomBytes = Word8Vector.concat [
        Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF],
        Byte.stringToBytes "<p>hello</p>"
      ]
      val txt1 = collectChars (HtmlStream.fromBytes cfg utf8BomBytes)
      val () = check ("utf-8 bom stripped and decoded", txt1 = "hello")

      (* UTF-16BE BOM followed by "<p>A</p>" in UTF-16BE *)
      (* UTF-16BE for "<p>A</p>":
         '<' = 0x00, 0x3C
         'p' = 0x00, 0x70
         '>' = 0x00, 0x3E
         'A' = 0x00, 0x41
         '<' = 0x00, 0x3C
         '/' = 0x00, 0x2F
         'p' = 0x00, 0x70
         '>' = 0x00, 0x3E *)
      val utf16beBytes = Word8Vector.fromList [
        0wxFE, 0wxFF,
        0wx00, 0wx3C, 0wx00, 0wx70, 0wx00, 0wx3E,
        0wx00, 0wx41,
        0wx00, 0wx3C, 0wx00, 0wx2F, 0wx00, 0wx70, 0wx00, 0wx3E
      ]
      val txt2 = collectChars (HtmlStream.fromBytes cfg utf16beBytes)
      val () = check ("utf-16be bom stripped and decoded", txt2 = "A")

      (* UTF-16LE BOM followed by "<p>A</p>" in UTF-16LE *)
      val utf16leBytes = Word8Vector.fromList [
        0wxFF, 0wxFE,
        0wx3C, 0wx00, 0wx70, 0wx00, 0wx3E, 0wx00,
        0wx41, 0wx00,
        0wx3C, 0wx00, 0wx2F, 0wx00, 0wx70, 0wx00, 0wx3E, 0wx00
      ]
      val txt3 = collectChars (HtmlStream.fromBytes cfg utf16leBytes)
      val () = check ("utf-16le bom stripped and decoded", txt3 = "A")
    in
      ()
    end

  fun testMetaPrescan () =
    let
      val cfg = HtmlConfig.default

      (* <meta charset="windows-1252"> followed by byte 0x80 (Euro € in windows-1252) *)
      val doc1 = Word8Vector.concat [
        Byte.stringToBytes "<!DOCTYPE html><html><head><meta charset=\"windows-1252\"></head><body><p>",
        Word8Vector.fromList [0wx80],
        Byte.stringToBytes "</p></body></html>"
      ]
      val txt1 = collectChars (HtmlStream.fromBytes cfg doc1)
      val () = check ("windows-1252 meta prescan euro", txt1 = "\226\130\172")

      (* Single-quoted meta charset *)
      val doc2 = Word8Vector.concat [
        Byte.stringToBytes "<head><meta charset='windows-1252'></head><p>",
        Word8Vector.fromList [0wx80],
        Byte.stringToBytes "</p>"
      ]
      val txt2 = collectChars (HtmlStream.fromBytes cfg doc2)
      val () = check ("single-quoted windows-1252 meta", txt2 = "\226\130\172")

      (* http-equiv="Content-Type" content="text/html; charset=windows-1252" *)
      val doc3 = Word8Vector.concat [
        Byte.stringToBytes "<head><meta http-equiv=\"Content-Type\" content=\"text/html; charset=windows-1252\"></head><p>",
        Word8Vector.fromList [0wx80],
        Byte.stringToBytes "</p>"
      ]
      val txt3 = collectChars (HtmlStream.fromBytes cfg doc3)
      val () = check ("http-equiv content-type prescan", txt3 = "\226\130\172")

      (* Commented-out meta is ignored *)
      val doc4 = Word8Vector.concat [
        Byte.stringToBytes "<head><!-- <meta charset=\"windows-1252\"> --><meta charset=\"utf-8\"></head><p>",
        Byte.stringToBytes "\226\130\172",
        Byte.stringToBytes "</p>"
      ]
      val txt4 = collectChars (HtmlStream.fromBytes cfg doc4)
      val () = check ("commented meta ignored", txt4 = "\226\130\172")

      (* UTF-16 in meta maps to UTF-8 per WHATWG §13.2.3.2 rule *)
      val doc5 = Byte.stringToBytes "<head><meta charset=\"utf-16\"></head><p>hello</p>"
      val txt5 = collectChars (HtmlStream.fromBytes cfg doc5)
      val () = check ("utf-16 in meta maps to utf-8", txt5 = "hello")
    in
      ()
    end

  fun testFallbackAndConfigOverride () =
    let
      val defaultCfg = HtmlConfig.default

      (* Document with byte 0x80 and no meta *)
      val plainDoc = Word8Vector.concat [
        Byte.stringToBytes "<p>",
        Word8Vector.fromList [0wx80],
        Byte.stringToBytes "</p>"
      ]

      (* Default fallback UTF-8: 0x80 is invalid lead byte, decoded as replacement char U+FFFD *)
      val txt1 = collectChars (HtmlStream.fromBytes defaultCfg plainDoc)
      val () = check ("default fallback utf-8 replacement", txt1 = "\239\191\189")

      (* Custom fallback encoding: windows-1252 *)
      val customCfg = HtmlConfig.withFallbackEncoding WhatwgEncoding.Windows1252 defaultCfg
      val txt2 = collectChars (HtmlStream.fromBytes customCfg plainDoc)
      val () = check ("custom fallback windows-1252 euro", txt2 = "\226\130\172")

      (* Explicit transport encoding overrides sniffing:
         Even if meta says utf-8, explicit transport windows-1252 takes precedence *)
      val overrideCfg = HtmlConfig.withEncoding (SOME WhatwgEncoding.Windows1252) defaultCfg
      val docWithMeta = Word8Vector.concat [
        Byte.stringToBytes "<head><meta charset=\"utf-8\"></head><p>",
        Word8Vector.fromList [0wx80],
        Byte.stringToBytes "</p>"
      ]
      val txt3 = collectChars (HtmlStream.fromBytes overrideCfg docWithMeta)
      val () = check ("explicit transport encoding overrides meta", txt3 = "\226\130\172")
    in
      ()
    end

  val tests =
    Test.describe "html/encoding_sniff"
      [Test.it "bom-sniffing" testBomSniffing,
       Test.it "meta-prescan" testMetaPrescan,
       Test.it "fallback-and-override" testFallbackAndConfigOverride]
end

structure HtmlEncodingSniffTestsMain = Main (struct val name = "html/encoding_sniff" val tests = HtmlEncodingSniffTests.tests end)
val () = HtmlEncodingSniffTestsMain.main ()
