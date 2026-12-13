(* Example: Creating a widescreen PresentationML deck, resolving placeholder
   inheritance, cloning a template slide, filling placeholders, and reordering. *)
structure PptxDeckExample =
struct
  fun run () =
    let
      val ed = OoxmlPptx.createEditor {
        conformance = OoxmlNs.Transitional,
        width = #width OoxmlPptx.size16x9,
        height = #height OoxmlPptx.size16x9
      }
      val s0 = OoxmlPptx.addTitleAndBodySlide ed {title = "Template Title", body = ["Bullet 1", "Bullet 2"]}
      val () = OoxmlPptx.setSlideNotes ed {slideIndex = s0, notes = "Speaker notes."}
      val b0 = OoxmlPptx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlPptx.closeEditor ed

      val ed2 = OoxmlPptx.editBytes b0
      val s1 = OoxmlPptx.cloneSlide ed2 0
      val _ = OoxmlPptx.replaceSlidePlaceholder ed2 {slideIndex = s1, phType = "title", text = "Q1 Roadmap"}
      val () = OoxmlPptx.reorderSlides ed2 [1, 0]
      val pres = OoxmlPptx.openBytes (OoxmlPptx.commitToBytes Opc.reproducibleWriteOptions ed2)
      val () = OoxmlPptx.closeEditor ed2
      val ok = length (OoxmlPptx.slides pres) = 2 andalso String.isSubstring "Q1 Roadmap" (OoxmlPptx.extractText pres)
      val () = OoxmlPptx.close pres
    in
      if ok then print "OK pptx_deck_and_template_merge: 2 slides\n"
      else (print "FAIL pptx_deck_and_template_merge\n"; Posix.Process.exit 0w1)
    end
end

val () = PptxDeckExample.run ()
