(* Pure functional Huet zipper over `MdDoc.doc`.

   Provides O(1) parent, child, and sibling navigation across top-level blocks
   and nested heading sections together with local lossless CST edits, mirroring
   `XmlCursor`, `YamlCursor`, and `TomlCursor`.

   Area: Text and terminals *)
signature MD_CURSOR =
sig
  (* A pure cursor focused on the document root, a heading section, or a block. *)
  type cursor

  (* `fromDoc d` focuses on the document root of `d`. *)
  val fromDoc : MdDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentBlock c` returns `SOME b` when focused on a block or section heading. *)
  val currentBlock : cursor -> MdAst.block option

  (* `currentIndex c` returns `SOME i` when focused on top-level block `i`. *)
  val currentIndex : cursor -> int option

  (* `path c` returns the concrete `MdPath.path` from root to `c`. *)
  val path : cursor -> MdPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing section or root, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downSection (c, headingOrSlug)` moves to child section matching `headingOrSlug`. *)
  val downSection : cursor * string -> cursor option

  (* `downBlock (c, i)` moves to the `i`-th block in the current scope. *)
  val downBlock : cursor * int -> cursor option

  (* `firstChild c` moves to the first child block in the current scope. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last child block in the current scope. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the next sibling block in the current scope. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the previous sibling block in the current scope. *)
  val prevSibling : cursor -> cursor option

  (* `children c` returns cursors for all direct blocks in the current scope. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceBlock b c` replaces the focused block with `b` in place. *)
  val replaceBlock : MdAst.block -> cursor -> cursor

  (* `insertAfter b c` inserts `b` immediately after the focused block. *)
  val insertAfter : MdAst.block -> cursor -> cursor

  (* `insertBefore b c` inserts `b` immediately before the focused block. *)
  val insertBefore : MdAst.block -> cursor -> cursor

  (* `delete c` removes the focused block and focuses on its parent (or `NONE` at root). *)
  val delete : cursor -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `MdDoc.doc`. *)
  val toDoc : cursor -> MdDoc.doc
end
