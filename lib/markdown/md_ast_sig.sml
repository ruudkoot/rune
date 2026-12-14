(* Full span-annotated CommonMark 0.31.2, GFM 0.29, and extension AST with
   first-class `lib/yaml`, `lib/toml`, and `lib/json` frontmatter, extractors,
   walkers, and document linting.

   Area: Markdown *)
signature MD_AST =
sig
  (* Alignment of a GFM pipe-table column. *)
  datatype alignment =
      AlignDefault
    | AlignLeft
    | AlignCenter
    | AlignRight

  (* Kind of GitHub Alert / callout block (`> [!NOTE]`, etc.). *)
  datatype alert_kind =
      AlertNote
    | AlertTip
    | AlertImportant
    | AlertWarning
    | AlertCaution

  (* Format of document frontmatter at byte offset 0. *)
  datatype fm_kind =
      FmYaml
    | FmToml
    | FmJson

  (* Document frontmatter carrying delimiter kind, raw body text, and span.

     Parse YAML/TOML/JSON frontmatter into typed `Yaml.value`, `Toml.value`, or
     `Json.value` via `MdDoc.yamlFrontmatter`, `MdDoc.tomlFrontmatter`, and
     `MdDoc.jsonFrontmatter`, or directly with `Yaml.parse` / `Toml.parse`. *)
  type frontmatter = {kind : fm_kind, raw : string, span : MdPos.span}

  (* A CommonMark link reference definition (`[label]: destination "title"`). *)
  type link_def = {
    label : string,
    normalized : string,
    destination : string,
    title : string option,
    span : MdPos.span
  }

  (* A Markdown inline node carrying source span and GFM/extension metadata. *)
  datatype inline =
      Text of {text : string, span : MdPos.span}
    | Code of {text : string, span : MdPos.span}
    | Emphasis of {children : inline list, span : MdPos.span}
    | Strong of {children : inline list, span : MdPos.span}
    | Strikethrough of {children : inline list, span : MdPos.span}
    | Link of {
        destination : string,
        title : string option,
        label : string option,
        autolink : bool,
        children : inline list,
        span : MdPos.span
      }
    | Image of {
        source : string,
        title : string option,
        label : string option,
        alt : inline list,
        span : MdPos.span
      }
    | InlineHtml of {html : string, span : MdPos.span}
    | InlineMath of {tex : string, span : MdPos.span}
    | FootnoteRef of {label : string, span : MdPos.span}
    | SoftBreak of MdPos.span
    | HardBreak of MdPos.span

  (* Parameterized list item carrying optional GFM task-list checkbox state. *)
  type 'block list_item_data = {
    checked : bool option,
    blocks : 'block list,
    span : MdPos.span
  }

  (* Parameterized definition-list entry (`term` paired with definition blocks). *)
  type 'block def_entry_data = {
    term : inline list,
    definitions : 'block list list,
    span : MdPos.span
  }

  (* Parameterized footnote definition (`[^label]: ...`). *)
  type 'block footnote_def_data = {
    label : string,
    blocks : 'block list,
    span : MdPos.span
  }

  (* A Markdown block node with full source span and GFM/extension metadata. *)
  datatype block =
      Heading of {
        level : int,
        id : string option,
        style : MdConfig.heading_style,
        children : inline list,
        span : MdPos.span
      }
    | Paragraph of {children : inline list, span : MdPos.span}
    | CodeBlock of {
        info : string,
        fenced : bool,
        text : string,
        span : MdPos.span
      }
    | MathBlock of {tex : string, span : MdPos.span}
    | HtmlBlock of {html : string, span : MdPos.span}
    | Quote of {blocks : block list, span : MdPos.span}
    | Alert of {kind : alert_kind, blocks : block list, span : MdPos.span}
    | List of {
        ordered : bool,
        start : int,
        tight : bool,
        items : block list_item_data list,
        span : MdPos.span
      }
    | Table of {
        align : alignment list,
        header : inline list list,
        rows : inline list list list,
        span : MdPos.span
      }
    | DefList of {entries : block def_entry_data list, span : MdPos.span}
    | Rule of MdPos.span

  (* Instantiated list item type (`block list_item_data`). *)
  type list_item = block list_item_data

  (* Instantiated definition-list entry type (`block def_entry_data`). *)
  type def_entry = block def_entry_data

  (* Instantiated footnote definition type (`block footnote_def_data`). *)
  type footnote_def = block footnote_def_data

  (* A complete parsed Markdown document. *)
  type document = {
    frontmatter : frontmatter option,
    blocks : block list,
    linkDefs : link_def list,
    footnotes : footnote_def list,
    span : MdPos.span
  }

  (* A Table-of-Contents entry extracted from document headings. *)
  type toc_entry = {
    level : int,
    text : string,
    slug : string,
    span : MdPos.span
  }

  (* An extracted link summary record. *)
  type link_info = {
    destination : string,
    title : string option,
    text : string,
    span : MdPos.span
  }

  (* An extracted image summary record. *)
  type image_info = {
    source : string,
    title : string option,
    alt : string,
    span : MdPos.span
  }

  (* An extracted GFM task-list item summary record. *)
  type task_info = {
    index : int,
    checked : bool,
    text : string,
    span : MdPos.span
  }

  (* ---- Equality, spans & text extraction ---- *)

  (* `equalInline (a, b)` tests structural equality of two inlines ignoring spans. *)
  val equalInline : inline * inline -> bool

  (* `equalBlock (a, b)` tests structural equality of two blocks ignoring spans. *)
  val equalBlock : block * block -> bool

  (* `equal (a, b)` tests structural equality of two documents ignoring spans. *)
  val equal : document * document -> bool

  (* `blockSpan b` returns the source span of block `b`. *)
  val blockSpan : block -> MdPos.span

  (* `inlineSpan i` returns the source span of inline `i`. *)
  val inlineSpan : inline -> MdPos.span

  (* `plainText inlines` flattens `inlines` to plain UTF-8 text.

     Example: `MdAst.plainText [MdAst.Text {text = "Hi ", span = MdPos.emptySpan}, MdAst.Code {text = "x", span = MdPos.emptySpan}] = "Hi x"` *)
  val plainText : inline list -> string

  (* `slugify s` computes a GitHub-style lowercase ASCII/Unicode anchor slug.

     Example: `MdAst.slugify "Hello, World! 2.0" = "hello-world-20"` *)
  val slugify : string -> string

  (* ---- Walkers, extractors & document linter ---- *)

  (* `mapInlines f doc` transforms every inline node in `doc` bottom-up via `f`. *)
  val mapInlines : (inline -> inline) -> document -> document

  (* `foldBlocks f init doc` folds `f` pre-order over every block in `doc`. *)
  val foldBlocks : (block * 'a -> 'a) -> 'a -> document -> 'a

  (* `extractToc doc` extracts deduplicated heading TOC entries in document order. *)
  val extractToc : document -> toc_entry list

  (* `extractLinks doc` returns all links in `doc` in document order. *)
  val extractLinks : document -> link_info list

  (* `extractImages doc` returns all images in `doc` in document order. *)
  val extractImages : document -> image_info list

  (* `extractCodeBlocks doc` returns `(info, text, span)` for every code block. *)
  val extractCodeBlocks : document -> (string * string * MdPos.span) list

  (* `extractTasks doc` returns all GFM task list items with 0-based indices. *)
  val extractTasks : document -> task_info list

  (* `lint doc` analyzes `doc` and returns non-fatal structural warnings. *)
  val lint : document -> MdPos.warning list
end
