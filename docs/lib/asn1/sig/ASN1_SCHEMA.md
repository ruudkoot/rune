# signature ASN1_SCHEMA

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_SCHEMA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_schema\_sig.sml](../../../../lib/asn1/asn1_schema_sig.sml) |

## Synopsis

```sml
signature ASN1_SCHEMA
structure Asn1Schema :> ASN1_SCHEMA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Schema`](../str/Asn1Schema.md) |  | [lib/asn1/asn1\_schema.sml](../../../../lib/asn1/asn1_schema.sml) |

Full ITU-T X.680-X.683 ASN.1 module parser, compiler, and validator.

Provides multi-module linking, tag-environment resolution, subtype
constraint evaluation, value validation, and `lib/pretty` `.asn` printing.

## Interface

<pre>
signature ASN1_SCHEMA =
sig
  datatype <a href="#type-default_tags">default_tags</a> =
      <a href="#con-explicittags">ExplicitTags</a>
    | <a href="#con-implicittags">ImplicitTags</a>
    | <a href="#con-automatictags">AutomaticTags</a>
  datatype <a href="#type-endpoint">endpoint</a> =
      <a href="#con-epmin">EpMin</a>
    | <a href="#con-epmax">EpMax</a>
    | <a href="#con-epvalue">EpValue</a> of Asn1.value
  datatype <a href="#type-constraint">constraint</a> =
      <a href="#con-csinglevalue">CSingleValue</a> of Asn1.value
    | <a href="#con-cvaluerange">CValueRange</a> of {<a href="#fld-cvaluerange.low">low</a> : endpoint, <a href="#fld-cvaluerange.lowopen">lowOpen</a> : bool, <a href="#fld-cvaluerange.high">high</a> : endpoint, <a href="#fld-cvaluerange.highopen">highOpen</a> : bool}
    | <a href="#con-csize">CSize</a> of constraint
    | <a href="#con-cfrom">CFrom</a> of constraint
    | <a href="#con-ccontainedsubtype">CContainedSubtype</a> of string
    | <a href="#con-cpattern">CPattern</a> of string
    | <a href="#con-cinnertype">CInnerType</a> of (string * component_presence * constraint option) list
    | <a href="#con-ctable">CTable</a> of {<a href="#fld-ctable.objectset">objectSet</a> : string, <a href="#fld-ctable.relation">relation</a> : string list}
    | <a href="#con-cunion">CUnion</a> of constraint list
    | <a href="#con-cintersection">CIntersection</a> of constraint list
    | <a href="#con-cexcept">CExcept</a> of constraint * constraint
    | <a href="#con-cextensible">CExtensible</a> of {<a href="#fld-cextensible.root">root</a> : constraint, <a href="#fld-cextensible.extension">extension</a> : constraint option}
  and <a href="#type-component_presence">component_presence</a> = <a href="#con-present">Present</a> | <a href="#con-absent">Absent</a> | <a href="#con-optionalpresence">OptionalPresence</a>
  type <a href="#type-named_num">named_num</a> = {<a href="#fld-named_num.name">name</a> : string, <a href="#fld-named_num.value">value</a> : IntInf.int}
  type 't <a href="#type-component_data">component_data</a> = {
    <a href="#fld-component_data.name">name</a> : string,
    <a href="#fld-component_data.typ">typ</a> : 't,
    <a href="#fld-component_data.optional">optional</a> : bool,
    <a href="#fld-component_data.defaultval">defaultVal</a> : Asn1.value option,
    <a href="#fld-component_data.extensiongroup">extensionGroup</a> : int option
  }
  type 't <a href="#type-choice_alt_data">choice_alt_data</a> = {
    <a href="#fld-choice_alt_data.name">name</a> : string,
    <a href="#fld-choice_alt_data.typ">typ</a> : 't,
    <a href="#fld-choice_alt_data.extensiongroup">extensionGroup</a> : int option
  }
  datatype <a href="#type-asn_type">asn_type</a> =
      <a href="#con-tboolean">TBoolean</a>
    | <a href="#con-tinteger">TInteger</a> of {<a href="#fld-tinteger.named">named</a> : named_num list}
    | <a href="#con-tenumerated">TEnumerated</a> of {<a href="#fld-tenumerated.root">root</a> : named_num list, <a href="#fld-tenumerated.extensible">extensible</a> : bool, <a href="#fld-tenumerated.extensions">extensions</a> : named_num list}
    | <a href="#con-tbitstring">TBitString</a> of {<a href="#fld-tbitstring.named">named</a> : named_num list}
    | <a href="#con-toctetstring">TOctetString</a>
    | <a href="#con-tnull">TNull</a>
    | <a href="#con-toid">TOid</a>
    | <a href="#con-treloid">TRelOid</a>
    | <a href="#con-treal">TReal</a>
    | <a href="#con-tstring">TString</a> of Asn1Tag.tag
    | <a href="#con-tutctime">TUtcTime</a>
    | <a href="#con-tgeneralizedtime">TGeneralizedTime</a>
    | <a href="#con-ttime">TTime</a>
    | <a href="#con-tdate">TDate</a>
    | <a href="#con-ttimeofday">TTimeOfDay</a>
    | <a href="#con-tdatetime">TDateTime</a>
    | <a href="#con-tduration">TDuration</a>
    | <a href="#con-tany">TAny</a> of {<a href="#fld-tany.definedby">definedBy</a> : string option}
    | <a href="#con-topentype">TOpenType</a> of {<a href="#fld-topentype.classname">className</a> : string, <a href="#fld-topentype.fieldname">fieldName</a> : string}
    | <a href="#con-tsequence">TSequence</a> of {<a href="#fld-tsequence.components">components</a> : asn_type component_data list, <a href="#fld-tsequence.extensible">extensible</a> : bool}
    | <a href="#con-tset">TSet</a> of {<a href="#fld-tset.components">components</a> : asn_type component_data list, <a href="#fld-tset.extensible">extensible</a> : bool}
    | <a href="#con-tsequenceof">TSequenceOf</a> of {<a href="#fld-tsequenceof.elemname">elemName</a> : string option, <a href="#fld-tsequenceof.elemtype">elemType</a> : asn_type}
    | <a href="#con-tsetof">TSetOf</a> of {<a href="#fld-tsetof.elemname">elemName</a> : string option, <a href="#fld-tsetof.elemtype">elemType</a> : asn_type}
    | <a href="#con-tchoice">TChoice</a> of {<a href="#fld-tchoice.alternatives">alternatives</a> : asn_type choice_alt_data list, <a href="#fld-tchoice.extensible">extensible</a> : bool}
    | <a href="#con-ttagged">TTagged</a> of {<a href="#fld-ttagged.tagclass">tagClass</a> : Asn1Tag.tag_class, <a href="#fld-ttagged.number">number</a> : IntInf.int, <a href="#fld-ttagged.mode">mode</a> : Asn1Tag.tag_mode option, <a href="#fld-ttagged.inner">inner</a> : asn_type}
    | <a href="#con-tconstrained">TConstrained</a> of {<a href="#fld-tconstrained.base">base</a> : asn_type, <a href="#fld-tconstrained.constraints">constraints</a> : constraint list}
    | <a href="#con-tref">TRef</a> of {<a href="#fld-tref.modulename">moduleName</a> : string option, <a href="#fld-tref.typename">typeName</a> : string, <a href="#fld-tref.actualparams">actualParams</a> : asn_type list}
    | <a href="#con-tselection">TSelection</a> of {<a href="#fld-tselection.fieldname">fieldName</a> : string, <a href="#fld-tselection.choicetype">choiceType</a> : asn_type}
  type <a href="#type-component">component</a> = asn_type component_data
  type <a href="#type-choice_alt">choice_alt</a> = asn_type choice_alt_data
  datatype <a href="#type-class_field">class_field</a> =
      <a href="#con-typefield">TypeField</a> of {<a href="#fld-typefield.name">name</a> : string, <a href="#fld-typefield.optional">optional</a> : bool, <a href="#fld-typefield.defaulttype">defaultType</a> : asn_type option}
    | <a href="#con-fixedtypevaluefield">FixedTypeValueField</a> of {<a href="#fld-fixedtypevaluefield.name">name</a> : string, <a href="#fld-fixedtypevaluefield.typ">typ</a> : asn_type, <a href="#fld-fixedtypevaluefield.unique">unique</a> : bool, <a href="#fld-fixedtypevaluefield.optional">optional</a> : bool}
    | <a href="#con-variabletypevaluefield">VariableTypeValueField</a> of {<a href="#fld-variabletypevaluefield.name">name</a> : string, <a href="#fld-variabletypevaluefield.typefield">typeField</a> : string, <a href="#fld-variabletypevaluefield.optional">optional</a> : bool}
    | <a href="#con-objectsetfield">ObjectSetField</a> of {<a href="#fld-objectsetfield.name">name</a> : string, <a href="#fld-objectsetfield.classname">className</a> : string, <a href="#fld-objectsetfield.optional">optional</a> : bool}
  datatype <a href="#type-assignment">assignment</a> =
      <a href="#con-typeassign">TypeAssign</a> of {<a href="#fld-typeassign.name">name</a> : string, <a href="#fld-typeassign.params">params</a> : string list, <a href="#fld-typeassign.typ">typ</a> : asn_type, <a href="#fld-typeassign.span">span</a> : Asn1Pos.span}
    | <a href="#con-valueassign">ValueAssign</a> of {<a href="#fld-valueassign.name">name</a> : string, <a href="#fld-valueassign.typ">typ</a> : asn_type, <a href="#fld-valueassign.value">value</a> : Asn1.value, <a href="#fld-valueassign.span">span</a> : Asn1Pos.span}
    | <a href="#con-classassign">ClassAssign</a> of {<a href="#fld-classassign.name">name</a> : string, <a href="#fld-classassign.fields">fields</a> : class_field list, <a href="#fld-classassign.span">span</a> : Asn1Pos.span}
    | <a href="#con-objectassign">ObjectAssign</a> of {<a href="#fld-objectassign.name">name</a> : string, <a href="#fld-objectassign.classname">className</a> : string, <a href="#fld-objectassign.bindings">bindings</a> : (string * object_entry) list, <a href="#fld-objectassign.span">span</a> : Asn1Pos.span}
    | <a href="#con-objectsetassign">ObjectSetAssign</a> of {<a href="#fld-objectsetassign.name">name</a> : string, <a href="#fld-objectsetassign.classname">className</a> : string, <a href="#fld-objectsetassign.objects">objects</a> : string list, <a href="#fld-objectsetassign.extensible">extensible</a> : bool, <a href="#fld-objectsetassign.span">span</a> : Asn1Pos.span}
  and <a href="#type-object_entry">object_entry</a> =
      <a href="#con-objtype">ObjType</a> of asn_type
    | <a href="#con-objvalue">ObjValue</a> of Asn1.value
  type <a href="#type-import_group">import_group</a> = {
    <a href="#fld-import_group.symbols">symbols</a> : string list,
    <a href="#fld-import_group.frommodule">fromModule</a> : string,
    <a href="#fld-import_group.fromoid">fromOid</a> : Asn1Oid.oid option
  }
  type <a href="#type-module_ast">module_ast</a> = {
    <a href="#fld-module_ast.name">name</a> : string,
    <a href="#fld-module_ast.oid">oid</a> : Asn1Oid.oid option,
    <a href="#fld-module_ast.defaulttags">defaultTags</a> : default_tags,
    <a href="#fld-module_ast.extensibilityimplied">extensibilityImplied</a> : bool,
    <a href="#fld-module_ast.exports">exports</a> : string list option,
    <a href="#fld-module_ast.imports">imports</a> : import_group list,
    <a href="#fld-module_ast.assignments">assignments</a> : assignment list,
    <a href="#fld-module_ast.span">span</a> : Asn1Pos.span
  }
  type <a href="#type-schema">schema</a>
  type <a href="#type-effective_bounds">effective_bounds</a> = {
    <a href="#fld-effective_bounds.lower">lower</a> : IntInf.int option,
    <a href="#fld-effective_bounds.upper">upper</a> : IntInf.int option,
    <a href="#fld-effective_bounds.extensible">extensible</a> : bool
  }
  val <a href="#val-parsemodules">parseModules</a> : Asn1Config.config -&gt; string -&gt; module_ast list
  val <a href="#val-parsefile">parseFile</a> : Asn1Config.config -&gt; string -&gt; module_ast list
  val <a href="#val-compile">compile</a> : Asn1Config.config -&gt; module_ast list -&gt; schema
  val <a href="#val-compilestring">compileString</a> : Asn1Config.config -&gt; string -&gt; schema
  val <a href="#val-compilefiles">compileFiles</a> : Asn1Config.config -&gt; string list -&gt; schema
  val <a href="#val-modulenames">moduleNames</a> : schema -&gt; string list
  val <a href="#val-typenames">typeNames</a> : schema * string -&gt; string list
  val <a href="#val-lookuptype">lookupType</a> : schema * string -&gt; asn_type option
  val <a href="#val-lookupvalue">lookupValue</a> : schema * string -&gt; Asn1.value option
  val <a href="#val-resolveopentype">resolveOpenType</a> : schema * string * Asn1.value -&gt; asn_type option
  val <a href="#val-effectivebounds">effectiveBounds</a> : schema * asn_type -&gt; effective_bounds
  val <a href="#val-validate">validate</a> : {<a href="#fld-validate.schema">schema</a> : schema, <a href="#fld-validate.typename">typeName</a> : string, <a href="#fld-validate.value">value</a> : Asn1.value} -&gt; Asn1Pos.error list
  val <a href="#val-moduletodoc">moduleToDoc</a> : Asn1Config.emit_config -&gt; module_ast -&gt; Asn1.role Pretty.doc
  val <a href="#val-formatmodule">formatModule</a> : Asn1Config.emit_config -&gt; module_ast -&gt; string
