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

  (* Exact byte-preservation statistics comparing rendered output to input. *)
  type diff_stats = {
    originalBytes : int,
    updatedBytes : int,
    preservedBytes : int,
    changedSpans : int
  }

  (* ---- Lossless parsing & verbatim serialization ---- *)

  (* `parse s` parses UTF-8 SGML `s` into a lossless CST with `SgmlConfig.default`.

     Example: `let val s = "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><!-- keep --><a>hi</a>" in SgmlDoc.toString (SgmlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses UTF-8 SGML `s` into a lossless CST under `cfg`. *)
  val parseWith : SgmlConfig.config -> string -> doc

  (* `parseBytes cfg bv` parses raw bytes `bv`, recording BOM & encoding. *)
  val parseBytes : SgmlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses `path` into a lossless CST. *)
  val parseFile : SgmlConfig.config -> string -> doc

  (* `toString d` renders `d` as UTF-8, copying every untouched byte verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` in its preserved `Encoding.scheme` and BOM. *)
  val toBytes : doc -> Word8Vector.vector

  (* `toSgml d` projects `d` to its current logical `Sgml.document`. *)
  val toSgml : doc -> Sgml.document

  (* `diffStats d` computes preserved-vs-changed byte metrics for `d`. *)
  val diffStats : doc -> diff_stats

  (* `validate d` re-validates the rendered CST against its declaration & DTD. *)
  val validate : doc -> doc

  (* ---- Surgical minimal-diff updates ---- *)

  (* `setAttr p name value d` updates or inserts attribute `name` on the
     element at `p`, preserving quote style, case, and sibling attributes. *)
  val setAttr : SgmlPath.path -> string -> string -> doc -> doc

  (* `setAttrWith opts p name value d` updates attribute `name` under `opts`. *)
  val setAttrWith : edit_options -> SgmlPath.path -> string -> string -> doc -> doc

  (* `setBoolAttr p token present d` toggles a minimized boolean attribute. *)
  val setBoolAttr : SgmlPath.path -> string -> bool -> doc -> doc

  (* `removeAttr p name d` removes attribute `name` from the element at `p`. *)
  val removeAttr : SgmlPath.path -> string -> doc -> doc

  (* `setText p text d` replaces the direct text content of the element at `p`. *)
  val setText : SgmlPath.path -> string -> doc -> doc

  (* `appendChild p n d` appends child node `n` inside the element at `p`. *)
  val appendChild : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `prependChild p n d` prepends child node `n` inside the element at `p`. *)
  val prependChild : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `insertBefore p n d` inserts sibling `n` immediately before `p`. *)
  val insertBefore : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `insertAfter p n d` inserts sibling `n` immediately after `p`. *)
  val insertAfter : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `replaceNode p n d` replaces the node at `p` with `n`. *)
  val replaceNode : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `deleteNode p d` deletes the node at `p` cleanly. *)
  val deleteNode : SgmlPath.path -> doc -> doc

  (* `renameElement p newGi d` renames the element at `p`, keeping tags valid. *)
  val renameElement : SgmlPath.path -> string -> doc -> doc

  (* ---- Prolog, comment, marked-section, and internal DTD subset edits ---- *)

  (* `setComment idx text d` updates the `idx`-th comment (0-based) in place. *)
  val setComment : int -> string -> doc -> doc

  (* `setPI idx data d` updates the `idx`-th processing instruction (0-based) in place. *)
  val setPI : int -> string -> doc -> doc

  (* `setMarkedSectionStatus idx status d` flips the status keyword of the
     `idx`-th marked section (0-based, e.g. `MsIgnore` <-> `MsInclude`) in place. *)
  val setMarkedSectionStatus : int -> SgmlStream.marked_section_status -> doc -> doc

  (* `setInternalEntity name value d` updates internal `<!ENTITY name "...">`
     in the internal DTD subset in place while preserving quotes & comments. *)
  val setInternalEntity : string -> string -> doc -> doc

  (* `addInternalEntity name value d` inserts `<!ENTITY name "...">` into the
     internal DTD subset (creating `[ ... ]` cleanly if absent). *)
  val addInternalEntity : string -> string -> doc -> doc

  (* `deleteInternalEntity name d` removes `<!ENTITY name ...>` from the
     internal DTD subset. *)
  val deleteInternalEntity : string -> doc -> doc

  (* ---- Atomic POSIX persistence ---- *)

  (* `writeFile path d` atomically writes `toBytes d` to `path` via sibling
     temp file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path`, applies `f`, and atomically writes
     back only when modified, returning `diffStats`. *)
  val updateFile : SgmlConfig.config -> string -> (doc -> doc) -> diff_stats
end
