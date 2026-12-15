(* Example 1: Inspect multi-document YAML streams, render Pretty.doc output,
   emit yaml-test-suite .event transcripts, check anchors/cycles, and convert
   YAML <-> JSON (docs/plans/lib/yaml.md, M12). *)
structure YamlInspectAndConvert =
struct
  val sampleYaml =
    "# Service catalog\n"
    ^ "---\n"
    ^ "service: api-gateway\n"
    ^ "defaults: &std\n"
    ^ "  timeout_ms: 2500\n"
    ^ "  retries: 3\n"
    ^ "routes:\n"
    ^ "  - path: /v1/health\n"
    ^ "    policy: *std\n"
    ^ "  - path: /v1/users\n"
    ^ "    policy:\n"
    ^ "      <<: *std\n"
    ^ "      retries: 5\n"
    ^ "---\n"
    ^ "metadata:\n"
    ^ "  release_date: 2026-12-11\n"
    ^ "  supported_locales: [en-US, nl-NL, ja-JP]\n"

  fun main () =
    let
      (* 1. Event-stream inspection in canonical yaml-test-suite format *)
      val evs = List.map #1 (YamlStream.toList (YamlStream.fromString YamlConfig.default sampleYaml))
      val evText = YamlStream.toTestEvents evs

      (* 2. Graph inspection (anchors & cycle check) *)
      val nodeStream = YamlNode.parseStream sampleYaml
      val doc0 = List.nth (#documents nodeStream, 0)
      val anchors = YamlNode.anchorsOf doc0
      val cyclic = YamlNode.hasCycles doc0

      (* 3. Resolved data model with YAML 1.1 << merge & !!timestamp *)
      val docs = Yaml.parseAllWith YamlConfig.compat11 sampleYaml
      val doc0Val = List.nth (docs, 0)
      val prettyText = Yaml.pretty 80 doc0Val

      (* 4. JSON bridge round-trip *)
      val json0 = Yaml.toJson doc0Val
      val jsonText = Json.encodeIndented 2 json0
      val backFromJson = Yaml.fromJson (Json.decode jsonText)
    in
      print ("Documents: " ^ Int.toString (List.length docs) ^ "\n");
      print ("Anchors in doc 0: " ^ Int.toString (List.length anchors)
             ^ ", hasCycles: " ^ Bool.toString cyclic ^ "\n");
      print ("Events length: " ^ Int.toString (String.size evText) ^ " bytes\n");
      print ("Pretty YAML (doc 0):\n" ^ prettyText ^ "\n");
      print ("JSON round-trip equal: " ^ Bool.toString (Yaml.equal (backFromJson, doc0Val)) ^ "\n")
    end
end

val () = YamlInspectAndConvert.main ()
