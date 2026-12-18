(* Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff
   updating of `.asn` / `.asn1` ASN.1 module definition files.

   Preserves every byte of `-- ... --` single-line comments, nested `/* ... */`
   block comments, blank lines, alignment, and untouched assignments so
   `toString (parse s) = s` verbatim with zero edits.

   Area: Data formats *)
signature ASN1_SCHEMA_DOC =
sig
  (* Immutable lossless `.asn` source file Concrete Syntax Tree. *)
  type doc

  (* Summary of source preservation across surgical schema edits. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* `parse s` parses `.asn` source `s` into a lossless CST (`toString (parse s) = s`). *)
  val parse : string -> doc

  (* `parseWith cfg s` parses `.asn` source `s` under `cfg`. *)
  val parseWith : Asn1Config.config -> string -> doc

  (* `parseFile cfg path` parses `.asn` file `path` into a lossless CST. *)
  val parseFile : Asn1Config.config -> string -> doc

  (* `toString d` emits the `.asn` source text (byte-identical when unedited). *)
  val toString : doc -> string

  (* `modules d` projects the parsed `Asn1Schema.module_ast list` of `d`. *)
  val modules : doc -> Asn1Schema.module_ast list

  (* `compile cfg d` compiles `d` into a validated `Asn1Schema.schema`. *)
  val compile : Asn1Config.config -> doc -> Asn1Schema.schema

  (* `diffStats d` computes byte-preservation metrics relative to the parsed source. *)
  val diffStats : doc -> diff_stats

  (* ---- Surgical Minimal-Diff `.asn` Schema Updates ---- *)

  (* `setType (d, modName, typeName, newType)` replaces the RHS of `typeName`
     preserving its leading comments and surrounding assignments verbatim. *)
  val setType : doc * string * string * Asn1Schema.asn_type -> doc

  (* `addType (d, modName, typeName, typ, commentOpt)` appends a new type
     assignment inside `modName` matching surrounding indentation and line endings. *)
  val addType : doc * string * string * Asn1Schema.asn_type * string option -> doc

  (* `removeAssignment (d, modName, name)` removes type or value assignment `name`. *)
  val removeAssignment : doc * string * string -> doc

  (* `setValue (d, modName, valName, typ, v)` updates or adds a value assignment. *)
  val setValue : doc * string * string * Asn1Schema.asn_type * Asn1.value -> doc

  (* `addField (d, modName, typeName, comp)` appends a component to a `SEQUENCE`
     or `SET` type while keeping existing fields and their inline comments untouched. *)
  val addField : doc * string * string * Asn1Schema.component -> doc

  (* `addExtensionField (d, modName, typeName, comp)` appends an extension field
     after `...` (inserting `...` if absent) in an extensible `SEQUENCE`/`SET`. *)
  val addExtensionField : doc * string * string * Asn1Schema.component -> doc

  (* `removeField (d, modName, typeName, fieldName)` removes a `SEQUENCE`/`SET` field. *)
  val removeField : doc * string * string * string -> doc

  (* `addImport (d, modName, fromModule, symbol)` adds `symbol` to `IMPORTS` in `modName`. *)
  val addImport : doc * string * string * string -> doc

  (* `setModuleTagging (d, modName, mode)` updates the module header's default tagging mode. *)
  val setModuleTagging : doc * string * Asn1Schema.default_tags -> doc

  (* ---- Atomic File Persistence ---- *)

  (* `writeFile (path, d)` writes `d` atomically via sibling temp, `fsync`, and `rename`. *)
  val writeFile : string * doc -> unit

  (* `updateFile (cfg, path, f)` parses `.asn` `path`, applies `f`, and atomically commits. *)
  val updateFile : Asn1Config.config * string * (doc -> doc) -> diff_stats
end
