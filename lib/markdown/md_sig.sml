(* High-level CommonMark 0.31.2, GFM 0.29, and extension parser, context-safe
   Markdown serializer, HTML & CommonMark XML renderers, and JSON/Pretty bridges.

   Area: Markdown *)
signature MD =
sig
  (* Semantic syntax roles for `lib/pretty`-annotated terminal rendering. *)
  datatype role =
      Head of int
    | Mono
    | Italic
    | Bold
    | Strike
    | Anchor of string
    | Quoted
    | AlertRole of MdAst.alert_kind
    | Marker
    | TaskChecked
    | TaskUnchecked
    | Ruler
    | MathRole
    | FrontmatterRole

  (* ---- Parsing ---- *)

  (* `parse s` parses `s` under `MdConfig.default` (GFM 0.29).

     Raises: `MdPos.MdError` on frontmatter, UTF-8, or resource limit errors.

     Example: `Md.toHtml (Md.parse "~~gone~~") = "<p><del>gone</del></p>\n"` *)
  val parse : string -> MdAst.document

  (* `parseWith cfg s` parses `s` under explicit configuration `cfg`. *)
  val parseWith : MdConfig.config -> string -> MdAst.document

  (* `parseBytes cfg bytes` parses UTF-8 `bytes` under `cfg`. *)
  val parseBytes : MdConfig.config -> Word8Vector.vector -> MdAst.document

  (* `parseFile cfg path` reads and parses Markdown file `path` under `cfg`. *)
  val parseFile : MdConfig.config -> string -> MdAst.document

  (* ---- Context-safe Markdown serialization & atomic file writing ---- *)

  (* `encode doc` serializes `doc` as valid GFM/CommonMark under `defaultEmit`.

     Example: `Md.toHtml (Md.parse (Md.encode (Md.parse "# Hi\n\n*a* **b**\n"))) = "<h1>Hi</h1>\n<p><em>a</em> <strong>b</strong></p>\n"` *)
  val encode : MdAst.document -> string

  (* `encodeWith opts doc` serializes `doc` using explicit `opts`. *)
  val encodeWith : MdConfig.emit_config -> MdAst.document -> string

  (* `writeFile opts path doc` atomically writes `doc` to `path` via sibling
     temp file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : MdConfig.emit_config -> string -> MdAst.document -> unit

  (* ---- HTML, CommonMark XML, JSON & Pretty rendering ---- *)

  (* `toHtml doc` renders `doc` as HTML using `MdConfig.gfmHtml`. *)
  val toHtml : MdAst.document -> string

  (* `toHtmlWith opts doc` renders `doc` as HTML under explicit `opts`. *)
  val toHtmlWith : MdConfig.html_config -> MdAst.document -> string

  (* `toHtmlWithMath (opts, renderMath) doc` renders `doc` as HTML using a custom
     callback for inline and display math spans.

     Calls `renderMath {display = false, tex}` for inline math and
     `renderMath {display = true, tex}` for display math blocks (for example,
     rendering LaTeX into inline W3C MathML `<math>`). *)
  val toHtmlWithMath : MdConfig.html_config * ({display : bool, tex : string} -> string) -> MdAst.document -> string

  (* `toCommonMarkXml doc` renders `doc` in official CommonMark XML DTD format
     (`http://commonmark.org/xml/1.0`, matching `cmark --to xml`). *)
  val toCommonMarkXml : MdAst.document -> string

  (* `toJson doc` exports `doc` as a structured `Json.value` AST. *)
  val toJson : MdAst.document -> Json.value

  (* `toDoc doc` builds a syntax-annotated `Pretty.doc` for terminal display. *)
  val toDoc : MdAst.document -> role Pretty.doc

  (* `toText width doc` renders `doc` as wrapped plain text at column `width`. *)
  val toText : int -> MdAst.document -> string
end
