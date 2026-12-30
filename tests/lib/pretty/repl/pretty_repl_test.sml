(* libraries: test/unit unicode pretty pretty/repl *)
(* Unit tests for PrettyRepl: DisplayWidth textNode leaves, unitDocToPretty,
   unitDocToPrettyWith, and docToPrettyWith with nested roles and newlines. *)
structure PrettyReplTests =
struct
  val check = Expect.that

  datatype role = Kw | Num | Accent

  fun roleToString r =
    case r of
      Kw => "syn.keyword"
    | Num => "syn.number"
    | Accent => "repl.ui"

  fun renderPretty (width : int) (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, width) p
    in
      String.concat (List.rev (!parts))
    end

  fun collectRoles (p : Compiler.pretty) : (string * string) list =
    let
      fun flat p =
        case p of
          Compiler.PrettyString s => s
        | Compiler.PrettyStringWithWidth (s, _) => s
        | Compiler.PrettyBreak (b, _) => CharVector.tabulate (Int.max (0, b), fn _ => #" ")
        | Compiler.PrettyLineBreak => "\n"
        | Compiler.PrettyBlock (_, _, _, items) => String.concat (List.map flat items)
      fun roleOf ctx =
        case List.find (fn Compiler.ContextProperty ("role", _) => true | _ => false) ctx of
          SOME (Compiler.ContextProperty ("role", r)) => SOME r
        | _ => NONE
      fun go (Compiler.PrettyBlock (_, _, ctx, items), acc) =
            let
              val acc' =
                case roleOf ctx of
                  SOME r => (r, String.concat (List.map flat items)) :: acc
                | NONE => acc
            in
              List.foldl go acc' items
            end
        | go (_, acc) = acc
    in
      List.rev (go (p, []))
    end

  fun testTextNode () =
    let
      val ascii = PrettyRepl.textNode "hello"
      val empty = PrettyRepl.textNode ""
      (* U+6F22 "漢" is 3 UTF-8 bytes, 2 display columns *)
      val cjk = "\230\188\162"
      val cjkNode = PrettyRepl.textNode cjk
      (* U+1F600 grinning face emoji is 4 UTF-8 bytes, 2 display columns *)
      val emoji = "\240\159\152\128"
      val emojiNode = PrettyRepl.textNode emoji
      (* U+00B1 plus-minus sign is 2 UTF-8 bytes, 1 display column *)
      val pm = "\194\177"
      val pmNode = PrettyRepl.textNode pm
    in
      check ("defaultWidth is 80", PrettyRepl.defaultWidth = 80);
      check ("ASCII uses PrettyString",
        case ascii of Compiler.PrettyString "hello" => true | _ => false);
      check ("empty string uses PrettyString",
        case empty of Compiler.PrettyString "" => true | _ => false);
      check ("CJK uses PrettyStringWithWidth (w=2)",
        case cjkNode of Compiler.PrettyStringWithWidth (s, w) => s = cjk andalso w = 2 | _ => false);
      check ("emoji uses PrettyStringWithWidth (w=2)",
        case emojiNode of Compiler.PrettyStringWithWidth (s, w) => s = emoji andalso w = 2 | _ => false);
      check ("plus-minus uses PrettyStringWithWidth (w=1)",
        case pmNode of Compiler.PrettyStringWithWidth (s, w) => s = pm andalso w = 1 | _ => false)
    end

  fun testUnitDocs () =
    let
      val doc =
        Pretty.group
          (Pretty.concat
             [Pretty.text "alpha", Pretty.line,
              Pretty.nest 2 (Pretty.concat [Pretty.text "beta", Pretty.line, Pretty.text "gamma"])])
      val wide = PrettyRepl.unitDocToPretty doc
      val narrow = PrettyRepl.unitDocToPrettyWith 10 doc
      val annUnit =
        Pretty.annotate ((), Pretty.concat [Pretty.text "a", Pretty.text "b"])
      val annUnitPretty = PrettyRepl.unitDocToPretty annUnit
      (* Wide Unicode doc: two CJK chars (width 4, bytes 6) + space + "ok" (width 2) = 7 cols *)
      val cjk = "\230\188\162\229\173\151"
      val uniDoc = Pretty.group (Pretty.concat [Pretty.text cjk, Pretty.line, Pretty.text "ok"])
      val uniFit = PrettyRepl.unitDocToPrettyWith 7 uniDoc
      val uniBreak = PrettyRepl.unitDocToPrettyWith 6 uniDoc
    in
      check ("unitDocToPretty lays out at 80",
        renderPretty 80 wide = "alpha beta gamma");
      check ("unitDocToPrettyWith 10 wraps",
        renderPretty 80 narrow = "alpha\nbeta\n  gamma");
      check ("unitDocToPrettyWith ignores unit annotations",
        List.null (collectRoles annUnitPretty)
        andalso renderPretty 80 annUnitPretty = "ab");
      check ("Unicode display width fits at 7 cols",
        renderPretty 80 uniFit = cjk ^ " ok");
      check ("Unicode display width breaks at 6 cols",
        renderPretty 80 uniBreak = cjk ^ "\nok")
    end

  fun testRolesAndNewlines () =
    let
      val doc =
        Pretty.concat
          [Pretty.annotate (Kw, Pretty.text "let"),
           Pretty.text " ",
           Pretty.annotate (Accent,
             Pretty.concat
               [Pretty.text "x=",
                Pretty.annotate (Num, Pretty.text "42")]),
           Pretty.hardline,
           Pretty.nest 2 (Pretty.concat [Pretty.hardline, Pretty.annotate (Num, Pretty.text "99")])]
      val p = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString} doc
      val roles = collectRoles p

      (* Multi-line annotated doc preceded by prefix spaces must preserve line start column *)
      val multiRole =
        Pretty.concat
          [Pretty.text "  ",
           Pretty.annotate (Kw, Pretty.concat [Pretty.text "begin", Pretty.hardline, Pretty.text "end"])]
      val pMulti = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString} multiRole
      val multiRendered = renderPretty 80 pMulti
      val multiRoles = collectRoles pMulti

      (* Nested role across newline *)
      val nestedMulti =
        Pretty.concat
          [Pretty.text "->",
           Pretty.annotate (Accent,
             Pretty.concat
               [Pretty.text "[",
                Pretty.annotate (Num, Pretty.concat [Pretty.text "1", Pretty.hardline, Pretty.text "2"]),
                Pretty.text "]"])]
      val pNested = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString} nestedMulti
    in
      check ("docToPrettyWith renders exact text with indents",
        renderPretty 80 p = "let x=42\n\n  99");
      check ("docToPrettyWith preserves nested role blocks",
        roles = [("syn.keyword", "let"), ("repl.ui", "x=42"), ("syn.number", "42"), ("syn.number", "99")]);
      check ("multi-line role after prefix renders at column 0",
        multiRendered = "  begin\nend");
      check ("multi-line role splits role across newline",
        multiRoles = [("syn.keyword", "begin"), ("syn.keyword", "end")]);
      check ("nested multi-line role renders accurately",
        renderPretty 80 pNested = "->[1\n2]")
    end

  fun testEdgeCases () =
    let
      val emptyUnit = PrettyRepl.unitDocToPretty Pretty.empty
      val emptyTextUnit = PrettyRepl.unitDocToPretty (Pretty.text "")
      val emptyRole = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString}
        (Pretty.annotate (Kw, Pretty.empty))
      val emptyTextRole = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString}
        (Pretty.annotate (Kw, Pretty.text ""))
      val trailNlRole = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString}
        (Pretty.annotate (Kw, Pretty.concat [Pretty.text "begin", Pretty.hardline]))
      val leadNlRole = PrettyRepl.docToPrettyWith {width = 80, roleName = roleToString}
        (Pretty.annotate (Kw, Pretty.concat [Pretty.hardline, Pretty.text "end"]))
      val grp = Pretty.group (Pretty.concat [Pretty.text "a", Pretty.line, Pretty.text "b"])
      val emptyCut = Pretty.group Pretty.cut
      val w0 = PrettyRepl.unitDocToPrettyWith 0 grp
      val wNeg = PrettyRepl.unitDocToPrettyWith (~10) grp
      val cutNeg = PrettyRepl.unitDocToPrettyWith (~10) emptyCut
      val roleW0 = PrettyRepl.docToPrettyWith {width = ~5, roleName = roleToString}
        (Pretty.group (Pretty.concat [Pretty.annotate (Kw, Pretty.text "x"), Pretty.line, Pretty.text "y"]))
      (* Combining accent "e" + U+0301: 3 bytes, 1 display column *)
      val comb = "e\204\129"
      val combNode = PrettyRepl.textNode comb
    in
      check ("empty doc renders empty", renderPretty 80 emptyUnit = "");
      check ("empty text doc elides empty leaf",
        case emptyTextUnit of Compiler.PrettyBlock (_, _, _, []) => true | _ => false);
      check ("empty annotation omits empty role block",
        List.null (collectRoles emptyRole) andalso List.null (collectRoles emptyTextRole));
      check ("trailing newline inside role omits phantom trailing role block",
        collectRoles trailNlRole = [("syn.keyword", "begin")]
        andalso renderPretty 80 trailNlRole = "begin\n");
      check ("leading newline inside role omits phantom leading role block",
        collectRoles leadNlRole = [("syn.keyword", "end")]
        andalso renderPretty 80 leadNlRole = "\nend");
      check ("width 0 breaks non-empty group", renderPretty 80 w0 = "a\nb");
      check ("negative width clamps to 0 and breaks non-empty group", renderPretty 80 wNeg = "a\nb");
      check ("negative width does not spuriously break empty cut", renderPretty 80 cutNeg = "");
      check ("negative width in docToPrettyWith breaks group and preserves role",
        renderPretty 80 roleW0 = "x\ny" andalso collectRoles roleW0 = [("syn.keyword", "x")]);
      check ("combining mark textNode has width 1",
        case combNode of Compiler.PrettyStringWithWidth (s, 1) => s = comb | _ => false)
    end

  val tests =
    Test.describe "pretty/repl"
      [Test.it "text-node-unicode-widths" testTextNode,
       Test.it "unit-doc-to-pretty" testUnitDocs,
       Test.it "roles-and-newlines" testRolesAndNewlines,
       Test.it "edge-cases-and-bounds" testEdgeCases]
end

structure PrettyReplTestsMain =
  Main (struct val name = "pretty/repl" val tests = PrettyReplTests.tests end)
val () = PrettyReplTestsMain.main ()
