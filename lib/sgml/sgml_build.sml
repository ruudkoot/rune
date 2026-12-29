(* Validating SML '97 combinators for authoring ISO 8879 SGML documents. *)
structure SgmlBuild :> SGML_BUILD =
struct
  structure T = SgmlTypes
  structure M = SgmlModel

  fun bErr (code, msg) =
    raise SgmlInput.mkError (SgmlPos.Serialization, code, msg, NONE, SgmlPos.start, [])

  fun checkName (kind, s) =
    if String.size s = 0 then bErr ("EMPTY-NAME", "empty " ^ kind ^ " name")
    else if not (Utf8.isValid s) then bErr ("BAD-NAME", "invalid UTF-8 in " ^ kind ^ " name")
    else
      let
        val syn = SgmlDecl.syntaxOf SgmlDecl.webSgml
        val n = String.size s
        val (cp0, w0) = Utf8.next (s, 0)
        fun checkRest i =
          if i >= n then true
          else
            let val (cp, w) = Utf8.next (s, i)
            in SgmlDecl.isNameChar (syn, cp) andalso checkRest (i + w)
            end
      in
        if not (SgmlDecl.isNameStart (syn, cp0)) orelse not (checkRest w0) then
          bErr ("BAD-NAME", "invalid " ^ kind ^ " name '" ^ s ^ "'")
        else ()
      end

  fun attr (name, value) : Sgml.attribute =
    (checkName ("attribute", name);
     {name = name, value = value, attrType = M.CData, specified = true})

  fun tokenAttr (name, value) : Sgml.attribute =
    (checkName ("attribute", name);
     {name = name, value = value, attrType = M.Nmtoken, specified = true})

  fun idAttr (name, id) : Sgml.attribute =
    (checkName ("attribute", name);
     checkName ("ID", id);
     {name = name, value = id, attrType = M.Id, specified = true})

  fun boolAttr token : Sgml.attribute =
    (checkName ("attribute", token);
     {name = token, value = token, attrType = M.NameTokenGroup [token], specified = true})

  fun el gi attrs children : Sgml.element =
    (checkName ("element", gi);
     {
       gi = gi,
       attributes = attrs,
       linkAttributes = [],
       children = T.coalesceNodes children,
       omittedStart = false,
       omittedEnd = false,
       included = false
     })

  fun emptyEl gi attrs = el gi attrs []
  fun node e = Sgml.Element e
  fun txt s = Sgml.Text s
  fun sdata (entityName, text) = Sgml.Sdata {entityName = entityName, text = text}
  fun externalData entityName = (checkName ("entity", entityName); Sgml.ExternalData entityName)

  fun comment s =
    if String.isSubstring "--" s then
      bErr ("BAD-COMMENT", "SGML comment cannot contain '--'")
    else Sgml.Comment s

  fun pi data = Sgml.PI data
  fun frag ns = T.coalesceNodes ns

  fun doc root : Sgml.document =
    Sgml.DocumentRec {
      decl = SgmlDecl.webSgml,
      encoding = SOME Encoding.Utf8,
      baseUri = NONE,
      prolog = [],
      doctypeName = SOME (#gi root),
      publicId = NONE,
      systemId = NONE,
      dtd = SgmlDtd.empty,
      root = root,
      concur = [],
      epilog = [],
      entityInventory = []
    }

  fun docWith {decl, doctypeName, publicId, systemId, dtd, prolog, epilog} root : Sgml.document =
    Sgml.DocumentRec {
      decl = decl,
      encoding = SOME Encoding.Utf8,
      baseUri = NONE,
      prolog = prolog,
      doctypeName = doctypeName,
      publicId = publicId,
      systemId = systemId,
      dtd = dtd,
      root = root,
      concur = [],
      epilog = epilog,
      entityInventory = []
    }

  fun validate (d as Sgml.DocumentRec r : Sgml.document) : Sgml.document =
    let
      val dtdData = SgmlDtdRep.unwrap (#dtd r)
      val syn = SgmlLexer.compileSyntax (SgmlDecl.syntaxOf (#decl r))
      val feat = SgmlDecl.featuresOf (#decl r)
      val hasDtdElems = not (StringMap.isEmpty (#elements dtdData))
      val seenIds = ref StringSet.empty
      val pendingRefs = ref ([] : string list)

      val () =
        case #doctypeName r of
          SOME dn =>
            if hasDtdElems andalso #validity feat = SgmlDecl.ValidityType
               andalso #element (#implydef feat) = SgmlDecl.ImplyElemNo then
              let
                val expected = SgmlLexer.foldGeneral (syn, dn)
                val actual = SgmlLexer.foldGeneral (syn, #gi (#root r))
              in
                if expected <> actual then
                  bErr ("ROOT-MISMATCH", "root element " ^ actual ^ " does not match DOCTYPE " ^ expected)
                else ()
              end
            else ()
        | NONE => ()

      fun checkElem (e : Sgml.element, parIncl : StringSet.set, parExcl : StringSet.set) =
        let
          val gi = SgmlLexer.foldGeneral (syn, #gi e)
          val () =
            if StringSet.member (parExcl, gi) then
              bErr ("EXCLUDED", "element " ^ gi ^ " is excluded")
            else ()
          val edOpt = StringMap.find (#elements dtdData, gi)
          val () =
            case edOpt of
              SOME _ => ()
            | NONE =>
                if hasDtdElems andalso #validity feat = SgmlDecl.ValidityType
                   andalso #element (#implydef feat) = SgmlDecl.ImplyElemNo then
                  bErr ("UNDECL-ELEM", "undeclared element " ^ gi)
                else ()
          val attrMap =
            List.foldl (fn (a : Sgml.attribute, mp) =>
              let val an = SgmlLexer.foldGeneral (syn, #name a)
              in
                if StringMap.member (mp, an) then
                  bErr ("DUP-ATTR", "duplicate attribute '" ^ an ^ "' on " ^ gi)
                else StringMap.insert (mp, an, a)
              end) StringMap.empty (#attributes e)
          val () =
            List.app (fn (a : Sgml.attribute) =>
              case #attrType a of
                M.Id =>
                  let val iv = SgmlLexer.foldGeneral (syn, SgmlParser.collapseSpaces (#value a))
                  in
                    if StringSet.member (!seenIds, iv) then bErr ("DUP-ID", "duplicate ID " ^ iv)
                    else seenIds := StringSet.add (!seenIds, iv)
                  end
              | M.IdRef =>
                  let val rv = SgmlLexer.foldGeneral (syn, SgmlParser.collapseSpaces (#value a))
                  in pendingRefs := rv :: !pendingRefs
                  end
              | M.IdRefs =>
                  let
                    val toks = String.tokens Ascii.isSpace (#value a)
                  in
                    List.app (fn t =>
                      pendingRefs := SgmlLexer.foldGeneral (syn, t) :: !pendingRefs) toks
                  end
              | _ => ()) (#attributes e)
          val () =
            let val adecls = SgmlDtd.attlistOf (#dtd r, gi)
            in
              List.app (fn (ad : SgmlDtd.attr_decl) =>
                case (StringMap.find (attrMap, #name ad), #default ad) of
                  (NONE, M.Required) =>
                    bErr ("MISSING-REQUIRED", "missing #REQUIRED attribute '" ^ #name ad ^ "' on " ^ gi)
                | (SOME a, M.Fixed fv) =>
                    let
                      val normFv =
                        case #attrType ad of
                          M.CData => fv
                        | M.DataNotation _ => fv
                        | _ => SgmlLexer.foldGeneral (syn, SgmlParser.collapseSpaces fv)
                      val normAv =
                        case #attrType ad of
                          M.CData => #value a
                        | M.DataNotation _ => #value a
                        | _ => SgmlLexer.foldGeneral (syn, SgmlParser.collapseSpaces (#value a))
                    in
                      if normAv <> normFv then
                        bErr ("FIXED-MISMATCH", "attribute '" ^ #name ad ^ "' violates #FIXED value '" ^ fv ^ "'")
                      else ()
                    end
                | _ => ()) adecls
            end
        in
          case edOpt of
            NONE => List.app (fn Sgml.Element ch => checkElem (ch, parIncl, parExcl) | _ => ()) (#children e)
          | SOME ed =>
              (case #content ed of
                 M.EmptySpec =>
                   if null (#children e) then ()
                   else bErr ("EMPTY", "element " ^ gi ^ " must be EMPTY")
               | M.CDataSpec =>
                   List.app (fn Sgml.Element ch =>
                                  bErr ("CDATA-ELEM", "element " ^ #gi ch ^ " not allowed in CDATA element " ^ gi)
                              | _ => ()) (#children e)
               | M.RCDataSpec =>
                   List.app (fn Sgml.Element ch =>
                                  bErr ("RCDATA-ELEM", "element " ^ #gi ch ^ " not allowed in RCDATA element " ^ gi)
                              | _ => ()) (#children e)
               | M.ModelSpec {inclusions, exclusions, ...} =>
                   let
                     val incl = StringSet.union (parIncl, StringSet.fromList inclusions)
                     val excl = StringSet.union (parExcl, StringSet.fromList exclusions)
                     val modelOpt = StringMap.find (#models dtdData, gi)
                     val stRef = ref (Option.map M.initState modelOpt)
                     fun stepPcData () =
                       case (modelOpt, !stRef) of
                         (SOME cm, SOME ms) =>
                           (case M.stepModel (cm, ms, M.pcdataTok) of
                              SOME ms' => stRef := SOME ms'
                            | NONE => bErr ("NO-PCDATA", "text not allowed in " ^ gi))
                       | _ => ()
                     fun stepNode n =
                       case n of
                         Sgml.Element ch =>
                           let val cgi = SgmlLexer.foldGeneral (syn, #gi ch)
                           in
                             (case (modelOpt, !stRef) of
                                (SOME cm, SOME ms) =>
                                  (case M.stepModel (cm, ms, cgi) of
                                     SOME ms' => stRef := SOME ms'
                                   | NONE =>
                                       if StringSet.member (incl, cgi) then ()
                                       else bErr ("CONTENT-MODEL", "unexpected child " ^ cgi ^ " in " ^ gi))
                              | _ => ());
                             checkElem (ch, incl, excl)
                           end
                       | Sgml.Text s =>
                           if CharVector.all Ascii.isSpace s then ()
                           else stepPcData ()
                       | Sgml.Sdata _ => stepPcData ()
                       | Sgml.ExternalData _ => stepPcData ()
                       | _ => ()
                     val () = List.app stepNode (#children e)
                   in
                     case (modelOpt, !stRef) of
                       (SOME cm, SOME ms) =>
                         if M.isAccepting (cm, ms) then ()
                         else bErr ("INCOMPLETE", "content model incomplete in " ^ gi)
                     | _ => ()
                   end
               | _ => List.app (fn Sgml.Element ch => checkElem (ch, parIncl, parExcl) | _ => ()) (#children e))
        end

      val () = checkElem (#root r, StringSet.empty, StringSet.empty)
      val () =
        List.app (fn idr =>
          if StringSet.member (!seenIds, idr) then ()
          else bErr ("UNRESOLVED-IDREF", "IDREF " ^ idr ^ " has no target ID")) (!pendingRefs)
    in
      d
    end
end
