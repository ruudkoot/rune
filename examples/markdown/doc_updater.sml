(* Example: Lossless surgical updates on a richly formatted roadmap/CHANGELOG
   using MdDoc, MdPath, and MdCursor -- 1-byte checkbox flips, GFM table row
   appends, section updates, and link rewriting (docs/plans/lib/markdown.md, M12). *)
structure MdDocUpdaterExample =
struct
  val roadmap =
    "# Project Roadmap\n\n"
    ^ "Hand-wrapped overview\n"
    ^ "kept *completely* untouched.\n\n"
    ^ "## Milestones\n\n"
    ^ "| ID | Status |\n"
    ^ "| --- | --- |\n"
    ^ "| M1 | done |\n\n"
    ^ "## Checklist\n\n"
    ^ "- [x] Design signatures\n"
    ^ "- [ ] Ship conformance runner\n\n"
    ^ "See [docs](old/docs.md) for details.\n"

  fun main () =
    let
      val d0 = MdDoc.parse roadmap
      val d1 = MdDoc.setTaskChecked (d0, 1, true)
      val d2 = MdDoc.appendTableRow (d1, 3, [[MdBuild.text "M2"], [MdBuild.text "done"]])
      val d3 = MdDoc.rewriteLinks (d2, fn u => if u = "old/docs.md" then "docs/index.md" else u)
      val c0 = MdCursor.fromDoc d3
      val cCheck = valOf (MdCursor.downSection (c0, "Checklist"))
      val cLast = valOf (MdCursor.lastChild cCheck)
      val d4 = MdCursor.toDoc (MdCursor.insertAfter (MdBuild.para [MdBuild.text "Ready for release."]) cLast)
      val st = MdDoc.diffStats d4
    in
      print "=== Updated Roadmap ===\n";
      print (MdDoc.toString d4);
      print ("\n=== DiffStats: total=" ^ Int.toString (#totalBytes st)
             ^ " preserved=" ^ Int.toString (#preservedBytes st)
             ^ " rewritten=" ^ Int.toString (#rewrittenBlocks st)
             ^ " inserted=" ^ Int.toString (#insertedBlocks st) ^ " ===\n")
    end
end

val () = MdDocUpdaterExample.main ()
