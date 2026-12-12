(* Validating SML '97 creation combinators for Markdown documents (M5). *)

(* Implements: MD_BUILD *)
structure MdBuild :> MD_BUILD =
struct
  val sp = MdPos.emptySpan

  fun err (cat, code, msg) =
    raise MdPos.MdError {category = cat, code = code, message = msg, span = sp, context = NONE}

  fun checkUtf8 s =
    if Utf8.isValid s then ()
    else err (MdPos.Utf8, "U001", "string contains ill-formed UTF-8 bytes")

  fun text s = (checkUtf8 s; MdAst.Text {text = s, span = sp})
  fun code s = (checkUtf8 s; MdAst.Code {text = s, span = sp})
  fun em xs = MdAst.Emphasis {children = xs, span = sp}
  fun strong xs = MdAst.Strong {children = xs, span = sp}
  fun strike xs = MdAst.Strikethrough {children = xs, span = sp}

  fun link {destination, title, text = xs} =
    (checkUtf8 destination;
     Option.app checkUtf8 title;
     MdAst.Link {destination = destination, title = title, label = NONE, autolink = false, children = xs, span = sp})

  fun image {source, title, alt} =
    (checkUtf8 source;
     Option.app checkUtf8 title;
     MdAst.Image {source = source, title = title, label = NONE, alt = alt, span = sp})

  fun inlineHtml h = (checkUtf8 h; MdAst.InlineHtml {html = h, span = sp})
  fun inlineMath tex = (checkUtf8 tex; MdAst.InlineMath {tex = tex, span = sp})
  fun footnoteRef lbl = (checkUtf8 lbl; MdAst.FootnoteRef {label = lbl, span = sp})
  val softBreak = MdAst.SoftBreak sp
  val hardBreak = MdAst.HardBreak sp

  fun heading lvl xs =
    if lvl < 1 orelse lvl > 6 then err (MdPos.Serialization, "B001", "heading level must be 1..6")
    else MdAst.Heading {level = lvl, id = NONE, style = MdConfig.Atx, children = xs, span = sp}

  fun headingWithId lvl id xs =
    if lvl < 1 orelse lvl > 6 then err (MdPos.Serialization, "B001", "heading level must be 1..6")
    else (checkUtf8 id; MdAst.Heading {level = lvl, id = SOME id, style = MdConfig.Atx, children = xs, span = sp})

  fun para xs = MdAst.Paragraph {children = xs, span = sp}

  fun codeBlock {info, text = t} =
    (checkUtf8 info; checkUtf8 t; MdAst.CodeBlock {info = info, fenced = true, text = t, span = sp})

  fun mathBlock tex = (checkUtf8 tex; MdAst.MathBlock {tex = tex, span = sp})
  fun htmlBlock h = (checkUtf8 h; MdAst.HtmlBlock {html = h, span = sp})
  fun quote bs = MdAst.Quote {blocks = bs, span = sp}
  fun alert k bs = MdAst.Alert {kind = k, blocks = bs, span = sp}

  fun bulletList items =
    MdAst.List {ordered = false, start = 1, tight = true,
                items = List.map (fn bs => {checked = NONE, blocks = bs, span = sp}) items, span = sp}

  fun orderedList start items =
    MdAst.List {ordered = true, start = start, tight = true,
                items = List.map (fn bs => {checked = NONE, blocks = bs, span = sp}) items, span = sp}

  fun taskList items =
    MdAst.List {ordered = false, start = 1, tight = true,
                items = List.map (fn (chk, bs) => {checked = SOME chk, blocks = bs, span = sp}) items, span = sp}

  fun table {align, header, rows} =
    if List.null header then err (MdPos.Serialization, "B002", "table header cannot be empty")
    else if List.length align <> List.length header then
      err (MdPos.Serialization, "B003", "table align length must match header column count")
    else MdAst.Table {align = align, header = header, rows = rows, span = sp}

  fun defList entries =
    MdAst.DefList {entries = List.map (fn (t, defs) => {term = t, definitions = defs, span = sp}) entries, span = sp}

  val rule = MdAst.Rule sp

  fun yamlFrontmatter v =
    {kind = MdAst.FmYaml, raw = Yaml.encode v, span = sp}

  fun tomlFrontmatter v =
    {kind = MdAst.FmToml, raw = Toml.encode v, span = sp}

  fun jsonFrontmatter v =
    {kind = MdAst.FmJson, raw = Json.encodeIndented 2 v, span = sp}

  fun doc blocks =
    {frontmatter = NONE, blocks = blocks, linkDefs = [], footnotes = [], span = sp}

  fun docWith {frontmatter, blocks, linkDefs, footnotes} =
    {frontmatter = frontmatter, blocks = blocks, linkDefs = linkDefs, footnotes = footnotes, span = sp}
end
