(* Unsimplified RELAX NG 1.0 AST shared across XML syntax, Compact Syntax,
   DTD Compatibility, and normative simplification (docs/plans/lib/relaxng.md, M2).

   Implements: RNG_AST *)
structure RngAst :> RNG_AST =
struct
  val rngNamespace = "http://relaxng.org/ns/structure/1.0"
  val compatNamespace = "http://relaxng.org/ns/compatibility/annotations/1.0"

  exception SchemaError of {
    code : string,
    message : string,
    span : XmlPos.span option
  }

  datatype combine = CombineChoice | CombineInterleave

  type annotation_attr = {
    name : XmlName.qname,
    value : string
  }

  datatype annotation_node =
      AnnElement of {
        name : XmlName.qname,
        attrs : annotation_attr list,
        children : annotation_node list
      }
    | AnnText of string

  type annotations = {
    docComments : string list,
    attrs : annotation_attr list,
    elems : annotation_node list,
    followElems : annotation_node list
  }

  val emptyAnnotations : annotations = {
    docComments = [],
    attrs = [],
    elems = [],
    followElems = []
  }

  type meta = {
    ns : string option,
    datatypeLibrary : string option,
    baseUri : string option,
    ann : annotations,
    span : XmlPos.span option
  }

  val emptyMeta : meta = {
    ns = NONE,
    datatypeLibrary = NONE,
    baseUri = NONE,
    ann = emptyAnnotations,
    span = NONE
  }

  datatype name_class =
      NcName of {
        qnameRaw : string,
        inScopeNs : (string option * string) list,
        fromAttrShorthand : bool,
        meta : meta
      }
    | NcAnyName of {except : name_class option, meta : meta}
    | NcNsName of {except : name_class option, meta : meta}
    | NcChoice of name_class list * meta

  datatype pattern =
      PElement of {nameClass : name_class, body : pattern list, meta : meta}
    | PAttribute of {nameClass : name_class, body : pattern option, meta : meta}
    | PGroup of pattern list * meta
    | PInterleave of pattern list * meta
    | PChoice of pattern list * meta
    | POptional of pattern list * meta
    | PZeroOrMore of pattern list * meta
    | POneOrMore of pattern list * meta
    | PList of pattern list * meta
    | PMixed of pattern list * meta
    | PRef of {name : string, meta : meta}
    | PParentRef of {name : string, meta : meta}
    | PEmpty of meta
    | PText of meta
    | PNotAllowed of meta
    | PValue of {
        typeName : string option,
        value : string,
        inScopeNs : (string option * string) list,
        meta : meta
      }
    | PData of {
        typeName : string,
        params : (string * string * meta) list,
        except : pattern option,
        inScopeNs : (string option * string) list,
        meta : meta
      }
    | PExternalRef of {href : string, meta : meta}
    | PGrammar of {components : grammar_content list, meta : meta}

  and grammar_content =
      GStart of {combine : combine option, body : pattern, meta : meta}
    | GDefine of {name : string, combine : combine option, body : pattern list, meta : meta}
    | GDiv of {components : grammar_content list, meta : meta}
    | GInclude of {href : string, overrides : grammar_content list, meta : meta}

  type schema_doc = {
    defaultNs : string option,
    namespaces : (string * string) list,
    datatypes : (string * string) list,
    baseUri : string option,
    pattern : pattern
  }

  fun patternMeta (p : pattern) : meta =
    case p of
      PElement {meta, ...} => meta
    | PAttribute {meta, ...} => meta
    | PGroup (_, m) => m
    | PInterleave (_, m) => m
    | PChoice (_, m) => m
    | POptional (_, m) => m
    | PZeroOrMore (_, m) => m
    | POneOrMore (_, m) => m
    | PList (_, m) => m
    | PMixed (_, m) => m
    | PRef {meta, ...} => meta
    | PParentRef {meta, ...} => meta
    | PEmpty m => m
    | PText m => m
    | PNotAllowed m => m
    | PValue {meta, ...} => meta
    | PData {meta, ...} => meta
    | PExternalRef {meta, ...} => meta
    | PGrammar {meta, ...} => meta

  fun nameClassMeta (nc : name_class) : meta =
    case nc of
      NcName {meta, ...} => meta
    | NcAnyName {meta, ...} => meta
    | NcNsName {meta, ...} => meta
    | NcChoice (_, m) => m
end
