(* Typed YAML/TOML/JSON frontmatter bridges, lossless updaters, constructors,
   and JSON AST export over `lib/markdown`. *)

(* Implements: MD_FRONTMATTER *)
structure MdFrontmatter :> MD_FRONTMATTER =
struct
  val dummySpan : MdPos.span = MdPos.emptySpan

  fun isAsciiWhite (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun trimAscii (s : string) : string =
    Ascii.trimWith isAsciiWhite s

  fun trimRightAscii (s : string) : string =
    Ascii.trimRightWith isAsciiWhite s

  fun fmSpan (d : MdDoc.doc) : MdPos.span =
    case MdDoc.frontmatter d of
      SOME fm => #span fm
    | NONE => dummySpan

  fun fmError (code : string, msg : string, sp : MdPos.span) =
    raise MdPos.MdError {
      category = MdPos.Frontmatter,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  (* Split `s` into line slices (without line endings) handling CRLF, LF, and CR. *)
  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let
            fun findEol j =
              if j >= n then (j, j)
              else
                let val c = String.sub (s, j) in
                  if c = #"\n" then (j, j + 1)
                  else if c = #"\r" then
                    if j + 1 < n andalso String.sub (s, j + 1) = #"\n" then (j, j + 2)
                    else (j, j + 1)
                  else findEol (j + 1)
                end
            val (ce, ni) = findEol i
          in
            loop (ni, String.substring (s, i, ce - i) :: acc)
          end
    in
      loop (0, [])
    end

  fun hasDelimiterLine (delims : string list, s : string) : bool =
    List.exists (fn line =>
      let val t = trimRightAscii line in
        List.exists (fn d => t = d) delims
      end) (splitLines s)

  fun jsonBraceDelta (line : string, depth0 : int) : int =
    let
      val m = String.size line
      fun go (i, d, inStr) =
        if i >= m then d
        else
          let val c = String.sub (line, i) in
            if inStr then
              if c = #"\\" then go (i + 2, d, true)
              else if c = #"\"" then go (i + 1, d, false)
              else go (i + 1, d, true)
            else
              if c = #"\"" then go (i + 1, d, true)
              else if c = #"{" then go (i + 1, d + 1, false)
              else if c = #"}" then go (i + 1, d - 1, false)
              else go (i + 1, d, false)
          end
    in
      go (0, depth0, false)
    end

  (* Verify `s` matches the multi-line `{ ... }` frontmatter framing expected by
     `MdBlocks.extractFrontmatter` without premature closing or trailing tokens. *)
  fun isRoundTrippableJsonFm (s : string) : bool =
    case splitLines s of
      [] => false
    | first :: rest =>
        if trimRightAscii first <> "{" then false
        else
          let
            fun walk ([], _) = false
              | walk (line :: more, depth) =
                  let
                    val d' = jsonBraceDelta (line, depth)
                    val tl = trimAscii line
                  in
                    if d' < 0 then false
                    else if d' = 0 andalso tl = "}" then
                      List.all (fn trailing => trimAscii trailing = "") more
                    else
                      walk (more, d')
                  end
          in
            walk (rest, 1)
          end

  fun encodeJsonObjectFm (sp : MdPos.span, v : Json.value) : string =
    case v of
      Json.Object [] => "{\n}\n"
    | Json.Object _ =>
        let
          val encoded =
            Json.encodeIndented 2 v
            handle JsonPos.JsonError e =>
              fmError ("F003", "JSON frontmatter error: " ^ #message e, sp)
        in
          encoded ^ "\n"
        end
    | _ => fmError ("F003", "JSON frontmatter must be a JSON object", sp)

  fun yamlFrontmatter (d : MdDoc.doc) : Yaml.value option =
    case MdDoc.frontmatter d of
      SOME {kind = MdAst.FmYaml, raw, span} =>
        SOME ((if trimAscii raw = "" then Yaml.Map [] else Yaml.parse raw)
              handle YamlPos.YamlError e =>
                fmError ("F001", "YAML frontmatter error: " ^ #message e, span))
    | _ => NONE

  fun tomlFrontmatter (d : MdDoc.doc) : Toml.value option =
    case MdDoc.frontmatter d of
      SOME {kind = MdAst.FmToml, raw, span} =>
        SOME (Toml.parse raw
              handle TomlPos.TomlError e =>
                fmError ("F002", "TOML frontmatter error: " ^ #message e, span))
    | _ => NONE

  fun jsonFrontmatter (d : MdDoc.doc) : Json.value option =
    case MdDoc.frontmatter d of
      SOME {kind = MdAst.FmJson, raw, span} =>
        SOME (Json.decode raw
              handle JsonPos.JsonError e =>
                fmError ("F003", "JSON frontmatter error: " ^ #message e, span))
    | _ => NONE

  fun emptyYamlMapDoc () : YamlDoc.doc =
    YamlDoc.fromNode YamlConfig.defaultEmit {
      version = NONE,
      tags = [],
      explicitStart = false,
      explicitEnd = false,
      root = YamlNode.Map {
        anchor = NONE,
        tag = NONE,
        style = YamlSchema.Block,
        entries = [],
        span = YamlPos.emptySpan
      },
      span = YamlPos.emptySpan
    }

  fun updateYamlFrontmatter (d : MdDoc.doc, f : YamlDoc.doc -> YamlDoc.doc) : MdDoc.doc =
    MdDoc.updateFrontmatterRaw (d, MdAst.FmYaml, fn raw =>
      let
        val sp = fmSpan d
        val (out, preserved) =
          if trimAscii raw = "" then
            let
              val yd1 = f (emptyYamlMapDoc ())
            in
              (YamlDoc.toString yd1, 0)
            end
          else
            let
              val strm0 =
                YamlDoc.parseStream raw
                handle YamlPos.YamlError e =>
                  fmError ("F001", "YAML frontmatter error: " ^ #message e, sp)
            in
              case YamlDoc.documentCount strm0 of
                0 =>
                  let
                    val yd1 = f (emptyYamlMapDoc ())
                  in
                    (YamlDoc.toString yd1, 0)
                  end
              | 1 =>
                  let
                    val strm1 = YamlDoc.mapDocumentAt (strm0, 0, f)
                    val st = YamlDoc.diffStats strm1
                  in
                    (YamlDoc.streamToString strm1, #preservedBytes st)
                  end
              | _ =>
                  fmError ("F001", "YAML frontmatter error: expected a single YAML document, found multiple documents", sp)
            end
        val () =
          if hasDelimiterLine (["---", "..."], out) then
            fmError ("F004", "YAML frontmatter body cannot contain a '---' or '...' delimiter line", sp)
          else ()
      in
        (out, preserved)
      end)

  fun updateTomlFrontmatter (d : MdDoc.doc, f : TomlDoc.doc -> TomlDoc.doc) : MdDoc.doc =
    MdDoc.updateFrontmatterRaw (d, MdAst.FmToml, fn raw =>
      let
        val sp = fmSpan d
        val td0 =
          TomlDoc.parse raw
          handle TomlPos.TomlError e =>
            fmError ("F002", "TOML frontmatter error: " ^ #message e, sp)
        val td1 = f td0
        val out = TomlDoc.toString td1
        val () =
          if hasDelimiterLine (["+++"], out) then
            fmError ("F004", "TOML frontmatter body cannot contain a '+++' delimiter line", sp)
          else ()
        val st = TomlDoc.diffStats td1
      in
        (out, #preservedBytes st)
      end)

  fun updateJsonFrontmatter (d : MdDoc.doc, f : JsonDoc.doc -> JsonDoc.doc) : MdDoc.doc =
    MdDoc.updateFrontmatterRaw (d, MdAst.FmJson, fn raw =>
      let
        val sp = fmSpan d
        val jd0 =
          JsonDoc.parse raw
          handle JsonPos.JsonError e =>
            fmError ("F003", "JSON frontmatter error: " ^ #message e, sp)
        val jd1 = f jd0
        val v1 = JsonDoc.toValue jd1
        val () =
          case v1 of
            Json.Object _ => ()
          | _ => fmError ("F003", "JSON frontmatter must remain a JSON object", sp)
        val out = JsonDoc.toString jd1
      in
        if isRoundTrippableJsonFm out then
          let val st = JsonDoc.diffStats jd1 in
            (out, #preservedBytes st)
          end
        else
          (encodeJsonObjectFm (sp, v1), 0)
      end)

  fun makeYamlFrontmatter (v : Yaml.value) : MdAst.frontmatter =
    let
      val base = YamlConfig.defaultEmit
      val safeOpts : YamlConfig.emit_config = {
        indent = #indent base,
        width = #width base,
        canonical = #canonical base,
        explicitStart = false,
        explicitEnd = false,
        flowLevel = NONE,
        safeForYaml11 = #safeForYaml11 base,
        sortKeys = #sortKeys base,
        lineEnding = #lineEnding base,
        encoding = #encoding base
      }
      val raw0 =
        Yaml.encodeWith safeOpts v
        handle YamlPos.YamlError e =>
          fmError ("F001", "YAML frontmatter error: " ^ #message e, dummySpan)
      val raw =
        if not (hasDelimiterLine (["---", "..."], raw0)) then raw0
        else
          let
            val flowOpts : YamlConfig.emit_config = {
              indent = #indent base,
              width = #width base,
              canonical = #canonical base,
              explicitStart = false,
              explicitEnd = false,
              flowLevel = SOME 0,
              safeForYaml11 = #safeForYaml11 base,
              sortKeys = #sortKeys base,
              lineEnding = #lineEnding base,
              encoding = #encoding base
            }
            val raw1 =
              Yaml.encodeWith flowOpts v
              handle YamlPos.YamlError e =>
                fmError ("F001", "YAML frontmatter error: " ^ #message e, dummySpan)
          in
            if hasDelimiterLine (["---", "..."], raw1) then
              fmError ("F004", "YAML frontmatter body cannot contain a '---' or '...' delimiter line", dummySpan)
            else raw1
          end
    in
      {kind = MdAst.FmYaml, raw = raw, span = dummySpan}
    end

  fun makeTomlFrontmatter (v : Toml.value) : MdAst.frontmatter =
    let
      val base = TomlConfig.defaultEmit
      (* Disable triple-quoted multiline strings so string values containing
         newlines + `+++` stay escaped and cannot break out of TOML fences. *)
      val safeOpts : TomlConfig.emit_config = {
        version = #version base,
        indent = #indent base,
        width = #width base,
        sortKeys = #sortKeys base,
        preferInlineTables = #preferInlineTables base,
        inlineTableMaxKeys = #inlineTableMaxKeys base,
        multilineStrings = false,
        trailingComma = #trailingComma base,
        lineEnding = #lineEnding base
      }
      val raw =
        Toml.encodeWith safeOpts v
        handle TomlPos.TomlError e =>
          fmError ("F002", "TOML frontmatter error: " ^ #message e, dummySpan)
      val () =
        if hasDelimiterLine (["+++"], raw) then
          fmError ("F004", "TOML frontmatter body cannot contain a '+++' delimiter line", dummySpan)
        else ()
    in
      {kind = MdAst.FmToml, raw = raw, span = dummySpan}
    end

  fun makeJsonFrontmatter (v : Json.value) : MdAst.frontmatter =
    {kind = MdAst.FmJson, raw = encodeJsonObjectFm (dummySpan, v), span = dummySpan}

  fun alertSlug k =
    case k of
      MdAst.AlertNote => "note"
    | MdAst.AlertTip => "tip"
    | MdAst.AlertImportant => "important"
    | MdAst.AlertWarning => "warning"
    | MdAst.AlertCaution => "caution"

  fun alignSlug a =
    case a of
      MdAst.AlignDefault => "default"
    | MdAst.AlignLeft => "left"
    | MdAst.AlignCenter => "center"
    | MdAst.AlignRight => "right"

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
        | MdAst.Table {align, header, rows, ...} =>
            Json.Object [("type", Json.String "table"),
                         ("align", Json.Array (List.map (fn a => Json.String (alignSlug a)) align)),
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
            Json.Object [
              ("format", Json.String "json"),
              ("raw", Json.String raw),
              ("data", Json.decode raw handle JsonPos.JsonError _ => Json.Null)
            ]

      val linkDefsJson =
        Json.Array (List.map (fn ld =>
          Json.Object [
            ("label", Json.String (#label ld)),
            ("normalized", Json.String (#normalized ld)),
            ("destination", Json.String (#destination ld)),
            ("title", case #title ld of SOME t => Json.String t | NONE => Json.Null)
          ]) (#linkDefs doc))
    in
      Json.Object [
        ("type", Json.String "document"),
        ("frontmatter", fmJson),
        ("blocks", Json.Array (List.map blkJson (#blocks doc))),
        ("link_defs", linkDefsJson),
        ("footnotes", Json.Array (List.map (fn f =>
          Json.Object [("label", Json.String (#label f)), ("blocks", Json.Array (List.map blkJson (#blocks f)))]) (#footnotes doc)))
      ]
    end
end