end
</pre>

### <a name="type-default_tags"></a>`default_tags`

```sml
datatype default_tags =
    ExplicitTags
  | ImplicitTags
  | AutomaticTags
```

Module-level default tagging mode (`EXPLICIT TAGS` is the X.680 default).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-explicittags"></a>`ExplicitTags` |  |  |
| <a name="con-implicittags"></a>`ImplicitTags` |  |  |
| <a name="con-automatictags"></a>`AutomaticTags` |  |  |

### <a name="type-endpoint"></a>`endpoint`

```sml
datatype endpoint =
    EpMin
  | EpMax
  | EpValue of Asn1.value
```

Integer or value endpoint in a subtype range constraint.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-epmin"></a>`EpMin` |  |  |
| <a name="con-epmax"></a>`EpMax` |  |  |
| <a name="con-epvalue"></a>`EpValue` | `Asn1.value` |  |

### <a name="type-constraint"></a>`constraint`

```sml
datatype constraint =
    CSingleValue of Asn1.value
  | CValueRange of {low : endpoint, lowOpen : bool, high : endpoint, highOpen : bool}
  | CSize of constraint
  | CFrom of constraint
  | CContainedSubtype of string
  | CPattern of string
  | CInnerType of (string * component_presence * constraint option) list
  | CTable of {objectSet : string, relation : string list}
  | CUnion of constraint list
  | CIntersection of constraint list
  | CExcept of constraint * constraint
  | CExtensible of {root : constraint, extension : constraint option}
```

