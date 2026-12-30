(* Normalized SGML serialization (`osgmlnorm`-style) and mixed-content-safe
   Wadler-Lindig `lib/pretty` layout for lib/sgml. *)
structure SgmlEmit =
struct
  structure T = SgmlTypes
  structure L = SgmlLexer
  structure M = SgmlModel

  datatype tag_style = FullTags | MinimalSafe

  type write_config = {
    writeDecl : bool,
    writeDoctype : bool,
    tagStyle : tag_style,
    quoteAttrsAlways : bool,
    lineEnding : string
  }

  val defaultWriteConfig : write_config = {
    writeDecl = false,
    writeDoctype = false,
    tagStyle = FullTags,
    quoteAttrsAlways = true,
    lineEnding = "\n"
  }

  datatype role =
      TagRole | AttrNameRole | AttrValueRole | CommentRole
    | PIRole | DeclRole | EntityRole | SdataRole

  type pretty_config = {
    indent : int,
    writeDecl : bool,
    writeDoctype : bool
  }

  val defaultPrettyConfig : pretty_config = {
    indent = 2,
    writeDecl = false,
    writeDoctype = false
  }

  fun isSimpleToken (syn : L.compiled_syntax, s : string) : bool =
    String.size s > 0 andalso
    (case L.scanNmToken (syn, s, 0) of SOME (_, j) => j = String.size s | NONE => false)

  fun formatAttrValue (syn : L.compiled_syntax, quoteAlways : bool, v : string) : string =
    if not quoteAlways andalso isSimpleToken (syn, v) then v
    else SgmlParser.escapeAttrVal (syn, v)

  fun isDeclaredEmpty (dtd : SgmlDtd.dtd, gi : string) : bool =
    case SgmlDtd.lookupElement (dtd, gi) of
      SOME {content = M.EmptySpec, ...} => true
    | _ => false

  fun write (wcfg : write_config) (T.DocumentRec doc : T.document) : string =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (#decl doc))
      val dtd = #dtd doc
      val nl = #lineEnding wcfg
      val buf = CharBuf.new 256

      val () =
        if #writeDecl wcfg then
          (CharBuf.pushString (buf, SgmlDecl.toString (#decl doc));
           CharBuf.pushString (buf, nl))
        else ()

      val () =
        if #writeDoctype wcfg then
          case #doctypeName doc of
            SOME dn =>
              (CharBuf.pushString (buf, #mdo syn ^ "DOCTYPE " ^ dn);
               (case (#publicId doc, #systemId doc) of
                  (SOME p, SOME s) =>
                    CharBuf.pushString (buf, " PUBLIC " ^ SgmlParser.escapeAttrVal (syn, p) ^
                                             " " ^ SgmlParser.escapeAttrVal (syn, s))
                | (SOME p, NONE) =>
                    CharBuf.pushString (buf, " PUBLIC " ^ SgmlParser.escapeAttrVal (syn, p))
                | (NONE, SOME s) =>
                    CharBuf.pushString (buf, " SYSTEM " ^ SgmlParser.escapeAttrVal (syn, s))
                | (NONE, NONE) => ());
               CharBuf.pushString (buf, #mdc syn ^ nl))
          | NONE => ()
        else ()

      fun checkComment c =
        if String.isSubstring (#com syn) c then
          raise SgmlInput.mkError (SgmlPos.Serialization, "BAD-COMMENT",
                                   "SGML comment cannot contain '" ^ #com syn ^ "'",
                                   NONE, SgmlPos.start, [])
        else ()

      fun emitPrologItem (T.PrologComment c) =
            (checkComment c;
             CharBuf.pushString (buf, #mdo syn ^ #com syn ^ c ^ #com syn ^ #mdc syn ^ nl))
        | emitPrologItem (T.PrologPI p) =
            CharBuf.pushString (buf, #pio syn ^ p ^ #pic syn ^ nl)

      val () = List.app emitPrologItem (#prolog doc)

      fun emitElem (e : T.element) =
        let
          val isEmpty = isDeclaredEmpty (dtd, #gi e) andalso null (#children e)
          val () = CharBuf.pushString (buf, #stago syn ^ #gi e)
          val () =
            List.app (fn (a : T.attribute) =>
              if #specified a then
                (CharBuf.pushChar (buf, #" ");
                 CharBuf.pushString (buf, #name a);
                 CharBuf.pushString (buf, #vi syn);
                 CharBuf.pushString (buf, formatAttrValue (syn, #quoteAttrsAlways wcfg, #value a)))
              else ()) (#attributes e)
          val () = CharBuf.pushString (buf, #tagc syn)
          fun emitNode n =
            case n of
              T.Element ch => emitElem ch
            | T.Text s => CharBuf.pushString (buf, SgmlParser.escapeText (syn, s))
            | T.Sdata {entityName, text} =>
                if entityName <> "" then
                  CharBuf.pushString (buf, #ero syn ^ entityName ^ #refc syn)
                else
                  CharBuf.pushString (buf, SgmlParser.escapeText (syn, text))
            | T.ExternalData name => CharBuf.pushString (buf, #ero syn ^ name ^ #refc syn)
            | T.Subdoc {entityName, ...} => CharBuf.pushString (buf, #ero syn ^ entityName ^ #refc syn)
            | T.Comment c =>
                (checkComment c;
                 CharBuf.pushString (buf, #mdo syn ^ #com syn ^ c ^ #com syn ^ #mdc syn))
            | T.PI p => CharBuf.pushString (buf, #pio syn ^ p ^ #pic syn)
          val () = List.app emitNode (#children e)
          val omitEnd =
            isEmpty orelse
            (#tagStyle wcfg = MinimalSafe andalso #omittedEnd e)
        in
          if omitEnd then ()
          else CharBuf.pushString (buf, #etago syn ^ #gi e ^ #tagc syn)
        end

      val () = emitElem (#root doc)
      val () = List.app emitPrologItem (#epilog doc)
    in
      CharBuf.toString buf
    end

  fun toString doc = write defaultWriteConfig doc

  fun toBytes wcfg enc doc =
    Encoding.encodeString (enc, write wcfg doc)

  fun writeFile wcfg path doc =
    SgmlInput.writeBytesAtomic (path, toBytes wcfg Encoding.Utf8 doc)

  (* ---- Mixed-content-safe Wadler-Lindig Pretty.doc rendering ---- *)

  fun isDeclaredMixed (dtd : SgmlDtd.dtd, gi : string) : bool =
    case SgmlDtd.lookupElement (dtd, gi) of
      SOME {content = M.ModelSpec {model, ...}, ...} =>
        let
          fun hasPc p =
            case p of
              M.PcDataCp => true
            | M.SeqCp ps => List.exists hasPc ps
            | M.ChoiceCp ps => List.exists hasPc ps
            | M.AndCp ps => List.exists hasPc ps
            | M.OptCp q => hasPc q
            | M.StarCp q => hasPc q
            | M.PlusCp q => hasPc q
            | _ => false
        in hasPc model
        end
    | SOME {content = M.CDataSpec, ...} => true
    | SOME {content = M.RCDataSpec, ...} => true
    | _ => false

  fun hasInlineText (ns : T.node list) : bool =
    List.exists (fn T.Text s =>
                      not (CharVector.all Ascii.isSpace s)
                      orelse (String.size s > 0 andalso not (CharVector.exists (fn c => c = #"\n" orelse c = #"\r") s))
                  | T.Sdata _ => true
                  | T.ExternalData _ => true
                  | _ => false) ns

  fun toDoc (pcfg : pretty_config) (T.DocumentRec doc : T.document) : role Pretty.doc =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (#decl doc))
      val dtd = #dtd doc
      val ind = Int.max (0, #indent pcfg)

      fun ann (r, s) = Pretty.annotate (r, Pretty.text s)

      fun docPrologItem (T.PrologComment c) =
            ann (CommentRole, #mdo syn ^ #com syn ^ c ^ #com syn ^ #mdc syn)
        | docPrologItem (T.PrologPI p) =
            ann (PIRole, #pio syn ^ p ^ #pic syn)

      fun docAttr (a : T.attribute) =
        Pretty.concat [
          ann (AttrNameRole, #name a),
          Pretty.text (#vi syn),
          ann (AttrValueRole, SgmlParser.escapeAttrVal (syn, #value a))
        ]

      fun docOpenTag (e : T.element) =
        let
          val specAttrs = List.filter #specified (#attributes e)
          val attrDocs = List.map (fn a => Pretty.concat [Pretty.line, docAttr a]) specAttrs
        in
          Pretty.group (Pretty.concat [
            ann (TagRole, #stago syn ^ #gi e),
            Pretty.nest ind (Pretty.concat attrDocs),
            ann (TagRole, #tagc syn)
          ])
        end

      fun docInlineNode n =
        case n of
          T.Element ch => docElemInline ch
        | T.Text s => Pretty.text (SgmlParser.escapeText (syn, s))
        | T.Sdata {entityName, text} =>
            if entityName <> "" then ann (SdataRole, #ero syn ^ entityName ^ #refc syn)
            else Pretty.text (SgmlParser.escapeText (syn, text))
        | T.ExternalData name => ann (EntityRole, #ero syn ^ name ^ #refc syn)
        | T.Subdoc {entityName, ...} => ann (EntityRole, #ero syn ^ entityName ^ #refc syn)
        | T.Comment c => ann (CommentRole, #mdo syn ^ #com syn ^ c ^ #com syn ^ #mdc syn)
        | T.PI p => ann (PIRole, #pio syn ^ p ^ #pic syn)

      and docElemInline (e : T.element) =
        let val isEmpty = isDeclaredEmpty (dtd, #gi e) andalso null (#children e)
        in
          if isEmpty then docOpenTag e
          else
            Pretty.concat [
              docOpenTag e,
              Pretty.concat (List.map docInlineNode (#children e)),
              ann (TagRole, #etago syn ^ #gi e ^ #tagc syn)
            ]
        end

      and docElem (e : T.element) =
        let
          val isEmpty = isDeclaredEmpty (dtd, #gi e) andalso null (#children e)
          val kids = #children e
        in
          if isEmpty then docOpenTag e
          else if null kids then
            Pretty.concat [docOpenTag e, ann (TagRole, #etago syn ^ #gi e ^ #tagc syn)]
          else if isDeclaredMixed (dtd, #gi e) orelse hasInlineText kids then
            (* Mixed content: never insert indentation newlines or strip inline spaces! *)
            docElemInline e
          else
            let
              val elemKids = List.filter (fn T.Text _ => false | _ => true) kids
              val kidDocs = List.map (fn T.Element ch => docElem ch | other => docInlineNode other) elemKids
              val inner = Pretty.concat (List.map (fn d => Pretty.concat [Pretty.hardline, d]) kidDocs)
            in
              Pretty.concat [
                docOpenTag e,
                Pretty.nest ind inner,
                Pretty.hardline,
                ann (TagRole, #etago syn ^ #gi e ^ #tagc syn)
              ]
            end
        end

      val declDocs =
        if #writeDecl pcfg then [ann (DeclRole, SgmlDecl.toString (#decl doc))] else []
      val dtDocs =
        if #writeDoctype pcfg then
          (case #doctypeName doc of
             SOME dn =>
               let
                 val ext =
                   case (#publicId doc, #systemId doc) of
                     (SOME p, SOME s) => " PUBLIC \"" ^ p ^ "\" \"" ^ s ^ "\""
                   | (SOME p, NONE) => " PUBLIC \"" ^ p ^ "\""
                   | (NONE, SOME s) => " SYSTEM \"" ^ s ^ "\""
                   | (NONE, NONE) => ""
               in [ann (DeclRole, #mdo syn ^ "DOCTYPE " ^ dn ^ ext ^ #mdc syn)]
               end
           | NONE => [])
        else []
      val topParts =
        declDocs @ dtDocs @ List.map docPrologItem (#prolog doc) @
        [docElem (#root doc)] @ List.map docPrologItem (#epilog doc)
    in
      case topParts of
        [] => Pretty.empty
      | d0 :: rest =>
          Pretty.concat (d0 :: List.map (fn d => Pretty.concat [Pretty.hardline, d]) rest)
    end

  fun prettyWith pcfg width doc = Pretty.render width (toDoc pcfg doc)
  fun pretty width doc = prettyWith defaultPrettyConfig width doc
end
