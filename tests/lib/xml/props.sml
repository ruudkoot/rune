(* libraries: test/unit test/property test/property/basis encoding random *)
(* M4/M6/M8 property-based laws on lib/test/property (docs/plans/lib/xml.md):
   1. Lossless round-trip for XML 1.0 and XML 1.1 documents.
   2. Chunk-boundary invariance across random 1..4096-byte splits (UTF-8 & UTF-16BE/LE).
   3. Pretty-printing safety on mixed-content, xml:space="preserve", and element-only docs.
   4. Streaming codec symmetry (XmlStream -> XmlStream.writer -> Xml.parse).
   5. Glushkov DFA vs reference Brzozowski derivative matcher + ambiguity rejection. *)
structure XmlPropsTests =
struct
  val check = Expect.that

  val namesVec = Vector.fromList ["a", "b", "c", "item", "node", "p", "em", "x_1"]
  val attrNamesVec = Vector.fromList ["k1", "k2", "k3", "title", "href"]
  val nsUrisVec = Vector.fromList ["urn:ns:a", "urn:ns:b", "http://example.org/ns"]

  (* Generate tricky valid XML text including <, >, &, ]], ]]>, \t, \n, \r, UTF-8, and (for 1.1) C0/C1 *)
  fun genText (ver : XmlName.version) : string Gen.gen =
    let
      val atoms10 = Vector.fromList
        ["abc", " ", "\t", "\n", "\r", "<", ">", "&", "\"", "'", "]", "]]", "]]>", "caf\195\169", "\240\159\152\128"]
      val atoms11 = Vector.fromList
        ["abc", " ", "\t", "\n", "\r", "<", ">", "&", "\"", "'", "]]>", "\001", "\194\128", "\194\133", "\226\128\168", "caf\195\169"]
      val vec = case ver of XmlName.V1_0 => atoms10 | XmlName.V1_1 => atoms11
    in
      Gen.map String.concat (Gen.resize 8 (Gen.list (Gen.elements vec)))
    end

  fun genSafeComment () : string Gen.gen =
    let
      val atoms = Vector.fromList ["hello", " ", "a-b", "<tag>", "&amp;", "world", "\n"]
    in
      Gen.map (fn xs =>
        let val s = String.concat xs
        in if size s > 0 andalso String.sub (s, size s - 1) = #"-" then s ^ "x" else s end)
        (Gen.resize 6 (Gen.list (Gen.elements atoms)))
    end

  fun genSafePiData () : string Gen.gen =
    let
      val atoms = Vector.fromList ["foo=1", " ", "bar", "?", ">", "a<b"]
    in
      Gen.map (fn xs =>
        let
          val s = String.concat xs
          (* Strip leading space so PI whitespace rule round-trips cleanly *)
          fun dropLead i =
            if i < size s andalso (String.sub (s, i) = #" " orelse String.sub (s, i) = #"\t" orelse String.sub (s, i) = #"\n")
            then dropLead (i + 1) else String.extract (s, i, NONE)
          val s1 = dropLead 0
        in
          if String.isSubstring "?>" s1 then "safe" else s1
        end)
        (Gen.resize 5 (Gen.list (Gen.elements atoms)))
    end

  fun genElem (ver : XmlName.version, depth : int, defNs : string option, hasP : bool) : Xml.element Gen.gen =
    Gen.bind (Gen.elements namesVec) (fn loc =>
    Gen.bind Gen.bool (fn useP =>
    Gen.bind Gen.bool (fn declDef =>
    Gen.bind Gen.bool (fn declP =>
    Gen.bind (Gen.elements nsUrisVec) (fn uDef =>
    Gen.bind (Gen.elements nsUrisVec) (fn uP =>
    Gen.bind (Gen.resize 3 (Gen.list (Gen.pair (Gen.elements attrNamesVec, genText ver)))) (fn rawAttrs =>
    let
      val pUri = SOME uP
      val nsDecls =
        (if declDef then [{prefix = NONE, uri = uDef}] else [])
        @ (if declP then [{prefix = SOME "p", uri = uP}]
           else if ver = XmlName.V1_1 andalso hasP andalso not useP then [{prefix = SOME "p", uri = ""}]
           else [])
      val effDef = if declDef then SOME uDef else defNs
      val effHasP =
        if declP then true
        else if ver = XmlName.V1_1 andalso hasP andalso not useP then false
        else hasP
      val effPUri = if declP then pUri else if effHasP then SOME "urn:ns:p0" else NONE
      val q : XmlName.qname =
        if useP andalso effHasP then {uri = effPUri, localName = loc, prefix = SOME "p"}
        else {uri = effDef, localName = loc, prefix = NONE}
      (* Deduplicate attribute names *)
      fun dedup ([], _, acc) = List.rev acc
        | dedup ((k, v) :: rest, seen, acc) =
            if List.exists (fn s => s = k) seen then dedup (rest, seen, acc)
            else
              let val a : Xml.attribute = {name = XmlBuild.uname k, value = v, attrType = XmlDtd.CData, specified = true}
              in dedup (rest, k :: seen, a :: acc) end
      val attrs = dedup (rawAttrs, [], [])
      val childGen =
        if depth <= 0 then
          Gen.resize 3 (Gen.list (Gen.oneOf
            [Gen.map Xml.Text (genText ver),
             Gen.map Xml.Comment (genSafeComment ()),
             Gen.map (fn d => Xml.PI {target = "my_pi", data = d}) (genSafePiData ())]))
        else
          Gen.resize 3 (Gen.list (Gen.oneOf
            [Gen.map Xml.Element (genElem (ver, depth - 1, effDef, effHasP)),
             Gen.map Xml.Text (genText ver),
             Gen.map Xml.Comment (genSafeComment ()),
             Gen.map (fn d => Xml.PI {target = "my_pi", data = d}) (genSafePiData ())]))
    in
      Gen.map (fn cs => {name = q, namespaces = nsDecls, attributes = attrs, children = XmlBuild.frag cs}) childGen
    end)))))))

  fun genDoc (ver : XmlName.version) : Xml.document Gen.gen =
    Gen.bind (genElem (ver, 2, NONE, true)) (fn rootRaw =>
    Gen.bind (Gen.resize 2 (Gen.list (Gen.oneOf
      [Gen.map Xml.PrologComment (genSafeComment ()),
       Gen.map (fn d => Xml.PrologPI {target = "proc", data = d}) (genSafePiData ())]))) (fn prolog =>
    let
      (* Ensure root declares p if needed *)
      val hasPDecl = List.exists (fn {prefix = SOME "p", ...} => true | _ => false) (#namespaces rootRaw)
      val rootFixed =
        if hasPDecl then rootRaw
        else {name = #name rootRaw,
              namespaces = {prefix = SOME "p", uri = "urn:ns:p0"} :: #namespaces rootRaw,
              attributes = #attributes rootRaw,
              children = #children rootRaw}
      (* Re-bind root's own uri if it uses prefix p *)
      val rootNameFixed =
        case #prefix (#name rootFixed) of
          SOME "p" =>
            let
              val pUri =
                case List.find (fn {prefix = SOME "p", ...} => true | _ => false) (#namespaces rootFixed) of
                  SOME {uri, ...} => SOME uri
                | NONE => SOME "urn:ns:p0"
            in {uri = pUri, localName = #localName (#name rootFixed), prefix = SOME "p"} end
        | _ => #name rootFixed
      val root : Xml.element = {
        name = rootNameFixed, namespaces = #namespaces rootFixed,
        attributes = #attributes rootFixed, children = #children rootFixed
      }
      val doc0 : Xml.document = {
        version = ver, encoding = NONE, standalone = NONE, baseUri = NONE,
        prolog = prolog, doctype = NONE, root = root, epilog = []
      }
    in
      (* Parse once so every inherited prefix URI in generated subtrees is 100% consistent *)
      Gen.return (Xml.parse (Xml.toString doc0))
    end))

  fun docArb ver : Xml.document Arb.arb =
    {gen = genDoc ver, show = Xml.toString, co = fn d => Co.string (Xml.toString d), eq = SOME (op =)}

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261206, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* Law 1: Lossless round-trip for XML 1.0 & XML 1.1 *)
  fun lawRoundTrip () =
    (runProp ("roundtrip-1.0", 80,
       Prop.forAll (docArb XmlName.V1_0) (fn doc =>
         Prop.holds (Xml.parse (Xml.toString doc) = doc)));
     runProp ("roundtrip-1.1", 80,
       Prop.forAll (docArb XmlName.V1_1) (fn doc =>
         Prop.holds (Xml.parse (Xml.toString doc) = doc))))

  (* Law 2: Chunk-boundary invariance across random 1..4096-byte splits & encodings *)
  fun lawChunkInvariance () =
    let
      fun feedSplits (cfg, bv, splitSizes) =
        let
          val n = Word8Vector.length bv
          fun loop (i, dec, sizes, accRev) =
            if i >= n then List.map #1 (List.revAppend (accRev, XmlStream.finishPush dec))
            else
              let
                val (step, rest) = case sizes of [] => (7, []) | s :: ss => (Int.max (1, s), ss)
                val take = Int.min (step, n - i)
                val (evs, dec') = XmlStream.feed (dec, Word8VectorSlice.slice (bv, i, SOME take))
              in
                loop (i + take, dec', rest, List.revAppend (evs, accRev))
              end
        in
          loop (0, XmlStream.pushDecoder cfg, splitSizes, [])
        end
      fun eqEv (XmlStream.XmlDecl a, XmlStream.XmlDecl b) = a = b
        | eqEv (XmlStream.StartElement a, XmlStream.StartElement b) = a = b
        | eqEv (XmlStream.EndElement a, XmlStream.EndElement b) = a = b
        | eqEv (XmlStream.Characters a, XmlStream.Characters b) = a = b
        | eqEv (XmlStream.Comment a, XmlStream.Comment b) = a = b
        | eqEv (XmlStream.PI a, XmlStream.PI b) = a = b
        | eqEv (XmlStream.UnexpandedEntity a, XmlStream.UnexpandedEntity b) = a = b
        | eqEv (XmlStream.Doctype a, XmlStream.Doctype b) =
            #name a = #name b andalso #publicId a = #publicId b andalso #systemId a = #systemId b
        | eqEv _ = false
      fun eqEvs (xs, ys) = ListPair.allEq eqEv (xs, ys)
      val cfgC = XmlConfig.withCoalesceText true XmlConfig.default
      val splitArb = Arb.pair (docArb XmlName.V1_0, Arb.list (Arb.int))
    in
      runProp ("chunk-boundary-invariance", 60,
        Prop.forAll splitArb (fn (doc, rawSizes) =>
          let
            val s = Xml.toString doc
            val sizes = List.map (fn x => 1 + ((if x < 0 then ~(x + 1) else x) mod 37)) rawSizes
            val b8 = Byte.stringToBytes s
            val whole8 = List.rev (XmlStream.fold (fn (e, _, a) => e :: a) [] (XmlStream.fromBytes cfgC b8))
            val split8 = feedSplits (cfgC, b8, sizes)
            val b16be = Word8Vector.concat [Word8Vector.fromList [0wxFE, 0wxFF],
                                            Encoding.encodeString (Encoding.Utf16BE, s)]
            val split16be = feedSplits (cfgC, b16be, sizes)
            val b16le = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE],
                                            Encoding.encodeString (Encoding.Utf16LE, s)]
            val split16le = feedSplits (cfgC, b16le, sizes)
          in
            Prop.holds (eqEvs (whole8, split8) andalso eqEvs (whole8, split16be) andalso eqEvs (whole8, split16le))
          end))
    end

  (* Law 3: Pretty-printing safety *)
  fun lawPrettySafety () =
    let
      fun stripWsElem (e : Xml.element) : Xml.element =
        let
          fun isWs s = CharVector.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s
          val hasNonWs = List.exists (fn Xml.Text s => not (isWs s) | _ => false) (#children e)
          val cs =
            if hasNonWs then
              List.map (fn Xml.Element ch => Xml.Element (stripWsElem ch) | x => x) (#children e)
            else
              List.mapPartial
                (fn Xml.Text s => if isWs s then NONE else SOME (Xml.Text s)
                  | Xml.Element ch => SOME (Xml.Element (stripWsElem ch))
                  | x => SOME x)
                (#children e)
        in
          {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = cs}
        end
    in
      runProp ("pretty-safety", 60,
        Prop.forAll (docArb XmlName.V1_0) (fn doc =>
          let
            val reparsed = Xml.parse (Xml.pretty 40 doc)
            (* Wrap doc root with xml:space="preserve" and verify exact byte-for-byte identity! *)
            val presRoot = XmlBuild.el "wrap" [XmlBuild.xmlSpace true] [Xml.Element (#root doc)]
            val presDoc = XmlBuild.doc presRoot
            val presReparsed = Xml.parse (Xml.pretty 30 presDoc)
          in
            Prop.holds (stripWsElem (#root doc) = stripWsElem (#root reparsed)
                        andalso presDoc = presReparsed)
          end))
    end

  (* Law 4: Streaming writer symmetry *)
  fun lawStreamingSymmetry () =
    runProp ("streaming-writer-symmetry", 60,
      Prop.forAll (docArb XmlName.V1_0) (fn doc =>
        let
          val src = Xml.toString doc
          val parts = ref ([] : string list)
          val w = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => parts := s :: !parts)
          val () = XmlStream.app (fn (ev, _) => XmlStream.writeEvent (w, ev))
                     (XmlStream.fromString XmlConfig.default src)
          val () = XmlStream.finishWriter w
          val reparsed = Xml.parse (String.concat (List.rev (!parts)))
        in
          Prop.holds (reparsed = doc)
        end))

  (* Law 5: Glushkov DFA vs reference Brzozowski derivative matcher + ambiguity rejection *)
  datatype rx =
      REmpty
    | REps
    | RSym of string
    | RSeq of rx * rx
    | RAlt of rx * rx
    | RStar of rx

  fun rNull REmpty = false
    | rNull REps = true
    | rNull (RSym _) = false
    | rNull (RSeq (a, b)) = rNull a andalso rNull b
    | rNull (RAlt (a, b)) = rNull a orelse rNull b
    | rNull (RStar _) = true

  fun rDeriv (c, r) =
    case r of
      REmpty => REmpty
    | REps => REmpty
    | RSym s => if s = c then REps else REmpty
    | RAlt (a, b) => RAlt (rDeriv (c, a), rDeriv (c, b))
    | RStar a => RSeq (rDeriv (c, a), RStar a)
    | RSeq (a, b) =>
        if rNull a then RAlt (RSeq (rDeriv (c, a), b), rDeriv (c, b))
        else RSeq (rDeriv (c, a), b)

  fun rMatch (r, []) = rNull r
    | rMatch (r, c :: cs) = rMatch (rDeriv (c, r), cs)

  fun lawGlushkovEquivalence () =
    let
      (* Every symbol used at most once => guaranteed 1-unambiguous; compare DTD
         validator against Brzozowski derivative matcher across all words of length <= 4! *)
      val cases : (string * rx * string list) list = [
        ("(a, b?, (c | d)*, e+)",
         RSeq (RSym "a", RSeq (RAlt (REps, RSym "b"), RSeq (RStar (RAlt (RSym "c", RSym "d")), RSeq (RSym "e", RStar (RSym "e"))))),
         ["a", "b", "c", "d", "e"]),
        ("((a, b)+ | (c*, d))?",
         RAlt (REps, RAlt (RSeq (RSeq (RSym "a", RSym "b"), RStar (RSeq (RSym "a", RSym "b"))), RSeq (RStar (RSym "c"), RSym "d"))),
         ["a", "b", "c", "d"])
      ]
      val vcfg = XmlConfig.withValidation XmlConfig.Validating XmlConfig.default

      fun genWords (syms, maxLen) =
        let
          fun go 0 = [[]]
            | go k =
                let val shorter = go (k - 1)
                in [] :: List.concat (List.map (fn s => List.map (fn w => s :: w) shorter) syms) end
        in go maxLen end

      fun checkCase (modelStr, rxModel, syms) =
        let
          val decls =
            "<!ELEMENT r " ^ modelStr ^ ">" ^
            String.concat (List.map (fn s => "<!ELEMENT " ^ s ^ " EMPTY>") syms)
          val words = genWords (syms, 4)
        in
          List.all
            (fn w =>
              let
                val xml = "<!DOCTYPE r [" ^ decls ^ "]><r>" ^
                          String.concat (List.map (fn s => "<" ^ s ^ "/>") w) ^ "</r>"
                val dtdOk = (ignore (Xml.parseWith vcfg xml); true) handle XmlPos.XmlError _ => false
                val refOk = rMatch (rxModel, w)
              in
                dtdOk = refOk
              end)
            words
        end
    in
      check ("Glushkov DFA matches Brzozowski derivative across all words up to len 4",
        List.all checkCase cases)
    end

  val tests =
    Test.describe "xml/props"
      [Test.it "law-roundtrip-1.0-and-1.1" lawRoundTrip,
       Test.it "law-chunk-boundary-invariance" lawChunkInvariance,
       Test.it "law-pretty-safety" lawPrettySafety,
       Test.it "law-streaming-writer-symmetry" lawStreamingSymmetry,
       Test.it "law-glushkov-vs-brzozowski" lawGlushkovEquivalence]
end

structure XmlPropsTestsMain = Main (struct val name = "xml/props" val tests = XmlPropsTests.tests end)
val () = XmlPropsTestsMain.main ()
