(* XPath 3.1 AST, standard namespaces, sequence types and structured errors
   (docs/plans/lib/xml-part2.md, M6). *)

structure XPathAst =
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

  val collationCodepoint =
    "http://www.w3.org/2005/xpath-functions/collation/codepoint"
  val collationHtmlAscii =
    "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"
  val collationUcaPrefix =
    "http://www.w3.org/2013/collation/UCA"

  exception XPathError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  fun errorQName (localName : string) : XmlName.qname =
    {uri = SOME errNs, localName = localName, prefix = SOME "err"}

  fun fail (code : string, message : string, span : XmlPos.span option) : 'a =
    raise XPathError {code = errorQName code, message = message, span = span}

  fun failQ (code : XmlName.qname, message : string, span : XmlPos.span option) : 'a =
    raise XPathError {code = code, message = message, span = span}

  datatype occurrence =
      OccZero
    | OccOne
    | OccOpt
    | OccStar
    | OccPlus

  datatype template_part =
      TemplateLit of string
    | TemplateExpr of string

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

  fun isReverseAxis ax =
    case ax of
      AxisParent => true
    | AxisAncestor => true
    | AxisPrecedingSibling => true
    | AxisPreceding => true
    | AxisAncestorOrSelf => true
    | _ => false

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

  datatype name_test =
      WildAny
    | WildLocal of string
    | WildUri of string option
    | ExactQName of XmlName.qname

  datatype kind_test =
      AnyKind
    | TextKind
    | CommentKind
    | NamespaceKind
    | PIKind of string option
    | DocumentKind of kind_test option
    | ElementKind of {
        name : XmlName.qname option,
        typeName : XmlName.qname option,
        nillable : bool
      }
    | AttributeKind of {
        name : XmlName.qname option,
        typeName : XmlName.qname option
      }
    | SchemaElementKind of XmlName.qname
    | SchemaAttributeKind of XmlName.qname

  datatype node_test =
      NameTest of name_test
    | KindTest of kind_test

  datatype item_type =
      ItemAny
    | ItemAtomic of XmlName.qname
    | ItemKind of kind_test
    | ItemFunctionAny
    | ItemFunction of {
        params : (item_type * occurrence) list,
        ret : item_type * occurrence
      }
    | ItemMapAny
    | ItemMap of {
        key : XmlName.qname,
        value : item_type * occurrence
      }
    | ItemArrayAny
    | ItemArray of (item_type * occurrence)

  type sequence_type = item_type * occurrence

  type single_type = {
    typeName : XmlName.qname,
    optional : bool
  }

  datatype val_cmp = VEq | VNe | VLt | VLe | VGt | VGe
  datatype gen_cmp = GEq | GNe | GLt | GLe | GGt | GGe
  datatype node_cmp = NodeIs | NodeBefore | NodeAfter
  datatype arith_op = OpAdd | OpSub | OpMul | OpDiv | OpIdiv | OpMod
  datatype comb_op = CombUnion | CombIntersect | CombExcept

  datatype expr =
      ESeq of expr list
    | EFor of (XmlName.qname * expr) list * expr
    | ELet of (XmlName.qname * expr) list * expr
    | EQuant of bool * (XmlName.qname * expr) list * expr
    | EIf of expr * expr * expr
    | EOr of expr * expr
    | EAnd of expr * expr
    | EValueCmp of val_cmp * expr * expr
    | EGenCmp of gen_cmp * expr * expr
    | ENodeCmp of node_cmp * expr * expr
    | EStrConcat of expr * expr
    | ERange of expr * expr
    | EArith of arith_op * expr * expr
    | ECombine of comb_op * expr * expr
    | EInstanceOf of expr * sequence_type
    | ETreatAs of expr * sequence_type
    | ECastableAs of expr * single_type
    | ECastAs of expr * single_type
    | EArrow of expr * arrow_target * arg list
    | EUnary of bool * expr
    | ESimpleMap of expr * expr
    | EPath of expr list
    | ERoot
    | EStep of {axis : axis, test : node_test, preds : expr list}
    | EPostfix of expr * postfix list
    | EUnaryLookup of lookup_key
    | EVar of XmlName.qname
    | EContextItem
    | ELitInt of IntInf.int
    | ELitDec of XdmDecimal.decimal
    | ELitDbl of real
    | ELitStr of string
    | ECall of XmlName.qname * arg list
    | EFuncRef of XmlName.qname * int
    | EInlineFunc of {
        params : (XmlName.qname * sequence_type option) list,
        ret : sequence_type option,
        body : expr
      }
    | EMapCtor of (expr * expr) list
    | EArraySquare of expr list
    | EArrayCurly of expr option
    | ESpanned of expr * XmlPos.span

  and arg =
      ArgExpr of expr
    | ArgPlaceholder

  and arrow_target =
      ArrowQName of XmlName.qname
    | ArrowVar of XmlName.qname
    | ArrowExprTarget of expr

  and lookup_key =
      LKNCName of string
    | LKInt of IntInf.int
    | LKWild
    | LKExpr of expr

  and postfix =
      PPred of expr
    | PCall of arg list
    | PLookup of lookup_key
end
