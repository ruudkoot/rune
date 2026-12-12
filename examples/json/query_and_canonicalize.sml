(* Query a JSON catalog with RFC 9535 JSONPath, diff with RFC 6902 JSON Patch,
   emit RFC 8785 JCS canonical JSON, and render pretty JSON with lib/pretty. *)
structure QueryAndCanonicalize =
struct
  val catalogBefore =
    "{\n"
    ^ "  \"catalog\": \"books\",\n"
    ^ "  \"items\": [\n"
    ^ "    {\"sku\": \"b1\", \"title\": \"Types\", \"price\": 49.50, \"inStock\": true},\n"
    ^ "    {\"sku\": \"b2\", \"title\": \"Compilers\", \"price\": 75.00, \"inStock\": false},\n"
    ^ "    {\"sku\": \"b3\", \"title\": \"Semantics\", \"price\": 32.00, \"inStock\": true}\n"
    ^ "  ]\n"
    ^ "}\n"

  fun main () =
    let
      val docA = Json.parse catalogBefore
      val q = JsonPath.parse "$.items[?@.inStock == true && @.price < 50].title"
      val matched = JsonPath.queryNodes (q, docA)
      val docB = JsonPointer.set (JsonPointer.parse "/items/1/inStock", Json.Bool true, docA)
      val patch = JsonPatch.diff (docA, docB)
      val patched = JsonPatch.apply (patch, docA)
      val jcs = Json.encodeCanonical (JsonBuild.object [
        JsonBuild.field ("zebra", JsonBuild.number "1.00"),
        JsonBuild.field ("alpha", JsonBuild.number "-0.0"),
        JsonBuild.field ("matched", JsonBuild.int (List.length matched))
      ])
    in
      print ("Matched: " ^ String.concatWith ", " (List.map (fn n => #normalizedPath n) matched) ^ "\n");
      print ("Patch ops: " ^ Int.toString (List.length patch) ^ "\n");
      print ("Patch agrees: " ^ Bool.toString (Json.equal (patched, docB)) ^ "\n");
      print ("JCS: " ^ jcs ^ "\n");
      print ("Pretty:\n" ^ Json.pretty 40 (JsonPatch.toJson patch) ^ "\n")
    end
end

val () = QueryAndCanonicalize.main ()
