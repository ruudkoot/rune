# signature SGML_DECL

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_DECL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_decl\_sig.sml](../../../../lib/sgml/sgml_decl_sig.sml) |

## Synopsis

```sml
signature SGML_DECL
structure SgmlDecl :> SGML_DECL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlDecl`](../str/SgmlDecl.md) | Full ISO 8879:1986 + Amd 1 + TC1 (Annex J) + TC2 (Annex K WebSGML) SGML Declaration parser, serializer, and curated built-in declarations. | [lib/sgml/sgml\_decl.sml](../../../../lib/sgml/sgml_decl.sml) |

ISO 8879 SGML Declaration representation, parser, serializer, and curated
built-in declarations.

Supports ISO 8879:1986, Amendment 1, TC1 (Annex J extended naming), and TC2
(Annex K WebSGML).

## Interface

<pre>
signature SGML_DECL =
sig
  datatype <a href="#type-desc_target">desc_target</a> =
      <a href="#con-basechar">BaseChar</a> of int
    | <a href="#con-unused">Unused</a>
    | <a href="#con-literaldesc">LiteralDesc</a> of string
  type <a href="#type-desc_range">desc_range</a> = {
    <a href="#fld-desc_range.first">first</a> : int,
    <a href="#fld-desc_range.count">count</a> : int,
    <a href="#fld-desc_range.target">target</a> : desc_target
  }
  type <a href="#type-baseset_block">baseset_block</a> = {
    <a href="#fld-baseset_block.publicid">publicId</a> : string,
    <a href="#fld-baseset_block.ranges">ranges</a> : desc_range list
  }
  type <a href="#type-charset">charset</a> = baseset_block list
  datatype <a href="#type-capacity">capacity</a> =
      <a href="#con-capacitynone">CapacityNone</a>
    | <a href="#con-capacitypublic">CapacityPublic</a> of string
    | <a href="#con-capacitytable">CapacityTable</a> of (string * int) list
  datatype <a href="#type-scope">scope</a> = <a href="#con-scopedocument">ScopeDocument</a> | <a href="#con-scopeinstance">ScopeInstance</a>
  datatype <a href="#type-shunchar">shunchar</a> =
      <a href="#con-shuncharnone">ShuncharNone</a>
    | <a href="#con-shuncharspec">ShuncharSpec</a> of {<a href="#fld-shuncharspec.controls">controls</a> : bool, <a href="#fld-shuncharspec.chars">chars</a> : int list}
  datatype <a href="#type-function_class">function_class</a> =
      <a href="#con-funchar">FunChar</a> | <a href="#con-msichar">MsiChar</a> | <a href="#con-msochar">MsoChar</a> | <a href="#con-msschar">MssChar</a> | <a href="#con-sepchar">SepChar</a>
  type <a href="#type-function_set">function_set</a> = {
    <a href="#fld-function_set.re">re</a> : int,
    <a href="#fld-function_set.rs">rs</a> : int,
    <a href="#fld-function_set.space">space</a> : int,
    <a href="#fld-function_set.extras">extras</a> : (string * function_class * int) list
  }
  type <a href="#type-code_range">code_range</a> = int * int
  type <a href="#type-naming">naming</a> = {
    <a href="#fld-naming.lcnmstrt">lcnmstrt</a> : int list,
    <a href="#fld-naming.ucnmstrt">ucnmstrt</a> : int list,
    <a href="#fld-naming.lcnmchar">lcnmchar</a> : int list,
    <a href="#fld-naming.ucnmchar">ucnmchar</a> : int list,
    <a href="#fld-naming.namestrtranges">namestrtRanges</a> : code_range list,
    <a href="#fld-naming.namecharranges">namecharRanges</a> : code_range list,
    <a href="#fld-naming.generalcasefold">generalCaseFold</a> : bool,
    <a href="#fld-naming.entitycasefold">entityCaseFold</a> : bool
  }
  datatype <a href="#type-delim_role">delim_role</a> =
      <a href="#con-and">AND</a> | <a href="#con-com">COM</a> | <a href="#con-cro">CRO</a> | <a href="#con-dsc">DSC</a> | <a href="#con-dso">DSO</a> | <a href="#con-dtgc">DTGC</a> | <a href="#con-dtgo">DTGO</a> | <a href="#con-ero">ERO</a> | <a href="#con-etago">ETAGO</a>
    | <a href="#con-grpc">GRPC</a> | <a href="#con-grpo">GRPO</a> | <a href="#con-hcro">HCRO</a> | <a href="#con-lit">LIT</a> | <a href="#con-lita">LITA</a> | <a href="#con-mdc">MDC</a> | <a href="#con-mdo">MDO</a> | <a href="#con-minus">MINUS</a> | <a href="#con-msc">MSC</a>
    | <a href="#con-nestc">NESTC</a> | <a href="#con-net">NET</a> | <a href="#con-opt">OPT</a> | <a href="#con-or">OR</a> | <a href="#con-pero">PERO</a> | <a href="#con-pic">PIC</a> | <a href="#con-pio">PIO</a> | <a href="#con-plus">PLUS</a> | <a href="#con-refc">REFC</a>
    | <a href="#con-rep">REP</a> | <a href="#con-rni">RNI</a> | <a href="#con-seq">SEQ</a> | <a href="#con-stago">STAGO</a> | <a href="#con-tagc">TAGC</a> | <a href="#con-vi">VI</a>
  type <a href="#type-delim_set">delim_set</a> = {
    <a href="#fld-delim_set.general">general</a> : (delim_role * string) list,
    <a href="#fld-delim_set.shortrefnone">shortrefNone</a> : bool,
    <a href="#fld-delim_set.shortrefadd">shortrefAdd</a> : string list
  }
  datatype <a href="#type-quantity">quantity</a> =
      <a href="#con-quantitynone">QuantityNone</a>
    | <a href="#con-quantitytable">QuantityTable</a> of (string * int) list
  type <a href="#type-syntax">syntax</a> = {
    <a href="#fld-syntax.publicid">publicId</a> : string option,
    <a href="#fld-syntax.shunchar">shunchar</a> : shunchar,
    <a href="#fld-syntax.charset">charset</a> : charset,
    <a href="#fld-syntax.functions">functions</a> : function_set,
    <a href="#fld-syntax.naming">naming</a> : naming,
    <a href="#fld-syntax.delims">delims</a> : delim_set,
    <a href="#fld-syntax.reservednames">reservedNames</a> : (string * string) list,
    <a href="#fld-syntax.quantity">quantity</a> : quantity,
    <a href="#fld-syntax.switches">switches</a> : (int * int) list,
    <a href="#fld-syntax.syntaxentities">syntaxEntities</a> : (string * int) list
  }
  datatype <a href="#type-netenabl">netenabl</a> = <a href="#con-netnone">NetNone</a> | <a href="#con-netimmed">NetImmed</a> | <a href="#con-netall">NetAll</a>
  datatype <a href="#type-imply_element">imply_element</a> = <a href="#con-implyelemno">ImplyElemNo</a> | <a href="#con-implyelemyes">ImplyElemYes</a> | <a href="#con-implyelemanyother">ImplyElemAnyOther</a>
  datatype <a href="#type-validity_mode">validity_mode</a> = <a href="#con-validitytype">ValidityType</a> | <a href="#con-validitynoassert">ValidityNoAssert</a>
  datatype <a href="#type-ent_ref_mode">ent_ref_mode</a> = <a href="#con-entrefany">EntRefAny</a> | <a href="#con-entrefinternal">EntRefInternal</a> | <a href="#con-entrefnone">EntRefNone</a>
  type <a href="#type-shorttag_spec">shorttag_spec</a> = {
    <a href="#fld-shorttag_spec.startempty">startEmpty</a> : bool,
    <a href="#fld-shorttag_spec.startunclosed">startUnclosed</a> : bool,
    <a href="#fld-shorttag_spec.startnetenabl">startNetenabl</a> : netenabl,
    <a href="#fld-shorttag_spec.endempty">endEmpty</a> : bool,
    <a href="#fld-shorttag_spec.endunclosed">endUnclosed</a> : bool,
    <a href="#fld-shorttag_spec.attrdefault">attrDefault</a> : bool,
    <a href="#fld-shorttag_spec.attromitname">attrOmitName</a> : bool,
    <a href="#fld-shorttag_spec.attrvalue">attrValue</a> : bool
  }
  type <a href="#type-implydef_spec">implydef_spec</a> = {
    <a href="#fld-implydef_spec.attlist">attlist</a> : bool,
    <a href="#fld-implydef_spec.doctype">doctype</a> : bool,
    <a href="#fld-implydef_spec.element">element</a> : imply_element,
    <a href="#fld-implydef_spec.entity">entity</a> : bool,
    <a href="#fld-implydef_spec.notation">notation</a> : bool
  }
  type <a href="#type-features">features</a> = {
    <a href="#fld-features.datatag">datatag</a> : bool,
    <a href="#fld-features.omittag">omittag</a> : bool,
    <a href="#fld-features.rank">rank</a> : bool,
    <a href="#fld-features.shorttag">shorttag</a> : shorttag_spec,
    <a href="#fld-features.emptynrm">emptynrm</a> : bool,
    <a href="#fld-features.implydef">implydef</a> : implydef_spec,
    <a href="#fld-features.linksimple">linkSimple</a> : int option,
    <a href="#fld-features.linkimplicit">linkImplicit</a> : bool,
    <a href="#fld-features.linkexplicit">linkExplicit</a> : int option,
    <a href="#fld-features.concur">concur</a> : int option,
    <a href="#fld-features.subdoc">subdoc</a> : int option,
    <a href="#fld-features.formal">formal</a> : bool,
    <a href="#fld-features.urn">urn</a> : bool,
    <a href="#fld-features.keeprsre">keepRsRe</a> : bool,
    <a href="#fld-features.validity">validity</a> : validity_mode,
    <a href="#fld-features.entitiesref">entitiesRef</a> : ent_ref_mode,
    <a href="#fld-features.entitiesintegral">entitiesIntegral</a> : bool
  }
  type <a href="#type-decl">decl</a>
  val <a href="#val-reference">reference</a> : decl
  val <a href="#val-basic">basic</a> : decl
  val <a href="#val-openspimplied">openspImplied</a> : decl
  val <a href="#val-html4">html4</a> : decl
  val <a href="#val-docbook4">docbook4</a> : decl
  val <a href="#val-iso15445">iso15445</a> : decl
  val <a href="#val-websgml">webSgml</a> : decl
  val <a href="#val-xml10">xml10</a> : decl
  val <a href="#val-parse">parse</a> : string -&gt; decl
  val <a href="#val-tostring">toString</a> : decl -&gt; string
  val <a href="#val-isoversionof">isoVersionOf</a> : decl -&gt; string
  val <a href="#val-charsetof">charsetOf</a> : decl -&gt; charset
  val <a href="#val-capacityof">capacityOf</a> : decl -&gt; capacity
  val <a href="#val-scopeof">scopeOf</a> : decl -&gt; scope
  val <a href="#val-syntaxof">syntaxOf</a> : decl -&gt; syntax
  val <a href="#val-featuresof">featuresOf</a> : decl -&gt; features
  val <a href="#val-appinfoof">appinfoOf</a> : decl -&gt; string option
  val <a href="#val-seealsoof">seeAlsoOf</a> : decl -&gt; string list
  val <a href="#val-withfeatures">withFeatures</a> : features -&gt; decl -&gt; decl
  val <a href="#val-withsyntax">withSyntax</a> : syntax -&gt; decl -&gt; decl
  val <a href="#val-withscope">withScope</a> : scope -&gt; decl -&gt; decl
  val <a href="#val-withappinfo">withAppinfo</a> : string option -&gt; decl -&gt; decl
  val <a href="#val-delimof">delimOf</a> : syntax * delim_role -&gt; string option
  val <a href="#val-foldgeneralname">foldGeneralName</a> : syntax -&gt; string -&gt; string
  val <a href="#val-foldentityname">foldEntityName</a> : syntax -&gt; string -&gt; string
  val <a href="#val-isnamestart">isNameStart</a> : syntax * int -&gt; bool
  val <a href="#val-isnamechar">isNameChar</a> : syntax * int -&gt; bool
