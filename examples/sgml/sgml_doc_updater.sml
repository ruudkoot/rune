(* Lossless minimal-diff updating of a commented SGML manual using SgmlDoc,
   SgmlPath, and SgmlCursor: bumps an internal DTD entity, flips an IGNORE
   marked section to INCLUDE, and updates an attribute in place. *)
structure SgmlDocUpdater =
struct
  val manual =
    "<!DOCTYPE chapter [\n" ^
    "  <!-- Release version entity -->\n" ^
    "  <!ENTITY version \"4.5\">\n" ^
    "  <!ELEMENT chapter - - (title, para+)>\n" ^
    "  <!ELEMENT title - - (#PCDATA)>\n" ^
    "  <!ELEMENT para - O (#PCDATA | emphasis)*>\n" ^
    "  <!ELEMENT emphasis - - (#PCDATA)>\n" ^
    "  <!ATTLIST para id ID #REQUIRED status (draft|final) \"draft\">\n" ^
    "]>\n" ^
    "<!-- Chapter banner preserved verbatim -->\n" ^
    "<chapter>\n" ^
    "  <title>Rune Release &version;</title>\n" ^
    "  <para id=\"p1\" status='draft'>Core <emphasis/lossless/ SGML editor.\n" ^
    "  <para id=\"p2\" status='draft'><![ IGNORE [Ready for release notes.]]>\n" ^
    "</chapter>\n"

  fun main () =
    let
      val d0 = SgmlDoc.parse manual
      val d1 =
        SgmlDoc.setMarkedSectionStatus 0 SgmlStream.MsInclude
          (SgmlDoc.setInternalEntity "version" "4.6" d0)
      val c = SgmlCursor.fromDoc d1
      val p1 = valOf (SgmlCursor.findById (c, "p1"))
      val d2 = valOf (SgmlCursor.toDoc (SgmlCursor.setAttr ("status", "final") p1))
      val st = SgmlDoc.diffStats d2
    in
      print ("Preserved " ^ Int.toString (#preservedBytes st) ^ "/" ^
             Int.toString (#originalBytes st) ^ " bytes across " ^
             Int.toString (#changedSpans st) ^ " spans\n");
      print (SgmlDoc.toString d2)
    end
end

val () = SgmlDocUpdater.main ()
