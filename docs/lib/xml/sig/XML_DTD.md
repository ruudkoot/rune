# signature XML_DTD

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_DTD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_dtd\_sig.sml](../../../../lib/xml/xml_dtd_sig.sml) |

## Synopsis

```sml
signature XML_DTD
structure XmlDtd : XML_DTD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlDtd`](../str/XmlDtd.md) |  | [lib/xml/xml\_dtd.sml](../../../../lib/xml/xml_dtd.sml) |

XML Document Type Definitions (DTD): attribute types, default declarations,
content models, notations, unparsed entities and compiled DTD state.

When DTD validation is active, element content models are checked for
1-unambiguity (Brueggemann-Klein 1993, XML 1.0 section 3.2.1 / Appendix E)
and compiled directly to deterministic Glushkov automata whose runtime
state per open element is a single integer.

## Contents

[Shared Brueggemann-Klein 1-unambiguous Glushkov DFA compiler](#shared-brueggemann-klein-1-unambiguous-glushkov-dfa-compiler)

## Interface

<pre>
signature XML_DTD =
sig
  datatype <a href="#type-attr_type">attr_type</a> =
      <a href="#con-cdata">CData</a>
    | <a href="#con-id">Id</a>
    | <a href="#con-idref">IdRef</a>
    | <a href="#con-idrefs">IdRefs</a>
    | <a href="#con-entity">Entity</a>
    | <a href="#con-entities">Entities</a>
    | <a href="#con-nmtoken">Nmtoken</a>
    | <a href="#con-nmtokens">Nmtokens</a>
    | <a href="#con-notationattr">NotationAttr</a> of string list
    | <a href="#con-enumeration">Enumeration</a> of string list
  datatype <a href="#type-default_decl">default_decl</a> =
      <a href="#con-required">Required</a>
    | <a href="#con-implied">Implied</a>
    | <a href="#con-default">Default</a> of string
    | <a href="#con-fixed">Fixed</a> of string
  datatype <a href="#type-content_particle">content_particle</a> =
      <a href="#con-namecp">NameCp</a> of string
    | <a href="#con-choicecp">ChoiceCp</a> of content_particle list
    | <a href="#con-seqcp">SeqCp</a> of content_particle list
    | <a href="#con-optcp">OptCp</a> of content_particle
    | <a href="#con-starcp">StarCp</a> of content_particle
    | <a href="#con-pluscp">PlusCp</a> of content_particle
  datatype <a href="#type-content_spec">content_spec</a> =
      <a href="#con-emptyspec">EmptySpec</a>
    | <a href="#con-anyspec">AnySpec</a>
    | <a href="#con-mixedspec">MixedSpec</a> of string list
    | <a href="#con-childrenspec">ChildrenSpec</a> of content_particle
  type <a href="#type-notation_info">notation_info</a> = {
    <a href="#fld-notation_info.name">name</a> : string,
    <a href="#fld-notation_info.publicid">publicId</a> : string option,
    <a href="#fld-notation_info.systemid">systemId</a> : string option,
    <a href="#fld-notation_info.baseuri">baseUri</a> : string option
  }
  type <a href="#type-unparsed_entity_info">unparsed_entity_info</a> = {
    <a href="#fld-unparsed_entity_info.name">name</a> : string,
    <a href="#fld-unparsed_entity_info.publicid">publicId</a> : string option,
    <a href="#fld-unparsed_entity_info.systemid">systemId</a> : string,
    <a href="#fld-unparsed_entity_info.notationname">notationName</a> : string,
    <a href="#fld-unparsed_entity_info.baseuri">baseUri</a> : string option
  }
  type <a href="#type-dtd">dtd</a>
  val <a href="#val-empty">empty</a> : dtd
  val <a href="#val-notations">notations</a> : dtd -&gt; notation_info list
  val <a href="#val-unparsedentities">unparsedEntities</a> : dtd -&gt; unparsed_entity_info list
  val <a href="#val-alldeclarationsprocessed">allDeclarationsProcessed</a> : dtd -&gt; bool
  type <a href="#type-dfa">dfa</a> = {
    <a href="#fld-dfa.numstates">numStates</a> : int,
    <a href="#fld-dfa.accepting">accepting</a> : bool vector,
    <a href="#fld-dfa.transitions">transitions</a> : int StringMap.map vector
  }
  datatype <a href="#type-compile_result">compile_result</a> =
      <a href="#con-dfaok">DfaOk</a> of dfa
    | <a href="#con-dfaambiguous">DfaAmbiguous</a> of string
    | <a href="#con-dfatoolarge">DfaTooLarge</a> of int
  val <a href="#val-compileglushkov">compileGlushkov</a> : {
    <a href="#fld-compileglushkov.maxstates">maxStates</a> : int option,
    <a href="#fld-compileglushkov.particle">particle</a> : content_particle,
    <a href="#fld-compileglushkov.nullabletok">nullableTok</a> : string option
  } -&gt; compile_result
  val <a href="#val-stepdfa">stepDfa</a> : dfa * int * string -&gt; int option
  val <a href="#val-isacceptingdfa">isAcceptingDfa</a> : dfa * int -&gt; bool
end
</pre>

### <a name="type-attr_type"></a>`attr_type`

```sml
datatype attr_type =
    CData
  | Id
  | IdRef
  | IdRefs
  | Entity
  | Entities
  | Nmtoken
  | Nmtokens
  | NotationAttr of string list
  | Enumeration of string list
```

Declared type of an attribute from `<!ATTLIST ...>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cdata"></a>`CData` |  |  |
| <a name="con-id"></a>`Id` |  |  |
| <a name="con-idref"></a>`IdRef` |  |  |
| <a name="con-idrefs"></a>`IdRefs` |  |  |
| <a name="con-entity"></a>`Entity` |  |  |
| <a name="con-entities"></a>`Entities` |  |  |
| <a name="con-nmtoken"></a>`Nmtoken` |  |  |
| <a name="con-nmtokens"></a>`Nmtokens` |  |  |
| <a name="con-notationattr"></a>`NotationAttr` | `string list` |  |
| <a name="con-enumeration"></a>`Enumeration` | `string list` |  |

### <a name="type-default_decl"></a>`default_decl`

```sml
datatype default_decl =
    Required
  | Implied
  | Default of string
  | Fixed of string
```

Defaulting mode of an attribute declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-required"></a>`Required` |  |  |
| <a name="con-implied"></a>`Implied` |  |  |
| <a name="con-default"></a>`Default` | `string` |  |
| <a name="con-fixed"></a>`Fixed` | `string` |  |

### <a name="type-content_particle"></a>`content_particle`

```sml
datatype content_particle =
    NameCp of string
  | ChoiceCp of content_particle list
  | SeqCp of content_particle list
  | OptCp of content_particle
  | StarCp of content_particle
  | PlusCp of content_particle
```

A particle inside an element-only content model (`<!ELEMENT ...>`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-namecp"></a>`NameCp` | `string` |  |
| <a name="con-choicecp"></a>`ChoiceCp` | `content_particle list` |  |
| <a name="con-seqcp"></a>`SeqCp` | `content_particle list` |  |
| <a name="con-optcp"></a>`OptCp` | `content_particle` |  |
| <a name="con-starcp"></a>`StarCp` | `content_particle` |  |
| <a name="con-pluscp"></a>`PlusCp` | `content_particle` |  |

### <a name="type-content_spec"></a>`content_spec`

```sml
datatype content_spec =
    EmptySpec
  | AnySpec
  | MixedSpec of string list
  | ChildrenSpec of content_particle
```

The content specification of an `<!ELEMENT ...>` declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptyspec"></a>`EmptySpec` |  |  |
| <a name="con-anyspec"></a>`AnySpec` |  |  |
| <a name="con-mixedspec"></a>`MixedSpec` | `string list` |  |
| <a name="con-childrenspec"></a>`ChildrenSpec` | `content_particle` |  |

### <a name="type-notation_info"></a>`notation_info`

```sml
type notation_info = {
  name : string,
  publicId : string option,
  systemId : string option,
  baseUri : string option
}
```

An Infoset Notation Information Item (`<!NOTATION ...>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-notation_info.name"></a>`name` | `string` |  |
| <a name="fld-notation_info.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-notation_info.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-notation_info.baseuri"></a>`baseUri` | `string option` |  |

### <a name="type-unparsed_entity_info"></a>`unparsed_entity_info`

```sml
type unparsed_entity_info = {
  name : string,
  publicId : string option,
  systemId : string,
  notationName : string,
  baseUri : string option
}
```

An Infoset Unparsed Entity Information Item (`<!ENTITY ... NDATA ...>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unparsed_entity_info.name"></a>`name` | `string` |  |
| <a name="fld-unparsed_entity_info.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-unparsed_entity_info.systemid"></a>`systemId` | `string` |  |
| <a name="fld-unparsed_entity_info.notationname"></a>`notationName` | `string` |  |
| <a name="fld-unparsed_entity_info.baseuri"></a>`baseUri` | `string option` |  |

### <a name="type-dtd"></a>`dtd`

```sml
type dtd
```

Compiled DTD holding element DFAs, attribute lists, entities and notations.

### <a name="val-empty"></a>`empty`

```sml
val empty : dtd
```

The empty DTD containing no declarations.

**Example** `null (notations empty) andalso null (unparsedEntities empty) andalso allDeclarationsProcessed empty`

### <a name="val-notations"></a>`notations`

```sml
val notations : dtd -> notation_info list
```

`notations d` is the list of notations declared in `d`, ordered by name.

### <a name="val-unparsedentities"></a>`unparsedEntities`

```sml
val unparsedEntities : dtd -> unparsed_entity_info list
```

`unparsedEntities d` is the list of unparsed entities declared in `d`,
ordered by name.

### <a name="val-alldeclarationsprocessed"></a>`allDeclarationsProcessed`

```sml
val allDeclarationsProcessed : dtd -> bool
```

`allDeclarationsProcessed d` is whether all DTD declarations were read
(Infoset `[all declarations processed]`).

It is `false` in non-validating mode when an external DTD subset or
external parameter entity was not read.

## Shared Brueggemann-Klein 1-unambiguous Glushkov DFA compiler

### <a name="type-dfa"></a>`dfa`

```sml
type dfa = {
  numStates : int,
  accepting : bool vector,
  transitions : int StringMap.map vector
}
```

Deterministic Glushkov automaton for a 1-unambiguous content model.
State `0` is the start state; states `1..m` correspond to leaf positions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dfa.numstates"></a>`numStates` | `int` |  |
| <a name="fld-dfa.accepting"></a>`accepting` | `bool vector` |  |
| <a name="fld-dfa.transitions"></a>`transitions` | `int StringMap.map vector` |  |

### <a name="type-compile_result"></a>`compile_result`

```sml
datatype compile_result =
    DfaOk of dfa
  | DfaAmbiguous of string
  | DfaTooLarge of int
```

Result of compiling a content particle with 1-unambiguity checking.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dfaok"></a>`DfaOk` | `dfa` |  |
| <a name="con-dfaambiguous"></a>`DfaAmbiguous` | `string` |  |
| <a name="con-dfatoolarge"></a>`DfaTooLarge` | `int` |  |

### <a name="val-compileglushkov"></a>`compileGlushkov`

```sml
val compileGlushkov : {
  maxStates : int option,
  particle : content_particle,
  nullableTok : string option
} -> compile_result
```

`compileGlushkov {maxStates, particle, nullableTok}` checks 1-unambiguity
and compiles `particle` to a Glushkov DFA capped at `maxStates`.

Treats leaf tokens matching `nullableTok` (e.g. `SOME "#PCDATA"` for
SGML mixed content) as nullable and repeatable.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compileglushkov.maxstates"></a>`maxStates` | `int option` |  |
| <a name="fld-compileglushkov.particle"></a>`particle` | `content_particle` |  |
| <a name="fld-compileglushkov.nullabletok"></a>`nullableTok` | `string option` |  |

### <a name="val-stepdfa"></a>`stepDfa`

```sml
val stepDfa : dfa * int * string -> int option
```

`stepDfa (dfa, state, elemName)` advances `dfa` from `state` on `elemName`,
returning `SOME nextState` or `NONE` if rejected.

### <a name="val-isacceptingdfa"></a>`isAcceptingDfa`

```sml
val isAcceptingDfa : dfa * int -> bool
```

`isAcceptingDfa (dfa, state)` is `true` iff `state` is an accepting state
of `dfa`.

---

<sub>Generated by runedoc from lib/xml/xml\_dtd\_sig.sml; do not edit.</sub>
