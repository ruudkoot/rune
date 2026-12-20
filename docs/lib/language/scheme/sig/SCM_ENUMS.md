# signature SCM_ENUMS

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_ENUMS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_enums\_sig.sml](../../../../../lib/language/scheme/runtime/scm_enums_sig.sml) |

## Synopsis

```sml
signature SCM_ENUMS
structure ScmEnums :> SCM_ENUMS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmEnums`](../str/ScmEnums.md) |  | [lib/language/scheme/runtime/scm\_enums.sml](../../../../../lib/language/scheme/runtime/scm_enums.sml) |

R6RS `(rnrs enums)` enumeration universes and enumeration sets
(docs/plans/language/scheme.md, M7).

## Interface

<pre>
signature SCM_ENUMS =
sig
  datatype 'a <a href="#type-enum_res">enum_res</a> =
      <a href="#con-enumok">EnumOk</a> of 'a
    | <a href="#con-enumerr">EnumErr</a> of string
  val <a href="#val-makeenumeration">makeEnumeration</a> : string list -&gt; ScmVal.scm_val
  val <a href="#val-enumsetuniverse">enumSetUniverse</a> : ScmVal.scm_val -&gt; ScmVal.scm_val enum_res
  val <a href="#val-enumsetindexer">enumSetIndexer</a> : ScmVal.scm_val -&gt; (string -&gt; int option) enum_res
  val <a href="#val-enumsetconstructor">enumSetConstructor</a> : ScmVal.scm_val -&gt; (string list -&gt; ScmVal.scm_val enum_res) enum_res
  val <a href="#val-enumsettolist">enumSetToList</a> : ScmVal.scm_val -&gt; string list enum_res
  val <a href="#val-isenumsetmember">isEnumSetMember</a> : string * ScmVal.scm_val -&gt; bool enum_res
  val <a href="#val-isenumsetsubset">isEnumSetSubset</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; bool enum_res
  val <a href="#val-isenumseteq">isEnumSetEq</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; bool enum_res
  val <a href="#val-enumsetunion">enumSetUnion</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val enum_res
  val <a href="#val-enumsetintersection">enumSetIntersection</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val enum_res
  val <a href="#val-enumsetdifference">enumSetDifference</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val enum_res
  val <a href="#val-enumsetcomplement">enumSetComplement</a> : ScmVal.scm_val -&gt; ScmVal.scm_val enum_res
  val <a href="#val-enumsetprojection">enumSetProjection</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val enum_res
end
</pre>

### <a name="type-enum_res"></a>`enum_res`

```sml
datatype 'a enum_res =
    EnumOk of 'a
  | EnumErr of string
```

Result of an enumeration operation: either a value or an error message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-enumok"></a>`EnumOk` | `'a` |  |
| <a name="con-enumerr"></a>`EnumErr` | `string` |  |

### <a name="val-makeenumeration"></a>`makeEnumeration`

```sml
val makeEnumeration : string list -> ScmVal.scm_val
```

`makeEnumeration syms` creates an enumeration set over the universe `syms`.

### <a name="val-enumsetuniverse"></a>`enumSetUniverse`

```sml
val enumSetUniverse : ScmVal.scm_val -> ScmVal.scm_val enum_res
```

`enumSetUniverse s` returns the full universe set containing `s`.

### <a name="val-enumsetindexer"></a>`enumSetIndexer`

```sml
val enumSetIndexer : ScmVal.scm_val -> (string -> int option) enum_res
```

`enumSetIndexer s` returns the symbol-to-index lookup function for `s`.

### <a name="val-enumsetconstructor"></a>`enumSetConstructor`

```sml
val enumSetConstructor : ScmVal.scm_val -> (string list -> ScmVal.scm_val enum_res) enum_res
```

`enumSetConstructor s` returns a constructor function for subsets of `s`'s universe.

### <a name="val-enumsettolist"></a>`enumSetToList`

```sml
val enumSetToList : ScmVal.scm_val -> string list enum_res
```

`enumSetToList s` returns the ordered list of symbol names in `s`.

### <a name="val-isenumsetmember"></a>`isEnumSetMember`

```sml
val isEnumSetMember : string * ScmVal.scm_val -> bool enum_res
```

`isEnumSetMember (sym, s)` tests whether `sym` belongs to `s`.

### <a name="val-isenumsetsubset"></a>`isEnumSetSubset`

```sml
val isEnumSetSubset : ScmVal.scm_val * ScmVal.scm_val -> bool enum_res
```

`isEnumSetSubset (a, b)` tests whether `a` is a subset of `b`.

### <a name="val-isenumseteq"></a>`isEnumSetEq`

```sml
val isEnumSetEq : ScmVal.scm_val * ScmVal.scm_val -> bool enum_res
```

`isEnumSetEq (a, b)` tests whether `a` and `b` have equal universes and members.

### <a name="val-enumsetunion"></a>`enumSetUnion`

```sml
val enumSetUnion : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res
```

`enumSetUnion (a, b)` returns the union of compatible enumeration sets `a` and `b`.

### <a name="val-enumsetintersection"></a>`enumSetIntersection`

```sml
val enumSetIntersection : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res
```

`enumSetIntersection (a, b)` returns the intersection of `a` and `b`.

### <a name="val-enumsetdifference"></a>`enumSetDifference`

```sml
val enumSetDifference : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res
```

`enumSetDifference (a, b)` returns elements of `a` not in `b`.

### <a name="val-enumsetcomplement"></a>`enumSetComplement`

```sml
val enumSetComplement : ScmVal.scm_val -> ScmVal.scm_val enum_res
```

`enumSetComplement s` returns the complement of `s` within its universe.

### <a name="val-enumsetprojection"></a>`enumSetProjection`

```sml
val enumSetProjection : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res
```

`enumSetProjection (a, b)` projects `a` onto the universe of `b`.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_enums\_sig.sml; do not edit.</sub>
