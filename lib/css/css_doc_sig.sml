(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of CSS stylesheets (`CssDoc.toString (CssDoc.parse s) = s` on zero
   edits).

   Untouched rules, declarations, `/* ... */` comments, whitespace,
   indentation, CRLF/LF line endings, and custom formatting are preserved
   verbatim across surgical updates.

   Area: XML and Web *)
signature CSS_DOC =
sig
  (* Immutable lossless CSS stylesheet Concrete Syntax Tree. *)
  type doc

  (* Uniform diff summary reporting preserved-vs-rewritten bytes and node counts. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CSS CST from `s` under `CssConfig.default`.

     Satisfies `toString (parse s) = s` verbatim on zero edits.

     Example: `let val s = "/* hdr */\na { color: red; }\n" in CssDoc.toString (CssDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CSS CST under `cfg`.

     Raises: `CssPos.CssError` on limit breach or strict syntax/selector errors. *)
  val parseWith : CssConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CSS CST from UTF-8 `bytes`. *)
  val parseBytes : CssConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a CSS CST from `path` via `FileIo`.

     Raises: `CssPos.CssError` on I/O, limit, or strict parse errors. *)
  val parseFile : CssConfig.config -> string -> doc

  (* `fromSheet emit sheet` constructs a fresh `doc` formatted according to `emit`. *)
  val fromSheet : CssConfig.emit_config -> CssSheet.t -> doc

  (* ---- Projection, inspection & rendering ---- *)

  (* `toSheet d` projects `d` into a structured `CssSheet.t`. *)
  val toSheet : doc -> CssSheet.t

  (* `toString d` renders `d` to CSS text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes. *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and node counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `ruleCount d` returns the number of top-level rule entries in `d`. *)
  val ruleCount : doc -> int

  (* `getRule (d, idx)` returns the 0-based top-level `CssSheet.sheet_item`, or `NONE`. *)
  val getRule : doc * int -> CssSheet.sheet_item option

  (* `findRules (d, selectorText)` returns 0-based indices of top-level style rules
     whose formatted or source selector equals `selectorText`. *)
  val findRules : doc * string -> int list

  (* ---- Surgical minimal-diff edits ---- *)

  (* `setDeclaration (d, ruleIdx, prop, valueText, important)` updates or adds
     declaration `prop` in style rule `ruleIdx`.

     Preserves all other rules, declarations, comments, and whitespace verbatim.

     Raises: `CssPos.CssError` (`Syntax`) if `ruleIdx` is out of range or not a style rule. *)
  val setDeclaration : doc * int * string * string * bool -> doc

  (* `removeDeclaration (d, ruleIdx, prop)` removes declaration `prop` from top-level
     style rule `ruleIdx`. *)
  val removeDeclaration : doc * int * string -> doc

  (* `appendItem (d, item)` appends a `CssSheet.sheet_item` to the end of `d`. *)
  val appendItem : doc * CssSheet.sheet_item -> doc

  (* `removeItem (d, idx)` removes the 0-based top-level item `idx` from `d`. *)
  val removeItem : doc * int -> doc

  (* ---- Atomic file persistence ---- *)

  (* `writeFile path d` atomically writes `d` to `path` via `FileIo.writeBytesAtomic`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies `f`, and commits atomically. *)
  val updateFile : CssConfig.config -> string -> (doc -> doc) -> diff_stats
end
