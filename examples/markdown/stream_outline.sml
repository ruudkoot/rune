(* Example: Constant-memory MdStream heading/link outline extractor and
   streaming HTML writer (docs/plans/lib/markdown.md, M12). *)
structure MdStreamOutlineExample =
struct
  val sample =
    "# Rune Documentation\n\n"
    ^ "Visit [Rune](https://example.com/rune) for guides.\n\n"
    ^ "## Libraries\n\n"
    ^ "- `lib/yaml`\n- `lib/toml`\n- `lib/markdown`\n\n"
    ^ "## Streaming\n\n"
    ^ "Bounded memory over multi-hundred-MiB Markdown streams.\n"

  fun main () =
    let
      val headings = ref ([] : string list)
      val curInHeading = ref false
      val curTitle = ref ""
      val htmlChunks = ref ([] : string list)
      val w = MdStream.htmlWriterToSink MdConfig.gfmHtml (fn s => htmlChunks := s :: !htmlChunks)

      val () =
        MdStream.app (fn (ev, _) =>
          (MdStream.writeEvent (w, ev);
           case ev of
             MdStream.HeadingStart _ => (curInHeading := true; curTitle := "")
           | MdStream.Text t => if !curInHeading then curTitle := !curTitle ^ t else ()
           | MdStream.HeadingEnd lvl =>
               (curInHeading := false;
                headings := ("H" ^ Int.toString lvl ^ ": " ^ !curTitle) :: !headings)
           | _ => ()))
          (MdStream.fromString MdConfig.gfm sample)
      val () = MdStream.finishWriter w
    in
      print "=== Extracted Outline ===\n";
      List.app (fn h => print (h ^ "\n")) (List.rev (!headings));
      print ("\n=== Streamed HTML bytes: " ^ Int.toString (String.size (String.concat (List.rev (!htmlChunks)))) ^ " ===\n")
    end
end

val () = MdStreamOutlineExample.main ()
