(* Validating SML '97 combinators for constructing CommonMark, GFM, and
   frontmatter Markdown documents guaranteed to emit valid Markdown and HTML.

   Area: Markdown *)
signature MD_BUILD =
sig
  (* ---- Inline combinators ---- *)

  (* `text s` creates a validated UTF-8 text inline.

     Raises: `MdPos.MdError` (`Utf8`) if `s` is ill-formed UTF-8. *)
  val text : string -> MdAst.inline

  (* `code s` creates an inline code span. *)
  val code : string -> MdAst.inline

  (* `em xs` creates an emphasis inline (`*...*`). *)
  val em : MdAst.inline list -> MdAst.inline

  (* `strong xs` creates a strong emphasis inline (`**...**`). *)
  val strong : MdAst.inline list -> MdAst.inline

  (* `strike xs` creates a GFM strikethrough inline (`~~...~~`). *)
  val strike : MdAst.inline list -> MdAst.inline

  (* `link {destination, title, text}` creates a hyperlink inline. *)
  val link : {destination : string, title : string option, text : MdAst.inline list} -> MdAst.inline

  (* `image {source, title, alt}` creates an image inline. *)
  val image : {source : string, title : string option, alt : MdAst.inline list} -> MdAst.inline

  (* `inlineHtml h` creates a raw inline HTML node. *)
  val inlineHtml : string -> MdAst.inline

  (* `inlineMath tex` creates an inline `$tex$` math node. *)
  val inlineMath : string -> MdAst.inline

  (* `footnoteRef label` creates a `[^label]` footnote reference. *)
  val footnoteRef : string -> MdAst.inline

  (* A soft line break inline. *)
  val softBreak : MdAst.inline

  (* A hard line break inline. *)
  val hardBreak : MdAst.inline

  (* ---- Block combinators ---- *)

  (* `heading level xs` constructs a heading of level `1..6`.

     Raises: `MdPos.MdError` (`Serialization`) if `level < 1` or `level > 6`. *)
  val heading : int -> MdAst.inline list -> MdAst.block

  (* `headingWithId level id xs` constructs a heading with explicit `{#id}`. *)
  val headingWithId : int -> string -> MdAst.inline list -> MdAst.block

  (* `para xs` constructs a paragraph block. *)
  val para : MdAst.inline list -> MdAst.block

  (* `codeBlock {info, text}` constructs a fenced code block. *)
  val codeBlock : {info : string, text : string} -> MdAst.block

  (* `mathBlock tex` constructs a `$$tex$$` display math block. *)
  val mathBlock : string -> MdAst.block

  (* `htmlBlock h` constructs a raw HTML block. *)
  val htmlBlock : string -> MdAst.block

  (* `quote bs` constructs a block quote. *)
  val quote : MdAst.block list -> MdAst.block

  (* `alert kind bs` constructs a GitHub callout alert (`> [!NOTE]`, etc.). *)
  val alert : MdAst.alert_kind -> MdAst.block list -> MdAst.block

  (* `bulletList items` constructs a tight unordered bullet list. *)
  val bulletList : MdAst.block list list -> MdAst.block

  (* `orderedList start items` constructs a tight ordered list starting at `start`. *)
  val orderedList : int -> MdAst.block list list -> MdAst.block

  (* `taskList items` constructs a GFM task list of `(checked, blocks)` items. *)
  val taskList : (bool * MdAst.block list) list -> MdAst.block

  (* `table {align, header, rows}` constructs a validated GFM pipe table.

     Raises: `MdPos.MdError` (`Serialization`) if `header` is empty or `align`
     length mismatches `header`. *)
  val table : {
    align : MdAst.alignment list,
    header : MdAst.inline list list,
    rows : MdAst.inline list list list
  } -> MdAst.block

  (* `defList entries` constructs a definition list. *)
  val defList : (MdAst.inline list * MdAst.block list list) list -> MdAst.block

  (* A thematic break (`---`) block. *)
  val rule : MdAst.block

  (* ---- Frontmatter & document constructors ---- *)

  (* `yamlFrontmatter v` constructs a YAML frontmatter block from `Yaml.value`. *)
  val yamlFrontmatter : Yaml.value -> MdAst.frontmatter

  (* `tomlFrontmatter v` constructs a TOML frontmatter block from `Toml.value`. *)
  val tomlFrontmatter : Toml.value -> MdAst.frontmatter

  (* `jsonFrontmatter v` constructs a JSON frontmatter block from `Json.value`. *)
  val jsonFrontmatter : Json.value -> MdAst.frontmatter

  (* `doc blocks` constructs a Markdown document without frontmatter.

     Example: `Md.toHtml (MdBuild.doc [MdBuild.heading 1 [MdBuild.text "Hi"]]) = "<h1>Hi</h1>\n"` *)
  val doc : MdAst.block list -> MdAst.document

  (* `docWith spec` constructs a full Markdown document with optional
     frontmatter, link definitions, and footnotes. *)
  val docWith : {
    frontmatter : MdAst.frontmatter option,
    blocks : MdAst.block list,
    linkDefs : MdAst.link_def list,
    footnotes : MdAst.footnote_def list
  } -> MdAst.document
end
