(* libraries: test/unit unicode json *)
(* Lossless span-preserving CST minimal-diff update tests (JsonDoc & JsonCursor):
   zero-edit identity, tsconfig.json / package.json surgical updates, inline &
   header JSONC comments, comma-before-comment invariant, lossless RFC 6902 &
   RFC 7396 patching, Huet zipper cursor, and atomic writeFile/updateFile. *)
structure JsonUpdateTest =
struct
  val check = Expect.that

  val tsconfigSample =
    "// TypeScript workspace config\n"
    ^ "{\n"
    ^ "  /* Compiler target settings */\n"
    ^ "  \"compilerOptions\": {\n"
    ^ "    \"target\": \"ES2020\", // emit modern JS\n"
    ^ "    \"module\": \"ESNext\",\n"
    ^ "    \"strict\": true, // keep strict mode\n"
    ^ "    \"lib\": [\"ES2020\", \"DOM\"],\n"
    ^ "  },\n"
    ^ "  \"include\": [\"src/**/*\"],\n"
    ^ "}\n"

  fun testZeroEditIdentity () =
    let
      val weird =
        "{\r\n"
        ^ "  \"num\"   :  1.00,\r\n"
        ^ "  \"exp\"   :  1e+03,\r\n"
        ^ "  \"esc\"   :  \"\\u0041\\u0042\",\r\n"
        ^ "  \"compact\": [1, 2, 3]\r\n"
        ^ "}\r\n"
      val d1 = JsonDoc.parse weird
      val d2 = JsonDoc.parseWith JsonConfig.jsonc tsconfigSample
      val bomStr = "\239\187\191{\"a\": 1}\n"
      val d3 = JsonDoc.parseWith JsonConfig.jsonc bomStr
      val st1 = JsonDoc.diffStats d1
    in
      check ("CRLF + weird formatting zero-edit verbatim", JsonDoc.toString d1 = weird);
      check ("zero-edit diffStats 100% preserved",
             #preservedBytes st1 = #totalBytes st1 andalso #rewrittenNodes st1 = 0);
      check ("commented JSONC tsconfig zero-edit verbatim", JsonDoc.toString d2 = tsconfigSample);
      check ("UTF-8 BOM preserved by toBytes", Byte.bytesToString (JsonDoc.toBytes d3) = bomStr)
    end

  fun testSurgicalUpdateAndComments () =
    let
      val d0 = JsonDoc.parseWith JsonConfig.jsonc tsconfigSample
      val d1 = JsonDoc.set (d0, JsonPointer.parse "/compilerOptions/target", Json.String "ES2022")
      val out1 = JsonDoc.toString d1
      val st1 = JsonDoc.diffStats d1
      val expected1 =
        "// TypeScript workspace config\n"
        ^ "{\n"
        ^ "  /* Compiler target settings */\n"
        ^ "  \"compilerOptions\": {\n"
        ^ "    \"target\": \"ES2022\", // emit modern JS\n"
        ^ "    \"module\": \"ESNext\",\n"
        ^ "    \"strict\": true, // keep strict mode\n"
        ^ "    \"lib\": [\"ES2020\", \"DOM\"],\n"
        ^ "  },\n"
        ^ "  \"include\": [\"src/**/*\"],\n"
        ^ "}\n"
      (* Adding a new member after a member WITH an inline comment and NO trailing comma *)
      val noTrail =
        "{\n"
        ^ "  \"name\": \"app\", // app name\n"
        ^ "  \"version\": \"1.0.0\" // release\n"
        ^ "}\n"
      val dNoTrail = JsonDoc.parseWith JsonConfig.jsonc noTrail
      val dAdded = JsonDoc.set (dNoTrail, JsonPointer.parse "/private", Json.Bool true)
      val outAdded = JsonDoc.toString dAdded
      val reparsedAdded = Json.parseWith JsonConfig.jsonc outAdded
    in
      check ("1-line surgical tsconfig update keeps all comments & formatting", out1 = expected1);
      check ("diffStats preserves >85% bytes on 1-key edit",
             #preservedBytes st1 * 100 > #totalBytes st1 * 85 andalso #rewrittenNodes st1 = 1);
      check ("comma inserted BEFORE inline comment (not commented out!)",
             String.isSubstring "\"version\": \"1.0.0\", // release\n  \"private\": true" outAdded
             andalso Json.getField ("private", reparsedAdded) = SOME (Json.Bool true));
      check ("headerComment & inlineComment getters",
             JsonDoc.headerComment (d0, JsonPointer.root) = SOME "TypeScript workspace config"
             andalso JsonDoc.headerComment (d0, JsonPointer.parse "/compilerOptions") = SOME "Compiler target settings"
             andalso JsonDoc.inlineComment (d0, JsonPointer.parse "/compilerOptions/target") = SOME "emit modern JS");
      check ("setHeaderComment & setInlineComment",
             let
               val d2 = JsonDoc.setInlineComment (d0, JsonPointer.parse "/compilerOptions/module", SOME "ESM output")
               val d3 = JsonDoc.setHeaderComment (d2, JsonPointer.parse "/include", SOME "Files to compile")
             in
               JsonDoc.inlineComment (d3, JsonPointer.parse "/compilerOptions/module") = SOME "ESM output"
               andalso JsonDoc.headerComment (d3, JsonPointer.parse "/include") = SOME "Files to compile"
               andalso Json.equal (Json.parseWith JsonConfig.jsonc (JsonDoc.toString d3), JsonDoc.toValue d0)
             end);
      check ("strict RFC 8259 rejects setInlineComment with DialectError",
             (ignore (JsonDoc.setInlineComment (JsonDoc.parse "{\"a\":1}", JsonPointer.parse "/a", SOME "x")); false)
             handle JsonPos.JsonError e => #category e = JsonPos.DialectError)
    end

  fun testInsertDeleteRenameAndLosslessPatch () =
    let
      val d0 = JsonDoc.parseWith JsonConfig.jsonc tsconfigSample
      val d1 = JsonDoc.insertBefore (d0, JsonPointer.parse "/compilerOptions", "module", "jsx", Json.String "react-jsx")
      val d2 = JsonDoc.renameKey (d1, JsonPointer.parse "/compilerOptions", "strict", "strictMode")
      val d3 = JsonDoc.delete (d2, JsonPointer.parse "/compilerOptions/module")
      val d4 = JsonDoc.appendArray (d3, JsonPointer.parse "/compilerOptions/lib", Json.String "WebWorker")
      val d5 = JsonDoc.prependArray (d4, JsonPointer.parse "/compilerOptions/lib", Json.String "ES2019")
      val s5 = JsonDoc.toString d5
      val v5 = Json.parseWith JsonConfig.jsonc s5
      (* Lossless RFC 6902 applyPatch & RFC 7396 applyMergePatch *)
      val patch = JsonPatch.fromJson (Json.parse (
        "[{\"op\":\"replace\",\"path\":\"/compilerOptions/target\",\"value\":\"ES2023\"},"
        ^ "{\"op\":\"add\",\"path\":\"/compilerOptions/outDir\",\"value\":\"dist\"}]"))
      val dp = JsonDoc.applyPatch (d0, patch)
      val dm = JsonDoc.applyMergePatch (d0, Json.parse "{\"compilerOptions\":{\"module\":null,\"noEmit\":true}}")
    in
      check ("insertBefore/renameKey/delete/append/prepend produce valid JSONC",
             Json.equal (v5, JsonDoc.toValue d5)
             andalso JsonDoc.keys (d5, JsonPointer.parse "/compilerOptions") = ["target", "jsx", "strictMode", "lib"]
             andalso String.isSubstring "// keep strict mode" s5
             andalso String.isSubstring "// emit modern JS" s5);
      check ("lossless RFC 6902 applyPatch preserves comments",
             String.isSubstring "\"target\": \"ES2023\", // emit modern JS" (JsonDoc.toString dp)
             andalso String.isSubstring "/* Compiler target settings */" (JsonDoc.toString dp)
             andalso Json.equal (JsonDoc.toValue dp, JsonPatch.apply (patch, JsonDoc.toValue d0)));
      check ("lossless RFC 7396 applyMergePatch preserves comments",
             String.isSubstring "// emit modern JS" (JsonDoc.toString dm)
             andalso JsonDoc.get (dm, JsonPointer.parse "/compilerOptions/module") = NONE
             andalso JsonDoc.get (dm, JsonPointer.parse "/compilerOptions/noEmit") = SOME (Json.Bool true));
      (* Strict RFC 8259 delete last item strips comma *)
      check ("strict RFC 8259 delete last member strips comma cleanly",
             let
               val d = JsonDoc.delete (JsonDoc.parse "{\n  \"a\": 1,\n  \"b\": 2\n}\n", JsonPointer.parse "/b")
               val s = JsonDoc.toString d
             in Json.equal (Json.parse s, Json.Object [("a", Json.Number "1")]) end)
    end

  fun testCursorZipper () =
    let
      val d0 = JsonDoc.parseWith JsonConfig.jsonc tsconfigSample
      val c0 = JsonCursor.fromDoc d0
      val cOpts = valOf (JsonCursor.downKey (c0, "compilerOptions"))
      val cTarget = valOf (JsonCursor.firstChild cOpts)
      val cModule = valOf (JsonCursor.nextSibling cTarget)
      val cBack = valOf (JsonCursor.prevSibling cModule)
      val cEdited = JsonCursor.replaceValue (Json.String "ES2022") cBack
      val docViaCursor = JsonCursor.toDoc cEdited
      val docViaDoc = JsonDoc.set (d0, JsonPointer.parse "/compilerOptions/target", Json.String "ES2022")
      val cInserted = JsonCursor.insertAfterKey ("declaration", Json.Bool true) cTarget
      val cArr = valOf (JsonCursor.downKey (cOpts, "lib"))
      val cItem0 = valOf (JsonCursor.downIndex (cArr, 0))
      val cArrEdited = JsonCursor.insertAfterArray (Json.String "ES2021") cItem0
    in
      check ("cursor key & pointer inspection",
             JsonCursor.currentKey cTarget = SOME "target"
             andalso JsonCursor.currentKey cModule = SOME "module"
             andalso JsonPointer.toString (JsonCursor.pointer cTarget) = "/compilerOptions/target");
      check ("cursor children count", List.length (JsonCursor.children cOpts) = 4);
      check ("cursor replaceValue is byte-identical to JsonDoc.set",
             JsonDoc.toString docViaCursor = JsonDoc.toString docViaDoc);
      check ("cursor insertAfterKey updates cleanly and keeps focus",
             JsonCursor.currentKey cInserted = SOME "target"
             andalso JsonDoc.keys (JsonCursor.toDoc cInserted, JsonPointer.parse "/compilerOptions")
                     = ["target", "declaration", "module", "strict", "lib"]);
      check ("cursor insertAfterArray keeps focus & updates siblings",
             JsonCursor.currentIndex cArrEdited = SOME 0
             andalso JsonDoc.get (JsonCursor.toDoc cArrEdited, JsonPointer.parse "/compilerOptions/lib/1")
                     = SOME (Json.String "ES2021"))
    end

  fun testAtomicFileUpdate () =
    let
      val path = OS.FileSys.tmpName ()
      val d0 = JsonDoc.parseWith JsonConfig.jsonc tsconfigSample
      val () = JsonDoc.writeFile path d0
      val stNoop = JsonDoc.updateFile JsonConfig.jsonc path (fn d => d)
      val stEdit = JsonDoc.updateFile JsonConfig.jsonc path (fn d =>
        JsonDoc.set (d, JsonPointer.parse "/compilerOptions/target", Json.String "ES2024"))
      val reread = JsonDoc.parseFile JsonConfig.jsonc path
      val () = (OS.FileSys.remove path handle OS.SysErr _ => ())
    in
      check ("no-op updateFile preserves 100% bytes", #preservedBytes stNoop = #totalBytes stNoop);
      check ("atomic updateFile persists edit and preserves comments",
             #rewrittenNodes stEdit = 1
             andalso JsonDoc.get (reread, JsonPointer.parse "/compilerOptions/target") = SOME (Json.String "ES2024")
             andalso JsonDoc.inlineComment (reread, JsonPointer.parse "/compilerOptions/target") = SOME "emit modern JS")
    end

  fun testCursorLinearSiblingTraversal () =
    let
      val n = 600
      val arrDoc = JsonDoc.parse ("[" ^ String.concatWith "," (List.tabulate (n, Int.toString)) ^ "]")
      val objDoc = JsonDoc.parse ("{" ^ String.concatWith "," (List.tabulate (n, fn i => "\"k" ^ Int.toString i ^ "\":" ^ Int.toString i)) ^ "}")
      fun walkFwd (c, acc) =
        case JsonCursor.nextSibling c of
          SOME c' => walkFwd (c', acc + 1)
        | NONE => (c, acc)
      fun walkBack (c, acc) =
        case JsonCursor.prevSibling c of
          SOME c' => walkBack (c', acc + 1)
        | NONE => (c, acc)
      val (arrLast, arrFwd) = walkFwd (valOf (JsonCursor.firstChild (JsonCursor.fromDoc arrDoc)), 1)
      val (arrFirst, arrBack) = walkBack (arrLast, 1)
      val (objLast, objFwd) = walkFwd (valOf (JsonCursor.firstChild (JsonCursor.fromDoc objDoc)), 1)
      val (objFirst, objBack) = walkBack (objLast, 1)
    in
      check ("JsonCursor array O(N) forward/backward sibling traversal",
             arrFwd = n andalso arrBack = n
             andalso JsonCursor.currentIndex arrLast = SOME (n - 1)
             andalso JsonCursor.currentIndex arrFirst = SOME 0);
      check ("JsonCursor object O(N) forward/backward sibling traversal",
             objFwd = n andalso objBack = n
             andalso JsonCursor.currentKey objLast = SOME ("k" ^ Int.toString (n - 1))
             andalso JsonCursor.currentKey objFirst = SOME "k0")
    end

  fun testAuditCstAndCursorRegressions () =
    let
      fun raisesCat (cat, f) =
        (ignore (f ()); false) handle JsonPos.JsonError e => #category e = cat
      (* Single-line object/array edits must not leak stale spaces or lose comments *)
      val sObj = JsonDoc.parse "{\"a\": 1, \"b\": 2}"
      val delLast = JsonDoc.toString (JsonDoc.delete (sObj, JsonPointer.parse "/b"))
      val delFirst = JsonDoc.toString (JsonDoc.delete (sObj, JsonPointer.parse "/a"))
      val insMid = JsonDoc.toString (JsonDoc.insertAfter (sObj, JsonPointer.root, "a", "x", Json.int 99))
      val cmtObj = JsonDoc.parseWith JsonConfig.jsonc "{ /* lead */ \"a\": 1 }"
      val insBefCmt = JsonDoc.toString (JsonDoc.insertBefore (cmtObj, JsonPointer.root, "a", "z", Json.int 0))
      val cmtArr = JsonDoc.parseWith JsonConfig.jsonc "[ /* lead */ 1 ]"
      val insArrCmt = JsonDoc.toString (JsonDoc.insertArrayAt (cmtArr, JsonPointer.root, 0, Json.int 0))
      (* Single-line setInlineComment via JsonDoc and JsonCursor must NOT comment out next sibling or }/] *)
      val slDoc = JsonDoc.parseWith JsonConfig.jsonc "{\"a\": 1, \"b\": 2}"
      val slInlA = JsonDoc.setInlineComment (slDoc, JsonPointer.parse "/a", SOME "noteA")
      val slInlB = JsonDoc.setInlineComment (slDoc, JsonPointer.parse "/b", SOME "noteB")
      val slCurA = JsonCursor.toDoc (JsonCursor.setInlineComment (SOME "noteA") (valOf (JsonCursor.downKey (JsonCursor.fromDoc slDoc, "a"))))
      val slCurB = JsonCursor.toDoc (JsonCursor.setInlineComment (SOME "noteB") (valOf (JsonCursor.downKey (JsonCursor.fromDoc slDoc, "b"))))
      val slArr = JsonDoc.parseWith JsonConfig.jsonc "[1, 2]"
      val slArrInl = JsonDoc.setInlineComment (slArr, JsonPointer.parse "/0", SOME "first")
      val slArrCur = JsonCursor.toDoc (JsonCursor.setInlineComment (SOME "second") (valOf (JsonCursor.downIndex (JsonCursor.fromDoc slArr, 1))))
      (* Multi-line header comment extraction, CR-safe header comment, clean root header clear *)
      val mlBlock = JsonDoc.parseWith JsonConfig.jsonc "{\n  /* line 1\n     line 2 */\n  \"k\": 1\n}\n"
      val crHeader = JsonDoc.setHeaderComment (slDoc, JsonPointer.parse "/b", SOME "line1\rline2")
      val rootCmtDoc = JsonDoc.parseWith JsonConfig.jsonc "// top\n{\"a\": 1}\n"
      val rootCleared = JsonDoc.toString (JsonDoc.setHeaderComment (rootCmtDoc, JsonPointer.root, NONE))
      (* Empty / last-item container preserves trailing comments *)
      val emptyWithCmt = JsonDoc.parseWith JsonConfig.jsonc "{\n  // keep me\n}\n"
      val addedToEmptyCmt = JsonDoc.toString (JsonDoc.set (emptyWithCmt, JsonPointer.parse "/x", Json.int 1))
      val oneWithTrailCmt = JsonDoc.parseWith JsonConfig.jsonc "{\n  \"a\": 1\n  // keep trail\n}\n"
      val delKeepTrailDoc = JsonDoc.toString (JsonDoc.delete (oneWithTrailCmt, JsonPointer.parse "/a"))
      val delKeepTrailCur =
        JsonDoc.toString (JsonCursor.toDoc (valOf (JsonCursor.delete (valOf (JsonCursor.downKey (JsonCursor.fromDoc oneWithTrailCmt, "a"))))))
      (* JsonDoc.applyPatch error category & JsonDoc.applyMergePatch duplicate-key deletion *)
      val oobPatch = [JsonPatch.Add {path = JsonPointer.parse "/5", value = Json.int 1}]
      val dupDoc = JsonDoc.parse "{\"a\": 1, \"a\": 2, \"b\": 3}"
      val mergedDup = JsonDoc.applyMergePatch (dupDoc, Json.parse "{\"a\": null}")
      (* O(N log N) RejectDuplicate on JsonDoc *)
      val nKeys = 1000
      val bigObj = "{" ^ String.concatWith "," (List.tabulate (nKeys, fn i => "\"k" ^ Int.toString i ^ "\":" ^ Int.toString i)) ^ "}"
      val bigDoc = JsonDoc.parseWith (JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.rfc8259) bigObj
    in
      check ("single-line delete & insertAfter keep exact clean spacing",
             delLast = "{\"a\": 1}"
             andalso delFirst = "{\"b\": 2}"
             andalso insMid = "{\"a\": 1, \"x\": 99, \"b\": 2}");
      check ("insertBefore & insertArrayAt preserve leading block comments",
             String.isSubstring "/* lead */" insBefCmt
             andalso Json.equal (Json.parseWith JsonConfig.jsonc insBefCmt, Json.parse "{\"z\":0,\"a\":1}")
             andalso String.isSubstring "/* lead */" insArrCmt
             andalso Json.equal (Json.parseWith JsonConfig.jsonc insArrCmt, Json.parse "[0,1]"));
      check ("single-line setInlineComment produces valid re-parseable JSONC (Doc & Cursor)",
             Json.equal (Json.parseWith JsonConfig.jsonc (JsonDoc.toString slInlA), Json.parse "{\"a\":1,\"b\":2}")
             andalso Json.equal (Json.parseWith JsonConfig.jsonc (JsonDoc.toString slInlB), Json.parse "{\"a\":1,\"b\":2}")
             andalso JsonDoc.toString slCurA = JsonDoc.toString slInlA
             andalso JsonDoc.toString slCurB = JsonDoc.toString slInlB
             andalso JsonDoc.inlineComment (slInlA, JsonPointer.parse "/a") = SOME "noteA"
             andalso JsonDoc.inlineComment (slInlB, JsonPointer.parse "/b") = SOME "noteB"
             andalso Json.equal (Json.parseWith JsonConfig.jsonc (JsonDoc.toString slArrInl), Json.parse "[1,2]")
             andalso Json.equal (Json.parseWith JsonConfig.jsonc (JsonDoc.toString slArrCur), Json.parse "[1,2]"));
      check ("setInlineComment rejects newlines and invalid UTF-8",
             raisesCat (JsonPos.Serialization, fn () => JsonDoc.setInlineComment (slDoc, JsonPointer.parse "/a", SOME "a\nb"))
             andalso raisesCat (JsonPos.Serialization, fn () => JsonDoc.setInlineComment (slDoc, JsonPointer.parse "/a", SOME "a\rb"))
             andalso raisesCat (JsonPos.Utf8, fn () => JsonDoc.setInlineComment (slDoc, JsonPointer.parse "/a", SOME "\255")));
      check ("multi-line block headerComment, CR-safe setHeaderComment, clean root clear",
             JsonDoc.headerComment (mlBlock, JsonPointer.parse "/k") = SOME "line 1\nline 2"
             andalso Json.equal (Json.parseWith JsonConfig.jsonc (JsonDoc.toString crHeader), Json.parse "{\"a\":1,\"b\":2}")
             andalso JsonDoc.headerComment (crHeader, JsonPointer.parse "/b") = SOME "line1\nline2"
             andalso rootCleared = "{\"a\": 1}\n");
      check ("empty/last-item containers preserve trailing comments on set & delete",
             String.isSubstring "// keep me" addedToEmptyCmt
             andalso Json.equal (Json.parseWith JsonConfig.jsonc addedToEmptyCmt, Json.parse "{\"x\":1}")
             andalso String.isSubstring "// keep trail" delKeepTrailDoc
             andalso delKeepTrailCur = delKeepTrailDoc
             andalso Json.equal (Json.parseWith JsonConfig.jsonc delKeepTrailDoc, Json.Object []));
      check ("JsonDoc.applyPatch maps out-of-bounds Add to Patch and applyMergePatch removes all duplicates",
             raisesCat (JsonPos.Patch, fn () => JsonDoc.applyPatch (JsonDoc.parse "[1]", oobPatch))
             andalso Json.equal (JsonDoc.toValue mergedDup, Json.Object [("b", Json.int 3)]));
      check ("JsonDoc RejectDuplicate handles 1000 unique keys cleanly",
             List.length (JsonDoc.keys (bigDoc, JsonPointer.root)) = nKeys)
    end

  val tests =
    Test.describe "json/update"
      [Test.it "zero-edit-identity" testZeroEditIdentity,
       Test.it "surgical-update-and-comments" testSurgicalUpdateAndComments,
       Test.it "insert-delete-rename-and-lossless-patch" testInsertDeleteRenameAndLosslessPatch,
       Test.it "huet-zipper-cursor" testCursorZipper,
       Test.it "cursor-linear-sibling-traversal" testCursorLinearSiblingTraversal,
       Test.it "atomic-file-update" testAtomicFileUpdate,
       Test.it "audit-cst-and-cursor-regressions" testAuditCstAndCursorRegressions]
end

structure JsonUpdateTestMain = Main (struct val name = "json/update" val tests = JsonUpdateTest.tests end)
val () = JsonUpdateTestMain.main ()
