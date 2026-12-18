(* Pure functional Huet zipper over `IniDoc.doc`.

   Provides O(1) parent, child, and sibling navigation across root, sections,
   and entries together with local lossless CST edits without mutable pointers,
   mirroring `XmlCursor`, `YamlCursor`, `TomlCursor`, `JsonCursor`,
   `MarkdownCursor`, and `Asn1Cursor`.

   Area: Data formats *)
signature INI_CURSOR =
sig
  (* What syntactic node a cursor is currently focused on. Pure `eqtype`. *)
  datatype focus =
      FocusDoc
    | FocusSection of Ini.section_key
    | FocusEntry of {
        section : Ini.section_key,
        key : string,
        occurrence : int,
        value : string option
      }

  (* A pure cursor focused on the document, a section, or an entry in `IniDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the document root of `d`.

     Example: `IniCursor.currentFocus (IniCursor.fromDoc (IniDoc.parse "[a]\nk=1\n")) = IniCursor.FocusDoc` *)
  val fromDoc : IniDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentFocus c` describes the focused document, section, or entry. *)
  val currentFocus : cursor -> focus

  (* `currentSection c` returns `SOME s` when focused on section `s` or an entry in `s`. *)
  val currentSection : cursor -> Ini.section_key option

  (* `currentKey c` returns `SOME k` when focused on an entry with key `k`. *)
  val currentKey : cursor -> string option

  (* `currentValue c` returns `SOME v` when focused on a valued entry. *)
  val currentValue : cursor -> string option

  (* `path c` returns the concrete `IniPath.path` from root to `c`. *)
  val path : cursor -> IniPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up from entry -> section -> document, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downSection (c, s)` moves from document root to section `s`. *)
  val downSection : cursor * Ini.section_key -> cursor option

  (* `downKey (c, k)` moves from a section to the first occurrence of key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downKeyAt (c, k, idx)` moves from a section to occurrence `idx` of key `k`. *)
  val downKeyAt : cursor * string * int -> cursor option

  (* `firstChild c` moves to the first section (from doc) or first entry (from section). *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last section (from doc) or last entry (from section). *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling section or entry. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling section or entry. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` updates the focused entry's value to `v` in place,
     preserving delimiter, alignment, and inline comment. *)
  val replaceValue : string -> cursor -> cursor

  (* `modifyValue f c` applies `f` to the focused entry's string value. *)
  val modifyValue : (string -> string) -> cursor -> cursor

  (* `delete c` removes the focused entry or section and focuses on its parent
     (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterEntry (k, v) c` inserts `k = v` immediately after the focused entry. *)
  val insertAfterEntry : string * string -> cursor -> cursor

  (* `insertBeforeEntry (k, v) c` inserts `k = v` immediately before the focused entry. *)
  val insertBeforeEntry : string * string -> cursor -> cursor

  (* `commentOut c` comments out the focused entry in place. *)
  val commentOut : cursor -> cursor

  (* `setHeaderComment opt c` sets or removes the header comment above `c`. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or removes the inline comment on `c`. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `IniDoc.doc`. *)
  val toDoc : cursor -> IniDoc.doc
end
