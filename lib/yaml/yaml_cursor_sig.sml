(* Pure functional Huet zipper over `YamlDoc.doc` and `YamlDoc.stream`.

   Provides O(1) parent, child, and sibling navigation together with local
   lossless CST edits without mutable pointers, mirroring `XmlCursor`.

   Area: Data formats *)
signature YAML_CURSOR =
sig
  (* A pure cursor focused on a CST node inside a `YamlDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root node of `d`. *)
  val fromDoc : YamlDoc.doc -> cursor

  (* `fromStream (strm, docIdx)` focuses on the root node of document `docIdx`
     inside multi-document `strm`. *)
  val fromStream : YamlDoc.stream * int -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentNode c` returns the `YamlNode.node` focused by `c`. *)
  val currentNode : cursor -> YamlNode.node

  (* `currentValue cfg c` resolves the focused node into a `Yaml.value`. *)
  val currentValue : YamlConfig.config -> cursor -> Yaml.value

  (* `currentKey c` returns `SOME k` when focused on a mapping entry's value. *)
  val currentKey : cursor -> Yaml.value option

  (* `currentIndex c` returns `SOME i` when focused on element `i` of a sequence. *)
  val currentIndex : cursor -> int option

  (* `path c` returns the concrete `YamlPath.path` from the document root to `c`. *)
  val path : cursor -> YamlPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing sequence or mapping, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downKey (c, k)` moves from a mapping to the value bound to string key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downValueKey (c, k)` moves from a mapping to the value bound to YAML key `k`. *)
  val downValueKey : cursor * Yaml.value -> cursor option

  (* `downIndex (c, i)` moves from a sequence to element `i` (0-based). *)
  val downIndex : cursor * int -> cursor option

  (* `firstChild c` moves to the first sequence element or first mapping value. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last sequence element or last mapping value. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling item or entry. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling item or entry. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` replaces the focused node with `v`, preserving surrounding
     indentation and the focused line's inline comment. *)
  val replaceValue : Yaml.value -> cursor -> cursor

  (* `replaceNode n c` replaces the focused node with styled `YamlNode.node` `n`. *)
  val replaceNode : YamlNode.node -> cursor -> cursor

  (* `modifyValue cfg f c` applies `f` to the focused resolved value. *)
  val modifyValue : YamlConfig.config -> (Yaml.value -> Yaml.value) -> cursor -> cursor

  (* `delete c` removes the focused sequence item or mapping entry and returns
     a cursor focused on its parent (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterSeq v c` inserts `v` immediately after the focused sequence item. *)
  val insertAfterSeq : Yaml.value -> cursor -> cursor

  (* `insertAfterMap (k, v) c` inserts `(k, v)` immediately after the focused
     mapping entry. *)
  val insertAfterMap : string * Yaml.value -> cursor -> cursor

  (* `setHeaderComment opt c` sets or clears the header comment of the focused node. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or clears the inline comment of the focused node. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `YamlDoc.doc`. *)
  val toDoc : cursor -> YamlDoc.doc

  (* `toStream c` zips `c` back into its parent `YamlDoc.stream` when created via
     `fromStream`, or wraps `toDoc c` as a 1-document stream. *)
  val toStream : cursor -> YamlDoc.stream
end
