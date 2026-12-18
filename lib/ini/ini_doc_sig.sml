(* Lossless dual physical/logical span-preserving Concrete Syntax Tree (CST) for
   minimal-diff updates of real-world INI files across all supported dialects.

   Untouched sections, entries, comments (file banner, section header, inline,
   footer, and disabled `# key = val` / `; key = val` lines), blank lines,
   indentation, `=` vs `:` delimiters, column alignment, quote styles,
   multi-line continuations, split sections, BOMs, character encodings, and
   CRLF/LF line endings re-emit byte-for-byte verbatim:
   `IniDoc.toString (IniDoc.parse s) = s` and
   `IniDoc.toBytes (IniDoc.parseBytes cfg b) = b`.

   Area: Data formats *)
signature INI_DOC =
sig
  (* An immutable lossless CST for an INI document. *)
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

  (* `parse s` parses a lossless CST from UTF-8 string `s` under `IniConfig.default`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `IniPos.IniError` on lexical, syntax, UTF-8, duplicate, or limit errors.

     Example: `let val s = "; header\n[db]\nhost = localhost  ; local\n" in IniDoc.toString (IniDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST from `s` under `cfg`. *)
  val parseWith : IniConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from encoded `bytes`,
     recording the detected `Encoding.scheme` and BOM for lossless `toBytes`. *)
  val parseBytes : IniConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : IniConfig.config -> string -> doc

  (* `fromDocument opts d` constructs a fresh `doc` formatted according to `opts`. *)
  val fromDocument : IniConfig.emit_config -> Ini.document -> doc

  (* ---- Projection & querying ---- *)

  (* `toDocument d` projects `d` into a resolved `Ini.document`. *)
  val toDocument : doc -> Ini.document

  (* `configOf d` returns the active `IniConfig.config` of `d`. *)
  val configOf : doc -> IniConfig.config

  (* `encodingOf d` returns the preserved `(scheme, hasBom)` metadata of `d`. *)
  val encodingOf : doc -> {scheme : Encoding.scheme, hasBom : bool}

  (* `lineEndingOf d` returns the detected dominant line ending (`"\n"` or `"\r\n"`). *)
  val lineEndingOf : doc -> string

  (* `get (d, p)` returns the resolved string value at `p`, or `NONE`. *)
  val get : doc * IniPath.path -> string option

  (* `getAll (d, p)` returns all values matched by `p` in document order. *)
  val getAll : doc * IniPath.path -> string list

  (* `exists (d, p)` is `true` iff `p` resolves to an existing section/key/index in `d`. *)
  val exists : doc * IniPath.path -> bool

  (* `sections d` returns logical section keys in first-seen physical order. *)
  val sections : doc -> Ini.section_key list

  (* `keys (d, s)` returns key names in section `s` in physical order. *)
  val keys : doc * Ini.section_key -> string list

  (* ---- Surgical minimal-diff updates ---- *)

  (* `set (d, s, k, v)` updates key `k` in section `s` to `v` in place.

     Preserves key casing, delimiter, alignment spacing, compatible quoting,
     and inline comment, or inserts `k` (and section `s` if absent) matching
     local formatting style. *)
  val set : doc * Ini.section_key * string * string -> doc

  (* `setRaw (d, s, k, rawVal)` updates `(s, k)` with verbatim raw value text
     `rawVal` without re-quoting or re-escaping. *)
  val setRaw : doc * Ini.section_key * string * string -> doc

  (* `setAt (d, p, v)` updates the key or specific multi-valued occurrence at `p`. *)
  val setAt : doc * IniPath.path * string -> doc

  (* `modify (d, s, k, f)` replaces the existing value `v` of `(s, k)` with `f v`. *)
  val modify : doc * Ini.section_key * string * (string -> string) -> doc

  (* `setAll (d, s, k, vs)` sets multi-valued key `(s, k)` to `vs`, updating
     existing occurrences in place, appending extras, or removing surplus ones. *)
  val setAll : doc * Ini.section_key * string * string list -> doc

  (* `addEntry (d, s, k, v)` appends a new `k = v` entry to section `s`
     (ideal for Git multi-values and systemd directives). *)
  val addEntry : doc * Ini.section_key * string * string -> doc

  (* `delete (d, p)` deletes the targeted entry occurrence, key, or section at `p`. *)
  val delete : doc * IniPath.path -> doc

  (* `deleteAll (d, s, k)` deletes every occurrence of key `k` in section `s`. *)
  val deleteAll : doc * Ini.section_key * string -> doc

  (* `insertBefore (d, s, existingKey, newKey, v)` inserts `newKey = v` directly
     before `existingKey` inside section `s`. *)
  val insertBefore : doc * Ini.section_key * string * string * string -> doc

  (* `insertAfter (d, s, existingKey, newKey, v)` inserts `newKey = v` directly
     after `existingKey` inside section `s`. *)
  val insertAfter : doc * Ini.section_key * string * string * string -> doc

  (* `renameKey (d, s, oldKey, newKey)` renames `oldKey` to `newKey` in place
     without disturbing its delimiter, spacing, value, or comments. *)
  val renameKey : doc * Ini.section_key * string * string -> doc

  (* `ensureSection (d, s)` ensures section `s` exists, appending it cleanly at
     EOF if absent. *)
  val ensureSection : doc * Ini.section_key -> doc

  (* `deleteSection (d, s)` deletes all physical blocks of section `s`. *)
  val deleteSection : doc * Ini.section_key -> doc

  (* `renameSection (d, oldSec, newSec)` renames section header `oldSec` to
     `newSec` in place while keeping its body and comments verbatim. *)
  val renameSection : doc * Ini.section_key * Ini.section_key -> doc

  (* ---- Comment & disabled-entry (`# key = val`) updates ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * IniPath.path -> string option

  (* `setHeaderComment (d, p, c)` sets or removes the comment block above `p`. *)
  val setHeaderComment : doc * IniPath.path * string option -> doc

  (* `inlineComment (d, p)` returns the trailing inline comment on `p`'s line. *)
  val inlineComment : doc * IniPath.path -> string option

  (* `setInlineComment (d, p, c)` sets or removes the trailing inline comment on `p`. *)
  val setInlineComment : doc * IniPath.path * string option -> doc

  (* `footerComment d` returns the trailing file-footer comment block of `d`. *)
  val footerComment : doc -> string option

  (* `setFooterComment (d, c)` sets or removes the trailing file-footer comment. *)
  val setFooterComment : doc * string option -> doc

  (* `commentOutKey (d, s, k)` comments out active key `k` in section `s` in
     place using the dialect's comment prefix, preserving value and alignment. *)
  val commentOutKey : doc * Ini.section_key * string -> doc

  (* `uncommentKey (d, s, k, newValOpt)` uncomments a disabled entry for `k`
     in section `s` in place, optionally updating its value to `newValOpt`.

     Locates a commented-out entry such as `; memory_limit = 128M` and restores
     it in place. Raises `IniPos.IniError` (`Patch`) if neither active nor
     commented `k` exists. *)
  val uncommentKey : doc * Ini.section_key * string * string option -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` in its preserved `Encoding.scheme` and BOM setting. *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and item counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `toBytes d` to `path` via sibling
     temp file and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` reads `path` via `parseFile cfg`, applies pure
     edit `f`, and atomically writes back only if modified. *)
  val updateFile : IniConfig.config -> string -> (doc -> doc) -> diff_stats
end
