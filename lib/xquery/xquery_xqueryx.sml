(* Direct bidirectional W3C XQueryX 3.1 (http://www.w3.org/2005/XQueryX)
   XML <-> AST codec covering XQuery 3.1, Update 3.0, and Full Text 3.0
   (docs/plans/lib/xml-part2.md, M8 / D3). *)

structure XQueryX =
struct
  open XQueryAst

  (* ---- XML builder helpers ---- *)

  fun qXqx loc : XmlName.qname =
    {uri = SOME xqxNs, localName = loc, prefix = SOME "xqx"}

  fun qXqxuf loc : XmlName.qname =
    {uri = SOME xqxufNs, localName = loc, prefix = SOME "xqxuf"}

  fun qXqxft loc : XmlName.qname =
    {uri = SOME xqxftNs, localName = loc, prefix = SOME "xqxft"}

  fun mkAttr (q : XmlName.qname, v : string) : Xml.attribute = {
    name = q,
    value = v,
    attrType = XmlDtd.CData,
    specified = true
  }

  fun mkElemWith (q : XmlName.qname, ns : XmlStream.ns_decl list, attrs : Xml.attribute list, kids : Xml.node list) : Xml.element = {
    name = q,
    namespaces = ns,
    attributes = attrs,
    children = kids
  }

  fun xqxE (loc : string, kids : Xml.node list) : Xml.node =
    Xml.Element (mkElemWith (qXqx loc, [], [], kids))

  fun xqxEA (loc : string, attrs : Xml.attribute list, kids : Xml.node list) : Xml.node =
    Xml.Element (mkElemWith (qXqx loc, [], attrs, kids))

  fun xqxText (loc : string, txt : string) : Xml.node =
    xqxE (loc, if txt = "" then [] else [Xml.Text txt])

  fun xqxufE (loc : string, kids : Xml.node list) : Xml.node =
    Xml.Element (mkElemWith (qXqxuf loc, [], [], kids))

  fun xqxufEA (loc : string, attrs : Xml.attribute list, kids : Xml.node list) : Xml.node =
    Xml.Element (mkElemWith (qXqxuf loc, [], attrs, kids))

  fun xqxftE (loc : string, kids : Xml.node list) : Xml.node =
    Xml.Element (mkElemWith (qXqxft loc, [], [], kids))

  fun xqxftEA (loc : string, attrs : Xml.attribute list, kids : Xml.node list) : Xml.node =
    Xml.Element (mkElemWith (qXqxft loc, [], attrs, kids))

  fun qnameAttrs (q : XmlName.qname) : Xml.attribute list =
    (case #prefix q of SOME p => [mkAttr (qXqx "prefix", p)] | NONE => []) @
    (case #uri q of SOME u => [mkAttr (qXqx "URI", u)] | NONE => [])

  fun xqxQName (elemLoc : string, q : XmlName.qname) : Xml.node =
    xqxEA (elemLoc, qnameAttrs q, [Xml.Text (#localName q)])

  (* ---- AST -> XQueryX 3.1 XML ---- *)

  fun encLiteral (lit : literal) : Xml.node =
    case lit of
      LitInt iv =>
        let val s = if IntInf.< (iv, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ iv) else IntInf.toString iv
        in xqxE ("integerConstantExpr", [xqxText ("value", s)]) end
    | LitDec d =>
        let val s = XdmDecimal.toString d
            val s' = if CharVector.exists (fn c => c = #".") s then s else s ^ ".0"
        in xqxE ("decimalConstantExpr", [xqxText ("value", s')]) end
    | LitDbl r =>
        let
          val s =
            if Real.isNan r then "NaN"
            else if not (Real.isFinite r) then (if r < 0.0 then "-INF" else "INF")
            else
              let val raw = Real.fmt (StringCvt.SCI NONE) r
              in String.translate (fn #"~" => "-" | c => str c) raw end
        in xqxE ("doubleConstantExpr", [xqxText ("value", s)]) end
    | LitStr s =>
        xqxE ("stringConstantExpr", [xqxText ("value", s)])

  fun encAnnotation ({name, args} : annotation) : Xml.node =
    xqxE ("annotation",
      xqxQName ("annotationName", name) ::
      (if null args then [] else [xqxE ("arguments", List.map encLiteral args)]))

  fun encKindTest (kt : XPathEval.kind_test) : Xml.node =
    case kt of
      XPathEval.AnyKind => xqxE ("anyKindTest", [])
    | XPathEval.TextKind => xqxE ("textTest", [])
    | XPathEval.CommentKind => xqxE ("commentTest", [])
    | XPathEval.NamespaceKind => xqxE ("namespaceTest", [])
    | XPathEval.PIKind NONE => xqxE ("piTest", [])
    | XPathEval.PIKind (SOME t) => xqxE ("piTest", [xqxText ("piTarget", t)])
    | XPathEval.DocumentKind NONE => xqxE ("documentTest", [])
    | XPathEval.DocumentKind (SOME inner) => xqxE ("documentTest", [encKindTest inner])
    | XPathEval.ElementKind {name, typeName, nillable} =>
        xqxE ("elementTest",
          (case name of
             NONE => [xqxE ("elementName", [xqxE ("star", [])])]
           | SOME q => [xqxE ("elementName", [xqxQName ("QName", q)])]) @
          (case typeName of
             NONE => []
           | SOME t => [xqxQName ("typeName", t)]) @
          (if nillable then [xqxE ("nillable", [])] else []))
    | XPathEval.AttributeKind {name, typeName} =>
        xqxE ("attributeTest",
          (case name of
             NONE => [xqxE ("attributeName", [xqxE ("star", [])])]
           | SOME q => [xqxE ("attributeName", [xqxQName ("QName", q)])]) @
          (case typeName of
             NONE => []
           | SOME t => [xqxQName ("typeName", t)]))
    | XPathEval.SchemaElementKind q => xqxQName ("schemaElementTest", q)
    | XPathEval.SchemaAttributeKind q => xqxQName ("schemaAttributeTest", q)

  fun encItemType (it : XPathEval.item_type) : Xml.node =
    case it of
      XPathEval.ItemAny => xqxE ("anyItemType", [])
    | XPathEval.ItemAtomic q => xqxQName ("atomicType", q)
    | XPathEval.ItemKind kt => encKindTest kt
    | XPathEval.ItemFunctionAny => xqxE ("anyFunctionTest", [])
    | XPathEval.ItemFunction {params, ret} =>
        xqxE ("typedFunctionTest",
          [xqxE ("paramTypeList", List.map encSeqType params),
           encSeqType ret])
    | XPathEval.ItemMapAny => xqxE ("anyMapTest", [])
    | XPathEval.ItemMap {key, value} =>
        xqxE ("typedMapTest", [xqxQName ("atomicType", key), encSeqType value])
    | XPathEval.ItemArrayAny => xqxE ("anyArrayTest", [])
    | XPathEval.ItemArray v =>
        xqxE ("typedArrayTest", [encSeqType v])

  and encSeqType ((it, occ) : XPathEval.sequence_type) : Xml.node =
    case occ of
      XPathEval.OccZero => xqxE ("sequenceType", [xqxE ("voidSequenceType", [])])
    | _ =>
        let
          val occNodes =
            case occ of
              XPathEval.OccOne => []
            | XPathEval.OccOpt => [xqxText ("occurrenceIndicator", "?")]
            | XPathEval.OccStar => [xqxText ("occurrenceIndicator", "*")]
            | XPathEval.OccPlus => [xqxText ("occurrenceIndicator", "+")]
            | XPathEval.OccZero => []
        in
          xqxE ("sequenceType", encItemType it :: occNodes)
        end

  fun encTypeDeclOpt NONE = []
    | encTypeDeclOpt (SOME (it, occ)) =
        case occ of
          XPathEval.OccZero => [xqxE ("typeDeclaration", [xqxE ("voidSequenceType", [])])]
        | _ =>
            let
              val occNodes =
                case occ of
                  XPathEval.OccOne => []
                | XPathEval.OccOpt => [xqxText ("occurrenceIndicator", "?")]
                | XPathEval.OccStar => [xqxText ("occurrenceIndicator", "*")]
                | XPathEval.OccPlus => [xqxText ("occurrenceIndicator", "+")]
                | XPathEval.OccZero => []
            in
              [xqxE ("typeDeclaration", encItemType it :: occNodes)]
            end

  fun encNameTest (nt : name_test) : Xml.node =
    case nt of
      WildAny => xqxE ("Wildcard", [xqxE ("star", [])])
    | WildLocal loc => xqxE ("Wildcard", [xqxE ("star", []), xqxText ("NCName", loc)])
    | WildUri NONE => xqxE ("Wildcard", [xqxText ("uri", ""), xqxE ("star", [])])
    | WildUri (SOME u) => xqxE ("Wildcard", [xqxText ("uri", u), xqxE ("star", [])])
    | ExactQName q => xqxQName ("nameTest", q)

  fun encNodeTest (NameTest nt) = encNameTest nt
    | encNodeTest (KindTest kt) = encKindTest kt

  fun binOpTag (oper : bin_op) : string =
    case oper of
      OpOr => "orOp" | OpAnd => "andOp"
    | OpValEq => "eqOp" | OpValNe => "neOp" | OpValLt => "ltOp"
    | OpValLe => "leOp" | OpValGt => "gtOp" | OpValGe => "geOp"
    | OpGenEq => "equalOp" | OpGenNe => "notEqualOp" | OpGenLt => "lessThanOp"
    | OpGenLe => "lessThanOrEqualOp" | OpGenGt => "greaterThanOp" | OpGenGe => "greaterThanOrEqualOp"
    | OpNodeIs => "isOp" | OpNodeBefore => "nodeBeforeOp" | OpNodeAfter => "nodeAfterOp"
    | OpConcat => "stringConcatenateOp" | OpRange => "rangeSequenceExpr"
    | OpAdd => "addOp" | OpSub => "subtractOp" | OpMul => "multiplyOp"
    | OpDiv => "divOp" | OpIDiv => "idivOp" | OpMod => "modOp"
    | OpUnion => "unionOp" | OpIntersect => "intersectOp" | OpExcept => "exceptOp"

  fun tagToBinOp (tag : string) : bin_op option =
    case tag of
      "orOp" => SOME OpOr | "andOp" => SOME OpAnd
    | "eqOp" => SOME OpValEq | "neOp" => SOME OpValNe | "ltOp" => SOME OpValLt
    | "leOp" => SOME OpValLe | "gtOp" => SOME OpValGt | "geOp" => SOME OpValGe
    | "equalOp" => SOME OpGenEq | "notEqualOp" => SOME OpGenNe | "lessThanOp" => SOME OpGenLt
    | "lessThanOrEqualOp" => SOME OpGenLe | "greaterThanOp" => SOME OpGenGt | "greaterThanOrEqualOp" => SOME OpGenGe
    | "isOp" => SOME OpNodeIs | "nodeBeforeOp" => SOME OpNodeBefore | "nodeAfterOp" => SOME OpNodeAfter
    | "stringConcatenateOp" => SOME OpConcat | "rangeSequenceExpr" => SOME OpRange
    | "addOp" => SOME OpAdd | "subtractOp" => SOME OpSub | "multiplyOp" => SOME OpMul
    | "divOp" => SOME OpDiv | "idivOp" => SOME OpIDiv | "modOp" => SOME OpMod
    | "unionOp" => SOME OpUnion | "intersectOp" => SOME OpIntersect | "exceptOp" => SOME OpExcept
    | _ => NONE

  fun encLookupKey (k : lookup_key) : Xml.node =
    case k of
      LKNCName s => xqxText ("NCName", s)
    | LKInt iv => encLiteral (LitInt iv)
    | LKExpr e => xqxE ("expr", [encExpr e])
    | LKWild => xqxE ("star", [])

  and encCallArg (ArgPlaceholder) = xqxE ("argumentPlaceholder", [])
    | encCallArg (ArgExpr e) = encExpr e

  and encTypedVar (v : XmlName.qname, vt : XPathEval.sequence_type option) : Xml.node =
    xqxE ("typedVariableBinding", xqxQName ("varName", v) :: encTypeDeclOpt vt)

  and encWindowCond (tag : string, extraAttrs : Xml.attribute list, {curItem, posVar, prevItem, nextItem, whenExpr}) : Xml.node =
    let
      val vars =
        (case curItem of SOME v => [xqxQName ("currentItem", v)] | NONE => []) @
        (case posVar of SOME v => [xqxQName ("positionalVariableBinding", v)] | NONE => []) @
        (case prevItem of SOME v => [xqxQName ("previousItem", v)] | NONE => []) @
        (case nextItem of SOME v => [xqxQName ("nextItem", v)] | NONE => [])
    in
      xqxEA (tag, extraAttrs,
        (if null vars then [] else [xqxE ("windowVars", vars)]) @
        [xqxE ("winWhenExpr", [encExpr whenExpr])])
    end

  and encFlworClause (cl : flwor_clause) : Xml.node =
    case cl of
      ForClause bs =>
        xqxE ("forClause", List.map (fn {var, varType, allowingEmpty, posVar, scoreVar, expr} =>
          xqxE ("forClauseItem",
            [encTypedVar (var, varType)] @
            (if allowingEmpty then [xqxE ("allowingEmpty", [])] else []) @
            (case posVar of SOME p => [xqxQName ("positionalVariableBinding", p)] | NONE => []) @
            (case scoreVar of SOME s => [xqxQName ("scoreVariableBinding", s)] | NONE => []) @
            [xqxE ("forExpr", [encExpr expr])])) bs)
    | LetClause bs =>
        xqxE ("letClause", List.map (fn {var, varType, scoreVar, expr} =>
          xqxE ("letClauseItem",
            (case var of SOME v => [encTypedVar (v, varType)] | NONE => []) @
            (case scoreVar of SOME s => [xqxQName ("scoreVariableBinding", s)] | NONE => []) @
            [xqxE ("letExpr", [encExpr expr])])) bs)
    | WindowClause {tumbling, var, varType, expr, startCond, endCond} =>
        xqxE ("windowClause", [
          xqxE (if tumbling then "tumblingWindowClause" else "slidingWindowClause",
            [encTypedVar (var, varType),
             xqxE ("winSourceExpr", [encExpr expr]),
             encWindowCond ("winStartCondition", [], startCond)] @
            (case endCond of
               NONE => []
             | SOME ec =>
                 [encWindowCond ("winEndCondition",
                   if #only ec then [mkAttr (qXqx "onlyEnd", "true")] else [],
                   {curItem = #curItem ec, posVar = #posVar ec, prevItem = #prevItem ec, nextItem = #nextItem ec, whenExpr = #whenExpr ec})]))
        ])
    | WhereClause e => xqxE ("whereClause", [encExpr e])
    | GroupByClause specs =>
        xqxE ("groupByClause", List.map (fn {var, varType, initExpr, collation} =>
          xqxE ("groupingSpec",
            [xqxQName ("varName", var)] @
            (case initExpr of
               NONE => []
             | SOME ie => [xqxE ("groupVarInitialize", encTypeDeclOpt varType @ [xqxE ("varValue", [encExpr ie])])]) @
            (case collation of SOME c => [xqxText ("collation", c)] | NONE => []))) specs)
    | OrderByClause {stable, specs} =>
        xqxE ("orderByClause",
          (if stable then [xqxE ("stable", [])] else []) @
          List.map (fn {expr, ascending, emptyOrder, collation} =>
            xqxE ("orderBySpec",
              [xqxE ("orderByExpr", [encExpr expr]),
               xqxE ("orderModifier",
                 [xqxText ("orderingKind", if ascending then "ascending" else "descending")] @
                 (case emptyOrder of
                    NONE => []
                  | SOME EmptyGreatest => [xqxText ("emptyOrderingMode", "empty greatest")]
                  | SOME EmptyLeast => [xqxText ("emptyOrderingMode", "empty least")]) @
                 (case collation of SOME c => [xqxText ("collation", c)] | NONE => []))])) specs)
    | CountClause v => xqxE ("countClause", [xqxQName ("varName", v)])

  and encDirElem ({name, nsDecls, attrs, content} : dir_elem) : Xml.node =
    let
      val nsNodes =
        List.map (fn (pOpt, u) =>
          xqxE ("namespaceDeclaration",
            (case pOpt of SOME p => [xqxText ("prefix", p)] | NONE => []) @
            [xqxText ("uri", u)])) nsDecls
      val attrNodes =
        List.map (fn {name = an, parts} =>
          xqxE ("attributeConstructor",
            [xqxQName ("attributeName", an),
             xqxE ("attributeValueExpr",
               List.map (fn DirAttrText s => encLiteral (LitStr s)
                          | DirAttrExpr e => encExpr e) parts)])) attrs
      val allAttrs = nsNodes @ attrNodes
      val contentNodes =
        List.map (fn c =>
          case c of
            DirText s => encLiteral (LitStr s)
          | DirElem ch => encDirElem ch
          | DirComment s => xqxE ("directCommentConstructor", [xqxText ("argExpr", s)])
          | DirPI {target, data} => xqxE ("directPIConstructor", [xqxText ("piTarget", target), xqxText ("piValue", data)])
          | DirCData s => xqxE ("cdataSection", [xqxText ("value", s)])
          | DirEnclosed e => xqxE ("enclosedExpr", [encExpr e])) content
    in
      xqxE ("elementConstructor",
        [xqxQName ("tagName", name)] @
        (if null allAttrs then [] else [xqxE ("attributeList", allAttrs)]) @
        (if null contentNodes then [] else [xqxE ("elementContent", contentNodes)]))
    end

  and encCompCtor (cc : comp_ctor) : Xml.node =
    case cc of
      CompDoc e => xqxE ("computedDocumentConstructor", [xqxE ("argExpr", [encExpr e])])
    | CompElem {name, content} =>
        xqxE ("computedElementConstructor",
          (case name of
             CompNameStatic q => [xqxQName ("tagName", q)]
           | CompNameExpr e => [xqxE ("tagNameExpr", [encExpr e])]) @
          (case content of SOME e => [xqxE ("contentExpr", [encExpr e])] | NONE => []))
    | CompAttr {name, content} =>
        xqxE ("computedAttributeConstructor",
          (case name of
             CompNameStatic q => [xqxQName ("tagName", q)]
           | CompNameExpr e => [xqxE ("tagNameExpr", [encExpr e])]) @
          (case content of SOME e => [xqxE ("valueExpr", [encExpr e])] | NONE => []))
    | CompNs {prefix, uri} =>
        xqxE ("computedNamespaceConstructor",
          [case prefix of
             CompNameStatic q => xqxText ("prefix", #localName q)
           | CompNameExpr e => xqxE ("prefixExpr", [encExpr e]),
           xqxE ("URIExpr", [encExpr uri])])
    | CompText e => xqxE ("computedTextConstructor", [xqxE ("argExpr", [encExpr e])])
    | CompComment e => xqxE ("computedCommentConstructor", [xqxE ("argExpr", [encExpr e])])
    | CompPI {target, content} =>
        xqxE ("computedPIConstructor",
          (case target of
             CompNameStatic q => [xqxText ("piTarget", #localName q)]
           | CompNameExpr e => [xqxE ("piTargetExpr", [encExpr e])]) @
          (case content of SOME e => [xqxE ("piValueExpr", [encExpr e])] | NONE => []))

  and encUpdate (u : update_expr) : Xml.node =
    case u of
      UpdInsert {source, pos, target} =>
        let
          val posNode =
            case pos of
              InsertInto => xqxufE ("insertInto", [])
            | InsertFirst => xqxufE ("insertInto", [xqxufE ("insertAsFirst", [])])
            | InsertLast => xqxufE ("insertInto", [xqxufE ("insertAsLast", [])])
            | InsertBefore => xqxufE ("insertBefore", [])
            | InsertAfter => xqxufE ("insertAfter", [])
        in
          xqxufE ("insertExpr",
            [xqxufE ("sourceExpr", [encExpr source]),
             posNode,
             xqxufE ("targetExpr", [encExpr target])])
        end
    | UpdDelete e => xqxufE ("deleteExpr", [xqxufE ("targetExpr", [encExpr e])])
    | UpdReplaceNode {target, replacement} =>
        xqxufE ("replaceExpr",
          [xqxufE ("targetExpr", [encExpr target]),
           xqxufE ("replacementExpr", [encExpr replacement])])
    | UpdReplaceValue {target, replacement} =>
        xqxufE ("replaceValueExpr",
          [xqxufE ("targetExpr", [encExpr target]),
           xqxufE ("replacementExpr", [encExpr replacement])])
    | UpdRename {target, newName} =>
        xqxufE ("renameExpr",
          [xqxufE ("targetExpr", [encExpr target]),
           xqxufE ("newNameExpr", [encExpr newName])])
    | UpdTransform {copies, modify, ret} =>
        xqxufE ("transformExpr",
          [xqxufE ("transformCopies",
             List.map (fn (v, e) =>
               xqxufE ("transformCopy", [xqxQName ("varName", v), xqxufE ("copySource", [encExpr e])])) copies),
           xqxufE ("modifyExpr", [encExpr modify]),
           xqxufE ("returnExpr", [encExpr ret])])
    | UpdTransformWith {source, modify} =>
        xqxufE ("transformWithExpr",
          [xqxufE ("sourceExpr", [encExpr source]),
           xqxufE ("modifyExpr", [encExpr modify])])

  and encFTRange (r : ft_range) : Xml.node =
    case r of
      FTExactly e => xqxftEA ("ftRange", [mkAttr (qXqxft "kind", "exactly")], [encExpr e])
    | FTAtLeast e => xqxftEA ("ftRange", [mkAttr (qXqxft "kind", "atLeast")], [encExpr e])
    | FTAtMost e => xqxftEA ("ftRange", [mkAttr (qXqxft "kind", "atMost")], [encExpr e])
    | FTFromTo (a, b) => xqxftEA ("ftRange", [mkAttr (qXqxft "kind", "fromTo")], [encExpr a, encExpr b])

  and encFTUnitStr u =
    case u of FTWordsUnit => "words" | FTSentencesUnit => "sentences" | FTParagraphsUnit => "paragraphs"

  and encFTStopSpec sp =
    case sp of
      FTStopDefault => xqxftEA ("stopWords", [mkAttr (qXqxft "kind", "default")], [])
    | FTStopNone => xqxftEA ("stopWords", [mkAttr (qXqxft "kind", "none")], [])
    | FTStopWordsList ws =>
        xqxftEA ("stopWords", [mkAttr (qXqxft "kind", "list")], List.map (fn w => xqxText ("word", w)) ws)
    | FTStopAt u => xqxftEA ("stopWords", [mkAttr (qXqxft "kind", "at"), mkAttr (qXqxft "uri", u)], [])
    | FTStopUnion (b, ws) =>
        xqxftEA ("stopWords", [mkAttr (qXqxft "kind", "union")],
          encFTStopSpec b :: List.map (fn w => xqxText ("word", w)) ws)
    | FTStopExcept (b, ws) =>
        xqxftEA ("stopWords", [mkAttr (qXqxft "kind", "except")],
          encFTStopSpec b :: List.map (fn w => xqxText ("word", w)) ws)

  and encFTMatchOpt opt =
    case opt of
      FTCase c =>
        let val s = case c of FTCaseInsensitive => "insensitive" | FTCaseSensitive => "sensitive"
                            | FTLowercase => "lowercase" | FTUppercase => "uppercase"
        in xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "case"), mkAttr (qXqxft "value", s)], []) end
    | FTDiacritics b =>
        xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "diacritics"), mkAttr (qXqxft "value", if b then "sensitive" else "insensitive")], [])
    | FTStemming b =>
        xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "stemming"), mkAttr (qXqxft "value", if b then "true" else "false")], [])
    | FTWildcards b =>
        xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "wildcards"), mkAttr (qXqxft "value", if b then "true" else "false")], [])
    | FTLanguage l =>
        xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "language"), mkAttr (qXqxft "value", l)], [])
    | FTStopWords sp => xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "stopWords")], [encFTStopSpec sp])
    | FTThesaurus FTThesaurusNone =>
        xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "thesaurus"), mkAttr (qXqxft "value", "none")], [])
    | FTThesaurus FTThesaurusDefault =>
        xqxftEA ("matchOption", [mkAttr (qXqxft "kind", "thesaurus"), mkAttr (qXqxft "value", "default")], [])
    | FTThesaurus (FTThesaurusUri {uri, relationship, levels}) =>
        xqxftEA ("matchOption",
          [mkAttr (qXqxft "kind", "thesaurus"), mkAttr (qXqxft "uri", uri)] @
          (case relationship of SOME r => [mkAttr (qXqxft "relationship", r)] | NONE => []),
          case levels of SOME l => [encFTRange l] | NONE => [])

  and encFTPosFilter f =
    case f of
      FTOrdered => xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "ordered")], [])
    | FTWindow {size, unit} =>
        xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "window"), mkAttr (qXqxft "unit", encFTUnitStr unit)], [encExpr size])
    | FTDistance {range, unit} =>
        xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "distance"), mkAttr (qXqxft "unit", encFTUnitStr unit)], [encFTRange range])
    | FTSameScope u =>
        xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "sameScope"), mkAttr (qXqxft "unit", encFTUnitStr u)], [])
    | FTDiffScope u =>
        xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "diffScope"), mkAttr (qXqxft "unit", encFTUnitStr u)], [])
    | FTAtStart => xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "atStart")], [])
    | FTAtEnd => xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "atEnd")], [])
    | FTEntireContent => xqxftEA ("posFilter", [mkAttr (qXqxft "kind", "entireContent")], [])

  and encFTSelection sel =
    case sel of
      FTOr ss => xqxftE ("ftOr", List.map encFTSelection ss)
    | FTAnd ss => xqxftE ("ftAnd", List.map encFTSelection ss)
    | FTMildNot (a, b) => xqxftE ("ftMildNot", [encFTSelection a, encFTSelection b])
    | FTNot a => xqxftE ("ftUnaryNot", [encFTSelection a])
    | FTPrimary {body, weight, options} =>
        let
          val bNode =
            case body of
              FTGroup inner => xqxftE ("ftGroup", [encFTSelection inner])
            | FTWords {expr, anyAll, times} =>
                let
                  val aaStr =
                    case anyAll of
                      FTAny => "any" | FTAll => "all" | FTAnyWord => "anyWord"
                    | FTAllWords => "allWords" | FTPhrase => "phrase"
                in
                  xqxftEA ("ftWords", [mkAttr (qXqxft "anyAll", aaStr)],
                    encExpr expr :: (case times of SOME r => [encFTRange r] | NONE => []))
                end
        in
          xqxftE ("ftPrimary",
            [bNode] @
            (case weight of SOME w => [xqxftE ("ftWeight", [encExpr w])] | NONE => []) @
            List.map encFTMatchOpt options)
        end
    | FTPosFilter {inner, filters} =>
        xqxftE ("ftPosFilter", encFTSelection inner :: List.map encFTPosFilter filters)

  and encExpr (e : expr) : Xml.node =
    case stripSpan e of
      ELit lit => encLiteral lit
    | EVar q => xqxE ("varRef", [xqxQName ("name", q)])
    | EContextItem => xqxE ("contextItemExpr", [])
    | ESeq es => xqxE ("sequenceExpr", List.map encExpr es)
    | EFlwor {clauses, ret} =>
        xqxE ("flworExpr", List.map encFlworClause clauses @ [xqxE ("returnClause", [encExpr ret])])
    | EQuant {every, bindings, sat} =>
        xqxE ("quantifiedExpr",
          [xqxText ("quantifier", if every then "every" else "some")] @
          List.map (fn (v, vt, ex) =>
            xqxE ("quantifiedExprInClause", [encTypedVar (v, vt), xqxE ("sourceExpr", [encExpr ex])])) bindings @
          [xqxE ("predicateExpr", [encExpr sat])])
    | EIf {cond, thenE, elseE} =>
        xqxE ("ifThenElseExpr",
          [xqxE ("ifClause", [encExpr cond]),
           xqxE ("thenClause", [encExpr thenE]),
           xqxE ("elseClause", [encExpr elseE])])
    | ESwitch {expr, cases, default} =>
        xqxE ("switchExpr",
          [xqxE ("argExpr", [encExpr expr])] @
          List.map (fn (ops, r) =>
            xqxE ("switchExprCaseClause",
              List.map (fn oE => xqxE ("switchCaseExpr", [encExpr oE])) ops @
              [xqxE ("resultExpr", [encExpr r])])) cases @
          [xqxE ("switchExprDefaultClause", [xqxE ("resultExpr", [encExpr default])])])
    | ETypeswitch {expr, cases, default} =>
        xqxE ("typeswitchExpr",
          [xqxE ("argExpr", [encExpr expr])] @
          List.map (fn {var, types, body} =>
            xqxE ("typeswitchExprCaseClause",
              (case var of SOME v => [xqxQName ("variableBinding", v)] | NONE => []) @
              (case types of
                 [t] => [encSeqType t]
               | ts => [xqxE ("sequenceTypeUnion", List.map encSeqType ts)]) @
              [xqxE ("resultExpr", [encExpr body])])) cases @
          [xqxE ("typeswitchExprDefaultClause",
            (case #var default of SOME v => [xqxQName ("variableBinding", v)] | NONE => []) @
            [xqxE ("resultExpr", [encExpr (#body default)])])])
    | ETryCatch {body, catches} =>
        xqxE ("tryCatchExpr",
          [xqxE ("tryClause", [encExpr body])] @
          List.map (fn {codes, body = cb} =>
            xqxE ("catchClause",
              [xqxE ("catchErrorList", List.map encNameTest codes),
               xqxE ("catchExpr", [encExpr cb])])) catches)
    | EValidate {mode, expr} =>
        xqxE ("validateExpr",
          [case mode of
             ValStrict => xqxText ("validationMode", "strict")
           | ValLax => xqxText ("validationMode", "lax")
           | ValType q => xqxQName ("typeName", q),
           xqxE ("argExpr", [encExpr expr])])
    | EOrdered ex => xqxE ("orderedExpr", [xqxE ("argExpr", [encExpr ex])])
    | EUnordered ex => xqxE ("unorderedExpr", [xqxE ("argExpr", [encExpr ex])])
    | EBinOp (OpRange, a, b) =>
        xqxE ("rangeSequenceExpr", [xqxE ("startExpr", [encExpr a]), xqxE ("endExpr", [encExpr b])])
    | EBinOp (oper, a, b) =>
        xqxE (binOpTag oper, [xqxE ("firstOperand", [encExpr a]), xqxE ("secondOperand", [encExpr b])])
    | EUnary (UPlus, a) => xqxE ("unaryPlusOp", [xqxE ("operand", [encExpr a])])
    | EUnary (UMinus, a) => xqxE ("unaryMinusOp", [xqxE ("operand", [encExpr a])])
    | ESimpleMap (a, b) => xqxE ("simpleMapExpr", [xqxE ("pathExpr", [encExpr a]), xqxE ("pathExpr", [encExpr b])])
    | ERoot => xqxE ("rootExpr", [])
    | EPath steps =>
        xqxE ("pathExpr", List.map (fn s =>
          case stripSpan s of
            ERoot => xqxE ("rootExpr", [])
          | EStep _ => encExpr s
          | _ => xqxE ("stepExpr", [xqxE ("filterExpr", [encExpr s])])) steps)
    | EStep {axis, test, preds} =>
        xqxE ("stepExpr",
          [xqxText ("xpathAxis", axisName axis),
           encNodeTest test] @
          (if null preds then [] else [xqxE ("predicates", List.map encExpr preds)]))
    | EPostfix (base, ops) =>
        let
          fun applyOp (opk, curNode) =
            case opk of
              PPred p =>
                xqxE ("stepExpr", [xqxE ("filterExpr", [curNode]), xqxE ("predicates", [encExpr p])])
            | PCall args =>
                xqxE ("dynamicFunctionInvocationExpr",
                  [xqxE ("functionItem", [curNode])] @
                  (if null args then [] else [xqxE ("arguments", List.map encCallArg args)]))
            | PLookup k =>
                xqxE ("postfixLookup", [xqxE ("argExpr", [curNode]), xqxE ("lookup", [encLookupKey k])])
        in
          List.foldl applyOp (encExpr base) ops
        end
    | EUnaryLookup k => xqxE ("unaryLookup", [encLookupKey k])
    | EArrow {base, target, args} =>
        xqxE ("arrowExpr",
          [xqxE ("argExpr", [encExpr base]),
           xqxE ("arrowFunctionSpecifier",
             [case target of
                ArrowQName q => xqxQName ("EQName", q)
              | ArrowVar q => xqxE ("varRef", [xqxQName ("name", q)])
              | ArrowExpr ex => encExpr ex]),
           xqxE ("arguments", List.map encCallArg args)])
    | ECall {name, args} =>
        xqxE ("functionCallExpr",
          [xqxQName ("functionName", name)] @
          (if null args then [] else [xqxE ("arguments", List.map encCallArg args)]))
    | ENamedFuncRef {name, arity} =>
        xqxE ("namedFunctionRef",
          [xqxQName ("functionName", name),
           encLiteral (LitInt (IntInf.fromInt arity))])
    | EInlineFunc {annotations, params, retType, body} =>
        xqxE ("inlineFunctionExpr",
          List.map encAnnotation annotations @
          [xqxE ("paramList", List.map (fn (v, vt) =>
             xqxE ("param", xqxQName ("varName", v) :: encTypeDeclOpt vt)) params)] @
          encTypeDeclOpt retType @
          [xqxE ("functionBody", [encExpr body])])
    | EMapCtor pairs =>
        xqxE ("mapConstructor", List.map (fn (k, v) =>
          xqxE ("mapConstructorEntry",
            [xqxE ("mapKeyExpr", [encExpr k]),
             xqxE ("mapValueExpr", [encExpr v])])) pairs)
    | EArraySquare es =>
        xqxE ("arrayConstructor", [xqxE ("squareArray", List.map encExpr es)])
    | EArrayCurly ex =>
        xqxE ("arrayConstructor", [xqxE ("curlyArray", [encExpr ex])])
    | EInstanceOf (ex, st) =>
        xqxE ("instanceOfExpr", [xqxE ("argExpr", [encExpr ex]), encSeqType st])
    | ETreatAs (ex, st) =>
        xqxE ("treatExpr", [xqxE ("argExpr", [encExpr ex]), encSeqType st])
    | ECastableAs (ex, tn, opt) =>
        xqxE ("castableExpr",
          [xqxE ("argExpr", [encExpr ex]),
           xqxE ("singleType", xqxQName ("atomicType", tn) :: (if opt then [xqxE ("optional", [])] else []))])
    | ECastAs (ex, tn, opt) =>
        xqxE ("castExpr",
          [xqxE ("argExpr", [encExpr ex]),
           xqxE ("singleType", xqxQName ("atomicType", tn) :: (if opt then [xqxE ("optional", [])] else []))])
    | EDirElem de => encDirElem de
    | EDirComment s => xqxE ("directCommentConstructor", [xqxText ("argExpr", s)])
    | EDirPI {target, data} =>
        xqxE ("directPIConstructor", [xqxText ("piTarget", target), xqxText ("piValue", data)])
    | ECompCtor cc => encCompCtor cc
    | EStringCtor parts =>
        xqxE ("stringConstructor", List.map (fn p =>
          case p of
            StrCtorChars s => xqxText ("stringConstructorChars", s)
          | StrCtorInterp NONE => xqxE ("stringConstructorInterpolation", [])
          | StrCtorInterp (SOME ex) => xqxE ("stringConstructorInterpolation", [encExpr ex])) parts)
    | EUpdate upd => encUpdate upd
    | EFTContains {source, selection, ignore} =>
        xqxftE ("ftContainsExpr",
          [xqxftE ("ftRangeExpr", [encExpr source]),
           xqxftE ("ftSelection", [encFTSelection selection])] @
          (case ignore of SOME ig => [xqxftE ("ftIgnoreOption", [encExpr ig])] | NONE => []))
    | ESpanned (inner, _) => encExpr inner

  fun encPrologDecl (d : prolog_decl) : Xml.node =
    case d of
      DeclDefaultElementNs u =>
        xqxE ("defaultNamespaceDecl", [xqxText ("defaultNamespaceCategory", "element"), xqxText ("uri", u)])
    | DeclDefaultFunctionNs u =>
        xqxE ("defaultNamespaceDecl", [xqxText ("defaultNamespaceCategory", "function"), xqxText ("uri", u)])
    | DeclNamespace (p, u) =>
        xqxE ("namespaceDecl", [xqxText ("prefix", p), xqxText ("uri", u)])
    | DeclBoundarySpace BoundaryPreserve => xqxText ("boundarySpaceDecl", "preserve")
    | DeclBoundarySpace BoundaryStrip => xqxText ("boundarySpaceDecl", "strip")
    | DeclDefaultCollation u => xqxText ("defaultCollationDecl", u)
    | DeclBaseUri u => xqxText ("baseUriDecl", u)
    | DeclConstruction ConstPreserve => xqxText ("constructionDecl", "preserve")
    | DeclConstruction ConstStrip => xqxText ("constructionDecl", "strip")
    | DeclOrdering ModeOrdered => xqxText ("orderingModeDecl", "ordered")
    | DeclOrdering ModeUnordered => xqxText ("orderingModeDecl", "unordered")
    | DeclEmptyOrder EmptyGreatest => xqxText ("emptyOrderingDecl", "empty greatest")
    | DeclEmptyOrder EmptyLeast => xqxText ("emptyOrderingDecl", "empty least")
    | DeclCopyNamespaces {preserve, inherit} =>
        xqxE ("copyNamespacesDecl",
          [xqxText ("preserveMode", if preserve then "preserve" else "no-preserve"),
           xqxText ("inheritMode", if inherit then "inherit" else "no-inherit")])
    | DeclDecimalFormat {name, props} =>
        xqxE ("decimalFormatDecl",
          (case name of SOME q => [xqxQName ("decimalFormatName", q)] | NONE => []) @
          List.map (fn (k, v) =>
            xqxE ("decimalFormatParam",
              [xqxText ("decimalFormatParamName", k), xqxText ("decimalFormatParamValue", v)])) props)
    | DeclImportSchema {prefix, defaultElem, targetNs, locations} =>
        xqxE ("schemaImport",
          (case prefix of SOME p => [xqxText ("namespacePrefix", p)] | NONE => []) @
          (if defaultElem then [xqxE ("defaultElementNamespace", [])] else []) @
          [xqxText ("targetNamespace", targetNs)] @
          List.map (fn l => xqxText ("targetLocation", l)) locations)
    | DeclImportModule {prefix, targetNs, locations} =>
        xqxE ("moduleImport",
          (case prefix of SOME p => [xqxText ("namespacePrefix", p)] | NONE => []) @
          [xqxText ("targetNamespace", targetNs)] @
          List.map (fn l => xqxText ("targetLocation", l)) locations)
    | DeclContextItem {itemType, value, external} =>
        xqxE ("contextItemDecl",
          (case itemType of SOME it => [xqxE ("contextItemType", [encItemType it])] | NONE => []) @
          (if external then
             [xqxE ("external", case value of SOME e => [xqxE ("varValue", [encExpr e])] | NONE => [])]
           else
             case value of SOME e => [xqxE ("varValue", [encExpr e])] | NONE => []))
    | DeclOption {name, value} =>
        xqxE ("optionDecl", [xqxQName ("optionName", name), xqxText ("optionContents", value)])
    | DeclVar {annotations, name, varType, value, external} =>
        xqxE ("varDecl",
          List.map encAnnotation annotations @
          [xqxQName ("varName", name)] @
          encTypeDeclOpt varType @
          (if external then
             [xqxE ("external", case value of SOME e => [xqxE ("varValue", [encExpr e])] | NONE => [])]
           else
             case value of SOME e => [xqxE ("varValue", [encExpr e])] | NONE => []))
    | DeclFunc {annotations, name, params, retType, body, external} =>
        xqxE ("functionDecl",
          List.map encAnnotation annotations @
          [xqxQName ("functionName", name),
           xqxE ("paramList", List.map (fn (v, vt) =>
             xqxE ("param", xqxQName ("varName", v) :: encTypeDeclOpt vt)) params)] @
          encTypeDeclOpt retType @
          (if external then [xqxE ("externalDefinition", [])]
           else [xqxE ("functionBody", [encExpr (case body of SOME b => b | NONE => ESeq [])])]))

  fun toXQueryX ({version, kind} : query_module) : Xml.document =
    let
      val verNodes =
        case version of
          NONE => []
        | SOME {version = vOpt, encoding = eOpt} =>
            [xqxE ("versionDecl",
              (case vOpt of SOME v => [xqxText ("version", v)] | NONE => []) @
              (case eOpt of SOME e => [xqxText ("encoding", e)] | NONE => []))]
      val bodyNode =
        case kind of
          MainModule {prolog, body} =>
            xqxE ("mainModule",
              (if null prolog then [] else [xqxE ("prolog", List.map encPrologDecl prolog)]) @
              [xqxE ("queryBody", [encExpr body])])
        | LibraryModule {prefix, targetNs, prolog} =>
            xqxE ("libraryModule",
              [xqxE ("moduleDecl", [xqxText ("prefix", prefix), xqxText ("uri", targetNs)])] @
              (if null prolog then [] else [xqxE ("prolog", List.map encPrologDecl prolog)]))
      val rootEl : Xml.element =
        mkElemWith (qXqx "module",
          [{prefix = SOME "xqx", uri = xqxNs},
           {prefix = SOME "xqxuf", uri = xqxufNs},
           {prefix = SOME "xqxft", uri = xqxftNs}],
          [],
          verNodes @ [bodyNode])
    in
      {version = XmlName.V1_0,
       encoding = SOME "UTF-8",
       standalone = NONE,
       baseUri = NONE,
       prolog = [],
       doctype = NONE,
       root = rootEl,
       epilog = []}
    end

  (* ---- XQueryX 3.1 XML -> AST ---- *)

  val elemChildren = Xml.childElements

  fun textContent (el : Xml.element) : string =
    String.concat (List.mapPartial (fn Xml.Text s => SOME s | _ => NONE) (#children el))

  fun findChild (el : Xml.element, loc : string) : Xml.element option =
    List.find (fn ch => #localName (#name ch) = loc) (elemChildren el)

  fun reqChild (el : Xml.element, loc : string) : Xml.element =
    case findChild (el, loc) of
      SOME ch => ch
    | NONE => fail ("XPST0003", "Missing required XQueryX child <" ^ loc ^ "> inside <" ^ #localName (#name el) ^ ">", NONE)

  fun findChildren (el : Xml.element, loc : string) : Xml.element list =
    List.filter (fn ch => #localName (#name ch) = loc) (elemChildren el)

  fun attrVal (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun singleChild (el : Xml.element, ctx : string) : Xml.element =
    case elemChildren el of
      [ch] => ch
    | _ => fail ("XPST0003", "XQueryX element <" ^ #localName (#name el) ^ "> expected 1 child in " ^ ctx, NONE)

  fun fromXQueryX (extraNs : (string * string) list, doc : Xml.document) : query_module =
    let
      val nsEnv = ref (XQueryParser.makeInitialNsEnv {
        enableUpdate = true, enableFullText = true,
        extraNamespaces = extraNs, defaultElementNs = NONE, defaultFunctionNs = NONE
      })
      val decDepth = ref 0
      val maxDecDepth = 256

      fun withDecDepth (f : unit -> 'a) : 'a =
        let val d = !decDepth + 1
        in
          if d > maxDecDepth then
            fail ("XPST0003", "XQueryX nesting exceeds maximum depth (" ^ Int.toString maxDecDepth ^ ")", NONE)
          else
            (decDepth := d;
             let val r = f () handle ex => (decDepth := d - 1; raise ex)
             in decDepth := d - 1; r end)
        end

      fun reqOpt (SOME e) = e
        | reqOpt NONE = fail ("XPST0003", "Missing required XQueryX child element", NONE)

      fun checkDupParams (params : (XmlName.qname * XPathEval.sequence_type option) list) : unit =
        let
          fun chk [] = ()
            | chk ((p, _) :: rest) =
                if List.exists (fn (q, _) => XmlName.equalExpanded (p, q)) rest then
                  fail ("XQST0039", "Duplicate parameter '$" ^ XmlName.qualifiedName p ^ "' in XQueryX", NONE)
                else chk rest
        in chk params end

      fun checkXqxNsDecl (prefOpt : string option, u : string) : unit =
        case prefOpt of
          NONE =>
            if u = xmlNs orelse u = XmlName.xmlnsNamespace then
              fail ("XQST0070", "Cannot bind default namespace to reserved URI '" ^ u ^ "'", NONE)
            else ()
        | SOME p =>
            if p = "xmlns" orelse (p = "xml" andalso u <> xmlNs) orelse (p <> "xml" andalso u = xmlNs) orelse u = XmlName.xmlnsNamespace then
              fail ("XQST0070", "Invalid reserved namespace declaration '" ^ p ^ "' = '" ^ u ^ "'", NONE)
            else ()

      fun decQName (defUri : string option) (el : Xml.element) : XmlName.qname =
        let
          val loc = textContent el
          val prefOpt = attrVal (el, "prefix")
          val uriAttr = attrVal (el, "URI")
          val uriOpt =
            case uriAttr of
              SOME "" => NONE
            | SOME u => SOME u
            | NONE =>
                (case prefOpt of
                   SOME p =>
                     (case XQueryParser.lookupNs (!nsEnv, p) of
                        SOME "" => fail ("XPST0081", "Unbound prefix '" ^ p ^ "' in XQueryX", NONE)
                      | SOME u => SOME u
                      | NONE => fail ("XPST0081", "Unbound prefix '" ^ p ^ "' in XQueryX", NONE))
                 | NONE => defUri)
        in
          {uri = uriOpt, localName = loc, prefix = prefOpt}
        end

      fun decElemQ el = decQName (#defaultElem (!nsEnv)) el
      fun decAttrQ el = decQName NONE el
      fun decVarQ el = decQName NONE el
      fun decFuncQ el = decQName (SOME (#defaultFunc (!nsEnv))) el
      fun decAnnQ el = decQName (SOME fnNs) el

      fun decLiteral (el : Xml.element) : literal =
        let
          val loc = #localName (#name el)
          val vStr = case findChild (el, "value") of SOME v => textContent v | NONE => textContent el
        in
          case loc of
            "integerConstantExpr" =>
              let val s = if size vStr > 0 andalso String.sub (vStr, 0) = #"-" then "~" ^ String.extract (vStr, 1, NONE) else vStr
              in
                case IntInf.fromString s of
                  SOME iv => LitInt iv
                | NONE => fail ("XPST0003", "Invalid XQueryX integer '" ^ vStr ^ "'", NONE)
              end
          | "decimalConstantExpr" =>
              (case XdmDecimal.fromString vStr of
                 SOME d => LitDec d
               | NONE => fail ("XPST0003", "Invalid XQueryX decimal '" ^ vStr ^ "'", NONE))
          | "doubleConstantExpr" =>
              if vStr = "NaN" then LitDbl (0.0 / 0.0)
              else if vStr = "INF" orelse vStr = "+INF" then LitDbl Real.posInf
              else if vStr = "-INF" then LitDbl Real.negInf
              else
                let val s = String.translate (fn #"-" => "~" | c => str c) vStr
                in
                  case Real.fromString s of
                    SOME r => LitDbl r
                  | NONE => fail ("XPST0003", "Invalid XQueryX double '" ^ vStr ^ "'", NONE)
                end
          | "stringConstantExpr" => LitStr vStr
          | _ => fail ("XPST0003", "Unknown XQueryX literal <" ^ loc ^ ">", NONE)
        end

      fun decAnnotation (el : Xml.element) : annotation =
        let
          val nmEl = reqOpt (findChild (el, "annotationName"))
          val args =
            case findChild (el, "arguments") of
              NONE => []
            | SOME aEl => List.map decLiteral (elemChildren aEl)
        in
          {name = decAnnQ nmEl, args = args}
        end

      fun decKindTest (el : Xml.element) : XPathEval.kind_test =
        case #localName (#name el) of
          "anyKindTest" => XPathEval.AnyKind
        | "textTest" => XPathEval.TextKind
        | "commentTest" => XPathEval.CommentKind
        | "namespaceTest" => XPathEval.NamespaceKind
        | "piTest" => XPathEval.PIKind (Option.map textContent (findChild (el, "piTarget")))
        | "documentTest" =>
            (case elemChildren el of
               [] => XPathEval.DocumentKind NONE
             | [ch] => XPathEval.DocumentKind (SOME (decKindTest ch))
             | _ => fail ("XPST0003", "Invalid documentTest in XQueryX", NONE))
        | "elementTest" =>
            let
              val nameOpt =
                case findChild (el, "elementName") of
                  NONE => NONE
                | SOME en =>
                    (case findChild (en, "QName") of
                       SOME q => SOME (decElemQ q)
                     | NONE => NONE)
              val tyOpt = Option.map decElemQ (findChild (el, "typeName"))
              val nillable = Option.isSome (findChild (el, "nillable"))
            in
              XPathEval.ElementKind {name = nameOpt, typeName = tyOpt, nillable = nillable}
            end
        | "attributeTest" =>
            let
              val nameOpt =
                case findChild (el, "attributeName") of
                  NONE => NONE
                | SOME an =>
                    (case findChild (an, "QName") of
                       SOME q => SOME (decAttrQ q)
                     | NONE => NONE)
              val tyOpt = Option.map decElemQ (findChild (el, "typeName"))
            in
              XPathEval.AttributeKind {name = nameOpt, typeName = tyOpt}
            end
        | "schemaElementTest" => XPathEval.SchemaElementKind (decElemQ el)
        | "schemaAttributeTest" => XPathEval.SchemaAttributeKind (decAttrQ el)
        | other => fail ("XPST0003", "Unknown XQueryX kind test <" ^ other ^ ">", NONE)

      fun decItemType (el : Xml.element) : XPathEval.item_type =
        withDecDepth (fn () =>
        case #localName (#name el) of
          "anyItemType" => XPathEval.ItemAny
        | "atomicType" => XPathEval.ItemAtomic (decElemQ el)
        | "anyFunctionTest" => XPathEval.ItemFunctionAny
        | "typedFunctionTest" =>
            let
              val params =
                case findChild (el, "paramTypeList") of
                  NONE => []
                | SOME pl => List.map decSeqType (elemChildren pl)
              val retEl =
                case findChild (el, "sequenceType") of
                  SOME r => r
                | NONE => fail ("XPST0003", "Missing return type in typedFunctionTest", NONE)
            in
              XPathEval.ItemFunction {params = params, ret = decSeqType retEl}
            end
        | "anyMapTest" => XPathEval.ItemMapAny
        | "typedMapTest" =>
            let
              val kEl = reqChild (el, "atomicType")
              val vEl = reqChild (el, "sequenceType")
            in
              XPathEval.ItemMap {key = decElemQ kEl, value = decSeqType vEl}
            end
        | "anyArrayTest" => XPathEval.ItemArrayAny
        | "typedArrayTest" =>
            let val vEl = reqChild (el, "sequenceType")
            in XPathEval.ItemArray (decSeqType vEl) end
        | _ => XPathEval.ItemKind (decKindTest el))

      and decSeqType (el : Xml.element) : XPathEval.sequence_type =
        case findChild (el, "voidSequenceType") of
          SOME _ => (XPathEval.ItemAny, XPathEval.OccZero)
        | NONE =>
            let
              val kids = elemChildren el
              val (itEl, occ) =
                case kids of
                  [it] => (it, XPathEval.OccOne)
                | [it, occEl] =>
                    let
                      val occVal =
                        case textContent occEl of
                          "?" => XPathEval.OccOpt
                        | "*" => XPathEval.OccStar
                        | "+" => XPathEval.OccPlus
                        | _ => XPathEval.OccOne
                    in (it, occVal) end
                | _ => fail ("XPST0003", "Malformed sequenceType/typeDeclaration in XQueryX", NONE)
            in
              (decItemType itEl, occ)
            end

      fun decNameTest (el : Xml.element) : name_test =
        case #localName (#name el) of
          "nameTest" => ExactQName (decElemQ el)
        | "Wildcard" =>
            (case (findChild (el, "star"), findChild (el, "NCName"), findChild (el, "uri")) of
               (SOME _, SOME nc, NONE) => WildLocal (textContent nc)
             | (SOME _, NONE, SOME u) =>
                 let val us = textContent u
                 in WildUri (if us = "" then NONE else SOME us) end
             | (NONE, SOME nc, NONE) =>
                 let val p = textContent nc
                 in
                   case XQueryParser.lookupNs (!nsEnv, p) of
                     SOME u => WildUri (if u = "" then NONE else SOME u)
                   | NONE => fail ("XPST0081", "Unbound prefix '" ^ p ^ "' in XQueryX Wildcard", NONE)
                 end
             | _ => WildAny)
        | other => fail ("XPST0003", "Unknown XQueryX nameTest <" ^ other ^ ">", NONE)

      fun decNodeTest (el : Xml.element) : node_test =
        case #localName (#name el) of
          "nameTest" => NameTest (decNameTest el)
        | "Wildcard" => NameTest (decNameTest el)
        | _ => KindTest (decKindTest el)

      fun decLookupKey (el : Xml.element) : lookup_key =
        case #localName (#name el) of
          "NCName" => LKNCName (textContent el)
        | "integerConstantExpr" =>
            (case decLiteral el of LitInt iv => LKInt iv | _ => LKInt (IntInf.fromInt 0))
        | "expr" => LKExpr (decExpr (singleChild (el, "lookup")))
        | "star" => LKWild
        | _ => LKExpr (decExpr el)

      and decCallArg (el : Xml.element) : call_arg =
        if #localName (#name el) = "argumentPlaceholder" then ArgPlaceholder
        else ArgExpr (decExpr el)

      and decTypedVar (el : Xml.element) : XmlName.qname * XPathEval.sequence_type option =
        let
          val v = decVarQ (reqOpt (findChild (el, "varName")))
          val vt = Option.map decSeqType (findChild (el, "typeDeclaration"))
        in (v, vt) end

      and decWindowCond (el : Xml.element) =
        let
          val wvOpt = findChild (el, "windowVars")
          fun getOpt tag =
            case wvOpt of
              NONE => NONE
            | SOME wv => Option.map decVarQ (findChild (wv, tag))
          val whenE = decExpr (singleChild (reqOpt (findChild (el, "winWhenExpr")), "winWhenExpr"))
        in
          {curItem = getOpt "currentItem",
           posVar = getOpt "positionalVariableBinding",
           prevItem = getOpt "previousItem",
           nextItem = getOpt "nextItem",
           whenExpr = whenE}
        end

      and decFlworClause (el : Xml.element) : flwor_clause =
        case #localName (#name el) of
          "forClause" =>
            ForClause (List.map (fn itemEl =>
              let
                val (v, vt) = decTypedVar (reqOpt (findChild (itemEl, "typedVariableBinding")))
                val ae = Option.isSome (findChild (itemEl, "allowingEmpty"))
                val pv = Option.map decVarQ (findChild (itemEl, "positionalVariableBinding"))
                val sv = Option.map decVarQ (findChild (itemEl, "scoreVariableBinding"))
                val ex = decExpr (singleChild (reqOpt (findChild (itemEl, "forExpr")), "forExpr"))
              in
                {var = v, varType = vt, allowingEmpty = ae, posVar = pv, scoreVar = sv, expr = ex}
              end) (findChildren (el, "forClauseItem")))
        | "letClause" =>
            LetClause (List.map (fn itemEl =>
              let
                val (vOpt, vtOpt) =
                  case findChild (itemEl, "typedVariableBinding") of
                    SOME tv => let val (v, vt) = decTypedVar tv in (SOME v, vt) end
                  | NONE => (NONE, NONE)
                val sv = Option.map decVarQ (findChild (itemEl, "scoreVariableBinding"))
                val ex = decExpr (singleChild (reqOpt (findChild (itemEl, "letExpr")), "letExpr"))
              in
                {var = vOpt, varType = vtOpt, scoreVar = sv, expr = ex}
              end) (findChildren (el, "letClauseItem")))
        | "windowClause" =>
            let
              val inner = singleChild (el, "windowClause")
              val tumbling = #localName (#name inner) = "tumblingWindowClause"
              val (v, vt) = decTypedVar (reqOpt (findChild (inner, "typedVariableBinding")))
              val srcE = decExpr (singleChild (reqOpt (findChild (inner, "winSourceExpr")), "winSourceExpr"))
              val sc = decWindowCond (reqOpt (findChild (inner, "winStartCondition")))
              val ec =
                case findChild (inner, "winEndCondition") of
                  NONE => NONE
                | SOME eEl =>
                    let
                      val onlyB = attrVal (eEl, "onlyEnd") = SOME "true"
                      val c = decWindowCond eEl
                    in
                      SOME {only = onlyB, curItem = #curItem c, posVar = #posVar c,
                            prevItem = #prevItem c, nextItem = #nextItem c, whenExpr = #whenExpr c}
                    end
            in
              WindowClause {tumbling = tumbling, var = v, varType = vt, expr = srcE, startCond = sc, endCond = ec}
            end
        | "whereClause" => WhereClause (decExpr (singleChild (el, "whereClause")))
        | "groupByClause" =>
            GroupByClause (List.map (fn spEl =>
              let
                val v = decVarQ (reqOpt (findChild (spEl, "varName")))
                val (vt, initE) =
                  case findChild (spEl, "groupVarInitialize") of
                    NONE => (NONE, NONE)
                  | SOME gvi =>
                      (Option.map decSeqType (findChild (gvi, "typeDeclaration")),
                       Option.map (fn vv => decExpr (singleChild (vv, "varValue"))) (findChild (gvi, "varValue")))
                val colOpt = Option.map textContent (findChild (spEl, "collation"))
              in
                {var = v, varType = vt, initExpr = initE, collation = colOpt}
              end) (findChildren (el, "groupingSpec")))
        | "orderByClause" =>
            let
              val stable = Option.isSome (findChild (el, "stable"))
              val specs =
                List.map (fn spEl =>
                  let
                    val ex = decExpr (singleChild (reqOpt (findChild (spEl, "orderByExpr")), "orderByExpr"))
                    val (asc, emp, colOpt) =
                      case findChild (spEl, "orderModifier") of
                        NONE => (true, NONE, NONE)
                      | SOME mEl =>
                          (case findChild (mEl, "orderingKind") of SOME k => textContent k <> "descending" | NONE => true,
                           case findChild (mEl, "emptyOrderingMode") of
                             SOME e => if textContent e = "empty greatest" then SOME EmptyGreatest else SOME EmptyLeast
                           | NONE => NONE,
                           Option.map textContent (findChild (mEl, "collation")))
                  in
                    {expr = ex, ascending = asc, emptyOrder = emp, collation = colOpt}
                  end) (findChildren (el, "orderBySpec"))
            in
              OrderByClause {stable = stable, specs = specs}
            end
        | "countClause" => CountClause (decVarQ (reqOpt (findChild (el, "varName"))))
        | other => fail ("XPST0003", "Unknown XQueryX FLWOR clause <" ^ other ^ ">", NONE)

      and decDirElem (el : Xml.element) : dir_elem =
        withDecDepth (fn () =>
        let
          val savedNs = !nsEnv
          val attrListKids =
            case findChild (el, "attributeList") of
              NONE => []
            | SOME al => elemChildren al
          val nsDecls =
            List.mapPartial (fn ch =>
              if #localName (#name ch) = "namespaceDeclaration" then
                let
                  val pOpt = Option.map textContent (findChild (ch, "prefix"))
                  val u = case findChild (ch, "uri") of SOME ue => textContent ue | NONE => ""
                  val () = checkXqxNsDecl (pOpt, u)
                in SOME (pOpt, u) end
              else NONE) attrListKids
          val () =
            let
              fun chkNs [] = ()
                | chkNs ((p, _) :: rest) =
                    if List.exists (fn (q, _) => p = q) rest then
                      fail ("XQST0071", "Duplicate namespace declaration on XQueryX elementConstructor", NONE)
                    else chkNs rest
            in chkNs nsDecls end
          val () =
            List.app (fn (pOpt, u) =>
              case pOpt of
                NONE => nsEnv := XQueryParser.setDefaultElemNs (!nsEnv, if u = "" then NONE else SOME u)
              | SOME p => nsEnv := XQueryParser.bindNs (!nsEnv, p, u)) nsDecls
          val res =
            let
              val tagName = decElemQ (reqChild (el, "tagName"))
              val attrs =
                List.mapPartial (fn ch =>
                  if #localName (#name ch) = "attributeConstructor" then
                    let
                      val an = decAttrQ (reqChild (ch, "attributeName"))
                      val parts =
                        case findChild (ch, "attributeValue") of
                          SOME av => [DirAttrText (textContent av)]
                        | NONE =>
                            (case findChild (ch, "attributeValueExpr") of
                               NONE => []
                             | SOME ave =>
                                 List.map (fn p =>
                                   if #localName (#name p) = "stringConstantExpr" then
                                     (case decLiteral p of LitStr s => DirAttrText s | _ => DirAttrExpr (decExpr p))
                                   else DirAttrExpr (decExpr p)) (elemChildren ave))
                    in SOME {name = an, parts = parts} end
                  else NONE) attrListKids
              val () =
                let
                  fun chkA [] = ()
                    | chkA (a :: rest) =
                        if List.exists (fn b => XmlName.equalExpanded (#name a, #name b)) rest then
                          fail ("XQST0040", "Duplicate attribute '" ^ XmlName.qualifiedName (#name a) ^ "' in XQueryX", NONE)
                        else chkA rest
                in chkA attrs end
              val content =
                case findChild (el, "elementContent") of
                  NONE => []
                | SOME ec =>
                    List.map (fn ch =>
                      case #localName (#name ch) of
                        "stringConstantExpr" =>
                          (case decLiteral ch of LitStr s => DirText s | _ => DirEnclosed (decExpr ch))
                      | "elementConstructor" => DirElem (decDirElem ch)
                      | "directCommentConstructor" =>
                          DirComment (case findChild (ch, "argExpr") of SOME a => textContent a | NONE => "")
                      | "directPIConstructor" =>
                          DirPI {target = case findChild (ch, "piTarget") of SOME t => textContent t | NONE => "",
                                 data = case findChild (ch, "piValue") of SOME d => textContent d | NONE => ""}
                      | "cdataSection" =>
                          DirCData (case findChild (ch, "value") of SOME v => textContent v | NONE => "")
                      | "enclosedExpr" => DirEnclosed (decExpr (singleChild (ch, "enclosedExpr")))
                      | _ => DirEnclosed (decExpr ch)) (elemChildren ec)
            in
              {name = tagName, nsDecls = nsDecls, attrs = attrs, content = content}
            end
            handle ex => (nsEnv := savedNs; raise ex)
          val () = nsEnv := savedNs
        in
          res
        end)

      and decFTRange (el : Xml.element) : ft_range =
        let
          val k = Option.getOpt (attrVal (el, "kind"), "exactly")
          val kids = elemChildren el
        in
          case (k, kids) of
            ("exactly", [a]) => FTExactly (decExpr a)
          | ("atLeast", [a]) => FTAtLeast (decExpr a)
          | ("atMost", [a]) => FTAtMost (decExpr a)
          | ("fromTo", [a, b]) => FTFromTo (decExpr a, decExpr b)
          | _ => fail ("XPST0003", "Malformed XQueryX ftRange", NONE)
        end

      and decFTUnit (s : string) : ft_unit =
        case s of
          "sentences" => FTSentencesUnit
        | "paragraphs" => FTParagraphsUnit
        | _ => FTWordsUnit

      and decFTStopSpec (el : Xml.element) : ft_stop_spec =
        let
          val k = Option.getOpt (attrVal (el, "kind"), "default")
          val kids = elemChildren el
        in
          case k of
            "default" => FTStopDefault
          | "none" => FTStopNone
          | "list" => FTStopWordsList (List.map textContent kids)
          | "at" => FTStopAt (Option.getOpt (attrVal (el, "uri"), ""))
          | "union" =>
              (case kids of
                 b :: ws => FTStopUnion (decFTStopSpec b, List.map textContent ws)
               | _ => FTStopDefault)
          | "except" =>
              (case kids of
                 b :: ws => FTStopExcept (decFTStopSpec b, List.map textContent ws)
               | _ => FTStopDefault)
          | _ => FTStopDefault
        end

      and decFTMatchOpt (el : Xml.element) : ft_match_opt =
        let
          val k = Option.getOpt (attrVal (el, "kind"), "")
          val v = Option.getOpt (attrVal (el, "value"), "")
        in
          case k of
            "case" =>
              FTCase (case v of "sensitive" => FTCaseSensitive | "lowercase" => FTLowercase
                              | "uppercase" => FTUppercase | _ => FTCaseInsensitive)
          | "diacritics" => FTDiacritics (v = "sensitive")
          | "stemming" => FTStemming (v = "true")
          | "wildcards" => FTWildcards (v = "true")
          | "language" => FTLanguage v
          | "stopWords" => FTStopWords (decFTStopSpec (singleChild (el, "stopWords")))
          | "thesaurus" =>
              if v = "none" then FTThesaurus FTThesaurusNone
              else if v = "default" then FTThesaurus FTThesaurusDefault
              else
                FTThesaurus (FTThesaurusUri {
                  uri = Option.getOpt (attrVal (el, "uri"), ""),
                  relationship = attrVal (el, "relationship"),
                  levels = Option.map decFTRange (findChild (el, "ftRange"))
                })
          | _ => fail ("XPST0003", "Unknown XQueryX FT matchOption '" ^ k ^ "'", NONE)
        end

      and decFTPosFilter (el : Xml.element) : ft_pos_filter =
        let
          val k = Option.getOpt (attrVal (el, "kind"), "")
          val u = decFTUnit (Option.getOpt (attrVal (el, "unit"), "words"))
        in
          case k of
            "ordered" => FTOrdered
          | "window" => FTWindow {size = decExpr (singleChild (el, "window")), unit = u}
          | "distance" => FTDistance {range = decFTRange (singleChild (el, "distance")), unit = u}
          | "sameScope" => FTSameScope u
          | "diffScope" => FTDiffScope u
          | "atStart" => FTAtStart
          | "atEnd" => FTAtEnd
          | "entireContent" => FTEntireContent
          | _ => fail ("XPST0003", "Unknown XQueryX FT posFilter '" ^ k ^ "'", NONE)
        end

      and decFTSelection (el : Xml.element) : ft_selection =
        withDecDepth (fn () =>
        case #localName (#name el) of
          "ftOr" => FTOr (List.map decFTSelection (elemChildren el))
        | "ftAnd" => FTAnd (List.map decFTSelection (elemChildren el))
        | "ftMildNot" =>
            (case elemChildren el of
               [a, b] => FTMildNot (decFTSelection a, decFTSelection b)
             | _ => fail ("XPST0003", "Invalid ftMildNot", NONE))
        | "ftUnaryNot" => FTNot (decFTSelection (singleChild (el, "ftUnaryNot")))
        | "ftPrimary" =>
            let
              val body =
                case findChild (el, "ftGroup") of
                  SOME g => FTGroup (decFTSelection (singleChild (g, "ftGroup")))
                | NONE =>
                    let
                      val wEl = reqChild (el, "ftWords")
                      val aa =
                        case attrVal (wEl, "anyAll") of
                          SOME "all" => FTAll | SOME "anyWord" => FTAnyWord
                        | SOME "allWords" => FTAllWords | SOME "phrase" => FTPhrase
                        | _ => FTAny
                      val (exprEl, timesOpt) =
                        case elemChildren wEl of
                          [e] => (e, NONE)
                        | [e, r] => (e, SOME (decFTRange r))
                        | _ => fail ("XPST0003", "Malformed ftWords", NONE)
                    in
                      FTWords {expr = decExpr exprEl, anyAll = aa, times = timesOpt}
                    end
              val weightOpt = Option.map (fn w => decExpr (singleChild (w, "ftWeight"))) (findChild (el, "ftWeight"))
              val options = List.map decFTMatchOpt (findChildren (el, "matchOption"))
            in
              FTPrimary {body = body, weight = weightOpt, options = options}
            end
        | "ftPosFilter" =>
            (case elemChildren el of
               inner :: fs => FTPosFilter {inner = decFTSelection inner, filters = List.map decFTPosFilter fs}
             | _ => fail ("XPST0003", "Malformed ftPosFilter", NONE))
        | other => fail ("XPST0003", "Unknown XQueryX FT selection <" ^ other ^ ">", NONE))

      and decExpr (el : Xml.element) : expr =
        withDecDepth (fn () =>
        let
          val loc = #localName (#name el)
        in
          case loc of
            "integerConstantExpr" => ELit (decLiteral el)
          | "decimalConstantExpr" => ELit (decLiteral el)
          | "doubleConstantExpr" => ELit (decLiteral el)
          | "stringConstantExpr" => ELit (decLiteral el)
          | "varRef" => EVar (decVarQ (reqChild (el, "name")))
          | "contextItemExpr" => EContextItem
          | "sequenceExpr" => ESeq (List.map decExpr (elemChildren el))
          | "flworExpr" =>
              let
                val kids = elemChildren el
                val (clausesRev, retOpt) =
                  List.foldl (fn (ch, (cs, r)) =>
                    if #localName (#name ch) = "returnClause" then
                      (cs, SOME (decExpr (singleChild (ch, "returnClause"))))
                    else (decFlworClause ch :: cs, r)) ([], NONE) kids
                val retE =
                  case retOpt of
                    SOME r => r
                  | NONE => fail ("XPST0003", "Missing <xqx:returnClause> in XQueryX flworExpr", NONE)
              in
                EFlwor {clauses = List.rev clausesRev, ret = retE}
              end
          | "quantifiedExpr" =>
              let
                val every = (case findChild (el, "quantifier") of SOME q => textContent q = "every" | NONE => false)
                val bs =
                  List.map (fn ic =>
                    let
                      val (v, vt) = decTypedVar (reqOpt (findChild (ic, "typedVariableBinding")))
                      val ex = decExpr (singleChild (reqOpt (findChild (ic, "sourceExpr")), "sourceExpr"))
                    in (v, vt, ex) end) (findChildren (el, "quantifiedExprInClause"))
                val sat = decExpr (singleChild (reqOpt (findChild (el, "predicateExpr")), "predicateExpr"))
              in
                EQuant {every = every, bindings = bs, sat = sat}
              end
          | "ifThenElseExpr" =>
              EIf {
                cond = decExpr (singleChild (reqOpt (findChild (el, "ifClause")), "ifClause")),
                thenE = decExpr (singleChild (reqOpt (findChild (el, "thenClause")), "thenClause")),
                elseE = decExpr (singleChild (reqOpt (findChild (el, "elseClause")), "elseClause"))
              }
          | "switchExpr" =>
              let
                val target = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
                val cases =
                  List.map (fn cc =>
                    let
                      val ops = List.map (fn oE => decExpr (singleChild (oE, "switchCaseExpr"))) (findChildren (cc, "switchCaseExpr"))
                      val r = decExpr (singleChild (reqOpt (findChild (cc, "resultExpr")), "resultExpr"))
                    in (ops, r) end) (findChildren (el, "switchExprCaseClause"))
                val defEl = reqOpt (findChild (el, "switchExprDefaultClause"))
                val defE = decExpr (singleChild (reqOpt (findChild (defEl, "resultExpr")), "resultExpr"))
              in
                ESwitch {expr = target, cases = cases, default = defE}
              end
          | "typeswitchExpr" =>
              let
                val target = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
                val cases =
                  List.map (fn cc =>
                    let
                      val vOpt = Option.map decVarQ (findChild (cc, "variableBinding"))
                      val ts =
                        case findChild (cc, "sequenceTypeUnion") of
                          SOME u => List.map decSeqType (findChildren (u, "sequenceType"))
                        | NONE => List.map decSeqType (findChildren (cc, "sequenceType"))
                      val b = decExpr (singleChild (reqOpt (findChild (cc, "resultExpr")), "resultExpr"))
                    in {var = vOpt, types = ts, body = b} end) (findChildren (el, "typeswitchExprCaseClause"))
                val defEl = reqOpt (findChild (el, "typeswitchExprDefaultClause"))
                val defV = Option.map decVarQ (findChild (defEl, "variableBinding"))
                val defB = decExpr (singleChild (reqOpt (findChild (defEl, "resultExpr")), "resultExpr"))
              in
                ETypeswitch {expr = target, cases = cases, default = {var = defV, body = defB}}
              end
          | "tryCatchExpr" =>
              let
                val body = decExpr (singleChild (reqOpt (findChild (el, "tryClause")), "tryClause"))
                val catches =
                  List.map (fn cc =>
                    let
                      val codes =
                        case findChild (cc, "catchErrorList") of
                          NONE => [WildAny]
                        | SOME cel => List.map decNameTest (elemChildren cel)
                      val cb = decExpr (singleChild (reqOpt (findChild (cc, "catchExpr")), "catchExpr"))
                    in {codes = codes, body = cb} end) (findChildren (el, "catchClause"))
              in
                ETryCatch {body = body, catches = catches}
              end
          | "validateExpr" =>
              let
                val mode =
                  case findChild (el, "typeName") of
                    SOME tn => ValType (decElemQ tn)
                  | NONE =>
                      (case findChild (el, "validationMode") of
                         SOME vm => if textContent vm = "lax" then ValLax else ValStrict
                       | NONE => ValStrict)
                val ex = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
              in
                EValidate {mode = mode, expr = ex}
              end
          | "orderedExpr" => EOrdered (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr")))
          | "unorderedExpr" => EUnordered (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr")))
          | "unaryPlusOp" => EUnary (UPlus, decExpr (singleChild (reqOpt (findChild (el, "operand")), "operand")))
          | "unaryMinusOp" => EUnary (UMinus, decExpr (singleChild (reqOpt (findChild (el, "operand")), "operand")))
          | "rangeSequenceExpr" =>
              EBinOp (OpRange,
                decExpr (singleChild (reqOpt (findChild (el, "startExpr")), "startExpr")),
                decExpr (singleChild (reqOpt (findChild (el, "endExpr")), "endExpr")))
          | "simpleMapExpr" =>
              (case elemChildren el of
                 [a, b] => ESimpleMap (decExpr (singleChild (a, "simpleMapExpr")), decExpr (singleChild (b, "simpleMapExpr")))
               | _ => fail ("XPST0003", "Malformed simpleMapExpr in XQueryX", NONE))
          | "rootExpr" => ERoot
          | "pathExpr" =>
              let
                val kids = elemChildren el
                val steps = List.map decExpr kids
              in
                case steps of
                  [s] => s
                | _ => EPath steps
              end
          | "stepExpr" =>
              (case findChild (el, "filterExpr") of
                 SOME fe =>
                   let
                     val base = decExpr (singleChild (fe, "filterExpr"))
                     val preds =
                       case findChild (el, "predicates") of
                         NONE => []
                       | SOME ps => List.map (fn p => PPred (decExpr p)) (elemChildren ps)
                   in
                     if null preds then base else EPostfix (base, preds)
                   end
               | NONE =>
                   let
                     val axStr = case findChild (el, "xpathAxis") of SOME a => textContent a | NONE => "child"
                     val ax = Option.getOpt (axisFromName axStr, AxisChild)
                     val ntEl =
                       case List.find (fn ch =>
                         let val n = #localName (#name ch)
                         in n <> "xpathAxis" andalso n <> "predicates" end) (elemChildren el) of
                         SOME n => n
                       | NONE => fail ("XPST0003", "Missing node test in XQueryX stepExpr", NONE)
                     val preds =
                       case findChild (el, "predicates") of
                         NONE => []
                       | SOME ps => List.map decExpr (elemChildren ps)
                   in
                     EStep {axis = ax, test = decNodeTest ntEl, preds = preds}
                   end)
          | "postfixLookup" =>
              let
                val base = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
                val kEl = singleChild (reqOpt (findChild (el, "lookup")), "lookup")
              in
                EPostfix (base, [PLookup (decLookupKey kEl)])
              end
          | "unaryLookup" => EUnaryLookup (decLookupKey (singleChild (el, "unaryLookup")))
          | "dynamicFunctionInvocationExpr" =>
              let
                val base = decExpr (singleChild (reqOpt (findChild (el, "functionItem")), "functionItem"))
                val args =
                  case findChild (el, "arguments") of
                    NONE => []
                  | SOME aEl => List.map decCallArg (elemChildren aEl)
              in
                EPostfix (base, [PCall args])
              end
          | "arrowExpr" =>
              let
                val base = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
                val specEl = singleChild (reqOpt (findChild (el, "arrowFunctionSpecifier")), "arrowFunctionSpecifier")
                val tgt =
                  case #localName (#name specEl) of
                    "EQName" => ArrowQName (decFuncQ specEl)
                  | "varRef" => ArrowVar (decVarQ (reqOpt (findChild (specEl, "name"))))
                  | _ => ArrowExpr (decExpr specEl)
                val args =
                  case findChild (el, "arguments") of
                    NONE => []
                  | SOME aEl => List.map decCallArg (elemChildren aEl)
              in
                EArrow {base = base, target = tgt, args = args}
              end
          | "functionCallExpr" =>
              let
                val fnName = decFuncQ (reqOpt (findChild (el, "functionName")))
                val args =
                  case findChild (el, "arguments") of
                    NONE => []
                  | SOME aEl => List.map decCallArg (elemChildren aEl)
              in
                ECall {name = fnName, args = args}
              end
          | "namedFunctionRef" =>
              let
                val fnName = decFuncQ (reqChild (el, "functionName"))
                val arity =
                  case findChild (el, "integerConstantExpr") of
                    SOME ie =>
                      (case decLiteral ie of
                         LitInt iv =>
                           let val a = IntInf.toInt iv handle Overflow => ~1
                           in if a < 0 then fail ("XPST0003", "Invalid namedFunctionRef arity", NONE) else a end
                       | _ => fail ("XPST0003", "namedFunctionRef arity must be an integer", NONE))
                  | NONE => fail ("XPST0003", "Missing arity in XQueryX namedFunctionRef", NONE)
              in
                ENamedFuncRef {name = fnName, arity = arity}
              end
          | "inlineFunctionExpr" =>
              let
                val anns = List.map decAnnotation (findChildren (el, "annotation"))
                val params =
                  case findChild (el, "paramList") of
                    NONE => []
                  | SOME pl =>
                      List.map (fn p =>
                        (decVarQ (reqChild (p, "varName")),
                         Option.map decSeqType (findChild (p, "typeDeclaration")))) (findChildren (pl, "param"))
                val () = checkDupParams params
                val retType = Option.map decSeqType (findChild (el, "typeDeclaration"))
                val body =
                  case findChild (el, "functionBody") of
                    NONE => ESeq []
                  | SOME fb =>
                      (case elemChildren fb of
                         [] => ESeq []
                       | [b] => decExpr b
                       | bs => ESeq (List.map decExpr bs))
              in
                EInlineFunc {annotations = anns, params = params, retType = retType, body = body}
              end
          | "mapConstructor" =>
              EMapCtor (List.map (fn entry =>
                (decExpr (singleChild (reqOpt (findChild (entry, "mapKeyExpr")), "mapKeyExpr")),
                 decExpr (singleChild (reqOpt (findChild (entry, "mapValueExpr")), "mapValueExpr"))))
                (findChildren (el, "mapConstructorEntry")))
          | "arrayConstructor" =>
              let val inner = singleChild (el, "arrayConstructor")
              in
                if #localName (#name inner) = "squareArray" then
                  EArraySquare (List.map decExpr (elemChildren inner))
                else
                  EArrayCurly (case elemChildren inner of [] => ESeq [] | [x] => decExpr x | xs => ESeq (List.map decExpr xs))
              end
          | "instanceOfExpr" =>
              EInstanceOf (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr")),
                decSeqType (reqOpt (findChild (el, "sequenceType"))))
          | "treatExpr" =>
              ETreatAs (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr")),
                decSeqType (reqOpt (findChild (el, "sequenceType"))))
          | "castableExpr" =>
              let
                val ex = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
                val st = reqOpt (findChild (el, "singleType"))
                val tn = decElemQ (reqOpt (findChild (st, "atomicType")))
                val opt = Option.isSome (findChild (st, "optional"))
              in ECastableAs (ex, tn, opt) end
          | "castExpr" =>
              let
                val ex = decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "argExpr"))
                val st = reqOpt (findChild (el, "singleType"))
                val tn = decElemQ (reqOpt (findChild (st, "atomicType")))
                val opt = Option.isSome (findChild (st, "optional"))
              in ECastAs (ex, tn, opt) end
          | "elementConstructor" => EDirElem (decDirElem el)
          | "directCommentConstructor" =>
              EDirComment (case findChild (el, "argExpr") of SOME a => textContent a | NONE => "")
          | "directPIConstructor" =>
              EDirPI {target = case findChild (el, "piTarget") of SOME t => textContent t | NONE => "",
                      data = case findChild (el, "piValue") of SOME d => textContent d | NONE => ""}
          | "computedDocumentConstructor" =>
              ECompCtor (CompDoc (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "computedDocumentConstructor"))))
          | "computedElementConstructor" =>
              let
                val nm =
                  case findChild (el, "tagName") of
                    SOME tn => CompNameStatic (decElemQ tn)
                  | NONE => CompNameExpr (decExpr (singleChild (reqOpt (findChild (el, "tagNameExpr")), "tagNameExpr")))
                val content = Option.map (fn ce => decExpr (singleChild (ce, "contentExpr"))) (findChild (el, "contentExpr"))
              in ECompCtor (CompElem {name = nm, content = content}) end
          | "computedAttributeConstructor" =>
              let
                val nm =
                  case findChild (el, "tagName") of
                    SOME tn => CompNameStatic (decAttrQ tn)
                  | NONE => CompNameExpr (decExpr (singleChild (reqOpt (findChild (el, "tagNameExpr")), "tagNameExpr")))
                val content = Option.map (fn ve => decExpr (singleChild (ve, "valueExpr"))) (findChild (el, "valueExpr"))
              in ECompCtor (CompAttr {name = nm, content = content}) end
          | "computedNamespaceConstructor" =>
              let
                val pref =
                  case findChild (el, "prefix") of
                    SOME p => CompNameStatic {uri = NONE, localName = textContent p, prefix = NONE}
                  | NONE => CompNameExpr (decExpr (singleChild (reqOpt (findChild (el, "prefixExpr")), "prefixExpr")))
                val uriE = decExpr (singleChild (reqOpt (findChild (el, "URIExpr")), "URIExpr"))
              in ECompCtor (CompNs {prefix = pref, uri = uriE}) end
          | "computedTextConstructor" =>
              ECompCtor (CompText (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "computedTextConstructor"))))
          | "computedCommentConstructor" =>
              ECompCtor (CompComment (decExpr (singleChild (reqOpt (findChild (el, "argExpr")), "computedCommentConstructor"))))
          | "computedPIConstructor" =>
              let
                val tgt =
                  case findChild (el, "piTarget") of
                    SOME t => CompNameStatic {uri = NONE, localName = textContent t, prefix = NONE}
                  | NONE => CompNameExpr (decExpr (singleChild (reqOpt (findChild (el, "piTargetExpr")), "piTargetExpr")))
                val content = Option.map (fn ve => decExpr (singleChild (ve, "piValueExpr"))) (findChild (el, "piValueExpr"))
              in ECompCtor (CompPI {target = tgt, content = content}) end
          | "stringConstructor" =>
              EStringCtor (List.map (fn ch =>
                if #localName (#name ch) = "stringConstructorChars" then StrCtorChars (textContent ch)
                else
                  case elemChildren ch of
                    [] => StrCtorInterp NONE
                  | [ex] => StrCtorInterp (SOME (decExpr ex))
                  | exs => StrCtorInterp (SOME (ESeq (List.map decExpr exs)))) (elemChildren el))
          | "insertExpr" =>
              let
                val srcE = decExpr (singleChild (reqOpt (findChild (el, "sourceExpr")), "sourceExpr"))
                val tgtE = decExpr (singleChild (reqOpt (findChild (el, "targetExpr")), "targetExpr"))
                val posK =
                  case findChild (el, "insertBefore") of
                    SOME _ => InsertBefore
                  | NONE =>
                      (case findChild (el, "insertAfter") of
                         SOME _ => InsertAfter
                       | NONE =>
                           (case findChild (el, "insertInto") of
                              SOME ins =>
                                if Option.isSome (findChild (ins, "insertAsFirst")) then InsertFirst
                                else if Option.isSome (findChild (ins, "insertAsLast")) then InsertLast
                                else InsertInto
                            | NONE => InsertInto))
              in EUpdate (UpdInsert {source = srcE, pos = posK, target = tgtE}) end
          | "deleteExpr" =>
              EUpdate (UpdDelete (decExpr (singleChild (reqOpt (findChild (el, "targetExpr")), "deleteExpr"))))
          | "replaceExpr" =>
              EUpdate (UpdReplaceNode {
                target = decExpr (singleChild (reqOpt (findChild (el, "targetExpr")), "replaceExpr")),
                replacement = decExpr (singleChild (reqOpt (findChild (el, "replacementExpr")), "replaceExpr"))
              })
          | "replaceValueExpr" =>
              EUpdate (UpdReplaceValue {
                target = decExpr (singleChild (reqOpt (findChild (el, "targetExpr")), "replaceValueExpr")),
                replacement = decExpr (singleChild (reqOpt (findChild (el, "replacementExpr")), "replaceValueExpr"))
              })
          | "renameExpr" =>
              EUpdate (UpdRename {
                target = decExpr (singleChild (reqOpt (findChild (el, "targetExpr")), "renameExpr")),
                newName = decExpr (singleChild (reqOpt (findChild (el, "newNameExpr")), "renameExpr"))
              })
          | "transformExpr" =>
              let
                val copiesEl = reqOpt (findChild (el, "transformCopies"))
                val copies =
                  List.map (fn tc =>
                    (decVarQ (reqOpt (findChild (tc, "varName"))),
                     decExpr (singleChild (reqOpt (findChild (tc, "copySource")), "copySource"))))
                    (findChildren (copiesEl, "transformCopy"))
                val modE = decExpr (singleChild (reqOpt (findChild (el, "modifyExpr")), "modifyExpr"))
                val retE = decExpr (singleChild (reqOpt (findChild (el, "returnExpr")), "returnExpr"))
              in EUpdate (UpdTransform {copies = copies, modify = modE, ret = retE}) end
          | "transformWithExpr" =>
              EUpdate (UpdTransformWith {
                source = decExpr (singleChild (reqOpt (findChild (el, "sourceExpr")), "transformWithExpr")),
                modify = decExpr (singleChild (reqOpt (findChild (el, "modifyExpr")), "transformWithExpr"))
              })
          | "ftContainsExpr" =>
              EFTContains {
                source = decExpr (singleChild (reqOpt (findChild (el, "ftRangeExpr")), "ftRangeExpr")),
                selection = decFTSelection (singleChild (reqOpt (findChild (el, "ftSelection")), "ftSelection")),
                ignore = Option.map (fn ig => decExpr (singleChild (ig, "ftIgnoreOption"))) (findChild (el, "ftIgnoreOption"))
              }
          | other =>
              (case tagToBinOp other of
                 SOME oper =>
                   EBinOp (oper,
                     decExpr (singleChild (reqOpt (findChild (el, "firstOperand")), other)),
                     decExpr (singleChild (reqOpt (findChild (el, "secondOperand")), other)))
               | NONE => fail ("XPST0003", "Unsupported XQueryX element <" ^ other ^ ">", NONE))
        end)

      fun decPrologDecl (el : Xml.element) : prolog_decl =
        case #localName (#name el) of
          "defaultNamespaceDecl" =>
            let
              val cat = case findChild (el, "defaultNamespaceCategory") of SOME c => textContent c | NONE => "element"
              val u = case findChild (el, "uri") of SOME ue => textContent ue | NONE => ""
              val () = checkXqxNsDecl (NONE, u)
            in
              if cat = "function" then
                (nsEnv := XQueryParser.setDefaultFuncNs (!nsEnv, u); DeclDefaultFunctionNs u)
              else
                (nsEnv := XQueryParser.setDefaultElemNs (!nsEnv, if u = "" then NONE else SOME u); DeclDefaultElementNs u)
            end
        | "namespaceDecl" =>
            let
              val p = textContent (reqChild (el, "prefix"))
              val u = case findChild (el, "uri") of SOME ue => textContent ue | NONE => ""
              val () =
                if p = "xml" orelse p = "xmlns" then
                  fail ("XQST0070", "Cannot redeclare reserved prefix '" ^ p ^ "'", NONE)
                else checkXqxNsDecl (SOME p, u)
              val () = nsEnv := XQueryParser.bindNs (!nsEnv, p, u)
            in DeclNamespace (p, u) end
        | "boundarySpaceDecl" =>
            if textContent el = "preserve" then DeclBoundarySpace BoundaryPreserve
            else DeclBoundarySpace BoundaryStrip
        | "defaultCollationDecl" => DeclDefaultCollation (textContent el)
        | "baseUriDecl" => DeclBaseUri (textContent el)
        | "constructionDecl" =>
            if textContent el = "preserve" then DeclConstruction ConstPreserve
            else DeclConstruction ConstStrip
        | "orderingModeDecl" =>
            if textContent el = "unordered" then DeclOrdering ModeUnordered
            else DeclOrdering ModeOrdered
        | "emptyOrderingDecl" =>
            if textContent el = "empty greatest" then DeclEmptyOrder EmptyGreatest
            else DeclEmptyOrder EmptyLeast
        | "copyNamespacesDecl" =>
            let
              val pres = (case findChild (el, "preserveMode") of SOME p => textContent p = "preserve" | NONE => true)
              val inh = (case findChild (el, "inheritMode") of SOME i => textContent i = "inherit" | NONE => true)
            in DeclCopyNamespaces {preserve = pres, inherit = inh} end
        | "decimalFormatDecl" =>
            let
              val nm = Option.map decElemQ (findChild (el, "decimalFormatName"))
              val ps =
                List.map (fn p =>
                  (textContent (reqOpt (findChild (p, "decimalFormatParamName"))),
                   textContent (reqOpt (findChild (p, "decimalFormatParamValue")))))
                  (findChildren (el, "decimalFormatParam"))
            in DeclDecimalFormat {name = nm, props = ps} end
        | "schemaImport" =>
            let
              val pOpt = Option.map textContent (findChild (el, "namespacePrefix"))
              val defE = Option.isSome (findChild (el, "defaultElementNamespace"))
              val targetNs = case findChild (el, "targetNamespace") of SOME t => textContent t | NONE => ""
              val locs = List.map textContent (findChildren (el, "targetLocation"))
              val () =
                case (pOpt, defE) of
                  (SOME p, _) => nsEnv := XQueryParser.bindNs (!nsEnv, p, targetNs)
                | (NONE, true) => nsEnv := XQueryParser.setDefaultElemNs (!nsEnv, if targetNs = "" then NONE else SOME targetNs)
                | _ => ()
            in DeclImportSchema {prefix = pOpt, defaultElem = defE, targetNs = targetNs, locations = locs} end
        | "moduleImport" =>
            let
              val pOpt = Option.map textContent (findChild (el, "namespacePrefix"))
              val targetNs = textContent (reqChild (el, "targetNamespace"))
              val () =
                if targetNs = "" then fail ("XQST0088", "Imported module target namespace cannot be empty", NONE)
                else
                  case pOpt of
                    SOME p =>
                      if p = "xml" orelse p = "xmlns" then fail ("XQST0070", "Cannot bind reserved prefix '" ^ p ^ "'", NONE)
                      else checkXqxNsDecl (SOME p, targetNs)
                  | NONE => checkXqxNsDecl (NONE, targetNs)
              val locs = List.map textContent (findChildren (el, "targetLocation"))
              val () =
                case pOpt of
                  SOME p => nsEnv := XQueryParser.bindNs (!nsEnv, p, targetNs)
                | NONE => ()
            in DeclImportModule {prefix = pOpt, targetNs = targetNs, locations = locs} end
        | "contextItemDecl" =>
            let
              val itOpt = Option.map (fn c => decItemType (singleChild (c, "contextItemType"))) (findChild (el, "contextItemType"))
            in
              case findChild (el, "external") of
                SOME extEl =>
                  DeclContextItem {
                    itemType = itOpt, external = true,
                    value = Option.map (fn vv => decExpr (singleChild (vv, "varValue"))) (findChild (extEl, "varValue"))
                  }
              | NONE =>
                  DeclContextItem {
                    itemType = itOpt, external = false,
                    value = Option.map (fn vv => decExpr (singleChild (vv, "varValue"))) (findChild (el, "varValue"))
                  }
            end
        | "optionDecl" =>
            DeclOption {
              name = decQName (SOME fnNs) (reqOpt (findChild (el, "optionName"))),
              value = case findChild (el, "optionContents") of SOME c => textContent c | NONE => ""
            }
        | "varDecl" =>
            let
              val anns = List.map decAnnotation (findChildren (el, "annotation"))
              val v = decVarQ (reqOpt (findChild (el, "varName")))
              val vt = Option.map decSeqType (findChild (el, "typeDeclaration"))
            in
              case findChild (el, "external") of
                SOME extEl =>
                  DeclVar {
                    annotations = anns, name = v, varType = vt, external = true,
                    value = Option.map (fn vv => decExpr (singleChild (vv, "varValue"))) (findChild (extEl, "varValue"))
                  }
              | NONE =>
                  DeclVar {
                    annotations = anns, name = v, varType = vt, external = false,
                    value = Option.map (fn vv => decExpr (singleChild (vv, "varValue"))) (findChild (el, "varValue"))
                  }
            end
        | "functionDecl" =>
            let
              val anns = List.map decAnnotation (findChildren (el, "annotation"))
              val fnName = decFuncQ (reqChild (el, "functionName"))
              val params =
                case findChild (el, "paramList") of
                  NONE => []
                | SOME pl =>
                    List.map (fn p =>
                      (decVarQ (reqChild (p, "varName")),
                       Option.map decSeqType (findChild (p, "typeDeclaration")))) (findChildren (pl, "param"))
              val () = checkDupParams params
              val retType = Option.map decSeqType (findChild (el, "typeDeclaration"))
              val ext = Option.isSome (findChild (el, "externalDefinition"))
              val body =
                if ext then NONE
                else
                  case findChild (el, "functionBody") of
                    NONE => SOME (ESeq [])
                  | SOME fb =>
                      (case elemChildren fb of
                         [] => SOME (ESeq [])
                       | [b] => SOME (decExpr b)
                       | bs => SOME (ESeq (List.map decExpr bs)))
            in
              DeclFunc {annotations = anns, name = fnName, params = params, retType = retType, body = body, external = ext}
            end
        | other => fail ("XPST0003", "Unknown XQueryX prolog declaration <" ^ other ^ ">", NONE)

      val root = #root doc
      val () =
        if #localName (#name root) <> "module" then
          fail ("XPST0003", "XQueryX document root must be <xqx:module>", NONE)
        else ()
      val versionDecl =
        Option.map (fn vd =>
          {version = Option.map textContent (findChild (vd, "version")),
           encoding = Option.map textContent (findChild (vd, "encoding"))})
          (findChild (root, "versionDecl"))
      val kind =
        case findChild (root, "mainModule") of
          SOME mm =>
            let
              val prolog =
                case findChild (mm, "prolog") of
                  NONE => []
                | SOME pEl => List.map decPrologDecl (elemChildren pEl)
              val body =
                case findChild (mm, "queryBody") of
                  SOME qb => decExpr (singleChild (qb, "queryBody"))
                | NONE => fail ("XPST0003", "Missing <xqx:queryBody> in XQueryX mainModule", NONE)
            in
              MainModule {prolog = prolog, body = body}
            end
        | NONE =>
            (case findChild (root, "libraryModule") of
               SOME lm =>
                 let
                   val md = reqChild (lm, "moduleDecl")
                   val p = textContent (reqChild (md, "prefix"))
                   val u = textContent (reqChild (md, "uri"))
                   val () =
                     if u = "" then fail ("XQST0088", "Module target namespace cannot be empty", NONE)
                     else if p = "xml" orelse p = "xmlns" then fail ("XQST0070", "Cannot bind reserved prefix '" ^ p ^ "'", NONE)
                     else checkXqxNsDecl (SOME p, u)
                   val () = nsEnv := XQueryParser.bindNs (!nsEnv, p, u)
                   val prolog =
                     case findChild (lm, "prolog") of
                       NONE => []
                     | SOME pEl => List.map decPrologDecl (elemChildren pEl)
                 in
                   LibraryModule {prefix = p, targetNs = u, prolog = prolog}
                 end
             | NONE => fail ("XPST0003", "XQueryX <xqx:module> must contain <xqx:mainModule> or <xqx:libraryModule>", NONE))
    in
      {version = versionDecl, kind = kind}
    end
end