Subtype constraint AST (ITU-T X.680 sections 49-51 and X.682).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-csinglevalue"></a>`CSingleValue` | `Asn1.value` |  |
| <a name="con-cvaluerange"></a>`CValueRange` | `{low : endpoint, lowOpen : bool, high : endpoint, highOpen : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cvaluerange.low"></a>`low` | `endpoint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cvaluerange.lowopen"></a>`lowOpen` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cvaluerange.high"></a>`high` | `endpoint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cvaluerange.highopen"></a>`highOpen` | `bool` |  |
| <a name="con-csize"></a>`CSize` | `constraint` |  |
| <a name="con-cfrom"></a>`CFrom` | `constraint` |  |
| <a name="con-ccontainedsubtype"></a>`CContainedSubtype` | `string` |  |
| <a name="con-cpattern"></a>`CPattern` | `string` |  |
| <a name="con-cinnertype"></a>`CInnerType` | `(string * component_presence * constraint option) list` |  |
| <a name="con-ctable"></a>`CTable` | `{objectSet : string, relation : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ctable.objectset"></a>`objectSet` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ctable.relation"></a>`relation` | `string list` |  |
| <a name="con-cunion"></a>`CUnion` | `constraint list` |  |
| <a name="con-cintersection"></a>`CIntersection` | `constraint list` |  |
| <a name="con-cexcept"></a>`CExcept` | `constraint * constraint` |  |
| <a name="con-cextensible"></a>`CExtensible` | `{root : constraint, extension : constraint option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cextensible.root"></a>`root` | `constraint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cextensible.extension"></a>`extension` | `constraint option` |  |

### <a name="type-component_presence"></a>`component_presence`

```sml
datatype component_presence = Present | Absent | OptionalPresence
```

Component presence specification inside `WITH COMPONENTS`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-present"></a>`Present` |  |  |
| <a name="con-absent"></a>`Absent` |  |  |
| <a name="con-optionalpresence"></a>`OptionalPresence` |  |  |

### <a name="type-named_num"></a>`named_num`

```sml
type named_num = {name : string, value : IntInf.int}
```

Named integer, enumerated, or bit-string item.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-named_num.name"></a>`name` | `string` |  |
| <a name="fld-named_num.value"></a>`value` | `IntInf.int` |  |

### <a name="type-component_data"></a>`component_data`

```sml
type 't component_data = {
  name : string,
  typ : 't,
  optional : bool,
  defaultVal : Asn1.value option,
  extensionGroup : int option
}
```

Component specification parameterized by its type AST.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-component_data.name"></a>`name` | `string` |  |
| <a name="fld-component_data.typ"></a>`typ` | `'t` |  |
| <a name="fld-component_data.optional"></a>`optional` | `bool` |  |
| <a name="fld-component_data.defaultval"></a>`defaultVal` | `Asn1.value option` |  |
| <a name="fld-component_data.extensiongroup"></a>`extensionGroup` | `int option` |  |

### <a name="type-choice_alt_data"></a>`choice_alt_data`

```sml
type 't choice_alt_data = {
  name : string,
  typ : 't,
  extensionGroup : int option
}
```

Choice alternative parameterized by its type AST.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-choice_alt_data.name"></a>`name` | `string` |  |
| <a name="fld-choice_alt_data.typ"></a>`typ` | `'t` |  |
| <a name="fld-choice_alt_data.extensiongroup"></a>`extensionGroup` | `int option` |  |

### <a name="type-asn_type"></a>`asn_type`

```sml
datatype asn_type =
    TBoolean
  | TInteger of {named : named_num list}
  | TEnumerated of {root : named_num list, extensible : bool, extensions : named_num list}
  | TBitString of {named : named_num list}
  | TOctetString
  | TNull
  | TOid
  | TRelOid
  | TReal
  | TString of Asn1Tag.tag
  | TUtcTime
  | TGeneralizedTime
  | TTime
  | TDate
  | TTimeOfDay
  | TDateTime
  | TDuration
  | TAny of {definedBy : string option}
  | TOpenType of {className : string, fieldName : string}
  | TSequence of {components : asn_type component_data list, extensible : bool}
  | TSet of {components : asn_type component_data list, extensible : bool}
  | TSequenceOf of {elemName : string option, elemType : asn_type}
  | TSetOf of {elemName : string option, elemType : asn_type}
  | TChoice of {alternatives : asn_type choice_alt_data list, extensible : bool}
  | TTagged of {tagClass : Asn1Tag.tag_class, number : IntInf.int, mode : Asn1Tag.tag_mode option, inner : asn_type}
  | TConstrained of {base : asn_type, constraints : constraint list}
  | TRef of {moduleName : string option, typeName : string, actualParams : asn_type list}
  | TSelection of {fieldName : string, choiceType : asn_type}
```

Full ITU-T X.680-X.683 type expression AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tboolean"></a>`TBoolean` |  |  |
| <a name="con-tinteger"></a>`TInteger` | `{named : named_num list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tinteger.named"></a>`named` | `named_num list` |  |
| <a name="con-tenumerated"></a>`TEnumerated` | `{root : named_num list, extensible : bool, extensions : named_num list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tenumerated.root"></a>`root` | `named_num list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tenumerated.extensible"></a>`extensible` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tenumerated.extensions"></a>`extensions` | `named_num list` |  |
| <a name="con-tbitstring"></a>`TBitString` | `{named : named_num list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tbitstring.named"></a>`named` | `named_num list` |  |
| <a name="con-toctetstring"></a>`TOctetString` |  |  |
| <a name="con-tnull"></a>`TNull` |  |  |
| <a name="con-toid"></a>`TOid` |  |  |
| <a name="con-treloid"></a>`TRelOid` |  |  |
| <a name="con-treal"></a>`TReal` |  |  |
| <a name="con-tstring"></a>`TString` | `Asn1Tag.tag` |  |
| <a name="con-tutctime"></a>`TUtcTime` |  |  |
| <a name="con-tgeneralizedtime"></a>`TGeneralizedTime` |  |  |
| <a name="con-ttime"></a>`TTime` |  |  |
| <a name="con-tdate"></a>`TDate` |  |  |
| <a name="con-ttimeofday"></a>`TTimeOfDay` |  |  |
| <a name="con-tdatetime"></a>`TDateTime` |  |  |
| <a name="con-tduration"></a>`TDuration` |  |  |
| <a name="con-tany"></a>`TAny` | `{definedBy : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tany.definedby"></a>`definedBy` | `string option` |  |
| <a name="con-topentype"></a>`TOpenType` | `{className : string, fieldName : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-topentype.classname"></a>`className` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-topentype.fieldname"></a>`fieldName` | `string` |  |
| <a name="con-tsequence"></a>`TSequence` | `{components : asn_type component_data list, extensible : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsequence.components"></a>`components` | `asn_type component_data list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsequence.extensible"></a>`extensible` | `bool` |  |
| <a name="con-tset"></a>`TSet` | `{components : asn_type component_data list, extensible : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tset.components"></a>`components` | `asn_type component_data list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tset.extensible"></a>`extensible` | `bool` |  |
| <a name="con-tsequenceof"></a>`TSequenceOf` | `{elemName : string option, elemType : asn_type}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsequenceof.elemname"></a>`elemName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsequenceof.elemtype"></a>`elemType` | `asn_type` |  |
| <a name="con-tsetof"></a>`TSetOf` | `{elemName : string option, elemType : asn_type}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsetof.elemname"></a>`elemName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsetof.elemtype"></a>`elemType` | `asn_type` |  |
| <a name="con-tchoice"></a>`TChoice` | `{alternatives : asn_type choice_alt_data list, extensible : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tchoice.alternatives"></a>`alternatives` | `asn_type choice_alt_data list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tchoice.extensible"></a>`extensible` | `bool` |  |
| <a name="con-ttagged"></a>`TTagged` | `{tagClass : Asn1Tag.tag_class, number : IntInf.int, mode : Asn1Tag.tag_mode option, inner : asn_type}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ttagged.tagclass"></a>`tagClass` | `Asn1Tag.tag_class` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ttagged.number"></a>`number` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ttagged.mode"></a>`mode` | `Asn1Tag.tag_mode option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ttagged.inner"></a>`inner` | `asn_type` |  |
| <a name="con-tconstrained"></a>`TConstrained` | `{base : asn_type, constraints : constraint list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tconstrained.base"></a>`base` | `asn_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tconstrained.constraints"></a>`constraints` | `constraint list` |  |
| <a name="con-tref"></a>`TRef` | `{moduleName : string option, typeName : string, actualParams : asn_type list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tref.modulename"></a>`moduleName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tref.typename"></a>`typeName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tref.actualparams"></a>`actualParams` | `asn_type list` |  |
| <a name="con-tselection"></a>`TSelection` | `{fieldName : string, choiceType : asn_type}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tselection.fieldname"></a>`fieldName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tselection.choicetype"></a>`choiceType` | `asn_type` |  |

### <a name="type-component"></a>`component`

```sml
type component = asn_type component_data
```

A `SEQUENCE` or `SET` component specification.

### <a name="type-choice_alt"></a>`choice_alt`

```sml
type choice_alt = asn_type choice_alt_data
```

A `CHOICE` alternative specification.

### <a name="type-class_field"></a>`class_field`

```sml
datatype class_field =
    TypeField of {name : string, optional : bool, defaultType : asn_type option}
  | FixedTypeValueField of {name : string, typ : asn_type, unique : bool, optional : bool}
  | VariableTypeValueField of {name : string, typeField : string, optional : bool}
  | ObjectSetField of {name : string, className : string, optional : bool}
```

Information Object Class field specification (ITU-T X.681).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typefield"></a>`TypeField` | `{name : string, optional : bool, defaultType : asn_type option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typefield.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typefield.optional"></a>`optional` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typefield.defaulttype"></a>`defaultType` | `asn_type option` |  |
| <a name="con-fixedtypevaluefield"></a>`FixedTypeValueField` | `{name : string, typ : asn_type, unique : bool, optional : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedtypevaluefield.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedtypevaluefield.typ"></a>`typ` | `asn_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedtypevaluefield.unique"></a>`unique` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedtypevaluefield.optional"></a>`optional` | `bool` |  |
| <a name="con-variabletypevaluefield"></a>`VariableTypeValueField` | `{name : string, typeField : string, optional : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-variabletypevaluefield.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-variabletypevaluefield.typefield"></a>`typeField` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-variabletypevaluefield.optional"></a>`optional` | `bool` |  |
| <a name="con-objectsetfield"></a>`ObjectSetField` | `{name : string, className : string, optional : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetfield.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetfield.classname"></a>`className` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetfield.optional"></a>`optional` | `bool` |  |

### <a name="type-assignment"></a>`assignment`

```sml
datatype assignment =
    TypeAssign of {name : string, params : string list, typ : asn_type, span : Asn1Pos.span}
  | ValueAssign of {name : string, typ : asn_type, value : Asn1.value, span : Asn1Pos.span}
  | ClassAssign of {name : string, fields : class_field list, span : Asn1Pos.span}
  | ObjectAssign of {name : string, className : string, bindings : (string * object_entry) list, span : Asn1Pos.span}
  | ObjectSetAssign of {name : string, className : string, objects : string list, extensible : bool, span : Asn1Pos.span}
```

Top-level module assignment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typeassign"></a>`TypeAssign` | `{name : string, params : string list, typ : asn_type, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typeassign.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typeassign.params"></a>`params` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typeassign.typ"></a>`typ` | `asn_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typeassign.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-valueassign"></a>`ValueAssign` | `{name : string, typ : asn_type, value : Asn1.value, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-valueassign.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-valueassign.typ"></a>`typ` | `asn_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-valueassign.value"></a>`value` | `Asn1.value` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-valueassign.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-classassign"></a>`ClassAssign` | `{name : string, fields : class_field list, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classassign.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classassign.fields"></a>`fields` | `class_field list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classassign.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-objectassign"></a>`ObjectAssign` | `{name : string, className : string, bindings : (string * object_entry) list, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectassign.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectassign.classname"></a>`className` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectassign.bindings"></a>`bindings` | `(string * object_entry) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectassign.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-objectsetassign"></a>`ObjectSetAssign` | `{name : string, className : string, objects : string list, extensible : bool, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetassign.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetassign.classname"></a>`className` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetassign.objects"></a>`objects` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetassign.extensible"></a>`extensible` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-objectsetassign.span"></a>`span` | `Asn1Pos.span` |  |

### <a name="type-object_entry"></a>`object_entry`

```sml
datatype object_entry =
    ObjType of asn_type
  | ObjValue of Asn1.value
```

Information object field binding (type or value entry).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-objtype"></a>`ObjType` | `asn_type` |  |
| <a name="con-objvalue"></a>`ObjValue` | `Asn1.value` |  |

### <a name="type-import_group"></a>`import_group`

```sml
type import_group = {
  symbols : string list,
  fromModule : string,
  fromOid : Asn1Oid.oid option
}
```

Import clause `SYMBOLS FROM ModuleName [oid]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import_group.symbols"></a>`symbols` | `string list` |  |
| <a name="fld-import_group.frommodule"></a>`fromModule` | `string` |  |
| <a name="fld-import_group.fromoid"></a>`fromOid` | `Asn1Oid.oid option` |  |

### <a name="type-module_ast"></a>`module_ast`

```sml
type module_ast = {
  name : string,
  oid : Asn1Oid.oid option,
  defaultTags : default_tags,
  extensibilityImplied : bool,
  exports : string list option,
  imports : import_group list,
  assignments : assignment list,
  span : Asn1Pos.span
}
```

Parsed ASN.1 module AST.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-module_ast.name"></a>`name` | `string` |  |
| <a name="fld-module_ast.oid"></a>`oid` | `Asn1Oid.oid option` |  |
| <a name="fld-module_ast.defaulttags"></a>`defaultTags` | `default_tags` |  |
| <a name="fld-module_ast.extensibilityimplied"></a>`extensibilityImplied` | `bool` |  |
| <a name="fld-module_ast.exports"></a>`exports` | `string list option` |  |
| <a name="fld-module_ast.imports"></a>`imports` | `import_group list` |  |
| <a name="fld-module_ast.assignments"></a>`assignments` | `assignment list` |  |
| <a name="fld-module_ast.span"></a>`span` | `Asn1Pos.span` |  |

### <a name="type-schema"></a>`schema`

```sml
type schema
```

Compiled, linked, tag-resolved, constraint-normalized schema environment.

### <a name="type-effective_bounds"></a>`effective_bounds`

```sml
type effective_bounds = {
  lower : IntInf.int option,
  upper : IntInf.int option,
  extensible : bool
}
```

Effective PER/OER numeric or size constraint bounds computed by the compiler.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-effective_bounds.lower"></a>`lower` | `IntInf.int option` |  |
| <a name="fld-effective_bounds.upper"></a>`upper` | `IntInf.int option` |  |
| <a name="fld-effective_bounds.extensible"></a>`extensible` | `bool` |  |

### <a name="val-parsemodules"></a>`parseModules`

```sml
val parseModules : Asn1Config.config -> string -> module_ast list
```

`parseModules cfg text` parses one or more `.asn` modules from `text`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Lexical`, `Schema`, or `Limit`).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : Asn1Config.config -> string -> module_ast list
```

`parseFile cfg path` reads and parses a `.asn`/`.asn1` source file.

### <a name="val-compile"></a>`compile`

```sml
val compile : Asn1Config.config -> module_ast list -> schema
```

`compile cfg modules` links and compiles `modules` into a tag-resolved schema.

Expands `IMPORTS`/`EXPORTS`, `COMPONENTS OF`, and X.683 parameterized
instantiations, applies `EXPLICIT`/`IMPLICIT`/`AUTOMATIC TAGS` (enforcing
X.680 section 31.2.7 on `CHOICE`/open types), resolves X.681 object sets,
and detects cyclic type aliases.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Schema` or `Limit`) on unresolved symbols or cycles.

### <a name="val-compilestring"></a>`compileString`

```sml
val compileString : Asn1Config.config -> string -> schema
```

`compileString cfg text` parses and compiles one or more modules in one step.

**Example** `Asn1Schema.moduleNames (Asn1Schema.compileString Asn1Config.der "M DEFINITIONS ::= BEGIN A ::= INTEGER END") = ["M"]`

### <a name="val-compilefiles"></a>`compileFiles`

```sml
val compileFiles : Asn1Config.config -> string list -> schema
```

`compileFiles cfg paths` parses and links multiple `.asn` files together.

### <a name="val-modulenames"></a>`moduleNames`

```sml
val moduleNames : schema -> string list
```

`moduleNames s` returns all compiled module names in `s`.

### <a name="val-typenames"></a>`typeNames`

```sml
val typeNames : schema * string -> string list
```

`typeNames (s, modName)` returns all type assignment names in `modName`.

### <a name="val-lookuptype"></a>`lookupType`

```sml
val lookupType : schema * string -> asn_type option
```

`lookupType (s, name)` resolves `"TypeName"` or `"ModuleName.TypeName"`.

### <a name="val-lookupvalue"></a>`lookupValue`

```sml
val lookupValue : schema * string -> Asn1.value option
```

`lookupValue (s, name)` resolves a compiled value assignment.

### <a name="val-resolveopentype"></a>`resolveOpenType`

```sml
val resolveOpenType : schema * string * Asn1.value -> asn_type option
```

`resolveOpenType (s, objectSetName, keyVal)` resolves an X.681 open type in
`objectSetName` matching `UNIQUE` key `keyVal`, or `NONE`.

### <a name="val-effectivebounds"></a>`effectiveBounds`

```sml
val effectiveBounds : schema * asn_type -> effective_bounds
```

`effectiveBounds (s, typ)` computes effective PER/OER integer or `SIZE` bounds.

### <a name="val-validate"></a>`validate`

```sml
val validate : {schema : schema, typeName : string, value : Asn1.value} -> Asn1Pos.error list
```

`validate {schema, typeName, value}` checks `value` against `typeName`.

Returns diagnostic errors for any type or subtype constraint violation
(the empty list indicates a valid value).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validate.schema"></a>`schema` | `schema` |  |
| <a name="fld-validate.typename"></a>`typeName` | `string` |  |
| <a name="fld-validate.value"></a>`value` | `Asn1.value` |  |

### <a name="val-moduletodoc"></a>`moduleToDoc`

```sml
val moduleToDoc : Asn1Config.emit_config -> module_ast -> Asn1.role Pretty.doc
```

`moduleToDoc emit m` renders `m` as a syntax-annotated `Asn1.role Pretty.doc`.

### <a name="val-formatmodule"></a>`formatModule`

```sml
val formatModule : Asn1Config.emit_config -> module_ast -> string
```

`formatModule emit m` renders `m` back to formatted `.asn` source text.

---

<sub>Generated by runedoc from lib/asn1/asn1\_schema\_sig.sml; do not edit.</sub>
