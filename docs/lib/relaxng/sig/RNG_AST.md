# signature RNG_AST

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; **RNG_AST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/relaxng/rng\_ast\_sig.sml](../../../../lib/relaxng/rng_ast_sig.sml) |

## Synopsis

```sml
signature RNG_AST
structure RngAst :> RNG_AST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RngAst`](../str/RngAst.md) | Unsimplified RELAX NG 1.0 AST shared across XML syntax, Compact Syntax, DTD Compatibility, and normative simplification (docs/plans/lib/relaxng.md, M2). | [lib/relaxng/rng\_ast.sml](../../../../lib/relaxng/rng_ast.sml) |

Unsimplified RELAX NG 1.0 AST shared by XML syntax ([`RngXml`](../str/RngXml.md)), Compact
Syntax ([`RngCompact`](../str/RngCompact.md)), DTD Compatibility ([`RngDtdCompat`](../str/RngDtdCompat.md)), and simplification.

Every node carries a uniform [`meta`](#type-meta) record (`ns`, `datatypeLibrary`,
`baseUri`, foreign annotations, `a:documentation`, `a:defaultValue`, and
exact source `span`) so all 22 simplification rules and lossless
`.rng <-> .rnc` transcoding work without losing information.

## Interface

<pre>
signature RNG_AST =
sig
  val <a href="#val-rngnamespace">rngNamespace</a> : string
  val <a href="#val-compatnamespace">compatNamespace</a> : string
  exception <a href="#exn-schemaerror">SchemaError</a> of {
    <a href="#fld-schemaerror.code">code</a> : string,
    <a href="#fld-schemaerror.message">message</a> : string,
    <a href="#fld-schemaerror.span">span</a> : XmlPos.span option
  }
  datatype <a href="#type-combine">combine</a> = <a href="#con-combinechoice">CombineChoice</a> | <a href="#con-combineinterleave">CombineInterleave</a>
  type <a href="#type-annotation_attr">annotation_attr</a> = {
    <a href="#fld-annotation_attr.name">name</a> : XmlName.qname,
    <a href="#fld-annotation_attr.value">value</a> : string
  }
  datatype <a href="#type-annotation_node">annotation_node</a> =
      <a href="#con-annelement">AnnElement</a> of {
        <a href="#fld-annelement.name">name</a> : XmlName.qname,
        <a href="#fld-annelement.attrs">attrs</a> : annotation_attr list,
        <a href="#fld-annelement.children">children</a> : annotation_node list
      }
    | <a href="#con-anntext">AnnText</a> of string
  type <a href="#type-annotations">annotations</a> = {
    <a href="#fld-annotations.doccomments">docComments</a> : string list,
    <a href="#fld-annotations.attrs">attrs</a> : annotation_attr list,
    <a href="#fld-annotations.elems">elems</a> : annotation_node list,
    <a href="#fld-annotations.followelems">followElems</a> : annotation_node list
  }
  val <a href="#val-emptyannotations">emptyAnnotations</a> : annotations
  type <a href="#type-meta">meta</a> = {
    <a href="#fld-meta.ns">ns</a> : string option,
    <a href="#fld-meta.datatypelibrary">datatypeLibrary</a> : string option,
    <a href="#fld-meta.baseuri">baseUri</a> : string option,
    <a href="#fld-meta.ann">ann</a> : annotations,
    <a href="#fld-meta.span">span</a> : XmlPos.span option
  }
  val <a href="#val-emptymeta">emptyMeta</a> : meta
  datatype <a href="#type-name_class">name_class</a> =
      <a href="#con-ncname">NcName</a> of {
        <a href="#fld-ncname.qnameraw">qnameRaw</a> : string,
        <a href="#fld-ncname.inscopens">inScopeNs</a> : (string option * string) list,
        <a href="#fld-ncname.fromattrshorthand">fromAttrShorthand</a> : bool,
        <a href="#fld-ncname.meta">meta</a> : meta
      }
    | <a href="#con-ncanyname">NcAnyName</a> of {<a href="#fld-ncanyname.except">except</a> : name_class option, <a href="#fld-ncanyname.meta">meta</a> : meta}
    | <a href="#con-ncnsname">NcNsName</a> of {<a href="#fld-ncnsname.except">except</a> : name_class option, <a href="#fld-ncnsname.meta">meta</a> : meta}
    | <a href="#con-ncchoice">NcChoice</a> of name_class list * meta
  datatype <a href="#type-pattern">pattern</a> =
      <a href="#con-pelement">PElement</a> of {<a href="#fld-pelement.nameclass">nameClass</a> : name_class, <a href="#fld-pelement.body">body</a> : pattern list, <a href="#fld-pelement.meta">meta</a> : meta}
    | <a href="#con-pattribute">PAttribute</a> of {<a href="#fld-pattribute.nameclass">nameClass</a> : name_class, <a href="#fld-pattribute.body">body</a> : pattern option, <a href="#fld-pattribute.meta">meta</a> : meta}
    | <a href="#con-pgroup">PGroup</a> of pattern list * meta
    | <a href="#con-pinterleave">PInterleave</a> of pattern list * meta
    | <a href="#con-pchoice">PChoice</a> of pattern list * meta
    | <a href="#con-poptional">POptional</a> of pattern list * meta
    | <a href="#con-pzeroormore">PZeroOrMore</a> of pattern list * meta
    | <a href="#con-poneormore">POneOrMore</a> of pattern list * meta
    | <a href="#con-plist">PList</a> of pattern list * meta
    | <a href="#con-pmixed">PMixed</a> of pattern list * meta
    | <a href="#con-pref">PRef</a> of {<a href="#fld-pref.name">name</a> : string, <a href="#fld-pref.meta">meta</a> : meta}
    | <a href="#con-pparentref">PParentRef</a> of {<a href="#fld-pparentref.name">name</a> : string, <a href="#fld-pparentref.meta">meta</a> : meta}
    | <a href="#con-pempty">PEmpty</a> of meta
    | <a href="#con-ptext">PText</a> of meta
    | <a href="#con-pnotallowed">PNotAllowed</a> of meta
    | <a href="#con-pvalue">PValue</a> of {
        <a href="#fld-pvalue.typename">typeName</a> : string option,
        <a href="#fld-pvalue.value">value</a> : string,
        <a href="#fld-pvalue.inscopens">inScopeNs</a> : (string option * string) list,
        <a href="#fld-pvalue.meta">meta</a> : meta
      }
    | <a href="#con-pdata">PData</a> of {
        <a href="#fld-pdata.typename">typeName</a> : string,
        <a href="#fld-pdata.params">params</a> : (string * string * meta) list,
        <a href="#fld-pdata.except">except</a> : pattern option,
        <a href="#fld-pdata.inscopens">inScopeNs</a> : (string option * string) list,
        <a href="#fld-pdata.meta">meta</a> : meta
      }
    | <a href="#con-pexternalref">PExternalRef</a> of {<a href="#fld-pexternalref.href">href</a> : string, <a href="#fld-pexternalref.meta">meta</a> : meta}
    | <a href="#con-pgrammar">PGrammar</a> of {<a href="#fld-pgrammar.components">components</a> : grammar_content list, <a href="#fld-pgrammar.meta">meta</a> : meta}
  and <a href="#type-grammar_content">grammar_content</a> =
      <a href="#con-gstart">GStart</a> of {<a href="#fld-gstart.combine">combine</a> : combine option, <a href="#fld-gstart.body">body</a> : pattern, <a href="#fld-gstart.meta">meta</a> : meta}
    | <a href="#con-gdefine">GDefine</a> of {<a href="#fld-gdefine.name">name</a> : string, <a href="#fld-gdefine.combine">combine</a> : combine option, <a href="#fld-gdefine.body">body</a> : pattern list, <a href="#fld-gdefine.meta">meta</a> : meta}
    | <a href="#con-gdiv">GDiv</a> of {<a href="#fld-gdiv.components">components</a> : grammar_content list, <a href="#fld-gdiv.meta">meta</a> : meta}
    | <a href="#con-ginclude">GInclude</a> of {<a href="#fld-ginclude.href">href</a> : string, <a href="#fld-ginclude.overrides">overrides</a> : grammar_content list, <a href="#fld-ginclude.meta">meta</a> : meta}
  type <a href="#type-schema_doc">schema_doc</a> = {
    <a href="#fld-schema_doc.defaultns">defaultNs</a> : string option,
    <a href="#fld-schema_doc.namespaces">namespaces</a> : (string * string) list,
    <a href="#fld-schema_doc.datatypes">datatypes</a> : (string * string) list,
    <a href="#fld-schema_doc.baseuri">baseUri</a> : string option,
    <a href="#fld-schema_doc.pattern">pattern</a> : pattern
  }
  val <a href="#val-patternmeta">patternMeta</a> : pattern -&gt; meta
  val <a href="#val-nameclassmeta">nameClassMeta</a> : name_class -&gt; meta
