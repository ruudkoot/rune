(* Structural patch and minimal diff (RFC 6902 and RFC 7396 semantics) over
   `Yaml.value` and `YamlPath.path`.

   Area: Data formats *)
signature YAML_PATCH =
sig
  (* A single structural patch operation targeting a concrete `YamlPath.path`. *)
  datatype operation =
      Add of {path : YamlPath.path, value : Yaml.value}
    | Remove of {path : YamlPath.path}
    | Replace of {path : YamlPath.path, value : Yaml.value}
    | Move of {from : YamlPath.path, path : YamlPath.path}
    | Copy of {from : YamlPath.path, path : YamlPath.path}
    | Test of {path : YamlPath.path, value : Yaml.value}

  (* An ordered structural YAML patch. *)
  type patch = operation list

  (* `apply (p, doc)` atomically applies patch `p` to `doc`.

     Raises: `YamlPos.YamlError` (`Patch`, `Path`, or `Limit`) on error.

     Example: `Yaml.equal (YamlPatch.apply ([YamlPatch.Add {path = YamlPath.parseDot ".b", value = Yaml.Int (IntInf.fromInt 2)}], Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1))]), Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1)), (Yaml.String "b", Yaml.Int (IntInf.fromInt 2))])` *)
  val apply : patch * Yaml.value -> Yaml.value

  (* `applyWithLimits lim (p, doc)` applies `p` enforcing node/copy limits. *)
  val applyWithLimits : YamlConfig.limits -> patch * Yaml.value -> Yaml.value

  (* `diff (beforeDoc, afterDoc)` computes a minimal structural patch such that
     `Yaml.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`. *)
  val diff : Yaml.value * Yaml.value -> patch

  (* ---- RFC 7396-style YAML Merge Patch ---- *)

  (* `applyMergePatch (mergePatch, target)` applies a merge patch to `target`. *)
  val applyMergePatch : Yaml.value * Yaml.value -> Yaml.value

  (* `diffMergePatch (beforeDoc, afterDoc)` computes a merge patch transforming
     `beforeDoc` into `afterDoc`. *)
  val diffMergePatch : Yaml.value * Yaml.value -> Yaml.value
end
