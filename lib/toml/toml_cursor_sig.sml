(* Pure functional Huet zipper over `TomlDoc.doc`.

   Provides O(1) parent, child, and sibling navigation together with local
   lossless CST edits without mutable pointers, mirroring `XmlCursor` and
   `YamlCursor`.

   Area: Data formats *)
signature TOML_CURSOR =
sig
  (* A pure cursor focused on a table, array, or leaf value inside a `TomlDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root table of `d`. *)
  val fromDoc : TomlDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentValue c` returns the resolved `Toml.value` focused by `c`. *)
  val currentValue : cursor -> Toml.value

  (* `currentKey c` returns `SOME k` when focused on a table entry's value. *)
  val currentKey : cursor -> string option

  (* `currentIndex c` returns `SOME i` when focused on element `i` of an array. *)
  val currentIndex : cursor -> int option

  (* `path c` returns the concrete `TomlPath.path` from the document root to `c`. *)
  val path : cursor -> TomlPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing table or array, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root table. *)
  val root : cursor -> cursor

  (* `downKey (c, k)` moves from a table to the value bound to key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downIndex (c, i)` moves from an array to element `i` (0-based). *)
  val downIndex : cursor * int -> cursor option

  (* `firstChild c` moves to the first array element or first table entry. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last array element or last table entry. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling entry or item. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling entry or item. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` replaces the focused value with `v`, preserving
     surrounding formatting and inline comment. *)
  val replaceValue : Toml.value -> cursor -> cursor

  (* `modifyValue f c` applies `f` to the focused `Toml.value`. *)
  val modifyValue : (Toml.value -> Toml.value) -> cursor -> cursor

  (* `delete c` removes the focused entry or element and returns a cursor
     focused on its parent (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterArray v c` inserts `v` immediately after the focused array item. *)
  val insertAfterArray : Toml.value -> cursor -> cursor

  (* `insertAfterKey (k, v) c` inserts `(k, v)` immediately after the focused
     table entry. *)
  val insertAfterKey : string * Toml.value -> cursor -> cursor

  (* `setHeaderComment opt c` sets or clears the header comment of the focused item. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or clears the inline comment of the focused item. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `TomlDoc.doc`. *)
  val toDoc : cursor -> TomlDoc.doc
end