end
</pre>

### <a name="val-rngnamespace"></a>`rngNamespace`

```sml
val rngNamespace : string
```

The RELAX NG 1.0 structure namespace URI
(`"http://relaxng.org/ns/structure/1.0"`).

**Example** `rngNamespace = "http://relaxng.org/ns/structure/1.0"`

### <a name="val-compatnamespace"></a>`compatNamespace`

```sml
val compatNamespace : string
```

The OASIS RELAX NG DTD Compatibility annotations namespace URI
(`"http://relaxng.org/ns/compatibility/annotations/1.0"`).

**Example** `compatNamespace = "http://relaxng.org/ns/compatibility/annotations/1.0"`

### <a name="exn-schemaerror"></a>`SchemaError`

```sml
exception SchemaError of {
  code : string,
  message : string,
  span : XmlPos.span option
}
```

Raised on XML syntax, Compact syntax, section 4 simplification, section 7
restriction, or DTD compatibility schema errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schemaerror.code"></a>`code` | `string` |  |
| <a name="fld-schemaerror.message"></a>`message` | `string` |  |
| <a name="fld-schemaerror.span"></a>`span` | `XmlPos.span option` |  |

### <a name="type-combine"></a>`combine`

```sml
datatype combine = CombineChoice | CombineInterleave
```

