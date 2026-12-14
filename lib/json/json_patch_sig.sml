(* RFC 6902 JSON Patch (atomic apply and minimal structural diff) and RFC 7396
   JSON Merge Patch over `Json.value`.

   Area: Data formats *)
signature JSON_PATCH =
sig
  (* A single RFC 6902 JSON Patch operation. *)
  datatype operation =
      Add of {path : JsonPointer.pointer, value : Json.value}
    | Remove of {path : JsonPointer.pointer}
    | Replace of {path : JsonPointer.pointer, value : Json.value}
    | Move of {from : JsonPointer.pointer, path : JsonPointer.pointer}
    | Copy of {from : JsonPointer.pointer, path : JsonPointer.pointer}
    | Test of {path : JsonPointer.pointer, value : Json.value}

  (* An ordered RFC 6902 patch document. *)
  type patch = operation list

  (* `fromJson j` decodes an RFC 6902 JSON Patch array into `patch`.

     Raises: `JsonPos.JsonError` (`Patch` or `Pointer`) on malformed operations. *)
  val fromJson : Json.value -> patch

  (* `toJson p` encodes `p` as a standard RFC 6902 JSON array. *)
  val toJson : patch -> Json.value

  (* `apply (p, doc)` atomically applies RFC 6902 patch `p` to `doc`.

     Raises: `JsonPos.JsonError` (`Patch`, `PatchTestFailed`, or `Limit`) on error.

     Example: `Json.equal (JsonPatch.apply ([JsonPatch.Add {path = JsonPointer.parse "/b", value = Json.int 2}], Json.Object [("a", Json.int 1)]), Json.Object [("a", Json.int 1), ("b", Json.int 2)])` *)
  val apply : patch * Json.value -> Json.value

  (* `applyWithLimits lim (p, doc)` applies `p` enforcing `maxPatchCopyNodes`. *)
  val applyWithLimits : JsonConfig.limits -> patch * Json.value -> Json.value

  (* `diff (beforeDoc, afterDoc)` computes a minimal RFC 6902 patch such that
     `Json.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`. *)
  val diff : Json.value * Json.value -> patch

  (* ---- RFC 7396 JSON Merge Patch ---- *)

  (* `applyMergePatch (mergePatch, target)` applies RFC 7396 Merge Patch to `target`. *)
  val applyMergePatch : Json.value * Json.value -> Json.value

  (* `diffMergePatch (beforeDoc, afterDoc)` computes an RFC 7396 merge patch
     transforming `beforeDoc` into `afterDoc`.

     Note that RFC 7396 uses `null` to delete object keys, so object members
     whose value is `null` in `afterDoc` cannot be represented as kept keys. *)
  val diffMergePatch : Json.value * Json.value -> Json.value
end
