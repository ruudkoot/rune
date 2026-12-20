# signature CL_SUBTYPE

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_SUBTYPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_subtype\_sig.sml](../../../../../lib/language/lisp/runtime/cl_subtype_sig.sml) |

## Synopsis

```sml
signature CL_SUBTYPE
structure ClSubtype :> CL_SUBTYPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClSubtype`](../str/ClSubtype.md) | Core Common Lisp type specifier engine with Baker/BDD `SUBTYPEP`, `TYPEP`, `TYPE-OF`, `COERCE`, `UPGRADED-ARRAY-ELEMENT-TYPE`, `UPGRADED-COMPLEX-PART-TYPE`, and `DEFTYPE`/class registries ([`CL_SUBTYPE`](CL_SUBTYPE.md)). | [lib/language/lisp/runtime/cl\_subtype.sml](../../../../../lib/language/lisp/runtime/cl_subtype.sml) |

Core Common Lisp type specifier engine: `TYPEP`, Baker/BDD-backed
`SUBTYPEP`, `TYPE-OF`, `COERCE`, `UPGRADED-ARRAY-ELEMENT-TYPE`,
`UPGRADED-COMPLEX-PART-TYPE`, and `DEFTYPE`/class registries
(docs/plans/language/lisp.md, M7, M12).

## Contents

