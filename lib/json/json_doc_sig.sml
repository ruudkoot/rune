(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
   of RFC 8259 JSON, JSONC (such as tsconfig and settings files), and JSON5.

   Untouched values, whitespace, indentation, key order, numeric spellings,
   unicode escapes, trailing commas, CRLF/LF endings, and `//`/`/* */` comments
   re-emit verbatim (`JsonDoc.toString (JsonDoc.parse s) = s`).

   Area: Data formats *)
signature JSON_DOC =
sig
  (* An immutable lossless CST for a JSON / JSONC / JSON5 document. *)
  type doc

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `JsonConfig.rfc8259`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Example: `let val s = "{\n  \"a\": 1.00,\n  \"b\": [1, 2]\n}\n" in JsonDoc.toString (JsonDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST under `cfg` (`rfc8259`, `jsonc`, or `json5`). *)
  val parseWith : JsonConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`. *)
  val parseBytes : JsonConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : JsonConfig.config -> string -> doc

  (* `fromValue opts v` constructs a fresh `doc` formatted according to `opts`. *)
  val fromValue : JsonConfig.emit_config -> Json.value -> doc

  (* ---- Projection & querying ---- *)

  (* `toValue d` projects `d` into a `Json.value`. *)
  val toValue : doc -> Json.value

  (* `get (d, p)` resolves RFC 6901 pointer `p` in `d`, returning `SOME v` or `NONE`. *)
  val get : doc * JsonPointer.pointer -> Json.value option

  (* `exists (d, p)` is `true` iff pointer `p` exists in `d`. *)
  val exists : doc * JsonPointer.pointer -> bool

  (* `keys (d, p)` returns the object keys at `p` in source order. *)
  val keys : doc * JsonPointer.pointer -> string list

  (* ---- Surgical minimal-diff updates & lossless RFC 6902/7396 patching ---- *)

  (* `set (d, p, v)` updates or inserts `v` at pointer `p`, preserving untouched
     siblings, indentation, inline comments, and trailing comma conventions. *)
  val set : doc * JsonPointer.pointer * Json.value -> doc

  (* `modify (d, p, f)` replaces the existing value `v` at `p` with `f v`. *)
  val modify : doc * JsonPointer.pointer * (Json.value -> Json.value) -> doc

  (* `delete (d, p)` removes the member or array element at `p` with clean comma fixup. *)
  val delete : doc * JsonPointer.pointer -> doc

  (* `insertBefore (d, objPtr, existingKey, newKey, v)` inserts `(newKey, v)`
     directly before `existingKey` inside the object at `objPtr`. *)
  val insertBefore : doc * JsonPointer.pointer * string * string * Json.value -> doc

  (* `insertAfter (d, objPtr, existingKey, newKey, v)` inserts `(newKey, v)`
     directly after `existingKey` inside the object at `objPtr`. *)
  val insertAfter : doc * JsonPointer.pointer * string * string * Json.value -> doc

  (* `renameKey (d, objPtr, oldKey, newKey)` renames `oldKey` to `newKey` in place
     without disturbing its value, indentation, or comments. *)
  val renameKey : doc * JsonPointer.pointer * string * string -> doc

  (* `mergeObject (d, objPtr, entries)` updates existing keys in place and
     appends new keys at the end of the object at `objPtr`. *)
  val mergeObject : doc * JsonPointer.pointer * (string * Json.value) list -> doc

  (* `appendArray (d, arrPtr, v)` appends `v` to the array at `arrPtr`. *)
  val appendArray : doc * JsonPointer.pointer * Json.value -> doc

  (* `prependArray (d, arrPtr, v)` prepends `v` to the array at `arrPtr`. *)
  val prependArray : doc * JsonPointer.pointer * Json.value -> doc

  (* `insertArrayAt (d, arrPtr, idx, v)` inserts `v` at index `idx` of `arrPtr`. *)
  val insertArrayAt : doc * JsonPointer.pointer * int * Json.value -> doc

  (* `applyPatch (d, patch)` atomically applies an RFC 6902 JSON Patch directly
     to `d`, preserving formatting and comments of every untouched node. *)
  val applyPatch : doc * JsonPatch.patch -> doc

  (* `applyMergePatch (d, mergePatch)` applies an RFC 7396 Merge Patch directly
     to `d` while preserving untouched members and comments verbatim. *)
  val applyMergePatch : doc * Json.value -> doc

  (* ---- JSONC / JSON5 comment helpers ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * JsonPointer.pointer -> string option

  (* `setHeaderComment (d, p, c)` sets or removes a `//` header comment above `p`
     (requires JSONC or JSON5 config). *)
  val setHeaderComment : doc * JsonPointer.pointer * string option -> doc

  (* `inlineComment (d, p)` returns the trailing `//` comment on the line of `p`. *)
  val inlineComment : doc * JsonPointer.pointer -> string option

  (* `setInlineComment (d, p, c)` sets or removes a trailing `//` comment at `p`
     (requires JSONC or JSON5 config). *)
  val setInlineComment : doc * JsonPointer.pointer * string option -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if present). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and node counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `d` to `path` via a sibling temporary
     file and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : JsonConfig.config -> string -> (doc -> doc) -> diff_stats
end
