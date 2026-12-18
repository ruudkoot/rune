(* Unsimplified RELAX NG 1.0 AST shared by XML syntax (`RngXml`), Compact
   Syntax (`RngCompact`), DTD Compatibility (`RngDtdCompat`), and simplification.

   Every node carries a uniform `meta` record (`ns`, `datatypeLibrary`,
   `baseUri`, foreign annotations, `a:documentation`, `a:defaultValue`, and
   exact source `span`) so all 22 simplification rules and lossless
   `.rng <-> .rnc` transcoding work without losing information.

   Area: XML and Web *)
signature RNG_AST =
sig
  (* The RELAX NG 1.0 structure namespace URI
     (`"http://relaxng.org/ns/structure/1.0"`).

     Example: `rngNamespace = "http://relaxng.org/ns/structure/1.0"` *)
  val rngNamespace : string

  (* The OASIS RELAX NG DTD Compatibility annotations namespace URI
     (`"http://relaxng.org/ns/compatibility/annotations/1.0"`).

     Example: `compatNamespace = "http://relaxng.org/ns/compatibility/annotations/1.0"` *)
  val compatNamespace : string

  (* Raised on XML syntax, Compact syntax, section 4 simplification, section 7
     restriction, or DTD compatibility schema errors. *)
  exception SchemaError of {
    code : string,
    message : string,
    span : XmlPos.span option
  }

  (* Definition combiner mode (`combine="choice"` or `combine="interleave"`). *)
  datatype combine = CombineChoice | CombineInterleave

  (* A preserved foreign annotation attribute (e.g. `a:defaultValue`). *)
  type annotation_attr = {
    name : XmlName.qname,
    value : string
  }

  (* A preserved foreign annotation element or text node (e.g. `a:documentation`,
     Schematron rules). *)
  datatype annotation_node =
      AnnElement of {
        name : XmlName.qname,
        attrs : annotation_attr list,
        children : annotation_node list
      }
    | AnnText of string

  (* Foreign annotations attached to a RELAX NG construct. *)
  type annotations = {
    docComments : string list,
    attrs : annotation_attr list,
    elems : annotation_node list,
    followElems : annotation_node list
  }

  (* Empty annotations value.

     Example: `null (#docComments emptyAnnotations) andalso null (#attrs emptyAnnotations)` *)
  val emptyAnnotations : annotations

  (* Uniform inherited and diagnostic metadata attached to every AST node. *)
  type meta = {
    ns : string option,
    datatypeLibrary : string option,
    baseUri : string option,
    ann : annotations,
    span : XmlPos.span option
  }

  (* Empty metadata value.

     Example: `not (isSome (#ns emptyMeta)) andalso not (isSome (#span emptyMeta))` *)
  val emptyMeta : meta

  (* Unsimplified RELAX NG name class AST. *)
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

  (* Unsimplified RELAX NG pattern AST. *)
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

  (* A component inside `<grammar>`, `<div>`, or `<include>`. *)
  and grammar_content =
      GStart of {combine : combine option, body : pattern, meta : meta}
    | GDefine of {name : string, combine : combine option, body : pattern list, meta : meta}
    | GDiv of {components : grammar_content list, meta : meta}
    | GInclude of {href : string, overrides : grammar_content list, meta : meta}

  (* Top-level schema document preserving namespace and datatype bindings for
     clean `.rng <-> .rnc` conversion. *)
  type schema_doc = {
    defaultNs : string option,
    namespaces : (string * string) list,
    datatypes : (string * string) list,
    baseUri : string option,
    pattern : pattern
  }

  (* `patternMeta p` extracts the `meta` record from pattern `p`. *)
  val patternMeta : pattern -> meta

  (* `nameClassMeta nc` extracts the `meta` record from name class `nc`. *)
  val nameClassMeta : name_class -> meta
end
