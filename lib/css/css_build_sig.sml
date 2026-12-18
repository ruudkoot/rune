(* Fluent CSS builder combinators constructing `CssSyntax.declaration`,
   `CssSelect.selector_list`, and structured `CssSheet.t` stylesheets.

   Area: XML and Web *)
signature CSS_BUILD =
sig
  (* `sel s` parses selector list `s`.

     Raises: `CssPos.CssError` (`Selector`) if `s` is invalid.

     Example: `CssSelect.toString (CssBuild.sel "a > b.c") = "a > b.c"` *)
  val sel : string -> CssSelect.selector_list

  (* `decl (name, value)` constructs a CSS declaration `name: value`.

     Example: `#name (CssBuild.decl ("color", "red")) = "color"` *)
  val decl : string * string -> CssSyntax.declaration

  (* `importantDecl (name, value)` constructs an `!important` CSS declaration. *)
  val importantDecl : string * string -> CssSyntax.declaration

  (* `customProp (name, value)` constructs a `--*` custom property declaration. *)
  val customProp : string * string -> CssSyntax.declaration

  (* `decls pairs` constructs a list of declarations from `(name, value)` pairs. *)
  val decls : (string * string) list -> CssSyntax.declaration list

  (* `rule (selector, ds)` builds a qualified `CssSheet.StyleRule` from `selector` and `ds`.

     Raises: `CssPos.CssError` (`Selector`) if `selector` is invalid. *)
  val rule : string * CssSyntax.declaration list -> CssSheet.sheet_item

  (* `ruleWith (sels, ds)` builds a qualified `CssSheet.StyleRule` from parsed `sels`. *)
  val ruleWith : CssSelect.selector_list * CssSyntax.declaration list -> CssSheet.sheet_item

  (* `rules pairs` constructs a `CssSheet.t` from `(selector, declarationPairs)` entries.

     Raises: `CssPos.CssError` (`Selector`) if any selector is invalid. *)
  val rules : (string * (string * string) list) list -> CssSheet.t

  (* `media (queryStr, items)` wraps `items` in a `@media` rule. *)
  val media : string * CssSheet.sheet_item list -> CssSheet.sheet_item

  (* `supports (condStr, items)` wraps `items` in a `@supports` rule. *)
  val supports : string * CssSheet.sheet_item list -> CssSheet.sheet_item

  (* `namespace (prefixOpt, uri)` constructs a `@namespace` rule. *)
  val namespace : string option * string -> CssSheet.sheet_item

  (* `importRule (uri, mediaOpt)` constructs an `@import` rule. *)
  val importRule : string * string option -> CssSheet.sheet_item

  (* `fontFace ds` constructs a `@font-face` rule extracting standard descriptors. *)
  val fontFace : CssSyntax.declaration list -> CssSheet.sheet_item

  (* `keyframes (name, stopsList)` constructs a `@keyframes` rule. *)
  val keyframes : string * (string list * CssSyntax.declaration list) list -> CssSheet.sheet_item

  (* `sheet items` wraps a list of `CssSheet.sheet_item` values as a `CssSheet.t`. *)
  val sheet : CssSheet.sheet_item list -> CssSheet.t
end
