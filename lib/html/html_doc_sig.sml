(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of HTML documents (`HtmlDoc.toString (HtmlDoc.parse s) = s` on zero
   edits).

   Untouched elements, attributes, quote styles (`"` vs `'`), unquoted
   attributes, minimized boolean attributes, character references, comments,
   processing instructions, DOCTYPE declarations, whitespace, indentation, and
   CRLF/LF line endings are preserved verbatim across surgical updates.

   Area: XML and Web *)
signature HTML_DOC =
sig
  (* Immutable lossless HTML Concrete Syntax Tree. *)
  type doc

  (* 0-based child-element index path from the governing root element (`[]` is
     the document's primary element). *)
  type path = int list

  (* Uniform diff summary reporting preserved-vs-rewritten bytes and node counts. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless HTML CST from `s` under `HtmlConfig.default`.

     Satisfies `toString (parse s) = s` verbatim on zero edits.

     Example: `let val s = "<!DOCTYPE html>\n<div id=\"x\" disabled>\n  <!-- keep -->\n  <p class='hi'>hello</p>\n</div>\n" in HtmlDoc.toString (HtmlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless HTML CST under `cfg`.

     Raises: `HtmlPos.HtmlError` when strict errors or resource limits are
     exceeded. *)
  val parseWith : HtmlConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless HTML CST from raw `bytes`,
     preserving original bytes on zero-edit `toBytes`. *)
  val parseBytes : HtmlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless HTML CST from `path` via
     `FileIo`, honoring `maxInputBytes`. *)
  val parseFile : HtmlConfig.config -> string -> doc

  (* `fromDocument wcfg doc` constructs a fresh `doc` formatted via
     `Html.write wcfg doc`. *)
  val fromDocument : Html.write_config -> Html.document -> doc

  (* ---- Projection, queries & rendering ---- *)

  (* `toDocument d` projects `d` to its current logical `Html.document`. *)
  val toDocument : doc -> Html.document

  (* `toString d` renders `d` as UTF-8 text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as raw bytes (preserving original bytes when
     parsed from bytes and unedited, otherwise encoding via `#encoding`). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and node counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `findById (d, id)` returns the element path of the first element in `d`
     carrying an `id` attribute equal to `id`, or `NONE`. *)
  val findById : doc * string -> path option

  (* `findElements (d, tag)` returns paths of all elements in `d` matching
     `tag` ASCII case-insensitively in document order. *)
  val findElements : doc * string -> path list

  (* ---- Surgical minimal-diff edits ---- *)

  (* `setAttr (d, p, name, value)` sets or updates attribute `name` on element `p`.

     Preserves quote style when updating and keeps all other attributes and
     elements verbatim.

     Raises: `HtmlPos.HtmlError` (`Serialization`) if `p` is invalid or `name`
     is empty. *)
  val setAttr : doc * path * string * string -> doc

  (* `removeAttr (d, p, name)` removes attribute `name` from the element at `p`.

     Raises: `HtmlPos.HtmlError` (`Serialization`) if `p` is invalid. *)
  val removeAttr : doc * path * string -> doc

  (* `setText (d, p, text)` replaces the content inside element `p` with
     escaped text `text` (raw text for raw-text elements).

     Raises: `HtmlPos.HtmlError` (`Serialization`) if `p` is invalid or `p`
     names a void element. *)
  val setText : doc * path * string -> doc

  (* `appendChild (d, p, node)` appends `node` as the last child of element `p`.

     Raises: `HtmlPos.HtmlError` (`Serialization`) if `p` is invalid or `p`
     names a void element. *)
  val appendChild : doc * path * Html.node -> doc

  (* `prependChild (d, p, node)` prepends `node` as the first child of element `p`.

     Raises: `HtmlPos.HtmlError` (`Serialization`) if `p` is invalid or `p`
     names a void element. *)
  val prependChild : doc * path * Html.node -> doc

  (* `insertBefore (d, p, node)` inserts `node` immediately before element `p`.

     Raises: `HtmlPos.HtmlError` (`Serialization`) at root path `[]` or if `p`
     is invalid. *)
  val insertBefore : doc * path * Html.node -> doc

  (* `insertAfter (d, p, node)` inserts `node` immediately after element `p`.

     Raises: `HtmlPos.HtmlError` (`Serialization`) at root path `[]` or if `p`
     is invalid. *)
  val insertAfter : doc * path * Html.node -> doc

  (* `replaceNode (d, p, node)` replaces the element at `p` with `node`.

     Raises: `HtmlPos.HtmlError` (`Serialization`) if `p = []` and `node` is
     not an `Html.Element`, or if `p` is invalid. *)
  val replaceNode : doc * path * Html.node -> doc

  (* `deleteNode (d, p)` removes the element at `p` cleanly.

     Raises: `HtmlPos.HtmlError` (`Serialization`) at root path `[]` or if `p`
     is invalid. *)
  val deleteNode : doc * path -> doc

  (* ---- Atomic file persistence ---- *)

  (* `writeFile path d` atomically writes `toBytes d` to `path` via
     `FileIo.writeBytesAtomic`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only when modified, returning `diffStats`. *)
  val updateFile : HtmlConfig.config -> string -> (doc -> doc) -> diff_stats
end
