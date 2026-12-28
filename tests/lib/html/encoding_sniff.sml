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
      val customCfg = HtmlConfig.withFallbackEncoding Encoding.Windows1252 defaultCfg
      val txt2 = collectChars (HtmlStream.fromBytes customCfg plainDoc)
      val () = check ("custom fallback windows-1252 euro", txt2 = "\226\130\172")

      (* Explicit transport encoding overrides sniffing:
         Even if meta says utf-8, explicit transport windows-1252 takes precedence *)
      val overrideCfg = HtmlConfig.withEncoding (SOME Encoding.Windows1252) defaultCfg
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

  (* Changing the encoding while parsing (WHATWG 13.2.3.4): a <meta> the
     prescan did not reach, met while the confidence is tentative, re-parses
     the document from the start in the encoding it names. *)
  fun testLateMetaReparse () =
    let
      val pad = "<!--" ^ CharVector.tabulate (1100, fn _ => #"-") ^ "-->"
      fun bytes parts = Word8Vector.concat parts
      fun s str = Byte.stringToBytes str
      fun b ws = Word8Vector.fromList ws
      fun parse cfg v = Html.parseBytes cfg v
      fun bodyText (d : Html.document) =
        case Html.bodyElement d of SOME e => Html.elementText e | NONE => ""
      val cfg = HtmlConfig.default

      val d1 = parse cfg (bytes [s ("<head>" ^ pad ^ "<meta charset=\"windows-1251\"></head><p>"), b [0wxE0], s "</p>"])
      val () = check ("late meta re-parses in the named encoding", #encoding d1 = Encoding.Windows1251)
      val () = check ("late meta: body decoded as windows-1251", bodyText d1 = "\208\176")

      val d2 = parse cfg (bytes [s "<head><title>", b [0wxE9], s ("</title>" ^ pad ^ "<meta charset=windows-1252></head>")])
      val () = check ("bytes before the late meta are decoded again",
                      #encoding d2 = Encoding.Windows1252 andalso Html.titleText d2 = SOME "\195\169")

      val d3 = parse cfg (bytes [s ("<head>" ^ pad ^ "<meta charset=utf-8></head><p>"), b [0wxC3, 0wxA9], s "</p>"])
      val () = check ("late meta naming the current encoding changes nothing",
                      #encoding d3 = Encoding.Utf8 andalso bodyText d3 = "\195\169")

      val cfg1252 = HtmlConfig.withFallbackEncoding Encoding.Windows1252 cfg
      val d4 = parse cfg1252 (bytes [s ("<head>" ^ pad ^ "<meta charset=utf-16></head><p>"), b [0wxC3, 0wxA9], s "</p>"])
      val () = check ("late meta naming UTF-16 switches to UTF-8",
                      #encoding d4 = Encoding.Utf8 andalso bodyText d4 = "\195\169")

      val d5 = parse cfg (bytes [s ("<head>" ^ pad ^ "<meta charset=x-user-defined></head><p>"), b [0wxE9], s "</p>"])
      val () = check ("late meta naming x-user-defined switches to windows-1252",
                      #encoding d5 = Encoding.Windows1252 andalso bodyText d5 = "\195\169")

      val d6 = parse cfg (bytes [s ("<head>" ^ pad ^ "<meta http-equiv=\"Content-Type\" \
                                                  \content=\"text/html; charset=koi8-r\"></head>")])
      val () = check ("late http-equiv meta re-parses", #encoding d6 = Encoding.Koi8R)

      val d7 = parse (HtmlConfig.withAllowMetaEncodingChange false cfg)
                     (bytes [s ("<head>" ^ pad ^ "<meta charset=\"windows-1251\"></head><p>"), b [0wxE0], s "</p>"])
      val () = check ("withAllowMetaEncodingChange false keeps the sniffed encoding",
                      #encoding d7 = Encoding.Utf8 andalso bodyText d7 = "\239\191\189")

      val d8 = parse cfg (bytes [b [0wxEF, 0wxBB, 0wxBF], s ("<head>" ^ pad ^ "<meta charset=\"windows-1251\"></head><p>"),
                                 b [0wxC3, 0wxA9], s "</p>"])
      val () = check ("a BOM makes the encoding certain",
                      #encoding d8 = Encoding.Utf8 andalso bodyText d8 = "\195\169")

      val d9 = parse (HtmlConfig.withEncoding (SOME Encoding.Windows1252) cfg)
                     (bytes [s ("<head>" ^ pad ^ "<meta charset=\"windows-1251\"></head><p>"), b [0wxE9], s "</p>"])
      val () = check ("a transport encoding is certain",
                      #encoding d9 = Encoding.Windows1252 andalso bodyText d9 = "\195\169")

      val d10 = Html.parse ("<head>" ^ pad ^ "<meta charset=\"windows-1251\"></head><p>\195\169</p>")
      val () = check ("string input is never re-parsed", bodyText d10 = "\195\169")

      val d11 = parse cfg (bytes [s ("<head>" ^ pad ^ "<meta charset=\"bogus\" http-equiv=\"Content-Type\" \
                                     \content=\"text/html; charset=koi8-r\"></head>")])
      val () = check ("late meta with unknown charset falls back to http-equiv content-type",
                      #encoding d11 = Encoding.Koi8R)
    in
      ()
    end

  (* Cases of the html5lib-tests encoding suite (encoding/tests1.dat,
     tests2.dat) that the prescan once got wrong (WHATWG 13.2.3.2). *)
  fun testPrescanDetails () =
    let
      val cfg = HtmlConfig.withFallbackEncoding Encoding.Windows1252 HtmlConfig.default
      fun encOf str = #encoding (Html.parseBytes cfg (Byte.stringToBytes str))
      val w1252 = Encoding.Windows1252
      val l2 = Encoding.fromWhatwgLabel "iso-8859-2"
    in
      check ("http-equiv value must be exactly content-type",
             encOf "<!DOCTYPE HTML>\n<meta http-equiv=\"Content-Type \" content=\"text/html; charset=iso8859-2\">\n" = w1252);
      check ("a '>' inside a quoted attribute of another tag does not end it",
             encOf "<!DOCTYPE HTML>\n<head></head><p title=\"x>\n<meta test=x\" charset=iso8859-2>\n<p>\"</p>\n" = w1252);
      check ("an unquoted '>' inside another tag's attribute",
             encOf "<!DOCTYPE HTML>\n<head></head><p title=\"x>\n<meta test=x charset=iso8859-2>\n<p>\"</p>\n" = w1252);
      check ("a <meta> that runs off the end of the input is not used",
             encOf "<meta charset=euc-jp\n" = w1252);
      check ("an unmatched quote in content gives nothing",
             encOf "<meta http-equiv=\"Content-Type\" content=\"text/html; charset='utf-8\">\n" = w1252);
      check ("a quote that swallows the next tag gives nothing",
             encOf "<meta http-equiv=\"Content-Type<meta charset=\"utf-8\">\n" = w1252);
      check ("<!--> is a complete comment",
             Option.valOf l2 = encOf "<!--><meta charset=iso8859-2>");
      check ("an XML declaration names the encoding",
             Option.valOf l2 = encOf "<?xml version=\"1.0\" encoding=\"iso-8859-2\"?><p>");
      check ("an XML declaration's UTF-16 means UTF-8",
             Encoding.Utf8 = encOf "<?xml version=\"1.0\" encoding=\"utf-16\"?><p>");
      check ("a <meta> wins over an XML declaration",
             Option.valOf l2 = encOf "<?xml version=\"1.0\" encoding=\"koi8-r\"?><meta charset=iso8859-2>");
      check ("UTF-16LE XML declaration bytes",
             Encoding.Utf16LE =
               #encoding (Html.parseBytes cfg (Word8Vector.fromList [0wx3C, 0wx0, 0wx3F, 0wx0, 0wx78, 0wx0, 0wx6D, 0wx0])));
      check ("a BOM beats a transport encoding",
             Encoding.Utf8 =
               #encoding (Html.parseBytes (HtmlConfig.withEncoding (SOME w1252) cfg)
                            (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx61])));
      check ("invalid charset attr after valid http-equiv does not clobber encoding",
             Encoding.Windows1251 =
               encOf "<meta http-equiv=\"content-type\" content=\"text/html; charset=windows-1251\" charset=\"bogus\">");
      check ("invalid charset attr before valid http-equiv falls through",
             Encoding.Windows1251 =
               encOf "<meta charset=\"bogus\" http-equiv=\"content-type\" content=\"text/html; charset=windows-1251\">");
      check ("unclosed XML declaration quote does not scan past > into body",
             w1252 = encOf "<?xml encoding=\"bogus><p title=\"koi8-r\">")
    end

  val tests =
    Test.describe "html/encoding_sniff"
      [Test.it "bom-sniffing" testBomSniffing,
       Test.it "meta-prescan" testMetaPrescan,
       Test.it "fallback-and-override" testFallbackAndConfigOverride,
       Test.it "late-meta-reparse" testLateMetaReparse,
       Test.it "prescan-details" testPrescanDetails]
end

structure HtmlEncodingSniffTestsMain = Main (struct val name = "html/encoding_sniff" val tests = HtmlEncodingSniffTests.tests end)
val () = HtmlEncodingSniffTestsMain.main ()
