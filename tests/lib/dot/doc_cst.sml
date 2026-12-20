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

  val tests =
    Test.describe "dot/doc_cst"
      [Test.it "zero-edit-verbatim-identity" testZeroEditIdentity,
       Test.it "surgical-edits-preserve-comments" testSurgicalEditsPreserveCommentsAndFormatting,
       Test.it "node-attr-remove-and-delete" testNodeAttrAddRemoveAndDelete]
end

structure DotDocCstTestsMain =
  Main (struct val name = "dot/doc_cst" val tests = DotDocCstTests.tests end)
val () = DotDocCstTestsMain.main ()
