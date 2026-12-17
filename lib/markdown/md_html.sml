(* CommonMark 0.31.2 + GFM 0.29 HTML renderer (with tagfilter & auto-slug IDs),
   CommonMark XML DTD renderer, and structured JSON AST exporter (M4). *)

structure MdHtml =
struct
  fun escapeHtml (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      fun go i =
        if i >= n then CharBuf.contents buf
        else
          (case String.sub (s, i) of
             #"&" => CharBuf.pushString (buf, "&amp;")
           | #"<" => CharBuf.pushString (buf, "&lt;")
           | #">" => CharBuf.pushString (buf, "&gt;")
           | #"\"" => CharBuf.pushString (buf, "&quot;")
           | c => CharBuf.pushChar (buf, c);
           go (i + 1))
    in
      go 0
    end

  val hexDigits = "0123456789ABCDEF"

  fun hexByte (b : int) : string =
    "%" ^ String.implode [String.sub (hexDigits, (b div 16) mod 16), String.sub (hexDigits, b mod 16)]

  fun escapeHref (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      fun safe c =
        Char.isAlphaNum c orelse Char.contains "-._~:/?#@!$&'()*+,;=%" c
      fun go i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i) in
            if c = #"&" then (CharBuf.pushString (buf, "&amp;"); go (i + 1))
            else if c = #"%" andalso i + 2 < n
                    andalso Char.isHexDigit (String.sub (s, i + 1))
                    andalso Char.isHexDigit (String.sub (s, i + 2)) then
              (CharBuf.pushSubstring (buf, Substring.substring (s, i, 3)); go (i + 3))
            else if c = #"%" then (CharBuf.pushString (buf, "%25"); go (i + 1))
            else if safe c then (CharBuf.pushChar (buf, c); go (i + 1))
            else (CharBuf.pushString (buf, hexByte (Char.ord c)); go (i + 1))
          end
    in
      go 0
    end

  (* GFM section 6.11: Disallowed Raw HTML Tagfilter *)
  val disallowedTags = [
    "title", "textarea", "style", "xmp", "iframe",
    "noembed", "noframes", "script", "plaintext"
  ]

  fun isDisallowedTagAt (s : string, i : int) : bool =
    let
      val n = String.size s
      val start = if i + 1 < n andalso String.sub (s, i + 1) = #"/" then i + 2 else i + 1
      fun scanName j =
        if j < n andalso Char.isAlpha (String.sub (s, j)) then scanName (j + 1) else j
      val endJ = scanName start
      val nm = Ascii.toLower (String.substring (s, start, endJ - start))
      val afterOk =
        endJ >= n
        orelse let val c = String.sub (s, endJ) in
                 MdUnicode.isAsciiWhite c orelse c = #"/" orelse c = #">"
               end
    in
      afterOk andalso List.exists (fn t => t = nm) disallowedTags
    end

  fun applyTagFilter (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      fun go i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i) in
            if c = #"<" andalso isDisallowedTagAt (s, i) then
              (CharBuf.pushString (buf, "&lt;"); go (i + 1))
            else
              (CharBuf.pushChar (buf, c); go (i + 1))
          end
    in
      go 0
    end

  fun renderRawHtml (opts : MdConfig.html_config, h : string) : string =
    if not (#unsafeHtml opts) then "<!-- raw HTML omitted -->"
    else if #tagFilter opts then applyTagFilter h
    else h

  fun alertSlug k =
    case k of
      MdAst.AlertNote => ("note", "Note")
    | MdAst.AlertTip => ("tip", "Tip")
    | MdAst.AlertImportant => ("important", "Important")
    | MdAst.AlertWarning => ("warning", "Warning")
    | MdAst.AlertCaution => ("caution", "Caution")

  fun renderHtmlWithMath (opts : MdConfig.html_config, renderMath : {display : bool, tex : string} -> string) (doc : MdAst.document) : string =
    let
      val buf = CharBuf.new 256
      val out = fn s => CharBuf.pushString (buf, s)

      val seenSlugs : int StringMap.map ref = ref StringMap.empty
      fun uniqueSlug (base : string) : string =
        let val b = if base = "" then "section" else base in
          case StringMap.find (!seenSlugs, b) of
            NONE => (seenSlugs := StringMap.insert (!seenSlugs, b, 1); b)
          | SOME k =>
              let
                fun findFree n =
                  let val cand = b ^ "-" ^ Int.toString n in
                    case StringMap.find (!seenSlugs, cand) of
                      NONE => (seenSlugs := StringMap.insert (StringMap.insert (!seenSlugs, b, n + 1), cand, 1); cand)
                    | SOME _ => findFree (n + 1)
                  end
              in findFree k end
        end

      fun emitInlines (xs : MdAst.inline list) : unit =
        List.app (fn inl =>
          case inl of
            MdAst.Text {text, ...} => out (escapeHtml text)
          | MdAst.Code {text, ...} => (out "<code>"; out (escapeHtml text); out "</code>")
          | MdAst.Emphasis {children, ...} => (out "<em>"; emitInlines children; out "</em>")
          | MdAst.Strong {children, ...} => (out "<strong>"; emitInlines children; out "</strong>")
          | MdAst.Strikethrough {children, ...} => (out "<del>"; emitInlines children; out "</del>")
          | MdAst.Link {destination, title, children, ...} =>
              (out "<a href=\""; out (escapeHref destination); out "\"";
               (case title of SOME t => (out " title=\""; out (escapeHtml t); out "\"") | NONE => ());
               out ">"; emitInlines children; out "</a>")
          | MdAst.Image {source, title, alt, ...} =>
              (out "<img src=\""; out (escapeHref source); out "\" alt=\"";
               out (escapeHtml (MdAst.plainText alt)); out "\"";
               (case title of SOME t => (out " title=\""; out (escapeHtml t); out "\"") | NONE => ());
               out " />")
          | MdAst.InlineHtml {html, ...} => out (renderRawHtml (opts, html))
          | MdAst.InlineMath {tex, ...} =>
              out (renderMath {display = false, tex = tex})
          | MdAst.FootnoteRef {label, ...} =>
              (out "<sup class=\"footnote-ref\"><a href=\"#fn-"; out (escapeHref label);
               out "\" id=\"fnref-"; out (escapeHref label); out "\">";
               out (escapeHtml label); out "</a></sup>")
          | MdAst.SoftBreak _ => out (#softBreak opts)
          | MdAst.HardBreak _ => out (#hardBreak opts)) xs

      fun emitCheckbox (chk : bool) : unit =
        if chk then out "<input checked=\"\" disabled=\"\" type=\"checkbox\"> "
        else out "<input disabled=\"\" type=\"checkbox\"> "

      fun emitBlock (b : MdAst.block) : unit =
        case b of
          MdAst.Heading {level, id, children, ...} =>
            let
              val tag = "h" ^ Int.toString level
              val idAttr =
                case id of
                  SOME explicit => " id=\"" ^ escapeHtml explicit ^ "\""
                | NONE =>
                    if #headingIds opts then
                      " id=\"" ^ escapeHtml (uniqueSlug (MdAst.slugify (MdAst.plainText children))) ^ "\""
                    else ""
            in
              out ("<" ^ tag ^ idAttr ^ ">"); emitInlines children; out ("</" ^ tag ^ ">\n")
            end
        | MdAst.Paragraph {children, ...} =>
            (out "<p>"; emitInlines children; out "</p>\n")
        | MdAst.CodeBlock {info, text, ...} =>
            let
              val lang =
                case String.tokens MdUnicode.isAsciiWhite info of
                  [] => ""
                | w :: _ => " class=\"language-" ^ escapeHtml w ^ "\""
            in
              out ("<pre><code" ^ lang ^ ">"); out (escapeHtml text); out "</code></pre>\n"
            end
        | MdAst.MathBlock {tex, ...} =>
            (out (renderMath {display = true, tex = tex}); out "\n")
        | MdAst.HtmlBlock {html, ...} =>
            (out (renderRawHtml (opts, html)); out "\n")
        | MdAst.Quote {blocks, ...} =>
            (out "<blockquote>\n"; List.app emitBlock blocks; out "</blockquote>\n")
        | MdAst.Alert {kind, blocks, ...} =>
            let val (slug, title) = alertSlug kind in
              out ("<div class=\"markdown-alert markdown-alert-" ^ slug ^ "\">\n");
              out ("<p class=\"markdown-alert-title\">" ^ title ^ "</p>\n");
              List.app emitBlock blocks;
              out "</div>\n"
            end
        | MdAst.List {ordered, start, tight, items, ...} =>
            let
              val tag = if ordered then "ol" else "ul"
              val startAttr = if ordered andalso start <> 1 then " start=\"" ^ Int.toString start ^ "\"" else ""
              fun emitTightBlocks [] = ()
                | emitTightBlocks (b :: rest) =
                    (case b of
                       MdAst.Paragraph {children, ...} =>
                         (emitInlines children;
                          if List.null rest then () else out "\n";
                          emitTightBlocks rest)
                     | other =>
                         (emitBlock other; emitTightBlocks rest))

              fun emitItem ({checked, blocks = bs, ...} : MdAst.list_item) =
                (out "<li>";
                 case (tight, bs) of
                   (_, []) =>
                     ((case checked of SOME c => emitCheckbox c | NONE => ());
                      out "</li>\n")
                 | (true, MdAst.Paragraph {children, ...} :: rest) =>
                     ((case checked of SOME c => emitCheckbox c | NONE => ());
                      emitInlines children;
                      if not (List.null rest) then (out "\n"; emitTightBlocks rest) else ();
                      out "</li>\n")
                 | (true, _) =>
                     (out "\n";
                      (case checked of SOME c => emitCheckbox c | NONE => ());
                      emitTightBlocks bs;
                      out "</li>\n")
                 | (false, MdAst.Paragraph {children, ...} :: rest) =>
                     (out "\n<p>";
                      (case checked of SOME c => emitCheckbox c | NONE => ());
                      emitInlines children;
                      out "</p>\n";
                      List.app emitBlock rest;
                      out "</li>\n")
                 | (false, _) =>
                     (out "\n";
                      (case checked of SOME c => emitCheckbox c | NONE => ());
                      List.app emitBlock bs;
                      out "</li>\n"))
            in
              out ("<" ^ tag ^ startAttr ^ ">\n");
              List.app emitItem items;
              out ("</" ^ tag ^ ">\n")
            end
        | MdAst.Table {align, header, rows, ...} =>
            let
              fun alignAttr a =
                case a of
                  MdAst.AlignDefault => ""
                | MdAst.AlignLeft => " align=\"left\""
                | MdAst.AlignCenter => " align=\"center\""
                | MdAst.AlignRight => " align=\"right\""
              fun emitRow tag cells =
                (out "<tr>\n";
                 ListPair.app (fn (a, c) =>
                   (out ("<" ^ tag ^ alignAttr a ^ ">"); emitInlines c; out ("</" ^ tag ^ ">\n")))
                   (align, cells);
                 out "</tr>\n")
            in
              out "<table>\n<thead>\n";
              emitRow "th" header;
              out "</thead>\n";
              if not (List.null rows) then
                (out "<tbody>\n"; List.app (emitRow "td") rows; out "</tbody>\n")
              else ();
              out "</table>\n"
            end
        | MdAst.DefList {entries, ...} =>
            (out "<dl>\n";
             List.app (fn e =>
               (out "<dt>"; emitInlines (#term e); out "</dt>\n";
                List.app (fn dbs =>
                  (out "<dd>";
                   case dbs of
                     [MdAst.Paragraph {children, ...}] => emitInlines children
                   | _ => (out "\n"; List.app emitBlock dbs);
                   out "</dd>\n")) (#definitions e))) entries;
             out "</dl>\n")
        | MdAst.Rule _ => out "<hr />\n"

      val () = List.app emitBlock (#blocks doc)
      val () =
        if not (List.null (#footnotes doc)) then
          (out "<section class=\"footnotes\">\n<ol>\n";
           List.app (fn f =>
             (out ("<li id=\"fn-" ^ escapeHref (#label f) ^ "\">\n");
              List.app emitBlock (#blocks f);
              out "</li>\n")) (#footnotes doc);
           out "</ol>\n</section>\n")
        else ()
    in
      CharBuf.contents buf
    end

  fun renderHtml (opts : MdConfig.html_config) (doc : MdAst.document) : string =
    renderHtmlWithMath (opts, fn {display, tex} =>
      if display then "<div class=\"math display\">" ^ escapeHtml tex ^ "</div>"
      else "<span class=\"math inline\">" ^ escapeHtml tex ^ "</span>") doc

  (* ---- CommonMark XML DTD renderer (http://commonmark.org/xml/1.0) ---- *)
  fun toCommonMarkXml (doc : MdAst.document) : string =
    let
      val buf = CharBuf.new 256
      val out = fn s => CharBuf.pushString (buf, s)
      fun ind d = CharVector.tabulate (d * 2, fn _ => #" ")

      fun emitInl d inl =
        case inl of
          MdAst.Text {text, ...} => (out (ind d ^ "<text>"); out (escapeHtml text); out "</text>\n")
        | MdAst.Code {text, ...} => (out (ind d ^ "<code>"); out (escapeHtml text); out "</code>\n")
        | MdAst.Emphasis {children, ...} =>
            (out (ind d ^ "<emph>\n"); List.app (emitInl (d + 1)) children; out (ind d ^ "</emph>\n"))
        | MdAst.Strong {children, ...} =>
            (out (ind d ^ "<strong>\n"); List.app (emitInl (d + 1)) children; out (ind d ^ "</strong>\n"))
        | MdAst.Strikethrough {children, ...} =>
            (out (ind d ^ "<strikethrough>\n"); List.app (emitInl (d + 1)) children; out (ind d ^ "</strikethrough>\n"))
        | MdAst.Link {destination, title, children, ...} =>
            (out (ind d ^ "<link destination=\"" ^ escapeHtml destination ^ "\" title=\"" ^ escapeHtml (Option.getOpt (title, "")) ^ "\">\n");
             List.app (emitInl (d + 1)) children;
             out (ind d ^ "</link>\n"))
        | MdAst.Image {source, title, alt, ...} =>
            (out (ind d ^ "<image destination=\"" ^ escapeHtml source ^ "\" title=\"" ^ escapeHtml (Option.getOpt (title, "")) ^ "\">\n");
             List.app (emitInl (d + 1)) alt;
             out (ind d ^ "</image>\n"))
        | MdAst.InlineHtml {html, ...} => (out (ind d ^ "<html_inline>"); out (escapeHtml html); out "</html_inline>\n")
        | MdAst.InlineMath {tex, ...} => (out (ind d ^ "<math_inline>"); out (escapeHtml tex); out "</math_inline>\n")
        | MdAst.FootnoteRef {label, ...} => out (ind d ^ "<footnote_ref label=\"" ^ escapeHtml label ^ "\" />\n")
        | MdAst.SoftBreak _ => out (ind d ^ "<softbreak />\n")
        | MdAst.HardBreak _ => out (ind d ^ "<linebreak />\n")

      fun emitBlk d blk =
        case blk of
          MdAst.Heading {level, children, span, ...} =>
            (out (ind d ^ "<heading sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\" level=\"" ^ Int.toString level ^ "\">\n");
             List.app (emitInl (d + 1)) children;
             out (ind d ^ "</heading>\n"))
        | MdAst.Paragraph {children, span} =>
            (out (ind d ^ "<paragraph sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">\n");
             List.app (emitInl (d + 1)) children;
             out (ind d ^ "</paragraph>\n"))
        | MdAst.CodeBlock {info, text, span, ...} =>
            let val infoAttr = if info = "" then "" else " info=\"" ^ escapeHtml info ^ "\"" in
              out (ind d ^ "<code_block sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\"" ^ infoAttr ^ ">");
              out (escapeHtml text);
              out "</code_block>\n"
            end
        | MdAst.MathBlock {tex, span} =>
            (out (ind d ^ "<math_block sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">");
             out (escapeHtml tex); out "</math_block>\n")
        | MdAst.HtmlBlock {html, span} =>
            (out (ind d ^ "<html_block sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">");
             out (escapeHtml html); out "</html_block>\n")
        | MdAst.Quote {blocks, span} =>
            (out (ind d ^ "<block_quote sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">\n");
             List.app (emitBlk (d + 1)) blocks;
             out (ind d ^ "</block_quote>\n"))
        | MdAst.Alert {kind, blocks, span} =>
            (out (ind d ^ "<alert kind=\"" ^ #1 (alertSlug kind) ^ "\" sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">\n");
             List.app (emitBlk (d + 1)) blocks;
             out (ind d ^ "</alert>\n"))
        | MdAst.List {ordered, start, tight, items, span} =>
            let
              val ty = if ordered then "ordered" else "bullet"
              val st = if ordered then " start=\"" ^ Int.toString start ^ "\"" else ""
            in
              out (ind d ^ "<list sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\" type=\"" ^ ty ^ "\"" ^ st
                   ^ " tight=\"" ^ Bool.toString tight ^ "\">\n");
              List.app (fn it =>
                let val chk = case #checked it of NONE => "" | SOME b => " checked=\"" ^ Bool.toString b ^ "\"" in
                  out (ind (d + 1) ^ "<item" ^ chk ^ ">\n");
                  List.app (emitBlk (d + 2)) (#blocks it);
                  out (ind (d + 1) ^ "</item>\n")
                end) items;
              out (ind d ^ "</list>\n")
            end
        | MdAst.Table {header, rows, span, ...} =>
            (out (ind d ^ "<table sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">\n");
             out (ind (d + 1) ^ "<table_header>\n");
             List.app (fn c => (out (ind (d + 2) ^ "<table_cell>\n"); List.app (emitInl (d + 3)) c; out (ind (d + 2) ^ "</table_cell>\n"))) header;
             out (ind (d + 1) ^ "</table_header>\n");
             List.app (fn r =>
               (out (ind (d + 1) ^ "<table_row>\n");
                List.app (fn c => (out (ind (d + 2) ^ "<table_cell>\n"); List.app (emitInl (d + 3)) c; out (ind (d + 2) ^ "</table_cell>\n"))) r;
                out (ind (d + 1) ^ "</table_row>\n"))) rows;
             out (ind d ^ "</table>\n"))
        | MdAst.DefList {entries, span} =>
            (out (ind d ^ "<def_list sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\">\n");
             List.app (fn e =>
               (out (ind (d + 1) ^ "<def_term>\n"); List.app (emitInl (d + 2)) (#term e); out (ind (d + 1) ^ "</def_term>\n");
                List.app (fn dbs => (out (ind (d + 1) ^ "<def_body>\n"); List.app (emitBlk (d + 2)) dbs; out (ind (d + 1) ^ "</def_body>\n"))) (#definitions e))) entries;
             out (ind d ^ "</def_list>\n"))
        | MdAst.Rule span => out (ind d ^ "<thematic_break sourcepos=\"" ^ MdPos.formatSourcePos span ^ "\" />\n")

      val () = out "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      val () = out "<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n"
      val () = out "<document xmlns=\"http://commonmark.org/xml/1.0\">\n"
      val () = List.app (emitBlk 1) (#blocks doc)
      val () = out "</document>\n"
    in
      CharBuf.contents buf
    end

  (* ---- Structured JSON AST export ---- *)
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
            Json.Object [("type", Json.String "alert"), ("kind", Json.String (#1 (alertSlug kind))),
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
            Json.Object [("format", Json.String "json"), ("data", Json.decode raw handle Json.Syntax _ => Json.String raw)]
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
