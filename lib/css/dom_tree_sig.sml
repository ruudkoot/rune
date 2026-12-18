(* DOM tree adapter signature parameterizing `CssSelectFn` and `CssCascadeFn`
   over both XML and HTML documents,
   eliminating 310 LOC of duplicated selector matching in `lib/html` and
   enabling full CSS Level 4 cascading on HTML documents (`lib/css`).

   Area: XML and Web *)
signature DOM_TREE =
sig
  (* An immutable DOM document (XML or HTML). *)
  type document

  (* A positioned element cursor within a document. *)
  type elem_cursor

  (* Whether element tag names and attribute names match ASCII case-insensitively (HTML = `true`, XML = `false`). *)
  val asciiCaseInsensitiveNames : bool

  (* `rootElement doc` returns the document element cursor, or `NONE`. *)
  val rootElement : document -> elem_cursor option

  (* `parent c` returns the parent element cursor of `c`, or `NONE` at the root element. *)
  val parent : elem_cursor -> elem_cursor option

  (* `prevElementSibling c` returns the immediately preceding element sibling of `c`, or `NONE`. *)
  val prevElementSibling : elem_cursor -> elem_cursor option

  (* `nextElementSibling c` returns the immediately following element sibling of `c`, or `NONE`. *)
  val nextElementSibling : elem_cursor -> elem_cursor option

  (* `childElements c` returns all direct child element cursors of `c` in document order. *)
  val childElements : elem_cursor -> elem_cursor list

  (* `localName c` returns the element's local name. *)
  val localName : elem_cursor -> string

  (* `namespaceUri c` returns the element's namespace URI, or `NONE`. *)
  val namespaceUri : elem_cursor -> string option

  (* `attributes c` returns `(namespaceUri, localName, value)` triples on `c`. *)
  val attributes : elem_cursor -> (string option * string * string) list

  (* `isEmptyElement c` is `true` iff `c` contains no child elements or non-empty text nodes (CSS `:empty`). *)
  val isEmptyElement : elem_cursor -> bool

  (* `langOf c` returns the effective BCP 47 language tag of `c` (`xml:lang` / `lang` inherited from ancestors), or `NONE`. *)
  val langOf : elem_cursor -> string option

  (* `inlineStyle c` returns the element's `style` attribute value, if any. *)
  val inlineStyle : elem_cursor -> string option

  (* `embeddedStyleTexts doc` returns the text contents of embedded `<style>` elements in document order. *)
  val embeddedStyleTexts : document -> string list
end
