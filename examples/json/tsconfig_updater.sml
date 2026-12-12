(* Losslessly update a commented JSONC tsconfig.json via JsonDoc, JsonPointer,
   RFC 6902 JsonDoc.applyPatch, and JsonCursor, preserving comments and
   untouched formatting verbatim. *)
structure TsconfigUpdater =
struct
  val sample =
    "// Workspace TypeScript configuration\n"
    ^ "{\n"
    ^ "  /* Compiler options */\n"
    ^ "  \"compilerOptions\": {\n"
    ^ "    \"target\": \"ES2020\", // emit modern JS\n"
    ^ "    \"module\": \"ESNext\",\n"
    ^ "    \"strict\": true, // always strict\n"
    ^ "    \"lib\": [\"ES2020\", \"DOM\"],\n"
    ^ "  },\n"
    ^ "  \"include\": [\"src/**/*\"],\n"
    ^ "}\n"

  fun main () =
    let
      val d0 = JsonDoc.parseWith JsonConfig.jsonc sample
      val patch = JsonPatch.fromJson (Json.parse (
        "[{\"op\":\"replace\",\"path\":\"/compilerOptions/target\",\"value\":\"ES2022\"},"
        ^ "{\"op\":\"add\",\"path\":\"/compilerOptions/outDir\",\"value\":\"dist\"}]"))
      val d1 = JsonDoc.applyPatch (d0, patch)
      val c0 = JsonCursor.fromDoc d1
      val cLib = valOf (JsonCursor.downKey (valOf (JsonCursor.downKey (c0, "compilerOptions")), "lib"))
      val cItem0 = valOf (JsonCursor.downIndex (cLib, 0))
      val d2 = JsonCursor.toDoc (JsonCursor.replaceValue (Json.String "ES2022") cItem0)
      val st = JsonDoc.diffStats d2
    in
      print (JsonDoc.toString d2);
      print ("Preserved bytes: " ^ Int.toString (#preservedBytes st) ^ "/" ^ Int.toString (#totalBytes st) ^ "\n")
    end
end

val () = TsconfigUpdater.main ()