end
</pre>

### <a name="type-desc_target"></a>`desc_target`

```sml
datatype desc_target =
    BaseChar of int
  | Unused
  | LiteralDesc of string
```

Mapping target of a character range in a `CHARSET` or `SYNTAX` `DESCSET`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-basechar"></a>`BaseChar` | `int` |  |
| <a name="con-unused"></a>`Unused` |  |  |
| <a name="con-literaldesc"></a>`LiteralDesc` | `string` |  |

### <a name="type-desc_range"></a>`desc_range`

```sml
type desc_range = {
  first : int,
  count : int,
  target : desc_target
}
```

A contiguous character-number range inside `DESCSET`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-desc_range.first"></a>`first` | `int` |  |
| <a name="fld-desc_range.count"></a>`count` | `int` |  |
| <a name="fld-desc_range.target"></a>`target` | `desc_target` |  |

### <a name="type-baseset_block"></a>`baseset_block`

```sml
type baseset_block = {
  publicId : string,
  ranges : desc_range list
}
```

A `BASESET` public identifier paired with its `DESCSET` character ranges.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-baseset_block.publicid"></a>`publicId` | `string` |  |
| <a name="fld-baseset_block.ranges"></a>`ranges` | `desc_range list` |  |

### <a name="type-charset"></a>`charset`

