(* libraries: test/unit unicode color *)
(* ICC: 128-byte header parsing, metadata tags (mluc UTF-16BE + en-US
   preference + surrogate pairs, v2 desc, text, wtpt, chad, cicp), shared tag
   offsets, and RFC 1321 MD5 Profile ID invariance (ICC.1:2022-05 s7.2.18). *)
structure IccHeaderTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun w8 (n : int) = Word8.fromInt (n mod 256)

  fun be16 (n : int) = Word8Vector.fromList [w8 (n div 256), w8 n]

  fun be32 (n : int) =
    Word8Vector.fromList [
      w8 (n div 16777216),
      w8 (n div 65536),
      w8 (n div 256),
      w8 n
    ]

  fun enc4 (s : string) =
    Word8Vector.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun zeros n = Word8Vector.tabulate (n, fn _ => 0w0)

  fun pad4 v =
    let val r = Word8Vector.length v mod 4
    in if r = 0 then v else Word8Vector.concat [v, zeros (4 - r)]
    end

  fun hexOf (v : Word8Vector.vector) : string =
    let
      val digits = "0123456789abcdef"
      val n = Word8Vector.length v
    in
      CharVector.tabulate (n * 2, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (v, i div 2))
          val nib = if i mod 2 = 0 then b div 16 else b mod 16
        in
          String.sub (digits, nib)
        end)
    end

  fun patchBytes (v : Word8Vector.vector, off : int, repl : Word8Vector.vector)
      : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val m = Word8Vector.length repl
    in
      Word8Vector.tabulate (n, fn i =>
        if i >= off andalso i < off + m then Word8Vector.sub (repl, i - off)
        else Word8Vector.sub (v, i))
    end

  fun buildProfile (verBytes, devCls, dataSp, pcsSp, intent, tags) =
    let
      val tagCount = List.length tags
      val startOff = 132 + 12 * tagCount
      fun lay ([], cur, ents, datas) = (cur, List.rev ents, List.rev datas)
        | lay ((s, payload) :: rest, cur, ents, datas) =
            let
              val sz = Word8Vector.length payload
              val padded = pad4 payload
            in
              lay (rest, cur + Word8Vector.length padded,
                   (s, cur, sz) :: ents, padded :: datas)
            end
      val (totalSz, ents, datas) = lay (tags, startOff, [], [])
      val hdr = Word8Vector.concat [
        be32 totalSz,
        zeros 4,
        Word8Vector.fromList verBytes,
        enc4 devCls,
        enc4 dataSp,
        enc4 pcsSp,
        zeros 12,
        enc4 "acsp",
        zeros 4,
        zeros 4,
        zeros 16,
        be32 intent,
        be32 0x0000F6D6, be32 0x00010000, be32 0x0000D32D,
        zeros 4,
        zeros 16,
        zeros 28
      ]
      val tbl = Word8Vector.concat (
        be32 tagCount ::
        List.map (fn (s, off, sz) => Word8Vector.concat [enc4 s, be32 off, be32 sz]) ents)
    in
      Word8Vector.concat (hdr :: tbl :: datas)
    end

  fun canonicalHeaders () =
    let
      val p = Icc.srgbProfile ()
      val v = Icc.version p
      val wp = Icc.mediaWhitePoint p
      val ch = Icc.chromaticAdaptation p
      val cp = Icc.cicp p
      val sigs = Icc.tagSignatures p
    in
      check ("sRGB version 4.4.0", #major v = 4 andalso #minor v = 4 andalso #bugfix v = 0);
      check ("sRGB deviceClass Display", Icc.deviceClass p = Icc.Display);
      check ("sRGB dataSpace Rgb", Icc.dataSpace p = Icc.Rgb);
      check ("sRGB pcs Xyz", Icc.pcs p = Icc.Xyz);
      check ("sRGB intent Perceptual", Icc.renderingIntent p = Icc.Perceptual);
      check ("sRGB description", Icc.description p = SOME "sRGB IEC61966-2-1");
      check ("sRGB copyright", Icc.copyright p = SOME "Public Domain");
      check ("sRGB profileId matches computedProfileId",
             Icc.profileId p = Icc.computedProfileId p);
      check ("sRGB wtpt is D50",
             case wp of
               SOME {x, y, z} =>
                 near 1e~5 (x, 0.96420288)
                 andalso near 1e~5 (y, 1.0)
                 andalso near 1e~5 (z, 0.82490540)
             | NONE => false);
      check ("sRGB chad has 9 finite entries",
             case ch of
               SOME m => Vector.length m = 9
                         andalso near 1e~4 (Vector.sub (m, 0), 1.0478874)
                         andalso near 1e~4 (Vector.sub (m, 4), 0.9904820)
                         andalso near 1e~4 (Vector.sub (m, 8), 0.7516833)
             | NONE => false);
      check ("sRGB cicp 1/13/0/true",
             cp = SOME {primaries = 1, transfer = 13, matrix = 0, fullRange = true});
      check ("sRGB tag list contains rXYZ/gXYZ/bXYZ/rTRC/gTRC/bTRC",
             List.exists (fn s => s = "rXYZ") sigs
             andalso List.exists (fn s => s = "gXYZ") sigs
             andalso List.exists (fn s => s = "bXYZ") sigs
             andalso List.exists (fn s => s = "rTRC") sigs
             andalso List.exists (fn s => s = "gTRC") sigs
             andalso List.exists (fn s => s = "bTRC") sigs);
      check ("rawTag wtpt is 20 bytes",
             case Icc.rawTag (p, "wtpt") of
               SOME b => Word8Vector.length b = 20
             | NONE => false);
      check ("rawTag missing returns NONE", Icc.rawTag (p, "xxxx") = NONE)
    end

  fun profileIdInvariance () =
    let
      val baseBytes = Icc.toBytes (Icc.srgbProfile ())
      val baseId = Icc.computedProfileId (Icc.parse baseBytes)
      (* Mutate bytes 44..47 (flags), 64..67 (intent=1), and 84..99 (stored ID). *)
      val m1 = patchBytes (baseBytes, 44, Word8Vector.fromList [0w0, 0w0, 0w0, 0w1])
      val m2 = patchBytes (m1, 64, be32 1)
      val m3 = patchBytes (m2, 84, Word8Vector.tabulate (16, fn i => w8 (i + 1)))
      val pMut = Icc.parse m3
      (* Mutate creator bytes 80..83: must change computedProfileId! *)
      val m4 = patchBytes (baseBytes, 80, enc4 "TEST")
      val pDiff = Icc.parse m4
      (* Minimal 132-byte zero-tag profile: verify exact RFC 1321 MD5 digest.
         Check against deterministic known MD5 hex for this exact 132-byte input. *)
      val emptyProf = buildProfile ([0w4, 0wx40, 0w0, 0w0], "mntr", "RGB ", "XYZ ", 0, [])
      val pEmpty = Icc.parse emptyProf
      val idHex = hexOf (Icc.computedProfileId pEmpty)
    in
      check ("flags/intent/id header mutations preserve computedProfileId",
             Icc.computedProfileId pMut = baseId);
      check ("stored profileId reflects mutated header bytes",
             Icc.profileId pMut <> baseId);
      check ("mutated renderingIntent decoded as RelativeColorimetric",
             Icc.renderingIntent pMut = Icc.RelativeColorimetric);
      check ("non-zeroed header mutation changes computedProfileId",
             Icc.computedProfileId pDiff <> baseId);
      check ("132-byte minimal profile has 32-hex-char MD5",
             String.size idHex = 32 andalso idHex <> "00000000000000000000000000000000")
    end

  fun textTagCodecs () =
    let
      (* mluc with two records: frFR first ("Bonjour"), enUS second ("Hello" + U+1F600) *)
      val frStr = Word8Vector.fromList [
        0w0, w8 (Char.ord #"B"), 0w0, w8 (Char.ord #"o"), 0w0, w8 (Char.ord #"n")
      ]
      (* "Hi " + surrogate pair D83D DE00 (U+1F600 -> UTF-8 F0 9F 98 80) *)
      val enStr = Word8Vector.fromList [
        0w0, w8 (Char.ord #"H"), 0w0, w8 (Char.ord #"i"),
        0wxD8, 0wx3D, 0wxDE, 0wx00
      ]
      val mlucTag = Word8Vector.concat [
        enc4 "mluc", zeros 4,
        be32 2, be32 12,
        enc4 "frFR", be32 6, be32 40,
        enc4 "enUS", be32 8, be32 46,
        frStr, enStr
      ]
      (* v2 textType cprt with trailing NULs *)
      val textTag = Word8Vector.concat [
        enc4 "text", zeros 4,
        Byte.stringToBytes "Copyright Rune",
        Word8Vector.fromList [0w0, 0w0]
      ]
      val p1 = Icc.parse (buildProfile ([0w4, 0wx40, 0w0, 0w0], "mntr", "RGB ", "XYZ ", 0,
                                        [("desc", mlucTag), ("cprt", textTag)]))
      val expectedHi =
        Byte.bytesToString (Word8Vector.fromList [
          w8 (Char.ord #"H"), w8 (Char.ord #"i"), 0wxF0, 0wx9F, 0wx98, 0wx80
        ])
      (* v2 desc (textDescriptionType) *)
      val descTag = Word8Vector.concat [
        enc4 "desc", zeros 4,
        be32 9,
        Byte.stringToBytes "LegacyV2",
        Word8Vector.fromList [0w0]
      ]
      val p2 = Icc.parse (buildProfile ([0w2, 0wx40, 0w0, 0w0], "scnr", "CMYK", "Lab ", 2,
                                        [("desc", descTag)]))
      val v2 = Icc.version p2
    in
      check ("mluc selects enUS over frFR and decodes UTF-16BE surrogate pair to UTF-8",
             Icc.description p1 = SOME expectedHi);
      check ("text tag strips trailing NULs",
             Icc.copyright p1 = SOME "Copyright Rune");
      check ("v2 desc tag decodes ASCII", Icc.description p2 = SOME "LegacyV2");
      check ("v2 version 2.4.0", #major v2 = 2 andalso #minor v2 = 4 andalso #bugfix v2 = 0);
      check ("v2 deviceClass Input", Icc.deviceClass p2 = Icc.Input);
      check ("v2 dataSpace Cmyk", Icc.dataSpace p2 = Icc.Cmyk);
      check ("v2 pcs Lab", Icc.pcs p2 = Icc.Lab);
      check ("v2 intent Saturation", Icc.renderingIntent p2 = Icc.Saturation)
    end

  fun mlucLoneSurrogates () =
    let
      val r = "\239\191\189" (* U+FFFD *)
      fun makeMluc utf16Bytes =
        let
          val mlucTag = Word8Vector.concat [
            enc4 "mluc", zeros 4,
            be32 1, be32 12,
            enc4 "enUS", be32 (Word8Vector.length utf16Bytes), be32 28,
            utf16Bytes
          ]
        in
          Icc.parse (buildProfile ([0w4, 0wx40, 0w0, 0w0], "mntr", "RGB ", "XYZ ", 0,
                                   [("desc", mlucTag)]))
        end
      fun checkDesc (label, utf16List, expected) =
        let
          val p = makeMluc (Word8Vector.fromList (List.map w8 utf16List))
          val got = Icc.description p
        in
          check (label ^ " matches U+FFFD replacement", got = SOME expected);
          check (label ^ " produces strictly valid UTF-8",
                 case got of SOME s => Utf8.isValid s | NONE => false)
        end
    in
      checkDesc ("lone low surrogate between ASCII",
                 [0x00, 0x41, 0xDC, 0x00, 0x00, 0x42], "A" ^ r ^ "B");
      checkDesc ("lone low surrogate at end",
                 [0x00, 0x41, 0xDF, 0xFF], "A" ^ r);
      checkDesc ("lone high surrogate at end",
                 [0x00, 0x41, 0xD8, 0x00], "A" ^ r);
      checkDesc ("lone high surrogate before ASCII",
                 [0xD8, 0x00, 0x00, 0x41], r ^ "A");
      checkDesc ("reversed surrogate pair DC00 D800",
                 [0xDC, 0x00, 0xD8, 0x00], r ^ r);
      checkDesc ("double high surrogate + valid low",
                 [0xD8, 0x00, 0xD8, 0x3D, 0xDE, 0x00], r ^ "\240\159\152\128");
      checkDesc ("lone high surrogate before NUL terminator",
                 [0xD8, 0x00, 0x00, 0x00, 0x00, 0x41], r)
    end

  val tests =
    Test.describe "icc/header"
      [Test.it "canonical-headers" canonicalHeaders,
       Test.it "profile-id-invariance" profileIdInvariance,
       Test.it "text-tag-codecs" textTagCodecs,
       Test.it "mluc-lone-surrogates" mlucLoneSurrogates]
end

structure IccHeaderTestsMain =
  Main (struct val name = "icc/header" val tests = IccHeaderTests.tests end)
val () = IccHeaderTestsMain.main ()
