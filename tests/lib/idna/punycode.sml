(* libraries: test/unit unicode *)
(* Punycode: all 19 official RFC 3492 section 7.1 sample strings (A-S),
   case-insensitive decoding, edge cases, overflow rejection, and DoS limits. *)
structure IdnaPunycodeSuite =
struct
  val check = Expect.that

  fun raisesKind (label, want, f) =
    Expect.raises (label, fn Punycode.PunycodeError (k, _) => k = want | _ => false, f)

  (* All 19 official test vectors from RFC 3492 section 7.1 (A through S) *)
  fun rfc3492Vectors () =
    let
      val vectors : (string * int list * string) list = [
        ("A Arabic (Egyptian)",
         [0x0644, 0x064A, 0x0647, 0x0645, 0x0627, 0x0628, 0x062A, 0x0643, 0x0644, 0x0645,
          0x0648, 0x0634, 0x0639, 0x0631, 0x0628, 0x064A, 0x061F],
         "egbpdaj6bu4bxfgehfvwxn"),
        ("B Chinese (simplified)",
         [0x4ED6, 0x4EEC, 0x4E3A, 0x4EC0, 0x4E48, 0x4E0D, 0x8BF4, 0x4E2D, 0x6587],
         "ihqwcrb4cv8a8dqg056pqjye"),
        ("C Chinese (traditional)",
         [0x4ED6, 0x5011, 0x7232, 0x4EC0, 0x9EBD, 0x4E0D, 0x8AAA, 0x4E2D, 0x6587],
         "ihqwctvzc91f659drss3x8bo0yb"),
        ("D Czech",
         [0x0050, 0x0072, 0x006F, 0x010D, 0x0070, 0x0072, 0x006F, 0x0073, 0x0074, 0x011B,
          0x006E, 0x0065, 0x006D, 0x006C, 0x0075, 0x0076, 0x00ED, 0x010D, 0x0065, 0x0073,
          0x006B, 0x0079],
         "Proprostnemluvesky-uyb24dma41a"),
        ("E Hebrew",
         [0x05DC, 0x05DE, 0x05D4, 0x05D4, 0x05DD, 0x05E4, 0x05E9, 0x05D5, 0x05D8, 0x05DC,
          0x05D0, 0x05DE, 0x05D3, 0x05D1, 0x05E8, 0x05D9, 0x05DD, 0x05E2, 0x05D1, 0x05E8,
          0x05D9, 0x05EA],
         "4dbcagdahymbxekheh6e0a7fei0b"),
        ("F Hindi (Devanagari)",
         [0x092F, 0x0939, 0x0932, 0x094B, 0x0917, 0x0939, 0x093F, 0x0928, 0x094D, 0x0926,
          0x0940, 0x0915, 0x094D, 0x092F, 0x094B, 0x0902, 0x0928, 0x0939, 0x0940, 0x0902,
          0x092C, 0x094B, 0x0932, 0x0938, 0x0915, 0x0924, 0x0947, 0x0939, 0x0948, 0x0902],
         "i1baa7eci9glrd9b2ae1bj0hfcgg6iyaf8o0a1dig0cd"),
        ("G Japanese (kanji and hiragana)",
         [0x306A, 0x305C, 0x307F, 0x3093, 0x306A, 0x65E5, 0x672C, 0x8A9E, 0x3092, 0x8A71,
          0x3057, 0x3066, 0x304F, 0x308C, 0x306A, 0x3044, 0x306E, 0x304B],
         "n8jok5ay5dzabd5bym9f0cm5685rrjetr6pdxa"),
        ("H Korean (Hangul syllables)",
         [0xC138, 0xACC4, 0xC758, 0xBAA8, 0xB4E0, 0xC0AC, 0xB78C, 0xB4E4, 0xC774, 0xD55C,
          0xAD6D, 0xC5B4, 0xB97C, 0xC774, 0xD574, 0xD55C, 0xB2E4, 0xBA74, 0xC5BC, 0xB9C8,
          0xB098, 0xC88B, 0xC744, 0xAE4C],
         "989aomsvi5e83db1d2a355cv1e0vak1dwrv93d5xbh15a0dt30a5jpsd879ccm6fea98c"),
        ("I Russian (Cyrillic)",
         [0x043F, 0x043E, 0x0447, 0x0435, 0x043C, 0x0443, 0x0436, 0x0435, 0x043E, 0x043D,
          0x0438, 0x043D, 0x0435, 0x0433, 0x043E, 0x0432, 0x043E, 0x0440, 0x044F, 0x0442,
          0x043F, 0x043E, 0x0440, 0x0443, 0x0441, 0x0441, 0x043A, 0x0438],
         "b1abfaaepdrnnbgefbadotcwatmq2g4l"),
        ("J Spanish",
         [0x0050, 0x006F, 0x0072, 0x0071, 0x0075, 0x00E9, 0x006E, 0x006F, 0x0070, 0x0075,
          0x0065, 0x0064, 0x0065, 0x006E, 0x0073, 0x0069, 0x006D, 0x0070, 0x006C, 0x0065,
          0x006D, 0x0065, 0x006E, 0x0074, 0x0065, 0x0068, 0x0061, 0x0062, 0x006C, 0x0061,
          0x0072, 0x0065, 0x006E, 0x0045, 0x0073, 0x0070, 0x0061, 0x00F1, 0x006F, 0x006C],
         "PorqunopuedensimplementehablarenEspaol-fmd56a"),
        ("K Vietnamese",
         [0x0054, 0x1EA1, 0x0069, 0x0073, 0x0061, 0x006F, 0x0068, 0x1ECD, 0x006B, 0x0068,
          0x00F4, 0x006E, 0x0067, 0x0074, 0x0068, 0x1EC3, 0x0063, 0x0068, 0x1EC9, 0x006E,
          0x00F3, 0x0069, 0x0074, 0x0069, 0x1EBF, 0x006E, 0x0067, 0x0056, 0x0069, 0x1EC7,
          0x0074],
         "TisaohkhngthchnitingVit-kjcr8268qyxafd2f1b9g"),
        ("L 3nen B-gumi Kinpachi-sensei",
         [0x0033, 0x5E74, 0x0042, 0x7D44, 0x91D1, 0x516B, 0x5148, 0x751F],
         "3B-ww4c5e180e575a65lsy2b"),
        ("M Amuro Namie with SUPER MONKEYS",
         [0x5B89, 0x5BA4, 0x5948, 0x7F8E, 0x6075, 0x002D, 0x0077, 0x0069, 0x0074, 0x0068,
          0x002D, 0x0053, 0x0055, 0x0050, 0x0045, 0x0052, 0x002D, 0x004D, 0x004F, 0x004E,
          0x004B, 0x0045, 0x0059, 0x0053],
         "-with-SUPER-MONKEYS-pc58ag80a8qai00g7n9n"),
        ("N Hello-Another-Way",
         [0x0048, 0x0065, 0x006C, 0x006C, 0x006F, 0x002D, 0x0041, 0x006E, 0x006F, 0x0074,
          0x0068, 0x0065, 0x0072, 0x002D, 0x0057, 0x0061, 0x0079, 0x002D, 0x305D, 0x308C,
          0x305E, 0x308C, 0x306E, 0x5834, 0x6240],
         "Hello-Another-Way--fc4qua05auwb3674vfr0b"),
        ("O Hitotsu Yane no Shita 2",
         [0x3072, 0x3068, 0x3064, 0x5C4B, 0x6839, 0x306E, 0x4E0B, 0x0032],
         "2-u9tlzr9756bt3uc0v"),
        ("P Maji de Koi suru 5-byou mae",
         [0x004D, 0x0061, 0x006A, 0x0069, 0x3067, 0x004B, 0x006F, 0x0069, 0x3059, 0x308B,
          0x0035, 0x79D2, 0x524D],
         "MajiKoi5-783gue6qz075azm5e"),
        ("Q Pafii de Runba",
         [0x30D1, 0x30D5, 0x30A3, 0x30FC, 0x0064, 0x0065, 0x30EB, 0x30F3, 0x30D0],
         "de-jg4avhby1noc0d"),
        ("R Sono Supiido de",
         [0x305D, 0x306E, 0x30B9, 0x30D4, 0x30FC, 0x30C9, 0x3067],
         "d9juau41awczczp"),
        ("S -> $1.00 <-",
         [0x002D, 0x003E, 0x0020, 0x0024, 0x0031, 0x002E, 0x0030, 0x0030, 0x0020, 0x003C, 0x002D],
         "-> $1.00 <--")
      ]
    in
      List.app (fn (name, cps, wantEnc) =>
        let
          val utf8 = Utf8.implode cps
          val enc = Punycode.encode utf8
          val dec = Punycode.decode wantEnc
          val decCodes = Punycode.decodeCodes wantEnc
        in
          Expect.eq (fn s => s) ("encode " ^ name, wantEnc, fn () => enc);
          Expect.eq (fn s => s) ("decode " ^ name, utf8, fn () => dec);
          check ("decodeCodes " ^ name, decCodes = cps)
        end) vectors
    end

  fun edgeAndErrorChecks () =
    let
      val () = check ("empty encode/decode", Punycode.encode "" = "" andalso Punycode.decode "" = "")
      val () = check ("all basic encode/decode", Punycode.encode "abc" = "abc-" andalso Punycode.decode "abc-" = "abc")
      val () = check ("mixed case decode preserves basic case, decodes digits CI",
                      Punycode.decode "BCHER-KVA" = "B\195\188CHER"
                      andalso Punycode.decode "bcher-KVA" = "b\195\188cher")
      val () = check ("supplementary plane U+1F600",
                      let val s = Utf8.encode 0x1F600
                      in Punycode.decode (Punycode.encode s) = s end)
      val () = check ("max scalar U+10FFFF",
                      let val s = Utf8.encode 0x10FFFF
                      in Punycode.decode (Punycode.encode s) = s end)
      val () = check ("encodeOpt/decodeOpt",
                      Punycode.encodeOpt "\226\152\149" = SOME "53h"
                      andalso Punycode.decodeOpt "53h" = SOME "\226\152\149"
                      andalso Punycode.decodeOpt "0" = NONE)
      val () = raisesKind ("invalid utf-8 encode", Punycode.InvalidUtf8,
                           fn () => Punycode.encode "\255")
      val () = raisesKind ("non-scalar surrogate encodeCodes", Punycode.NonScalarCodePoint,
                           fn () => Punycode.encodeCodes [0xD800])
      val () = raisesKind ("non-scalar > 0x10FFFF encodeCodes", Punycode.NonScalarCodePoint,
                           fn () => Punycode.encodeCodes [0x110000])
      val () = raisesKind ("non-ascii decode", Punycode.NonAsciiInput,
                           fn () => Punycode.decode "bcher-\195\188")
      val () = raisesKind ("invalid digit decode", Punycode.InvalidDigit,
                           fn () => Punycode.decode "bcher-!@#")
      val () = raisesKind ("truncated varint decode", Punycode.TruncatedCodePoint,
                           fn () => Punycode.decode "0")
      val () = raisesKind ("32-bit overflow decode", Punycode.Overflow,
                           fn () => Punycode.decode "999999999999999")
      val () = raisesKind ("non-scalar decoded code point", Punycode.NonScalarCodePoint,
                           fn () => Punycode.decode "00000a")
      val () = raisesKind ("output limit exceeded", Punycode.OutputLimitExceeded,
                           fn () => Punycode.decodeWithLimit 3 "bcher-kva")
      val () = raisesKind ("leading delimiter '-' invalid", Punycode.InvalidDigit,
                           fn () => Punycode.decode "-")
      val () = raisesKind ("leading delimiter '-kva' invalid", Punycode.InvalidDigit,
                           fn () => Punycode.decode "-kva")
      val () = check ("double hyphen '--' decodes to '-'",
                      Punycode.encode "-" = "--" andalso Punycode.decode "--" = "-")
      val () = raisesKind ("surrogate U+D800 decode rejected", Punycode.NonScalarCodePoint,
                           fn () => Punycode.decode "ib9b")
      val () = raisesKind ("surrogate U+DFFF decode rejected", Punycode.NonScalarCodePoint,
                           fn () => Punycode.decode "zy0c")
      val () = raisesKind ("past max scalar U+110000 decode rejected", Punycode.NonScalarCodePoint,
                           fn () => Punycode.decode "en32g")
      val () = check ("exact max scalar U+10FFFF decodes from dn32g",
                      Punycode.decodeCodes "dn32g" = [0x10FFFF])
      val () = raisesKind ("exact 32-bit overflow on i (0x80000000)", Punycode.Overflow,
                           fn () => Punycode.decode "x416146o")
      val () = raisesKind ("exact 32-bit overflow on n+inc (i=0x7FFFFFFF)", Punycode.Overflow,
                           fn () => Punycode.decode "w416146o")
      val () = raisesKind ("below 32-bit overflow but non-scalar (n=0x7FFFFFFF)", Punycode.NonScalarCodePoint,
                           fn () => Punycode.decode "8016146o")
      val () = check ("zero/negative decodeCodesWithLimit on empty succeeds, non-empty fails",
                      Punycode.decodeCodesWithLimit 0 "" = []
                      andalso Punycode.decodeCodesWithLimit ~5 "" = [])
      val () = raisesKind ("zero decodeCodesWithLimit rejects basic char", Punycode.OutputLimitExceeded,
                           fn () => Punycode.decodeCodesWithLimit 0 "a-")
      val () = raisesKind ("zero decodeCodesWithLimit rejects extended char", Punycode.OutputLimitExceeded,
                           fn () => Punycode.decodeCodesWithLimit 0 "53h")
      val () = check ("large O(n log n) Fenwick encode & AVL decode roundtrip (500 distinct scalars)",
                      let
                        val bigCps =
                          List.tabulate (500, fn i =>
                            if i mod 5 = 0 then 0x61 + (i mod 26)
                            else 0x4E00 + ((i * 73) mod 1000))
                        val enc = Punycode.encodeCodes bigCps
                        val dec = Punycode.decodeCodes enc
                      in
                        String.size enc > 256 andalso dec = bigCps
                      end)
      val () = check ("large adversarial reverse-ordered encode & AVL pos=0 decode (500 scalars)",
                      let
                        val revCps = List.tabulate (500, fn i => 0x5200 - i)
                        val enc = Punycode.encodeCodes revCps
                        val dec = Punycode.decodeCodes enc
                      in
                        String.size enc > 256 andalso dec = revCps
                      end)
      val () = check ("errorToString non-empty",
                      List.all (fn k => size (Punycode.errorToString k) > 0)
                        [Punycode.InvalidUtf8, Punycode.NonScalarCodePoint,
                         Punycode.InvalidDigit, Punycode.NonAsciiInput,
                         Punycode.TruncatedCodePoint, Punycode.Overflow,
                         Punycode.OutputLimitExceeded])
    in
      ()
    end

  val tests =
    Test.describe "idna/punycode"
      [Test.it "rfc3492-section-7.1-vectors" rfc3492Vectors,
       Test.it "edges-and-errors" edgeAndErrorChecks]
end

structure IdnaPunycodeMain = Main (struct val name = "idna/punycode" val tests = IdnaPunycodeSuite.tests end)
val () = IdnaPunycodeMain.main ()
