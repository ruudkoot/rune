(* libraries: test/unit test/property random xml uri *)
(* QuickCheck property laws for lib/xdm (docs/plans/lib/xml-part2.md, M4/M5):
   1. TinyTree vs XmlCursor axis equivalence on generated Xml.documents
      (parent, children, ancestors, descendants, precedingSiblings,
      followingSiblings, preceding, following, namespaces, baseUri, and strict
      document-order monotonicity).
   2. Single-pass Xdm.fromStream vs Xdm.fromDocument (Xml.parseWith) exact
      tree, attributes, namespaces, baseUri and string-value equivalence.
   3. Exact XdmDecimal algebraic laws (commutativity, cancellation, idiv/rem
      division identity, canonical string round-trip). *)
structure XdmPropsTests =
struct
  val check = Expect.that

  val elemNames = Vector.fromList ["a", "b", "c", "item", "p", "div", "x"]
  val attrNames = Vector.fromList ["k1", "k2", "k3", "title"]
  val nsUris = Vector.fromList ["urn:ns:a", "urn:ns:b", "http://example.org/ns"]
  val textAtoms = Vector.fromList ["hello", " ", "123", "<&>", "caf\195\169", "world"]
  val baseVals = Vector.fromList ["sub/", "dir/page.xml", "a/b/"]

  fun genText () : string Gen.gen =
    Gen.map String.concat (Gen.resize 4 (Gen.list (Gen.elements textAtoms)))

  fun genSafeComment () : string Gen.gen =
    Gen.map (fn xs =>
      let val s = String.concat xs
      in if size s > 0 andalso String.sub (s, size s - 1) = #"-" then s ^ "x" else s end)
      (Gen.resize 3 (Gen.list (Gen.elements (Vector.fromList ["hi", " ", "a-b", "ok"]))))

  fun genSafePiData () : string Gen.gen =
    Gen.elements (Vector.fromList ["", "k=1", "hello world"])

  fun genElem (depth : int, defNs : string option, hasP : bool) : Xml.element Gen.gen =
    Gen.bind (Gen.elements elemNames) (fn loc =>
    Gen.bind Gen.bool (fn useP =>
    Gen.bind Gen.bool (fn declDef =>
    Gen.bind Gen.bool (fn declP =>
    Gen.bind Gen.bool (fn addBase =>
    Gen.bind (Gen.elements nsUris) (fn uDef =>
    Gen.bind (Gen.elements nsUris) (fn uP =>
    Gen.bind (Gen.elements baseVals) (fn bVal =>
    Gen.bind (Gen.resize 3 (Gen.list (Gen.pair (Gen.elements attrNames, genText ())))) (fn rawAttrs =>
    let
      val nsDecls =
        (if declDef then [{prefix = NONE, uri = uDef}] else [])
        @ (if declP then [{prefix = SOME "p", uri = uP}] else [])
      val effDef = if declDef then SOME uDef else defNs
      val effHasP = declP orelse hasP
      val effPUri = if declP then SOME uP else if effHasP then SOME "urn:ns:p0" else NONE
      val q : XmlName.qname =
        if useP andalso effHasP then {uri = effPUri, localName = loc, prefix = SOME "p"}
        else {uri = effDef, localName = loc, prefix = NONE}
      fun dedup ([], _, acc) = List.rev acc
        | dedup ((k, v) :: rest, seen, acc) =
            if List.exists (fn s => s = k) seen then dedup (rest, seen, acc)
            else
              let val a : Xml.attribute = {name = XmlBuild.uname k, value = v, attrType = XmlDtd.CData, specified = true}
              in dedup (rest, k :: seen, a :: acc) end
      val attrs0 = dedup (rawAttrs, [], [])
      val attrs =
        if addBase then
          {name = {uri = SOME XmlName.xmlNamespace, localName = "base", prefix = SOME "xml"},
           value = bVal, attrType = XmlDtd.CData, specified = true} :: attrs0
        else attrs0
      val childGen =
        if depth <= 0 then
          Gen.resize 3 (Gen.list (Gen.oneOf
            [Gen.map Xml.Text (genText ()),
             Gen.map Xml.Comment (genSafeComment ()),
             Gen.map (fn d => Xml.PI {target = "my_pi", data = d}) (genSafePiData ())]))
        else
          Gen.resize 3 (Gen.list (Gen.oneOf
            [Gen.map Xml.Element (genElem (depth - 1, effDef, effHasP)),
             Gen.map Xml.Text (genText ()),
             Gen.map Xml.Comment (genSafeComment ()),
             Gen.map (fn d => Xml.PI {target = "my_pi", data = d}) (genSafePiData ())]))
    in
      Gen.map (fn cs => {name = q, namespaces = nsDecls, attributes = attrs, children = XmlBuild.frag cs}) childGen
    end)))))))))

  fun genDoc () : Xml.document Gen.gen =
    Gen.bind (genElem (2, NONE, true)) (fn rootRaw =>
    Gen.bind (Gen.resize 2 (Gen.list (Gen.oneOf
      [Gen.map Xml.PrologComment (genSafeComment ()),
       Gen.map (fn d => Xml.PrologPI {target = "proc", data = d}) (genSafePiData ())]))) (fn prolog =>
    let
      val hasPDecl = List.exists (fn {prefix = SOME "p", ...} => true | _ => false) (#namespaces rootRaw)
      val rootFixed =
        if hasPDecl then rootRaw
        else {name = #name rootRaw,
              namespaces = {prefix = SOME "p", uri = "urn:ns:p0"} :: #namespaces rootRaw,
              attributes = #attributes rootRaw,
              children = #children rootRaw}
      val rootNameFixed =
        case #prefix (#name rootFixed) of
          SOME "p" =>
            let
              val u =
                case List.find (fn {prefix = SOME "p", ...} => true | _ => false) (#namespaces rootFixed) of
                  SOME {uri, ...} => SOME uri
                | NONE => SOME "urn:ns:p0"
            in {uri = u, localName = #localName (#name rootFixed), prefix = SOME "p"} end
        | _ => #name rootFixed
      val rootFinal = {
        name = rootNameFixed,
        namespaces = #namespaces rootFixed,
        attributes = #attributes rootFixed,
        children = #children rootFixed
      }
      val doc : Xml.document = {
        version = XmlName.V1_0,
        encoding = NONE,
        standalone = NONE,
        baseUri = SOME "http://example.org/base/doc.xml",
        prolog = prolog,
        doctype = NONE,
        root = rootFinal,
        epilog = []
      }
      (* Re-parse serialized XML so all inherited namespace URIs are exact *)
      val cfg = XmlConfig.withBaseUri (SOME "http://example.org/base/doc.xml") XmlConfig.default
      val s = Xml.toString doc
    in
      Gen.return (Xml.parseWith cfg s)
    end))

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261208, tests = testsN, maxSize = 16,
        maxDiscards = 100, maxShrinks = 50, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun xmlNodeSig (n : Xml.node) : string =
    case n of
      Xml.Element e => "E:" ^ Option.getOpt (#uri (#name e), "") ^ ":" ^ #localName (#name e)
    | Xml.Text s => "T:" ^ s
    | Xml.Comment s => "C:" ^ s
    | Xml.PI {target, data} => "P:" ^ target ^ ":" ^ data
    | Xml.UnexpandedEntity s => "U:" ^ s

  fun xdmNodeSig (n : Xdm.node) : string =
    case Xdm.nodeKind n of
      Xdm.ElementNode =>
        let val q = valOf (Xdm.nodeName n)
        in "E:" ^ Option.getOpt (#uri q, "") ^ ":" ^ #localName q end
    | Xdm.TextNode => "T:" ^ Xdm.stringValue n
    | Xdm.CommentNode => "C:" ^ Xdm.stringValue n
    | Xdm.PINode => "P:" ^ valOf (Xdm.piTarget n) ^ ":" ^ Xdm.stringValue n
    | Xdm.DocumentNode => "D"
    | Xdm.AttributeNode => "A:" ^ Xdm.stringValue n
    | Xdm.NamespaceNode => "N:" ^ Xdm.stringValue n

  fun strictlyIncreasingOrder (ns : Xdm.node list) : bool =
    case ns of
      [] => true
    | [_] => true
    | a :: (rest as b :: _) =>
        Xdm.compareOrder (a, b) = LESS andalso strictlyIncreasingOrder rest

  fun sortNsPairs (xs : (string option * string) list) : (string option * string) list =
    let
      fun cmpPref (NONE, NONE) = EQUAL
        | cmpPref (NONE, SOME _) = LESS
        | cmpPref (SOME _, NONE) = GREATER
        | cmpPref (SOME a, SOME b) = String.compare (a, b)
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            if cmpPref (#1 x, #1 y) = GREATER then y :: ins (x, ys) else x :: y :: ys
    in
      List.foldl ins [] xs
    end

  (* Law 1: TinyTree axes match XmlCursor element-for-element on every node *)
  fun lawTinyTreeVsXmlCursor () =
    let
      val arbDoc : Xml.document Arb.arb = {
        gen = genDoc (),
        show = Xml.toString,
        co = fn d => Co.string (Xml.toString d),
        eq = NONE
      }
    in
      runProp ("tinytree-vs-xmlcursor-axes", 150,
        Prop.forAll arbDoc (fn doc =>
          let
            val docNode = Xdm.fromDocument doc
            val rootEl =
              valOf (List.find (fn n => Xdm.nodeKind n = Xdm.ElementNode) (Xdm.children docNode))
            val curRoot = XmlCursor.fromDocument doc

            (* Filter out nodes outside the root element (DocumentNode, prolog, epilog) *)
            fun inRootSubtree n =
              Xdm.sameNode (n, rootEl) orelse
              List.exists (fn a => Xdm.sameNode (a, rootEl)) (Xdm.ancestors n)

            val allXdm = rootEl :: Xdm.descendants rootEl
            val allCur = XmlCursor.descendantsOrSelf curRoot

            fun checkPair (xn, cur) =
              let
                val parOk =
                  case (Xdm.parent xn, XmlCursor.parent cur) of
                    (SOME xp, NONE) => Xdm.nodeKind xp = Xdm.DocumentNode
                  | (SOME xp, SOME cp) => xdmNodeSig xp = xmlNodeSig (XmlCursor.current cp)
                  | _ => false
                val chsX = Xdm.children xn
                val chsC = XmlCursor.children cur
                val chOk = List.map xdmNodeSig chsX = List.map (xmlNodeSig o XmlCursor.current) chsC

                val ancX = List.filter inRootSubtree (Xdm.ancestors xn)
                val ancC = List.rev (XmlCursor.ancestors cur)
                val ancOk = List.map xdmNodeSig ancX = List.map (xmlNodeSig o XmlCursor.current) ancC

                val descX = Xdm.descendants xn
                val descC = XmlCursor.descendants cur
                val descOk = List.map xdmNodeSig descX = List.map (xmlNodeSig o XmlCursor.current) descC

                val pSibX = List.filter inRootSubtree (Xdm.precedingSiblings xn)
                val pSibC = XmlCursor.precedingSiblings cur
                val pSibOk = List.map xdmNodeSig pSibX = List.map (xmlNodeSig o XmlCursor.current) pSibC

                val fSibX = List.filter inRootSubtree (Xdm.followingSiblings xn)
                val fSibC = XmlCursor.followingSiblings cur
                val fSibOk = List.map xdmNodeSig fSibX = List.map (xmlNodeSig o XmlCursor.current) fSibC

                val precX = List.filter inRootSubtree (Xdm.preceding xn)
                val precC = XmlCursor.preceding cur
                val precOk = List.map xdmNodeSig precX = List.map (xmlNodeSig o XmlCursor.current) precC

                val follX = List.filter inRootSubtree (Xdm.following xn)
                val follC = XmlCursor.following cur
                val follOk = List.map xdmNodeSig follX = List.map (xmlNodeSig o XmlCursor.current) follC

                val nsOk =
                  if Xdm.nodeKind xn = Xdm.ElementNode then
                    sortNsPairs (Xdm.namespaces xn) = sortNsPairs (XmlCursor.inScopeNamespaces cur)
                  else true

                val baseOk =
                  Option.map Uri.toString (Xdm.baseUri xn) =
                  Option.map Uri.toString (XmlCursor.baseUri cur)

                val orderOk =
                  strictlyIncreasingOrder (Xdm.children xn) andalso
                  strictlyIncreasingOrder (Xdm.ancestors xn) andalso
                  strictlyIncreasingOrder (Xdm.descendants xn) andalso
                  strictlyIncreasingOrder (Xdm.precedingSiblings xn) andalso
                  strictlyIncreasingOrder (Xdm.followingSiblings xn) andalso
                  strictlyIncreasingOrder (Xdm.preceding xn) andalso
                  strictlyIncreasingOrder (Xdm.following xn)
              in
                parOk andalso chOk andalso ancOk andalso descOk andalso
                pSibOk andalso fSibOk andalso precOk andalso follOk andalso
                nsOk andalso baseOk andalso orderOk
              end
          in
            Prop.holds
              (List.length allXdm = List.length allCur andalso
               ListPair.all checkPair (allXdm, allCur))
          end))
    end

  (* Law 2: Xdm.fromStream equals Xdm.fromDocument (Xml.parseWith) on all generated docs *)
  fun lawFromStreamVsFromDocument () =
    let
      val arbDoc : Xml.document Arb.arb = {
        gen = genDoc (),
        show = Xml.toString,
        co = fn d => Co.string (Xml.toString d),
        eq = NONE
      }
      fun nodeAttrs n =
        List.map (fn a => (valOf (Xdm.nodeName a), Xdm.stringValue a)) (Xdm.attributes n)
      fun sameSubtree (a, b) =
        Xdm.nodeKind a = Xdm.nodeKind b andalso
        Xdm.nodeName a = Xdm.nodeName b andalso
        Xdm.stringValue a = Xdm.stringValue b andalso
        nodeAttrs a = nodeAttrs b andalso
        Xdm.namespaces a = Xdm.namespaces b andalso
        Option.map Uri.toString (Xdm.baseUri a) = Option.map Uri.toString (Xdm.baseUri b) andalso
        let
          val ca = Xdm.children a
          val cb = Xdm.children b
        in
          List.length ca = List.length cb andalso ListPair.all sameSubtree (ca, cb)
        end
    in
      runProp ("fromStream-vs-fromDocument", 150,
        Prop.forAll arbDoc (fn doc =>
          let
            val s = Xml.toString doc
            val baseStr = SOME "http://example.org/base/doc.xml"
            val cfg = XmlConfig.withBaseUri baseStr XmlConfig.default
            val fromDoc = Xdm.fromDocument (Xml.parseWith cfg s)
            val fromStrm = Xdm.fromStream {keepSpans = true, baseUri = baseStr} (XmlStream.fromString cfg s)
          in
            Prop.holds (sameSubtree (fromDoc, fromStrm))
          end))
    end

  (* Law 3: XdmDecimal algebraic & round-trip laws *)
  fun lawDecimalAlgebra () =
    let
      val genDec : XdmDecimal.decimal Gen.gen =
        Gen.bind (Gen.intRange (~100000, 100000)) (fn u =>
        Gen.bind (Gen.intRange (0, 5)) (fn sc =>
          let
            val absU = Int.abs u
            val signStr = if u < 0 then "-" else ""
            val s =
              if sc = 0 then signStr ^ Int.toString absU
              else
                let
                  val d = Int.toString absU
                  val pad =
                    if size d <= sc then
                      "0." ^ String.implode (List.tabulate (sc - size d, fn _ => #"0")) ^ d
                    else
                      String.substring (d, 0, size d - sc) ^ "." ^ String.extract (d, size d - sc, NONE)
                in signStr ^ pad end
          in
            Gen.return (valOf (XdmDecimal.fromString s))
          end))
      val arbPair : (XdmDecimal.decimal * XdmDecimal.decimal) Arb.arb = {
        gen = Gen.pair (genDec, genDec),
        show = fn (a, b) => "(" ^ XdmDecimal.toString a ^ ", " ^ XdmDecimal.toString b ^ ")",
        co = fn (a, b) => Co.string (XdmDecimal.toString a ^ "|" ^ XdmDecimal.toString b),
        eq = NONE
      }
    in
      runProp ("decimal-algebra-laws", 250,
        Prop.forAll arbPair (fn (a, b) =>
          let
            val addComm = XdmDecimal.compare (XdmDecimal.add (a, b), XdmDecimal.add (b, a)) = EQUAL
            val mulComm = XdmDecimal.compare (XdmDecimal.mul (a, b), XdmDecimal.mul (b, a)) = EQUAL
            val addCancel = XdmDecimal.compare (XdmDecimal.sub (XdmDecimal.add (a, b), b), a) = EQUAL
            val strRoundtrip =
              case XdmDecimal.fromString (XdmDecimal.toString a) of
                SOME a' => XdmDecimal.compare (a, a') = EQUAL
              | NONE => false
            val divRemOk =
              if XdmDecimal.compare (b, XdmDecimal.zero) = EQUAL then true
              else
                let
                  val q = XdmDecimal.idiv (a, b)
                  val r = XdmDecimal.rem (a, b)
                  val lhs = XdmDecimal.add (XdmDecimal.mul (XdmDecimal.fromIntInf q, b), r)
                in
                  XdmDecimal.compare (lhs, a) = EQUAL
                end
          in
            Prop.holds (addComm andalso mulComm andalso addCancel andalso strRoundtrip andalso divRemOk)
          end))
    end

  val tests =
    Test.describe "xdm/props"
      [Test.it "tinytree-vs-xmlcursor-axes" lawTinyTreeVsXmlCursor,
       Test.it "fromStream-vs-fromDocument" lawFromStreamVsFromDocument,
       Test.it "decimal-algebra-laws" lawDecimalAlgebra]
end

structure XdmPropsTestsMain = Main (struct val name = "xdm/props" val tests = XdmPropsTests.tests end)
val () = XdmPropsTestsMain.main ()
