(* libraries: test/unit pretty toml *)
(* TomlBuild, Toml.toDoc/pretty, TomlPath, TomlCursor, and TomlStream tests (M9). *)
structure TomlCombinatorsTest =
struct
  val check = Expect.that

  fun someEq (SOME v, expected) = Toml.equal (v, expected)
    | someEq (NONE, _) = false

  fun listEq (xs, ys) =
    List.length xs = List.length ys andalso ListPair.all Toml.equal (xs, ys)

  val tests = [
    Test.it "TomlBuild combinators and eager validation" (fn () =>
      let
        val docVal = TomlBuild.table [
          TomlBuild.field ("title", TomlBuild.str "Rune"),
          TomlBuild.optField ("skipped", NONE),
          TomlBuild.optField ("active", SOME (TomlBuild.bool true)),
          TomlBuild.field ("ports", TomlBuild.array [TomlBuild.int 80, TomlBuild.int 443]),
          TomlBuild.field ("items", TomlBuild.arrayOfTables [
            [TomlBuild.field ("name", TomlBuild.str "a")],
            [TomlBuild.field ("name", TomlBuild.str "b")]
          ])
        ]
        val dupFails =
          (ignore (TomlBuild.table [TomlBuild.field ("x", TomlBuild.int 1), TomlBuild.field ("x", TomlBuild.int 2)]); false)
          handle TomlPos.TomlError e => #category e = TomlPos.DuplicateKey
        val badUtf8Fails =
          (ignore (TomlBuild.str "\255"); false)
          handle TomlPos.TomlError e => #category e = TomlPos.Utf8
      in
        check ("round-trip built table", Toml.equal (Toml.parse (Toml.encode docVal), docVal));
        check ("dup rejected eagerly", dupFails);
        check ("bad utf8 rejected eagerly", badUtf8Fails);
        check ("isBareKey", TomlBuild.isBareKey "abc_1-2" andalso not (TomlBuild.isBareKey "a.b") andalso not (TomlBuild.isBareKey ""));
        check ("formatDottedKey", TomlBuild.formatDottedKey ["pkg", "a.b", ""] = "pkg.\"a.b\".\"\"")
      end),

    Test.it "Toml.toDoc and Toml.pretty syntax roles" (fn () =>
      let
        val v = Toml.parse "name = \"rune\"\n[net]\nports = [80, 443]\n"
        val rendered = Toml.pretty 60 v
        val pieces = Pretty.layout 60 (Toml.toDoc TomlConfig.defaultEmit v)
        val hasHdrRole = List.exists (fn Pretty.Begin Toml.TableHeaderRole => true | _ => false) pieces
        val hasKeyRole = List.exists (fn Pretty.Begin Toml.KeyRole => true | _ => false) pieces
      in
        check ("pretty re-parses identically", Toml.equal (Toml.parse rendered, v));
        check ("has TableHeaderRole", hasHdrRole);
        check ("has KeyRole", hasKeyRole)
      end),

    Test.it "TomlPath native dotted/index and RFC 6901 JSON Pointer" (fn () =>
      let
        val v = Toml.parse "a = 1\n[pkg.\"my.mod\"]\nitems = [10, 20, 30]\n[[bin]]\nname = \"x\"\n[[bin]]\nname = \"y\"\n"
        val p1 = TomlPath.parse "pkg.\"my.mod\".items[-1]"
        val p2 = TomlPath.parse "bin[].name"
        val p3 = TomlPath.parse "..name"
        val jp = TomlPath.parseJsonPointer "/pkg/my.mod/items/1"
      in
        check ("negative index", someEq (TomlPath.get (p1, v), Toml.Int (IntInf.fromInt 30)));
        check ("wildcard getAll", listEq (TomlPath.getAll (p2, v), [Toml.String "x", Toml.String "y"]));
        check ("recursive getAll", listEq (TomlPath.getAll (p3, v), [Toml.String "x", Toml.String "y"]));
        check ("json pointer get", someEq (TomlPath.get (jp, v), Toml.Int (IntInf.fromInt 20)));
        check ("json pointer round-trip", TomlPath.toJsonPointer jp = "/pkg/my.mod/items/1");
        check ("native path round-trip", TomlPath.toString (TomlPath.parse "pkg.\"my.mod\".items[0]") = "pkg.\"my.mod\".items[0]")
      end),

    Test.it "TomlCursor Huet zipper navigation, edits, and Cursor-Doc equivalence" (fn () =>
      let
        val src = "# doc\n[pkg]\nname = \"a\"  # keep\nver = \"1.0\"\nnums = [10, 20, 30]\n"
        val d0 = TomlDoc.parse src
        val c0 = TomlCursor.fromDoc d0
        val cPkg = valOf (TomlCursor.downKey (c0, "pkg"))
        val cName = valOf (TomlCursor.firstChild cPkg)
        val cVer = valOf (TomlCursor.nextSibling cName)
        val cNums = valOf (TomlCursor.lastChild cPkg)
        val cN1 = valOf (TomlCursor.downIndex (cNums, 1))
        val cEdited = TomlCursor.replaceValue (Toml.String "2.0") cVer
        val dViaCursor = TomlCursor.toDoc cEdited
        val dViaDoc = TomlDoc.set (d0, TomlCursor.path cVer, Toml.String "2.0")
        val cIns = TomlCursor.insertAfterArray (Toml.Int (IntInf.fromInt 25)) cN1
        val dArr = TomlCursor.toDoc cIns
        val cDel = valOf (TomlCursor.delete cVer)
      in
        check ("firstChild key", TomlCursor.currentKey cName = SOME "name");
        check ("nextSibling key", TomlCursor.currentKey cVer = SOME "ver");
        check ("prevSibling round-trip", Option.map TomlCursor.currentKey (TomlCursor.prevSibling cVer) = SOME (SOME "name"));
        check ("downIndex", TomlCursor.currentIndex cN1 = SOME 1 andalso Toml.equal (TomlCursor.currentValue cN1, Toml.Int (IntInf.fromInt 20)));
        check ("Cursor-Doc byte equivalence", TomlDoc.toString dViaCursor = TomlDoc.toString dViaDoc);
        check ("insertAfterArray", someEq (TomlDoc.get (dArr, TomlPath.parse "pkg.nums"),
          Toml.Array [Toml.Int (IntInf.fromInt 10), Toml.Int (IntInf.fromInt 20), Toml.Int (IntInf.fromInt 25), Toml.Int (IntInf.fromInt 30)]));
        check ("delete returns parent", TomlCursor.currentKey cDel = SOME "pkg" andalso not (TomlDoc.exists (TomlCursor.toDoc cDel, TomlPath.parse "pkg.ver")))
      end),

    Test.it "TomlStream streaming writer round-trip" (fn () =>
      let
        val src = "# note\na = 1\n[sub]\nb = [1, 2, { k = \"v\" }]\n"
        val evs = List.map #1 (TomlStream.toList (TomlStream.fromString TomlConfig.default src))
        val outRef = ref ([] : string list)
        val w = TomlStream.writerToSink TomlConfig.defaultEmit (fn chunk => outRef := chunk :: !outRef)
        val () = List.app (fn ev => TomlStream.writeEvent (w, ev)) evs
        val () = TomlStream.finishWriter w
        val emitted = String.concat (List.rev (!outRef))
      in
        check ("stream writer round-trips semantically", Toml.equal (Toml.parse emitted, Toml.parse src))
      end),

    Test.it "TomlCursor O(N) sequential sibling traversal" (fn () =>
      let
        val n = 500
        val arrSrc = "nums = [" ^ String.concatWith ", " (List.tabulate (n, Int.toString)) ^ "]\n"
        val tblSrc = "[tbl]\n" ^ String.concat (List.tabulate (n, fn i => "k" ^ Int.toString i ^ " = " ^ Int.toString i ^ "\n"))
        fun walkFwd (c, acc) =
          case TomlCursor.nextSibling c of SOME c' => walkFwd (c', acc + 1) | NONE => (c, acc)
        fun walkBack (c, acc) =
          case TomlCursor.prevSibling c of SOME c' => walkBack (c', acc + 1) | NONE => (c, acc)
        val cArr = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse arrSrc), "nums"))
        val (arrLast, arrFwd) = walkFwd (valOf (TomlCursor.firstChild cArr), 1)
        val (arrFirst, arrBack) = walkBack (arrLast, 1)
        val cTbl = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse tblSrc), "tbl"))
        val (tblLast, tblFwd) = walkFwd (valOf (TomlCursor.firstChild cTbl), 1)
        val (tblFirst, tblBack) = walkBack (tblLast, 1)
      in
        check ("TomlCursor array O(N) siblings",
          arrFwd = n andalso arrBack = n
          andalso TomlCursor.currentIndex arrLast = SOME (n - 1)
          andalso TomlCursor.currentIndex arrFirst = SOME 0);
        check ("TomlCursor table O(N) siblings",
          tblFwd = n andalso tblBack = n
          andalso TomlCursor.currentKey tblLast = SOME ("k" ^ Int.toString (n - 1))
          andalso TomlCursor.currentKey tblFirst = SOME "k0")
      end),

    Test.it "regression: Toml.prettyWith V1_0 single-line inline tables & dup-key check" (fn () =>
      let
        val v = Toml.Table [("items", Toml.Array [
          Toml.Table [("alpha", Toml.String "first-value"), ("beta", Toml.String "second-value"), ("gamma", Toml.String "third-value")]
        ])]
        val rendered10 = Toml.prettyWith TomlConfig.emitV1_0 20 v
        val parsed10 = Toml.parseWith TomlConfig.v1_0 rendered10
        val dupFails =
          (ignore (Toml.toDoc TomlConfig.defaultEmit (Toml.Table [("a", Toml.Int (IntInf.fromInt 1)), ("a", Toml.Int (IntInf.fromInt 2))])); false)
          handle TomlPos.TomlError e => #category e = TomlPos.DuplicateKey
      in
        check ("V1_0 narrow pretty re-parses under strict V1_0", Toml.equal (parsed10, v));
        check ("Toml.toDoc rejects duplicate keys", dupFails)
      end),

    Test.it "regression: TomlPath.parse safety, escapes, strict indices & separators" (fn () =>
      let
        fun raisesPath s =
          (ignore (TomlPath.parse s); false)
          handle TomlPos.TomlError e => #category e = TomlPos.Path
        val weirdKey = "a\008b\012c\027d\195\169"
        val pWeird = TomlPath.fromSegments [TomlPath.Key weirdKey, TomlPath.Index 0]
        val roundTripWeird = TomlPath.parse (TomlPath.toString pWeird)
      in
        check ("unterminated [-   raises Path not Subscript", raisesPath "[-   ");
        check ("unterminated [*   raises Path not Subscript", raisesPath "[*   ");
        check ("trailing junk index [0abc] rejected", raisesPath "a[0abc]");
        check ("tilde index [~1] rejected", raisesPath "a[~1]");
        check ("mixed sign index [-~1] rejected", raisesPath "a[-~1]");
        check ("spaced sign index [- 1] rejected", raisesPath "a[- 1]");
        check ("missing dot 'a b' rejected", raisesPath "a b");
        check ("missing dot '\"a\"\"b\"' rejected", raisesPath "\"a\"\"b\"");
        check ("missing dot 'a[0]b' rejected", raisesPath "a[0]b");
        check ("quoted escapes round-trip", TomlPath.equal (pWeird, roundTripWeird))
      end),

    Test.it "regression: TomlStream writer inline comments & validation" (fn () =>
      let
        fun emitEvs opts evs =
          let
            val outRef = ref ([] : string list)
            val w = TomlStream.writerToSink opts (fn chunk => outRef := chunk :: !outRef)
            val () = List.app (fn ev => TomlStream.writeEvent (w, ev)) evs
            val () = TomlStream.finishWriter w
          in
            String.concat (List.rev (!outRef))
          end
        fun raisesCat cat f =
          (ignore (f ()); false)
          handle TomlPos.TomlError e => #category e = cat
        val inlineOut = emitEvs TomlConfig.defaultEmit [
          TomlStream.DocumentStart,
          TomlStream.Key [{name = "a", style = TomlStream.BareKey}],
          TomlStream.IntVal {value = IntInf.fromInt 1, raw = "1", radix = TomlStream.Decimal},
          TomlStream.Comment {text = " inline note", inline = true},
          TomlStream.DocumentEnd
        ]
      in
        check ("inline comment stays on same line", inlineOut = "a = 1 # inline note\n");
        check ("empty TableHeader rejected",
          raisesCat TomlPos.Serialization (fn () => emitEvs TomlConfig.defaultEmit [TomlStream.TableHeader []]));
        check ("invalid FloatVal rejected",
          raisesCat TomlPos.Serialization (fn () => emitEvs TomlConfig.defaultEmit [
            TomlStream.Key [{name = "x", style = TomlStream.BareKey}],
            TomlStream.FloatVal {raw = "not_a_float\nevil = 1"}
          ]));
        check ("newline in comment rejected",
          raisesCat TomlPos.ControlChar (fn () => emitEvs TomlConfig.defaultEmit [
            TomlStream.Comment {text = "bad\nline", inline = false}
          ]));
        check ("comment inside V1_0 inline table rejected",
          raisesCat TomlPos.VersionError (fn () => emitEvs TomlConfig.emitV1_0 [
            TomlStream.Key [{name = "t", style = TomlStream.BareKey}],
            TomlStream.InlineTableStart,
            TomlStream.Comment {text = " nope", inline = false},
            TomlStream.InlineTableEnd
          ]))
      end),

    Test.it "regression: TomlCursor dirty tracking, section replaceValue, AoT insert order & dotted paths" (fn () =>
      let
        (* 1. Dirty flag preserved on edit -> parent -> down -> toDoc for inline tables & arrays *)
        val s1 = "t = { a = 1, b = 2 }\nxs = [10, 20]\n"
        val cT = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse s1), "t"))
        val cTA = TomlCursor.replaceValue (Toml.Int (IntInf.fromInt 99)) (valOf (TomlCursor.downKey (cT, "a")))
        val cTB = valOf (TomlCursor.downKey (valOf (TomlCursor.parent cTA), "b"))
        val d1 = TomlCursor.toDoc cTB

        val cXs = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse s1), "xs"))
        val cX0 = TomlCursor.replaceValue (Toml.Int (IntInf.fromInt 77)) (valOf (TomlCursor.downIndex (cXs, 0)))
        val cX1 = valOf (TomlCursor.downIndex (valOf (TomlCursor.parent cX0), 1))
        val d2 = TomlCursor.toDoc cX1

        (* 2. replaceValue on a [section] with a scalar and with a new table *)
        val s2 = "[pkg]\nname = \"old\"\n"
        val cPkg = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse s2), "pkg"))
        val dSecToScalar = TomlCursor.toDoc (TomlCursor.replaceValue (Toml.Int (IntInf.fromInt 42)) cPkg)
        val dSecToTbl = TomlCursor.toDoc (TomlCursor.replaceValue (Toml.Table [("name", Toml.String "new")]) cPkg)

        (* 3. insertAfterArray on AoT with subtable splices right after [bin.meta], before bin[1] *)
        val s3 = "[[bin]]\nname = \"a\"\n[bin.meta]\ntag = \"v1\"\n\n[[bin]]\nname = \"b\"\n\n[other]\nk = 1\n"
        val cBin0 = valOf (TomlCursor.downIndex (valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse s3), "bin")), 0))
        val dInsAot = TomlCursor.toDoc (TomlCursor.insertAfterArray (Toml.Table [("name", Toml.String "mid")]) cBin0)

        (* 4. delete on AoT re-indexes remaining elements for subsequent TomlDoc.set *)
        val dDelAot = TomlCursor.toDoc (valOf (TomlCursor.delete cBin0))
        val dDelAotPatched = TomlDoc.set (dDelAot, TomlPath.parse "bin[0].name", Toml.String "b2")

        (* 5. Inline table dotted key full path *)
        val s5 = "t = { a.b = 1 }\n"
        val cDot = valOf (TomlCursor.firstChild (valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse s5), "t"))))

        (* 6. Interleaved dotted keys without trailing newline stay valid when edited *)
        val s6 = "a.b = 1\nz = 9\na.c = 2"
        val cZ = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse s6), "z"))
        val d6 = TomlCursor.toDoc (TomlCursor.replaceValue (Toml.Int (IntInf.fromInt 10)) cZ)

        (* 7. Duplicate key & invalid inline comment rejected *)
        val dupKeyRejected =
          (ignore (TomlCursor.insertAfterKey ("z", Toml.Int (IntInf.fromInt 1)) cZ); false)
          handle TomlPos.TomlError e => #category e = TomlPos.DuplicateKey
        val badCmtRejected =
          (ignore (TomlCursor.setInlineComment (SOME "bad\nline") cZ); false)
          handle TomlPos.TomlError e => #category e = TomlPos.ControlChar
      in
        check ("inline table dirty preserved across parent->down", someEq (TomlDoc.get (d1, TomlPath.parse "t.a"), Toml.Int (IntInf.fromInt 99)));
        check ("array dirty preserved across parent->down", someEq (TomlDoc.get (d2, TomlPath.parse "xs[0]"), Toml.Int (IntInf.fromInt 77)));
        check ("section replaced with scalar", someEq (TomlDoc.get (dSecToScalar, TomlPath.parse "pkg"), Toml.Int (IntInf.fromInt 42)));
        check ("section replaced with table", someEq (TomlDoc.get (dSecToTbl, TomlPath.parse "pkg.name"), Toml.String "new"));
        check ("AoT insertAfterArray preserves [bin.meta] and exact order",
          someEq (TomlDoc.get (dInsAot, TomlPath.parse "bin[0].meta.tag"), Toml.String "v1")
          andalso someEq (TomlDoc.get (dInsAot, TomlPath.parse "bin[1].name"), Toml.String "mid")
          andalso someEq (TomlDoc.get (dInsAot, TomlPath.parse "bin[2].name"), Toml.String "b")
          andalso someEq (TomlDoc.get (dInsAot, TomlPath.parse "other.k"), Toml.Int (IntInf.fromInt 1)));
        check ("AoT delete re-indexes for subsequent TomlDoc.set",
          someEq (TomlDoc.get (dDelAotPatched, TomlPath.parse "bin[0].name"), Toml.String "b2"));
        check ("InlineFrame dotted key reports full path t.a.b", TomlPath.toString (TomlCursor.path cDot) = "t.a.b");
        check ("reordered dotted entries without trailing newline keep valid syntax",
          someEq (TomlDoc.get (d6, TomlPath.parse "z"), Toml.Int (IntInf.fromInt 10))
          andalso someEq (TomlDoc.get (d6, TomlPath.parse "a.c"), Toml.Int (IntInf.fromInt 2)));
        check ("insertAfterKey rejects duplicate key", dupKeyRejected);
        check ("setInlineComment rejects newline", badCmtRejected)
      end)
  ]

  val suite = Test.describe "toml/combinators" tests
end

structure TomlCombinatorsMain = Main (struct val name = "toml/combinators" val tests = TomlCombinatorsTest.suite end)
val () = TomlCombinatorsMain.main ()
