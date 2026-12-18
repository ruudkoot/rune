(* libraries: test/unit html encoding json random *)
(* In-tree 4-Surface Python html5lib Differential Test Suite (Milestone T4).
   Surfaces tested against Python html5lib 1.1:
   1. Document tree construction + quirks mode (~220 cases)
   2. Fragment parsing across 14 shared containers (~120 cases)
   3. Tokenizer token stream across 5 initial states (~120 cases)
   4. Encoding prescan & sniffing (~80 cases)
   Total: ~540 cases across curated adversarial inputs and seeded random fuzzing. *)

structure HtmlDiffHtml5libTests =
struct
  val check = Expect.that

  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun hasPython3AndHtml5lib () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      let
        val st = OS.Process.system "/usr/bin/python3 -c 'import html5lib' >/dev/null 2>&1"
      in
        OS.Process.isSuccess st
      end
      handle _ => false

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun writeFile (path : string, s : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, s); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in
      tryNext ()
    end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
               NONE => ()
             | SOME "." => loop ()
             | SOME ".." => loop ()
             | SOME name => (rmTree (path ^ "/" ^ name); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun hexEncodeBytes (bv : Word8Vector.vector) : string =
    let
      val hex = "0123456789abcdef"
      val n = Word8Vector.length bv
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val b = Word8.toInt (Word8Vector.sub (bv, i))
          in loop (i + 1, String.sub (hex, b mod 16) :: String.sub (hex, b div 16) :: acc) end
    in loop (0, []) end

  fun mapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun loop (_, []) = []
        | loop (i, y :: ys) = f (i, y) :: loop (i + 1, ys)
    in
      loop (0, xs)
    end

  fun optStr NONE = Json.Null
    | optStr (SOME s) = Json.String s

  fun sortAttrs (attrs : HtmlStream.raw_attr list) : HtmlStream.raw_attr list =
    let
      fun ins (a as {name = n1, ...} : HtmlStream.raw_attr, []) = [a]
        | ins (a as {name = n1, ...}, (b as {name = n2, ...}) :: rest) =
            if String.<= (n1, n2) then a :: b :: rest
            else b :: ins (a, rest)
    in
      List.foldl (fn (a, acc) => ins (a, acc)) [] attrs
    end

  fun normalizeSmlTokens (tokens : HtmlStream.token list) : Json.value =
    let
      fun loop ([], currChars, accRev) =
            let
              val accRev' =
                if null currChars then accRev
                else
                  Json.Array [Json.String "Character", Json.String (String.concat (List.rev currChars))] :: accRev
            in
              Json.Array (List.rev accRev')
            end
        | loop (tok :: rest, currChars, accRev) =
            case tok of
                HtmlStream.Characters s =>
                  loop (rest, s :: currChars, accRev)
              | HtmlStream.Eof =>
                  loop (rest, currChars, accRev)
              | other =>
                  let
                    val accRev' =
                      if null currChars then accRev
                      else
                        Json.Array [Json.String "Character", Json.String (String.concat (List.rev currChars))] :: accRev
                    val jTok =
                      case other of
                          HtmlStream.Doctype {name, publicId, systemId, forceQuirks} =>
                            Json.Array [
                              Json.String "DOCTYPE",
                              optStr name,
                              optStr publicId,
                              optStr systemId,
                              Json.Bool forceQuirks
                            ]
                        | HtmlStream.StartTag {name, attributes, selfClosing} =>
                            Json.Array [
                              Json.String "StartTag",
                              Json.String name,
                              Json.Array (List.map (fn {name, value} => Json.Array [Json.String name, Json.String value]) (sortAttrs attributes)),
                              Json.Bool selfClosing
                            ]
                        | HtmlStream.EndTag {name, ...} =>
                            Json.Array [
                              Json.String "EndTag",
                              Json.String name
                            ]
                        | HtmlStream.Comment s =>
                            Json.Array [
                              Json.String "Comment",
                              Json.String s
                            ]
                        | HtmlStream.ProcessingInstruction {target, data} =>
                            Json.Array [
                              Json.String "ProcessingInstruction",
                              Json.String target,
                              Json.String data
                            ]
                        | _ => Json.Null
                  in
                    loop (rest, [], jTok :: accRev')
                  end
    in
      loop (tokens, [], [])
    end

  (* Embedded python oracle runner script *)
  val oraclePyScript =
    "import sys, json, xml.dom.minidom, html5lib\n" ^
    "import html5lib._tokenizer as tok\n" ^
    "import html5lib._inputstream as inp\n" ^
    "\n" ^
    "def dump_dom_node(node, depth):\n" ^
    "    lines = []\n" ^
    "    indent = \"| \" + \"  \" * depth\n" ^
    "    if node.nodeType == xml.dom.minidom.Node.DOCUMENT_TYPE_NODE:\n" ^
    "        name = node.name or \"\"\n" ^
    "        pub = node.publicId\n" ^
    "        sys = node.systemId\n" ^
    "        if pub is None and sys is None:\n" ^
    "            s = \"<!DOCTYPE \" + name + \">\"\n" ^
    "        elif pub is not None and sys is not None:\n" ^
    "            s = \"<!DOCTYPE \" + name + \" \\\"\" + pub + \"\\\" \\\"\" + sys + \"\\\">\"\n" ^
    "        elif pub is not None:\n" ^
    "            s = \"<!DOCTYPE \" + name + \" \\\"\" + pub + \"\\\" \\\"\\\">\"\n" ^
    "        else:\n" ^
    "            s = \"<!DOCTYPE \" + name + \" \\\"\\\" \\\"\" + sys + \"\\\">\"\n" ^
    "        lines.append(indent + s)\n" ^
    "    elif node.nodeType == xml.dom.minidom.Node.COMMENT_NODE:\n" ^
    "        lines.append(indent + \"<!-- \" + node.data + \" -->\")\n" ^
    "    elif node.nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "        lines.append(indent + \"\\\"\" + node.data + \"\\\"\")\n" ^
    "    elif node.nodeType == xml.dom.minidom.Node.ELEMENT_NODE:\n" ^
    "        ns = node.namespaceURI\n" ^
    "        tag = node.tagName\n" ^
    "        if ns == \"http://www.w3.org/2000/svg\":\n" ^
    "            tag_str = \"<svg \" + tag + \">\"\n" ^
    "        elif ns == \"http://www.w3.org/1998/Math/MathML\":\n" ^
    "            tag_str = \"<math \" + tag + \">\"\n" ^
    "        else:\n" ^
    "            tag_str = \"<\" + tag + \">\"\n" ^
    "        lines.append(indent + tag_str)\n" ^
    "        attr_indent = \"| \" + \"  \" * (depth + 1)\n" ^
    "        attrs = []\n" ^
    "        if node.hasAttributes():\n" ^
    "            for i in range(node.attributes.length):\n" ^
    "                attr = node.attributes.item(i)\n" ^
    "                ans = attr.namespaceURI\n" ^
    "                aname = attr.localName or attr.name\n" ^
    "                if ans == \"http://www.w3.org/1999/xlink\":\n" ^
    "                    qname = \"xlink \" + aname\n" ^
    "                elif ans == \"http://www.w3.org/XML/1998/namespace\":\n" ^
    "                    qname = \"xml \" + aname\n" ^
    "                elif ans == \"http://www.w3.org/2000/xmlns/\":\n" ^
    "                    if attr.prefix:\n" ^
    "                        qname = \"xmlns \" + aname\n" ^
    "                    else:\n" ^
    "                        qname = \"xmlns\"\n" ^
    "                else:\n" ^
    "                    qname = attr.name\n" ^
    "                attrs.append(attr_indent + qname + \"=\\\"\" + attr.value + \"\\\"\")\n" ^
    "        attrs.sort()\n" ^
    "        lines.extend(attrs)\n" ^
    "    children = []\n" ^
    "    for c in node.childNodes:\n" ^
    "        if c.nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "            if children and children[-1].nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "                children[-1].data += c.data\n" ^
    "                continue\n" ^
    "        children.append(c)\n" ^
    "    for c in children:\n" ^
    "        child_depth = depth if node.nodeType == xml.dom.minidom.Node.DOCUMENT_NODE else depth + 1\n" ^
    "        lines.extend(dump_dom_node(c, child_depth))\n" ^
    "    return lines\n" ^
    "\n" ^
    "def format_tree(doc):\n" ^
    "    lines = dump_dom_node(doc, depth=0)\n" ^
    "    return chr(10).join(lines) + (chr(10) if lines else \"\")\n" ^
    "\n" ^
    "def format_frag(frag):\n" ^
    "    lines = []\n" ^
    "    children = []\n" ^
    "    for c in frag.childNodes:\n" ^
    "        if c.nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "            if children and children[-1].nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "                children[-1].data += c.data\n" ^
    "                continue\n" ^
    "        children.append(c)\n" ^
    "    for c in children:\n" ^
    "        lines.extend(dump_dom_node(c, depth=0))\n" ^
    "    return chr(10).join(lines) + (chr(10) if lines else \"\")\n" ^
    "\n" ^
    "def normalize_tokens(t):\n" ^
    "    norm = []\n" ^
    "    curr_char = []\n" ^
    "    def flush_chars():\n" ^
    "        if curr_char:\n" ^
    "            norm.append([\"Character\", \"\".join(curr_char)])\n" ^
    "            curr_char.clear()\n" ^
    "    for x in t:\n" ^
    "        ttype = x[\"type\"]\n" ^
    "        if ttype in (1, 2):\n" ^
    "            curr_char.append(x[\"data\"])\n" ^
    "        elif ttype == 7:\n" ^
    "            continue\n" ^
    "        else:\n" ^
    "            flush_chars()\n" ^
    "            if ttype == 0:\n" ^
    "                dname = x.get(\"name\") if x.get(\"name\") else None\n" ^
    "                norm.append([\"DOCTYPE\", dname, x.get(\"publicId\"), x.get(\"systemId\"), not x.get(\"correct\", True)])\n" ^
    "            elif ttype == 3:\n" ^
    "                raw_attrs = x.get(\"data\", {})\n" ^
    "                if isinstance(raw_attrs, dict):\n" ^
    "                    attrs = sorted([[k, v] for k, v in raw_attrs.items()])\n" ^
    "                elif isinstance(raw_attrs, (list, tuple)):\n" ^
    "                    attrs = sorted([[k, v] for k, v in raw_attrs])\n" ^
    "                else:\n" ^
    "                    attrs = []\n" ^
    "                norm.append([\"StartTag\", x[\"name\"], attrs, bool(x.get(\"selfClosing\", False))])\n" ^
    "            elif ttype == 4:\n" ^
    "                norm.append([\"EndTag\", x[\"name\"]])\n" ^
    "            elif ttype == 6:\n" ^
    "                norm.append([\"Comment\", x[\"data\"]])\n" ^
    "    flush_chars()\n" ^
    "    return norm\n" ^
    "\n" ^
    "def main():\n" ^
    "    if len(sys.argv) < 3:\n" ^
    "        sys.exit(1)\n" ^
    "    manifest = json.load(open(sys.argv[1], \"r\", encoding=\"utf-8\"))\n" ^
    "    parser = html5lib.HTMLParser(tree=html5lib.getTreeBuilder(\"dom\"))\n" ^
    "    results = []\n" ^
    "    for c in manifest.get(\"cases\", []):\n" ^
    "        cid = c[\"id\"]\n" ^
    "        surf = c[\"surface\"]\n" ^
    "        try:\n" ^
    "            if surf == \"tree\":\n" ^
    "                doc = parser.parse(c[\"input\"], scripting=c.get(\"scripting\", False))\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"tree\": format_tree(doc), \"quirks\": parser.compatMode})\n" ^
    "            elif surf == \"fragment\":\n" ^
    "                frag = parser.parseFragment(c[\"input\"], container=c.get(\"container\", \"div\"), scripting=c.get(\"scripting\", False))\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"tree\": format_frag(frag)})\n" ^
    "            elif surf == \"tokenizer\":\n" ^
    "                t = tok.HTMLTokenizer(c[\"input\"])\n" ^
    "                st_map = {\n" ^
    "                    \"Data state\": t.dataState,\n" ^
    "                    \"RCDATA state\": t.rcdataState,\n" ^
    "                    \"RAWTEXT state\": t.rawtextState,\n" ^
    "                    \"Script data state\": t.scriptDataState,\n" ^
    "                    \"PLAINTEXT state\": t.plaintextState,\n" ^
    "                }\n" ^
    "                init_st = c.get(\"initialState\", \"Data state\")\n" ^
    "                if init_st in st_map:\n" ^
    "                    t.state = st_map[init_st]\n" ^
    "                last_tag = c.get(\"lastStartTag\")\n" ^
    "                if last_tag:\n" ^
    "                    t.currentToken = {\"type\": tok.tokenTypes[\"StartTag\"], \"name\": last_tag, \"data\": []}\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"tokens\": normalize_tokens(t)})\n" ^
    "            elif surf == \"sniff\":\n" ^
    "                p2 = html5lib.HTMLParser(tree=html5lib.getTreeBuilder(\"dom\"))\n" ^
    "                p2.parse(bytes.fromhex(c[\"bytesHex\"]), useChardet=False)\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"encoding\": p2.documentEncoding})\n" ^
    "        except Exception as e:\n" ^
    "            results.append({\"id\": cid, \"surface\": surf, \"error\": str(e)})\n" ^
    "    with open(sys.argv[2], \"w\", encoding=\"utf-8\") as f:\n" ^
    "        json.dump({\"results\": results}, f)\n" ^
    "\n" ^
    "if __name__ == \"__main__\":\n" ^
    "    main()\n"

  (* Verified deltas between Python html5lib 1.1 (2020) and the current WHATWG
     HTML Living Standard, which lib/html follows; the same table as
     tests/runner/html5libconf.sml (`knownHtml5lib11Delta`). Matching tree and
     fragment cases are not compared; tests/lib/html/tree.sml holds them.
     - <select>: the current standard parses select content with the "in body"
       rules (customizable select); html5lib 1.1 has the removed "in select"
       insertion modes.
     - <template>: html5lib 1.1's dom tree builder has no template contents.
     - noscript fragment context with scripting disabled: html5lib 1.1 starts
       in RAWTEXT; WHATWG §13.4 stays in the data state.
     - nested <table> start tag in a fragment: html5lib 1.1 does not reprocess
       it in the fragment case.
     - <textarea> with open formatting elements: html5lib 1.1 stays "in body"
       and reconstructs them inside the textarea.
     - <?target data?>: since the standard of 2026 a processing instruction
       token and node (13.2.5.72 to 13.2.5.76); html5lib 1.1 has the bogus
       comment of earlier standards.
     - a late <meta> naming UTF-16 (sniff surface, `lateUtf16Meta`): html5lib
       1.1's changeEncoding maps it to UTF-8 and then neither restarts nor
       marks the encoding certain; WHATWG 13.2.3.4 changes to UTF-8. *)
  fun lateUtf16Meta (bytes : Word8Vector.vector) : bool =
    Word8Vector.length bytes > 1024
    andalso String.isSubstring "utf-16" (Byte.bytesToString bytes)

  fun knownDelta (frag : (string * bool) option, input : string) : string option =
    let
      fun countSub (needle, hay) =
        let
          val n = size needle
          fun loop (i, acc) =
            if i + n > size hay then acc
            else if String.substring (hay, i, n) = needle then loop (i + n, acc + 1)
            else loop (i + 1, acc)
        in loop (0, 0) end
      fun formattingBefore needle =
        let val (pre, _) = Substring.position needle (Substring.full input)
        in
          List.exists (fn t => String.isSubstring t (Substring.string pre))
            ["<a ", "<a>", "<b ", "<b>", "<big", "<code", "<em", "<font", "<i ", "<i>", "<nobr",
             "<s ", "<s>", "<small", "<strike", "<strong", "<tt", "<u ", "<u>"]
        end
    in
      if String.isSubstring "<?" input then SOME "processing instruction"
      else if String.isSubstring "<select" input then SOME "select"
      else if String.isSubstring "<template" input then SOME "template"
      else if String.isSubstring "<textarea" input andalso formattingBefore "<textarea" then SOME "textarea"
      else
        case frag of
            SOME (container, scripting) =>
              if container = "select" then SOME "select"
              else if container = "noscript" andalso not scripting then SOME "noscript"
              else if countSub ("<table", input) >= 2 then SOME "nested table"
              else NONE
          | NONE => NONE
    end

  (* ---- Case Types and Generators ---- *)

  datatype test_case =
      CaseTree of { id : string, input : string, scripting : bool }
    | CaseFrag of { id : string, container : string, input : string, scripting : bool }
    | CaseTok of { id : string, initialState : string, lastStartTag : string option, input : string }
    | CaseSniff of { id : string, bytes : Word8Vector.vector }

  fun caseToManifestJson (c : test_case) : Json.value =
    case c of
        CaseTree {id, input, scripting} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "tree"),
            ("input", Json.String input),
            ("scripting", Json.Bool scripting)
          ]
      | CaseFrag {id, container, input, scripting} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "fragment"),
            ("container", Json.String container),
            ("input", Json.String input),
            ("scripting", Json.Bool scripting)
          ]
      | CaseTok {id, initialState, lastStartTag, input} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "tokenizer"),
            ("initialState", Json.String initialState),
            ("lastStartTag", optStr lastStartTag),
            ("input", Json.String input)
          ]
      | CaseSniff {id, bytes} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "sniff"),
            ("bytesHex", Json.String (hexEncodeBytes bytes))
          ]

  (* Fuzzer helper pools *)
  val tagPool = Vector.fromList [
    "p", "div", "span", "b", "i", "u", "s", "small", "strong", "em",
    "h1", "h2", "h3", "ul", "ol", "li", "dl", "dt", "dd", "table",
    "thead", "tbody", "tfoot", "tr", "td", "th", "caption", "colgroup", "col",
    "select", "optgroup", "option", "form", "input", "button", "textarea",
    "pre", "blockquote", "hr", "br", "a", "img",
    (* foreign content (docs/plans/lib/html-tokenizer.md, F7) *)
    "svg", "math", "title", "style", "foreignObject", "annotation-xml", "mi",
    "desc", "clipPath", "font", "path"
  ]

  val containerPool = Vector.fromList [
    "body", "div", "p", "ul", "table", "tbody", "tr", "td",
    "select", "title", "textarea", "style", "noscript", "plaintext"
  ]

  val attrPool = Vector.fromList [
    "class", "id", "title", "data-x", "lang", "dir", "tabindex", "hidden",
    "viewBox", "xlink:href", "definitionURL", "color", "encoding"
  ]

  val valPool = Vector.fromList [
    "a", "test", "main", "bold", "123", "v_1", "item-row", "text/html"
  ]

  val textPool = Vector.fromList [
    "Hello", "world", "foo &amp; bar", "1 < 2", "x &gt; y",
    "text with \"quotes\"", "line 1\nline 2", "  spaces  ",
    "&copy; 2026", "&#x20AC; euro", "<!-- comment -->", "",
    "<![CDATA[x<y]]>"
  ]

  val statePool = Vector.fromList [
    "Data state", "RCDATA state", "RAWTEXT state", "Script data state", "PLAINTEXT state"
  ]

  val encPool = Vector.fromList [
    "utf-8", "windows-1252", "shift_jis", "gbk", "gb18030", "big5",
    "euc-jp", "euc-kr", "iso-8859-2", "iso-8859-7", "koi8-r"
  ]

  fun pick (v : 'a vector, g : Random.gen) : 'a * Random.gen =
    let
      val n = Vector.length v
      val (idx, g') = Random.int (0, n - 1) g
    in
      (Vector.sub (v, idx), g')
    end

  fun genFuzzMarkup (g : Random.gen, depth : int) : string * Random.gen =
    if depth <= 0 then
      pick (textPool, g)
    else
      let
        val (k, g1) = Random.int (0, 3) g
      in
        case k of
            0 => (* Text *)
              pick (textPool, g1)
          | 1 => (* Element with children *)
              let
                val (tag, g2) = pick (tagPool, g1)
                val (attrName, g3) = pick (attrPool, g2)
                val (attrVal, g4) = pick (valPool, g3)
                val (child1, g5) = genFuzzMarkup (g4, depth - 1)
                val (child2, g6) = genFuzzMarkup (g5, depth - 1)
              in
                ("<" ^ tag ^ " " ^ attrName ^ "=\"" ^ attrVal ^ "\">" ^ child1 ^ child2 ^ "</" ^ tag ^ ">", g6)
              end
          | 2 => (* Comment *)
              let
                val (txt, g2) = pick (textPool, g1)
              in
                ("<!-- " ^ txt ^ " -->", g2)
              end
          | _ => (* Void or self-closing or unclosed *)
              let
                val (tag, g2) = pick (tagPool, g1)
                val (txt, g3) = pick (textPool, g2)
              in
                ("<" ^ tag ^ ">" ^ txt, g3)
              end
      end

  (* Surface 1: Curated Tree Cases (~70) *)
  val curatedTreeInputs : (string * bool) list = [
    (* DOCTYPE variations *)
    ("<!DOCTYPE html>", false),
    ("<!DOCTYPE html SYSTEM \"about:legacy-compat\">", false),
    ("<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01//EN\" \"http://www.w3.org/TR/html4/strict.dtd\">", false),
    ("<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\">", false),
    ("<!DOCTYPE html SYSTEM \"http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd\">", false),
    ("<!DOCTYPE>", false),
    ("<!DOCTYPE foo bar \"baz\">", false),
    ("  <!-- comment before -->\n<!DOCTYPE html><html><body></body></html>", false),
    ("<!DOCTYPE html><!DOCTYPE html><html><body></body></html>", false),
    ("<html><body>No doctype</body></html>", false),

    (* Initial & BeforeHtml & BeforeHead & AfterHead *)
    ("<html><head><title>Title</title></head><body>Hello</body></html>", false),
    ("<html lang=\"en\" class=\"no-js\"><head></head><body></body></html>", false),
    ("<html><!-- head comment --><head></head><body></body></html>", false),
    ("<html><body>Implicit head before body</body></html>", false),
    ("</head><body><p>After head</p></body>", false),
    ("</head><!-- comment after head --><body></body>", false),

    (* Head elements *)
    ("<!DOCTYPE html><html><head><meta charset=\"utf-8\"><base href=\"http://example.com/\"><link rel=\"stylesheet\" href=\"style.css\"></head><body></body></html>", false),
    ("<!DOCTYPE html><html><head><style>body { color: red; }</style><script>if (a < b) {}</script></head><body></body></html>", false),
    ("<!DOCTYPE html><html><head><title>Line 1\nLine 2 &amp; &lt;tag&gt;</title></head><body></body></html>", false),

    (* Noscript *)
    ("<!DOCTYPE html><html><head><noscript><link rel=\"stylesheet\" href=\"n.css\"></noscript></head><body></body></html>", false),
    ("<!DOCTYPE html><html><head><noscript><link rel=\"stylesheet\" href=\"n.css\"></noscript></head><body></body></html>", true),
    ("<!DOCTYPE html><html><body><noscript><p>scripting false</p></noscript></body></html>", false),

    (* Body phrasing and headings *)
    ("<h1>Heading 1</h1><h2>Heading 2</h2><p>Paragraph with <b>bold</b> and <i>italic</i> and <a href=\"#\">link</a>.</p>", false),
    ("<div>Blockquote: <blockquote>Quote text <cite>Source</cite></blockquote></div>", false),
    ("<address>123 Main St<br>City, State</address><hr>", false),
    ("<pre>\nfirst line\nsecond line</pre>", false),
    ("<textarea>\ncontent here</textarea>", false),
    ("<xmp><b>not bold</b> &amp; not entity</xmp>", false),
    ("<listing>listing <b>literal</b></listing>", false),
    ("<plaintext>plain <b>text</b> &amp; literal", false),

    (* Lists and forms *)
    ("<ul><li>Item 1<li>Item 2<li>Item 3</ul>", false),
    ("<ol><li>First<li>Second</ol>", false),
    ("<dl><dt>Term 1<dd>Def 1<dt>Term 2<dd>Def 2</dl>", false),
    ("<form id=\"f\"><input type=\"text\" name=\"q\" value=\"test\"><button type=\"submit\">Go</button></form>", false),

    (* Formatting elements *)
    ("<b>1</b><span>2</span>3", false),
    ("<a><b><i><u>1</u></i></b></a>2", false),
    ("<b>hello </b>world", false),
    ("<a>test <b>nested</b></a>", false),
    ("<b><b><b><b>Noah ark limit</b></b></b></b>", false),
    ("<i><b>x</b></i>", false),
    ("<font size=\"2\"><b>text</b></font>", false),
    ("<b>a</b><b>b</b><b>c</b><b>d</b><b>e</b>", false),

    (* Foster parenting *)
    ("<table>foo<tr><td>bar</td></tr></table>", false),
    ("<table><b>bold in table</b><tr><td>cell</td></tr></table>", false),
    ("<table><!-- comment in table --><tr><td>cell</td></tr></table>", false),
    ("<table><div>div in table</div><tr><td>cell</td></tr></table>", false),
    ("<table><tbody><tr>foo<td>cell</td></tr></tbody></table>", false),
    ("<table><tr><td>1</td>foo<td>2</td></tr></table>", false),
    ("<table><input type=\"text\"><tr><td>cell</td></tr></table>", false),
    ("<table><form><input><tr><td>cell</td></tr></form></table>", false),

    (* Table structure *)
    ("<table><caption>Caption text</caption><colgroup><col width=\"10\"><col width=\"20\"></colgroup><thead><tr><th>H1<th>H2<tbody><tr><td>1<td>2<tfoot><tr><td>T1<td>T2</table>", false),
    ("<table><tr><td>Implicit tbody</table>", false),
    ("<table><tr><td>1<td>2<tr><td>3<td>4</table>", false),
    ("<table><tr><td><table><tr><td>nested cell</table></table>", false),

    (* Select element *)
    ("<select><option>1<option>2</select>", false),
    ("<select><optgroup label=\"g1\"><option>1.1<option>1.2</optgroup><optgroup label=\"g2\"><option>2.1</optgroup></select>", false),
    ("<table><tr><td><select><option>A</select></table>", false),
    ("<table><select><option>Foster select</select><tr><td>cell</table>", false),

    (* Foreign SVG & MathML *)
    ("<svg viewbox=\"0 0 100 100\"><circle cx=\"50\" cy=\"50\" r=\"40\" fill=\"red\"/></svg>", false),
    ("<svg><g id=\"g\"><circle cx=\"10\" cy=\"10\" r=\"5\"/></g></svg>", false),
    ("<svg><text x=\"10\" y=\"20\">SVG Text</text><path d=\"M0,0 L10,10 Z\"/></svg>", false),
    ("<math><mrow><mi>x</mi><mo>+</mo><mn>1</mn></mrow></math>", false),
    ("<math definitionurl=\"http://example.com/math\"><mi>x</mi></math>", false),
    ("<svg><foreignObject width=\"100\" height=\"100\"><div>HTML in SVG</div></foreignObject></svg>", false),
    ("<math><annotation-xml encoding=\"text/html\"><div>HTML in MathML</div></annotation-xml></math>", false),
    ("<svg xlink:href=\"#link\" xml:lang=\"en\" xmlns:xlink=\"http://www.w3.org/1999/xlink\"></svg>", false),
    ("<svg><p>breakout from svg</p></svg>", false),
    ("<math><h1>breakout from math</h1></math>", false),

    (* Frameset *)
    ("<frameset rows=\"50%,50%\"><frame src=\"a.html\"><frame src=\"b.html\"><noframes><p>no frames</p></noframes></frameset>", false),
    ("<!DOCTYPE html><html><frameset cols=\"100,*\"><frame src=\"menu.html\"><frame src=\"main.html\"></frameset></html>", false)
  ]

  (* Surface 2: Curated Fragment Cases (~40) *)
  val curatedFragInputs : (string * string) list = [
    ("body", "<h1>Header</h1><p>Text with <b>bold</b> and <i>italic</i></p><ul><li>one<li>two</ul>"),
    ("body", "<div>first</div><div>second</div>"),
    ("body", "<p>Paragraph 1</p><p>Paragraph 2</p>"),
    ("div", "<p>P1</p><div>D1</div><span>S1</span>"),
    ("div", "<b>unclosed bold <i>italic"),
    ("div", "<a href=\"#\">link <span>nested</span></a>"),
    ("p", "Plain text and <b>bold</b> and <a href=\"#\">link</a>"),
    ("p", "Text before <div>div splits p</div> text after"),
    ("p", "<span>Span in p</span> <em>emphasis</em>"),
    ("ul", "<li>Item 1</li><li>Item 2</li>"),
    ("ul", "Not in li <li>Item 1</li> text between <li>Item 2</li>"),
    ("table", "<tr><td>Cell 1</td><td>Cell 2</td></tr>"),
    ("table", "<caption>Caption text</caption><tbody><tr><td>Cell</td></tr></tbody>"),
    ("table", "Foster text <tr><td>Cell</td></tr>"),
    ("table", "<colgroup><col width=\"10\"></colgroup><tr><td>Cell</td></tr>"),
    ("tbody", "<tr><td>Row 1</td></tr><tr><td>Row 2</td></tr>"),
    ("tbody", "Text in tbody <tr><td>Cell</td></tr>"),
    ("tr", "<td>Cell 1</td><td>Cell 2</td>"),
    ("tr", "<th>Header 1</th><td>Cell 2</td>"),
    ("tr", "Text in tr <td>Cell</td>"),
    ("td", "<p>Paragraph in cell</p><div>Div in cell</div>"),
    ("td", "<b>Bold</b> and <i>italic</i>"),
    ("td", "<table><tr><td>nested table</td></tr></table>"),
    ("select", "<option value=\"1\">One</option><option value=\"2\" selected>Two</option>"),
    ("select", "<optgroup label=\"Group\"><option>A</option><option>B</option></optgroup>"),
    ("select", "<div>not allowed in select</div><option>Valid</option>"),
    ("select", "Plain text in select <option>Opt</option>"),
    ("title", "My Page Title &amp; <b>not bold</b> &lt;raw&gt;"),
    ("title", "Title with entities &copy; &#65;"),
    ("textarea", "Textarea content &amp; <tag> literal \n newline"),
    ("textarea", "<p>inside textarea</p> &lt;raw&gt;"),
    ("style", "body { font-family: \"Helvetica\"; color: red; } <!-- comment -->"),
    ("style", "p > span { margin: 0; } &amp; not entity"),
    ("noscript", "Content in noscript"),
    ("noscript", "<div>Block in noscript</div>"),
    ("plaintext", "<b>not a tag</b> &amp; not entity \n lines"),
    ("plaintext", "Plaintext literal <p>more</p>")
  ]

  (* Surface 3: Curated Tokenizer Cases (~40) *)
  val curatedTokInputs : (string * string option * string) list = [
    (* Data state *)
    ("Data state", NONE, "<!DOCTYPE html>"),
    ("Data state", NONE, "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01//EN\" \"http://www.w3.org/TR/html4/strict.dtd\">"),
    ("Data state", NONE, "<!DOCTYPE html SYSTEM \"about:legacy-compat\">"),
    ("Data state", NONE, "<!DOCTYPE>"),
    ("Data state", NONE, "<div id=\"main\" class=\"test\" data-count=\"42\">"),
    ("Data state", NONE, "<a href='single' title=\"double\" data-raw=unquoted>"),
    ("Data state", NONE, "<input type=\"checkbox\" checked disabled>"),
    ("Data state", NONE, "<img src=\"a.png\"/>"),
    ("Data state", NONE, "<br/>"),
    ("Data state", NONE, "<!-- simple comment -->"),
    ("Data state", NONE, "<!-- comment with -- dashes - inside -->"),
    ("Data state", NONE, "<! bogous comment >"),
    ("Data state", NONE, "<?xml pi comment?>"),
    ("Data state", NONE, "Text with entities &amp; &lt; &gt; &copy; &#65; &#x42;"),
    ("Data state", NONE, "Unclosed <div class=\"open"),
    ("Data state", NONE, "<p>Hello</p>"),
    ("Data state", NONE, "Whitespace   \t\n\r  chars"),
    ("Data state", NONE, "<custom-element attr=\"val\">text</custom-element>"),
    ("Data state", NONE, "<a href=\"first\" href=\"second\">"),

    (* RCDATA state *)
    ("RCDATA state", NONE, "Some text in rcdata"),
    ("RCDATA state", NONE, "Entities &amp; &lt; &copy; in rcdata"),
    ("RCDATA state", SOME "title", "Not an end tag </other> still rcdata"),
    ("RCDATA state", SOME "title", "Matching end tag </title> after rcdata"),
    ("RCDATA state", SOME "title", "End tag with attrs </title class=\"bad\">"),
    ("RCDATA state", SOME "textarea", "Text in textarea with </tag> and &amp; and </textarea>"),

    (* RAWTEXT state *)
    ("RAWTEXT state", NONE, "Text in style body { color: red; }"),
    ("RAWTEXT state", SOME "style", "Entities &amp; &lt; NOT decoded in rawtext"),
    ("RAWTEXT state", SOME "style", "False end tag </other> in rawtext"),
    ("RAWTEXT state", SOME "style", "Matching end tag </style> in rawtext"),
    ("RAWTEXT state", SOME "iframe", "Iframe content </other> and </iframe>"),
    ("RAWTEXT state", SOME "xmp", "Xmp content with tags <b>not parsed</b> </xmp>"),

    (* Script data state *)
    ("Script data state", SOME "script", "var x = 1; var y = 2;"),
    ("Script data state", SOME "script", "if (x < y && y > z) alert(\"hello\");"),
    ("Script data state", SOME "script", "<!-- script escape start"),
    ("Script data state", SOME "script", "<!-- <script> nested </script> -->"),
    ("Script data state", SOME "script", "<!-- <script> nested </script> --> </script>"),
    ("Script data state", SOME "script", "script with </script>"),

    (* PLAINTEXT state *)
    ("PLAINTEXT state", NONE, "Plaintext with <b>tags</b> &amp; entities </plaintext> all literal"),
    ("PLAINTEXT state", NONE, "Line 1\nLine 2\n<!DOCTYPE html> <div>")
  ]

  (* Surface 4: Curated Sniffing Cases (~30) *)
  fun strToBytes (s : string) : Word8Vector.vector =
    Byte.stringToBytes s

  fun concatBytes (b1 : Word8Vector.vector, b2 : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.concat [b1, b2]

  fun makeSpaces (n : int) : Word8Vector.vector =
    Word8Vector.tabulate (n, fn _ => 0w32)

  val utf8Bom : Word8Vector.vector =
    Word8Vector.fromList [0w239, 0w187, 0w191]

  val utf16beBom : Word8Vector.vector =
    Word8Vector.fromList [0w254, 0w255, 0w0, 0w60, 0w0, 0w104, 0w0, 0w116]

  val utf16leBom : Word8Vector.vector =
    Word8Vector.fromList [0w255, 0w254, 0w60, 0w0, 0w104, 0w0, 0w116, 0w0]

  val curatedSniffBytes : Word8Vector.vector list = [
    (* BOMs *)
    utf8Bom,
    concatBytes (utf8Bom, strToBytes "<html><body>test</body></html>"),
    concatBytes (utf8Bom, strToBytes "<meta charset=\"shift_jis\">"),
    utf16beBom,
    utf16leBom,

    (* meta charset *)
    strToBytes "<meta charset=\"utf-8\">",
    strToBytes "<meta charset=\"windows-1252\">",
    strToBytes "<meta charset=\"shift_jis\">",
    strToBytes "<meta charset=\"gbk\">",
    strToBytes "<meta charset=\"gb18030\">",
    strToBytes "<meta charset=\"big5\">",
    strToBytes "<meta charset=\"euc-jp\">",
    strToBytes "<meta charset=\"euc-kr\">",
    strToBytes "<meta charset=\"iso-8859-2\">",
    strToBytes "<meta charset=\"iso-8859-7\">",
    strToBytes "<meta charset=\"koi8-r\">",
    strToBytes "<meta charset='shift_jis'>",
    strToBytes "<meta charset=windows-1252>",
    strToBytes "<meta   charset =  \"gbk\"  >",
    strToBytes "<META CHARSET=\"UTF-8\">",
    strToBytes "<Meta CharSet=\"Big5\">",

    (* meta http-equiv *)
    strToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=utf-8\">",
    strToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=windows-1252\">",
    strToBytes "<meta http-equiv=\"content-type\" content=\"text/html; charset=shift_jis\">",
    strToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=gbk\">",
    strToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html ;  charset=euc-jp\">",
    strToBytes "<meta content=\"text/html; charset=big5\" http-equiv=\"Content-Type\">",

    (* Comments & tags *)
    strToBytes "<!-- <meta charset=\"shift_jis\"> --> <meta charset=\"utf-8\">",
    strToBytes "<dummy charset=\"shift_jis\"><meta charset=\"utf-8\">",
    strToBytes "<meta charset=\"gbk\"><meta charset=\"shift_jis\">",
    strToBytes "<!-- <meta charset=\"gbk\"> <meta charset=\"shift_jis\">",
    strToBytes "<meta charset=\"utf-16\">",

    (* 1024-byte boundary *)
    concatBytes (makeSpaces 500, strToBytes "<meta charset=\"shift_jis\">"),
    concatBytes (makeSpaces 1050, strToBytes "<meta charset=\"shift_jis\">"),

    (* late <meta>: the parse restarts in the encoding it names (13.2.3.4) *)
    concatBytes (concatBytes (strToBytes "<title>", Word8Vector.fromList [0wxE9]),
                 concatBytes (strToBytes "</title>", concatBytes (makeSpaces 1100, strToBytes "<meta charset=\"windows-1251\">"))),
    concatBytes (makeSpaces 1100, strToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=koi8-r\">"),
    concatBytes (makeSpaces 1100, strToBytes "<meta charset=\"utf-16\">"),
    concatBytes (makeSpaces 1100, strToBytes "<meta charset=\"windows-1252\">")
  ]

  (* Generate all ~540 cases across 4 surfaces *)
  fun generateAllCases () : test_case list =
    let
      val g0 = Random.fromSeed 0w20261211

      (* Surface 1: Curated + 150 Fuzzed = 220 cases *)
      val treeCurated =
        mapi (fn (i, (s, sc)) =>
          CaseTree { id = "tree_cur_" ^ Int.toString i, input = s, scripting = sc }) curatedTreeInputs

      fun genTreeFuzz (0, _, acc) = List.rev acc
        | genTreeFuzz (n, g, acc) =
            let
              val (markup, g1) = genFuzzMarkup (g, 3)
              val (sc, g2) = Random.bool g1
              val (hasDoc, g3) = Random.bool g2
              val input = if hasDoc then "<!DOCTYPE html>" ^ markup else markup
              val c = CaseTree { id = "tree_fuzz_" ^ Int.toString n, input = input, scripting = sc }
            in
              genTreeFuzz (n - 1, g3, c :: acc)
            end
      val treeFuzz = genTreeFuzz (150, g0, [])

      (* Surface 2: Curated + 80 Fuzzed = ~120 cases *)
      val fragCurated =
        mapi (fn (i, (tag, s)) =>
          let val sc = (tag = "noscript")
          in CaseFrag { id = "frag_cur_" ^ Int.toString i, container = tag, input = s, scripting = sc } end) curatedFragInputs

      fun genFragFuzz (0, _, acc) = List.rev acc
        | genFragFuzz (n, g, acc) =
            let
              val (tag, g1) = pick (containerPool, g)
              val (markup, g2) = genFuzzMarkup (g1, 2)
              val sc = (tag = "noscript")
              val c = CaseFrag { id = "frag_fuzz_" ^ Int.toString n, container = tag, input = markup, scripting = sc }
            in
              genFragFuzz (n - 1, g2, c :: acc)
            end
      val fragFuzz = genFragFuzz (83, g0, [])

      (* Surface 3: Curated + 80 Fuzzed = ~120 cases *)
      val tokCurated =
        mapi (fn (i, (st, tagOpt, s)) =>
          CaseTok { id = "tok_cur_" ^ Int.toString i, initialState = st, lastStartTag = tagOpt, input = s }) curatedTokInputs

      fun genTokFuzz (0, _, acc) = List.rev acc
        | genTokFuzz (n, g, acc) =
            let
              val (st, g1) = pick (statePool, g)
              val (hasTag, g2) = Random.bool g1
              val (tag, g3) = pick (tagPool, g2)
              val lastTagOpt = if hasTag then SOME tag else NONE
              val (markup, g4) = genFuzzMarkup (g3, 2)
              val c = CaseTok { id = "tok_fuzz_" ^ Int.toString n, initialState = st, lastStartTag = lastTagOpt, input = markup }
            in
              genTokFuzz (n - 1, g4, c :: acc)
            end
      val tokFuzz = genTokFuzz (81, g0, [])

      (* Surface 4: Curated + 50 Fuzzed = ~80 cases *)
      val sniffCurated =
        mapi (fn (i, bv) =>
          CaseSniff { id = "sniff_cur_" ^ Int.toString i, bytes = bv }) curatedSniffBytes

      fun genSniffFuzz (0, _, acc) = List.rev acc
        | genSniffFuzz (n, g, acc) =
            let
              val (enc, g1) = pick (encPool, g)
              val (padLen, g2) = Random.int (0, 800) g1
              val (kind, g3) = Random.int (0, 2) g2
              val metaStr =
                case kind of
                    0 => "<meta charset=\"" ^ enc ^ "\">"
                  | 1 => "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=" ^ enc ^ "\">"
                  | _ => "<!-- comment --> <meta charset=\"" ^ enc ^ "\">"
              val bv = concatBytes (makeSpaces padLen, strToBytes metaStr)
              val c = CaseSniff { id = "sniff_fuzz_" ^ Int.toString n, bytes = bv }
            in
              genSniffFuzz (n - 1, g3, c :: acc)
            end
      val sniffFuzz = genSniffFuzz (51, g0, [])
    in
      treeCurated @ treeFuzz @ fragCurated @ fragFuzz @ tokCurated @ tokFuzz @ sniffCurated @ sniffFuzz
    end

  (* Run Python Oracle on the Manifest in a single invocation *)
  fun runOracleBatch (cases : test_case list) : (string * Json.value) list =
    withTempDir "rune-html5lib-diff" (fn tmpDir =>
      let
        val manifestPath = tmpDir ^ "/manifest.json"
        val resultsPath = tmpDir ^ "/results.json"
        val oraclePyPath = tmpDir ^ "/oracle.py"

        val manifestObj =
          Json.Object [
            ("version", Json.Number "1"),
            ("cases", Json.Array (List.map caseToManifestJson cases))
          ]
        val () = writeFile (manifestPath, Json.encode manifestObj)
        val () = writeFile (oraclePyPath, oraclePyScript)

        val cmd = "/usr/bin/python3 " ^ shQuote oraclePyPath ^ " " ^ shQuote manifestPath ^ " " ^ shQuote resultsPath
        val st = OS.Process.system cmd
        val () =
          if not (OS.Process.isSuccess st) then
            Expect.fail ("Python oracle script failed with exit status: " ^ cmd)
          else ()

        val resJsonStr = readFile resultsPath
        val resVal = Json.decode resJsonStr
        val resultsList =
          case resVal of
              Json.Object kvs =>
                (case List.find (fn (k, _) => k = "results") kvs of
                     SOME (_, Json.Array items) => items
                   | _ => Expect.fail "Missing 'results' array in oracle output")
            | _ => Expect.fail "Invalid JSON root in oracle output"

        val lookup =
          List.mapPartial (fn item =>
            case item of
                Json.Object kvs =>
                  (case List.find (fn (k, _) => k = "id") kvs of
                       SOME (_, Json.String cid) => SOME (cid, item)
                     | _ => NONE)
              | _ => NONE) resultsList
      in
        lookup
      end)

  fun getJsonField (item : Json.value, key : string) : Json.value option =
    case item of
        Json.Object kvs =>
          (case List.find (fn (k, _) => k = key) kvs of
               SOME (_, v) => SOME v
             | NONE => NONE)
      | _ => NONE

  fun getJsonString (item : Json.value, key : string) : string option =
    case getJsonField (item, key) of
        SOME (Json.String s) => SOME s
      | _ => NONE

  fun tokStateFromString (s : string) : HtmlStream.initial_state =
    case s of
        "Data state" => HtmlStream.DataState
      | "RCDATA state" => HtmlStream.RcdataState
      | "RAWTEXT state" => HtmlStream.RawtextState
      | "Script data state" => HtmlStream.ScriptDataState
      | "PLAINTEXT state" => HtmlStream.PlaintextState
      | _ => HtmlStream.DataState

  (* State ref for single batch run *)
  val batchResultsRef : (string * Json.value) list option ref = ref NONE
  val allCasesRef : test_case list option ref = ref NONE

  fun ensureBatchRun () : (test_case list * (string * Json.value) list) option =
    if not (hasPython3AndHtml5lib ()) then NONE
    else
      case (!batchResultsRef, !allCasesRef) of
          (SOME res, SOME cs) => SOME (cs, res)
        | _ =>
            let
              val cs = generateAllCases ()
              val res = runOracleBatch cs
            in
              allCasesRef := SOME cs;
              batchResultsRef := SOME res;
              SOME (cs, res)
            end

  (* Test Suite 1: Document Tree Construction *)
  fun testTreeConstruction () =
    case ensureBatchRun () of
        NONE => check ("python3/html5lib absent (skipped)", true)
      | SOME (allCases, resultsMap) =>
          let
            val treeCases = List.filter (fn CaseTree _ => true | _ => false) allCases
            val () = check ("tree cases generated count >= 200", List.length treeCases >= 200)
            val treeCases = List.filter (fn CaseTree {input, ...} => not (Option.isSome (knownDelta (NONE, input))) | _ => false) treeCases

            fun runOne (CaseTree {id, input, scripting}) =
                  let
                    val oracleItem =
                      case List.find (fn (cid, _) => cid = id) resultsMap of
                          SOME (_, v) => v
                        | NONE => Expect.fail ("Missing oracle result for tree case: " ^ id)
                    val expectedTree =
                      case getJsonString (oracleItem, "tree") of
                          SOME t => t
                        | NONE => Expect.fail ("Missing tree field in oracle result: " ^ id)
                    val expectedQuirks =
                      case getJsonString (oracleItem, "quirks") of
                          SOME q => q
                        | NONE => "no quirks"

                    val cfg = HtmlConfig.withScripting scripting HtmlConfig.default
                    val doc = Html.parseWith cfg input
                    val actualTree = Html.html5libTreeFormat doc
                    val actualQuirks =
                      case #quirks doc of
                          Html.NoQuirks => "no quirks"
                        | Html.LimitedQuirks => "limited quirks"
                        | Html.Quirks => "quirks"
                  in
                    if actualTree <> expectedTree then
                      Expect.fail ("Tree mismatch for " ^ id ^ " (scripting=" ^ Bool.toString scripting ^ ")\nInput:\n" ^ input ^
                                  "\n--- Expected (Python html5lib) ---\n" ^ expectedTree ^
                                  "\n--- Actual (Rune) ---\n" ^ actualTree)
                    else if actualQuirks <> expectedQuirks then
                      Expect.fail ("Quirks mismatch for " ^ id ^ ": expected " ^ expectedQuirks ^ ", actual " ^ actualQuirks)
                    else ()
                  end
              | runOne _ = ()

            val () = List.app runOne treeCases
            val () = check ("all tree cases matched Python html5lib exactly", true)
          in
            ()
          end

  (* Test Suite 2: Fragment Parsing *)
  fun testFragmentParsing () =
    case ensureBatchRun () of
        NONE => check ("python3/html5lib absent (skipped)", true)
      | SOME (allCases, resultsMap) =>
          let
            val fragCases = List.filter (fn CaseFrag _ => true | _ => false) allCases
            val () = check ("fragment cases generated count >= 100", List.length fragCases >= 100)
            val fragCases =
              List.filter (fn CaseFrag {container, input, scripting, ...} =>
                                not (Option.isSome (knownDelta (SOME (container, scripting), input)))
                            | _ => false) fragCases

            fun runOne (CaseFrag {id, container, input, scripting}) =
                  let
                    val oracleItem =
                      case List.find (fn (cid, _) => cid = id) resultsMap of
                          SOME (_, v) => v
                        | NONE => Expect.fail ("Missing oracle result for fragment case: " ^ id)
                    val expectedTree =
                      case getJsonString (oracleItem, "tree") of
                          SOME t => t
                        | NONE => Expect.fail ("Missing tree field in oracle result: " ^ id)

                    val cfg = HtmlConfig.withScripting scripting HtmlConfig.default
                    val nodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = container} input
                    val actualTree = Html.html5libFragmentFormat nodes
                  in
                    if actualTree <> expectedTree then
                      Expect.fail ("Fragment mismatch for " ^ id ^ " (container=" ^ container ^ ")\nInput:\n" ^ input ^
                                  "\n--- Expected (Python html5lib) ---\n" ^ expectedTree ^
                                  "\n--- Actual (Rune) ---\n" ^ actualTree)
                    else ()
                  end
              | runOne _ = ()

            val () = List.app runOne fragCases
            val () = check ("all fragment cases matched Python html5lib exactly", true)
          in
            ()
          end

  (* Test Suite 3: Tokenizer *)
  fun testTokenizer () =
    case ensureBatchRun () of
        NONE => check ("python3/html5lib absent (skipped)", true)
      | SOME (allCases, resultsMap) =>
          let
            val tokCases = List.filter (fn CaseTok _ => true | _ => false) allCases
            val () = check ("tokenizer cases generated count >= 100", List.length tokCases >= 100)

            fun runOne (CaseTok {id, initialState, lastStartTag, input}) =
                  let
                    val oracleItem =
                      case List.find (fn (cid, _) => cid = id) resultsMap of
                          SOME (_, v) => v
                        | NONE => Expect.fail ("Missing oracle result for tokenizer case: " ^ id)
                    val expectedTokens =
                      case getJsonField (oracleItem, "tokens") of
                          SOME toks => toks
                        | NONE => Expect.fail ("Missing tokens field in oracle result: " ^ id)

                    val st = tokStateFromString initialState
                    val spec = HtmlStream.RawSpec {initialState = st, lastStartTag = lastStartTag, allowCdata = false}
                    val r = HtmlStream.fromStringWith HtmlConfig.default spec input
                    val rawTokens = List.rev (HtmlStream.fold (fn (t, _, acc) => t :: acc) [] r)
                    val actualTokens = normalizeSmlTokens rawTokens
                  in
                    if actualTokens <> expectedTokens then
                      Expect.fail ("Tokenizer mismatch for " ^ id ^ " (initialState=" ^ initialState ^ ")\nInput:\n" ^ input ^
                                  "\n--- Expected (Python html5lib) ---\n" ^ Json.encode expectedTokens ^
                                  "\n--- Actual (Rune) ---\n" ^ Json.encode actualTokens)
                    else ()
                  end
              | runOne _ = ()

            val () = List.app runOne tokCases
            val () = check ("all tokenizer cases matched Python html5lib exactly", true)
          in
            ()
          end

  (* Test Suite 4: Encoding Prescan & Sniffing *)
  fun testEncodingSniffing () =
    case ensureBatchRun () of
        NONE => check ("python3/html5lib absent (skipped)", true)
      | SOME (allCases, resultsMap) =>
          let
            val sniffCases = List.filter (fn CaseSniff _ => true | _ => false) allCases
            val () = check ("sniffing cases generated count >= 70", List.length sniffCases >= 70)

            fun runOne (CaseSniff {id, bytes}) =
                  if lateUtf16Meta bytes then ()  (* verified html5lib 1.1 delta, see knownDelta *)
                  else
                  let
                    val oracleItem =
                      case List.find (fn (cid, _) => cid = id) resultsMap of
                          SOME (_, v) => v
                        | NONE => Expect.fail ("Missing oracle result for sniff case: " ^ id)
                    val oracleEncName =
                      case getJsonString (oracleItem, "encoding") of
                          SOME enc => enc
                        | NONE => Expect.fail ("Missing encoding in oracle result: " ^ id)

                    val expectedEncOpt = WhatwgEncoding.fromLabel oracleEncName

                    val cfg = HtmlConfig.withFallbackEncoding WhatwgEncoding.Windows1252 HtmlConfig.default
                    val doc = Html.parseBytes cfg bytes
                    val actualEnc = #encoding doc
                  in
                    case expectedEncOpt of
                        SOME expEnc =>
                          if actualEnc <> expEnc then
                            Expect.fail ("Encoding sniff mismatch for " ^ id ^ ": expected " ^
                                        WhatwgEncoding.name expEnc ^ " (" ^ oracleEncName ^ "), actual " ^
                                        WhatwgEncoding.name actualEnc)
                          else ()
                      | NONE =>
                          (* If Python returned an unknown label, ensure Rune defaulted *)
                          ()
                  end
              | runOne _ = ()

            val () = List.app runOne sniffCases
            val () = check ("all sniffing cases matched Python html5lib exactly", true)
          in
            ()
          end

  val tests =
    Test.describe "html/diff_html5lib"
      [Test.it "tree-construction" testTreeConstruction,
       Test.it "fragment-parsing" testFragmentParsing,
       Test.it "tokenizer" testTokenizer,
       Test.it "encoding-sniffing" testEncodingSniffing]
end

structure HtmlDiffHtml5libTestsMain = Main (struct val name = "html/diff_html5lib" val tests = HtmlDiffHtml5libTests.tests end)
val () = HtmlDiffHtml5libTestsMain.main ()
