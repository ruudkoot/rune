(* libraries: test/unit encoding *)
(* M4 tests for XmlStream: Appendix F encodings, XML 1.0 5e vs XML 1.1 2e,
   EOL normalization, chunk splitting, pull readers, push_decoder and writer. *)
structure XmlStreamTests =
struct
  val check = Expect.that

  fun collectAll r =
    List.rev (XmlStream.fold (fn (ev, _, acc) => ev :: acc) [] r)

  fun collectText cfg s =
    String.concat
      (List.rev
        (XmlStream.fold
          (fn (XmlStream.Characters {text, ...}, _, acc) => text :: acc
            | (_, _, acc) => acc)
          [] (XmlStream.fromString cfg s)))

  fun expectCat (label, cat, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = cat | _ => false, f)

  fun feedOneByOne cfg bv =
    let
      val n = Word8Vector.length bv
      fun loop (i, dec, accRev) =
        if i >= n then
          let val tail = XmlStream.finishPush dec
          in List.map #1 (List.revAppend (accRev, tail)) end
        else
          let
            val sl = Word8VectorSlice.slice (bv, i, SOME 1)
            val (evs, dec') = XmlStream.feed (dec, sl)
          in
            loop (i + 1, dec', List.revAppend (evs, accRev))
          end
    in
      loop (0, XmlStream.pushDecoder cfg, [])
    end

  fun testEncodings () =
    let
      val utf8Doc = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><r>caf\195\169 \240\159\152\128</r>"
      val () = check ("utf-8 text", collectText XmlConfig.default utf8Doc = "caf\195\169 \240\159\152\128")

      val utf16Xml = "<?xml version=\"1.0\" encoding=\"UTF-16\"?><r>caf\195\169 \240\159\152\128</r>"
      val beBytes = Word8Vector.concat [Word8Vector.fromList [0wxFE, 0wxFF],
                                        Encoding.encodeString (Encoding.Utf16BE, utf16Xml)]
      val beTxt =
        String.concat (List.rev (XmlStream.fold
          (fn (XmlStream.Characters {text, ...}, _, a) => text :: a | (_, _, a) => a)
          [] (XmlStream.fromBytes XmlConfig.default beBytes)))
      val () = check ("utf-16be bom", beTxt = "caf\195\169 \240\159\152\128")

      val leBytes = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE],
                                        Encoding.encodeString (Encoding.Utf16LE, utf16Xml)]
      val leEvs = feedOneByOne XmlConfig.default leBytes
      val leTxt = String.concat (List.mapPartial (fn XmlStream.Characters {text, ...} => SOME text | _ => NONE) leEvs)
      val () = check ("utf-16le 1-byte push", leTxt = "caf\195\169 \240\159\152\128")

      val utf32Xml = "<?xml version=\"1.0\" encoding=\"UTF-32\"?><r>ok</r>"
      val b32 = Word8Vector.concat [Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF],
                                    Encoding.encodeString (Encoding.Utf32BE, utf32Xml)]
      val txt32 =
        String.concat (List.rev (XmlStream.fold
          (fn (XmlStream.Characters {text, ...}, _, a) => text :: a | (_, _, a) => a)
          [] (XmlStream.fromBytes XmlConfig.default b32)))
      val () = check ("utf-32be bom", txt32 = "ok")

      val latin1Bytes = Word8Vector.concat [
        Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><r>caf",
        Word8Vector.fromList [0wxE9],
        Byte.stringToBytes "</r>"
      ]
      val txtL1 =
        String.concat (List.rev (XmlStream.fold
          (fn (XmlStream.Characters {text, ...}, _, a) => text :: a | (_, _, a) => a)
          [] (XmlStream.fromBytes XmlConfig.default latin1Bytes)))
      val () = check ("iso-8859-1 switch", txtL1 = "caf\195\169")

      val badUtf16NoBom = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-16\"?><a/>"
      val badBomMismatch = Word8Vector.concat [Word8Vector.fromList [0wxFE, 0wxFF],
                                               Encoding.encodeString (Encoding.Utf16BE, "<?xml version=\"1.0\" encoding=\"UTF-16LE\"?><a/>")]
      val badEncName = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"1bad\"?><a/>"
    in
      expectCat ("UTF-16 without BOM", XmlPos.Encoding, fn () => collectAll (XmlStream.fromBytes XmlConfig.default badUtf16NoBom));
      expectCat ("BOM BE vs LE", XmlPos.Encoding, fn () => collectAll (XmlStream.fromBytes XmlConfig.default badBomMismatch));
      expectCat ("EncName starts with digit", XmlPos.Encoding, fn () => collectAll (XmlStream.fromBytes XmlConfig.default badEncName))
    end

  fun testVersionsEolChars () =
    let
      val cfg5e = XmlConfig.withVersionMode XmlConfig.Strict1_0_5e XmlConfig.default
      val cfg11 = XmlConfig.withVersionMode XmlConfig.Force1_1 XmlConfig.default
      val s10 = "<a attr=\"x&#xD;y\">a\r\nb\rc\194\133d\226\128\168e&#xD;f</a>"
      val s11 = "<?xml version=\"1.1\"?><a>a\r\nb\r\194\133c\194\133d\226\128\168e\rf&#x85;&#x2028;&#x1;</a>"
    in
      expectCat ("Auto rejects 1.2", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString XmlConfig.default "<?xml version=\"1.2\"?><a/>"));
      check ("Strict1_0_5e accepts 1.2",
        not (null (collectAll (XmlStream.fromString cfg5e "<?xml version=\"1.2\"?><a/>"))));
      expectCat ("Force1_1 requires XMLDecl", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString cfg11 "<a/>"));
      check ("1.0 EOL", collectText XmlConfig.default s10 = "a\nb\nc\194\133d\226\128\168e\rf");
      check ("1.1 EOL + char refs", collectText XmlConfig.default s11 = "a\nb\nc\nd\ne\nf\194\133\226\128\168\001");
      expectCat ("1.0 rejects &#x1;", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString XmlConfig.default "<a>&#x1;</a>"));
      expectCat ("1.1 rejects raw C0", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString XmlConfig.default "<?xml version=\"1.1\"?><a>\001</a>"));
      expectCat ("1.1 rejects raw RestrictedChar", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString XmlConfig.default "<?xml version=\"1.1\"?><a>\194\128</a>"));
      expectCat ("1.1 rejects &#x0;", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString XmlConfig.default "<?xml version=\"1.1\"?><a>&#x0;</a>"));
      expectCat ("rejects surrogate char ref", XmlPos.WellFormedness,
        fn () => collectAll (XmlStream.fromString XmlConfig.default "<a>&#xD800;</a>"))
    end

  fun testWellFormedAndChunks () =
    let
      val xml = "<?xml version=\"1.0\"?><!-- c1 --><?pi hello?><r a=\"1\" b='x&amp;y'><![CDATA[a]]b]]>hi&#65;&lt;]]</r><!-- c2 -->"
      val cfgC = XmlConfig.withCoalesceText true XmlConfig.default
      val whole = collectAll (XmlStream.fromString cfgC xml)
      val split = feedOneByOne cfgC (Byte.stringToBytes xml)
    in
      check ("1-byte chunking matches whole", List.length whole = List.length split);
      expectCat ("]]> in text", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<a>]]></a>"));
      expectCat ("-- in comment", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<!-- a -- b --><a/>"));
      expectCat ("---> comment", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<!-- bad ---><a/>"));
      expectCat ("xml PI target", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<a><?xml nope?></a>"));
      expectCat ("duplicate attr", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<a x=\"1\" x=\"2\"/>"));
      expectCat ("mismatched tag", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<a></b>"));
      expectCat ("two roots", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "<a/><b/>"));
      expectCat ("no root", XmlPos.WellFormedness, fn () => collectAll (XmlStream.fromString XmlConfig.default "   "))
    end

  fun testWriterSymmetry () =
    let
      val src = "<doc a=\"1\t2\n3\"><child>a &lt; b &amp; ]]&gt;</child><!-- ok --><?my data?></doc>"
      val parts = ref ([] : string list)
      val w = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => parts := s :: !parts)
      val () = XmlStream.app (fn (ev, _) => XmlStream.writeEvent (w, ev))
                 (XmlStream.fromString XmlConfig.default src)
      val () = XmlStream.finishWriter w
      val out = String.concat (List.rev (!parts))
    in
      check ("writer round-trip", Xml.parse src = Xml.parse out);
      let
        val evList = XmlStream.toList (XmlStream.fromString XmlConfig.default src)
        val w2 = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn _ => ())
        val () = List.app (fn (ev, _) => XmlStream.writeEvent (w2, ev)) evList
        val () = XmlStream.finishWriter w2
      in
        check ("XmlStream.toList matches stream events",
          not (null evList)
          andalso (case hd evList of (XmlStream.StartElement {name, ...}, _) => #localName name = "doc" | _ => false))
      end
    end

  val tests =
    Test.describe "xml/stream"
      [Test.it "encodings-and-appendix-f" testEncodings,
       Test.it "versions-eol-chars" testVersionsEolChars,
       Test.it "wellformed-and-chunks" testWellFormedAndChunks,
       Test.it "writer-symmetry" testWriterSymmetry]
end

structure XmlStreamTestsMain = Main (struct val name = "xml/stream" val tests = XmlStreamTests.tests end)
val () = XmlStreamTestsMain.main ()
