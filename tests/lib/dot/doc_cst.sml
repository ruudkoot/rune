(* libraries: test/unit dot *)
(* Lossless span-preserving CST minimal-diff tests for DotDoc. *)
structure DotDocCstTests =
struct
  val check = Expect.that

  val sample =
    "// Top header comment\r\n"
    ^ "digraph MyGraph {\r\n"
    ^ "  /* Graph settings */\r\n"
    ^ "  rankdir = LR ; # inline hash comment\r\n"
    ^ "  node [ shape = box , style = \"filled\" ];\r\n"
    ^ "  subgraph cluster_0 {\r\n"
    ^ "    label=\"Cluster\" + \" A\";\r\n"
    ^ "    a [label=\"Alpha\", color=blue]; // node a\r\n"
    ^ "    b [label=\"Beta\"];\r\n"
    ^ "  }\r\n"
    ^ "  a -> b [weight=1.5]; // main edge\r\n"
    ^ "}\r\n"

  fun testZeroEditIdentity () =
    let
      val d = DotDoc.parse sample
      val st = DotDoc.diffStats d
    in
      check ("CRLF + comments + string-concat zero-edit verbatim",
             DotDoc.toString d = sample);
      check ("zero-edit diffStats 100% preserved",
             #preservedBytes st = #totalBytes st
             andalso #rewrittenNodes st = 0
             andalso #insertedNodes st = 0
             andalso #deletedNodes st = 0)
    end

  fun testSurgicalEditsPreserveCommentsAndFormatting () =
    let
      val d0 = DotDoc.parse sample
      val d1 = DotDoc.setGraphAttr (d0, DotAst.Ident "rankdir", DotAst.Ident "TB")
      val s1 = DotDoc.toString d1
      val st1 = DotDoc.diffStats d1
      val d2 = DotDoc.setEdgeAttr (d1, "a", "b", DotAst.Ident "color", DotAst.Ident "red")
      val s2 = DotDoc.toString d2
      val d3 = DotDoc.setSubgraphAttr (d2, "cluster_0", DotAst.Ident "bgcolor", DotAst.Quoted "#fafafa")
      val s3 = DotDoc.toString d3
      val d4 = DotDoc.addNode (d3, "c", [DotAst.attr ("shape", DotAst.Ident "diamond")])
      val d5 = DotDoc.addEdge (d4, "b", "c", [DotAst.attr ("style", DotAst.Ident "dashed")])
      val d6 = DotDoc.renameNode (d5, "b", "b_renamed")
      val s6 = DotDoc.toString d6
      val reparsed = DotParse.parse s6
    in
      check ("setGraphAttr preserves inline comment and spacing",
             String.isSubstring "rankdir = TB ; # inline hash comment" s1);
      check ("single-attr edit preserves >90% bytes",
             #preservedBytes st1 * 100 > #totalBytes st1 * 90);
      check ("setEdgeAttr preserves trailing inline comment",
             String.isSubstring "a -> b [weight=1.5, color=red]; // main edge" s2);
      check ("setSubgraphAttr preserves string-concat sibling",
             String.isSubstring "label=\"Cluster\" + \" A\";" s3
             andalso String.isSubstring "bgcolor=\"#fafafa\";" s3);
      check ("renameNode + addNode + addEdge produce valid DOT",
             length (#stmts reparsed) = 6
             andalso String.isSubstring "b_renamed" s6)
    end

  fun testNodeAttrAddRemoveAndDelete () =
    let
      val src =
        "digraph G {\n"
        ^ "  // keep comment\n"
        ^ "  x [color=red, shape=box];\n"
        ^ "  x -> y;\n"
        ^ "}\n"
      val d0 = DotDoc.parse src
      val d1 = DotDoc.setNodeAttr (d0, "x", DotAst.Ident "color", DotAst.Ident "green")
      val d2 = DotDoc.removeNodeAttr (d1, "x", DotAst.Ident "color")
      val d3 = DotDoc.removeEdge (d2, "x", "y")
      val s3 = DotDoc.toString d3
    in
      check ("setNodeAttr updates color in place",
             String.isSubstring "x [color=green, shape=box];" (DotDoc.toString d1));
      check ("removeNodeAttr cleans up separator",
             String.isSubstring "x [shape=box];" (DotDoc.toString d2));
      check ("removeEdge keeps node and comment",
             String.isSubstring "// keep comment" s3
             andalso not (String.isSubstring "x -> y" s3))
    end

  fun testSubgraphEditsTrailingCommaAndInlineComment () =
    let
      (* Inline comment on last stmt must stay on that stmt when appending a node *)
      val d0 = DotDoc.parse sample
      val dAdd = DotDoc.addNode (d0, "z", [])
      val sAdd = DotDoc.toString dAdd
      (* setNodeAttr / removeNodeAttr / removeNode operate inside subgraphs *)
      val dSubSet = DotDoc.setNodeAttr (d0, "a", DotAst.Ident "color", DotAst.Ident "purple")
      val sSubSet = DotDoc.toString dSubSet
      val dSubRemAttr = DotDoc.removeNodeAttr (dSubSet, "a", DotAst.Ident "color")
      val sSubRemAttr = DotDoc.toString dSubRemAttr
      val dSubRemNode = DotDoc.removeNode (d0, "b")
      val sSubRemNode = DotDoc.toString dSubRemNode
      (* Trailing comma inside attr list must not produce double comma *)
      val trailCommaSrc = "digraph G {\n  a [color=red,];\n}\n"
      val dTrail = DotDoc.setNodeAttr (DotDoc.parse trailCommaSrc, "a", DotAst.Ident "shape", DotAst.Ident "box")
      val sTrail = DotDoc.toString dTrail
      val _ = DotParse.parse sTrail
      (* Removing nonexistent attribute leaves untouched block bytes 100% preserved *)
      val dNoop = DotDoc.removeNodeAttr (DotDoc.parse trailCommaSrc, "a", DotAst.Ident "missing")
      val stNoop = DotDoc.diffStats dNoop
      (* Undirected edge matches in either endpoint order and inside subgraphs *)
      val undirSrc = "graph U {\n  subgraph s {\n    u -- v;\n  }\n}\n"
      val dUndir = DotDoc.setEdgeAttr (DotDoc.parse undirSrc, "v", "u", DotAst.Ident "color", DotAst.Ident "blue")
      val sUndir = DotDoc.toString dUndir
      val dUndirDel = DotDoc.removeEdge (dUndir, "v", "u")
    in
      check ("addNode keeps inline comment attached to previous statement",
             String.isSubstring "a -> b [weight=1.5]; // main edge\r\n  z;" sAdd);
      check ("setNodeAttr edits node inside subgraph in place",
             String.isSubstring "a [label=\"Alpha\", color=purple]; // node a" sSubSet);
      check ("removeNodeAttr removes attr inside subgraph",
             String.isSubstring "a [label=\"Alpha\"]; // node a" sSubRemAttr);
      check ("removeNode removes node inside subgraph and referencing edges",
             not (String.isSubstring "b [label=\"Beta\"]" sSubRemNode)
             andalso not (String.isSubstring "a -> b" sSubRemNode));
      check ("setNodeAttr on trailing-comma block produces valid DOT without ',,'",
             not (String.isSubstring ",," sTrail)
             andalso String.isSubstring "a [color=red, shape=box];" sTrail);
      check ("removeNodeAttr for absent attribute preserves 100% of bytes",
             DotDoc.toString dNoop = trailCommaSrc
             andalso #preservedBytes stNoop = #totalBytes stNoop);
      check ("undirected edge inside subgraph matched in reversed order",
             String.isSubstring "u -- v [color=blue];" sUndir
             andalso not (String.isSubstring "u -- v" (DotDoc.toString dUndirDel)))
    end

  val tests =
    Test.describe "dot/doc_cst"
      [Test.it "zero-edit-verbatim-identity" testZeroEditIdentity,
       Test.it "surgical-edits-preserve-comments" testSurgicalEditsPreserveCommentsAndFormatting,
       Test.it "node-attr-remove-and-delete" testNodeAttrAddRemoveAndDelete,
       Test.it "subgraph-edits-trailing-comma-and-inline-comment" testSubgraphEditsTrailingCommaAndInlineComment]
end

structure DotDocCstTestsMain =
  Main (struct val name = "dot/doc_cst" val tests = DotDocCstTests.tests end)
val () = DotDocCstTestsMain.main ()
