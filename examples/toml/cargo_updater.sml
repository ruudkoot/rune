(* Example: Lossless surgical updates on a richly commented Cargo.toml manifest
   using TomlDoc, TomlPath, and TomlCursor, preserving comments, alignment,
   blank lines, and split subtables verbatim (docs/plans/lib/toml.md, M12). *)
structure TomlCargoUpdaterExample =
struct
  val originalCargo =
    "# Rune package manifest\n"
    ^ "[package]\n"
    ^ "name    = \"rune-tool\"   # binary crate\n"
    ^ "version = \"0.1.0\"       # semantic version\n"
    ^ "edition = \"2024\"\n\n"
    ^ "# Core dependencies\n"
    ^ "[dependencies]\n"
    ^ "serde = { version = \"1.0\", features = [\"derive\"] }\n"
    ^ "toml = \"1.1\"\n\n"
    ^ "[package.metadata]\n"
    ^ "channel = \"stable\"\n\n"
    ^ "[[bin]]\n"
    ^ "name = \"rune-tool\"\n"
    ^ "path = \"src/main.rs\"\n"

  fun main () =
    let
      val d0 = TomlDoc.parse originalCargo
      val d1 = TomlDoc.set (d0, TomlPath.parse "package.version", Toml.String "0.2.0")
      val d2 = TomlDoc.appendArray (d1, TomlPath.parse "dependencies.serde.features", Toml.String "std")
      val d3 = TomlDoc.appendTable (d2, TomlPath.parse "bin", [("name", Toml.String "helper"), ("path", Toml.String "src/helper.rs")])
      val c0 = TomlCursor.fromDoc d3
      val cChan = valOf (TomlCursor.downKey (valOf (TomlCursor.downKey (valOf (TomlCursor.downKey (c0, "package")), "metadata")), "channel"))
      val d4 = TomlCursor.toDoc (TomlCursor.replaceValue (Toml.String "release") cChan)
      val stats = TomlDoc.diffStats d4
    in
      print "=== Updated Cargo.toml ===\n";
      print (TomlDoc.toString d4);
      print ("\n=== DiffStats: totalBytes=" ^ Int.toString (#totalBytes stats)
             ^ " preservedBytes=" ^ Int.toString (#preservedBytes stats)
             ^ " rewritten=" ^ Int.toString (#rewrittenItems stats)
             ^ " inserted=" ^ Int.toString (#insertedItems stats) ^ " ===\n")
    end
end

val () = TomlCargoUpdaterExample.main ()
