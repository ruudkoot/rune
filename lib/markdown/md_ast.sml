(* Full span-annotated Markdown AST, structural walkers, extractors & linter (M1). *)

(* Implements: MD_AST *)
structure MdAst :> MD_AST =
struct
  datatype alignment =
      AlignDefault
    | AlignLeft
    | AlignCenter
    | AlignRight

  datatype alert_kind =
      AlertNote
    | AlertTip
    | AlertImportant
    | AlertWarning
    | AlertCaution

  datatype fm_kind =
      FmYaml
    | FmToml
    | FmJson

  type frontmatter = {kind : fm_kind, raw : string, span : MdPos.span}

  type link_def = {
    label : string,
    normalized : string,
    destination : string,
    title : string option,
    span : MdPos.span
  }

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

  type 'block list_item_data = {
    checked : bool option,
    blocks : 'block list,
    span : MdPos.span
  }

  type 'block def_entry_data = {
    term : inline list,
    definitions : 'block list list,
    span : MdPos.span
  }

  type 'block footnote_def_data = {
    label : string,
    blocks : 'block list,
    span : MdPos.span
  }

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

  type list_item = block list_item_data
  type def_entry = block def_entry_data
  type footnote_def = block footnote_def_data

  type document = {
    frontmatter : frontmatter option,
    blocks : block list,
    linkDefs : link_def list,
    footnotes : footnote_def list,
    span : MdPos.span
  }

  type toc_entry = {
    level : int,
    text : string,
    slug : string,
    span : MdPos.span
  }

  type link_info = {
    destination : string,
    title : string option,
    text : string,
    span : MdPos.span
  }

  type image_info = {
    source : string,
    title : string option,
    alt : string,
    span : MdPos.span
  }

  type task_info = {
    index : int,
    checked : bool,
    text : string,
    span : MdPos.span
  }

  fun listEq eq (xs, ys) =
    List.length xs = List.length ys andalso ListPair.all eq (xs, ys)

  fun equalInline (a, b) =
    case (a, b) of
      (Text x, Text y) => #text x = #text y
    | (Code x, Code y) => #text x = #text y
    | (Emphasis x, Emphasis y) => listEq equalInline (#children x, #children y)
    | (Strong x, Strong y) => listEq equalInline (#children x, #children y)
    | (Strikethrough x, Strikethrough y) => listEq equalInline (#children x, #children y)
    | (Link x, Link y) =>
        #destination x = #destination y
        andalso #title x = #title y
        andalso #autolink x = #autolink y
        andalso listEq equalInline (#children x, #children y)
    | (Image x, Image y) =>
        #source x = #source y
        andalso #title x = #title y
        andalso listEq equalInline (#alt x, #alt y)
    | (InlineHtml x, InlineHtml y) => #html x = #html y
    | (InlineMath x, InlineMath y) => #tex x = #tex y
    | (FootnoteRef x, FootnoteRef y) => #label x = #label y
    | (SoftBreak _, SoftBreak _) => true
    | (HardBreak _, HardBreak _) => true
    | _ => false

  fun equalBlock (a, b) =
    case (a, b) of
      (Heading x, Heading y) =>
        #level x = #level y andalso #id x = #id y andalso listEq equalInline (#children x, #children y)
    | (Paragraph x, Paragraph y) => listEq equalInline (#children x, #children y)
    | (CodeBlock x, CodeBlock y) => #info x = #info y andalso #text x = #text y
    | (MathBlock x, MathBlock y) => #tex x = #tex y
    | (HtmlBlock x, HtmlBlock y) => #html x = #html y
    | (Quote x, Quote y) => listEq equalBlock (#blocks x, #blocks y)
    | (Alert x, Alert y) => #kind x = #kind y andalso listEq equalBlock (#blocks x, #blocks y)
    | (List x, List y) =>
        #ordered x = #ordered y andalso #start x = #start y andalso #tight x = #tight y
        andalso listEq (fn (i1, i2) => #checked i1 = #checked i2 andalso listEq equalBlock (#blocks i1, #blocks i2))
                  (#items x, #items y)
    | (Table x, Table y) =>
        #align x = #align y
        andalso listEq (listEq equalInline) (#header x, #header y)
        andalso listEq (listEq (listEq equalInline)) (#rows x, #rows y)
    | (DefList x, DefList y) =>
        listEq (fn (e1, e2) =>
          listEq equalInline (#term e1, #term e2)
          andalso listEq (listEq equalBlock) (#definitions e1, #definitions e2))
          (#entries x, #entries y)
    | (Rule _, Rule _) => true
    | _ => false

  fun equalFrontmatter (NONE, NONE) = true
    | equalFrontmatter (SOME (x : frontmatter), SOME (y : frontmatter)) =
        #kind x = #kind y andalso #raw x = #raw y
    | equalFrontmatter _ = false

  fun equalFootnote (x : footnote_def, y : footnote_def) =
    #label x = #label y andalso listEq equalBlock (#blocks x, #blocks y)

  fun equal (a : document, b : document) =
    equalFrontmatter (#frontmatter a, #frontmatter b)
    andalso listEq equalBlock (#blocks a, #blocks b)
    andalso listEq equalFootnote (#footnotes a, #footnotes b)

  fun blockSpan b =
    case b of
      Heading {span, ...} => span
    | Paragraph {span, ...} => span
    | CodeBlock {span, ...} => span
    | MathBlock {span, ...} => span
    | HtmlBlock {span, ...} => span
    | Quote {span, ...} => span
    | Alert {span, ...} => span
    | List {span, ...} => span
    | Table {span, ...} => span
    | DefList {span, ...} => span
    | Rule span => span

  fun inlineSpan i =
    case i of
      Text {span, ...} => span
    | Code {span, ...} => span
    | Emphasis {span, ...} => span
    | Strong {span, ...} => span
    | Strikethrough {span, ...} => span
    | Link {span, ...} => span
    | Image {span, ...} => span
    | InlineHtml {span, ...} => span
    | InlineMath {span, ...} => span
    | FootnoteRef {span, ...} => span
    | SoftBreak span => span
    | HardBreak span => span

  fun plainText (xs : inline list) : string =
    let
      val buf = CharBuf.new 32
      fun go [] = ()
        | go (i :: rest) =
            (case i of
               Text {text, ...} => CharBuf.pushString (buf, text)
             | Code {text, ...} => CharBuf.pushString (buf, text)
             | Emphasis {children, ...} => go children
             | Strong {children, ...} => go children
             | Strikethrough {children, ...} => go children
             | Link {children, ...} => go children
             | Image {alt, ...} => go alt
             | InlineHtml _ => ()
             | InlineMath {tex, ...} => CharBuf.pushString (buf, tex)
             | FootnoteRef {label, ...} => CharBuf.pushString (buf, "[^" ^ label ^ "]")
             | SoftBreak _ => CharBuf.pushChar (buf, #" ")
             | HardBreak _ => CharBuf.pushChar (buf, #"\n");
             go rest)
      val () = go xs
    in
      CharBuf.toString buf
    end

  val slugify = MdUnicode.slugify

  fun mapInlines (f : inline -> inline) (doc : document) : document =
    let
      fun mi (inl : inline) : inline =
        let
          val mapped =
            case inl of
              Emphasis {children, span} => Emphasis {children = List.map mi children, span = span}
            | Strong {children, span} => Strong {children = List.map mi children, span = span}
            | Strikethrough {children, span} => Strikethrough {children = List.map mi children, span = span}
            | Link {destination, title, label, autolink, children, span} =>
                Link {destination = destination, title = title, label = label, autolink = autolink,
                      children = List.map mi children, span = span}
            | Image {source, title, label, alt, span} =>
                Image {source = source, title = title, label = label, alt = List.map mi alt, span = span}
            | other => other
        in
          f mapped
        end
      fun mb (b : block) : block =
        case b of
          Heading {level, id, style, children, span} =>
            Heading {level = level, id = id, style = style, children = List.map mi children, span = span}
        | Paragraph {children, span} => Paragraph {children = List.map mi children, span = span}
        | Quote {blocks, span} => Quote {blocks = List.map mb blocks, span = span}
        | Alert {kind, blocks, span} => Alert {kind = kind, blocks = List.map mb blocks, span = span}
        | List {ordered, start, tight, items, span} =>
            List {ordered = ordered, start = start, tight = tight,
                  items = List.map (fn it => {checked = #checked it, blocks = List.map mb (#blocks it), span = #span it}) items,
                  span = span}
        | Table {align, header, rows, span} =>
            Table {align = align, header = List.map (List.map mi) header,
                   rows = List.map (List.map (List.map mi)) rows, span = span}
        | DefList {entries, span} =>
            DefList {entries = List.map (fn e => {term = List.map mi (#term e),
                                                  definitions = List.map (List.map mb) (#definitions e),
                                                  span = #span e}) entries,
                     span = span}
        | other => other
    in
      {
        frontmatter = #frontmatter doc,
        blocks = List.map mb (#blocks doc),
        linkDefs = #linkDefs doc,
        footnotes = List.map (fn fnDef => {label = #label fnDef, blocks = List.map mb (#blocks fnDef), span = #span fnDef}) (#footnotes doc),
        span = #span doc
      }
    end

  fun foldBlocks (f : block * 'a -> 'a) (init : 'a) (doc : document) : 'a =
    let
      fun fb (b : block, acc : 'a) : 'a =
        let val acc1 = f (b, acc) in
          case b of
            Quote {blocks, ...} => List.foldl fb acc1 blocks
          | Alert {blocks, ...} => List.foldl fb acc1 blocks
          | List {items, ...} => List.foldl (fn (it, a) => List.foldl fb a (#blocks it)) acc1 items
          | DefList {entries, ...} =>
              List.foldl (fn (e, a) => List.foldl (fn (bs, a2) => List.foldl fb a2 bs) a (#definitions e)) acc1 entries
          | _ => acc1
        end
      val acc1 = List.foldl fb init (#blocks doc)
    in
      List.foldl (fn (fnDef, a) => List.foldl fb a (#blocks fnDef)) acc1 (#footnotes doc)
    end

  fun extractToc (doc : document) : toc_entry list =
    let
      val seen : int StringMap.map ref = ref StringMap.empty
      fun uniqueSlug (base : string) : string =
        let val b = if base = "" then "section" else base in
          case StringMap.find (!seen, b) of
            NONE => (seen := StringMap.insert (!seen, b, 1); b)
          | SOME k =>
              let
                fun findFree n =
                  let val cand = b ^ "-" ^ Int.toString n in
                    case StringMap.find (!seen, cand) of
                      NONE => (seen := StringMap.insert (StringMap.insert (!seen, b, n + 1), cand, 1); cand)
                    | SOME _ => findFree (n + 1)
                  end
              in
                findFree k
              end
        end
      val revEntries =
        foldBlocks (fn (b, acc) =>
          case b of
            Heading {level, id, children, span, ...} =>
              let
                val txt = plainText children
                val base = case id of SOME explicit => explicit | NONE => slugify txt
                val sl = uniqueSlug base
              in
                {level = level, text = txt, slug = sl, span = span} :: acc
              end
          | _ => acc) [] doc
    in
      List.rev revEntries
    end

  fun foldInlinesInDoc (f : inline * 'a -> 'a) (init : 'a) (doc : document) : 'a =
    let
      fun fi (inl : inline, acc : 'a) : 'a =
        let val acc1 = f (inl, acc) in
          case inl of
            Emphasis {children, ...} => List.foldl fi acc1 children
          | Strong {children, ...} => List.foldl fi acc1 children
          | Strikethrough {children, ...} => List.foldl fi acc1 children
          | Link {children, ...} => List.foldl fi acc1 children
          | Image {alt, ...} => List.foldl fi acc1 alt
          | _ => acc1
        end
    in
      foldBlocks (fn (b, acc) =>
        case b of
          Heading {children, ...} => List.foldl fi acc children
        | Paragraph {children, ...} => List.foldl fi acc children
        | Table {header, rows, ...} =>
            let
              val a1 = List.foldl (fn (cell, a) => List.foldl fi a cell) acc header
            in
              List.foldl (fn (row, a) => List.foldl (fn (cell, a2) => List.foldl fi a2 cell) a row) a1 rows
            end
        | DefList {entries, ...} => List.foldl (fn (e, a) => List.foldl fi a (#term e)) acc entries
        | _ => acc) init doc
    end

  fun extractLinks (doc : document) : link_info list =
    List.rev (foldInlinesInDoc (fn (inl, acc) =>
      case inl of
        Link {destination, title, children, span, ...} =>
          {destination = destination, title = title, text = plainText children, span = span} :: acc
      | _ => acc) [] doc)

  fun extractImages (doc : document) : image_info list =
    List.rev (foldInlinesInDoc (fn (inl, acc) =>
      case inl of
        Image {source, title, alt, span, ...} =>
          {source = source, title = title, alt = plainText alt, span = span} :: acc
      | _ => acc) [] doc)

  fun extractCodeBlocks (doc : document) : (string * string * MdPos.span) list =
    List.rev (foldBlocks (fn (b, acc) =>
      case b of
        CodeBlock {info, text, span, ...} => (info, text, span) :: acc
      | _ => acc) [] doc)

  fun extractTasks (doc : document) : task_info list =
    let
      val idx = ref 0
      fun walkBlock (b : block, acc : task_info list) : task_info list =
        case b of
          List {items, ...} =>
            List.foldl (fn (it, a) =>
              let
                val a1 =
                  case #checked it of
                    NONE => a
                  | SOME chk =>
                      let
                        val i = !idx
                        val () = idx := i + 1
                        val txt =
                          case #blocks it of
                            Paragraph {children, ...} :: _ => plainText children
                          | _ => ""
                      in
                        {index = i, checked = chk, text = txt, span = #span it} :: a
                      end
              in
                List.foldl walkBlock a1 (#blocks it)
              end) acc items
        | Quote {blocks, ...} => List.foldl walkBlock acc blocks
        | Alert {blocks, ...} => List.foldl walkBlock acc blocks
        | DefList {entries, ...} =>
            List.foldl (fn (e, a) => List.foldl (fn (bs, a2) => List.foldl walkBlock a2 bs) a (#definitions e)) acc entries
        | _ => acc
      val acc1 = List.foldl walkBlock [] (#blocks doc)
      val revTasks = List.foldl (fn (fnDef, a) => List.foldl walkBlock a (#blocks fnDef)) acc1 (#footnotes doc)
    in
      List.rev revTasks
    end

  fun lint (doc : document) : MdPos.warning list =
    let
      val warns = ref ([] : MdPos.warning list)
      fun add (kind, code, msg, sp) =
        warns := {kind = kind, code = code, message = msg, span = sp} :: !warns

      (* 1. Duplicate link definitions *)
      val seenDefs : unit StringMap.map ref = ref StringMap.empty
      val () =
        List.app (fn ld =>
          case StringMap.find (!seenDefs, #normalized ld) of
            SOME () => add (MdPos.DuplicateLinkDef, "W001", "duplicate link reference definition: " ^ #label ld, #span ld)
          | NONE => seenDefs := StringMap.insert (!seenDefs, #normalized ld, ())) (#linkDefs doc)

      (* 2. Duplicate footnote definitions *)
      val seenFns : unit StringMap.map ref = ref StringMap.empty
      val () =
        List.app (fn fnDef =>
          case StringMap.find (!seenFns, #label fnDef) of
            SOME () => add (MdPos.DuplicateFootnoteDef, "W002", "duplicate footnote definition: " ^ #label fnDef, #span fnDef)
          | NONE => seenFns := StringMap.insert (!seenFns, #label fnDef, ())) (#footnotes doc)

      (* 3. Skipped heading levels (e.g. H1 directly to H3) *)
      val lastLevel = ref 0
      val () =
        foldBlocks (fn (b, ()) =>
          case b of
            Heading {level, span, ...} =>
              (if !lastLevel > 0 andalso level > !lastLevel + 1 then
                 add (MdPos.SkippedHeadingLevel, "W003",
                      "heading level skipped from H" ^ Int.toString (!lastLevel) ^ " to H" ^ Int.toString level,
                      span)
               else ();
               lastLevel := level)
          | _ => ()) () doc

      (* 4. Used link labels, empty link targets, broken footnote refs *)
      val usedDefs : unit StringMap.map ref = ref StringMap.empty
      val () =
        foldInlinesInDoc (fn (inl, ()) =>
          case inl of
            Link {destination, label, span, ...} =>
              (if destination = "" then
                 add (MdPos.EmptyLinkTarget, "W004", "link has empty destination", span)
               else ();
               case label of
                 SOME l => usedDefs := StringMap.insert (!usedDefs, MdUnicode.normalizeLabel l, ())
               | NONE => ())
          | Image {source, label, span, ...} =>
              (if source = "" then
                 add (MdPos.EmptyLinkTarget, "W004", "image has empty source", span)
               else ();
               case label of
                 SOME l => usedDefs := StringMap.insert (!usedDefs, MdUnicode.normalizeLabel l, ())
               | NONE => ())
          | FootnoteRef {label, span} =>
              (case StringMap.find (!seenFns, label) of
                 NONE => add (MdPos.BrokenFootnoteRef, "W005", "undefined footnote reference: [^" ^ label ^ "]", span)
               | SOME () => ())
          | _ => ()) () doc

      (* 5. Unused link definitions *)
      val () =
        List.app (fn ld =>
          case StringMap.find (!usedDefs, #normalized ld) of
            NONE => add (MdPos.UnusedLinkDef, "W006", "unused link reference definition: [" ^ #label ld ^ "]", #span ld)
          | SOME () => ()) (#linkDefs doc)
    in
      List.rev (!warns)
    end
end
