(* Lossless dual physical/logical span-preserving Concrete Syntax Tree (CST) for
   minimal-diff updates of TOML 1.1.0 and 1.0.0 files.

   Untouched sections, entries, comments (header, section, inline, array-item,
   multiline-inline-table, footer), blank lines, key quoting, string styles,
   integer radices/underscores, and CRLF/LF line endings re-emit byte-for-byte
   verbatim (`TomlDoc.toString (TomlDoc.parse s) = s`). Modified values and
   inserted items match surrounding formatting cleanly.

   Area: Data formats *)
signature TOML_DOC =
sig
  (* An immutable lossless CST for a TOML document. *)
  type doc

  (* Physical presentation form of a table inside a TOML document. *)
  datatype table_form =
      StandardHeader       (* `[a.b]` section block. *)
    | DottedKeys           (* `a.b.k = v` dotted-key entries in enclosing table. *)
    | InlineTable          (* `{ k = v, ... }` single-line inline table. *)
    | MultilineInlineTable (* TOML 1.1.0 multiline `{ \n  k = v,\n }` inline table. *)

  (* Physical presentation layout of an array literal. *)
  datatype array_layout =
      SingleLine (* `[1, 2, 3]` *)
    | MultiLine  (* One element per indented line with trailing comma. *)

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `TomlConfig.default`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `TomlPos.TomlError` on syntax, UTF-8, provenance, or limit errors.

     Example: `let val s = "# header\n[pkg]\nname = \"rune\"  # inline\n" in TomlDoc.toString (TomlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST from `s` under `cfg`. *)
  val parseWith : TomlConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`. *)
  val parseBytes : TomlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : TomlConfig.config -> string -> doc

  (* `fromValue opts v` constructs a fresh `doc` formatted according to `opts`. *)
  val fromValue : TomlConfig.emit_config -> Toml.value -> doc

  (* ---- Projection & querying ---- *)

  (* `toValue d` resolves `d` into a `Toml.value` (`Table _`). *)
  val toValue : doc -> Toml.value

  (* `get (d, p)` returns the resolved `Toml.value` at concrete path `p`, or `NONE`. *)
  val get : doc * TomlPath.path -> Toml.value option

  (* `exists (d, p)` is `true` iff `p` resolves to a node in `d`. *)
  val exists : doc * TomlPath.path -> bool

  (* `keys (d, p)` returns the table keys at `p` in physical source order. *)
  val keys : doc * TomlPath.path -> string list

  (* ---- Surgical minimal-diff value & structure updates ---- *)

  (* `set (d, p, v)` updates or inserts `v` at concrete path `p`, preserving
     untouched sections, key quoting, `=` spacing, and any inline comment.

     Raises: `TomlPos.TomlError` (`Path` or `Patch`) if an ancestor is not a
     table/array or `p` is non-concrete. *)
  val set : doc * TomlPath.path * Toml.value -> doc

  (* `modify (d, p, f)` replaces the existing value `v` at `p` with `f v`. *)
  val modify : doc * TomlPath.path * (Toml.value -> Toml.value) -> doc

  (* `delete (d, p)` deletes the key, table section, or array element at `p`. *)
  val delete : doc * TomlPath.path -> doc

  (* `insertBefore (d, tblPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly before `existingKey` inside the table at `tblPath`. *)
  val insertBefore : doc * TomlPath.path * string * string * Toml.value -> doc

  (* `insertAfter (d, tblPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly after `existingKey` inside the table at `tblPath`. *)
  val insertAfter : doc * TomlPath.path * string * string * Toml.value -> doc

  (* `renameKey (d, tblPath, oldKey, newKey)` renames `oldKey` to `newKey` in
     place without disturbing its value, indentation, or comments. *)
  val renameKey : doc * TomlPath.path * string * string -> doc

  (* `mergeTable (d, tblPath, entries)` updates existing keys in place and
     appends new keys at the end of the table at `tblPath`. *)
  val mergeTable : doc * TomlPath.path * Toml.table -> doc

  (* `ensureTable (d, tblPath, form)` ensures a table exists at `tblPath`,
     creating it in presentation `form` if absent. *)
  val ensureTable : doc * TomlPath.path * table_form -> doc

  (* `appendArray (d, arrPath, v)` appends `v` to the array at `arrPath`. *)
  val appendArray : doc * TomlPath.path * Toml.value -> doc

  (* `prependArray (d, arrPath, v)` prepends `v` to the array at `arrPath`. *)
  val prependArray : doc * TomlPath.path * Toml.value -> doc

  (* `insertArrayAt (d, arrPath, idx, v)` inserts `v` at index `idx` of `arrPath`. *)
  val insertArrayAt : doc * TomlPath.path * int * Toml.value -> doc

  (* `appendTable (d, aotPath, tbl)` appends a new `[[aotPath]]` table section
     right after the existing array-of-tables block (or creates it if absent). *)
  val appendTable : doc * TomlPath.path * Toml.table -> doc

  (* `deleteTableAt (d, aotPath, idx)` deletes element `idx` of an array of tables. *)
  val deleteTableAt : doc * TomlPath.path * int -> doc

  (* ---- Comment & presentation style updates ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * TomlPath.path -> string option

  (* `setHeaderComment (d, p, c)` sets or removes the header comment above `p`. *)
  val setHeaderComment : doc * TomlPath.path * string option -> doc

  (* `inlineComment (d, p)` returns the trailing `# ...` comment on the line of `p`. *)
  val inlineComment : doc * TomlPath.path -> string option

  (* `setInlineComment (d, p, c)` sets or removes the inline comment at `p`. *)
  val setInlineComment : doc * TomlPath.path * string option -> doc

  (* `footerComment d` returns the trailing file-footer comment block of `d`. *)
  val footerComment : doc -> string option

  (* `setFooterComment (d, c)` sets or removes the trailing file-footer comment. *)
  val setFooterComment : doc * string option -> doc

  (* `setStringStyle (d, p, style)` changes the string presentation style at `p`. *)
  val setStringStyle : doc * TomlPath.path * TomlStream.string_style -> doc

  (* `setIntRadix (d, p, radix)` changes the integer radix formatting at `p`. *)
  val setIntRadix : doc * TomlPath.path * TomlStream.int_radix -> doc

  (* `setTableForm (d, p, form)` converts the table at `p` to `form`. *)
  val setTableForm : doc * TomlPath.path * table_form -> doc

  (* `setArrayLayout (d, p, layout)` switches the array at `p` between
     `SingleLine` and `MultiLine` layout. *)
  val setArrayLayout : doc * TomlPath.path * array_layout -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 TOML, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if parsed with one). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and item counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `d` to `path` via sibling temp file
     and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : TomlConfig.config -> string -> (doc -> doc) -> diff_stats
end
