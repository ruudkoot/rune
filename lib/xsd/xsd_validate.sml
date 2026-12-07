(* XML Schema 1.1 instance validator, conditional type assignment
   (<xs:alternative>), ancestor-isolated <xs:assert> evaluator, identity
   constraints (unique/key/keyref), ID/IDREF checking, and PSVI tree builder. *)
structure XsdValidate =
struct
  structure M = XsdModel
  structure A = XdmAtomic

  (* ---- Balanced AVL map keyed by Xdm.compareOrder ---- *)

  datatype 'v nmap =
      NE
    | NN of int * Xdm.node * 'v * 'v nmap * 'v nmap

  val nEmpty : 'v nmap = NE

  fun nHeight NE = 0
    | nHeight (NN (h, _, _, _, _)) = h

  fun nMk (k, v, l, r) =
    let
      val hl = nHeight l
      val hr = nHeight r
    in
      NN ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun nRotL (NN (_, k, v, l, NN (_, rk, rv, rl, rr))) =
        nMk (rk, rv, nMk (k, v, l, rl), rr)
    | nRotL t = t

  fun nRotR (NN (_, k, v, NN (_, lk, lv, ll, lr), r)) =
        nMk (lk, lv, ll, nMk (k, v, lr, r))
    | nRotR t = t

  fun nBalance (k, v, l, r) =
    let val bf = nHeight l - nHeight r
    in
      if bf > 1 then
        case l of
          NN (_, _, _, ll, lr) =>
            if nHeight ll >= nHeight lr then nRotR (nMk (k, v, l, r))
            else nRotR (nMk (k, v, nRotL l, r))
        | NE => nMk (k, v, l, r)
      else if bf < ~1 then
        case r of
          NN (_, _, _, rl, rr) =>
            if nHeight rr >= nHeight rl then nRotL (nMk (k, v, l, r))
            else nRotL (nMk (k, v, l, nRotR r))
        | NE => nMk (k, v, l, r)
      else nMk (k, v, l, r)
    end

  fun nInsert (m : 'v nmap, k : Xdm.node, v : 'v) : 'v nmap =
    case m of
      NE => NN (1, k, v, NE, NE)
    | NN (h, mk, mv, l, r) =>
        (case Xdm.compareOrder (k, mk) of
           LESS => nBalance (mk, mv, nInsert (l, k, v), r)
         | GREATER => nBalance (mk, mv, l, nInsert (r, k, v))
         | EQUAL => NN (h, k, v, l, r))

  fun nFind (m : 'v nmap, k : Xdm.node) : 'v option =
    case m of
      NE => NONE
    | NN (_, mk, mv, l, r) =>
        (case Xdm.compareOrder (k, mk) of
           LESS => nFind (l, k)
         | GREATER => nFind (r, k)
         | EQUAL => SOME mv)

  fun nIsEmpty NE = true
    | nIsEmpty _ = false

  (* ---- Helpers ---- *)

  fun elemNsBindings (elem : Xdm.node) : (string * string) list =
    List.map (fn (pOpt, u) => (case pOpt of NONE => "" | SOME p => p, u)) (Xdm.namespaces elem)

  fun isXsiAttr (q : XmlName.qname) : bool =
    M.normUri (#uri q) = SOME M.xsiNs

  fun findAttrByQName (attrs : Xdm.node list, target : XmlName.qname) : Xdm.node option =
    List.find (fn a =>
      case Xdm.nodeName a of
        SOME q => M.qnameEq (q, target)
      | NONE => false) attrs

  val xsiTypeQ = M.xsiQName "type"
  val xsiNilQ = M.xsiQName "nil"

  fun isWhitespaceOnly (s : string) : bool =
    CharVector.all M.isXmlSpace s

  fun pathStep (parentPath : string, elemQ : XmlName.qname, idx : int) : string =
    parentPath ^ "/" ^ M.formatQName elemQ ^ "[" ^ Int.toString idx ^ "]"

  fun attrPath (elemPath : string, attrQ : XmlName.qname) : string =
    elemPath ^ "/@" ^ M.formatQName attrQ

  (* ---- Isolated subtree builder (with materialized defaults and PSVI) ---- *)

  type default_additions = {
    extraAttrs : (XmlName.qname * string * Xdm.psvi_annotation) list,
    defaultText : string option
  }

  (* Build a fresh TinyTree subtree rooted at `src` (parentless for ElementNode,
     preserving DocumentNode if `src` is a DocumentNode) applying any defaults
     from `defaultsMap` and attaching every PSVI annotation from `psviMap`. *)
  fun materializeWithPsvi
      (psviMap : Xdm.psvi_annotation nmap,
       defaultsMap : default_additions nmap,
       src : Xdm.node) : Xdm.node =
    let
      (* Build structural tree and collect parallel annotation lists in preorder. *)
      val elemAnnsRev = ref ([] : Xdm.psvi_annotation option list)
      val attrAnnsRev = ref ([] : Xdm.psvi_annotation option list)

      fun buildElem (n : Xdm.node) : Xdm.node =
        let
          val qn = valOf (Xdm.nodeName n)
          val defOpt = nFind (defaultsMap, n)
          val origAttrs = Xdm.attributes n
          val extraAttrs =
            case defOpt of
              SOME d => #extraAttrs d
            | NONE => []
          val builtOrigAttrs =
            List.map (fn a =>
              Xdm.makeAttribute {name = valOf (Xdm.nodeName a), value = Xdm.stringValue a}) origAttrs
          val builtExtraAttrs =
            List.map (fn (aq, av, _) => Xdm.makeAttribute {name = aq, value = av}) extraAttrs
          val origChildren = Xdm.children n
          val builtChildren =
            case (origChildren, defOpt) of
              ([], SOME {defaultText = SOME dt, ...}) =>
                if size dt > 0 then [Xdm.makeText dt] else []
            | _ => List.map buildChild origChildren
        in
          Xdm.makeElement {
            name = qn,
            attributes = builtOrigAttrs @ builtExtraAttrs,
            namespaces = Xdm.namespaces n,
            children = builtChildren,
            baseUri = Xdm.baseUri n
          }
        end

      and buildChild (ch : Xdm.node) : Xdm.node =
        case Xdm.nodeKind ch of
          Xdm.ElementNode => buildElem ch
        | Xdm.TextNode => Xdm.makeText (Xdm.stringValue ch)
        | Xdm.CommentNode => Xdm.makeComment (Xdm.stringValue ch)
        | Xdm.PINode => Xdm.makePI {target = valOf (Xdm.piTarget ch), data = Xdm.stringValue ch}
        | _ => ch

      (* Record preorder PSVI annotations matching the exact tree built above. *)
      fun collectPreorder (n : Xdm.node) : unit =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            List.app collectPreorder (Xdm.children n)
        | Xdm.ElementNode =>
            let
              val defOpt = nFind (defaultsMap, n)
              val origAttrs = Xdm.attributes n
              val extraAttrs =
                case defOpt of
                  SOME d => #extraAttrs d
                | NONE => []
            in
              elemAnnsRev := nFind (psviMap, n) :: !elemAnnsRev;
              List.app (fn a => attrAnnsRev := nFind (psviMap, a) :: !attrAnnsRev) origAttrs;
              List.app (fn (_, _, ps) => attrAnnsRev := SOME ps :: !attrAnnsRev) extraAttrs;
              List.app collectPreorder (Xdm.children n)
            end
        | _ => ()

      val rawTree =
        case Xdm.nodeKind src of
          Xdm.DocumentNode =>
            Xdm.makeDocument {
              baseUri = Xdm.documentUri src,
              children = List.map buildChild (Xdm.children src)
            }
        | Xdm.ElementNode => buildElem src
        | _ => Xdm.copySubtree src

      val () = collectPreorder src
      val elemAnns = Vector.fromList (List.rev (!elemAnnsRev))
      val attrAnns = Vector.fromList (List.rev (!attrAnnsRev))
      val eIdx = ref 0
      val aIdx = ref 0

      fun annotate (n : Xdm.node) : Xdm.psvi_annotation option =
        case Xdm.nodeKind n of
          Xdm.ElementNode =>
            let val i = !eIdx
            in
              eIdx := i + 1;
              if i < Vector.length elemAnns then Vector.sub (elemAnns, i) else NONE
            end
        | Xdm.AttributeNode =>
            let val i = !aIdx
            in
              aIdx := i + 1;
              if i < Vector.length attrAnns then Vector.sub (attrAnns, i) else NONE
            end
        | _ => NONE
    in
      Xdm.withPsvi annotate rawTree
    end

  (* ---- Key tuple equality for identity constraints ---- *)

  type key_tuple = A.atomic list list

  fun tupleEqual (t1 : key_tuple, t2 : key_tuple) : bool =
    case (t1, t2) of
      ([], []) => true
    | (x :: xs, y :: ys) => XsdSimple.xsdValueListEqual (x, y) andalso tupleEqual (xs, ys)
    | _ => false

  fun tupleMember (t : key_tuple, ts : key_tuple list) : bool =
    List.exists (fn u => tupleEqual (t, u)) ts

  (* ---- Core validation engine ---- *)

  fun runValidation
      (schema : M.schema,
       mode : M.validation_mode,
       explicitRootType : XmlName.qname option,
       rootNode : Xdm.node) : M.validation_result =
    let
      val errorsRev = ref ([] : M.validation_error list)
      val psviMap = ref (nEmpty : Xdm.psvi_annotation nmap)
      val defaultsMap = ref (nEmpty : default_additions nmap)
      val idSet = ref ([] : string list)
      val idRefsRev = ref ([] : (string * XmlPos.span option * string) list)

      fun addErr (code : string, msg : string, sp : XmlPos.span option, path : string) : unit =
        errorsRev := {code = code, message = msg, span = sp, path = path} :: !errorsRev

      fun addErrs (es : M.validation_error list) : unit =
        List.app (fn e => errorsRev := e :: !errorsRev) es

      fun setPsvi (n : Xdm.node, ann : Xdm.psvi_annotation) : unit =
        psviMap := nInsert (!psviMap, n, ann)

      fun addDefaults (n : Xdm.node, add : default_additions) : unit =
        if null (#extraAttrs add) andalso not (isSome (#defaultText add)) then ()
        else defaultsMap := nInsert (!defaultsMap, n, add)

      fun isGlobalDefined (q : XmlName.qname) : bool =
        M.qMember (#elements schema, q)

      fun recordIds (tyQ : XmlName.qname, atomics : A.atomic list,
                     sp : XmlPos.span option, path : string) : unit =
        let
          val isId = M.isIdType (schema, tyQ)
          val isIdref = M.isIdrefType (schema, tyQ)
        in
          if isId then
            List.app (fn a =>
              let val tok = A.canonicalString a
              in
                if List.exists (fn prev => prev = tok) (!idSet) then
                  addErr ("cvc-id.2", "Duplicate xs:ID value '" ^ tok ^ "'", sp, path)
                else idSet := tok :: !idSet
              end) atomics
          else ();
          if isIdref then
            List.app (fn a =>
              idRefsRev := (A.canonicalString a, sp, path) :: !idRefsRev) atomics
          else ()
        end

      fun makeTypeCheckHook (ns : (string * string) list, sp : XmlPos.span option, path : string)
          : XmlName.qname * A.atomic -> bool =
        fn (targetQ, a) =>
          case XsdSimple.validateSimpleWithContext (schema, targetQ, A.canonicalString a, ns, sp, path) of
            M.Ok _ => true
          | M.Err _ => false

      fun checkFixedSimple (tyQ : XmlName.qname, actual : A.atomic list, fixedLex : string,
                            ns : (string * string) list, code : string,
                            sp : XmlPos.span option, path : string) : unit =
        case XsdSimple.validateSimpleWithContext (schema, tyQ, fixedLex, ns, sp, path) of
          M.Ok expected =>
            if XsdSimple.xsdValueListEqual (actual, expected) then ()
            else addErr (code, "Value does not match fixed value '" ^ fixedLex ^ "'", sp, path)
        | M.Err _ =>
            addErr (code, "Fixed value '" ^ fixedLex ^ "' is not valid for type " ^ M.formatQName tyQ, sp, path)

      fun evaluateAlternatives
          (elem : Xdm.node,
           decl : M.elem_decl,
           inheritedAttrs : (XmlName.qname * string) list,
           ns : (string * string) list,
           sp : XmlPos.span option,
           path : string) : XmlName.qname =
        if null (#alternatives decl) then #typeName decl
        else
          let
            val elemQ = valOf (Xdm.nodeName elem)
            val ownAttrs = Xdm.attributes elem
            val stubOwn =
              List.map (fn a =>
                Xdm.makeAttribute {name = valOf (Xdm.nodeName a), value = Xdm.stringValue a})
                ownAttrs
            val stubInh =
              List.mapPartial (fn (iq, iv) =>
                if isSome (findAttrByQName (ownAttrs, iq)) then NONE
                else SOME (Xdm.makeAttribute {name = iq, value = iv})) inheritedAttrs
            (* XSD 1.1 section 3.12.4: isolated stub with NO children and NO ancestors. *)
            val stub = Xdm.makeElement {
              name = elemQ,
              attributes = stubOwn @ stubInh,
              namespaces = Xdm.namespaces elem,
              children = [],
              baseUri = Xdm.baseUri elem
            }
            val baseDc =
              XPath.withTypeCheckHook (makeTypeCheckHook (ns, sp, path))
                (XPath.withContextItem (Xdm.Node stub) XPath.defaultDynamic)
            fun pick [] = #typeName decl
              | pick (alt :: rest) =
                  (case #test alt of
                     NONE => #typeName alt
                   | SOME spec =>
                       let
                         val dc =
                           case #baseUri spec of
                             SOME u => XPath.withStaticBaseUri u baseDc
                           | NONE => baseDc
                         val matched =
                           XPathEval.ebv (XPath.evaluate dc (#compiled spec))
                           handle XPath.XPathError _ => false
                       in
                         if matched then #typeName alt else pick rest
                       end)
            val chosen = pick (#alternatives decl)
          in
            if M.qnameEq (chosen, M.errorTypeQName) orelse M.isSubtype (schema, chosen, #typeName decl) then
              chosen
            else
              (addErr ("cvc-elt.4.3",
                "Alternative type " ^ M.formatQName chosen ^
                " is not derived from declared type " ^ M.formatQName (#typeName decl), sp, path);
               #typeName decl)
          end

      fun resolveXsiType
          (elem : Xdm.node,
           declOpt : M.elem_decl option,
           baseTypeQ : XmlName.qname,
           ns : (string * string) list,
           sp : XmlPos.span option,
           path : string) : XmlName.qname =
        case findAttrByQName (Xdm.attributes elem, xsiTypeQ) of
          NONE => baseTypeQ
        | SOME attr =>
            let val raw = Xdm.stringValue attr
            in
              case XsdSimple.resolveLexicalQName (ns, raw) of
                M.Err msg =>
                  (addErr ("cvc-elt.4.1", "Invalid xsi:type value '" ^ raw ^ "': " ^ msg, sp, path);
                   baseTypeQ)
              | M.Ok targetQ =>
                  (case M.lookupType (schema, targetQ) of
                     NONE =>
                       (addErr ("cvc-elt.4.2", "Cannot resolve xsi:type " ^ M.formatQName targetQ, sp, path);
                        baseTypeQ)
                   | SOME _ =>
                       if not (M.isSubtype (schema, targetQ, baseTypeQ)) then
                         (addErr ("cvc-elt.4.3",
                            "xsi:type " ^ M.formatQName targetQ ^
                            " is not derived from " ^ M.formatQName baseTypeQ, sp, path);
                          baseTypeQ)
                       else
                         let
                           val elemBlock =
                             case declOpt of
                               SOME d => #block d
                             | NONE => M.emptyDerivSet
                           val typeBlock =
                             case M.lookupType (schema, baseTypeQ) of
                               SOME (M.ComplexType ct) => #block ct
                             | _ => M.emptyDerivSet
                         in
                           if M.isDerivationBlocked (schema, targetQ, baseTypeQ, elemBlock) orelse
                              M.isDerivationBlocked (schema, targetQ, baseTypeQ, typeBlock)
                           then
                             (addErr ("cvc-elt.4.3",
                                "xsi:type " ^ M.formatQName targetQ ^
                                " is blocked by @block on " ^ M.formatQName baseTypeQ, sp, path);
                              baseTypeQ)
                           else targetQ
                         end)
            end

      fun checkXsiNil (elem : Xdm.node, declOpt : M.elem_decl option,
                       sp : XmlPos.span option, path : string) : bool =
        case findAttrByQName (Xdm.attributes elem, xsiNilQ) of
          NONE => false
        | SOME attr =>
            let val raw = M.wsCollapse (Xdm.stringValue attr)
            in
              if raw = "false" orelse raw = "0" then false
              else if raw = "true" orelse raw = "1" then
                let
                  val nillableOk =
                    case declOpt of
                      SOME d => #nillable d
                    | NONE => true
                  val () =
                    if not nillableOk then
                      addErr ("cvc-elt.3.1", "xsi:nil=\"true\" on non-nillable element", sp, path)
                    else ()
                  val () =
                    case declOpt of
                      SOME d =>
                        (case #valueConstraint d of
                           M.VCFixed _ =>
                             addErr ("cvc-elt.3.2.2",
                               "xsi:nil=\"true\" is not allowed on element with @fixed", sp, path)
                         | _ => ())
                    | NONE => ()
                  val hasNonEmptyContent =
                    List.exists (fn ch =>
                      case Xdm.nodeKind ch of
                        Xdm.ElementNode => true
                      | Xdm.TextNode => size (Xdm.stringValue ch) > 0
                      | _ => false) (Xdm.children elem)
                  val () =
                    if hasNonEmptyContent then
                      addErr ("cvc-elt.3.2.1",
                        "Nilled element (xsi:nil=\"true\") must have empty content", sp, path)
                    else ()
                in
                  true
                end
              else
                (addErr ("cvc-elt.3.1", "Invalid xsi:nil value '" ^ raw ^ "'", sp, path);
                 false)
            end

      type ic_table_map = key_tuple list M.qmap

      fun mergeIcTables (a : ic_table_map, b : ic_table_map) : ic_table_map =
        M.qFold (fn (k, ts, acc) =>
          case M.qFind (acc, k) of
            NONE => M.qInsert (acc, k, ts)
          | SOME prev => M.qInsert (acc, k, prev @ ts)) a b

      fun validateAttributes
          (elem : Xdm.node,
           ctOpt : M.complex_type_def option,
           ns : (string * string) list,
           sp : XmlPos.span option,
           path : string)
          : (XmlName.qname * string * Xdm.psvi_annotation) list * (XmlName.qname * string) list =
        let
          val attrs = Xdm.attributes elem
          val extraAttrsRev = ref ([] : (XmlName.qname * string * Xdm.psvi_annotation) list)
          val newInhRev = ref ([] : (XmlName.qname * string) list)

          fun validateAttrWithDecl (aNode : Xdm.node, aQ : XmlName.qname, aType : XmlName.qname,
                                    aVc : M.value_constraint, inh : bool) =
            let
              val ap = attrPath (path, aQ)
              val raw = Xdm.stringValue aNode
              val asp = Xdm.sourceSpan aNode
            in
              (if inh then newInhRev := (aQ, raw) :: !newInhRev else ());
              case XsdSimple.validateSimpleWithContext (schema, aType, raw, ns, asp, ap) of
                M.Err es => addErrs es
              | M.Ok atoms =>
                  let
                    val () =
                      case aVc of
                        M.VCFixed fv =>
                          checkFixedSimple (aType, atoms, fv, ns, "cvc-attribute.4", asp, ap)
                      | _ => ()
                    val () = recordIds (aType, atoms, asp, ap)
                    val ann : Xdm.psvi_annotation = {
                      typeName = aType,
                      typedValue = atoms,
                      nilled = false,
                      isId = M.isIdType (schema, aType),
                      isIdrefs = M.isIdrefType (schema, aType)
                    }
                  in
                    setPsvi (aNode, ann)
                  end
            end
        in
          case ctOpt of
            NONE =>
              (* Simple type: no non-xsi attributes allowed! *)
              (List.app (fn a =>
                let val aq = valOf (Xdm.nodeName a)
                in
                  if isXsiAttr aq then ()
                  else addErr ("cvc-type.3.1.1",
                         "Element with simple type cannot carry attribute @" ^ M.formatQName aq,
                         Xdm.sourceSpan a, attrPath (path, aq))
                end) attrs;
               ([], []))
          | SOME ct =>
              let
                val uses = #attributes ct
                val anyAttr = #anyAttribute ct
                fun findUse q = List.find (fn u => M.qnameEq (#name (#decl u), q)) uses
                fun checkPresent (a : Xdm.node) =
                  let
                    val aq = valOf (Xdm.nodeName a)
                    val ap = attrPath (path, aq)
                    val asp = Xdm.sourceSpan a
                  in
                    if isXsiAttr aq then ()
                    else
                      case findUse aq of
                        SOME u =>
                          if #use u = M.UseProhibited then
                            addErr ("cvc-complex-type.3.2.1",
                              "Prohibited attribute @" ^ M.formatQName aq, asp, ap)
                          else
                            validateAttrWithDecl (a, aq, #typeName (#decl u), #valueConstraint u, #inheritable u)
                      | NONE =>
                          (case anyAttr of
                             NONE =>
                               addErr ("cvc-complex-type.3.2.2",
                                 "Attribute @" ^ M.formatQName aq ^ " is not allowed on " ^ M.formatQName (#name ct),
                                 asp, ap)
                           | SOME wc =>
                               if not (M.wildcardMatches (fn q => M.qMember (#attributes schema, q)) wc aq) then
                                 addErr ("cvc-complex-type.3.2.2",
                                   "Attribute @" ^ M.formatQName aq ^ " does not match <xs:anyAttribute>",
                                   asp, ap)
                               else
                                 (case #processContents wc of
                                    M.PCSkip => ()
                                  | M.PCStrict =>
                                      (case M.lookupGlobalAttr (schema, aq) of
                                         SOME ga =>
                                           validateAttrWithDecl (a, aq, #typeName ga, #valueConstraint ga, #inheritable ga)
                                       | NONE =>
                                           addErr ("cvc-complex-type.3.2.2",
                                             "No global attribute declaration for strict wildcard @" ^ M.formatQName aq,
                                             asp, ap))
                                  | M.PCLax =>
                                      (case M.lookupGlobalAttr (schema, aq) of
                                         SOME ga =>
                                           validateAttrWithDecl (a, aq, #typeName ga, #valueConstraint ga, #inheritable ga)
                                       | NONE => ())))
                  end
                val () = List.app checkPresent attrs

                (* Check required attributes and materialize defaults/fixed. *)
                fun checkMissing (u : M.attr_use) =
                  let val aq = #name (#decl u)
                  in
                    if isSome (findAttrByQName (attrs, aq)) then ()
                    else
                      case #use u of
                        M.UseRequired =>
                          addErr ("cvc-complex-type.4",
                            "Required attribute @" ^ M.formatQName aq ^ " is missing", sp, path)
                      | M.UseProhibited => ()
                      | M.UseOptional =>
                          (case #valueConstraint u of
                             M.VCNone => ()
                           | M.VCDefault dv =>
                               let
                                 val aType = #typeName (#decl u)
                                 val ap = attrPath (path, aq)
                               in
                                 (if #inheritable u then newInhRev := (aq, dv) :: !newInhRev else ());
                                 case XsdSimple.validateSimpleWithContext (schema, aType, dv, ns, sp, ap) of
                                   M.Ok atoms =>
                                     let
                                       val () = recordIds (aType, atoms, sp, ap)
                                       val ann : Xdm.psvi_annotation = {
                                         typeName = aType,
                                         typedValue = atoms,
                                         nilled = false,
                                         isId = M.isIdType (schema, aType),
                                         isIdrefs = M.isIdrefType (schema, aType)
                                       }
                                     in
                                       extraAttrsRev := (aq, dv, ann) :: !extraAttrsRev
                                     end
                                 | M.Err es => addErrs es
                               end
                           | M.VCFixed fv =>
                               let
                                 val aType = #typeName (#decl u)
                                 val ap = attrPath (path, aq)
                               in
                                 (if #inheritable u then newInhRev := (aq, fv) :: !newInhRev else ());
                                 case XsdSimple.validateSimpleWithContext (schema, aType, fv, ns, sp, ap) of
                                   M.Ok atoms =>
                                     let
                                       val () = recordIds (aType, atoms, sp, ap)
                                       val ann : Xdm.psvi_annotation = {
                                         typeName = aType,
                                         typedValue = atoms,
                                         nilled = false,
                                         isId = M.isIdType (schema, aType),
                                         isIdrefs = M.isIdrefType (schema, aType)
                                       }
                                     in
                                       extraAttrsRev := (aq, fv, ann) :: !extraAttrsRev
                                     end
                                 | M.Err es => addErrs es
                               end)
                  end
                val () = List.app checkMissing uses
              in
                (List.rev (!extraAttrsRev), List.rev (!newInhRev))
              end
        end

      fun evaluateComplexAssertions
          (isolatedRoot : Xdm.node,
           asserts : M.xpath_spec list,
           ns : (string * string) list,
           sp : XmlPos.span option,
           path : string) : unit =
        let
          val baseDc =
            XPath.withTypeCheckHook (makeTypeCheckHook (ns, sp, path))
              (XPath.withContextItem (Xdm.Node isolatedRoot) XPath.defaultDynamic)
          fun evalOne (spec : M.xpath_spec) =
            let
              val dc =
                case #baseUri spec of
                  SOME u => XPath.withStaticBaseUri u baseDc
                | NONE => baseDc
              val ok =
                XPathEval.ebv (XPath.evaluate dc (#compiled spec))
                handle XPath.XPathError _ => false
            in
              if ok then ()
              else addErr ("cvc-assertion.3.13.4.1",
                     "Assertion failed: " ^ #exprText spec, sp, path)
            end
        in
          List.app evalOne asserts
        end

      fun evaluateIdentityConstraints
          (isolatedRoot : Xdm.node,
           ics : M.identity_constraint list,
           childTables : ic_table_map,
           ns : (string * string) list,
           sp : XmlPos.span option,
           path : string) : ic_table_map =
        let
          val tablesRef = ref childTables
          val hook = makeTypeCheckHook (ns, sp, path)

          fun evalXPathNodes (ctxNode : Xdm.node, spec : M.xpath_spec) : Xdm.node list =
            let
              val dc0 =
                XPath.withTypeCheckHook hook
                  (XPath.withContextItem (Xdm.Node ctxNode) XPath.defaultDynamic)
              val dc =
                case #baseUri spec of
                  SOME u => XPath.withStaticBaseUri u dc0
                | NONE => dc0
              val items = Xdm.toList (XPath.evaluate dc (#compiled spec))
                          handle XPath.XPathError _ => []
            in
              List.mapPartial (fn Xdm.Node n => SOME n | _ => NONE) items
            end

          fun extractTuple (ic : M.identity_constraint, target : Xdm.node) : key_tuple option =
            let
              val isKey = case #kind ic of M.ICKey => true | _ => false
              fun evalFields ([], acc) = SOME (List.rev acc)
                | evalFields (fSpec :: rest, acc) =
                    let val selected = evalXPathNodes (target, fSpec)
                    in
                      case selected of
                        [] =>
                          if isKey then
                            (addErr ("cvc-identity-constraint.4.2.1",
                               "Key '" ^ M.formatQName (#name ic) ^ "' has missing field '" ^
                               #exprText fSpec ^ "'", sp, path);
                             NONE)
                          else NONE
                      | [fNode] =>
                          if Xdm.isNilled fNode then
                            if isKey then
                              (addErr ("cvc-identity-constraint.4.2.1",
                                 "Key '" ^ M.formatQName (#name ic) ^ "' field is nilled", sp, path);
                               NONE)
                            else NONE
                          else
                            let val tv = Xdm.typedValue fNode
                            in
                              if null tv then
                                (addErr ("cvc-identity-constraint.3",
                                   "Identity constraint '" ^ M.formatQName (#name ic) ^
                                   "' field '" ^ #exprText fSpec ^ "' has non-simple content", sp, path);
                                 NONE)
                              else evalFields (rest, tv :: acc)
                            end
                      | _ =>
                          (addErr ("cvc-identity-constraint.3",
                             "Identity constraint '" ^ M.formatQName (#name ic) ^
                             "' field '" ^ #exprText fSpec ^ "' selected multiple nodes", sp, path);
                           NONE)
                    end
            in
              evalFields (#fields ic, [])
            end

          (* Evaluate unique and key constraints first so keyrefs on the same element can reference them. *)
          fun evalUniqueOrKey (ic : M.identity_constraint) =
            let
              val targets = evalXPathNodes (isolatedRoot, #selector ic)
              val seen = ref ([] : key_tuple list)
              val dupCode =
                case #kind ic of
                  M.ICKey => "cvc-identity-constraint.4.2.2"
                | _ => "cvc-identity-constraint.4.1"
              fun step target =
                case extractTuple (ic, target) of
                  NONE => ()
                | SOME tup =>
                    if tupleMember (tup, !seen) then
                      addErr (dupCode,
                        "Duplicate identity constraint value for '" ^ M.formatQName (#name ic) ^ "'",
                        sp, path)
                    else seen := tup :: !seen
              val () = List.app step targets
              val existing = Option.getOpt (M.qFind (!tablesRef, #name ic), [])
            in
              tablesRef := M.qInsert (!tablesRef, #name ic, List.rev (!seen) @ existing)
            end

          fun evalKeyRef (ic : M.identity_constraint, referQ : XmlName.qname) =
            let
              val refTuples = Option.getOpt (M.qFind (!tablesRef, referQ), [])
              val targets = evalXPathNodes (isolatedRoot, #selector ic)
              fun step target =
                case extractTuple (ic, target) of
                  NONE => ()
                | SOME tup =>
                    if tupleMember (tup, refTuples) then ()
                    else
                      addErr ("cvc-identity-constraint.4.3",
                        "Keyref '" ^ M.formatQName (#name ic) ^
                        "' has no matching key in '" ^ M.formatQName referQ ^ "'",
                        sp, path)
            in
              List.app step targets
            end

          val () =
            List.app (fn ic =>
              case #kind ic of
                M.ICUnique => evalUniqueOrKey ic
              | M.ICKey => evalUniqueOrKey ic
              | M.ICKeyRef _ => ()) ics
          val () =
            List.app (fn ic =>
              case #kind ic of
                M.ICKeyRef rq => evalKeyRef (ic, rq)
              | _ => ()) ics
        in
          !tablesRef
        end

      fun validateElement
          (elem : Xdm.node,
           declOpt : M.elem_decl option,
           forcedTypeOpt : XmlName.qname option,
           inheritedAttrs : (XmlName.qname * string) list,
           path : string) : ic_table_map =
        let
          val sp = Xdm.sourceSpan elem
          val ns = elemNsBindings elem
          val () =
            case declOpt of
              SOME d =>
                if #abstract d then
                  addErr ("cvc-elt.2",
                    "Abstract element " ^ M.formatQName (#name d) ^ " cannot appear in instance", sp, path)
                else ()
            | NONE => ()

          val altTypeQ =
            case (forcedTypeOpt, declOpt) of
              (SOME ft, _) => ft
            | (NONE, SOME d) => evaluateAlternatives (elem, d, inheritedAttrs, ns, sp, path)
            | (NONE, NONE) => M.anyTypeQName

          val effTypeQ = resolveXsiType (elem, declOpt, altTypeQ, ns, sp, path)
          val nilled = checkXsiNil (elem, declOpt, sp, path)

          val typeDefOpt = M.lookupType (schema, effTypeQ)
          val () =
            case typeDefOpt of
              NONE =>
                addErr ("cvc-type.1", "Unknown type " ^ M.formatQName effTypeQ, sp, path)
            | SOME (M.ComplexType ct) =>
                if #abstract ct then
                  addErr ("cvc-type.2",
                    "Abstract complexType " ^ M.formatQName effTypeQ ^ " cannot be instantiated", sp, path)
                else ()
            | SOME (M.SimpleType _) => ()

          val ctOpt =
            case typeDefOpt of
              SOME (M.ComplexType ct) => SOME ct
            | _ => NONE

          val (extraAttrs, newInh) = validateAttributes (elem, ctOpt, ns, sp, path)
          val nextInh =
            let
              val kept =
                List.filter (fn (q, _) =>
                  not (List.exists (fn (nq, _) => M.qnameEq (q, nq)) newInh)) inheritedAttrs
            in
              newInh @ kept
            end

          val defaultTextRef = ref (NONE : string option)
          val childTablesRef = ref (M.qEmpty : ic_table_map)
          val elemPsviRef = ref (NONE : Xdm.psvi_annotation option)

          fun validateSimpleBody (sTypeQ : XmlName.qname, psviTypeQ : XmlName.qname) =
            let
              val kids = Xdm.children elem
              val hasChildElem = List.exists (fn c => Xdm.nodeKind c = Xdm.ElementNode) kids
              val () =
                if hasChildElem then
                  addErr ("cvc-type.3.1.2",
                    "Element with simple content cannot have child elements", sp, path)
                else ()
              val rawText = Xdm.stringValue elem
              val vc = case declOpt of SOME d => #valueConstraint d | NONE => M.VCNone
              val (effText, usedDefault) =
                if size rawText = 0 andalso not hasChildElem then
                  case vc of
                    M.VCDefault dv => (defaultTextRef := SOME dv; (dv, true))
                  | M.VCFixed fv => (defaultTextRef := SOME fv; (fv, true))
                  | M.VCNone => ("", false)
                else (rawText, false)
            in
              case XsdSimple.validateSimpleWithContext (schema, sTypeQ, effText, ns, sp, path) of
                M.Err es =>
                  (addErrs es;
                   elemPsviRef := SOME {
                     typeName = psviTypeQ,
                     typedValue = [],
                     nilled = false,
                     isId = false,
                     isIdrefs = false
                   })
              | M.Ok atoms =>
                  let
                    val () =
                      if not usedDefault then
                        case vc of
                          M.VCFixed fv =>
                            checkFixedSimple (sTypeQ, atoms, fv, ns, "cvc-elt.5.2.2.2.2", sp, path)
                        | _ => ()
                      else ()
                    val () = recordIds (sTypeQ, atoms, sp, path)
                  in
                    elemPsviRef := SOME {
                      typeName = psviTypeQ,
                      typedValue = atoms,
                      nilled = false,
                      isId = M.isIdType (schema, sTypeQ),
                      isIdrefs = M.isIdrefType (schema, sTypeQ)
                    }
                  end
            end

          fun validateChildrenWithCm (cm : M.compiled_cm, mixed : bool, psviTypeQ : XmlName.qname) =
            let
              val kids = Xdm.children elem
              val stateRef = ref (XsdAutomaton.start cm)
              val childIdxRef = ref 0
              val hadElemRef = ref false

              fun processChild (ch : Xdm.node) =
                case Xdm.nodeKind ch of
                  Xdm.TextNode =>
                    if not mixed andalso not (isWhitespaceOnly (Xdm.stringValue ch)) then
                      addErr ("cvc-complex-type.2.3",
                        "Character data is not allowed in element-only content", Xdm.sourceSpan ch, path)
                    else ()
                | Xdm.ElementNode =>
                    let
                      val () = hadElemRef := true
                      val () = childIdxRef := !childIdxRef + 1
                      val cq = valOf (Xdm.nodeName ch)
                      val cpath = pathStep (path, cq, !childIdxRef)
                      val csp = Xdm.sourceSpan ch
                    in
                      case XsdAutomaton.step (#maxCounterStates schema, isGlobalDefined, cm, !stateRef, cq) of
                        XsdAutomaton.StepElem (matchedDecl, nextSt) =>
                          let
                            val () = stateRef := nextSt
                            val subT = validateElement (ch, SOME matchedDecl, NONE, nextInh, cpath)
                          in
                            childTablesRef := mergeIcTables (!childTablesRef, subT)
                          end
                      | XsdAutomaton.StepWildcard (wc, nextSt) =>
                          let
                            val () = stateRef := nextSt
                          in
                            case #processContents wc of
                              M.PCSkip => ()
                            | M.PCStrict =>
                                (case M.lookupGlobalElem (schema, cq) of
                                   SOME gd =>
                                     let val subT = validateElement (ch, SOME gd, NONE, nextInh, cpath)
                                     in childTablesRef := mergeIcTables (!childTablesRef, subT) end
                                 | NONE =>
                                     if isSome (findAttrByQName (Xdm.attributes ch, xsiTypeQ)) then
                                       let val subT = validateElement (ch, NONE, NONE, nextInh, cpath)
                                       in childTablesRef := mergeIcTables (!childTablesRef, subT) end
                                     else
                                       addErr ("cvc-complex-type.2.4.c",
                                         "Strict wildcard matched element " ^ M.formatQName cq ^
                                         " with no global declaration", csp, cpath))
                            | M.PCLax =>
                                (case M.lookupGlobalElem (schema, cq) of
                                   SOME gd =>
                                     let val subT = validateElement (ch, SOME gd, NONE, nextInh, cpath)
                                     in childTablesRef := mergeIcTables (!childTablesRef, subT) end
                                 | NONE =>
                                     if isSome (findAttrByQName (Xdm.attributes ch, xsiTypeQ)) then
                                       let val subT = validateElement (ch, NONE, NONE, nextInh, cpath)
                                       in childTablesRef := mergeIcTables (!childTablesRef, subT) end
                                     else
                                       let val subT = validateLaxSubtree (ch, nextInh, cpath)
                                       in childTablesRef := mergeIcTables (!childTablesRef, subT) end)
                          end
                      | XsdAutomaton.StepError msg =>
                          addErr ("cvc-complex-type.2.4.a", msg, csp, cpath)
                    end
                | _ => ()

              val () = List.app processChild kids
              val () =
                if not (XsdAutomaton.finish (cm, !stateRef)) then
                  addErr ("cvc-complex-type.2.4.b",
                    "Content of element " ^ M.formatQName (valOf (Xdm.nodeName elem)) ^ " is not complete",
                    sp, path)
                else ()
              val vc = case declOpt of SOME d => #valueConstraint d | NONE => M.VCNone
              val rawText = Xdm.stringValue elem
              val effMixedText =
                if mixed andalso not (!hadElemRef) andalso size rawText = 0 then
                  case vc of
                    M.VCDefault dv => (defaultTextRef := SOME dv; dv)
                  | M.VCFixed fv => (defaultTextRef := SOME fv; fv)
                  | M.VCNone => rawText
                else
                  (if mixed andalso not (!hadElemRef) then
                     case vc of
                       M.VCFixed fv =>
                         if rawText <> fv then
                           addErr ("cvc-elt.5.2.2.2.1",
                             "Mixed content does not match fixed value '" ^ fv ^ "'", sp, path)
                         else ()
                     | _ => ()
                   else ();
                   rawText)
              val tv =
                if mixed then [A.mkAtomic (A.UntypedAtomic, A.AUntyped effMixedText)]
                else []
            in
              elemPsviRef := SOME {
                typeName = psviTypeQ,
                typedValue = tv,
                nilled = false,
                isId = false,
                isIdrefs = false
              }
            end

          val () =
            if nilled then
              elemPsviRef := SOME {
                typeName = effTypeQ,
                typedValue = [],
                nilled = true,
                isId = false,
                isIdrefs = false
              }
            else
              case typeDefOpt of
                NONE => ()
              | SOME (M.SimpleType st) => validateSimpleBody (#name st, effTypeQ)
              | SOME (M.ComplexType ct) =>
                  (case #content ct of
                     M.EmptyContent =>
                       let
                         val hasAnyContent =
                           List.exists (fn ch =>
                             case Xdm.nodeKind ch of
                               Xdm.ElementNode => true
                             | Xdm.TextNode => size (Xdm.stringValue ch) > 0
                             | _ => false) (Xdm.children elem)
                       in
                         if hasAnyContent then
                           addErr ("cvc-complex-type.2.1",
                             "Element with empty content type must have no character or element children",
                             sp, path)
                         else ();
                         elemPsviRef := SOME {
                           typeName = effTypeQ,
                           typedValue = [],
                           nilled = false,
                           isId = false,
                           isIdrefs = false
                         }
                       end
                   | M.SimpleContent sTypeQ =>
                       validateSimpleBody (sTypeQ, effTypeQ)
                   | M.ElementOnlyContent {automaton = SOME cm, ...} =>
                       validateChildrenWithCm (cm, false, effTypeQ)
                   | M.ElementOnlyContent {openContent, automaton = NONE, ...} =>
                       validateChildrenWithCm (M.CMEmpty openContent, false, effTypeQ)
                   | M.MixedContent {automaton = SOME cm, ...} =>
                       validateChildrenWithCm (cm, true, effTypeQ)
                   | M.MixedContent {openContent, automaton = NONE, ...} =>
                       validateChildrenWithCm (M.CMEmpty openContent, true, effTypeQ))

          val () =
            case !elemPsviRef of
              SOME ann => setPsvi (elem, ann)
            | NONE => ()
          val () = addDefaults (elem, {extraAttrs = extraAttrs, defaultText = !defaultTextRef})

          val asserts =
            case ctOpt of
              SOME ct => #assertions ct
            | NONE => []
          val ics =
            case declOpt of
              SOME d => #identityConstraints d
            | NONE => []

          (* Only materialize an isolated parentless PSVI subtree when <xs:assert>
             or identity constraints actually require XPath evaluation. *)
          val outTables =
            if null asserts andalso null ics then !childTablesRef
            else
              let
                val isolated = materializeWithPsvi (!psviMap, !defaultsMap, elem)
                val () =
                  if not (null asserts) then
                    evaluateComplexAssertions (isolated, asserts, ns, sp, path)
                  else ()
              in
                if not (null ics) then
                  evaluateIdentityConstraints (isolated, ics, !childTablesRef, ns, sp, path)
                else !childTablesRef
              end
        in
          outTables
        end

      and validateLaxSubtree (elem : Xdm.node, inheritedAttrs : (XmlName.qname * string) list,
                              path : string) : ic_table_map =
        let
          val idxRef = ref 0
          val tablesRef = ref (M.qEmpty : ic_table_map)
          fun stepChild ch =
            if Xdm.nodeKind ch <> Xdm.ElementNode then ()
            else
              let
                val () = idxRef := !idxRef + 1
                val cq = valOf (Xdm.nodeName ch)
                val cpath = pathStep (path, cq, !idxRef)
              in
                case M.lookupGlobalElem (schema, cq) of
                  SOME gd =>
                    tablesRef := mergeIcTables (!tablesRef,
                      validateElement (ch, SOME gd, NONE, inheritedAttrs, cpath))
                | NONE =>
                    if isSome (findAttrByQName (Xdm.attributes ch, xsiTypeQ)) then
                      tablesRef := mergeIcTables (!tablesRef,
                        validateElement (ch, NONE, NONE, inheritedAttrs, cpath))
                    else
                      tablesRef := mergeIcTables (!tablesRef,
                        validateLaxSubtree (ch, inheritedAttrs, cpath))
              end
          val () = List.app stepChild (Xdm.children elem)
        in
          !tablesRef
        end

      (* Locate the target element node to validate. *)
      val targetElemOpt =
        case Xdm.nodeKind rootNode of
          Xdm.DocumentNode =>
            List.find (fn ch => Xdm.nodeKind ch = Xdm.ElementNode) (Xdm.children rootNode)
        | Xdm.ElementNode => SOME rootNode
        | _ => NONE

      val rootAssessed = ref false

      val () =
        case targetElemOpt of
          NONE =>
            addErr ("cvc-elt.1.a", "Document has no root element to validate", Xdm.sourceSpan rootNode, "/")
        | SOME rootElem =>
            let
              val rq = valOf (Xdm.nodeName rootElem)
              val rpath = "/" ^ M.formatQName rq ^ "[1]"
            in
              case explicitRootType of
                SOME tyQ =>
                  (rootAssessed := true;
                   ignore (validateElement (rootElem, NONE, SOME tyQ, [], rpath)))
              | NONE =>
                  (case M.lookupGlobalElem (schema, rq) of
                     SOME gd =>
                       (rootAssessed := true;
                        ignore (validateElement (rootElem, SOME gd, NONE, [], rpath)))
                   | NONE =>
                       if isSome (findAttrByQName (Xdm.attributes rootElem, xsiTypeQ)) then
                         (rootAssessed := true;
                          ignore (validateElement (rootElem, NONE, NONE, [], rpath)))
                       else
                         (case mode of
                            M.Strict =>
                              addErr ("cvc-elt.1.a",
                                "Cannot find global element declaration for " ^ M.formatQName rq,
                                Xdm.sourceSpan rootElem, rpath)
                          | M.Lax =>
                              ignore (validateLaxSubtree (rootElem, [], rpath))))
            end

      (* Check document-wide IDREF resolution against collected IDs. *)
      val () =
        List.app (fn (tok, sp, path) =>
          if List.exists (fn idv => idv = tok) (!idSet) then ()
          else addErr ("cvc-id.1", "Unresolved xs:IDREF value '" ^ tok ^ "'", sp, path))
          (List.rev (!idRefsRev))

      val errors = List.rev (!errorsRev)
      val psviTree =
        if nIsEmpty (!defaultsMap) then
          Xdm.withPsvi (fn n => nFind (!psviMap, n)) rootNode
        else
          materializeWithPsvi (!psviMap, !defaultsMap, rootNode)
      val (isValid, validity) =
        if not (null errors) then (false, M.Invalid)
        else if !rootAssessed then (true, M.Valid)
        else (true, M.NotKnown)
    in
      {valid = isValid, validity = validity, psvi = psviTree, errors = errors}
    end

  fun validateNodeWithMode (schema : M.schema, mode : M.validation_mode, node : Xdm.node)
      : M.validation_result =
    runValidation (schema, mode, NONE, node)

  fun validateNode (schema : M.schema) (node : Xdm.node) : M.validation_result =
    runValidation (schema, M.Strict, NONE, node)

  fun validateElementAsType (schema : M.schema, typeName : XmlName.qname, node : Xdm.node)
      : M.validation_result =
    runValidation (schema, M.Strict, SOME typeName, node)

  fun validateDocument (schema : M.schema) (doc : Xml.document) : M.validation_result =
    runValidation (schema, M.Strict, NONE, Xdm.fromDocument doc)

  fun validateStream (schema : M.schema) (reader : XmlStream.reader) : M.validation_result =
    let
      val tree = Xdm.fromStream {keepSpans = true, baseUri = NONE} reader
    in
      runValidation (schema, M.Strict, NONE, tree)
    end

  fun validateSimpleType (schema : M.schema, typeName : XmlName.qname, lexical : string)
      : (A.atomic list, M.validation_error list) M.result =
    XsdSimple.validateSimpleWithContext (schema, typeName, lexical, [], NONE, "")
end
