(* Lossless span-preserving Concrete Syntax Tree (CST) for surgical minimal-diff
   updating of SGML files.

   Preserves verbatim bytes for BOM, character encoding, CRLF/LF, `<!SGML>`
   declaration, `<!DOCTYPE ... [ ... ]>` internal subset, comments, PIs, marked
   sections, unexpanded entity references, SHORTREF shorthands, omitted tags,
   SHORTTAG forms, attribute quote style, and original casing. Zero-edit
   round-trips satisfy `toString (parseWith cfg s) = s` and
   `toBytes (parseBytes cfg b) = b` byte-for-byte.

   Area: XML and Web *)
signature SGML_DOC =
sig
  (* An immutable lossless SGML Concrete Syntax Tree document. *)
  type doc

  (* Policy flags controlling surgical edits across entity and OMITTAG edges. *)
  type edit_options = {
    expandEntityOnEdit : bool,
    materializeOmittedTags : bool,
    preserveQuoteStyle : bool
  }

  (* Default edit options: protect entity boundaries (`expandEntityOnEdit =
     false`), materialize omitted tags only when required, preserve quotes. *)
  val defaultEditOptions : edit_options

  (* Uniform diff summary reporting preserved-vs-rewritten bytes and node counts. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Lossless parsing & verbatim serialization ---- *)

  (* `parse s` parses UTF-8 SGML `s` into a lossless CST with `SgmlConfig.default`.

     Example: `let val s = "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><!-- keep --><a>hi</a>" in SgmlDoc.toString (SgmlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses UTF-8 SGML `s` into a lossless CST under `cfg`. *)
  val parseWith : SgmlConfig.config -> string -> doc

  (* `parseBytes cfg bv` parses raw bytes `bv`, recording BOM & encoding. *)
  val parseBytes : SgmlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses `path` into a lossless CST via
     `FileIo`. *)
  val parseFile : SgmlConfig.config -> string -> doc

  (* `toString d` renders `d` as UTF-8, copying every untouched byte verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` in its preserved `Encoding.scheme` and BOM. *)
  val toBytes : doc -> Word8Vector.vector

  (* `toDocument d` projects `d` to its current logical `Sgml.document`. *)
  val toDocument : doc -> Sgml.document

  (* `toSgml d` is an alias for `toDocument d`. *)
  val toSgml : doc -> Sgml.document

  (* `fromDocument doc` constructs a lossless CST document from a logical
     `Sgml.document`. *)
  val fromDocument : Sgml.document -> doc

  (* `diffStats d` computes preserved-vs-rewritten byte and node metrics for `d`. *)
  val diffStats : doc -> diff_stats

  (* `validate d` re-validates the rendered CST against its declaration & DTD. *)
  val validate : doc -> doc

  (* ---- Surgical minimal-diff updates ---- *)

  (* `setAttr (d, p, name, value)` updates or inserts attribute `name` on the
     element at `p`, preserving quote style, case, and sibling attributes. *)
  val setAttr : doc * SgmlPath.path * string * string -> doc

  (* `setAttrWith opts (d, p, name, value)` updates attribute `name` under `opts`. *)
  val setAttrWith : edit_options -> doc * SgmlPath.path * string * string -> doc

  (* `setBoolAttr (d, p, token, present)` toggles a minimized boolean attribute. *)
  val setBoolAttr : doc * SgmlPath.path * string * bool -> doc

  (* `removeAttr (d, p, name)` removes attribute `name` from the element at `p`. *)
  val removeAttr : doc * SgmlPath.path * string -> doc

  (* `setText (d, p, text)` replaces the direct text content of the element at `p`. *)
  val setText : doc * SgmlPath.path * string -> doc

  (* `appendChild (d, p, n)` appends child node `n` inside the element at `p`. *)
  val appendChild : doc * SgmlPath.path * Sgml.node -> doc

  (* `prependChild (d, p, n)` prepends child node `n` inside the element at `p`. *)
  val prependChild : doc * SgmlPath.path * Sgml.node -> doc

  (* `insertBefore (d, p, n)` inserts sibling `n` immediately before `p`. *)
  val insertBefore : doc * SgmlPath.path * Sgml.node -> doc

  (* `insertAfter (d, p, n)` inserts sibling `n` immediately after `p`. *)
  val insertAfter : doc * SgmlPath.path * Sgml.node -> doc

  (* `replaceNode (d, p, n)` replaces the node at `p` with `n`. *)
  val replaceNode : doc * SgmlPath.path * Sgml.node -> doc

  (* `deleteNode (d, p)` deletes the node at `p` cleanly. *)
  val deleteNode : doc * SgmlPath.path -> doc

  (* `renameElement (d, p, newGi)` renames the element at `p`, keeping tags valid. *)
  val renameElement : doc * SgmlPath.path * string -> doc

  (* ---- Prolog, comment, marked-section, and internal DTD subset edits ---- *)

  (* `setComment (d, idx, text)` updates the `idx`-th comment (0-based) in place. *)
  val setComment : doc * int * string -> doc

  (* `setPI (d, idx, data)` updates the `idx`-th processing instruction (0-based) in place. *)
  val setPI : doc * int * string -> doc

  (* `setMarkedSectionStatus (d, idx, status)` flips the status keyword of the
     `idx`-th marked section (0-based, e.g. `MsIgnore` <-> `MsInclude`) in place. *)
  val setMarkedSectionStatus : doc * int * SgmlStream.marked_section_status -> doc

  (* `setInternalEntity (d, name, value)` updates internal `<!ENTITY name "...">`
     in the internal DTD subset in place while preserving quotes & comments. *)
  val setInternalEntity : doc * string * string -> doc

  (* `addInternalEntity (d, name, value)` inserts `<!ENTITY name "...">` into the
     internal DTD subset (creating `[ ... ]` cleanly if absent). *)
  val addInternalEntity : doc * string * string -> doc

  (* `deleteInternalEntity (d, name)` removes `<!ENTITY name ...>` from the
     internal DTD subset. *)
  val deleteInternalEntity : doc * string -> doc

  (* ---- Atomic file persistence ---- *)

  (* `writeFile path d` atomically writes `toBytes d` to `path` via
     `FileIo.writeBytesAtomic`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path`, applies `f`, and atomically writes
     back only when modified, returning `diffStats`. *)
  val updateFile : SgmlConfig.config -> string -> (doc -> doc) -> diff_stats
end
