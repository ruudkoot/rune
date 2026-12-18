(* Pure functional Huet zipper over `JsonDoc.doc`.

   Provides O(1) parent, child, and sibling navigation together with local
   lossless CST edits without mutable pointers, mirroring `XmlCursor`,
   `YamlCursor`, `TomlCursor`, and `MdCursor`.

   Area: Data formats *)
signature JSON_CURSOR =
sig
  (* A pure cursor focused on a value inside a `JsonDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root value of `d`. *)
  val fromDoc : JsonDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentValue c` returns the `Json.value` focused by `c`. *)
  val currentValue : cursor -> Json.value

  (* `currentKey c` returns `SOME k` when focused on an object member's value. *)
  val currentKey : cursor -> string option

  (* `currentIndex c` returns `SOME i` when focused on element `i` of an array. *)
  val currentIndex : cursor -> int option

  (* `pointer c` returns the RFC 6901 `JsonPointer.pointer` from root to `c`. *)
  val pointer : cursor -> JsonPointer.pointer

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing object or array, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downKey (c, k)` moves from an object to the value bound to key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downIndex (c, i)` moves from an array to element `i` (0-based). *)
  val downIndex : cursor * int -> cursor option

  (* `firstChild c` moves to the first array element or object member value. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last array element or object member value. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling item or member. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling item or member. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` replaces the focused value with `v`, preserving
     surrounding formatting and inline comments. *)
  val replaceValue : Json.value -> cursor -> cursor

  (* `modifyValue f c` applies `f` to the focused `Json.value`. *)
  val modifyValue : (Json.value -> Json.value) -> cursor -> cursor

  (* `delete c` removes the focused member or element and returns a cursor
     focused on its parent (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterArray v c` inserts `v` immediately after the focused array
     element while keeping focus on the original element. *)
  val insertAfterArray : Json.value -> cursor -> cursor

  (* `insertAfterKey (k, v) c` inserts `(k, v)` immediately after the focused
     object member while keeping focus on the original member. *)
  val insertAfterKey : string * Json.value -> cursor -> cursor

  (* `setHeaderComment opt c` sets or clears the header comment of the focused node. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or clears the inline comment of the focused node. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `JsonDoc.doc`. *)
  val toDoc : cursor -> JsonDoc.doc
end
