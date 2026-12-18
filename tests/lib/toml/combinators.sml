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
      end)
  ]

  val suite = Test.describe "toml/combinators" tests
end

structure TomlCombinatorsMain = Main (struct val name = "toml/combinators" val tests = TomlCombinatorsTest.suite end)
val () = TomlCombinatorsMain.main ()
