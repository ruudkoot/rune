(* Structural patch and minimal diff over `Toml.value` and `TomlPath.path`.

   Area: Data formats *)
signature TOML_PATCH =
sig
  (* A single structural patch operation targeting a concrete `TomlPath.path`. *)
  datatype operation =
      Add of {path : TomlPath.path, value : Toml.value}
    | Remove of {path : TomlPath.path}
    | Replace of {path : TomlPath.path, value : Toml.value}
    | Move of {from : TomlPath.path, path : TomlPath.path}
    | Copy of {from : TomlPath.path, path : TomlPath.path}
    | Test of {path : TomlPath.path, value : Toml.value}

  (* An ordered structural TOML patch. *)
  type patch = operation list

  (* `apply (p, doc)` atomically applies patch `p` to `doc`.

     Raises: `TomlPos.TomlError` (`Patch`, `Path`, or `Limit`) on error.

     Example: `Toml.equal (TomlPatch.apply ([TomlPatch.Add {path = TomlPath.parse "b", value = Toml.Int (IntInf.fromInt 2)}], Toml.Table [("a", Toml.Int (IntInf.fromInt 1))]), Toml.Table [("a", Toml.Int (IntInf.fromInt 1)), ("b", Toml.Int (IntInf.fromInt 2))])` *)
  val apply : patch * Toml.value -> Toml.value

  (* `applyWithLimits lim (p, doc)` applies `p` enforcing node/copy limits. *)
  val applyWithLimits : TomlConfig.limits -> patch * Toml.value -> Toml.value

  (* `diff (beforeDoc, afterDoc)` computes a minimal structural patch such that
     `Toml.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`. *)
  val diff : Toml.value * Toml.value -> patch

  (* `applyMergePatch (mergePatch, target)` recursively merges `mergePatch`
     into `target` (tables merge recursively by key; scalars/arrays replace). *)
  val applyMergePatch : Toml.value * Toml.value -> Toml.value

  (* `diffMergePatch (beforeDoc, afterDoc)` computes a table-recursive merge
     diff from `beforeDoc` to `afterDoc`. *)
  val diffMergePatch : Toml.value * Toml.value -> Toml.value
end
