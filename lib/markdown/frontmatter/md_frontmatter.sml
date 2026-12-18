(* Typed YAML/TOML/JSON frontmatter bridges, lossless updaters, constructors,
   and JSON AST export over `lib/markdown`. *)

(* Implements: MD_FRONTMATTER *)
structure MdFrontmatter :> MD_FRONTMATTER =
struct
  val zeroPos : MdPos.pos = MdPos.start
  val dummySpan : MdPos.span = MdPos.emptySpan

  fun isAsciiWhite (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun trimAscii (s : string) : string =
    Ascii.trimWith isAsciiWhite s

  fun fmSpan (d : MdDoc.doc) : MdPos.span =
    case MdDoc.frontmatter d of
      SOME fm => #span fm
    | NONE => dummySpan

  fun yamlFrontmatter (d : MdDoc.doc) : Yaml.value option =
    case MdDoc.frontmatter d of
      SOME {kind = MdAst.FmYaml, raw, span} =>
        SOME ((if trimAscii raw = "" then Yaml.Map [] else Yaml.parse raw)
              handle YamlPos.YamlError e =>
                raise MdPos.MdError {category = MdPos.Frontmatter, code = "F001",
                                     message = "YAML frontmatter error: " ^ #message e,
                                     span = span, context = NONE})
    | _ => NONE

  fun tomlFrontmatter (d : MdDoc.doc) : Toml.value option =
    case MdDoc.frontmatter d of
      SOME {kind = MdAst.FmToml, raw, span} =>
        SOME (Toml.parse raw
              handle TomlPos.TomlError e =>
                raise MdPos.MdError {category = MdPos.Frontmatter, code = "F002",
                                     message = "TOML frontmatter error: " ^ #message e,
                                     span = span, context = NONE})
    | _ => NONE

  fun jsonFrontmatter (d : MdDoc.doc) : Json.value option =
    case MdDoc.frontmatter d of
      SOME {kind = MdAst.FmJson, raw, span} =>
        SOME (Json.decode raw
              handle JsonPos.JsonError e =>
                raise MdPos.MdError {category = MdPos.Frontmatter, code = "F003",
                                     message = "JSON frontmatter error: " ^ #message e,
                                     span = span, context = NONE})
    | _ => NONE

  fun updateYamlFrontmatter (d : MdDoc.doc, f : YamlDoc.doc -> YamlDoc.doc) : MdDoc.doc =
    MdDoc.updateFrontmatterRaw (d, MdAst.FmYaml, fn raw =>
      let
        val yd0 =
          YamlDoc.parse raw
          handle YamlPos.YamlError e =>
            raise MdPos.MdError {category = MdPos.Frontmatter, code = "F001",
                                 message = "YAML frontmatter error: " ^ #message e,
                                 span = fmSpan d, context = NONE}
        val yd1 = f yd0
      in
        (YamlDoc.toString yd1, 0)
      end)

  fun updateTomlFrontmatter (d : MdDoc.doc, f : TomlDoc.doc -> TomlDoc.doc) : MdDoc.doc =
    MdDoc.updateFrontmatterRaw (d, MdAst.FmToml, fn raw =>
      let
        val td0 =
          TomlDoc.parse raw
          handle TomlPos.TomlError e =>
            raise MdPos.MdError {category = MdPos.Frontmatter, code = "F002",
                                 message = "TOML frontmatter error: " ^ #message e,
                                 span = fmSpan d, context = NONE}
        val td1 = f td0
        val st = TomlDoc.diffStats td1
      in
        (TomlDoc.toString td1, #preservedBytes st)
      end)

  fun updateJsonFrontmatter (d : MdDoc.doc, f : JsonDoc.doc -> JsonDoc.doc) : MdDoc.doc =
    MdDoc.updateFrontmatterRaw (d, MdAst.FmJson, fn raw =>
      let
        val jd0 =
          JsonDoc.parse raw
          handle JsonPos.JsonError e =>
            raise MdPos.MdError {category = MdPos.Frontmatter, code = "F003",
                                 message = "JSON frontmatter error: " ^ #message e,
                                 span = fmSpan d, context = NONE}
        val jd1 = f jd0
        val st = JsonDoc.diffStats jd1
      in
        (JsonDoc.toString jd1, #preservedBytes st)
      end)

  fun makeYamlFrontmatter (v : Yaml.value) : MdAst.frontmatter =
    {kind = MdAst.FmYaml, raw = Yaml.encode v, span = dummySpan}

  fun makeTomlFrontmatter (v : Toml.value) : MdAst.frontmatter =
    {kind = MdAst.FmToml, raw = Toml.encode v, span = dummySpan}

  fun makeJsonFrontmatter (v : Json.value) : MdAst.frontmatter =
    {kind = MdAst.FmJson, raw = Json.encodeIndented 2 v, span = dummySpan}

  fun alertSlug k =
    case k of
      MdAst.AlertNote => "note"
    | MdAst.AlertTip => "tip"
    | MdAst.AlertImportant => "important"
    | MdAst.AlertWarning => "warning"
    | MdAst.AlertCaution => "caution"

  fun toJson (doc : MdAst.document) : Json.value =
    let
      fun inlJson inl =
        case inl of
          MdAst.Text {text, ...} => Json.Object [("type", Json.String "text"), ("value", Json.String text)]
        | MdAst.Code {text, ...} => Json.Object [("type", Json.String "code"), ("value", Json.String text)]
        | MdAst.Emphasis {children, ...} => Json.Object [("type", Json.String "emphasis"), ("children", Json.Array (List.map inlJson children))]
        | MdAst.Strong {children, ...} => Json.Object [("type", Json.String "strong"), ("children", Json.Array (List.map inlJson children))]
        | MdAst.Strikethrough {children, ...} => Json.Object [("type", Json.String "strikethrough"), ("children", Json.Array (List.map inlJson children))]
        | MdAst.Link {destination, title, autolink, children, ...} =>
            Json.Object [("type", Json.String "link"), ("destination", Json.String destination),
                         ("title", case title of SOME t => Json.String t | NONE => Json.Null),
                         ("autolink", Json.Bool autolink),
                         ("children", Json.Array (List.map inlJson children))]
        | MdAst.Image {source, title, alt, ...} =>
            Json.Object [("type", Json.String "image"), ("source", Json.String source),
                         ("title", case title of SOME t => Json.String t | NONE => Json.Null),
                         ("alt", Json.Array (List.map inlJson alt))]
        | MdAst.InlineHtml {html, ...} => Json.Object [("type", Json.String "html_inline"), ("value", Json.String html)]
        | MdAst.InlineMath {tex, ...} => Json.Object [("type", Json.String "math_inline"), ("value", Json.String tex)]
        | MdAst.FootnoteRef {label, ...} => Json.Object [("type", Json.String "footnote_ref"), ("label", Json.String label)]
        | MdAst.SoftBreak _ => Json.Object [("type", Json.String "softbreak")]
        | MdAst.HardBreak _ => Json.Object [("type", Json.String "hardbreak")]

      fun blkJson blk =
        case blk of
          MdAst.Heading {level, id, children, ...} =>
            Json.Object [("type", Json.String "heading"), ("level", Json.int level),
                         ("id", case id of SOME s => Json.String s | NONE => Json.Null),
                         ("children", Json.Array (List.map inlJson children))]
        | MdAst.Paragraph {children, ...} =>
            Json.Object [("type", Json.String "paragraph"), ("children", Json.Array (List.map inlJson children))]
        | MdAst.CodeBlock {info, fenced, text, ...} =>
            Json.Object [("type", Json.String "code_block"), ("info", Json.String info),
                         ("fenced", Json.Bool fenced), ("value", Json.String text)]
        | MdAst.MathBlock {tex, ...} =>
            Json.Object [("type", Json.String "math_block"), ("value", Json.String tex)]
        | MdAst.HtmlBlock {html, ...} =>
            Json.Object [("type", Json.String "html_block"), ("value", Json.String html)]
        | MdAst.Quote {blocks, ...} =>
            Json.Object [("type", Json.String "quote"), ("blocks", Json.Array (List.map blkJson blocks))]
        | MdAst.Alert {kind, blocks, ...} =>
            Json.Object [("type", Json.String "alert"), ("kind", Json.String (alertSlug kind)),
                         ("blocks", Json.Array (List.map blkJson blocks))]
        | MdAst.List {ordered, start, tight, items, ...} =>
            Json.Object [("type", Json.String "list"), ("ordered", Json.Bool ordered),
                         ("start", Json.int start), ("tight", Json.Bool tight),
                         ("items", Json.Array (List.map (fn it =>
                           Json.Object [("checked", case #checked it of SOME b => Json.Bool b | NONE => Json.Null),
                                        ("blocks", Json.Array (List.map blkJson (#blocks it)))]) items))]
        | MdAst.Table {header, rows, ...} =>
            Json.Object [("type", Json.String "table"),
                         ("header", Json.Array (List.map (fn c => Json.Array (List.map inlJson c)) header)),
                         ("rows", Json.Array (List.map (fn r => Json.Array (List.map (fn c => Json.Array (List.map inlJson c)) r)) rows))]
        | MdAst.DefList {entries, ...} =>
            Json.Object [("type", Json.String "def_list"),
                         ("entries", Json.Array (List.map (fn e =>
                           Json.Object [("term", Json.Array (List.map inlJson (#term e))),
                                        ("definitions", Json.Array (List.map (fn bs => Json.Array (List.map blkJson bs)) (#definitions e)))]) entries))]
        | MdAst.Rule _ => Json.Object [("type", Json.String "rule")]

      val fmJson =
        case #frontmatter doc of
          NONE => Json.Null
        | SOME {kind = MdAst.FmYaml, raw, ...} =>
            Json.Object [("format", Json.String "yaml"), ("raw", Json.String raw)]
        | SOME {kind = MdAst.FmToml, raw, ...} =>
            Json.Object [("format", Json.String "toml"), ("raw", Json.String raw)]
        | SOME {kind = MdAst.FmJson, raw, ...} =>
            Json.Object [("format", Json.String "json"), ("data", Json.decode raw handle JsonPos.JsonError _ => Json.String raw)]
    in
      Json.Object [
        ("type", Json.String "document"),
        ("frontmatter", fmJson),
        ("blocks", Json.Array (List.map blkJson (#blocks doc))),
        ("footnotes", Json.Array (List.map (fn f =>
          Json.Object [("label", Json.String (#label f)), ("blocks", Json.Array (List.map blkJson (#blocks f)))]) (#footnotes doc)))
      ]
    end
end
