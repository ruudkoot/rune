(* Pure functional Huet zipper over `CssDoc.doc` providing O(1) rule,
   at-rule block, and declaration navigation with local lossless CST edits.

   Area: XML and Web *)
signature CSS_CURSOR =
sig
  (* Immutable zipper focused on a stylesheet item or declaration inside `CssDoc.doc`. *)
  type cursor

  (* AST view of the node currently under focus. *)
  datatype focus_kind =
      FocusRule of CssSheet.style_rule
    | FocusDecl of CssSyntax.declaration
    | FocusAtBlock of CssSheet.sheet_item
    | FocusOther of CssSheet.sheet_item

  (* `fromDoc d` focuses on the first top-level rule in `d`, or `NONE` if empty. *)
  val fromDoc : CssDoc.doc -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `CssDoc.doc`. *)
  val toDoc : cursor -> CssDoc.doc

  (* `current c` returns the AST view of the focused rule, at-block, or declaration. *)
  val current : cursor -> focus_kind

  (* `rawText c` returns the current CSS source text of the focused item or declaration. *)
  val rawText : cursor -> string

  (* `parent c` moves focus up to the enclosing rule or at-block, or `NONE` at top level. *)
  val parent : cursor -> cursor option

  (* `root c` moves focus to the first enclosing top-level rule. *)
  val root : cursor -> cursor

  (* `firstChild c` descends into the first nested rule (of `@media`/`@supports`)
     or first declaration (of a style rule), or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` descends into the last nested rule or declaration, or `NONE`. *)
  val lastChild : cursor -> cursor option

  (* `downIndex (c, i)` descends into 0-based (or negative from-end) child `i`, or `NONE`. *)
  val downIndex : cursor * int -> cursor option

  (* `nextSibling c` moves focus in O(1) to the next sibling rule or declaration. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves focus in O(1) to the previous sibling rule or declaration. *)
  val prevSibling : cursor -> cursor option

  (* `replaceDeclaration (prop, valueText, important) c` replaces the focused declaration
     losslessly while keeping untouched sibling declarations verbatim.

     Raises: `CssPos.CssError` if `c` is not focused on a declaration. *)
  val replaceDeclaration : string * string * bool -> cursor -> cursor

  (* `insertDeclarationAfter d c` inserts declaration `d` immediately after the
     focused declaration while keeping focus on the original declaration.

     Raises: `CssPos.CssError` if `c` is not focused on a declaration. *)
  val insertDeclarationAfter : CssSyntax.declaration -> cursor -> cursor

  (* `appendDeclaration d c` appends declaration `d` to the focused style rule.

     Raises: `CssPos.CssError` if `c` is not focused on a style rule. *)
  val appendDeclaration : CssSyntax.declaration -> cursor -> cursor

  (* `delete c` removes the focused item or declaration, returning focus on its
     parent container (or a sibling / `NONE` if the document becomes empty). *)
  val delete : cursor -> cursor option
end
