(* XQuery 3.1, XQuery Update Facility 3.0, and XPath/XQuery Full Text 3.0
   shared AST, standard namespaces, and structured diagnostics
   (docs/plans/lib/xml-part2.md, M8-M9). *)

structure XQueryAst =
struct
  val xmlNs = XmlName.xmlNamespace
  val xsNs = XdmAtomic.xsNamespace
  val fnNs = "http://www.w3.org/2005/xpath-functions"
  val mathNs = "http://www.w3.org/2005/xpath-functions/math"
  val mapNs = "http://www.w3.org/2005/xpath-functions/map"
  val arrayNs = "http://www.w3.org/2005/xpath-functions/array"
  val errNs = "http://www.w3.org/2005/xqt-errors"
  val outputNs = "http://www.w3.org/2010/xslt-xquery-serialization"
  val localNs = "http://www.w3.org/2005/xquery-local-functions"
  val xqxNs = "http://www.w3.org/2005/XQueryX"
  val xqxufNs = "http://www.w3.org/2007/xquery-update-10"
  val xqxftNs = "http://www.w3.org/2007/xpath-full-text"
  val collationCodepoint =
    "http://www.w3.org/2005/xpath-functions/collation/codepoint"

  exception XQueryError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  fun errorQName (localName : string) : XmlName.qname =
    {uri = SOME errNs, localName = localName, prefix = SOME "err"}

  fun fail (code : string, message : string, span : XmlPos.span option) : 'a =
    raise XQueryError {code = errorQName code, message = message, span = span}

  fun failQ (code : XmlName.qname, message : string, span : XmlPos.span option) : 'a =
    raise XQueryError {code = code, message = message, span = span}

  fun fromXPathError (ex : exn) : exn =
    case ex of
      XQueryError _ => ex
    | XPath.XPathError {code, message, span} =>
        XQueryError {code = code, message = message, span = span}
    | XdmAtomic.CastError {code, message} =>
        XQueryError {code = errorQName code, message = message, span = NONE}
    | XdmSerialize.SerializationError {code, message} =>
        XQueryError {code = errorQName code, message = message, span = NONE}
    | Xsd.SchemaError {code, message, span} =>
        XQueryError {code = errorQName code, message = message, span = span}
    | _ => ex

  type version_decl = {
    version : string option,
    encoding : string option
  }

  datatype boundary_space = BoundaryPreserve | BoundaryStrip
  datatype construction_mode = ConstPreserve | ConstStrip
  datatype ordering_mode = ModeOrdered | ModeUnordered
  datatype empty_order = EmptyGreatest | EmptyLeast

  type copy_ns_mode = {
    preserve : bool,
    inherit : bool
  }

  datatype literal =
      LitInt of IntInf.int
    | LitDec of XdmDecimal.decimal
    | LitDbl of real
    | LitStr of string

  type annotation = {
    name : XmlName.qname,
    args : literal list
  }

  type decimal_format_decl = {
    name : XmlName.qname option,
    props : (string * string) list
  }

  datatype axis =
      AxisChild
    | AxisDescendant
    | AxisAttribute
    | AxisSelf
    | AxisDescendantOrSelf
    | AxisFollowingSibling
    | AxisFollowing
    | AxisNamespace
    | AxisParent
    | AxisAncestor
    | AxisPrecedingSibling
    | AxisPreceding
    | AxisAncestorOrSelf

  fun axisName ax =
    case ax of
      AxisChild => "child"
    | AxisDescendant => "descendant"
    | AxisAttribute => "attribute"
    | AxisSelf => "self"
    | AxisDescendantOrSelf => "descendant-or-self"
    | AxisFollowingSibling => "following-sibling"
    | AxisFollowing => "following"
    | AxisNamespace => "namespace"
    | AxisParent => "parent"
    | AxisAncestor => "ancestor"
    | AxisPrecedingSibling => "preceding-sibling"
    | AxisPreceding => "preceding"
    | AxisAncestorOrSelf => "ancestor-or-self"

  fun axisFromName s =
    case s of
      "child" => SOME AxisChild
    | "descendant" => SOME AxisDescendant
    | "attribute" => SOME AxisAttribute
    | "self" => SOME AxisSelf
    | "descendant-or-self" => SOME AxisDescendantOrSelf
    | "following-sibling" => SOME AxisFollowingSibling
    | "following" => SOME AxisFollowing
    | "namespace" => SOME AxisNamespace
    | "parent" => SOME AxisParent
    | "ancestor" => SOME AxisAncestor
    | "preceding-sibling" => SOME AxisPrecedingSibling
    | "preceding" => SOME AxisPreceding
    | "ancestor-or-self" => SOME AxisAncestorOrSelf
    | _ => NONE

  fun isReverseAxis ax =
    case ax of
      AxisParent => true
    | AxisAncestor => true
    | AxisPrecedingSibling => true
    | AxisPreceding => true
    | AxisAncestorOrSelf => true
    | _ => false

  datatype name_test =
      WildAny
    | WildLocal of string
    | WildUri of string option
    | ExactQName of XmlName.qname

  datatype node_test =
      NameTest of name_test
    | KindTest of XPathEval.kind_test

  datatype bin_op =
      OpOr | OpAnd
    | OpValEq | OpValNe | OpValLt | OpValLe | OpValGt | OpValGe
    | OpGenEq | OpGenNe | OpGenLt | OpGenLe | OpGenGt | OpGenGe
    | OpNodeIs | OpNodeBefore | OpNodeAfter
    | OpConcat
    | OpRange
    | OpAdd | OpSub | OpMul | OpDiv | OpIDiv | OpMod
    | OpUnion | OpIntersect | OpExcept

  datatype unary_op = UPlus | UMinus

  datatype val_mode = ValStrict | ValLax | ValType of XmlName.qname

  datatype insert_pos =
      InsertInto
    | InsertFirst
    | InsertLast
    | InsertBefore
    | InsertAfter

  datatype ft_unit = FTWordsUnit | FTSentencesUnit | FTParagraphsUnit
  datatype ft_anyall = FTAny | FTAll | FTAnyWord | FTAllWords | FTPhrase
  datatype ft_case_opt =
      FTCaseInsensitive
    | FTCaseSensitive
    | FTLowercase
    | FTUppercase

  datatype ft_stop_spec =
      FTStopDefault
    | FTStopNone
    | FTStopWordsList of string list
    | FTStopAt of string
    | FTStopUnion of ft_stop_spec * string list
    | FTStopExcept of ft_stop_spec * string list

  datatype path_root =
      PathRelative
    | PathSlash
    | PathSlashSlash

  datatype expr =
      ELit of literal
    | EVar of XmlName.qname
    | EContextItem
    | ESeq of expr list
    | EFlwor of {
        clauses : flwor_clause list,
        ret : expr
      }
    | EQuant of {
        every : bool,
        bindings : (XmlName.qname * XPathEval.sequence_type option * expr) list,
        sat : expr
      }
    | EIf of {
        cond : expr,
        thenE : expr,
        elseE : expr
      }
    | ESwitch of {
        expr : expr,
        cases : (expr list * expr) list,
        default : expr
      }
    | ETypeswitch of {
        expr : expr,
        cases : {
          var : XmlName.qname option,
          types : XPathEval.sequence_type list,
          body : expr
        } list,
        default : {
          var : XmlName.qname option,
          body : expr
        }
      }
    | ETryCatch of {
        body : expr,
        catches : {
          codes : name_test list,
          body : expr
        } list
      }
    | EValidate of {
        mode : val_mode,
        expr : expr
      }
    | EOrdered of expr
    | EUnordered of expr
    | EBinOp of bin_op * expr * expr
    | EUnary of unary_op * expr
    | ESimpleMap of expr * expr
    | ERoot
    | EPath of expr list
    | EStep of {
        axis : axis,
        test : node_test,
        preds : expr list
      }
    | EPostfix of expr * postfix_op list
    | EUnaryLookup of lookup_key
    | EArrow of {
        base : expr,
        target : arrow_target,
        args : call_arg list
      }
    | ECall of {
        name : XmlName.qname,
        args : call_arg list
      }
    | ENamedFuncRef of {
        name : XmlName.qname,
        arity : int
      }
    | EInlineFunc of {
        annotations : annotation list,
        params : (XmlName.qname * XPathEval.sequence_type option) list,
        retType : XPathEval.sequence_type option,
        body : expr
      }
    | EMapCtor of (expr * expr) list
    | EArraySquare of expr list
    | EArrayCurly of expr
    | EInstanceOf of expr * XPathEval.sequence_type
    | ETreatAs of expr * XPathEval.sequence_type
    | ECastableAs of expr * XmlName.qname * bool
    | ECastAs of expr * XmlName.qname * bool
    | EDirElem of dir_elem
    | EDirComment of string
    | EDirPI of {target : string, data : string}
    | ECompCtor of comp_ctor
    | EStringCtor of str_ctor_part list
    | EUpdate of update_expr
    | EFTContains of {
        source : expr,
        selection : ft_selection,
        ignore : expr option
      }
    | ESpanned of expr * XmlPos.span

  and postfix_op =
      PPred of expr
    | PCall of call_arg list
    | PLookup of lookup_key

  and lookup_key =
      LKNCName of string
    | LKInt of IntInf.int
    | LKExpr of expr
    | LKWild

  and call_arg =
      ArgExpr of expr
    | ArgPlaceholder

  and arrow_target =
      ArrowQName of XmlName.qname
    | ArrowVar of XmlName.qname
    | ArrowExpr of expr

  and flwor_clause =
      ForClause of {
        var : XmlName.qname,
        varType : XPathEval.sequence_type option,
        allowingEmpty : bool,
        posVar : XmlName.qname option,
        scoreVar : XmlName.qname option,
        expr : expr
      } list
    | LetClause of {
        var : XmlName.qname option,
        varType : XPathEval.sequence_type option,
        scoreVar : XmlName.qname option,
        expr : expr
      } list
    | WindowClause of {
        tumbling : bool,
        var : XmlName.qname,
        varType : XPathEval.sequence_type option,
        expr : expr,
        startCond : {
          curItem : XmlName.qname option,
          posVar : XmlName.qname option,
          prevItem : XmlName.qname option,
          nextItem : XmlName.qname option,
          whenExpr : expr
        },
        endCond : {
          only : bool,
          curItem : XmlName.qname option,
          posVar : XmlName.qname option,
          prevItem : XmlName.qname option,
          nextItem : XmlName.qname option,
          whenExpr : expr
        } option
      }
    | WhereClause of expr
    | GroupByClause of {
        var : XmlName.qname,
        varType : XPathEval.sequence_type option,
        initExpr : expr option,
        collation : string option
      } list
    | OrderByClause of {
        stable : bool,
        specs : {
          expr : expr,
          ascending : bool,
          emptyOrder : empty_order option,
          collation : string option
        } list
      }
    | CountClause of XmlName.qname

  and dir_attr_part =
      DirAttrText of string
    | DirAttrExpr of expr

  and dir_content =
      DirText of string
    | DirElem of dir_elem
    | DirComment of string
    | DirPI of {target : string, data : string}
    | DirCData of string
    | DirEnclosed of expr

  and comp_name =
      CompNameStatic of XmlName.qname
    | CompNameExpr of expr

  and comp_ctor =
      CompDoc of expr
    | CompElem of {name : comp_name, content : expr option}
    | CompAttr of {name : comp_name, content : expr option}
    | CompNs of {prefix : comp_name, uri : expr}
    | CompText of expr
    | CompComment of expr
    | CompPI of {target : comp_name, content : expr option}

  and str_ctor_part =
      StrCtorChars of string
    | StrCtorInterp of expr option

  and update_expr =
      UpdInsert of {source : expr, pos : insert_pos, target : expr}
    | UpdDelete of expr
    | UpdReplaceNode of {target : expr, replacement : expr}
    | UpdReplaceValue of {target : expr, replacement : expr}
    | UpdRename of {target : expr, newName : expr}
    | UpdTransform of {
        copies : (XmlName.qname * expr) list,
        modify : expr,
        ret : expr
      }
    | UpdTransformWith of {
        source : expr,
        modify : expr
      }

  and ft_range =
      FTExactly of expr
    | FTAtLeast of expr
    | FTAtMost of expr
    | FTFromTo of expr * expr

  and ft_thesaurus_spec =
      FTThesaurusNone
    | FTThesaurusDefault
    | FTThesaurusUri of {
        uri : string,
        relationship : string option,
        levels : ft_range option
      }

  and ft_match_opt =
      FTCase of ft_case_opt
    | FTDiacritics of bool
    | FTStemming of bool
    | FTWildcards of bool
    | FTLanguage of string
    | FTStopWords of ft_stop_spec
    | FTThesaurus of ft_thesaurus_spec

  and ft_pos_filter =
      FTOrdered
    | FTWindow of {size : expr, unit : ft_unit}
    | FTDistance of {range : ft_range, unit : ft_unit}
    | FTSameScope of ft_unit
    | FTDiffScope of ft_unit
    | FTAtStart
    | FTAtEnd
    | FTEntireContent

  and ft_primary_body =
      FTWords of {
        expr : expr,
        anyAll : ft_anyall,
        times : ft_range option
      }
    | FTGroup of ft_selection

  and ft_selection =
      FTOr of ft_selection list
    | FTAnd of ft_selection list
    | FTMildNot of ft_selection * ft_selection
    | FTNot of ft_selection
    | FTPrimary of {
        body : ft_primary_body,
        weight : expr option,
        options : ft_match_opt list
      }
    | FTPosFilter of {
        inner : ft_selection,
        filters : ft_pos_filter list
      }

  withtype dir_elem = {
    name : XmlName.qname,
    nsDecls : (string option * string) list,
    attrs : {name : XmlName.qname, parts : dir_attr_part list} list,
    content : dir_content list
  }

  datatype prolog_decl =
      DeclDefaultElementNs of string
    | DeclDefaultFunctionNs of string
    | DeclNamespace of string * string
    | DeclBoundarySpace of boundary_space
    | DeclDefaultCollation of string
    | DeclBaseUri of string
    | DeclConstruction of construction_mode
    | DeclOrdering of ordering_mode
    | DeclEmptyOrder of empty_order
    | DeclCopyNamespaces of copy_ns_mode
    | DeclDecimalFormat of decimal_format_decl
    | DeclImportSchema of {
        prefix : string option,
        defaultElem : bool,
        targetNs : string,
        locations : string list
      }
    | DeclImportModule of {
        prefix : string option,
        targetNs : string,
        locations : string list
      }
    | DeclContextItem of {
        itemType : XPathEval.item_type option,
        value : expr option,
        external : bool
      }
    | DeclOption of {
        name : XmlName.qname,
        value : string
      }
    | DeclVar of {
        annotations : annotation list,
        name : XmlName.qname,
        varType : XPathEval.sequence_type option,
        value : expr option,
        external : bool
      }
    | DeclFunc of {
        annotations : annotation list,
        name : XmlName.qname,
        params : (XmlName.qname * XPathEval.sequence_type option) list,
        retType : XPathEval.sequence_type option,
        body : expr option,
        external : bool
      }

  datatype module_kind =
      MainModule of {
        prolog : prolog_decl list,
        body : expr
      }
    | LibraryModule of {
        prefix : string,
        targetNs : string,
        prolog : prolog_decl list
      }

  type query_module = {
    version : version_decl option,
    kind : module_kind
  }

  fun stripSpan (ESpanned (e, _)) = stripSpan e
    | stripSpan e = e

  fun isUpdatingAnnotation (ann : annotation) : bool =
    #localName (#name ann) = "updating" andalso
    (case #uri (#name ann) of
       NONE => true
     | SOME u => u = fnNs orelse u = xqxufNs orelse u = "http://www.w3.org/2012/xquery")

  fun isPrivateAnnotation (ann : annotation) : bool =
    #localName (#name ann) = "private" andalso
    (case #uri (#name ann) of
       NONE => true
     | SOME u => u = fnNs orelse u = "http://www.w3.org/2012/xquery")

  fun hasUpdatingAnn (anns : annotation list) : bool =
    List.exists isUpdatingAnnotation anns

  fun hasPrivateAnn (anns : annotation list) : bool =
    List.exists isPrivateAnnotation anns
end