Definition combiner mode (`combine="choice"` or `combine="interleave"`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-combinechoice"></a>`CombineChoice` |  |  |
| <a name="con-combineinterleave"></a>`CombineInterleave` |  |  |

### <a name="type-annotation_attr"></a>`annotation_attr`

```sml
type annotation_attr = {
  name : XmlName.qname,
  value : string
}
```

A preserved foreign annotation attribute (e.g. `a:defaultValue`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-annotation_attr.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-annotation_attr.value"></a>`value` | `string` |  |

### <a name="type-annotation_node"></a>`annotation_node`

```sml
datatype annotation_node =
    AnnElement of {
      name : XmlName.qname,
      attrs : annotation_attr list,
      children : annotation_node list
    }
  | AnnText of string
```

A preserved foreign annotation element or text node (e.g. `a:documentation`,
Schematron rules).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-annelement"></a>`AnnElement` | `{ name : XmlName.qname, attrs : annotation_attr list, children : annotation_node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annelement.name"></a>`name` | `XmlName.qname` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annelement.attrs"></a>`attrs` | `annotation_attr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annelement.children"></a>`children` | `annotation_node list` |  |
| <a name="con-anntext"></a>`AnnText` | `string` |  |

### <a name="type-annotations"></a>`annotations`

```sml
type annotations = {
  docComments : string list,
  attrs : annotation_attr list,
  elems : annotation_node list,
  followElems : annotation_node list
}
```

Foreign annotations attached to a RELAX NG construct.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-annotations.doccomments"></a>`docComments` | `string list` |  |
| <a name="fld-annotations.attrs"></a>`attrs` | `annotation_attr list` |  |
| <a name="fld-annotations.elems"></a>`elems` | `annotation_node list` |  |
| <a name="fld-annotations.followelems"></a>`followElems` | `annotation_node list` |  |

### <a name="val-emptyannotations"></a>`emptyAnnotations`

```sml
val emptyAnnotations : annotations
```

Empty annotations value.

**Example** `null (#docComments emptyAnnotations) andalso null (#attrs emptyAnnotations)`

### <a name="type-meta"></a>`meta`

```sml
type meta = {
  ns : string option,
  datatypeLibrary : string option,
  baseUri : string option,
  ann : annotations,
  span : XmlPos.span option
}
```

Uniform inherited and diagnostic metadata attached to every AST node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meta.ns"></a>`ns` | `string option` |  |
| <a name="fld-meta.datatypelibrary"></a>`datatypeLibrary` | `string option` |  |
| <a name="fld-meta.baseuri"></a>`baseUri` | `string option` |  |
| <a name="fld-meta.ann"></a>`ann` | `annotations` |  |
| <a name="fld-meta.span"></a>`span` | `XmlPos.span option` |  |

### <a name="val-emptymeta"></a>`emptyMeta`

```sml
val emptyMeta : meta
```

Empty metadata value.

**Example** `not (isSome (#ns emptyMeta)) andalso not (isSome (#span emptyMeta))`

### <a name="type-name_class"></a>`name_class`

```sml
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
```

Unsimplified RELAX NG name class AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ncname"></a>`NcName` | `{ qnameRaw : string, inScopeNs : (string option * string) list, fromAttrShorthand : bool, meta : meta }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncname.qnameraw"></a>`qnameRaw` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncname.inscopens"></a>`inScopeNs` | `(string option * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncname.fromattrshorthand"></a>`fromAttrShorthand` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncname.meta"></a>`meta` | `meta` |  |
| <a name="con-ncanyname"></a>`NcAnyName` | `{except : name_class option, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncanyname.except"></a>`except` | `name_class option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncanyname.meta"></a>`meta` | `meta` |  |
| <a name="con-ncnsname"></a>`NcNsName` | `{except : name_class option, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncnsname.except"></a>`except` | `name_class option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ncnsname.meta"></a>`meta` | `meta` |  |
| <a name="con-ncchoice"></a>`NcChoice` | `name_class list * meta` |  |

### <a name="type-pattern"></a>`pattern`

```sml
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
```

Unsimplified RELAX NG pattern AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pelement"></a>`PElement` | `{nameClass : name_class, body : pattern list, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pelement.nameclass"></a>`nameClass` | `name_class` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pelement.body"></a>`body` | `pattern list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pelement.meta"></a>`meta` | `meta` |  |
| <a name="con-pattribute"></a>`PAttribute` | `{nameClass : name_class, body : pattern option, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattribute.nameclass"></a>`nameClass` | `name_class` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattribute.body"></a>`body` | `pattern option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattribute.meta"></a>`meta` | `meta` |  |
| <a name="con-pgroup"></a>`PGroup` | `pattern list * meta` |  |
| <a name="con-pinterleave"></a>`PInterleave` | `pattern list * meta` |  |
| <a name="con-pchoice"></a>`PChoice` | `pattern list * meta` |  |
| <a name="con-poptional"></a>`POptional` | `pattern list * meta` |  |
| <a name="con-pzeroormore"></a>`PZeroOrMore` | `pattern list * meta` |  |
| <a name="con-poneormore"></a>`POneOrMore` | `pattern list * meta` |  |
| <a name="con-plist"></a>`PList` | `pattern list * meta` |  |
| <a name="con-pmixed"></a>`PMixed` | `pattern list * meta` |  |
| <a name="con-pref"></a>`PRef` | `{name : string, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pref.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pref.meta"></a>`meta` | `meta` |  |
| <a name="con-pparentref"></a>`PParentRef` | `{name : string, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pparentref.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pparentref.meta"></a>`meta` | `meta` |  |
| <a name="con-pempty"></a>`PEmpty` | `meta` |  |
| <a name="con-ptext"></a>`PText` | `meta` |  |
| <a name="con-pnotallowed"></a>`PNotAllowed` | `meta` |  |
| <a name="con-pvalue"></a>`PValue` | `{ typeName : string option, value : string, inScopeNs : (string option * string) list, meta : meta }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pvalue.typename"></a>`typeName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pvalue.value"></a>`value` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pvalue.inscopens"></a>`inScopeNs` | `(string option * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pvalue.meta"></a>`meta` | `meta` |  |
| <a name="con-pdata"></a>`PData` | `{ typeName : string, params : (string * string * meta) list, except : pattern option, inScopeNs : (string option * string) list, meta : meta }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pdata.typename"></a>`typeName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pdata.params"></a>`params` | `(string * string * meta) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pdata.except"></a>`except` | `pattern option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pdata.inscopens"></a>`inScopeNs` | `(string option * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pdata.meta"></a>`meta` | `meta` |  |
| <a name="con-pexternalref"></a>`PExternalRef` | `{href : string, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pexternalref.href"></a>`href` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pexternalref.meta"></a>`meta` | `meta` |  |
| <a name="con-pgrammar"></a>`PGrammar` | `{components : grammar_content list, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pgrammar.components"></a>`components` | `grammar_content list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pgrammar.meta"></a>`meta` | `meta` |  |

### <a name="type-grammar_content"></a>`grammar_content`

```sml
datatype grammar_content =
    GStart of {combine : combine option, body : pattern, meta : meta}
  | GDefine of {name : string, combine : combine option, body : pattern list, meta : meta}
  | GDiv of {components : grammar_content list, meta : meta}
  | GInclude of {href : string, overrides : grammar_content list, meta : meta}
```

A component inside `<grammar>`, `<div>`, or `<include>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gstart"></a>`GStart` | `{combine : combine option, body : pattern, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gstart.combine"></a>`combine` | `combine option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gstart.body"></a>`body` | `pattern` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gstart.meta"></a>`meta` | `meta` |  |
| <a name="con-gdefine"></a>`GDefine` | `{name : string, combine : combine option, body : pattern list, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gdefine.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gdefine.combine"></a>`combine` | `combine option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gdefine.body"></a>`body` | `pattern list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gdefine.meta"></a>`meta` | `meta` |  |
| <a name="con-gdiv"></a>`GDiv` | `{components : grammar_content list, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gdiv.components"></a>`components` | `grammar_content list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gdiv.meta"></a>`meta` | `meta` |  |
| <a name="con-ginclude"></a>`GInclude` | `{href : string, overrides : grammar_content list, meta : meta}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ginclude.href"></a>`href` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ginclude.overrides"></a>`overrides` | `grammar_content list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ginclude.meta"></a>`meta` | `meta` |  |

### <a name="type-schema_doc"></a>`schema_doc`

```sml
type schema_doc = {
  defaultNs : string option,
  namespaces : (string * string) list,
  datatypes : (string * string) list,
  baseUri : string option,
  pattern : pattern
}
```

Top-level schema document preserving namespace and datatype bindings for
clean `.rng <-> .rnc` conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schema_doc.defaultns"></a>`defaultNs` | `string option` |  |
| <a name="fld-schema_doc.namespaces"></a>`namespaces` | `(string * string) list` |  |
| <a name="fld-schema_doc.datatypes"></a>`datatypes` | `(string * string) list` |  |
| <a name="fld-schema_doc.baseuri"></a>`baseUri` | `string option` |  |
| <a name="fld-schema_doc.pattern"></a>`pattern` | `pattern` |  |

### <a name="val-patternmeta"></a>`patternMeta`

```sml
val patternMeta : pattern -> meta
```

`patternMeta p` extracts the [`meta`](#type-meta) record from pattern `p`.

### <a name="val-nameclassmeta"></a>`nameClassMeta`

```sml
val nameClassMeta : name_class -> meta
```

`nameClassMeta nc` extracts the [`meta`](#type-meta) record from name class `nc`.

---

<sub>Generated by runedoc from lib/relaxng/rng\_ast\_sig.sml; do not edit.</sub>
