(* libraries: test/unit test/property test/property/basis html entities unicode encoding pretty xml random *)
(* Extended HTML Testing: Core Codec & Parser QuickCheck Laws (Families 1-5).
   Milestone T1: Entity decoding, fragment parsing, pretty-print safety,
   streaming writer symmetry, XML interop, and encoding sniffing hooks. *)

structure HtmlPropsCodecTests =
struct
  val check = Expect.that

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261211, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun runPropWithSeed (seedVal, name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedVal, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* ====================================================================
     Family 1: Entity & Character Reference Decoding
     (§13.5, §13.2.5.73, §13.2.5.78-80)
     ==================================================================== *)

  fun lowerStr s =
    String.map (fn c => if c >= #"A" andalso c <= #"Z" then chr (ord c + 32) else c) s

  fun lookupWindows1252 cp =
    case cp of
        0x80 => SOME 0x20AC
      | 0x82 => SOME 0x201A
      | 0x83 => SOME 0x0192
      | 0x84 => SOME 0x201E
      | 0x85 => SOME 0x2026
      | 0x86 => SOME 0x2020
      | 0x87 => SOME 0x2021
      | 0x88 => SOME 0x02C6
      | 0x89 => SOME 0x2030
      | 0x8A => SOME 0x0160
      | 0x8B => SOME 0x2039
      | 0x8C => SOME 0x0152
      | 0x8E => SOME 0x017D
      | 0x91 => SOME 0x2018
      | 0x92 => SOME 0x2019
      | 0x93 => SOME 0x201C
      | 0x94 => SOME 0x201D
      | 0x95 => SOME 0x2022
      | 0x96 => SOME 0x2013
      | 0x97 => SOME 0x2014
      | 0x98 => SOME 0x02DC
      | 0x99 => SOME 0x2122
      | 0x9A => SOME 0x0161
      | 0x9B => SOME 0x203A
      | 0x9C => SOME 0x0153
      | 0x9E => SOME 0x017E
      | 0x9F => SOME 0x0178
      | _ => NONE

  fun isVoidElement name =
    case lowerStr name of
        "area" => true | "base" => true | "br" => true | "col" => true
      | "embed" => true | "hr" => true | "img" => true | "input" => true
      | "link" => true | "meta" => true | "param" => true | "source" => true
      | "track" => true | "wbr" => true | _ => false

  fun isRawElement name =
    case lowerStr name of
        "style" => true | "script" => true | "xmp" => true | "plaintext" => true
      | "iframe" => true | "noembed" => true | "noframes" => true | _ => false

  (* 1.1 Complete table verification *)
  fun testEntityCompleteness () =
    let
      (* Every entry in Entities.entries terminated with ; matches *)
      val nEntries = Vector.length Entities.entries
      fun checkTerminated i =
        if i >= nEntries then ()
        else
          let
            val (name, expectedVal) = Vector.sub (Entities.entries, i)
            val lookupVal = Entities.lookup name
            val () = check ("lookup " ^ name, lookupVal = SOME expectedVal)
            val input = name ^ ";"
            val matchOpt = Entities.matchHtmlPrefix (input, 0)
          in
            case matchOpt of
                NONE => Expect.fail ("Failed to match entity: " ^ input)
              | SOME m =>
                  if #name m = name andalso #value m = expectedVal
                     andalso #consumed m = String.size name + 1 andalso #terminated m = true then
                    checkTerminated (i + 1)
                  else
                    Expect.fail ("Mismatch for entity: " ^ input)
          end
      val () = checkTerminated 0

      (* Every legacy entry in Entities.htmlLegacyEntries matches *)
      val nLegacy = Vector.length Entities.htmlLegacyEntries
      fun checkLegacy i =
        if i >= nLegacy then ()
        else
          let
            val (name, expectedVal) = Vector.sub (Entities.htmlLegacyEntries, i)
            val lookupVal = Entities.lookupHtmlLegacy name
            val () = check ("lookupLegacy " ^ name, lookupVal = SOME expectedVal)
            val matchOpt = Entities.matchHtmlPrefix (name, 0)
          in
            case matchOpt of
                NONE => Expect.fail ("Failed to match legacy entity: " ^ name)
              | SOME m =>
                  if #consumed m >= String.size name then
                    checkLegacy (i + 1)
                  else
                    Expect.fail ("Consumed mismatch for legacy entity: " ^ name)
          end
      val () = checkLegacy 0
    in
      ()
    end

  (* 1.2 Longest-prefix maximality law *)
  fun linearRefMatch (s : string, i : int) : Entities.html_match option =
    let
      val n = String.size s
      val nEntries = Vector.length Entities.entries
      val nLegacy = Vector.length Entities.htmlLegacyEntries

      fun findBest (cand, idx, maxLen, isEntries) =
        if isEntries then
          if idx >= nEntries then
            findBest (cand, 0, maxLen, false)
          else
            let
              val (name, v) = Vector.sub (Entities.entries, idx)
              val nameLen = String.size name
              val fullLen = nameLen + 1
              val isMatch =
                i + fullLen <= n andalso
                String.substring (s, i, nameLen) = name andalso
                String.sub (s, i + nameLen) = #";"
            in
              if isMatch andalso fullLen > maxLen then
                findBest (SOME {name = name, value = v, consumed = fullLen, terminated = true}, idx + 1, fullLen, true)
              else
                findBest (cand, idx + 1, maxLen, true)
            end
        else
          if idx >= nLegacy then cand
          else
            let
              val (name, v) = Vector.sub (Entities.htmlLegacyEntries, idx)
              val nameLen = String.size name
              val isMatch =
                i + nameLen <= n andalso
                String.substring (s, i, nameLen) = name
            in
              if isMatch andalso nameLen > maxLen then
                findBest (SOME {name = name, value = v, consumed = nameLen, terminated = false}, idx + 1, nameLen, false)
              else
                findBest (cand, idx + 1, maxLen, false)
            end
    in
      findBest (NONE, 0, 0, true)
    end

  val entitySuffixChars = Vector.fromList [
    "", ";", "1", "=", " ", "!", "?", "a", "Z", "-", "_", "/", ">", "\"", "'"
  ]

  val genEntityTestString : string Gen.gen =
    Gen.bind (Gen.intRange (0, Vector.length Entities.entries - 1)) (fn idx =>
    Gen.bind (Gen.elements entitySuffixChars) (fn suf =>
      let val (name, _) = Vector.sub (Entities.entries, idx)
      in Gen.return (name ^ suf) end))

  fun lawEntityLongestPrefix () =
    runProp ("entity-longest-prefix", 80,
      Prop.forAllGen (genEntityTestString, fn s => s) (fn s =>
        let
          val actual = Entities.matchHtmlPrefix (s, 0)
          val expected = linearRefMatch (s, 0)
        in
          Prop.holds (actual = expected)
        end))

  (* 1.3 Semicolon-less attribute boundary law (§13.2.5.73) *)
  val legacySample = Vector.fromList [
    "copy", "reg", "amp", "lt", "gt", "quot", "cent", "pound", "yen", "sect"
  ]

  val boundaryChars = Vector.fromList [
    #"=", #" ", #"!", #"?", #"-", #"<"
  ]

  fun lawSemicolonLessAttributeBoundary () =
    runProp ("semicolonless-attribute-boundary", 60,
      Prop.forAllGen (Gen.pair (Gen.elements legacySample, Gen.elements boundaryChars),
                      fn (name, c) => name ^ " / " ^ str c) (fn (name, c) =>
        let
          val legacyVal = valOf (Entities.lookupHtmlLegacy name)
          val isBoundaryEq = (c = #"=")

          (* Text context: always expands unless blocked by longer entity *)
          val textSrc = "<p>&" ^ name ^ str c ^ "</p>"
          val textDoc = Html.parse textSrc
          val textOut =
            case HtmlSelect.selectFirst "p" textDoc of
                SOME cur => Html.textContent (HtmlCursor.current cur)
              | NONE => ""
          val textExpands = String.isPrefix legacyVal textOut

          (* Attribute context: inside title attribute *)
          val attrSrc = "<div title=\"&" ^ name ^ str c ^ "\"></div>"
          val attrDoc = Html.parse attrSrc
          val attrOut =
            case HtmlSelect.selectFirst "div" attrDoc of
                SOME cur =>
                  (case HtmlCursor.currentElement cur of
                       SOME el =>
                         (case Html.getAttr (el, "title") of
                              SOME v => v
                            | NONE => "")
                     | NONE => "")
              | NONE => ""
        in
          if isBoundaryEq then
            (* Inside attribute value with '=', must remain literal '&name=' *)
            Prop.holds (String.isPrefix ("&" ^ name ^ "=") attrOut
                        andalso textExpands)
          else
            (* Non-equals (e.g. space, punctuation): expands in attribute too *)
            Prop.holds (String.isPrefix legacyVal attrOut
                        andalso textExpands)
        end))

  (* 1.4 Numeric character reference remapping law (§13.2.5.78-80) *)
  fun refNumericDecode (cp : int) : int =
    if cp = 0 then 0xFFFD
    else if cp >= 0x80 andalso cp <= 0x9F then
      (case lookupWindows1252 cp of
           SOME repl => repl
         | NONE => cp)
    else if cp >= 0xD800 andalso cp <= 0xDFFF then 0xFFFD
    else if cp > 0x10FFFF then 0xFFFD
    else cp

  fun intToHexStr (n : int) : string =
    let
      val hex = "0123456789abcdef"
      fun loop (0, acc) = if null acc then "0" else String.implode acc
        | loop (x, acc) = loop (x div 16, String.sub (hex, x mod 16) :: acc)
    in
      loop (n, [])
    end

  val numericTestCases = [
    0, 1, 32, 65, 0x80, 0x82, 0x83, 0x85, 0x91, 0x99, 0x9F,
    0xA0, 0xFF, 0x100, 0x20AC, 0xD800, 0xDBFF, 0xDC00, 0xDFFF,
    0xE000, 0xFFFF, 0x10000, 0x1F600, 0x10FFFF, 0x110000, 0x200000
  ]

  fun lawNumericCharRefRemapping () =
    let
      fun verifyCp cp =
        let
          val expectedCp = refNumericDecode cp
          val expectedStr = Utf8.encode expectedCp
          (* Decimal format *)
          val decSrc = "<p>&#" ^ Int.toString cp ^ ";</p>"
          val decDoc = Html.parse decSrc
          val decText =
            case HtmlSelect.selectFirst "p" decDoc of
                SOME cur => Html.textContent (HtmlCursor.current cur)
              | NONE => ""
          val decOk = (decText = expectedStr)

          (* Hex format lowercase *)
          val hexSrc = "<p>&#x" ^ intToHexStr cp ^ ";</p>"
          val hexDoc = Html.parse hexSrc
          val hexText =
            case HtmlSelect.selectFirst "p" hexDoc of
                SOME cur => Html.textContent (HtmlCursor.current cur)
              | NONE => ""
          val hexOk = (hexText = expectedStr)

          (* Hex format uppercase *)
          val hexUpperSrc = "<p>&#X" ^ intToHexStr cp ^ ";</p>"
          val hexUpperDoc = Html.parse hexUpperSrc
          val hexUpperText =
            case HtmlSelect.selectFirst "p" hexUpperDoc of
                SOME cur => Html.textContent (HtmlCursor.current cur)
              | NONE => ""
          val hexUpperOk = (hexUpperText = expectedStr)
        in
          decOk andalso hexOk andalso hexUpperOk
        end
      val () = check ("numeric-explicit-cases", List.all verifyCp numericTestCases)
    in
      runProp ("numeric-charref-law", 60,
        Prop.forAll (Arb.intRange (0, 0x110000)) (fn cp =>
          Prop.holds (verifyCp cp)))
    end

  (* ====================================================================
     Family 2: §13.4 Fragment Parsing (Html.parseFragment)
     ==================================================================== *)

  val textSample = Vector.fromList [
    "hello", "world", "42", "alpha beta", "test"
  ]

  (* 2.1 Context-sensitive round-trip stability *)
  fun testFragmentRoundTrip () =
    let
      val cfg = HtmlConfig.default
      val wcfg = Html.defaultWriteConfig

      (* Flow context: div *)
      val divCtx = {contextNs = Html.HtmlNs, contextTag = "div"}
      val divFrag = "<span>hello</span><p>world</p>"
      val divNodes = Html.parseFragment cfg divCtx divFrag
      val divOut = Html.writeFragment wcfg divNodes
      val divReparsed = Html.parseFragment cfg divCtx divOut
      val () = check ("fragment roundtrip div", divNodes = divReparsed)

      (* Structural context: ul with li *)
      val ulCtx = {contextNs = Html.HtmlNs, contextTag = "ul"}
      val ulFrag = "<li>Item 1</li><li>Item 2</li>"
      val ulNodes = Html.parseFragment cfg ulCtx ulFrag
      val ulOut = Html.writeFragment wcfg ulNodes
      val ulReparsed = Html.parseFragment cfg ulCtx ulOut
      val () = check ("fragment roundtrip ul", ulNodes = ulReparsed)

      (* Structural context: table with tbody *)
      val tblCtx = {contextNs = Html.HtmlNs, contextTag = "table"}
      val tblFrag = "<tbody><tr><td>Cell</td></tr></tbody>"
      val tblNodes = Html.parseFragment cfg tblCtx tblFrag
      val tblOut = Html.writeFragment wcfg tblNodes
      val tblReparsed = Html.parseFragment cfg tblCtx tblOut
      val () = check ("fragment roundtrip table", tblNodes = tblReparsed)

      (* Structural context: tr with td *)
      val trCtx = {contextNs = Html.HtmlNs, contextTag = "tr"}
      val trFrag = "<td>Cell 1</td><th>Head 2</th>"
      val trNodes = Html.parseFragment cfg trCtx trFrag
      val trOut = Html.writeFragment wcfg trNodes
      val trReparsed = Html.parseFragment cfg trCtx trOut
      val () = check ("fragment roundtrip tr", trNodes = trReparsed)

      (* Structural context: select with option *)
      val selCtx = {contextNs = Html.HtmlNs, contextTag = "select"}
      val selFrag = "<option value=\"1\">One</option><option value=\"2\">Two</option>"
      val selNodes = Html.parseFragment cfg selCtx selFrag
      val selOut = Html.writeFragment wcfg selNodes
      val selReparsed = Html.parseFragment cfg selCtx selOut
      val () = check ("fragment roundtrip select", selNodes = selReparsed)

      (* Foreign context: svg *)
      val svgCtx = {contextNs = Html.SvgNs, contextTag = "svg"}
      val svgFrag = "<rect width=\"100\" height=\"50\"></rect><circle cx=\"20\" cy=\"20\" r=\"10\"></circle>"
      val svgNodes = Html.parseFragment cfg svgCtx svgFrag
      val svgOut = Html.writeFragment wcfg svgNodes
      val svgReparsed = Html.parseFragment cfg svgCtx svgOut
      val () = check ("fragment roundtrip svg", svgNodes = svgReparsed)

      (* Foreign context: math *)
      val mathCtx = {contextNs = Html.MathMlNs, contextTag = "math"}
      val mathFrag = "<mi>x</mi><mo>+</mo><mn>1</mn>"
      val mathNodes = Html.parseFragment cfg mathCtx mathFrag
      val mathOut = Html.writeFragment wcfg mathNodes
      val mathReparsed = Html.parseFragment cfg mathCtx mathOut
      val () = check ("fragment roundtrip math", mathNodes = mathReparsed)
    in
      ()
    end

  (* 2.2 Full document equivalence for flow fragments *)
  val flowTagAtoms = Vector.fromList [
    "<p>Hello</p>", "<div>World</div>", "<span>Text</span>",
    "<h1>Title</h1>", "<ul><li>A</li><li>B</li></ul>",
    "<hr>", "<img src=\"a.png\" alt=\"pic\">"
  ]

  val genFlowFragmentStr : string Gen.gen =
    Gen.map String.concat (Gen.resize 4 (Gen.list (Gen.elements flowTagAtoms)))

  fun lawFragmentFullDocEquivalence () =
    runProp ("fragment-full-doc-equivalence", 50,
      Prop.forAllGen (genFlowFragmentStr, fn s => s) (fn fragStr =>
        let
          val cfg = HtmlConfig.default
          val fragNodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = "body"} fragStr
          val fullDoc = Html.parseWith cfg ("<!DOCTYPE html><html><head></head><body>" ^ fragStr ^ "</body></html>")
          val bodyChildren =
            case Html.bodyElement fullDoc of
                SOME b => #children b
              | NONE => []
        in
          Prop.holds (fragNodes = bodyChildren)
        end))

  (* 2.3 Raw/RCDATA context isolation *)
  val rawPayloads = [
    "<b>bold text</b>",
    "<span>hello</span>",
    "<i>italic</i> &amp; &lt; &gt;",
    "Plain text with entities: &amp; &copy;"
  ]

  fun testRawRcdataIsolation () =
    let
      val cfg = HtmlConfig.default
      fun testPayload s =
        let
          (* RCDATA: textarea and title decode entities but do not parse tags *)
          val taNodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = "textarea"} s
          val taAllText = List.all (fn Html.Text _ => true | _ => false) taNodes andalso not (List.null taNodes)
          val () = check ("textarea yields text node", taAllText)

          val titleNodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = "title"} s
          val titleAllText = List.all (fn Html.Text _ => true | _ => false) titleNodes andalso not (List.null titleNodes)
          val () = check ("title yields text node", titleAllText)

          (* RAWTEXT: script and style keep both tags and entities literal *)
          val scriptNodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = "script"} s
          val scriptText = String.concat (List.map (fn Html.Text t => t | _ => "") scriptNodes)
          val scriptAllText = List.all (fn Html.Text _ => true | _ => false) scriptNodes
          val () = check ("script keeps content verbatim", scriptAllText andalso scriptText = s)

          val styleNodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = "style"} s
          val styleText = String.concat (List.map (fn Html.Text t => t | _ => "") styleNodes)
          val styleAllText = List.all (fn Html.Text _ => true | _ => false) styleNodes
          val () = check ("style keeps content verbatim", styleAllText andalso styleText = s)
        in
          ()
        end
      val () = List.app testPayload rawPayloads
    in
      ()
    end

  (* ====================================================================
     Family 3: Pretty-Printing Safety (Html.pretty / Html.toDoc)
     ==================================================================== *)

  val wsContentSamples = [
    "  line 1\n  line 2\n\n  line 3  ",
    "\n\tbody { margin: 0; padding: 0; }\n",
    "var x = 1;\nif (x > 0) {\n    alert(1);\n}",
    "  raw  text  content  with   spaces  ",
    "single line with   spaces"
  ]

  fun testWhitespacePreservation () =
    let
      val widths = [20, 40, 80, 120]
      fun testContent s =
        let
          val src = "<!DOCTYPE html><html><head><title>WS</title><style>" ^ s ^ "</style><script>" ^ s ^ "</script></head><body><pre>" ^ s ^ "</pre><textarea>" ^ s ^ "</textarea><listing>" ^ s ^ "</listing></body></html>"
          val doc = Html.parse src
          val origPre = case HtmlSelect.selectFirst "pre" doc of SOME c => Html.textContent (HtmlCursor.current c) | NONE => ""
          val origTa = case HtmlSelect.selectFirst "textarea" doc of SOME c => Html.textContent (HtmlCursor.current c) | NONE => ""
          val origScript = case HtmlSelect.selectFirst "script" doc of SOME c => Html.textContent (HtmlCursor.current c) | NONE => ""
          val origStyle = case HtmlSelect.selectFirst "style" doc of SOME c => Html.textContent (HtmlCursor.current c) | NONE => ""

          fun checkWidth w =
            let
              val prettyStr = Html.pretty w doc
              val reparsed = Html.parse prettyStr
              val preText =
                case HtmlSelect.selectFirst "pre" reparsed of
                    SOME c => Html.textContent (HtmlCursor.current c)
                  | NONE => ""
              val taText =
                case HtmlSelect.selectFirst "textarea" reparsed of
                    SOME c => Html.textContent (HtmlCursor.current c)
                  | NONE => ""
              val scriptText =
                case HtmlSelect.selectFirst "script" reparsed of
                    SOME c => Html.textContent (HtmlCursor.current c)
                  | NONE => ""
              val styleText =
                case HtmlSelect.selectFirst "style" reparsed of
                    SOME c => Html.textContent (HtmlCursor.current c)
                  | NONE => ""
            in
              check ("pre text preserved at width " ^ Int.toString w, preText = origPre);
              check ("textarea text preserved at width " ^ Int.toString w, taText = origTa);
              check ("script text preserved at width " ^ Int.toString w, scriptText = origScript);
              check ("style text preserved at width " ^ Int.toString w, styleText = origStyle)
            end
        in
          List.app checkWidth widths
        end
    in
      List.app testContent wsContentSamples
    end

  fun testInlinePhrasingPretty () =
    let
      val cases = [
        ("<p>Hello <b>world</b>!</p>", "<p>Hello <b>world</b>!</p>"),
        ("<p>Click <a>here</a>.</p>", "<p>Click <a>here</a>.</p>"),
        ("<p>Code: <code>x = 1;</code>;</p>", "<p>Code: <code>x = 1;</code>;</p>"),
        ("<p>Alpha <em>beta</em> gamma.</p>", "<p>Alpha <em>beta</em> gamma.</p>")
      ]
      fun verify (src, expectedSub) =
        let
          val doc = Html.parse ("<!DOCTYPE html><html><head><title>Test</title></head><body>" ^ src ^ "</body></html>")
          val pstr = Html.pretty 80 doc
        in
          check ("inline phrasing preserved: " ^ expectedSub, String.isSubstring expectedSub pstr)
        end
    in
      List.app verify cases
    end

  fun stripBlockWsDoc (doc : Html.document) : Html.document =
    let
      fun isWsText s =
        CharVector.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s
      fun stripNode (Html.Text s) = Html.Text s
        | stripNode (Html.Comment s) = Html.Comment s
        | stripNode (Html.ProcessingInstruction pi) = Html.ProcessingInstruction pi
        | stripNode (Html.Element el) = Html.Element (stripElem el)
      and stripElem (el : Html.element) : Html.element =
        let
          val tag = lowerStr (#tag el)
          val isBlock =
            tag = "html" orelse tag = "head" orelse tag = "body" orelse
            tag = "div" orelse tag = "ul" orelse tag = "ol" orelse
            tag = "section" orelse tag = "article" orelse tag = "header" orelse
            tag = "footer" orelse tag = "nav" orelse tag = "main" orelse
            tag = "aside" orelse tag = "table" orelse tag = "thead" orelse
            tag = "tbody" orelse tag = "tfoot" orelse tag = "tr"
          val children' =
            if isBlock then
              List.mapPartial (fn Html.Text s => if isWsText s then NONE else SOME (Html.Text s)
                                | n => SOME (stripNode n)) (#children el)
            else
              List.map stripNode (#children el)
        in
          {
            ns = #ns el,
            tag = #tag el,
            attributes = #attributes el,
            children = children',
            templateContent = Option.map (List.map stripNode) (#templateContent el)
          }
        end
      fun stripDocNode (Html.DocElement el) = Html.DocElement (stripElem el)
        | stripDocNode dn = dn
    in
      {
        quirks = #quirks doc,
        encoding = #encoding doc,
        baseUri = #baseUri doc,
        nodes = List.map stripDocNode (#nodes doc)
      }
    end

  fun lawPrettyStructuralPreservation () =
    let
      val testDocs = [
        "<!DOCTYPE html><html><head><title>T</title></head><body><div><p>Para 1</p><p>Para 2</p></div></body></html>",
        "<!DOCTYPE html><html><head><title>T</title></head><body><ul><li>1</li><li>2</li></ul></body></html>",
        "<!DOCTYPE html><html><head><title>T</title></head><body><section><header><h2>Title</h2></header><p>Content</p></section></body></html>"
      ]
      fun verifyStructural (i, s) =
        let
          val doc = Html.parse s
          val pstr = Html.pretty 60 doc
          val reparsed = Html.parse pstr
          val s1 = stripBlockWsDoc doc
          val s2 = stripBlockWsDoc reparsed
          val ok = (s1 = s2)
        in
          check ("structural preservation doc " ^ Int.toString i, ok)
        end
      val indexed = List.tabulate (List.length testDocs, fn idx => (idx + 1, List.nth (testDocs, idx)))
    in
      List.app verifyStructural indexed
    end

  fun lawPrettyToDocConsistency () =
    let
      val testDocs = [
        "<!DOCTYPE html><html><head><title>T</title></head><body><div><p>Test</p></div></body></html>",
        "<!DOCTYPE html><html><body><h1>Header</h1><p>Text</p></body></html>"
      ]
      fun verifyDoc s =
        let
          val doc = Html.parse s
          val pcfg = Html.defaultPrettyConfig
          val r1 = Pretty.render 80 (Html.toDoc pcfg doc)
          val r2 = Html.prettyWith pcfg 80 doc
        in
          r1 = r2
        end
    in
      check ("pretty-to-doc-consistency", List.all verifyDoc testDocs)
    end

  (* ====================================================================
     Family 4: Streaming Writer Symmetry (HtmlStream.writerToSink)
     ==================================================================== *)

  fun emitDocToWriter (w : HtmlStream.writer, doc : Html.document) : unit =
    let
      fun emitElement (el : Html.element) : unit =
        let
          val tag = #tag el
          val isVoid = (#ns el = Html.HtmlNs andalso isVoidElement tag)
          val attrs = List.map (fn a =>
            (case #prefix a of SOME p => p ^ ":" ^ #localName a | NONE => #localName a, #value a)) (#attributes el)
          val isRaw = (#ns el = Html.HtmlNs andalso isRawElement tag)
        in
          if isVoid then
            HtmlStream.writeEvent (w, HtmlStream.WriteVoidTag {name = tag, attributes = attrs})
          else
            let
              val () = HtmlStream.writeEvent (w, HtmlStream.WriteStartTag {name = tag, attributes = attrs})
              val children =
                if #ns el = Html.HtmlNs andalso tag = "template" then
                  case #templateContent el of SOME tc => tc | NONE => #children el
                else #children el
              fun emitChild (Html.Text s) =
                    if isRaw then HtmlStream.writeEvent (w, HtmlStream.WriteRawText s)
                    else HtmlStream.writeEvent (w, HtmlStream.WriteText s)
                | emitChild (Html.Comment s) = HtmlStream.writeEvent (w, HtmlStream.WriteComment s)
                | emitChild (Html.ProcessingInstruction pi) = HtmlStream.writeEvent (w, HtmlStream.WriteProcessingInstruction pi)
                | emitChild (Html.Element cel) = emitElement cel
              val () = List.app emitChild children
              val () = HtmlStream.writeEvent (w, HtmlStream.WriteEndTag tag)
            in
              ()
            end
        end

      fun emitDocNode (Html.DocDoctype dt) =
            HtmlStream.writeEvent (w, HtmlStream.WriteDoctype {
              name = #name dt,
              publicId = #publicId dt,
              systemId = #systemId dt
            })
        | emitDocNode (Html.DocComment s) =
            HtmlStream.writeEvent (w, HtmlStream.WriteComment s)
        | emitDocNode (Html.DocProcessingInstruction pi) =
            HtmlStream.writeEvent (w, HtmlStream.WriteProcessingInstruction pi)
        | emitDocNode (Html.DocElement el) =
            emitElement el
    in
      List.app emitDocNode (#nodes doc)
    end

  fun lawStreamingWriterSymmetry () =
    let
      val sampleDocs = [
        "<!DOCTYPE html><html><head><title>S1</title></head><body><div><p>Hello <b>World</b></p><img src=\"x.png\" alt=\"pic\"><br></div></body></html>",
        "<!DOCTYPE html><html><head><title>S2</title></head><body><!-- comment --><h1>Heading</h1><input type=\"checkbox\" checked></body></html>",
        "<!DOCTYPE html><html><head><title>S3</title><script>var x = 1;</script></head><body><p>Text</p></body></html>"
      ]
      fun verifySymmetry src =
        let
          val doc = Html.parse src
          val partsRev = ref ([] : string list)
          val opts : HtmlStream.write_options = {
            encoding = WhatwgEncoding.Utf8,
            escapeNbsp = false,
            escapeNonAscii = false,
            minimizeBooleanAttrs = true,
            validateBalance = true
          }
          val w = HtmlStream.writerToSink opts (fn s => partsRev := s :: !partsRev)
          val () = emitDocToWriter (w, doc)
          val () = HtmlStream.finishWriter w
          val outStr = String.concat (List.rev (!partsRev))
          val reparsed = Html.parse outStr
        in
          reparsed = doc
        end
    in
      check ("streaming-writer-symmetry", List.all verifySymmetry sampleDocs)
    end

  fun testStreamingWriterNegativeBalance () =
    let
      val opts : HtmlStream.write_options = {
        encoding = WhatwgEncoding.Utf8,
        escapeNbsp = false,
        escapeNonAscii = false,
        minimizeBooleanAttrs = true,
        validateBalance = true
      }
      (* Mismatched end tag *)
      val mismatchedFailed =
        let
          val w = HtmlStream.writerToSink opts (fn _ => ())
          val () = HtmlStream.writeEvent (w, HtmlStream.WriteStartTag {name = "div", attributes = []})
          val () = HtmlStream.writeEvent (w, HtmlStream.WriteEndTag "span")
        in
          false
        end handle HtmlPos.HtmlError _ => true
      val () = check ("negative balance mismatched end tag", mismatchedFailed)

      (* Unclosed tag at finish *)
      val unclosedFailed =
        let
          val w = HtmlStream.writerToSink opts (fn _ => ())
          val () = HtmlStream.writeEvent (w, HtmlStream.WriteStartTag {name = "div", attributes = []})
          val () = HtmlStream.finishWriter w
        in
          false
        end handle HtmlPos.HtmlError _ => true
      val () = check ("negative balance unclosed tag at finish", unclosedFailed)
    in
      ()
    end

  (* ====================================================================
     Family 5: XML Interop (Html.toXml / Html.toXmlCoerce / Html.fromXml)
     ==================================================================== *)

  val xmlAdversarialInputs = [
    "<!DOCTYPE html><html><!-- comment with -- dashes -- --><body><div 1=\"first\" a:b=\"c\" _=\"d\"><p>Hello \012 World</p></div></body><!-- epilog - --></html>",
    "<!DOCTYPE html><html><!-- a--b--c- --><body><span class=test class=duplicate>Content</span></body></html>",
    "<!DOCTYPE html><html><body><div a=\"1\" a=\"2\" A=\"3\"><p>Dup</p></div></body></html>",
    "<!DOCTYPE html><html><body><svg><rect width=\"10\" height=\"20\"/></svg><math><mi>x</mi></math></body></html>",
    "<!DOCTYPE html><html><body><template><p>Inert</p></template></body></html>"
  ]

  fun testXmlCoerceTotality () =
    let
      fun verifyInput src =
        let
          val doc = Html.parse src
          val xdoc = Html.toXmlCoerce doc
          val xstr = Xml.toString xdoc
          val reparsed = Xml.parse xstr
        in
          #localName (#name (#root reparsed)) = "html"
        end
    in
      check ("xml-coerce-totality", List.all verifyInput xmlAdversarialInputs)
    end

  fun testXmlStrictRejection () =
    let
      (* Invalid XML 1.0 character (U+000C Form Feed) *)
      val badCharDoc = Html.parse "<!DOCTYPE html><html><body><p>Hello\012World</p></body></html>"
      val strictFailedChar =
        (Html.toXml badCharDoc; false) handle HtmlPos.HtmlError _ => true
      val () = check ("strict toXml rejects invalid XML char", strictFailedChar)

      (* Comment containing -- *)
      val badCommentDoc = Html.parse "<!DOCTYPE html><html><!-- bad -- comment --><body><p>Test</p></body></html>"
      val strictFailedComment =
        (Html.toXml badCommentDoc; false) handle HtmlPos.HtmlError _ => true
      val () = check ("strict toXml rejects comment with --", strictFailedComment)

      (* Comment ending with - *)
      val badCommentTrailingDoc : Html.document = {
        quirks = Html.NoQuirks,
        encoding = WhatwgEncoding.Utf8,
        baseUri = NONE,
        nodes = [Html.DocComment "bad comment-",
                 Html.DocElement {
                   ns = Html.HtmlNs,
                   tag = "html",
                   attributes = [],
                   children = [],
                   templateContent = NONE
                 }]
      }
      val strictFailedTrailing =
        (Html.toXml badCommentTrailingDoc; false) handle HtmlPos.HtmlError _ => true
      val () = check ("strict toXml rejects comment ending with -", strictFailedTrailing)
    in
      ()
    end

  fun testXmlRoundTripFidelity () =
    let
      val xmlSafeDocs = [
        "<!DOCTYPE html><html><head><title>XML Safe</title></head><body><div id=\"main\" class=\"box\"><p>Safe text content</p></div></body></html>",
        "<!DOCTYPE html><html><head><title>Safe 2</title></head><body><!-- safe comment --><h1>Heading</h1></body></html>"
      ]
      fun verifyRoundTrip src =
        let
          val doc = Html.parse src
          val xdoc = Html.toXml doc
          val reparsedDoc = Html.fromXml xdoc
          val rootTag =
            case Html.rootElement reparsedDoc of
                SOME el => #tag el
              | NONE => ""
          val titleText = Html.titleText reparsedDoc
        in
          rootTag = "html" andalso titleText = Html.titleText doc
        end
    in
      check ("xml-roundtrip-fidelity", List.all verifyRoundTrip xmlSafeDocs)
    end

  (* ====================================================================
     Family 8: WHATWG Encoding & Sniffing Laws (Milestone T3)
     ==================================================================== *)

  fun lawMultiEncodingParseBytesEquivalence () =
    let
      val cfg = HtmlConfig.default

      (* Test 1: UTF-8 without BOM *)
      val srcUtf8 = "<!DOCTYPE html><html><head><title>Test</title></head><body><p>Hello world</p></body></html>"
      val docUtf8Expected = Html.parse srcUtf8
      val bytesUtf8 = Byte.stringToBytes srcUtf8
      val docUtf8Actual = Html.parseBytes cfg bytesUtf8
      val () = check ("utf8-no-bom-nodes", #nodes docUtf8Actual = #nodes docUtf8Expected)
      val () = check ("utf8-no-bom-quirks", #quirks docUtf8Actual = #quirks docUtf8Expected)
      val () = check ("utf8-no-bom-encoding", #encoding docUtf8Actual = WhatwgEncoding.Utf8)

      (* Test 2: UTF-8 with BOM *)
      val bomUtf8 = Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]
      val bytesUtf8Bom = Word8Vector.concat [bomUtf8, bytesUtf8]
      val docUtf8Bom = Html.parseBytes cfg bytesUtf8Bom
      val () = check ("utf8-bom-nodes", #nodes docUtf8Bom = #nodes docUtf8Expected)
      val () = check ("utf8-bom-encoding", #encoding docUtf8Bom = WhatwgEncoding.Utf8)

      (* Test 3: UTF-16BE with BOM *)
      val bomUtf16BE = Word8Vector.fromList [0wxFE, 0wxFF]
      val rawUtf16BE = WhatwgEncoding.encodeString (WhatwgEncoding.Utf16BE, WhatwgEncoding.EncodeFatal, srcUtf8)
      val bytesUtf16BE = Word8Vector.concat [bomUtf16BE, rawUtf16BE]
      val docUtf16BE = Html.parseBytes cfg bytesUtf16BE
      val () = check ("utf16be-bom-nodes", #nodes docUtf16BE = #nodes docUtf8Expected)
      val () = check ("utf16be-bom-encoding", #encoding docUtf16BE = WhatwgEncoding.Utf16BE)

      (* Test 4: UTF-16LE with BOM *)
      val bomUtf16LE = Word8Vector.fromList [0wxFF, 0wxFE]
      val rawUtf16LE = WhatwgEncoding.encodeString (WhatwgEncoding.Utf16LE, WhatwgEncoding.EncodeFatal, srcUtf8)
      val bytesUtf16LE = Word8Vector.concat [bomUtf16LE, rawUtf16LE]
      val docUtf16LE = Html.parseBytes cfg bytesUtf16LE
      val () = check ("utf16le-bom-nodes", #nodes docUtf16LE = #nodes docUtf8Expected)
      val () = check ("utf16le-bom-encoding", #encoding docUtf16LE = WhatwgEncoding.Utf16LE)

      (* Test 5: Windows-1252 with <meta charset="windows-1252"> *)
      val srcWin = "<!DOCTYPE html><html><head><meta charset=\"windows-1252\"><title>Win</title></head><body><p>Hello \194\169 2026</p></body></html>"
      val docWinExpected = Html.parse srcWin
      val bytesWin = WhatwgEncoding.encodeString (WhatwgEncoding.Windows1252, WhatwgEncoding.EncodeFatal, srcWin)
      val docWinActual = Html.parseBytes cfg bytesWin
      val () = check ("win1252-meta-nodes", #nodes docWinActual = #nodes docWinExpected)
      val () = check ("win1252-meta-encoding", #encoding docWinActual = WhatwgEncoding.Windows1252)

      (* Test 6: Shift_JIS with <meta charset="shift_jis"> *)
      val srcSjis = "<!DOCTYPE html><html><head><meta charset=\"shift_jis\"><title>" ^ Utf8.implode [0x30C6, 0x30B9, 0x30C8] ^ "</title></head><body><p>OK</p></body></html>"
      val docSjisExpected = Html.parse srcSjis
      val bytesSjis = WhatwgEncoding.encodeString (WhatwgEncoding.ShiftJis, WhatwgEncoding.EncodeFatal, srcSjis)
      val docSjisActual = Html.parseBytes cfg bytesSjis
      val () = check ("sjis-meta-nodes", #nodes docSjisActual = #nodes docSjisExpected)
      val () = check ("sjis-meta-encoding", #encoding docSjisActual = WhatwgEncoding.ShiftJis)

      (* Test 7: GBK with <meta charset="gbk"> *)
      val srcGbk = "<!DOCTYPE html><html><head><meta charset=\"gbk\"><title>" ^ Utf8.implode [0x4E2D, 0x6587] ^ "</title></head><body><p>OK</p></body></html>"
      val docGbkExpected = Html.parse srcGbk
      val bytesGbk = WhatwgEncoding.encodeString (WhatwgEncoding.Gbk, WhatwgEncoding.EncodeFatal, srcGbk)
      val docGbkActual = Html.parseBytes cfg bytesGbk
      val () = check ("gbk-meta-nodes", #nodes docGbkActual = #nodes docGbkExpected)
      val () = check ("gbk-meta-encoding", #encoding docGbkActual = WhatwgEncoding.Gbk)
    in
      ()
    end

  fun lawBomPrecedenceOverMeta () =
    let
      val cfg = HtmlConfig.default

      (* Document declares <meta charset="windows-1252">, but starts with UTF-8 BOM *)
      val srcWithWinMeta = "<!DOCTYPE html><html><head><meta charset=\"windows-1252\"></head><body><p>UTF-8 BOM wins</p></body></html>"
      val bomUtf8 = Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]
      val bytesWithBom = Word8Vector.concat [bomUtf8, Byte.stringToBytes srcWithWinMeta]
      val docBom = Html.parseBytes cfg bytesWithBom
      val () = check ("utf8-bom-overrides-win1252-meta", #encoding docBom = WhatwgEncoding.Utf8)

      (* Document declares <meta charset="utf-8">, but starts with UTF-16BE BOM *)
      val srcWithUtf8Meta = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body><p>UTF-16BE wins</p></body></html>"
      val bomUtf16BE = Word8Vector.fromList [0wxFE, 0wxFF]
      val rawUtf16BE = WhatwgEncoding.encodeString (WhatwgEncoding.Utf16BE, WhatwgEncoding.EncodeFatal, srcWithUtf8Meta)
      val bytesWithUtf16Bom = Word8Vector.concat [bomUtf16BE, rawUtf16BE]
      val docUtf16Bom = Html.parseBytes cfg bytesWithUtf16Bom
      val () = check ("utf16be-bom-overrides-utf8-meta", #encoding docUtf16Bom = WhatwgEncoding.Utf16BE)

      (* Document declares <meta charset="utf-8">, but starts with UTF-16LE BOM *)
      val bomUtf16LE = Word8Vector.fromList [0wxFF, 0wxFE]
      val rawUtf16LE = WhatwgEncoding.encodeString (WhatwgEncoding.Utf16LE, WhatwgEncoding.EncodeFatal, srcWithUtf8Meta)
      val bytesWithUtf16LeBom = Word8Vector.concat [bomUtf16LE, rawUtf16LE]
      val docUtf16LeBom = Html.parseBytes cfg bytesWithUtf16LeBom
      val () = check ("utf16le-bom-overrides-utf8-meta", #encoding docUtf16LeBom = WhatwgEncoding.Utf16LE)
    in
      ()
    end

  fun lawTransportEncodingPrecedence () =
    let
      val defaultCfg = HtmlConfig.default
      val overrideCfg = HtmlConfig.withEncoding (SOME WhatwgEncoding.Windows1252) defaultCfg

      (* Document has <meta charset="utf-8"> and no BOM, but transport specifies windows-1252 *)
      val src = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body><p>Euro: \128</p></body></html>"
      val rawBytes = Byte.stringToBytes src
      val doc = Html.parseBytes overrideCfg rawBytes
      val () = check ("transport-encoding-overrides-meta", #encoding doc = WhatwgEncoding.Windows1252)

      (* Check that byte 0x80 was decoded as Euro sign in windows-1252 rather than replacement *)
      val pText =
        case HtmlSelect.selectFirst "p" doc of
            SOME c => Html.textContent (HtmlCursor.current c)
          | NONE => ""
      val () = check ("transport-decoded-euro", String.isSubstring "\226\130\172" pText)
    in
      ()
    end

  (* ====================================================================
     Test Suite Registration
     ==================================================================== *)

  val tests =
    Test.describe "html/props_codec"
      [
        (* Family 1: Entity & Character Reference Decoding *)
        Test.it "family1-entity-completeness" testEntityCompleteness,
        Test.it "family1-entity-longest-prefix" lawEntityLongestPrefix,
        Test.it "family1-semicolonless-attribute-boundary" lawSemicolonLessAttributeBoundary,
        Test.it "family1-numeric-charref-remapping" lawNumericCharRefRemapping,

        (* Family 2: §13.4 Fragment Parsing *)
        Test.it "family2-fragment-roundtrip" testFragmentRoundTrip,
        Test.it "family2-fragment-full-doc-equivalence" lawFragmentFullDocEquivalence,
        Test.it "family2-fragment-raw-rcdata-isolation" testRawRcdataIsolation,

        (* Family 3: Pretty-Printing Safety *)
        Test.it "family3-pretty-whitespace-preservation" testWhitespacePreservation,
        Test.it "family3-pretty-inline-phrasing" testInlinePhrasingPretty,
        Test.it "family3-pretty-structural-preservation" lawPrettyStructuralPreservation,
        Test.it "family3-pretty-to-doc-consistency" lawPrettyToDocConsistency,

        (* Family 4: Streaming Writer Symmetry *)
        Test.it "family4-streaming-writer-symmetry" lawStreamingWriterSymmetry,
        Test.it "family4-streaming-writer-negative-balance" testStreamingWriterNegativeBalance,

        (* Family 5: XML Interop *)
        Test.it "family5-xml-coerce-totality" testXmlCoerceTotality,
        Test.it "family5-xml-strict-rejection" testXmlStrictRejection,
        Test.it "family5-xml-roundtrip-fidelity" testXmlRoundTripFidelity,

        (* Family 8: WHATWG Encoding & Sniffing Laws *)
        Test.it "family8-multi-encoding-parsebytes-equivalence" lawMultiEncodingParseBytesEquivalence,
        Test.it "family8-bom-precedence-over-meta" lawBomPrecedenceOverMeta,
        Test.it "family8-transport-encoding-precedence" lawTransportEncodingPrecedence
      ]
end

structure HtmlPropsCodecTestsMain =
  Main (struct val name = "html/props_codec" val tests = HtmlPropsCodecTests.tests end)

val () = HtmlPropsCodecTestsMain.main ()