[Extensible hooks (\`M12\` / \`M17\`)](#extensible-hooks-m12--m17) &middot;
[DEFTYPE and class hierarchy registries](#deftype-and-class-hierarchy-registries) &middot;
[Core operations](#core-operations)

## Interface

<pre>
signature CL_SUBTYPE =
sig
  datatype <a href="#type-bound">bound</a> =
      <a href="#con-boundopen">BoundOpen</a>
    | <a href="#con-boundinc">BoundInc</a> of ClVal.cl_val
    | <a href="#con-boundexc">BoundExc</a> of ClVal.cl_val
  datatype <a href="#type-class_kind">class_kind</a> =
      <a href="#con-classbuiltin">ClassBuiltIn</a>
    | <a href="#con-classstructure">ClassStructure</a>
    | <a href="#con-classstandard">ClassStandard</a>
    | <a href="#con-classcondition">ClassCondition</a>
  datatype <a href="#type-type_spec">type_spec</a> =
      <a href="#con-tsatom">TSAtom</a> of ClVal.cl_val
    | <a href="#con-tsand">TSAnd</a> of type_spec list
    | <a href="#con-tsor">TSOr</a> of type_spec list
    | <a href="#con-tsnot">TSNot</a> of type_spec
    | <a href="#con-tsmember">TSMember</a> of ClVal.cl_val list
    | <a href="#con-tseql">TSEql</a> of ClVal.cl_val
    | <a href="#con-tssatisfies">TSSatisfies</a> of ClVal.cl_val
    | <a href="#con-tscons">TSCons</a> of type_spec * type_spec
    | <a href="#con-tsnumrange">TSNumRange</a> of string * bound * bound
    | <a href="#con-tsmod">TSMod</a> of IntInf.int
    | <a href="#con-tssignedbyte">TSSignedByte</a> of int option
    | <a href="#con-tsunsignedbyte">TSUnsignedByte</a> of int option
    | <a href="#con-tsarray">TSArray</a> of {<a href="#fld-tsarray.simple">simple</a> : bool, <a href="#fld-tsarray.elem">elem</a> : type_spec option, <a href="#fld-tsarray.dims">dims</a> : int option list option}
    | <a href="#con-tscomplex">TSComplex</a> of type_spec option
    | <a href="#con-tsfunction">TSFunction</a> of {<a href="#fld-tsfunction.args">args</a> : ClVal.cl_val option, <a href="#fld-tsfunction.ret">ret</a> : type_spec option}
    | <a href="#con-tsvalues">TSValues</a> of {<a href="#fld-tsvalues.req">req</a> : type_spec list, <a href="#fld-tsvalues.opt">opt</a> : type_spec list, <a href="#fld-tsvalues.rest">rest</a> : type_spec option}
    | <a href="#con-tsunknown">TSUnknown</a> of ClVal.cl_val
  type <a href="#type-deftype_hook">deftype_hook</a> = ClVal.cl_val -&gt; ClVal.cl_val option
  type <a href="#type-typep_hook">typep_hook</a> = ClVal.cl_val * ClVal.cl_val -&gt; bool option
  type <a href="#type-subtypep_hook">subtypep_hook</a> = ClVal.cl_val * ClVal.cl_val -&gt; (bool * bool) option
  type <a href="#type-coerce_hook">coerce_hook</a> = ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val option
  type <a href="#type-type_of_hook">type_of_hook</a> = ClVal.cl_val -&gt; ClVal.cl_val option
  val <a href="#val-deftypehook">deftypeHook</a> : deftype_hook ref
  val <a href="#val-typephook">typepHook</a> : typep_hook ref
  val <a href="#val-subtypephook">subtypepHook</a> : subtypep_hook ref
  val <a href="#val-coercehook">coerceHook</a> : coerce_hook ref
  val <a href="#val-typeofhook">typeOfHook</a> : type_of_hook ref
  val <a href="#val-registerdeftype">registerDeftype</a> : ClSym.sym * (ClVal.cl_val list -&gt; ClVal.cl_val) -&gt; unit
  val <a href="#val-unregisterdeftype">unregisterDeftype</a> : ClSym.sym -&gt; unit
  val <a href="#val-expanddeftype">expandDeftype</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-registerclass">registerClass</a> : {<a href="#fld-registerclass.name">name</a> : ClSym.sym, <a href="#fld-registerclass.kind">kind</a> : class_kind, <a href="#fld-registerclass.superclasses">superclasses</a> : ClSym.sym list} -&gt; unit
  val <a href="#val-clearregisteredclasses">clearRegisteredClasses</a> : unit -&gt; unit
  val <a href="#val-parsetypespec">parseTypeSpec</a> : ClVal.cl_val -&gt; type_spec
  val <a href="#val-typeof">typeOf</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-typep">typep</a> : ClVal.cl_val * ClVal.cl_val -&gt; bool
  val <a href="#val-subtypep">subtypep</a> : ClVal.cl_val * ClVal.cl_val -&gt; bool * bool
  val <a href="#val-coerce">coerce</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-upgradedarrayelementtype">upgradedArrayElementType</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-upgradedcomplexparttype">upgradedComplexPartType</a> : ClVal.cl_val -&gt; ClVal.cl_val
end
</pre>

### <a name="type-bound"></a>`bound`

```sml
datatype bound =
    BoundOpen
  | BoundInc of ClVal.cl_val
  | BoundExc of ClVal.cl_val
```

Numeric interval endpoint for `(INTEGER lo hi)` and related specifiers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-boundopen"></a>`BoundOpen` |  | `*` unbounded endpoint |
| <a name="con-boundinc"></a>`BoundInc` | `ClVal.cl_val` | inclusive numeric endpoint |
| <a name="con-boundexc"></a>`BoundExc` | `ClVal.cl_val` | exclusive numeric endpoint `(n)` |

### <a name="type-class_kind"></a>`class_kind`

```sml
datatype class_kind =
    ClassBuiltIn
  | ClassStructure
  | ClassStandard
  | ClassCondition
```

Classification of a registered Common Lisp class or struct metatype.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classbuiltin"></a>`ClassBuiltIn` |  | disjoint built-in class |
| <a name="con-classstructure"></a>`ClassStructure` |  | single-inheritance `DEFSTRUCT` structure class |
| <a name="con-classstandard"></a>`ClassStandard` |  | multiple-inheritance CLOS standard class |
| <a name="con-classcondition"></a>`ClassCondition` |  | multiple-inheritance condition class |

### <a name="type-type_spec"></a>`type_spec`

```sml
datatype type_spec =
    TSAtom of ClVal.cl_val
  | TSAnd of type_spec list
  | TSOr of type_spec list
  | TSNot of type_spec
  | TSMember of ClVal.cl_val list
  | TSEql of ClVal.cl_val
  | TSSatisfies of ClVal.cl_val
  | TSCons of type_spec * type_spec
  | TSNumRange of string * bound * bound
  | TSMod of IntInf.int
  | TSSignedByte of int option
  | TSUnsignedByte of int option
  | TSArray of {simple : bool, elem : type_spec option, dims : int option list option}
  | TSComplex of type_spec option
  | TSFunction of {args : ClVal.cl_val option, ret : type_spec option}
  | TSValues of {req : type_spec list, opt : type_spec list, rest : type_spec option}
  | TSUnknown of ClVal.cl_val
```

Parsed Common Lisp type specifier AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tsatom"></a>`TSAtom` | `ClVal.cl_val` |  |
| <a name="con-tsand"></a>`TSAnd` | `type_spec list` |  |
| <a name="con-tsor"></a>`TSOr` | `type_spec list` |  |
| <a name="con-tsnot"></a>`TSNot` | `type_spec` |  |
| <a name="con-tsmember"></a>`TSMember` | `ClVal.cl_val list` |  |
| <a name="con-tseql"></a>`TSEql` | `ClVal.cl_val` |  |
| <a name="con-tssatisfies"></a>`TSSatisfies` | `ClVal.cl_val` |  |
| <a name="con-tscons"></a>`TSCons` | `type_spec * type_spec` |  |
| <a name="con-tsnumrange"></a>`TSNumRange` | `string * bound * bound` |  |
| <a name="con-tsmod"></a>`TSMod` | `IntInf.int` |  |
| <a name="con-tssignedbyte"></a>`TSSignedByte` | `int option` |  |
| <a name="con-tsunsignedbyte"></a>`TSUnsignedByte` | `int option` |  |
| <a name="con-tsarray"></a>`TSArray` | `{simple : bool, elem : type_spec option, dims : int option list option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsarray.simple"></a>`simple` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsarray.elem"></a>`elem` | `type_spec option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsarray.dims"></a>`dims` | `int option list option` |  |
| <a name="con-tscomplex"></a>`TSComplex` | `type_spec option` |  |
| <a name="con-tsfunction"></a>`TSFunction` | `{args : ClVal.cl_val option, ret : type_spec option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsfunction.args"></a>`args` | `ClVal.cl_val option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsfunction.ret"></a>`ret` | `type_spec option` |  |
| <a name="con-tsvalues"></a>`TSValues` | `{req : type_spec list, opt : type_spec list, rest : type_spec option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsvalues.req"></a>`req` | `type_spec list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsvalues.opt"></a>`opt` | `type_spec list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tsvalues.rest"></a>`rest` | `type_spec option` |  |
| <a name="con-tsunknown"></a>`TSUnknown` | `ClVal.cl_val` |  |

## Extensible hooks (\`M12\` / \`M17\`)

### <a name="type-deftype_hook"></a>`deftype_hook`

```sml
type deftype_hook = ClVal.cl_val -> ClVal.cl_val option
```

Callback type for expanding user `DEFTYPE` specifiers.

### <a name="type-typep_hook"></a>`typep_hook`

```sml
type typep_hook = ClVal.cl_val * ClVal.cl_val -> bool option
```

Callback type for custom `TYPEP` checks.

### <a name="type-subtypep_hook"></a>`subtypep_hook`

```sml
type subtypep_hook = ClVal.cl_val * ClVal.cl_val -> (bool * bool) option
```

Callback type for custom `SUBTYPEP` checks.

### <a name="type-coerce_hook"></a>`coerce_hook`

```sml
type coerce_hook = ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val option
```

Callback type for custom `COERCE` targets.

### <a name="type-type_of_hook"></a>`type_of_hook`

```sml
type type_of_hook = ClVal.cl_val -> ClVal.cl_val option
```

Callback type for custom `TYPE-OF` descriptors.

### <a name="val-deftypehook"></a>`deftypeHook`

```sml
val deftypeHook : deftype_hook ref
```

Hook to expand user `DEFTYPE` specifiers (`!deftypeHook spec`).

### <a name="val-typephook"></a>`typepHook`

```sml
val typepHook : typep_hook ref
```

Hook to evaluate custom `TYPEP` checks (`(obj, spec)`).

### <a name="val-subtypephook"></a>`subtypepHook`

```sml
val subtypepHook : subtypep_hook ref
```

Hook to evaluate custom `SUBTYPEP` checks (`(t1, t2)` \-\> `SOME (sub, certain)`).

### <a name="val-coercehook"></a>`coerceHook`

```sml
val coerceHook : coerce_hook ref
```

Hook for custom `COERCE` targets (`(obj, spec)`).

### <a name="val-typeofhook"></a>`typeOfHook`

```sml
val typeOfHook : type_of_hook ref
```

Hook for custom `TYPE-OF` descriptors (`!typeOfHook obj`).

## DEFTYPE and class hierarchy registries

### <a name="val-registerdeftype"></a>`registerDeftype`

```sml
val registerDeftype : ClSym.sym * (ClVal.cl_val list -> ClVal.cl_val) -> unit
```

`registerDeftype (name, expander)` registers a `DEFTYPE` expander for `name`.

### <a name="val-unregisterdeftype"></a>`unregisterDeftype`

```sml
val unregisterDeftype : ClSym.sym -> unit
```

`unregisterDeftype name` removes any registered `DEFTYPE` expander for `name`.

### <a name="val-expanddeftype"></a>`expandDeftype`

```sml
val expandDeftype : ClVal.cl_val -> ClVal.cl_val
```

`expandDeftype spec` recursively expands `DEFTYPE` specifiers in `spec`.

### <a name="val-registerclass"></a>`registerClass`

```sml
val registerClass : {name : ClSym.sym, kind : class_kind, superclasses : ClSym.sym list} -> unit
```

`registerClass spec` registers a class or struct with its kind and direct superclasses.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-registerclass.name"></a>`name` | `ClSym.sym` |  |
| <a name="fld-registerclass.kind"></a>`kind` | `class_kind` |  |
| <a name="fld-registerclass.superclasses"></a>`superclasses` | `ClSym.sym list` |  |

### <a name="val-clearregisteredclasses"></a>`clearRegisteredClasses`

```sml
val clearRegisteredClasses : unit -> unit
```

`clearRegisteredClasses ()` removes all dynamically registered classes.

## Core operations

### <a name="val-parsetypespec"></a>`parseTypeSpec`

```sml
val parseTypeSpec : ClVal.cl_val -> type_spec
```

`parseTypeSpec specVal` parses a Common Lisp symbol or list type specifier.

### <a name="val-typeof"></a>`typeOf`

```sml
val typeOf : ClVal.cl_val -> ClVal.cl_val
```

`typeOf obj` returns the most specific ANSI `TYPE-OF` descriptor for `obj`.

### <a name="val-typep"></a>`typep`

```sml
val typep : ClVal.cl_val * ClVal.cl_val -> bool
```

`typep (obj, typeSpec)` tests whether `obj` belongs to `typeSpec`.

### <a name="val-subtypep"></a>`subtypep`

```sml
val subtypep : ClVal.cl_val * ClVal.cl_val -> bool * bool
```

`subtypep (t1, t2)` returns `(isSubtype, isCertain)` using Baker/BDD normalization.

### <a name="val-coerce"></a>`coerce`

```sml
val coerce : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`coerce (obj, targetType)` converts `obj` to `targetType` or signals `TYPE-ERROR`.

### <a name="val-upgradedarrayelementtype"></a>`upgradedArrayElementType`

```sml
val upgradedArrayElementType : ClVal.cl_val -> ClVal.cl_val
```

`upgradedArrayElementType spec` returns the specialized array element type for `spec`.

### <a name="val-upgradedcomplexparttype"></a>`upgradedComplexPartType`

```sml
val upgradedComplexPartType : ClVal.cl_val -> ClVal.cl_val
```

`upgradedComplexPartType spec` returns the upgraded complex part type for `spec`.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_subtype\_sig.sml; do not edit.</sub>
