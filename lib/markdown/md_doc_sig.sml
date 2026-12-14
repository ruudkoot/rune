(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
   of CommonMark, GFM, and YAML/TOML-frontmatter Markdown files.

   Untouched blocks, sections, prose wrapping, heading/bullet/fence styles,
   HTML comments, blank lines, line endings, and frontmatter comments re-emit
   byte-for-byte verbatim (`MdDoc.toString (MdDoc.parse s) = s`).

   Area: Markdown *)
signature MD_DOC =
sig
  (* An immutable lossless CST for a Markdown document. *)
  type doc

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenBlocks : int,
    insertedBlocks : int,
    deletedBlocks : int,
    frontmatterTouched : bool
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `MdConfig.full`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `MdPos.MdError` on UTF-8, frontmatter, or resource limit errors.

     Example: `let val s = "# Hi\n\nKeep *exact* formatting.\n" in MdDoc.toString (MdDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST from `s` under `cfg`. *)
  val parseWith : MdConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`. *)
  val parseBytes : MdConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : MdConfig.config -> string -> doc

  (* `fromAst opts d` constructs a fresh `doc` formatted according to `opts`. *)
  val fromAst : MdConfig.emit_config -> MdAst.document -> doc

  (* ---- Projection & inspection ---- *)

  (* `toAst d` parses/projects `d` into a full `MdAst.document`. *)
  val toAst : doc -> MdAst.document

  (* `frontmatter d` returns the raw frontmatter record of `d`, if present. *)
  val frontmatter : doc -> MdAst.frontmatter option

  (* `yamlFrontmatter d` parses `d`'s YAML frontmatter into a `Yaml.value`, or `NONE`. *)
  val yamlFrontmatter : doc -> Yaml.value option

  (* `tomlFrontmatter d` parses `d`'s TOML frontmatter into a `Toml.value`, or `NONE`. *)
  val tomlFrontmatter : doc -> Toml.value option

  (* `jsonFrontmatter d` parses `d`'s JSON frontmatter into a `Json.value`, or `NONE`. *)
  val jsonFrontmatter : doc -> Json.value option

  (* `blockCount d` returns the number of top-level blocks in `d`. *)
  val blockCount : doc -> int

  (* `blockAt (d, idx)` returns top-level block `idx` (0-based), or `NONE`. *)
  val blockAt : doc * int -> MdAst.block option

  (* `toc d` extracts deduplicated TOC entries from `d`. *)
  val toc : doc -> MdAst.toc_entry list

  (* ---- Lossless frontmatter edits (direct YamlDoc & TomlDoc bridges) ---- *)

  (* `updateYamlFrontmatter (d, f)` applies lossless `YamlDoc` edit `f` to `d`'s
     `---` YAML frontmatter, preserving frontmatter comments and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks YAML frontmatter. *)
  val updateYamlFrontmatter : doc * (YamlDoc.doc -> YamlDoc.doc) -> doc

  (* `updateTomlFrontmatter (d, f)` applies lossless `TomlDoc` edit `f` to `d`'s
     `+++` TOML frontmatter, preserving frontmatter comments and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks TOML frontmatter. *)
  val updateTomlFrontmatter : doc * (TomlDoc.doc -> TomlDoc.doc) -> doc

  (* `setFrontmatter (d, fm)` replaces or inserts typed frontmatter `fm` at top. *)
  val setFrontmatter : doc * MdAst.frontmatter -> doc

  (* `deleteFrontmatter d` removes frontmatter from `d`, keeping body verbatim. *)
  val deleteFrontmatter : doc -> doc

  (* ---- Surgical block & heading-section updates ---- *)

  (* `setBlock (d, idx, b)` replaces top-level block `idx` with `b`. *)
  val setBlock : doc * int * MdAst.block -> doc

  (* `insertBlockBefore (d, idx, b)` inserts `b` before top-level block `idx`. *)
  val insertBlockBefore : doc * int * MdAst.block -> doc

  (* `insertBlockAfter (d, idx, b)` inserts `b` after top-level block `idx`. *)
  val insertBlockAfter : doc * int * MdAst.block -> doc

  (* `appendBlock (d, b)` appends `b` at the end of `d`. *)
  val appendBlock : doc * MdAst.block -> doc

  (* `deleteBlock (d, idx)` deletes top-level block `idx`. *)
  val deleteBlock : doc * int -> doc

  (* `setSection (d, p, bodyBlocks)` replaces the body blocks under section `p`
     while keeping its heading and all sibling sections verbatim. *)
  val setSection : doc * MdPath.path * MdAst.block list -> doc

  (* `appendToSection (d, p, b)` appends `b` to the end of section `p`. *)
  val appendToSection : doc * MdPath.path * MdAst.block -> doc

  (* `insertSectionAfter (d, p, heading, body)` inserts a new section directly
     after section `p`. *)
  val insertSectionAfter : doc * MdPath.path * MdAst.block * MdAst.block list -> doc

  (* `deleteSection (d, p)` deletes section `p` and all its nested subsections. *)
  val deleteSection : doc * MdPath.path -> doc

  (* `renameHeading (d, p, newTitle)` renames section `p`'s heading text in place,
     preserving its heading level and ATX/Setext presentation style. *)
  val renameHeading : doc * MdPath.path * MdAst.inline list -> doc

  (* ---- Task list, table, link & TOC surgical helpers ---- *)

  (* `setTaskChecked (d, taskIdx, checked)` toggles the `taskIdx`-th GFM task
     checkbox (`[ ]` <-> `[x]`) in place with a 1-byte minimal diff. *)
  val setTaskChecked : doc * int * bool -> doc

  (* `setTableCell (d, tableBlockIdx, rowIdx, colIdx, cell)` updates one cell of
     the GFM table at `tableBlockIdx` (`rowIdx = ~1` targets header). *)
  val setTableCell : doc * int * int * int * MdAst.inline list -> doc

  (* `appendTableRow (d, tableBlockIdx, row)` appends a formatted row to the
     GFM table at `tableBlockIdx`. *)
  val appendTableRow : doc * int * MdAst.inline list list -> doc

  (* `deleteTableRow (d, tableBlockIdx, rowIdx)` deletes body row `rowIdx` from
     the GFM table at `tableBlockIdx`. *)
  val deleteTableRow : doc * int * int -> doc

  (* `setLinkDef (d, label, destination, title)` updates an existing `[label]:`
     definition in place or appends a new one at the link-definition footer. *)
  val setLinkDef : doc * string * string * string option -> doc

  (* `deleteLinkDef (d, label)` deletes the `[label]:` link reference definition. *)
  val deleteLinkDef : doc * string -> doc

  (* `rewriteLinks (d, f)` rewrites link destinations across `d` via `f`,
     leaving blocks without changed links byte-for-byte untouched. *)
  val rewriteLinks : doc * (string -> string) -> doc

  (* `rewriteImages (d, f)` rewrites image sources across `d` via `f`,
     leaving blocks without changed images byte-for-byte untouched. *)
  val rewriteImages : doc * (string -> string) -> doc

  (* `updateToc (d, maxLevel)` replaces content between `<!-- TOC -->` and
     `<!-- /TOC -->` markers with an updated nested heading list up to `maxLevel`. *)
  val updateToc : doc * int -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 Markdown, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if present). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and block counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `d` to `path` via sibling temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : MdConfig.config -> string -> (doc -> doc) -> diff_stats
end
