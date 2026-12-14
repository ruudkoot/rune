(* Example: Parse a TOML 1.1.0 manifest with native lib/calendar temporal types
   and multiline inline tables, render syntax-annotated Pretty output, and
   convert to both plain RFC 8259 JSON and official toml-test tagged JSON
   (docs/plans/lib/toml.md, M12). *)
structure TomlInspectExample =
struct
  val sample =
    "# Project manifest (TOML 1.1.0)\n"
    ^ "title = \"Rune TOML Demo\"\n"
    ^ "released = 2026-12-11T18:30Z\n"
    ^ "cutoff_date = 2026-12-31\n"
    ^ "daily_sync = 09:15\n\n"
    ^ "[service]\n"
    ^ "endpoint = {\n"
    ^ "  host = \"api.rune.local\",\n"
    ^ "  port = 8443,\n"
    ^ "}\n"
    ^ "tags = [\"toml-1.1\", \"lossless\"]\n"

  fun main () =
    let
      val v = Toml.parse sample
      val prettyText = Toml.pretty 72 v
      val plainJson = Json.encodeIndented 2 (Toml.toJson v)
      val taggedJson = Json.encode (Toml.toTaggedJson v)
      val roundTripped = Toml.fromTaggedJson (Json.decode taggedJson)
    in
      print "=== Pretty TOML ===\n";
      print prettyText;
      print "\n=== Plain JSON ===\n";
      print (plainJson ^ "\n");
      print ("\n=== Tagged JSON round-trip ok: " ^ Bool.toString (Toml.equalSemantic (v, roundTripped)) ^ " ===\n")
    end
end

val () = TomlInspectExample.main ()