```sml
type charset = baseset_block list
```

A complete `CHARSET` character-set description.

### <a name="type-capacity"></a>`capacity`

```sml
datatype capacity =
    CapacityNone
  | CapacityPublic of string
  | CapacityTable of (string * int) list
```

`CAPACITY` specification (classic `SGMLREF`/`PUBLIC` or TC2 `NONE`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-capacitynone"></a>`CapacityNone` |  |  |
| <a name="con-capacitypublic"></a>`CapacityPublic` | `string` |  |
| <a name="con-capacitytable"></a>`CapacityTable` | `(string * int) list` |  |

### <a name="type-scope"></a>`scope`

```sml
datatype scope = ScopeDocument | ScopeInstance
```

`SCOPE` of the declared concrete syntax (`DOCUMENT` or `INSTANCE`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-scopedocument"></a>`ScopeDocument` |  |  |
| <a name="con-scopeinstance"></a>`ScopeInstance` |  |  |

### <a name="type-shunchar"></a>`shunchar`

```sml
datatype shunchar =
    ShuncharNone
  | ShuncharSpec of {controls : bool, chars : int list}
```

`SHUNCHAR` specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shuncharnone"></a>`ShuncharNone` |  |  |
| <a name="con-shuncharspec"></a>`ShuncharSpec` | `{controls : bool, chars : int list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shuncharspec.controls"></a>`controls` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shuncharspec.chars"></a>`chars` | `int list` |  |

### <a name="type-function_class"></a>`function_class`

```sml
datatype function_class =
    FunChar | MsiChar | MsoChar | MssChar | SepChar
```

Function-character classes declared in `SYNTAX FUNCTION`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-funchar"></a>`FunChar` |  |  |
| <a name="con-msichar"></a>`MsiChar` |  |  |
| <a name="con-msochar"></a>`MsoChar` |  |  |
| <a name="con-msschar"></a>`MssChar` |  |  |
| <a name="con-sepchar"></a>`SepChar` |  |  |

### <a name="type-function_set"></a>`function_set`

```sml
type function_set = {
  re : int,
  rs : int,
  space : int,
  extras : (string * function_class * int) list
}
```

`SYNTAX FUNCTION` bindings (`RE`, `RS`, `SPACE`, plus custom classes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-function_set.re"></a>`re` | `int` |  |
| <a name="fld-function_set.rs"></a>`rs` | `int` |  |
| <a name="fld-function_set.space"></a>`space` | `int` |  |
| <a name="fld-function_set.extras"></a>`extras` | `(string * function_class * int) list` |  |

### <a name="type-code_range"></a>`code_range`

```sml
type code_range = int * int
```

Inclusive character-number code range `(lo, hi)`.

### <a name="type-naming"></a>`naming`

```sml
type naming = {
  lcnmstrt : int list,
  ucnmstrt : int list,
  lcnmchar : int list,
  ucnmchar : int list,
  namestrtRanges : code_range list,
  namecharRanges : code_range list,
  generalCaseFold : bool,
  entityCaseFold : bool
}
```

`SYNTAX NAMING` including TC1 Annex J Extended Naming Rules (`NAMESTRT`/
`NAMECHAR` ranges) and `NAMECASE` folding policies.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-naming.lcnmstrt"></a>`lcnmstrt` | `int list` |  |
| <a name="fld-naming.ucnmstrt"></a>`ucnmstrt` | `int list` |  |
| <a name="fld-naming.lcnmchar"></a>`lcnmchar` | `int list` |  |
| <a name="fld-naming.ucnmchar"></a>`ucnmchar` | `int list` |  |
| <a name="fld-naming.namestrtranges"></a>`namestrtRanges` | `code_range list` |  |
| <a name="fld-naming.namecharranges"></a>`namecharRanges` | `code_range list` |  |
| <a name="fld-naming.generalcasefold"></a>`generalCaseFold` | `bool` |  |
| <a name="fld-naming.entitycasefold"></a>`entityCaseFold` | `bool` |  |

### <a name="type-delim_role"></a>`delim_role`

```sml
datatype delim_role =
    AND | COM | CRO | DSC | DSO | DTGC | DTGO | ERO | ETAGO
  | GRPC | GRPO | HCRO | LIT | LITA | MDC | MDO | MINUS | MSC
  | NESTC | NET | OPT | OR | PERO | PIC | PIO | PLUS | REFC
  | REP | RNI | SEQ | STAGO | TAGC | VI
```

All ISO 8879 + TC2 general delimiter roles.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-and"></a>`AND` |  |  |
| <a name="con-com"></a>`COM` |  |  |
| <a name="con-cro"></a>`CRO` |  |  |
| <a name="con-dsc"></a>`DSC` |  |  |
| <a name="con-dso"></a>`DSO` |  |  |
| <a name="con-dtgc"></a>`DTGC` |  |  |
| <a name="con-dtgo"></a>`DTGO` |  |  |
| <a name="con-ero"></a>`ERO` |  |  |
| <a name="con-etago"></a>`ETAGO` |  |  |
| <a name="con-grpc"></a>`GRPC` |  |  |
| <a name="con-grpo"></a>`GRPO` |  |  |
| <a name="con-hcro"></a>`HCRO` |  |  |
| <a name="con-lit"></a>`LIT` |  |  |
| <a name="con-lita"></a>`LITA` |  |  |
| <a name="con-mdc"></a>`MDC` |  |  |
| <a name="con-mdo"></a>`MDO` |  |  |
| <a name="con-minus"></a>`MINUS` |  |  |
| <a name="con-msc"></a>`MSC` |  |  |
| <a name="con-nestc"></a>`NESTC` |  |  |
| <a name="con-net"></a>`NET` |  |  |
| <a name="con-opt"></a>`OPT` |  |  |
| <a name="con-or"></a>`OR` |  |  |
| <a name="con-pero"></a>`PERO` |  |  |
| <a name="con-pic"></a>`PIC` |  |  |
| <a name="con-pio"></a>`PIO` |  |  |
| <a name="con-plus"></a>`PLUS` |  |  |
| <a name="con-refc"></a>`REFC` |  |  |
| <a name="con-rep"></a>`REP` |  |  |
| <a name="con-rni"></a>`RNI` |  |  |
| <a name="con-seq"></a>`SEQ` |  |  |
| <a name="con-stago"></a>`STAGO` |  |  |
| <a name="con-tagc"></a>`TAGC` |  |  |
| <a name="con-vi"></a>`VI` |  |  |

### <a name="type-delim_set"></a>`delim_set`

```sml
type delim_set = {
  general : (delim_role * string) list,
  shortrefNone : bool,
  shortrefAdd : string list
}
```

`SYNTAX DELIM` general and short-reference delimiter table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-delim_set.general"></a>`general` | `(delim_role * string) list` |  |
| <a name="fld-delim_set.shortrefnone"></a>`shortrefNone` | `bool` |  |
| <a name="fld-delim_set.shortrefadd"></a>`shortrefAdd` | `string list` |  |

### <a name="type-quantity"></a>`quantity`

```sml
datatype quantity =
    QuantityNone
  | QuantityTable of (string * int) list
```

`SYNTAX QUANTITY` limits (classic table or TC2 `NONE`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-quantitynone"></a>`QuantityNone` |  |  |
| <a name="con-quantitytable"></a>`QuantityTable` | `(string * int) list` |  |

### <a name="type-syntax"></a>`syntax`

```sml
type syntax = {
  publicId : string option,
  shunchar : shunchar,
  charset : charset,
  functions : function_set,
  naming : naming,
  delims : delim_set,
  reservedNames : (string * string) list,
  quantity : quantity,
  switches : (int * int) list,
  syntaxEntities : (string * int) list
}
```

Complete concrete `SYNTAX` specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syntax.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-syntax.shunchar"></a>`shunchar` | `shunchar` |  |
| <a name="fld-syntax.charset"></a>`charset` | `charset` |  |
| <a name="fld-syntax.functions"></a>`functions` | `function_set` |  |
| <a name="fld-syntax.naming"></a>`naming` | `naming` |  |
| <a name="fld-syntax.delims"></a>`delims` | `delim_set` |  |
| <a name="fld-syntax.reservednames"></a>`reservedNames` | `(string * string) list` |  |
| <a name="fld-syntax.quantity"></a>`quantity` | `quantity` |  |
| <a name="fld-syntax.switches"></a>`switches` | `(int * int) list` |  |
| <a name="fld-syntax.syntaxentities"></a>`syntaxEntities` | `(string * int) list` |  |

### <a name="type-netenabl"></a>`netenabl`

```sml
datatype netenabl = NetNone | NetImmed | NetAll
```

TC2 Annex K `SHORTTAG STARTTAG NETENABL` setting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-netnone"></a>`NetNone` |  |  |
| <a name="con-netimmed"></a>`NetImmed` |  |  |
| <a name="con-netall"></a>`NetAll` |  |  |

### <a name="type-imply_element"></a>`imply_element`

```sml
datatype imply_element = ImplyElemNo | ImplyElemYes | ImplyElemAnyOther
```

TC2 Annex K `IMPLYDEF ELEMENT` setting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-implyelemno"></a>`ImplyElemNo` |  |  |
| <a name="con-implyelemyes"></a>`ImplyElemYes` |  |  |
| <a name="con-implyelemanyother"></a>`ImplyElemAnyOther` |  |  |

### <a name="type-validity_mode"></a>`validity_mode`

```sml
datatype validity_mode = ValidityType | ValidityNoAssert
```

TC2 Annex K `OTHER VALIDITY` setting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-validitytype"></a>`ValidityType` |  |  |
| <a name="con-validitynoassert"></a>`ValidityNoAssert` |  |  |

### <a name="type-ent_ref_mode"></a>`ent_ref_mode`

```sml
datatype ent_ref_mode = EntRefAny | EntRefInternal | EntRefNone
```

TC2 Annex K `OTHER ENTITIES REF` setting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-entrefany"></a>`EntRefAny` |  |  |
| <a name="con-entrefinternal"></a>`EntRefInternal` |  |  |
| <a name="con-entrefnone"></a>`EntRefNone` |  |  |

### <a name="type-shorttag_spec"></a>`shorttag_spec`

```sml
type shorttag_spec = {
  startEmpty : bool,
  startUnclosed : bool,
  startNetenabl : netenabl,
  endEmpty : bool,
  endUnclosed : bool,
  attrDefault : bool,
  attrOmitName : bool,
  attrValue : bool
}
```

Granular `SHORTTAG` feature flags (subsuming classic `SHORTTAG YES|NO`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shorttag_spec.startempty"></a>`startEmpty` | `bool` |  |
| <a name="fld-shorttag_spec.startunclosed"></a>`startUnclosed` | `bool` |  |
| <a name="fld-shorttag_spec.startnetenabl"></a>`startNetenabl` | `netenabl` |  |
| <a name="fld-shorttag_spec.endempty"></a>`endEmpty` | `bool` |  |
| <a name="fld-shorttag_spec.endunclosed"></a>`endUnclosed` | `bool` |  |
| <a name="fld-shorttag_spec.attrdefault"></a>`attrDefault` | `bool` |  |
| <a name="fld-shorttag_spec.attromitname"></a>`attrOmitName` | `bool` |  |
| <a name="fld-shorttag_spec.attrvalue"></a>`attrValue` | `bool` |  |

### <a name="type-implydef_spec"></a>`implydef_spec`

```sml
type implydef_spec = {
  attlist : bool,
  doctype : bool,
  element : imply_element,
  entity : bool,
  notation : bool
}
```

TC2 Annex K `IMPLYDEF` flags for DTD-less / partial-DTD WebSGML.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-implydef_spec.attlist"></a>`attlist` | `bool` |  |
| <a name="fld-implydef_spec.doctype"></a>`doctype` | `bool` |  |
| <a name="fld-implydef_spec.element"></a>`element` | `imply_element` |  |
| <a name="fld-implydef_spec.entity"></a>`entity` | `bool` |  |
| <a name="fld-implydef_spec.notation"></a>`notation` | `bool` |  |

### <a name="type-features"></a>`features`

```sml
type features = {
  datatag : bool,
  omittag : bool,
  rank : bool,
  shorttag : shorttag_spec,
  emptynrm : bool,
  implydef : implydef_spec,
  linkSimple : int option,
  linkImplicit : bool,
  linkExplicit : int option,
  concur : int option,
  subdoc : int option,
  formal : bool,
  urn : bool,
  keepRsRe : bool,
  validity : validity_mode,
  entitiesRef : ent_ref_mode,
  entitiesIntegral : bool
}
```

Complete `FEATURES` specification covering ISO 8879 + Amd 1 + TC2.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-features.datatag"></a>`datatag` | `bool` |  |
| <a name="fld-features.omittag"></a>`omittag` | `bool` |  |
| <a name="fld-features.rank"></a>`rank` | `bool` |  |
| <a name="fld-features.shorttag"></a>`shorttag` | `shorttag_spec` |  |
| <a name="fld-features.emptynrm"></a>`emptynrm` | `bool` |  |
| <a name="fld-features.implydef"></a>`implydef` | `implydef_spec` |  |
| <a name="fld-features.linksimple"></a>`linkSimple` | `int option` |  |
| <a name="fld-features.linkimplicit"></a>`linkImplicit` | `bool` |  |
| <a name="fld-features.linkexplicit"></a>`linkExplicit` | `int option` |  |
| <a name="fld-features.concur"></a>`concur` | `int option` |  |
| <a name="fld-features.subdoc"></a>`subdoc` | `int option` |  |
| <a name="fld-features.formal"></a>`formal` | `bool` |  |
| <a name="fld-features.urn"></a>`urn` | `bool` |  |
| <a name="fld-features.keeprsre"></a>`keepRsRe` | `bool` |  |
| <a name="fld-features.validity"></a>`validity` | `validity_mode` |  |
| <a name="fld-features.entitiesref"></a>`entitiesRef` | `ent_ref_mode` |  |
| <a name="fld-features.entitiesintegral"></a>`entitiesIntegral` | `bool` |  |

### <a name="type-decl"></a>`decl`

```sml
type decl
```

An immutable SGML Declaration (`<!SGML ...>`).

### <a name="val-reference"></a>`reference`

```sml
val reference : decl
```

ISO 8879 Reference Concrete Syntax declaration (minimal features off).

**Example** `SgmlDecl.isoVersionOf SgmlDecl.reference = "ISO 8879:1986"`

### <a name="val-basic"></a>`basic`

```sml
val basic : decl
```

Basic SGML document declaration (`OMITTAG YES`, `SHORTTAG YES`).

### <a name="val-openspimplied"></a>`openspImplied`

```sml
val openspImplied : decl
```

OpenSP implied SGML declaration (relaxed quantities, full Unicode data).

### <a name="val-html4"></a>`html4`

```sml
val html4 : decl
```

W3C HTML 4.01 SGML declaration.

### <a name="val-docbook4"></a>`docbook4`

```sml
val docbook4 : decl
```

OASIS DocBook 4.5 SGML declaration.

### <a name="val-iso15445"></a>`iso15445`

```sml
val iso15445 : decl
```

ISO/IEC 15445:2000 (ISO-HTML) SGML declaration.

### <a name="val-websgml"></a>`webSgml`

```sml
val webSgml : decl
```

ISO 8879 TC2 Annex K WebSGML declaration with `IMPLYDEF` enabled.

### <a name="val-xml10"></a>`xml10`

```sml
val xml10 : decl
```

ISO 8879 TC2 Annex L.2 SGML declaration for XML 1.0.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> decl
```

`parse s` parses an SGML declaration `<!SGML ...>` from `s`.

**Example** `SgmlDecl.isoVersionOf (SgmlDecl.parse (SgmlDecl.toString SgmlDecl.basic)) = "ISO 8879:1986"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : decl -> string
```

`toString d` serializes `d` as a conformant `<!SGML ...>` declaration.

### <a name="val-isoversionof"></a>`isoVersionOf`

```sml
val isoVersionOf : decl -> string
```

`isoVersionOf d` returns the minimum literal version (e.g. `"ISO 8879:1986"`).

### <a name="val-charsetof"></a>`charsetOf`

```sml
val charsetOf : decl -> charset
```

`charsetOf d` returns the document `CHARSET` of `d`.

### <a name="val-capacityof"></a>`capacityOf`

```sml
val capacityOf : decl -> capacity
```

`capacityOf d` returns the `CAPACITY` set of `d`.

### <a name="val-scopeof"></a>`scopeOf`

```sml
val scopeOf : decl -> scope
```

`scopeOf d` returns the `SCOPE` ([`ScopeDocument`](#con-scopedocument) or [`ScopeInstance`](#con-scopeinstance)).

### <a name="val-syntaxof"></a>`syntaxOf`

```sml
val syntaxOf : decl -> syntax
```

`syntaxOf d` returns the declared concrete `SYNTAX` of `d`.

### <a name="val-featuresof"></a>`featuresOf`

```sml
val featuresOf : decl -> features
```

`featuresOf d` returns the enabled `FEATURES` of `d`.

### <a name="val-appinfoof"></a>`appinfoOf`

```sml
val appinfoOf : decl -> string option
```

`appinfoOf d` returns the `APPINFO` string, or `NONE` for `APPINFO NONE`.

### <a name="val-seealsoof"></a>`seeAlsoOf`

```sml
val seeAlsoOf : decl -> string list
```

`seeAlsoOf d` returns any TC2 `SEEALSO` public identifiers.

### <a name="val-withfeatures"></a>`withFeatures`

```sml
val withFeatures : features -> decl -> decl
```

`withFeatures f d` returns `d` with features replaced by `f`.

### <a name="val-withsyntax"></a>`withSyntax`

```sml
val withSyntax : syntax -> decl -> decl
```

`withSyntax s d` returns `d` with concrete syntax replaced by `s`.

### <a name="val-withscope"></a>`withScope`

```sml
val withScope : scope -> decl -> decl
```

`withScope sc d` returns `d` with scope replaced by `sc`.

### <a name="val-withappinfo"></a>`withAppinfo`

```sml
val withAppinfo : string option -> decl -> decl
```

`withAppinfo a d` returns `d` with `APPINFO` replaced by `a`.

### <a name="val-delimof"></a>`delimOf`

```sml
val delimOf : syntax * delim_role -> string option
```

`delimOf (syn, role)` returns the concrete delimiter string for `role`.

**Example** `SgmlDecl.delimOf (SgmlDecl.syntaxOf SgmlDecl.reference, SgmlDecl.STAGO) = SOME "<"`

### <a name="val-foldgeneralname"></a>`foldGeneralName`

```sml
val foldGeneralName : syntax -> string -> string
```

`foldGeneralName syn s` applies `NAMECASE GENERAL` folding to `s`.

**Example** `SgmlDecl.foldGeneralName (SgmlDecl.syntaxOf SgmlDecl.reference) "div" = "DIV"`

### <a name="val-foldentityname"></a>`foldEntityName`

```sml
val foldEntityName : syntax -> string -> string
```

`foldEntityName syn s` applies `NAMECASE ENTITY` folding to `s`.

**Example** `SgmlDecl.foldEntityName (SgmlDecl.syntaxOf SgmlDecl.reference) "eacute" = "eacute"`

### <a name="val-isnamestart"></a>`isNameStart`

```sml
val isNameStart : syntax * int -> bool
```

`isNameStart (syn, cp)` tests whether code point `cp` is a name start char.

**Example** `SgmlDecl.isNameStart (SgmlDecl.syntaxOf SgmlDecl.reference, Char.ord #"a")`

### <a name="val-isnamechar"></a>`isNameChar`

```sml
val isNameChar : syntax * int -> bool
```

`isNameChar (syn, cp)` tests whether code point `cp` is a name char.

**Example** `SgmlDecl.isNameChar (SgmlDecl.syntaxOf SgmlDecl.reference, Char.ord #"-")`

---

<sub>Generated by runedoc from lib/sgml/sgml\_decl\_sig.sml; do not edit.</sub>
