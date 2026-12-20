# signature SCM_HASHTAB

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_HASHTAB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_hashtab\_sig.sml](../../../../../lib/language/scheme/runtime/scm_hashtab_sig.sml) |

## Synopsis

```sml
signature SCM_HASHTAB
structure ScmHashtab :> SCM_HASHTAB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmHashtab`](../str/ScmHashtab.md) |  | [lib/language/scheme/runtime/scm\_hashtab.sml](../../../../../lib/language/scheme/runtime/scm_hashtab.sml) |

R6RS `(rnrs hashtables)` and SRFI-69 hash tables with GC-safe `eq`/`eqv`
hashing via lazy `obj_id`, structural `equal-hash`, Unicode case-folded
`string-ci-hash`, and CPS generic hash/equivalence callbacks
(docs/plans/language/scheme.md, D20, M7).

## Contents

[Constructors and predicates](#constructors-and-predicates) &middot;
[Standard hash functions](#standard-hash-functions) &middot;
[Direct operations (for eq/eqv tables) &amp; CPS operations (general)](#direct-operations-for-eqeqv-tables--cps-operations-general)

## Interface

<pre>
signature SCM_HASHTAB =
sig
  datatype 'a <a href="#type-ht_res">ht_res</a> =
      <a href="#con-htok">HtOk</a> of 'a
    | <a href="#con-hterr">HtErr</a> of string
  val <a href="#val-makeeqhashtable">makeEqHashtable</a> : int option -&gt; ScmVal.scm_val
  val <a href="#val-makeeqvhashtable">makeEqvHashtable</a> : int option -&gt; ScmVal.scm_val
  val <a href="#val-makegenerichashtable">makeGenericHashtable</a> : ScmVal.proc_val * ScmVal.proc_val * int option -&gt; ScmVal.scm_val
  val <a href="#val-ishashtable">isHashtable</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-ishashtablemutable">isHashtableMutable</a> : ScmVal.scm_val -&gt; bool ht_res
  val <a href="#val-hashtablesize">hashtableSize</a> : ScmVal.scm_val -&gt; int ht_res
  val <a href="#val-hashtableequivalencefunction">hashtableEquivalenceFunction</a> : ScmVal.scm_val -&gt; ScmVal.scm_val ht_res
  val <a href="#val-hashtablehashfunction">hashtableHashFunction</a> : ScmVal.scm_val -&gt; ScmVal.scm_val ht_res
  val <a href="#val-stringhash">stringHash</a> : int array -&gt; int
  val <a href="#val-stringcihash">stringCiHash</a> : int array -&gt; int
  val <a href="#val-symbolhash">symbolHash</a> : string -&gt; int
  val <a href="#val-equalhash">equalHash</a> : ScmVal.scm_val -&gt; int
  val <a href="#val-eqhash">eqHash</a> : ScmVal.scm_val -&gt; int
  val <a href="#val-eqvhash">eqvHash</a> : ScmVal.scm_val -&gt; int
  val <a href="#val-hashtableref">hashtableRef</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; ScmVal.scm_val ht_res
  val <a href="#val-hashtableset">hashtableSet</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; unit ht_res
  val <a href="#val-hashtabledelete">hashtableDelete</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; unit ht_res
  val <a href="#val-hashtablecontains">hashtableContains</a> : ScmVal.scm_val * ScmVal.scm_val -&gt; bool ht_res
  val <a href="#val-hashtablecopy">hashtableCopy</a> : ScmVal.scm_val * bool -&gt; ScmVal.scm_val ht_res
  val <a href="#val-hashtableclear">hashtableClear</a> : ScmVal.scm_val * int option -&gt; unit ht_res
  val <a href="#val-hashtablekeys">hashtableKeys</a> : ScmVal.scm_val -&gt; ScmVal.scm_val ht_res
  val <a href="#val-hashtableentries">hashtableEntries</a> : ScmVal.scm_val -&gt; (ScmVal.scm_val * ScmVal.scm_val) ht_res
  val <a href="#val-hashtablerefcps">hashtableRefCps</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-hashtablesetcps">hashtableSetCps</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-hashtabledeletecps">hashtableDeleteCps</a> : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-hashtablecontainscps">hashtableContainsCps</a> : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-hashtableupdatecps">hashtableUpdateCps</a> : ScmVal.scm_val * ScmVal.scm_val * ScmVal.proc_val * ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
end
</pre>

### <a name="type-ht_res"></a>`ht_res`

```sml
datatype 'a ht_res =
    HtOk of 'a
  | HtErr of string
```

Result of a hashtable operation: either a value or an error message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-htok"></a>`HtOk` | `'a` |  |
| <a name="con-hterr"></a>`HtErr` | `string` |  |

## Constructors and predicates

### <a name="val-makeeqhashtable"></a>`makeEqHashtable`

```sml
val makeEqHashtable : int option -> ScmVal.scm_val
```

`makeEqHashtable cap` allocates a mutable `eq?` hashtable.

### <a name="val-makeeqvhashtable"></a>`makeEqvHashtable`

```sml
val makeEqvHashtable : int option -> ScmVal.scm_val
```

`makeEqvHashtable cap` allocates a mutable `eqv?` hashtable.

### <a name="val-makegenerichashtable"></a>`makeGenericHashtable`

```sml
val makeGenericHashtable : ScmVal.proc_val * ScmVal.proc_val * int option -> ScmVal.scm_val
```

`makeGenericHashtable (hashFn, equivFn, cap)` allocates a custom hashtable.

### <a name="val-ishashtable"></a>`isHashtable`

```sml
val isHashtable : ScmVal.scm_val -> bool
```

`isHashtable v` tests whether `v` is a Scheme hashtable.

### <a name="val-ishashtablemutable"></a>`isHashtableMutable`

```sml
val isHashtableMutable : ScmVal.scm_val -> bool ht_res
```

`isHashtableMutable ht` tests whether `ht` is mutable.

### <a name="val-hashtablesize"></a>`hashtableSize`

```sml
val hashtableSize : ScmVal.scm_val -> int ht_res
```

`hashtableSize ht` returns the entry count of `ht`.

### <a name="val-hashtableequivalencefunction"></a>`hashtableEquivalenceFunction`

```sml
val hashtableEquivalenceFunction : ScmVal.scm_val -> ScmVal.scm_val ht_res
```

`hashtableEquivalenceFunction ht` returns the equivalence predicate of `ht`.

### <a name="val-hashtablehashfunction"></a>`hashtableHashFunction`

```sml
val hashtableHashFunction : ScmVal.scm_val -> ScmVal.scm_val ht_res
```

`hashtableHashFunction ht` returns the hash function or `#f` for `eq`/`eqv` tables.

## Standard hash functions

### <a name="val-stringhash"></a>`stringHash`

```sml
val stringHash : int array -> int
```

`stringHash arr` hashes Unicode scalar array `arr` case-sensitively.

### <a name="val-stringcihash"></a>`stringCiHash`

```sml
val stringCiHash : int array -> int
```

`stringCiHash arr` hashes Unicode scalar array `arr` after full case folding.

### <a name="val-symbolhash"></a>`symbolHash`

```sml
val symbolHash : string -> int
```

`symbolHash s` hashes interned symbol string `s`.

### <a name="val-equalhash"></a>`equalHash`

```sml
val equalHash : ScmVal.scm_val -> int
```

`equalHash v` hashes `v` structurally, terminating on cyclic graphs.

### <a name="val-eqhash"></a>`eqHash`

```sml
val eqHash : ScmVal.scm_val -> int
```

`eqHash v` returns a GC-safe hash based on `eq?` identity.

### <a name="val-eqvhash"></a>`eqvHash`

```sml
val eqvHash : ScmVal.scm_val -> int
```

`eqvHash v` returns a GC-safe hash consistent with `eqv?`.

## Direct operations (for eq/eqv tables) &amp; CPS operations (general)

### <a name="val-hashtableref"></a>`hashtableRef`

```sml
val hashtableRef : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val ht_res
```

`hashtableRef (ht, key, def)` looks up `key` in an `eq`/`eqv` hashtable.

### <a name="val-hashtableset"></a>`hashtableSet`

```sml
val hashtableSet : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit ht_res
```

`hashtableSet (ht, key, v)` stores `(key, v)` in a mutable `eq`/`eqv` hashtable.

### <a name="val-hashtabledelete"></a>`hashtableDelete`

```sml
val hashtableDelete : ScmVal.scm_val * ScmVal.scm_val -> unit ht_res
```

`hashtableDelete (ht, key)` removes `key` from a mutable `eq`/`eqv` hashtable.

### <a name="val-hashtablecontains"></a>`hashtableContains`

```sml
val hashtableContains : ScmVal.scm_val * ScmVal.scm_val -> bool ht_res
```

`hashtableContains (ht, key)` tests membership in an `eq`/`eqv` hashtable.

### <a name="val-hashtablecopy"></a>`hashtableCopy`

```sml
val hashtableCopy : ScmVal.scm_val * bool -> ScmVal.scm_val ht_res
```

`hashtableCopy (ht, mut)` copies `ht` with mutability `mut`.

### <a name="val-hashtableclear"></a>`hashtableClear`

```sml
val hashtableClear : ScmVal.scm_val * int option -> unit ht_res
```

`hashtableClear (ht, capOpt)` removes all entries from mutable `ht`.

### <a name="val-hashtablekeys"></a>`hashtableKeys`

```sml
val hashtableKeys : ScmVal.scm_val -> ScmVal.scm_val ht_res
```

`hashtableKeys ht` returns a vector of all keys in `ht`.

### <a name="val-hashtableentries"></a>`hashtableEntries`

```sml
val hashtableEntries : ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) ht_res
```

`hashtableEntries ht` returns parallel key and value vectors for `ht`.

### <a name="val-hashtablerefcps"></a>`hashtableRefCps`

```sml
val hashtableRefCps : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`hashtableRefCps (ht, key, def, k)` looks up `key` in any hashtable in CPS.

### <a name="val-hashtablesetcps"></a>`hashtableSetCps`

```sml
val hashtableSetCps : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`hashtableSetCps (ht, key, v, k)` stores `(key, v)` in any mutable hashtable in CPS.

### <a name="val-hashtabledeletecps"></a>`hashtableDeleteCps`

```sml
val hashtableDeleteCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`hashtableDeleteCps (ht, key, k)` deletes `key` from any mutable hashtable in CPS.

### <a name="val-hashtablecontainscps"></a>`hashtableContainsCps`

```sml
val hashtableContainsCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`hashtableContainsCps (ht, key, k)` tests membership in any hashtable in CPS.

### <a name="val-hashtableupdatecps"></a>`hashtableUpdateCps`

```sml
val hashtableUpdateCps : ScmVal.scm_val * ScmVal.scm_val * ScmVal.proc_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`hashtableUpdateCps (ht, key, proc, def, k)` updates `key` using `proc` in CPS.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_hashtab\_sig.sml; do not edit.</sub>
