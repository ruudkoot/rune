(* libraries: test/unit unicode pretty color *)
(* Unit tests for CssBuild, CssDoc lossless CST, CssCursor Huet zipper,
   CssConfig bounds/strictness, and CssStream pull/push/writer parity. *)
structure CssDocTests =
struct
  val check = Expect.that

  fun testCssBuildAndDoc () =
    let
      val sh = CssBuild.sheet [
        CssBuild.namespace (SOME "svg", "http://www.w3.org/2000/svg"),
        CssBuild.importRule ("base.css", SOME "screen"),
        CssBuild.rule ("a > b.c", [
          CssBuild.decl ("color", "red"),
          CssBuild.importantDecl ("margin", "4px"),
          CssBuild.customProp ("--accent", "#0af")
        ]),
        CssBuild.media ("(min-width: 600px)", [
          CssBuild.rule ("b.c", CssBuild.decls [("padding", "8px")])
        ]),
        CssBuild.supports ("(display: grid)", [
          CssBuild.rule (".grid", CssBuild.decls [("display", "grid")])
        ]),
        CssBuild.fontFace [CssBuild.decl ("font-family", "\"Inter\"")],
        CssBuild.keyframes ("fade", [(["0%", "100%"], [CssBuild.decl ("opacity", "1")])])
      ]
      val () = check ("CssBuild sheet length = 7", length sh = 7)
      val badSel =
        (ignore (CssBuild.sel "a >"); false)
        handle CssPos.CssError e => #category e = CssPos.Selector
      val () = check ("CssBuild.sel rejects invalid selector", badSel)

      val src =
        "/* keep banner */\r\n" ^
        "body {\r\n" ^
        "  color: black; /* keep inline comment */\r\n" ^
        "  font-size: 14px;\r\n" ^
        "}\r\n" ^
        ".card { margin: 8px; }\r\n"
      val d0 = CssDoc.parse src
      val st0 = CssDoc.diffStats d0
      val () = check ("zero-edit toString verbatim", CssDoc.toString d0 = src)
      val () = check ("zero-edit toBytes verbatim",
        CssDoc.toBytes d0 = Byte.stringToBytes src)
      val () = check ("zero-edit diffStats 100% preserved",
        #preservedBytes st0 = #totalBytes st0
        andalso #rewrittenNodes st0 = 0
        andalso #insertedNodes st0 = 0
        andalso #deletedNodes st0 = 0)
      val () = check ("ruleCount and findRules",
        CssDoc.ruleCount d0 = 2
        andalso CssDoc.findRules (d0, ".card") = [1]
        andalso Option.isSome (CssDoc.getRule (d0, 0)))

      val d1 = CssDoc.setDeclaration (d0, 0, "color", "navy", true)
      val s1 = CssDoc.toString d1
      val () = check ("setDeclaration updates color and keeps banner/CRLF",
        String.isSubstring "color: navy !important" s1
        andalso String.isSubstring "/* keep banner */\r\n" s1
        andalso String.isSubstring ".card { margin: 8px; }" s1)

      val d2 = CssDoc.deleteDeclaration (d1, 0, "font-size")
      val () = check ("deleteDeclaration deletes font-size",
        not (String.isSubstring "font-size" (CssDoc.toString d2)))

      val d3 = CssDoc.appendItem (d2, CssBuild.rule ("footer", [CssBuild.decl ("border", "none")]))
      val () = check ("appendItem increments ruleCount", CssDoc.ruleCount d3 = 3)
      val d4 = CssDoc.deleteItem (d3, 1)
      val () = check ("deleteItem removes .card", CssDoc.ruleCount d4 = 2)

      val dFromSheet = CssDoc.fromSheet CssConfig.compactEmit (CssDoc.toSheet d0)
      val () = check ("fromSheet compactEmit minifies output",
        String.size (CssDoc.toString dFromSheet) > 10
        andalso not (String.isSubstring "\n" (CssDoc.toString dFromSheet)))

      (* Regression: setDeclaration inserts missing semicolon before appending *)
      val dNoSemi = CssDoc.setDeclaration (CssDoc.parse "a { color: red }", 0, "margin", "4px", false)
      val () = check ("setDeclaration adds missing semicolon to previous decl",
        String.isSubstring "color: red;" (CssDoc.toString dNoSemi)
        andalso String.isSubstring "margin: 4px;" (CssDoc.toString dNoSemi)
        andalso length (CssSyntax.parseDeclarations (case CssSheet.parse (CssDoc.toString dNoSemi) of
                  [CssSheet.StyleRule {declarations, ...}] => CssSyntax.formatDeclarations declarations
                | _ => "")) = 2)

      (* Regression: custom properties stay case-sensitive in CssDoc *)
      val dCustom0 = CssDoc.parse "a { --Color: red; --color: blue; }"
      val dCustom1 = CssDoc.setDeclaration (dCustom0, 0, "--color", "green", false)
      val () = check ("setDeclaration keeps --* custom properties case-sensitive",
        String.isSubstring "--Color: red;" (CssDoc.toString dCustom1)
        andalso String.isSubstring "--color: green;" (CssDoc.toString dCustom1))

      (* Regression: escaped brace in selector does not split rule *)
      val dEsc = CssDoc.parse ".a\\{b { color: red; }"
      val () = check ("escaped brace in selector parses as 1 rule verbatim",
        CssDoc.ruleCount dEsc = 1 andalso CssDoc.toString dEsc = ".a\\{b { color: red; }")

      (* Regression: CssBuild.fontFace matches CssSheet.buildFontFace *)
      val ffBuilt = CssBuild.fontFace [
        CssBuild.decl ("font-family", "\"First\""),
        CssBuild.decl ("font-family", "\"Inter\""),
        CssBuild.decl ("src", "url(\"a.woff2\"), url(\"a.ttf\")")
      ]
      val () = check ("CssBuild.fontFace uses last descriptor, unquotes family, splits src",
        case ffBuilt of
          CssSheet.FontFaceRule ff => #family ff = SOME "Inter" andalso length (#src ff) = 2
        | _ => false)

      val tmp = OS.FileSys.tmpName ()
      val () = CssDoc.writeFile tmp d0
      val uStats = CssDoc.updateFile CssConfig.default tmp
                     (fn d => CssDoc.setDeclaration (d, 1, "margin", "12px", false))
      val () = check ("updateFile recorded rewrite", #rewrittenNodes uStats >= 1)
      val reloaded = CssDoc.parseFile CssConfig.default tmp
      val () = check ("updateFile persisted",
        String.isSubstring "12px" (CssDoc.toString reloaded))
      val () = OS.FileSys.remove tmp handle _ => ()
    in ()
    end

  fun testCssCursor () =
    let
      val src =
        "/* c1 */\n" ^
        "a { color: red; margin: 2px; }\n" ^
        "@media screen { b { padding: 4px; } }\n"
      val d0 = CssDoc.parse src
      val c0 = valOf (CssCursor.fromDoc d0)
      val decl0 = valOf (CssCursor.firstChild c0)
      val () = check ("decl0 rawText mentions color",
        String.isSubstring "color" (CssCursor.rawText decl0))
      val decl1 = valOf (CssCursor.nextSibling decl0)
      val () = check ("prevSibling returns to decl0",
        case CssCursor.current (valOf (CssCursor.prevSibling decl1)) of
          CssCursor.FocusDecl dd => #name dd = "color"
        | _ => false)

      (* insertDeclarationAfter keeps focus on original declaration *)
      val inserted = CssCursor.insertDeclarationAfter (CssBuild.decl ("opacity", "0.5")) decl0
      val () = check ("insertDeclarationAfter keeps focus on color",
        case CssCursor.current inserted of
          CssCursor.FocusDecl dd => #name dd = "color"
        | _ => false)
      val replaced = CssCursor.replaceDeclaration ("color", "blue", false) inserted
      val dZip = CssCursor.toDoc replaced
      val () = check ("cursor edits reflected in zipped doc and preserve comment",
        String.isSubstring "/* c1 */" (CssDoc.toString dZip)
        andalso String.isSubstring "opacity: 0.5" (CssDoc.toString dZip)
        andalso String.isSubstring "color: blue" (CssDoc.toString dZip))

      val mediaCur = valOf (CssCursor.nextSibling (CssCursor.root replaced))
      val () = check ("mediaCur is FocusAtBlock",
        case CssCursor.current mediaCur of CssCursor.FocusAtBlock _ => true | _ => false)
      val innerRule = valOf (CssCursor.downIndex (mediaCur, 0))
      val appended = CssCursor.appendDeclaration (CssBuild.decl ("gap", "6px")) innerRule
      val () = check ("appendDeclaration inside @media rule",
        String.isSubstring "gap: 6px" (CssDoc.toString (CssCursor.toDoc appended)))
      (* Regression: appendDeclaration inserts missing semicolon on preceding decl *)
      val cNoSemi = valOf (CssCursor.fromDoc (CssDoc.parse "a { color: red }"))
      val cAppended = CssCursor.appendDeclaration (CssBuild.decl ("margin", "2px")) cNoSemi
      val () = check ("appendDeclaration inserts missing semicolon before appended decl",
        String.isSubstring "color: red;" (CssDoc.toString (CssCursor.toDoc cAppended))
        andalso String.isSubstring "margin: 2px;" (CssDoc.toString (CssCursor.toDoc cAppended)))
      val deleted = CssCursor.delete (valOf (CssCursor.firstChild (CssCursor.root appended)))
      val () = check ("delete declaration succeeds", Option.isSome deleted)

      (* O(N) sequential sibling traversal over 500 rules *)
      val many = String.concat (List.tabulate (500, fn i =>
        ".r" ^ Int.toString i ^ " { z-index: " ^ Int.toString i ^ "; }\n"))
      val cur0 = valOf (CssCursor.fromDoc (CssDoc.parse many))
      fun walkRight (c, count) =
        case CssCursor.nextSibling c of
          NONE => (c, count)
        | SOME nxt => walkRight (nxt, count + 1)
      fun walkLeft (c, count) =
        case CssCursor.prevSibling c of
          NONE => count
        | SOME prv => walkLeft (prv, count + 1)
      val (lastC, fwd) = walkRight (cur0, 1)
      val bwd = walkLeft (lastC, 1)
      val () = check ("500-rule sibling walk forward & back", fwd = 500 andalso bwd = 500)
    in ()
    end

  fun testCssStreamAndLimits () =
    let
      val css = "/* hi */\na, b { color: red; margin: 0 !important; }\n@media print { p { opacity: 1; } }\n"
      val pullEvs = List.map #1 (CssStream.toList (CssStream.fromString CssConfig.default css))
      val bv = Byte.stringToBytes css
      val n = Word8Vector.length bv
      fun feedAll (i, pd, acc) =
        if i >= n then acc @ List.map #1 (CssStream.finishPush pd)
        else
          let
            val (evs, pd') = CssStream.feed (pd, Word8VectorSlice.slice (bv, i, SOME 1))
          in feedAll (i + 1, pd', acc @ List.map #1 evs)
          end
      val pushEvs = feedAll (0, CssStream.pushDecoder CssConfig.default, [])
      val () = check ("1-byte push matches pull event count", length pullEvs = length pushEvs)

      val chunksOut = ref ([] : Word8Vector.vector list)
      val w = CssStream.writerToSink CssConfig.default (fn c => chunksOut := c :: !chunksOut)
      val () = List.app (fn ev => CssStream.writeEvent (w, ev)) pullEvs
      val () = CssStream.finishWriter w
      val emitted = Byte.bytesToString (Word8Vector.concat (List.rev (!chunksOut)))
      val reparsed = CssStream.toList (CssStream.fromString CssConfig.default emitted)
      val () = check ("writer -> reader preserves event count", length reparsed = length pullEvs)

      (* Negative: unclosed rule in writer raises Serialization *)
      val wBad = CssStream.writerToSink CssConfig.default (fn _ => ())
      val () = CssStream.writeEvent (wBad, CssStream.StartRule {selectors = "a"})
      val unclosedErr =
        (CssStream.finishWriter wBad; false)
        handle CssPos.CssError e => #category e = CssPos.Selector orelse #category e = CssPos.Serialization
      val () = check ("finishWriter rejects unclosed rule", unclosedErr)

      (* Strict config & limits *)
      val strictErr =
        (ignore (CssDoc.parseWith (CssConfig.withSourceName (SOME "bad.css") CssConfig.strict) "a > { color: red; }"); false)
        handle CssPos.CssError e =>
          String.isSubstring "bad.css" (CssPos.formatError e)
          andalso String.size (CssPos.formatErrorWithSource ("a > { color: red; }", e)) > 0
      val () = check ("strict mode formats error with source name", strictErr)

      val smallLim : CssConfig.limits = {
        maxInputBytes = SOME 64,
        maxTokens = SOME 1000,
        maxRules = SOME 2,
        maxDepth = SOME 2,
        maxSelectors = SOME 10
      }
      val limCfg = CssConfig.withLimits smallLim CssConfig.default
      val limBytesErr =
        (ignore (CssDoc.parseWith limCfg (String.concat (List.tabulate (20, fn _ => "a{}")))); false)
        handle CssPos.CssError e => #category e = CssPos.Limit
      val () = check ("maxInputBytes limit enforced", limBytesErr)

      (* Regression: CssStream strict unclosed string & comment, escaped \/ + *, mismatched EndAtRule *)
      val unclosedStrErr =
        (ignore (CssStream.toList (CssStream.fromString CssConfig.strict "a { content: \"unclosed")); false)
        handle CssPos.CssError e => #code e = "E_UNCLOSED_STRING"
      val unclosedCmtErr =
        (ignore (CssStream.toList (CssStream.fromString CssConfig.strict "a { /* unclosed")); false)
        handle CssPos.CssError e => #code e = "E_UNCLOSED_COMMENT"
      val escSlashEvs = List.map #1 (CssStream.toList (CssStream.fromString CssConfig.default "a { content: \\/*ok; }"))
      val mismatchAtErr =
        let
          val wm = CssStream.writerToSink CssConfig.default (fn _ => ())
          val () = CssStream.writeEvent (wm, CssStream.StartAtRule {name = "media", prelude = "screen"})
        in
          (CssStream.writeEvent (wm, CssStream.EndAtRule {name = "supports"}); false)
          handle CssPos.CssError e => #code e = "E_UNBALANCED_AT"
        end
      val () = check ("strict CssStream rejects unclosed string and comment at EOF",
        unclosedStrErr andalso unclosedCmtErr)
      val () = check ("escaped \\/ followed by * does not open comment in CssStream",
        length escSlashEvs = 3)
      val () = check ("CssStream writer rejects mismatched EndAtRule name", mismatchAtErr)
    in ()
    end

  val tests =
    Test.describe "css/doc"
      [Test.it "css-build-and-doc" testCssBuildAndDoc,
       Test.it "css-cursor" testCssCursor,
       Test.it "css-stream-and-limits" testCssStreamAndLimits]
end

structure CssDocTestsMain = Main (struct val name = "css/doc" val tests = CssDocTests.tests end)
val () = CssDocTestsMain.main ()
