(* Lossless span-preserving Concrete Syntax Tree updater for SGML files. *)
structure SgmlDoc : SGML_DOC =
struct
  structure C = SgmlCst
  structure L = SgmlLexer

  type edit_options = {
    expandEntityOnEdit : bool,
    materializeOmittedTags : bool,
    preserveQuoteStyle : bool
  }

  val defaultEditOptions : edit_options = {
    expandEntityOnEdit = false,
    materializeOmittedTags = true,
    preserveQuoteStyle = true
  }

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  type doc = {
    cfg : SgmlConfig.config,
    origSource : string,
    curSource : string,
    encoding : Encoding.scheme,
    hadBom : bool,
    logical : Sgml.document,
    index : C.index,
    rewritten : int,
    inserted : int,
    deleted : int
  }

  fun docErr (cat, code, msg) =
    raise SgmlInput.mkError (cat, code, msg, NONE, SgmlPos.start, [])

  fun buildDoc (cfg, origSrc, curSrc, enc, hadBom, r, i, d) : doc =
    let
      val logical = Sgml.parseWith cfg curSrc
      val idx = C.buildIndex (Sgml.declOf logical, Sgml.dtdOf logical, curSrc)
    in
      {
        cfg = cfg,
        origSource = origSrc,
        curSource = curSrc,
        encoding = enc,
        hadBom = hadBom,
        logical = logical,
        index = idx,
        rewritten = r,
        inserted = i,
        deleted = d
      }
    end

  fun parseWith cfg s =
    buildDoc (cfg, s, s, Encoding.Utf8, false, 0, 0, 0)

  fun parse s = parseWith SgmlConfig.default s

  fun parseBytes cfg bv =
    let
      val srcOpt = SgmlConfig.sourceNameOf cfg
      val () =
        case #maxInputBytes (SgmlConfig.limitsOf cfg) of
          SOME lim =>
            if Word8Vector.length bv > lim then
              raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                "SGML input length exceeded maxInputBytes limit",
                srcOpt, {byteOffset = IntInf.fromInt (Word8Vector.length bv), bitOffset = 0, line = 0, column = 0}, [])
            else ()
        | NONE => ()
      val (text, scheme, hadBom) =
        SgmlInput.decodeBytesWithMeta (SgmlConfig.encodingOf cfg, srcOpt, bv)
    in
      buildDoc (cfg, text, text, scheme, hadBom, 0, 0, 0)
    end

  fun parseFile cfg path =
    let
      val cfg' = SgmlConfig.withSourceName (SOME path)
                   (case SgmlConfig.baseUriOf cfg of
                      SOME _ => cfg
                    | NONE => SgmlConfig.withBaseUri (SOME path) cfg)
      val bv =
        (case #maxInputBytes (SgmlConfig.limitsOf cfg') of
           SOME lim => FileIo.readBytesBounded (IntInf.fromInt lim, path)
         | NONE => FileIo.readBytes path)
        handle FileIo.FileTooLarge {path = p, limit} =>
          raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
            "SGML file '" ^ p ^ "' exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
            SOME p, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}, [])
    in
      parseBytes cfg' bv
    end

  fun toString (d : doc) : string = #curSource d

  fun toBytes (d : doc) : Word8Vector.vector =
    SgmlInput.encodeBytesWithMeta (#encoding d, #hadBom d, #curSource d)

  fun toDocument (d : doc) : Sgml.document = #logical d

  val toSgml = toDocument

  fun fromDocument (logical : Sgml.document) : doc =
    let
      val src = Sgml.toString logical
      val decl = Sgml.declOf logical
      val dtd = Sgml.dtdOf logical
      val idx = C.buildIndex (decl, dtd, src)
      val Sgml.DocumentRec r = logical
    in
      {
        cfg = SgmlConfig.withDecl decl SgmlConfig.default,
        origSource = src,
        curSource = src,
        encoding = Option.getOpt (#encoding r, Encoding.Utf8),
        hadBom = false,
        logical = logical,
        index = idx,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  (* Compute common prefix + common suffix byte preservation between origSource and curSource. *)
  fun diffStats (d : doc) : diff_stats =
    let
      val a = #origSource d
      val b = #curSource d
      val na = String.size a
      val nb = String.size b
      val minLen = Int.min (na, nb)
      fun pref i =
        if i < minLen andalso String.sub (a, i) = String.sub (b, i) then pref (i + 1) else i
      val p = pref 0
      fun suff k =
        if k < minLen - p andalso String.sub (a, na - 1 - k) = String.sub (b, nb - 1 - k) then
          suff (k + 1)
        else k
      val s = suff 0
    in
      {
        totalBytes = nb,
        preservedBytes = if a = b then na else p + s,
        rewrittenNodes = #rewritten d,
        insertedNodes = #inserted d,
        deletedNodes = #deleted d
      }
    end

  fun validate (d : doc) : doc =
    let val _ = Sgml.parseWith (#cfg d) (#curSource d)
    in d
    end

  fun applyPatchWith (d : doc, startOff : int, endOff : int, repl : string, dr : int, di : int, dd : int) : doc =
    let
      val s = #curSource d
      val nextSrc =
        String.substring (s, 0, startOff) ^ repl ^ String.extract (s, endOff, NONE)
      val nextLogical =
        Sgml.parseWith (#cfg d) nextSrc
        handle SgmlPos.SgmlError _ =>
          (* Allow intermediate CST edits before user finishes multi-step patch *)
          #logical d
      val nextIdx = C.buildIndex (Sgml.declOf nextLogical, Sgml.dtdOf nextLogical, nextSrc)
    in
      {
        cfg = #cfg d,
        origSource = #origSource d,
        curSource = nextSrc,
        encoding = #encoding d,
        hadBom = #hadBom d,
        logical = nextLogical,
        index = nextIdx,
        rewritten = #rewritten d + dr,
        inserted = #inserted d + di,
        deleted = #deleted d + dd
      }
    end

  fun applyPatch (d, startOff, endOff, repl) =
    applyPatchWith (d, startOff, endOff, repl, 1, 0, 0)

  fun giEq (a, b) = a = b orelse Ascii.eqIgnoreCase (a, b)

  fun nth1 (xs, n) =
    if n < 1 then NONE
    else
      let
        fun lp (_, []) = NONE
          | lp (1, x :: _) = SOME x
          | lp (k, _ :: r) = lp (k - 1, r)
      in lp (n, xs)
      end

  fun findCstById (d : doc, id : string, C.CstElem e) : C.cst_elem_rec option =
    let
      val src = #curSource d
      fun attrMatches (a : C.attr_span) =
        giEq (#name a, "ID") andalso
        (case #valSpan a of
           SOME (vs, ve) => giEq (String.substring (src, vs, ve - vs), id)
         | NONE => false)
    in
      if List.exists attrMatches (#attrs e) then SOME (C.CstElem e)
      else
        let
          fun loop [] = NONE
            | loop (ch :: rest) =
                (case findCstById (d, id, ch) of SOME hit => SOME hit | NONE => loop rest)
        in loop (#children e)
        end
    end

  fun locateCstElem (d : doc, p : SgmlPath.path) : C.cst_elem_rec =
    let
      val root =
        case #rootElem (#index d) of
          SOME r => r
        | NONE => docErr (SgmlPos.Syntax, "CST-NO-ROOT", "CST has no physical root element")
      fun eval ([], cur) = SOME cur
        | eval (SgmlPath.ById id :: rest, _) =
            (case findCstById (d, id, root) of
               SOME hit => eval (rest, hit)
             | NONE => NONE)
        | eval (SgmlPath.ChildGi (gi, idxOpt) :: rest, C.CstElem e) =
            let
              val matches = List.filter (fn C.CstElem ch => giEq (#gi ch, gi)) (#children e)
              val chosen = nth1 (matches, Option.getOpt (idxOpt, 1))
            in
              case chosen of SOME ch => eval (rest, ch) | NONE => NONE
            end
        | eval (SgmlPath.ChildIndex n :: rest, C.CstElem e) =
            (case nth1 (#children e, n) of SOME ch => eval (rest, ch) | NONE => NONE)
        | eval (SgmlPath.Attr _ :: _, cur) = SOME cur
        | eval (_ :: rest, cur) = eval (rest, cur)

      val hitOpt =
        case p of
          [] => SOME root
        | SgmlPath.ById _ :: _ => eval (p, root)
        | SgmlPath.ChildGi (gi, idxOpt) :: tail =>
            let val C.CstElem r = root
            in
              if giEq (#gi r, gi) andalso (idxOpt = NONE orelse idxOpt = SOME 1) then
                eval (tail, root)
              else eval (p, root)
            end
        | SgmlPath.ChildIndex 1 :: tail => eval (tail, root)
        | _ => eval (p, root)
    in
      case hitOpt of
        SOME ce => ce
      | NONE => docErr (SgmlPos.Syntax, "PATH-NOT-FOUND", "path not found in SGML CST: " ^ SgmlPath.toString p)
    end

  fun renderNodeWithDecl (decl : SgmlDecl.decl, dtd : SgmlDtd.dtd, n : Sgml.node) : string =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf decl)
      fun go nd =
        case nd of
          Sgml.Text s => SgmlParser.escapeText (syn, s)
        | Sgml.Sdata {entityName, text} =>
            if entityName <> "" then #ero syn ^ entityName ^ #refc syn
            else SgmlParser.escapeText (syn, text)
        | Sgml.ExternalData nm => #ero syn ^ nm ^ #refc syn
        | Sgml.Subdoc {entityName, ...} => #ero syn ^ entityName ^ #refc syn
        | Sgml.Comment c => #mdo syn ^ #com syn ^ c ^ #com syn ^ #mdc syn
        | Sgml.PI p => #pio syn ^ p ^ #pic syn
        | Sgml.Element e =>
            let
              val isEmpty = SgmlEmit.isDeclaredEmpty (dtd, #gi e) andalso null (#children e)
              val attrStr =
                String.concat (List.map (fn (a : Sgml.attribute) =>
                  " " ^ #name a ^ #vi syn ^ SgmlParser.escapeAttrVal (syn, #value a)) (#attributes e))
            in
              if isEmpty then #stago syn ^ #gi e ^ attrStr ^ #tagc syn
              else
                #stago syn ^ #gi e ^ attrStr ^ #tagc syn ^
                String.concat (List.map go (#children e)) ^
                #etago syn ^ #gi e ^ #tagc syn
            end
    in go n
    end

  fun escapeForQuote (syn : L.compiled_syntax, q : string, v : string) : string =
    let
      val buf = CharBuf.new (String.size v)
      val n = String.size v
      fun loop i =
        if i >= n then CharBuf.toString buf
        else if L.matchAt (v, i, q) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (q, 0))) ^ #refc syn);
           loop (i + String.size q))
        else if L.matchAt (v, i, #ero syn) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (#ero syn, 0))) ^ #refc syn);
           loop (i + String.size (#ero syn)))
        else
          let val c = String.sub (v, i)
          in
            if c = #"\t" orelse c = #"\n" orelse c = #"\r" then
              CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord c) ^ #refc syn)
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in loop 0
    end

  fun checkValidName (syn : L.compiled_syntax, kind : string, s : string) : unit =
    if String.size s = 0 orelse not (Utf8.isValid s) then
      docErr (SgmlPos.Serialization, "BAD-NAME", "invalid " ^ kind ^ " name '" ^ s ^ "'")
    else
      case L.scanName (syn, s, 0) of
        SOME (_, j) =>
          if j = String.size s then ()
          else docErr (SgmlPos.Serialization, "BAD-NAME", "invalid " ^ kind ^ " name '" ^ s ^ "'")
      | NONE => docErr (SgmlPos.Serialization, "BAD-NAME", "invalid " ^ kind ^ " name '" ^ s ^ "'")

  fun escapeTextInNet (syn : L.compiled_syntax, s : string) : string =
    let
      val base = SgmlParser.escapeText (syn, s)
      val net = #net syn
    in
      if String.size net = 0 orelse not (String.isSubstring net base) then base
      else
        let
          val n = String.size base
          val buf = CharBuf.new n
          val repl = #cro syn ^ Int.toString (Char.ord (String.sub (net, 0))) ^ #refc syn
          fun loop i =
            if i >= n then CharBuf.toString buf
            else if L.matchAt (base, i, net) then
              (CharBuf.pushString (buf, repl); loop (i + 1))
            else (CharBuf.pushChar (buf, String.sub (base, i)); loop (i + 1))
        in loop 0
        end
    end

  fun setAttrWith (opts : edit_options) (d : doc, p : SgmlPath.path, name : string, value : string) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val existingOpt = List.find (fn (a : C.attr_span) => giEq (#name a, name)) (#attrs e)
    in
      case existingOpt of
        SOME a =>
          (case (#quote a, #valSpan a, #minimized a) of
             (SOME q, SOME (vs, ve), false) =>
               applyPatch (d, vs, ve, escapeForQuote (syn, q, value))
           | (NONE, SOME (vs, ve), false) =>
               let
                 val raw =
                   if #preserveQuoteStyle opts andalso SgmlEmit.isSimpleToken (syn, value) then value
                   else SgmlParser.escapeAttrVal (syn, value)
               in applyPatch (d, vs, ve, raw)
               end
           | (_, _, true) =>
               let val (fs, fe) = #fullSpan a
               in applyPatch (d, fs, fe, name ^ #vi syn ^ SgmlParser.escapeAttrVal (syn, value))
               end
           | _ =>
               let val (fs, fe) = #fullSpan a
               in applyPatch (d, fs, fe, #origName a ^ #vi syn ^ SgmlParser.escapeAttrVal (syn, value))
               end)
      | NONE =>
          let
            val preferQuote =
              case List.find (fn (a : C.attr_span) => isSome (#quote a)) (#attrs e) of
                SOME {quote = SOME q, ...} => q
              | _ => #lit syn
            val formatted = preferQuote ^ escapeForQuote (syn, preferQuote, value) ^ preferQuote
            val attrText = " " ^ name ^ #vi syn ^ formatted
          in
            case #startTagSpan e of
              SOME _ => applyPatchWith (d, #attrInsertOffset e, #attrInsertOffset e, attrText, 0, 1, 0)
            | NONE =>
                if #materializeOmittedTags opts then
                  applyPatchWith (d, #contentStart e, #contentStart e, #stago syn ^ #origGi e ^ attrText ^ #tagc syn, 1, 0, 0)
                else
                  docErr (SgmlPos.Serialization, "OMITTED-STAG",
                          "cannot set attribute on omitted start-tag without materializeOmittedTags")
          end
    end

  fun setAttr (d, p, name, value) = setAttrWith defaultEditOptions (d, p, name, value)

  fun setBoolAttr (d : doc, p : SgmlPath.path, token : string, present : bool) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val existingOpt = List.find (fn (a : C.attr_span) => giEq (#name a, token)) (#attrs e)
    in
      case (present, existingOpt) of
        (true, SOME _) => d
      | (true, NONE) => applyPatchWith (d, #attrInsertOffset e, #attrInsertOffset e, " " ^ token, 0, 1, 0)
      | (false, NONE) => d
      | (false, SOME a) =>
          let
            val (fs, fe) = #fullSpan a
            val fs' = if fs > 0 andalso Ascii.isSpace (String.sub (#curSource d, fs - 1)) then fs - 1 else fs
          in applyPatchWith (d, fs', fe, "", 0, 0, 1)
          end
    end

  fun removeAttr (d : doc, p : SgmlPath.path, name : string) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
    in
      case List.find (fn (a : C.attr_span) => giEq (#name a, name)) (#attrs e) of
        NONE => d
      | SOME a =>
          let
            val (fs, fe) = #fullSpan a
            val fs' = if fs > 0 andalso Ascii.isSpace (String.sub (#curSource d, fs - 1)) then fs - 1 else fs
          in applyPatchWith (d, fs', fe, "", 0, 0, 1)
          end
    end

  fun setText (d : doc, p : SgmlPath.path, text : string) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
    in
      if #hasEntityRef e then
        docErr (SgmlPos.EntityBoundary, "ENTITY-BOUNDARY",
                "cannot overwrite element " ^ #gi e ^ " containing entity reference without explicit expansion")
      else
        case (#endKind e, #endTagSpan e, #startTagSpan e) of
          (C.NetEnd, NONE, SOME (_, se)) =>
            if text = "" then d
            else
              let val repl = #tagc syn ^ SgmlParser.escapeText (syn, text) ^ #etago syn ^ #origGi e ^ #tagc syn
              in applyPatch (d, #attrInsertOffset e, se, repl)
              end
        | (C.NetEnd, SOME _, _) =>
            applyPatch (d, #contentStart e, #contentEnd e, escapeTextInNet (syn, text))
        | _ =>
            applyPatch (d, #contentStart e, #contentEnd e, SgmlParser.escapeText (syn, text))
    end

  fun appendChild (d : doc, p : SgmlPath.path, n : Sgml.node) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val rendered = renderNodeWithDecl (Sgml.declOf (#logical d), Sgml.dtdOf (#logical d), n)
    in
      case (#endKind e, #endTagSpan e, #startTagSpan e) of
        (C.NetEnd, NONE, SOME (_, se)) =>
          let val repl = #tagc syn ^ rendered ^ #etago syn ^ #origGi e ^ #tagc syn
          in applyPatchWith (d, #attrInsertOffset e, se, repl, 0, 1, 0)
          end
      | _ => applyPatchWith (d, #contentEnd e, #contentEnd e, rendered, 0, 1, 0)
    end

  fun prependChild (d : doc, p : SgmlPath.path, n : Sgml.node) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val rendered = renderNodeWithDecl (Sgml.declOf (#logical d), Sgml.dtdOf (#logical d), n)
    in
      case (#endKind e, #endTagSpan e, #startTagSpan e) of
        (C.NetEnd, NONE, SOME (_, se)) =>
          let val repl = #tagc syn ^ rendered ^ #etago syn ^ #origGi e ^ #tagc syn
          in applyPatchWith (d, #attrInsertOffset e, se, repl, 0, 1, 0)
          end
      | _ => applyPatchWith (d, #contentStart e, #contentStart e, rendered, 0, 1, 0)
    end

  fun insertBefore (d : doc, p : SgmlPath.path, n : Sgml.node) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val (fs, _) = #fullSpan e
      val rendered = renderNodeWithDecl (Sgml.declOf (#logical d), Sgml.dtdOf (#logical d), n)
    in
      applyPatchWith (d, fs, fs, rendered, 0, 1, 0)
    end

  fun insertAfter (d : doc, p : SgmlPath.path, n : Sgml.node) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val (_, fe) = #fullSpan e
      val rendered = renderNodeWithDecl (Sgml.declOf (#logical d), Sgml.dtdOf (#logical d), n)
    in
      applyPatchWith (d, fe, fe, rendered, 0, 1, 0)
    end

  fun replaceNode (d : doc, p : SgmlPath.path, n : Sgml.node) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val (fs, fe) = #fullSpan e
      val rendered = renderNodeWithDecl (Sgml.declOf (#logical d), Sgml.dtdOf (#logical d), n)
    in
      applyPatch (d, fs, fe, rendered)
    end

  fun deleteNode (d : doc, p : SgmlPath.path) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val (fs, fe) = #fullSpan e
    in
      applyPatchWith (d, fs, fe, "", 0, 0, 1)
    end

  fun renameElement (d : doc, p : SgmlPath.path, newGi : string) : doc =
    let
      val C.CstElem e = locateCstElem (d, p)
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val () = checkValidName (syn, "element", newGi)
      (* Patch end tag first (higher byte offset) so start tag offset remains valid! *)
      val d1 =
        case (#endKind e, #endGiSpan e) of
          (C.ExplicitEnd, SOME (es, ee)) => applyPatchWith (d, es, ee, newGi, 0, 0, 0)
        | (C.OmittedEnd, NONE) =>
            if SgmlEmit.isDeclaredEmpty (Sgml.dtdOf (#logical d), L.foldGeneral (syn, newGi)) then d
            else applyPatchWith (d, #contentEnd e, #contentEnd e, #etago syn ^ newGi ^ #tagc syn, 0, 0, 0)
        | _ => d
      val d2 =
        case #giSpan e of
          SOME (gs, ge) => applyPatch (d1, gs, ge, newGi)
        | NONE => applyPatch (d1, #contentStart e, #contentStart e, #stago syn ^ newGi ^ #tagc syn)
    in
      d2
    end

  fun nth0 (xs, i) =
    if i < 0 then NONE
    else
      let
        fun lp (_, []) = NONE
          | lp (0, x :: _) = SOME x
          | lp (k, _ :: r) = lp (k - 1, r)
      in lp (i, xs)
      end

  fun setComment (d : doc, idx : int, text : string) : doc =
    let val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
    in
      if String.isSubstring (#com syn) text then
        docErr (SgmlPos.Serialization, "BAD-COMMENT", "SGML comment cannot contain '" ^ #com syn ^ "'")
      else
        case nth0 (#comments (#index d), idx) of
          NONE => docErr (SgmlPos.Syntax, "NO-COMMENT", "comment index out of range: " ^ Int.toString idx)
        | SOME {bodySpan = (bs, be), ...} => applyPatch (d, bs, be, text)
    end

  fun setPI (d : doc, idx : int, data : string) : doc =
    let val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
    in
      if String.isSubstring (#pic syn) data then
        docErr (SgmlPos.Serialization, "BAD-PI", "SGML PI cannot contain '" ^ #pic syn ^ "'")
      else
        case nth0 (#pis (#index d), idx) of
          NONE => docErr (SgmlPos.Syntax, "NO-PI", "PI index out of range: " ^ Int.toString idx)
        | SOME {bodySpan = (bs, be), ...} => applyPatch (d, bs, be, data)
    end

  fun setMarkedSectionStatus (d : doc, idx : int, status : SgmlStream.marked_section_status) : doc =
    let
      val kw =
        case status of
          SgmlStream.MsInclude => "INCLUDE"
        | SgmlStream.MsIgnore => "IGNORE"
        | SgmlStream.MsCData => "CDATA"
        | SgmlStream.MsRCData => "RCDATA"
        | SgmlStream.MsTemp => "TEMP"
    in
      case nth0 (#markedSections (#index d), idx) of
        NONE => docErr (SgmlPos.Syntax, "NO-MS", "marked section index out of range: " ^ Int.toString idx)
      | SOME {statusSpan = (ss, se), ...} => applyPatch (d, ss, se, kw)
    end

  fun setInternalEntity (d : doc, name : string, value : string) : doc =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val folded = L.foldEntity (syn, name)
    in
      case List.find (fn (e : C.entity_decl_span) => #name e = folded) (#internalEntities (#index d)) of
        NONE => docErr (SgmlPos.Entity, "NO-INT-ENT", "internal entity not found: " ^ name)
      | SOME {valSpan = (vs, ve), quote, ...} =>
          applyPatch (d, vs, ve, escapeForQuote (syn, quote, value))
    end

  fun addInternalEntity (d : doc, name : string, value : string) : doc =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val () = checkValidName (syn, "entity", name)
      val declStr = #mdo syn ^ "ENTITY " ^ name ^ " " ^ SgmlParser.escapeAttrVal (syn, value) ^ #mdc syn ^ "\n"
    in
      case (#subsetSpan (#index d), #subsetInsertOffset (#index d)) of
        (SOME _, SOME insOff) => applyPatchWith (d, insOff, insOff, declStr, 0, 1, 0)
      | (NONE, SOME insOff) => applyPatchWith (d, insOff, insOff, " [\n" ^ declStr ^ "]", 0, 1, 0)
      | _ => docErr (SgmlPos.Dtd, "NO-DOCTYPE", "cannot add internal entity without DOCTYPE declaration")
    end

  fun deleteInternalEntity (d : doc, name : string) : doc =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (Sgml.declOf (#logical d)))
      val folded = L.foldEntity (syn, name)
    in
      case List.find (fn (e : C.entity_decl_span) => #name e = folded) (#internalEntities (#index d)) of
        NONE => docErr (SgmlPos.Entity, "NO-INT-ENT", "internal entity not found: " ^ name)
      | SOME {fullSpan = (fs, fe), ...} =>
          let
            val s = #curSource d
            val fe' =
              if fe < String.size s andalso String.sub (s, fe) = #"\n" then fe + 1 else fe
          in applyPatchWith (d, fs, fe', "", 0, 0, 1)
          end
    end

  fun writeFile (path : string) (d : doc) : unit =
    SgmlInput.writeBytesAtomic (path, toBytes d)

  fun updateFile (cfg : SgmlConfig.config) (path : string) (f : doc -> doc) : diff_stats =
    let
      val d0 = parseFile cfg path
      val d1 = f d0
      val st = diffStats d1
      val () =
        if #curSource d1 <> #origSource d1 then writeFile path d1 else ()
    in
      st
    end
end
