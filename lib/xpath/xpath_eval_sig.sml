(* Shared XPath 3.1 typing, coercion, comparison, collation, axis and F&O 3.1
   built-in dispatch core reused by `lib/xsd`, `lib/xquery` and `lib/xslt`.

   Exposes the exact XPath 3.1 sequence-type representation and matching,
   atomization (`fn:data`), effective boolean value (`fn:boolean`), value and
   general comparisons, `fn:deep-equal`, forward document-order deduplication,
   built-in collations, all 13 XPath axes, `SequenceType` parsing, and direct
   F&O 3.1 built-in function invocation.

   Area: XML and Web *)
signature XPATH_EVAL =
sig
  (* Cardinality indicator of an XPath 3.1 `SequenceType`. *)
  datatype occurrence =
      OccZero (* `empty-sequence()` *)
    | OccOne  (* exactly one item *)
    | OccOpt  (* `?`: zero or one item *)
    | OccStar (* `*`: zero or more items *)
    | OccPlus (* `+`: one or more items *)

  (* Node kind test matching XDM 3.1 nodes by kind, name, target or type. *)
  datatype kind_test =
      AnyKind                                    (* `node()` *)
    | TextKind                                   (* `text()` *)
    | CommentKind                                (* `comment()` *)
    | NamespaceKind                              (* `namespace-node()` *)
    | PIKind of string option                    (* `processing-instruction(target?)` *)
    | DocumentKind of kind_test option           (* `document-node(element(...)?)` *)
    | ElementKind of {
        name : XmlName.qname option,             (* optional expanded element name *)
        typeName : XmlName.qname option,         (* optional XSD type annotation *)
        nillable : bool                          (* whether nilled elements match *)
      }
    | AttributeKind of {
        name : XmlName.qname option,             (* optional expanded attribute name *)
        typeName : XmlName.qname option          (* optional XSD type annotation *)
      }
    | SchemaElementKind of XmlName.qname         (* `schema-element(name)` *)
    | SchemaAttributeKind of XmlName.qname       (* `schema-attribute(name)` *)

  (* An XPath 3.1 `ItemType` matching individual XDM items. *)
  datatype item_type =
      ItemAny                                    (* `item()` *)
    | ItemAtomic of XmlName.qname                (* atomic or union type name *)
    | ItemKind of kind_test                      (* node kind test *)
    | ItemFunctionAny                            (* wildcard function item type *)
    | ItemFunction of {
        params : (item_type * occurrence) list,  (* parameter sequence types *)
        ret : item_type * occurrence             (* return sequence type *)
      }
    | ItemMapAny                                 (* wildcard map item type *)
    | ItemMap of {
        key : XmlName.qname,                     (* map key atomic type *)
        value : item_type * occurrence           (* map value sequence type *)
      }
    | ItemArrayAny                               (* wildcard array item type *)
    | ItemArray of (item_type * occurrence)      (* `array(memberType)` *)

  (* An XPath 3.1 `SequenceType` pairing an `item_type` with an `occurrence`. *)
  type sequence_type = item_type * occurrence

  (* `matchItemType (ty, item)` reports whether `item` is an instance of `ty`.

     Example: `matchItemType (ItemAtomic {uri = SOME XdmAtomic.xsNamespace, localName = "decimal", prefix = SOME "xs"}, Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "42")))` *)
  val matchItemType : item_type * Xdm.item -> bool

  (* `matchSequenceType (st, seq)` reports whether `seq` matches `st`. *)
  val matchSequenceType : sequence_type * Xdm.seq -> bool

  (* `coerceSequenceType (st, seq)` applies XPath 3.1 function conversion rules
     (atomization, untypedAtomic casting, type promotion, function coercion) to `seq`.

     Raises: `XPath.XPathError` (`XPTY0004`, `FORG0001`) if `seq` cannot be coerced. *)
  val coerceSequenceType : sequence_type * Xdm.seq -> Xdm.seq

  (* `atomize seq` returns the XDM 3.1 atomized atomic list of `seq` (`fn:data`).

     Flattens nested arrays and raises `FOTY0013` on maps or function items.

     Raises: `XPath.XPathError` (`FOTY0013`) if `seq` contains a map or function item. *)
  val atomize : Xdm.seq -> XdmAtomic.atomic list

  (* `ebv seq` computes the XPath 3.1 Effective Boolean Value of `seq` (`fn:boolean`).

     Raises: `XPath.XPathError` (`FORG0006`) if `seq` has no defined EBV.

     Example: `ebv (Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, "hi")))) andalso not (ebv Xdm.empty)` *)
  val ebv : Xdm.seq -> bool

  (* `stringValueOfItem item` returns the XPath 3.1 string value of `item`.

     Raises: `XPath.XPathError` (`FOTY0014`) on maps, arrays or function items. *)
  val stringValueOfItem : Xdm.item -> string

  (* `valueCompare cmp (opName, a, b)` evaluates XPath value comparison
     (`"eq"`, `"ne"`, `"lt"`, `"le"`, `"gt"`, `"ge"`) under collation `cmp`.

     Raises: `XPath.XPathError` (`XPTY0004`, `XPST0003`) on incompatible types or unknown operator. *)
  val valueCompare : (string * string -> order) -> string * XdmAtomic.atomic * XdmAtomic.atomic -> bool

  (* `generalCompare cmp (opName, s1, s2)` evaluates existential XPath general
     comparison (`"="`, `"!="`, `"<"`, `"<="`, `">"`, `">="`) under collation `cmp`.

     Raises: `XPath.XPathError` (`XPTY0004`, `FORG0001`, `XPST0003`) on invalid casts or types. *)
  val generalCompare : (string * string -> order) -> string * Xdm.seq * Xdm.seq -> bool

  (* `deepEqual cmp (s1, s2)` implements F&O 3.1 `fn:deep-equal` under collation `cmp`.

     Raises: `XPath.XPathError` (`FOTY0015`) if either sequence contains a non-map/array function item. *)
  val deepEqual : (string * string -> order) -> Xdm.seq * Xdm.seq -> bool

  (* `sortDocumentOrder nodes` sorts `nodes` into strictly increasing forward
     document order, eliminating duplicate node identities. *)
  val sortDocumentOrder : Xdm.node list -> Xdm.node list

  (* `compareWithCollation uri` returns the string comparator for built-in
     Codepoint, HTML ASCII case-insensitive, or UCA collation URI `uri`.

     Raises: `XPath.XPathError` (`FOCH0002`) if `uri` is unrecognized.

     Example: `compareWithCollation "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive" ("AbC", "abc") = EQUAL` *)
  val compareWithCollation : string -> string * string -> order

  (* `callBuiltin {name, args, ctx}` invokes built-in F&O 3.1 function `name`
     with `args` under `ctx`, returning `NONE` if no built-in matches `(name, length args)`.

     Raises: `XPath.XPathError` on F&O runtime or type errors. *)
  val callBuiltin : {
    name : XmlName.qname,
    args : Xdm.seq list,
    ctx : XPath.dynamic_context
  } -> Xdm.seq option

  (* `lookupBuiltin (name, arity)` looks up built-in F&O 3.1 function `name#arity`. *)
  val lookupBuiltin : XmlName.qname * int -> (XPath.dynamic_context * Xdm.seq list -> Xdm.seq) option

  (* `parseSequenceType (resolveNs, src)` parses an XPath 3.1 `SequenceType`
     string such as `"xs:integer*"` or `"element(item)*"` using prefix resolver `resolveNs`.

     Raises: `XPath.XPathError` (`XPST0003`, `XPST0081`) on syntax or prefix errors.

     Example: `#2 (parseSequenceType (fn _ => NONE, "xs:string+")) = OccPlus` *)
  val parseSequenceType : (string -> string option) * string -> sequence_type

  (* `evaluateAxis (axisName, node)` returns all nodes along XPath axis `axisName`
     from `node` in axis proximity order (reverse document order for reverse axes).

     Raises: `XPath.XPathError` (`XPST0003`) if `axisName` is not one of the 13 XPath axes. *)
  val evaluateAxis : string * Xdm.node -> Xdm.node list

  (* A parsed piece of an Attribute Value Template (AVT) or Text Value Template (TVT). *)
  datatype template_part =
      TemplateLit of string                      (* literal text segment with `{{`/`}}` unescaped *)
    | TemplateExpr of string                     (* raw XPath expression source between `{` and `}` *)

  (* `evalArith ctx (opName, s1, s2)` evaluates XPath 3.1 binary arithmetic on `s1` and `s2`.

     Supports `"+"`, `"-"`, `"*"`, `"div"`, `"idiv"`, and `"mod"`, including
     numeric promotion, `xs:untypedAtomic` casting, and date/time/duration
     operations using the implicit timezone from `ctx`.

     Raises: `XPath.XPathError` (`FOAR0001`, `FOAR0002`, `XPTY0004`, `XPST0003`, `FORG0001`) on arithmetic, type or operator errors.

     Example: `stringValueOfItem (valOf (Xdm.head (evalArith XPath.defaultDynamic ("+", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "2"))), Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "3"))))))) = "5"` *)
  val evalArith : XPath.dynamic_context -> string * Xdm.seq * Xdm.seq -> Xdm.seq

  (* `evalUnary (opName, s)` evaluates XPath 3.1 unary `"+"` or `"-"` on `s`.

     Raises: `XPath.XPathError` (`XPTY0004`, `XPST0003`, `FORG0001`) on non-numeric or invalid operands.

     Example: `stringValueOfItem (valOf (Xdm.head (evalUnary ("-", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "7"))))))) = "-7"` *)
  val evalUnary : string * Xdm.seq -> Xdm.seq

  (* `combineNodes (opName, s1, s2)` evaluates XPath 3.1 node-set combination
     (`"union"` / `"|"`, `"intersect"`, or `"except"`) in forward document order.

     Raises: `XPath.XPathError` (`XPTY0004`, `XPST0003`) if operands contain non-nodes or `opName` is unknown. *)
  val combineNodes : string * Xdm.seq * Xdm.seq -> Xdm.seq

  (* `parseValueTemplate s` parses an AVT or TVT string into alternating literal and expression parts.

     Handles doubled `{{`/`}}` escapes, quoted strings, nested `(: ... :)`
     XPath comments, and nested `{ ... }` braces.

     Raises: `XPath.XPathError` (`XPST0003`) on unclosed `{`, unmatched `}`, or unterminated string/comment.

     Example: `parseValueTemplate "a{1 + 2}{{b}}" = [TemplateLit "a", TemplateExpr "1 + 2", TemplateLit "{b}"]` *)
  val parseValueTemplate : string -> template_part list

  (* `jsonToXdm v` converts a `Json.value` into its XDM 3.1 sequence representation.

     Maps `Json.Null` to the empty sequence, numbers to `xs:double`, objects to
     maps with `use-first` duplicate handling, and arrays to XDM arrays.

     Example: `Xdm.isEmpty (jsonToXdm Json.Null)` *)
  val jsonToXdm : Json.value -> Xdm.seq
end
