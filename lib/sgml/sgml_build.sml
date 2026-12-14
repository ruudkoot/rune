(* Validating SML '97 combinators for authoring ISO 8879 SGML documents. *)
structure SgmlBuild :> SGML_BUILD =
struct
  structure T = SgmlTypes
  structure M = SgmlModel

  fun bErr (code, msg) =
    raise SgmlInput.mkError (SgmlPos.Serialization, code, msg, NONE, SgmlPos.start, [])

  fun checkName (kind, s) =
    if String.size s = 0 then bErr ("EMPTY-NAME", "empty " ^ kind ^ " name")
    else
      let val syn = SgmlDecl.syntaxOf SgmlDecl.webSgml
      in
        if not (SgmlDecl.isNameStart (syn, #1 (Utf8.next (s, 0)))) then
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
      val seenIds = ref StringSet.empty
      val pendingRefs = ref ([] : string list)

      fun checkElem (e : Sgml.element, parIncl : StringSet.set, parExcl : StringSet.set) =
        let
          val gi = SgmlLexer.foldGeneral (syn, #gi e)
          val () =
            if StringSet.member (parExcl, gi) then
              bErr ("EXCLUDED", "element " ^ gi ^ " is excluded")
            else ()
          val edOpt = StringMap.find (#elements dtdData, gi)
          val () =
            List.app (fn (a : Sgml.attribute) =>
              if #attrType a = M.Id then
                if StringSet.member (!seenIds, #value a) then bErr ("DUP-ID", "duplicate ID " ^ #value a)
                else seenIds := StringSet.add (!seenIds, #value a)
              else if #attrType a = M.IdRef then
                pendingRefs := #value a :: !pendingRefs
              else ()) (#attributes e)
        in
          case edOpt of
            NONE => List.app (fn Sgml.Element ch => checkElem (ch, parIncl, parExcl) | _ => ()) (#children e)
          | SOME ed =>
              (case #content ed of
                 M.EmptySpec =>
                   if null (#children e) then ()
                   else bErr ("EMPTY", "element " ^ gi ^ " must be EMPTY")
               | M.ModelSpec {inclusions, exclusions, ...} =>
                   let
                     val incl = StringSet.union (parIncl, StringSet.fromList inclusions)
                     val excl = StringSet.union (parExcl, StringSet.fromList exclusions)
                     val modelOpt = StringMap.find (#models dtdData, gi)
                     val stRef = ref (Option.map M.initState modelOpt)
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
                           else
                             (case (modelOpt, !stRef) of
                                (SOME cm, SOME ms) =>
                                  (case M.stepModel (cm, ms, M.pcdataTok) of
                                     SOME ms' => stRef := SOME ms'
                                   | NONE => bErr ("NO-PCDATA", "text not allowed in " ^ gi))
                              | _ => ())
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
