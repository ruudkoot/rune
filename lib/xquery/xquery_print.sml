(* Pretty-printer converting the shared XQuery 3.1 / Update 3.0 / Full Text 3.0
   AST back into valid surface XQuery 3.1 syntax (docs/plans/lib/xml-part2.md, M8). *)

structure XQueryPrint =
struct
  open XQueryAst

  fun escapeXmlText (s : string) : string =
    String.translate (fn c =>
      case c of
        #"&" => "&amp;"
      | #"<" => "&lt;"
      | #">" => "&gt;"
      | #"{" => "{{"
      | #"}" => "}}"
      | _ => str c) s

  fun escapeXmlAttr (s : string) : string =
    String.translate (fn c =>
      case c of
        #"&" => "&amp;"
      | #"<" => "&lt;"
      | #">" => "&gt;"
      | #"\"" => "&quot;"
      | #"{" => "{{"
      | #"}" => "}}"
      | _ => str c) s

  fun quoteStr (s : string) : string =
    let
      val escaped =
        String.translate (fn c =>
          case c of
            #"\"" => "\"\""
          | #"&" => "&amp;"
          | _ => str c) s
    in
      "\"" ^ escaped ^ "\""
    end

  fun fmtQName (q : XmlName.qname) : string =
    case (#prefix q, #uri q) of
      (SOME p, _) => p ^ ":" ^ #localName q
    | (NONE, SOME u) =>
        if u = fnNs then "fn:" ^ #localName q
        else if u = xsNs then "xs:" ^ #localName q
        else if u = mathNs then "math:" ^ #localName q
        else if u = mapNs then "map:" ^ #localName q
        else if u = arrayNs then "array:" ^ #localName q
        else if u = errNs then "err:" ^ #localName q
        else if u = outputNs then "output:" ^ #localName q
        else if u = localNs then "local:" ^ #localName q
        else "Q{" ^ u ^ "}" ^ #localName q
    | (NONE, NONE) => #localName q

  fun fmtFuncQName (q : XmlName.qname) : string =
    case (#prefix q, #uri q) of
      (SOME p, _) => p ^ ":" ^ #localName q
    | (NONE, SOME u) =>
        if u = fnNs then #localName q
        else fmtQName q
    | (NONE, NONE) => "Q{}" ^ #localName q

  fun fmtElemQName (q : XmlName.qname) : string =
    case (#prefix q, #uri q) of
      (SOME p, _) => p ^ ":" ^ #localName q
    | (NONE, SOME u) => "Q{" ^ u ^ "}" ^ #localName q
    | (NONE, NONE) => #localName q

  fun fmtDirectTagQName (q : XmlName.qname) : string =
    case #prefix q of
      SOME p => p ^ ":" ^ #localName q
    | NONE => #localName q

  fun fmtVarQName (q : XmlName.qname) : string =
    "$" ^ fmtQName q

  fun fmtLiteral (lit : literal) : string =
    case lit of
      LitInt iv =>
        if IntInf.< (iv, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ iv)
        else IntInf.toString iv
    | LitDec d =>
        let val s = XdmDecimal.toString d
        in
          if CharVector.exists (fn c => c = #".") s then s else s ^ ".0"
        end
    | LitDbl r =>
        if Real.isNan r then "xs:double(\"NaN\")"
        else if not (Real.isFinite r) then
          if r < 0.0 then "xs:double(\"-INF\")" else "xs:double(\"INF\")"
        else
          let
            val raw = Real.fmt (StringCvt.SCI NONE) r
            val s = String.translate (fn #"~" => "-" | c => str c) raw
          in s end
    | LitStr s => quoteStr s

  fun fmtAnnotation (ann : annotation) : string =
    let
      val base = "%" ^ fmtFuncQName (#name ann)
    in
      case #args ann of
        [] => base
      | args => base ^ "(" ^ String.concatWith ", " (List.map fmtLiteral args) ^ ")"
    end

  fun fmtAnnotations [] = ""
    | fmtAnnotations anns = String.concatWith " " (List.map fmtAnnotation anns) ^ " "

  fun fmtOcc (occ : XPathEval.occurrence) : string =
    case occ of
      XPathEval.OccZero => ""
    | XPathEval.OccOne => ""
    | XPathEval.OccOpt => "?"
    | XPathEval.OccStar => "*"
    | XPathEval.OccPlus => "+"

  fun fmtKindTest (kt : XPathEval.kind_test) : string =
    case kt of
      XPathEval.AnyKind => "node()"
    | XPathEval.TextKind => "text()"
    | XPathEval.CommentKind => "comment()"
    | XPathEval.NamespaceKind => "namespace-node()"
    | XPathEval.PIKind NONE => "processing-instruction()"
    | XPathEval.PIKind (SOME t) => "processing-instruction(" ^ t ^ ")"
    | XPathEval.DocumentKind NONE => "document-node()"
    | XPathEval.DocumentKind (SOME inner) => "document-node(" ^ fmtKindTest inner ^ ")"
    | XPathEval.ElementKind {name = NONE, typeName = NONE, ...} => "element()"
    | XPathEval.ElementKind {name = SOME n, typeName = NONE, ...} => "element(" ^ fmtElemQName n ^ ")"
    | XPathEval.ElementKind {name, typeName = SOME t, nillable} =>
        "element(" ^ (case name of SOME n => fmtElemQName n | NONE => "*") ^ ", " ^
        fmtQName t ^ (if nillable then "?" else "") ^ ")"
    | XPathEval.AttributeKind {name = NONE, typeName = NONE} => "attribute()"
    | XPathEval.AttributeKind {name = SOME n, typeName = NONE} => "attribute(" ^ fmtQName n ^ ")"
    | XPathEval.AttributeKind {name, typeName = SOME t} =>
        "attribute(" ^ (case name of SOME n => fmtQName n | NONE => "*") ^ ", " ^ fmtQName t ^ ")"
    | XPathEval.SchemaElementKind q => "schema-element(" ^ fmtElemQName q ^ ")"
    | XPathEval.SchemaAttributeKind q => "schema-attribute(" ^ fmtQName q ^ ")"

  fun fmtItemType (it : XPathEval.item_type) : string =
    case it of
      XPathEval.ItemAny => "item()"
    | XPathEval.ItemAtomic q => fmtQName q
    | XPathEval.ItemKind kt => fmtKindTest kt
    | XPathEval.ItemFunctionAny => "function(*)"
    | XPathEval.ItemFunction {params, ret} =>
        "function(" ^ String.concatWith ", " (List.map fmtSeqType params) ^ ") as " ^ fmtSeqType ret
    | XPathEval.ItemMapAny => "map(*)"
    | XPathEval.ItemMap {key, value} => "map(" ^ fmtQName key ^ ", " ^ fmtSeqType value ^ ")"
    | XPathEval.ItemArrayAny => "array(*)"
    | XPathEval.ItemArray v => "array(" ^ fmtSeqType v ^ ")"

  and fmtSeqType ((it, occ) : XPathEval.sequence_type) : string =
    case occ of
      XPathEval.OccZero => "empty-sequence()"
    | _ => fmtItemType it ^ fmtOcc occ

  fun fmtOptType NONE = ""
    | fmtOptType (SOME st) = " as " ^ fmtSeqType st

  fun fmtNameTest (nt : name_test) : string =
    case nt of
      WildAny => "*"
    | WildLocal loc => "*:" ^ loc
    | WildUri NONE => "Q{}*"
    | WildUri (SOME u) => "Q{" ^ u ^ "}*"
    | ExactQName q => fmtElemQName q

  fun fmtNodeTest (NameTest nt) = fmtNameTest nt
    | fmtNodeTest (KindTest kt) = fmtKindTest kt

  fun fmtBinOp (oper : bin_op) : string =
    case oper of
      OpOr => "or" | OpAnd => "and"
    | OpValEq => "eq" | OpValNe => "ne" | OpValLt => "lt"
    | OpValLe => "le" | OpValGt => "gt" | OpValGe => "ge"
    | OpGenEq => "=" | OpGenNe => "!=" | OpGenLt => "<"
    | OpGenLe => "<=" | OpGenGt => ">" | OpGenGe => ">="
    | OpNodeIs => "is" | OpNodeBefore => "<<" | OpNodeAfter => ">>"
    | OpConcat => "||" | OpRange => "to"
    | OpAdd => "+" | OpSub => "-" | OpMul => "*"
    | OpDiv => "div" | OpIDiv => "idiv" | OpMod => "mod"
    | OpUnion => "|" | OpIntersect => "intersect" | OpExcept => "except"

  fun fmtFTUnit u =
    case u of
      FTWordsUnit => "words"
    | FTSentencesUnit => "sentences"
    | FTParagraphsUnit => "paragraphs"

  fun fmtFTAnyAll aa =
    case aa of
      FTAny => "any"
    | FTAll => "all"
    | FTAnyWord => "any word"
    | FTAllWords => "all words"
    | FTPhrase => "phrase"

  fun fmtExpr (e : expr) : string =
    case stripSpan e of
      ELit lit => fmtLiteral lit
    | EVar q => fmtVarQName q
    | EContextItem => "."
    | ESeq [] => "()"
    | ESeq es => "(" ^ String.concatWith ", " (List.map fmtExpr es) ^ ")"
    | EFlwor {clauses, ret} =>
        "(" ^ String.concatWith " " (List.map fmtFlworClause clauses) ^ " return " ^ fmtExpr ret ^ ")"
    | EQuant {every, bindings, sat} =>
        "(" ^ (if every then "every " else "some ") ^
        String.concatWith ", " (List.map (fn (v, vt, ex) =>
          fmtVarQName v ^ fmtOptType vt ^ " in " ^ fmtExpr ex) bindings) ^
        " satisfies " ^ fmtExpr sat ^ ")"
    | EIf {cond, thenE, elseE} =>
        "(if (" ^ fmtExpr cond ^ ") then " ^ fmtExpr thenE ^ " else " ^ fmtExpr elseE ^ ")"
    | ESwitch {expr, cases, default} =>
        "(switch (" ^ fmtExpr expr ^ ") " ^
        String.concatWith " " (List.map (fn (ops, r) =>
          String.concatWith " " (List.map (fn oE => "case " ^ fmtExpr oE) ops) ^ " return " ^ fmtExpr r) cases) ^
        " default return " ^ fmtExpr default ^ ")"
    | ETypeswitch {expr, cases, default} =>
        "(typeswitch (" ^ fmtExpr expr ^ ") " ^
        String.concatWith " " (List.map (fn {var, types, body} =>
          "case " ^ (case var of SOME v => fmtVarQName v ^ " as " | NONE => "") ^
          String.concatWith " | " (List.map fmtSeqType types) ^ " return " ^ fmtExpr body) cases) ^
        " default " ^ (case #var default of SOME v => fmtVarQName v ^ " " | NONE => "") ^
        "return " ^ fmtExpr (#body default) ^ ")"
    | ETryCatch {body, catches} =>
        "(try { " ^ fmtExpr body ^ " } " ^
        String.concatWith " " (List.map (fn {codes, body = cb} =>
          "catch " ^ String.concatWith " | " (List.map fmtNameTest codes) ^ " { " ^ fmtExpr cb ^ " }") catches) ^ ")"
    | EValidate {mode, expr} =>
        let
          val mStr =
            case mode of
              ValStrict => "strict "
            | ValLax => "lax "
            | ValType q => "type " ^ fmtQName q ^ " "
        in
          "validate " ^ mStr ^ "{ " ^ fmtExpr expr ^ " }"
        end
    | EOrdered ex => "ordered { " ^ fmtExpr ex ^ " }"
    | EUnordered ex => "unordered { " ^ fmtExpr ex ^ " }"
    | EBinOp (oper, a, b) =>
        "(" ^ fmtExpr a ^ " " ^ fmtBinOp oper ^ " " ^ fmtExpr b ^ ")"
    | EUnary (UPlus, a) => "(+" ^ fmtExpr a ^ ")"
    | EUnary (UMinus, a) => "(-" ^ fmtExpr a ^ ")"
    | ESimpleMap (a, b) => "(" ^ fmtExpr a ^ " ! " ^ fmtExpr b ^ ")"
    | ERoot => "(/)"
    | EPath steps =>
        let
          fun renderSteps [] = ""
            | renderSteps [s] = fmtStepInPath s
            | renderSteps (ERoot :: rest) = "/" ^ String.concatWith "/" (List.map fmtStepInPath rest)
            | renderSteps (s :: rest) = fmtStepInPath s ^ "/" ^ String.concatWith "/" (List.map fmtStepInPath rest)
        in
          renderSteps (List.map stripSpan steps)
        end
    | EStep {axis, test, preds} =>
        axisName axis ^ "::" ^ fmtNodeTest test ^
        String.concat (List.map (fn p => "[" ^ fmtExpr p ^ "]") preds)
    | EPostfix (base, ops) =>
        fmtAtomForPostfix base ^ String.concat (List.map fmtPostfixOp ops)
    | EUnaryLookup k => "?" ^ fmtLookupKey k
    | EArrow {base, target, args} =>
        let
          val tgtStr =
            case target of
              ArrowQName q => fmtFuncQName q
            | ArrowVar q => fmtVarQName q
            | ArrowExpr ex => "(" ^ fmtExpr ex ^ ")"
        in
          "(" ^ fmtExpr base ^ " => " ^ tgtStr ^ "(" ^ fmtCallArgs args ^ "))"
        end
    | ECall {name, args} => fmtFuncQName name ^ "(" ^ fmtCallArgs args ^ ")"
    | ENamedFuncRef {name, arity} => fmtFuncQName name ^ "#" ^ Int.toString arity
    | EInlineFunc {annotations, params, retType, body} =>
        fmtAnnotations annotations ^ "function(" ^
        String.concatWith ", " (List.map (fn (v, vt) => fmtVarQName v ^ fmtOptType vt) params) ^
        ")" ^ fmtOptType retType ^ " { " ^ fmtExpr body ^ " }"
    | EMapCtor pairs =>
        "map { " ^ String.concatWith ", " (List.map (fn (k, v) => fmtExpr k ^ " : " ^ fmtExpr v) pairs) ^ " }"
    | EArraySquare es =>
        "[" ^ String.concatWith ", " (List.map fmtExpr es) ^ "]"
    | EArrayCurly ex => "array { " ^ fmtExpr ex ^ " }"
    | EInstanceOf (ex, st) => "(" ^ fmtExpr ex ^ " instance of " ^ fmtSeqType st ^ ")"
    | ETreatAs (ex, st) => "(" ^ fmtExpr ex ^ " treat as " ^ fmtSeqType st ^ ")"
    | ECastableAs (ex, tn, opt) =>
        "(" ^ fmtExpr ex ^ " castable as " ^ fmtQName tn ^ (if opt then "?" else "") ^ ")"
    | ECastAs (ex, tn, opt) =>
        "(" ^ fmtExpr ex ^ " cast as " ^ fmtQName tn ^ (if opt then "?" else "") ^ ")"
    | EDirElem de => fmtDirElem de
    | EDirComment s => "<!--" ^ s ^ "-->"
    | EDirPI {target, data} =>
        if data = "" then "<?" ^ target ^ "?>" else "<?" ^ target ^ " " ^ data ^ "?>"
    | ECompCtor cc => fmtCompCtor cc
    | EStringCtor parts =>
        "``[" ^
        String.concat (List.map (fn p =>
          case p of
            StrCtorChars s => s
          | StrCtorInterp NONE => "`{}`"
          | StrCtorInterp (SOME ex) => "`{" ^ fmtExpr ex ^ "}`") parts) ^
        "]``"
    | EUpdate upd => fmtUpdate upd
    | EFTContains {source, selection, ignore} =>
        "(" ^ fmtExpr source ^ " contains text " ^ fmtFTSelection selection ^
        (case ignore of SOME ig => " without content " ^ fmtExpr ig | NONE => "") ^ ")"
    | ESpanned (inner, _) => fmtExpr inner

  and fmtStepInPath (e : expr) : string =
    case stripSpan e of
      EStep _ => fmtExpr e
    | EContextItem => "."
    | EVar _ => fmtExpr e
    | ECall _ => fmtExpr e
    | EPostfix _ => fmtExpr e
    | _ => "(" ^ fmtExpr e ^ ")"

  and fmtAtomForPostfix (e : expr) : string =
    case stripSpan e of
      EVar _ => fmtExpr e
    | EContextItem => "."
    | ECall _ => fmtExpr e
    | EMapCtor _ => fmtExpr e
    | EArraySquare _ => fmtExpr e
    | EArrayCurly _ => fmtExpr e
    | ELit _ => fmtExpr e
    | ESeq _ => fmtExpr e
    | _ => "(" ^ fmtExpr e ^ ")"

  and fmtPostfixOp (opk : postfix_op) : string =
    case opk of
      PPred e => "[" ^ fmtExpr e ^ "]"
    | PCall args => "(" ^ fmtCallArgs args ^ ")"
    | PLookup k => "?" ^ fmtLookupKey k

  and fmtLookupKey (k : lookup_key) : string =
    case k of
      LKNCName s => s
    | LKInt iv => IntInf.toString iv
    | LKExpr e => "(" ^ fmtExpr e ^ ")"
    | LKWild => "*"

  and fmtCallArgs (args : call_arg list) : string =
    String.concatWith ", " (List.map (fn ArgPlaceholder => "?" | ArgExpr e => fmtExpr e) args)

  and fmtWindowVars {curItem, posVar, prevItem, nextItem, whenExpr} : string =
    let
      val parts =
        (case curItem of SOME v => [fmtVarQName v] | NONE => []) @
        (case posVar of SOME v => ["at " ^ fmtVarQName v] | NONE => []) @
        (case prevItem of SOME v => ["previous " ^ fmtVarQName v] | NONE => []) @
        (case nextItem of SOME v => ["next " ^ fmtVarQName v] | NONE => []) @
        ["when " ^ fmtExpr whenExpr]
    in
      String.concatWith " " parts
    end

  and fmtFlworClause (cl : flwor_clause) : string =
    case cl of
      ForClause bs =>
        "for " ^ String.concatWith ", " (List.map (fn {var, varType, allowingEmpty, posVar, scoreVar, expr} =>
          fmtVarQName var ^ fmtOptType varType ^
          (if allowingEmpty then " allowing empty" else "") ^
          (case posVar of SOME p => " at " ^ fmtVarQName p | NONE => "") ^
          (case scoreVar of SOME s => " score " ^ fmtVarQName s | NONE => "") ^
          " in " ^ fmtExpr expr) bs)
    | LetClause bs =>
        "let " ^ String.concatWith ", " (List.map (fn {var, varType, scoreVar, expr} =>
          (case var of SOME v => fmtVarQName v ^ fmtOptType varType | NONE => "") ^
          (case scoreVar of SOME s => (if Option.isSome var then " " else "") ^ "score " ^ fmtVarQName s | NONE => "") ^
          " := " ^ fmtExpr expr) bs)
    | WindowClause {tumbling, var, varType, expr, startCond, endCond} =>
        "for " ^ (if tumbling then "tumbling" else "sliding") ^ " window " ^
        fmtVarQName var ^ fmtOptType varType ^ " in " ^ fmtExpr expr ^
        " start " ^ fmtWindowVars startCond ^
        (case endCond of
           NONE => ""
         | SOME ec =>
             (if #only ec then " only" else "") ^ " end " ^
             fmtWindowVars {curItem = #curItem ec, posVar = #posVar ec, prevItem = #prevItem ec, nextItem = #nextItem ec, whenExpr = #whenExpr ec})
    | WhereClause e => "where " ^ fmtExpr e
    | GroupByClause specs =>
        "group by " ^ String.concatWith ", " (List.map (fn {var, varType, initExpr, collation} =>
          fmtVarQName var ^ fmtOptType varType ^
          (case initExpr of SOME ie => " := " ^ fmtExpr ie | NONE => "") ^
          (case collation of SOME c => " collation " ^ quoteStr c | NONE => "")) specs)
    | OrderByClause {stable, specs} =>
        (if stable then "stable " else "") ^ "order by " ^
        String.concatWith ", " (List.map (fn {expr, ascending, emptyOrder, collation} =>
          fmtExpr expr ^ (if ascending then " ascending" else " descending") ^
          (case emptyOrder of
             NONE => ""
           | SOME EmptyGreatest => " empty greatest"
           | SOME EmptyLeast => " empty least") ^
          (case collation of SOME c => " collation " ^ quoteStr c | NONE => "")) specs)
    | CountClause v => "count " ^ fmtVarQName v

  and fmtDirElem ({name, nsDecls, attrs, content} : dir_elem) : string =
    let
      val tag = fmtDirectTagQName name
      val nsStrs =
        List.map (fn (NONE, u) => " xmlns=\"" ^ escapeXmlAttr u ^ "\""
                   | (SOME p, u) => " xmlns:" ^ p ^ "=\"" ^ escapeXmlAttr u ^ "\"") nsDecls
      val attrStrs =
        List.map (fn {name = an, parts} =>
          " " ^ fmtDirectTagQName an ^ "=\"" ^
          String.concat (List.map (fn DirAttrText s => escapeXmlAttr s
                                    | DirAttrExpr e => "{" ^ fmtExpr e ^ "}") parts) ^ "\"") attrs
      val openTag = "<" ^ tag ^ String.concat nsStrs ^ String.concat attrStrs
    in
      if null content then openTag ^ "/>"
      else
        openTag ^ ">" ^
        String.concat (List.map (fn c =>
          case c of
            DirText s => escapeXmlText s
          | DirElem child => fmtDirElem child
          | DirComment s => "<!--" ^ s ^ "-->"
          | DirPI {target, data} => if data = "" then "<?" ^ target ^ "?>" else "<?" ^ target ^ " " ^ data ^ "?>"
          | DirCData s => "<![CDATA[" ^ s ^ "]]>"
          | DirEnclosed e => "{" ^ fmtExpr e ^ "}") content) ^
        "</" ^ tag ^ ">"
    end

  and fmtCompName (CompNameStatic q) = fmtElemQName q
    | fmtCompName (CompNameExpr e) = "{ " ^ fmtExpr e ^ " }"

  and fmtCompCtor (cc : comp_ctor) : string =
    case cc of
      CompDoc e => "document { " ^ fmtExpr e ^ " }"
    | CompElem {name, content} =>
        "element " ^ fmtCompName name ^ " { " ^ (case content of SOME e => fmtExpr e | NONE => "") ^ " }"
    | CompAttr {name, content} =>
        "attribute " ^ (case name of CompNameStatic q => fmtQName q | CompNameExpr e => "{ " ^ fmtExpr e ^ " }") ^
        " { " ^ (case content of SOME e => fmtExpr e | NONE => "") ^ " }"
    | CompNs {prefix, uri} =>
        "namespace " ^ (case prefix of CompNameStatic q => #localName q | CompNameExpr e => "{ " ^ fmtExpr e ^ " }") ^
        " { " ^ fmtExpr uri ^ " }"
    | CompText e => "text { " ^ fmtExpr e ^ " }"
    | CompComment e => "comment { " ^ fmtExpr e ^ " }"
    | CompPI {target, content} =>
        "processing-instruction " ^
        (case target of CompNameStatic q => #localName q | CompNameExpr e => "{ " ^ fmtExpr e ^ " }") ^
        " { " ^ (case content of SOME e => fmtExpr e | NONE => "") ^ " }"

  and fmtUpdate (u : update_expr) : string =
    case u of
      UpdInsert {source, pos, target} =>
        let
          val posStr =
            case pos of
              InsertInto => "into"
            | InsertFirst => "as first into"
            | InsertLast => "as last into"
            | InsertBefore => "before"
            | InsertAfter => "after"
        in
          "(insert nodes " ^ fmtExpr source ^ " " ^ posStr ^ " " ^ fmtExpr target ^ ")"
        end
    | UpdDelete e => "(delete nodes " ^ fmtExpr e ^ ")"
    | UpdReplaceNode {target, replacement} =>
        "(replace node " ^ fmtExpr target ^ " with " ^ fmtExpr replacement ^ ")"
    | UpdReplaceValue {target, replacement} =>
        "(replace value of node " ^ fmtExpr target ^ " with " ^ fmtExpr replacement ^ ")"
    | UpdRename {target, newName} =>
        "(rename node " ^ fmtExpr target ^ " as " ^ fmtExpr newName ^ ")"
    | UpdTransform {copies, modify, ret} =>
        "(copy " ^ String.concatWith ", " (List.map (fn (v, e) => fmtVarQName v ^ " := " ^ fmtExpr e) copies) ^
        " modify " ^ fmtExpr modify ^ " return " ^ fmtExpr ret ^ ")"
    | UpdTransformWith {source, modify} =>
        "(" ^ fmtExpr source ^ " transform with { " ^ fmtExpr modify ^ " })"

  and fmtFTRange (r : ft_range) : string =
    case r of
      FTExactly e => "exactly " ^ fmtExpr e
    | FTAtLeast e => "at least " ^ fmtExpr e
    | FTAtMost e => "at most " ^ fmtExpr e
    | FTFromTo (a, b) => "from " ^ fmtExpr a ^ " to " ^ fmtExpr b

  and fmtFTStopSpec (sp : ft_stop_spec) : string =
    case sp of
      FTStopDefault => "default"
    | FTStopNone => "()"
    | FTStopWordsList ws => "(" ^ String.concatWith ", " (List.map quoteStr ws) ^ ")"
    | FTStopAt u => "at " ^ quoteStr u
    | FTStopUnion (base, ws) => fmtFTStopSpec base ^ " union (" ^ String.concatWith ", " (List.map quoteStr ws) ^ ")"
    | FTStopExcept (base, ws) => fmtFTStopSpec base ^ " except (" ^ String.concatWith ", " (List.map quoteStr ws) ^ ")"

  and fmtFTMatchOpt (opt : ft_match_opt) : string =
    case opt of
      FTCase FTCaseInsensitive => "using case insensitive"
    | FTCase FTCaseSensitive => "using case sensitive"
    | FTCase FTLowercase => "using lowercase"
    | FTCase FTUppercase => "using uppercase"
    | FTDiacritics true => "using diacritics sensitive"
    | FTDiacritics false => "using diacritics insensitive"
    | FTStemming true => "using stemming"
    | FTStemming false => "using no stemming"
    | FTWildcards true => "using wildcards"
    | FTWildcards false => "using no wildcards"
    | FTLanguage lang => "using language " ^ quoteStr lang
    | FTStopWords FTStopNone => "using no stop words"
    | FTStopWords sp => "using stop words " ^ fmtFTStopSpec sp
    | FTThesaurus FTThesaurusNone => "using no thesaurus"
    | FTThesaurus FTThesaurusDefault => "using thesaurus default"
    | FTThesaurus (FTThesaurusUri {uri, relationship, levels}) =>
        "using thesaurus at " ^ quoteStr uri ^
        (case relationship of SOME r => " relationship " ^ quoteStr r | NONE => "") ^
        (case levels of SOME l => " " ^ fmtFTRange l ^ " levels" | NONE => "")

  and fmtFTPosFilter (f : ft_pos_filter) : string =
    case f of
      FTOrdered => "ordered"
    | FTWindow {size, unit} => "window " ^ fmtExpr size ^ " " ^ fmtFTUnit unit
    | FTDistance {range, unit} => "distance " ^ fmtFTRange range ^ " " ^ fmtFTUnit unit
    | FTSameScope u => "same " ^ (if u = FTSentencesUnit then "sentence" else "paragraph")
    | FTDiffScope u => "different " ^ (if u = FTSentencesUnit then "sentence" else "paragraph")
    | FTAtStart => "at start"
    | FTAtEnd => "at end"
    | FTEntireContent => "entire content"

  and fmtFTSelection (sel : ft_selection) : string =
    case sel of
      FTOr ss => "(" ^ String.concatWith " ftor " (List.map fmtFTSelection ss) ^ ")"
    | FTAnd ss => "(" ^ String.concatWith " ftand " (List.map fmtFTSelection ss) ^ ")"
    | FTMildNot (a, b) => "(" ^ fmtFTSelection a ^ " not in " ^ fmtFTSelection b ^ ")"
    | FTNot a => "(ftnot " ^ fmtFTSelection a ^ ")"
    | FTPrimary {body, weight, options} =>
        let
          val bStr =
            case body of
              FTGroup inner => "(" ^ fmtFTSelection inner ^ ")"
            | FTWords {expr, anyAll, times} =>
                let
                  val eStr =
                    case stripSpan expr of
                      ELit (LitStr s) => quoteStr s
                    | _ => "{ " ^ fmtExpr expr ^ " }"
                  val aaStr = if anyAll = FTAny then "" else " " ^ fmtFTAnyAll anyAll
                  val tStr = case times of SOME r => " occurs " ^ fmtFTRange r ^ " times" | NONE => ""
                in
                  eStr ^ aaStr ^ tStr
                end
          val optStr =
            if null options then ""
            else " " ^ String.concatWith " " (List.map fmtFTMatchOpt options)
          val wStr =
            case weight of SOME w => " weight { " ^ fmtExpr w ^ " }" | NONE => ""
        in
          bStr ^ optStr ^ wStr
        end
    | FTPosFilter {inner, filters} =>
        "(" ^ fmtFTSelection inner ^ " " ^ String.concatWith " " (List.map fmtFTPosFilter filters) ^ ")"

  fun fmtPrologDecl (d : prolog_decl) : string =
    case d of
      DeclDefaultElementNs u => "declare default element namespace " ^ quoteStr u ^ ";"
    | DeclDefaultFunctionNs u => "declare default function namespace " ^ quoteStr u ^ ";"
    | DeclNamespace (p, u) => "declare namespace " ^ p ^ " = " ^ quoteStr u ^ ";"
    | DeclBoundarySpace BoundaryPreserve => "declare boundary-space preserve;"
    | DeclBoundarySpace BoundaryStrip => "declare boundary-space strip;"
    | DeclDefaultCollation u => "declare default collation " ^ quoteStr u ^ ";"
    | DeclBaseUri u => "declare base-uri " ^ quoteStr u ^ ";"
    | DeclConstruction ConstPreserve => "declare construction preserve;"
    | DeclConstruction ConstStrip => "declare construction strip;"
    | DeclOrdering ModeOrdered => "declare ordering ordered;"
    | DeclOrdering ModeUnordered => "declare ordering unordered;"
    | DeclEmptyOrder EmptyGreatest => "declare default order empty greatest;"
    | DeclEmptyOrder EmptyLeast => "declare default order empty least;"
    | DeclCopyNamespaces {preserve, inherit} =>
        "declare copy-namespaces " ^ (if preserve then "preserve" else "no-preserve") ^ ", " ^
        (if inherit then "inherit" else "no-inherit") ^ ";"
    | DeclDecimalFormat {name, props} =>
        "declare " ^
        (case name of NONE => "default decimal-format" | SOME q => "decimal-format " ^ fmtElemQName q) ^
        String.concat (List.map (fn (k, v) => " " ^ k ^ " = " ^ quoteStr v) props) ^ ";"
    | DeclImportSchema {prefix, defaultElem, targetNs, locations} =>
        "import schema " ^
        (case (prefix, defaultElem) of
           (SOME p, _) => "namespace " ^ p ^ " = "
         | (NONE, true) => "default element namespace "
         | _ => "") ^
        quoteStr targetNs ^
        (if null locations then "" else " at " ^ String.concatWith ", " (List.map quoteStr locations)) ^ ";"
    | DeclImportModule {prefix, targetNs, locations} =>
        "import module " ^
        (case prefix of SOME p => "namespace " ^ p ^ " = " | NONE => "") ^
        quoteStr targetNs ^
        (if null locations then "" else " at " ^ String.concatWith ", " (List.map quoteStr locations)) ^ ";"
    | DeclContextItem {itemType, value, external} =>
        "declare context item" ^
        (case itemType of SOME it => " as " ^ fmtItemType it | NONE => "") ^
        (if external then
           " external" ^ (case value of SOME e => " := " ^ fmtExpr e | NONE => "")
         else
           " := " ^ (case value of SOME e => fmtExpr e | NONE => "()")) ^ ";"
    | DeclOption {name, value} =>
        "declare option " ^ fmtQName name ^ " " ^ quoteStr value ^ ";"
    | DeclVar {annotations, name, varType, value, external} =>
        "declare " ^ fmtAnnotations annotations ^ "variable " ^ fmtVarQName name ^ fmtOptType varType ^
        (if external then
           " external" ^ (case value of SOME e => " := " ^ fmtExpr e | NONE => "")
         else
           " := " ^ (case value of SOME e => fmtExpr e | NONE => "()")) ^ ";"
    | DeclFunc {annotations, name, params, retType, body, external} =>
        "declare " ^ fmtAnnotations annotations ^ "function " ^ fmtFuncQName name ^ "(" ^
        String.concatWith ", " (List.map (fn (v, vt) => fmtVarQName v ^ fmtOptType vt) params) ^
        ")" ^ fmtOptType retType ^
        (if external then " external;"
         else " { " ^ (case body of SOME b => fmtExpr b | NONE => "") ^ " };")

  fun printModule ({version, kind} : query_module) : string =
    let
      val verStr =
        case version of
          NONE => ""
        | SOME {version = vOpt, encoding = eOpt} =>
            "xquery" ^
            (case vOpt of SOME v => " version " ^ quoteStr v | NONE => "") ^
            (case eOpt of SOME e => " encoding " ^ quoteStr e | NONE => "") ^ ";\n"
    in
      case kind of
        MainModule {prolog, body} =>
          verStr ^
          String.concat (List.map (fn d => fmtPrologDecl d ^ "\n") prolog) ^
          fmtExpr body
      | LibraryModule {prefix, targetNs, prolog} =>
          verStr ^
          "module namespace " ^ prefix ^ " = " ^ quoteStr targetNs ^ ";\n" ^
          String.concat (List.map (fn d => fmtPrologDecl d ^ "\n") prolog)
    end
end
