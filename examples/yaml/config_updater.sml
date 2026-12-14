(* Example 2: Surgical lossless minimal-diff updates on commented multi-document
   YAML configs using YamlDoc, YamlPath, and YamlCursor (docs/plans/lib/yaml.md, M12). *)
structure YamlConfigUpdater =
struct
  val k8sManifest =
    "# Production web stack -- edited by hand, keep all comments!\n"
    ^ "---\n"
    ^ "apiVersion: apps/v1\n"
    ^ "kind: Deployment\n"
    ^ "metadata:\n"
    ^ "  name: rune-web  # canonical app label\n"
    ^ "spec:\n"
    ^ "  replicas: 2  # baseline replica count\n"
    ^ "  template:\n"
    ^ "    spec:\n"
    ^ "      containers:\n"
    ^ "        - name: web\n"
    ^ "          image: ghcr.io/rune/web:1.4.0  # pin release tag\n"
    ^ "          ports:\n"
    ^ "            - 8080\n"
    ^ "---\n"
    ^ "# Service manifest -- must remain byte-for-byte untouched\n"
    ^ "apiVersion: v1\n"
    ^ "kind: Service\n"
    ^ "metadata:\n"
    ^ "  name: rune-web\n"
    ^ "spec:\n"
    ^ "  type: ClusterIP\n"
    ^ "  ports:\n"
    ^ "    - port: 80\n"

  fun main () =
    let
      val strm0 = YamlDoc.parseStream k8sManifest
      (* Update Deployment replicas and container image while keeping every comment & doc 1 intact *)
      val strm1 = YamlDoc.mapDocumentAt (strm0, 0, fn d0 =>
        let
          val d1 = YamlDoc.set (d0, YamlPath.parseDot ".spec.replicas", YamlBuild.int 4)
          val d2 = YamlDoc.set (d1, YamlPath.parseDot ".spec.template.spec.containers[0].image",
                                YamlBuild.str "ghcr.io/rune/web:1.5.0")
          val c0 = YamlCursor.fromDoc d2
          val cPorts = valOf (YamlCursor.downKey (valOf (YamlCursor.firstChild (valOf (YamlCursor.downKey (valOf (YamlCursor.downKey (valOf (YamlCursor.downKey (valOf (YamlCursor.downKey (c0, "spec")), "template")), "spec")), "containers")))), "ports"))
          val cPort0 = valOf (YamlCursor.firstChild cPorts)
          val cUpdated = YamlCursor.insertAfterSeq (YamlBuild.int 8443) cPort0
        in
          YamlCursor.toDoc (YamlCursor.root cUpdated)
        end)
      val updatedText = YamlDoc.streamToString strm1
      val stats = YamlDoc.diffStats strm1
      val parsedDocs = Yaml.parseAll updatedText
    in
      print ("Updated manifest:\n" ^ updatedText ^ "\n");
      print ("Diff stats: total=" ^ Int.toString (#totalBytes stats)
             ^ " preserved=" ^ Int.toString (#preservedBytes stats)
             ^ " rewrittenNodes=" ^ Int.toString (#rewrittenNodes stats)
             ^ " touchedDocs=" ^ Int.toString (#touchedDocuments stats) ^ "\n");
      print ("Parsed back docs: " ^ Int.toString (List.length parsedDocs) ^ "\n")
    end
end

val () = YamlConfigUpdater.main ()
