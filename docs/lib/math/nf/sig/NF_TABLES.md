# signature NF_TABLES

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **NF_TABLES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/nf\_tables\_sig.sml](../../../../../lib/math/nf/nf_tables_sig.sml) |

## Synopsis

```sml
signature NF_TABLES
structure NfTables :> NF_TABLES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NfTables`](../str/NfTables.md) |  | [lib/math/nf/nf\_tables.sml](../../../../../lib/math/nf/nf_tables.sml) |

Number field enumeration (`nflist` with `nflistdata`/`nftables` readers) and
cyclotomic Iwasawa invariants (`subcyclohminus`, `subcycloiwasawa`,
`subcyclopclgp`).

**Equivalents** PARI/GP `nflist`, `subcyclohminus`, `subcycloiwasawa`,
`subcyclopclgp`.

## Interface

<pre>
signature NF_TABLES =
sig
  type <a href="#type-nf_hook">nf_hook</a> = {
    <a href="#fld-nf_hook.reada5bucket">readA5Bucket</a> : int * int -&gt; (IntInf.int * IntInf.int vector) list option,
    <a href="#fld-nf_hook.readqtexprs">readQtExprs</a> : int * int * IntInf.int -&gt; IntInf.int vector list option,
    <a href="#fld-nf_hook.readnftable">readNfTable</a> : string -&gt; (IntInf.int vector * IntInf.int) list option
  }
  type <a href="#type-list_query">list_query</a> = {
    <a href="#fld-list_query.groupname">groupName</a> : string,
    <a href="#fld-list_query.discmin">discMin</a> : IntInf.int,
    <a href="#fld-list_query.discmax">discMax</a> : IntInf.int,
    <a href="#fld-list_query.onlyreal">onlyReal</a> : bool option,
    <a href="#fld-list_query.datahook">dataHook</a> : nf_hook option
  }
  val <a href="#val-nflist">nfList</a> : list_query -&gt; IntPoly.t list
  val <a href="#val-subcyclohminus">subcycloHMinus</a> : IntInf.int * AbelianGroup.subgroup -&gt; IntInf.int
  val <a href="#val-subcycloiwasawa">subcycloIwasawa</a> : IntInf.int * IntInf.int * AbelianGroup.subgroup -&gt; {<a href="#fld-subcycloiwasawa.lambda">lambda</a> : int, <a href="#fld-subcycloiwasawa.mu">mu</a> : int, <a href="#fld-subcycloiwasawa.nu">nu</a> : int}
  val <a href="#val-subcyclopclgp">subcycloPClGp</a> : IntInf.int * IntInf.int * AbelianGroup.subgroup -&gt; AbelianGroup.t
end
</pre>

### <a name="type-nf_hook"></a>`nf_hook`

```sml
type nf_hook = {
  readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option,
  readQtExprs : int * int * IntInf.int -> IntInf.int vector list option,
  readNfTable : string -> (IntInf.int vector * IntInf.int) list option
}
```

Pure external table lookup hook for `nflistdata` and `nftables` ([`nfList`](#val-nflist)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nf_hook.reada5bucket"></a>`readA5Bucket` | `int * int -> (IntInf.int * IntInf.int vector) list option` |  |
| <a name="fld-nf_hook.readqtexprs"></a>`readQtExprs` | `int * int * IntInf.int -> IntInf.int vector list option` |  |
| <a name="fld-nf_hook.readnftable"></a>`readNfTable` | `string -> (IntInf.int vector * IntInf.int) list option` |  |

### <a name="type-list_query"></a>`list_query`

```sml
type list_query = {
  groupName : string,
  discMin : IntInf.int,
  discMax : IntInf.int,
  onlyReal : bool option,
  dataHook : nf_hook option
}
```

Specification for enumerating number fields of given Galois group and discriminant range (`nflist`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-list_query.groupname"></a>`groupName` | `string` | Transitive group name such as `"C3"`, `"S3"`, `"D4"`, `"A4"`, `"S4"`, `"A5"`, `"M11"`. |
| <a name="fld-list_query.discmin"></a>`discMin` | `IntInf.int` | Lower bound on `\|d_K\|`. |
| <a name="fld-list_query.discmax"></a>`discMax` | `IntInf.int` | Upper bound on `\|d_K\|`. |
| <a name="fld-list_query.onlyreal"></a>`onlyReal` | `bool option` | `SOME true` \= totally real, `SOME false` \= non-totally-real, `NONE` \= all. |
| <a name="fld-list_query.datahook"></a>`dataHook` | `nf_hook option` | Optional external `nflistdata`/`nftables` lookup hook. |

### <a name="val-nflist"></a>`nfList`

```sml
val nfList : list_query -> IntPoly.t list
```

`nfList query` enumerates defining polynomials of all number fields matching `query`.

**Equivalents** PARI/GP `nflist`.

### <a name="val-subcyclohminus"></a>`subcycloHMinus`

```sml
val subcycloHMinus : IntInf.int * AbelianGroup.subgroup -> IntInf.int
```

`subcycloHMinus (n, sub)` computes the relative class number `h^-` of the imaginary subfield of `Q(zeta_n)` fixed by `sub`.

**Equivalents** PARI/GP `subcyclohminus`.

### <a name="val-subcycloiwasawa"></a>`subcycloIwasawa`

```sml
val subcycloIwasawa : IntInf.int * IntInf.int * AbelianGroup.subgroup -> {lambda : int, mu : int, nu : int}
```

`subcycloIwasawa (p, conductor, sub)` computes the Iwasawa invariants `(lambda, mu, nu)` of the cyclotomic `Z_p`\-extension of a subcyclotomic field.

**Equivalents** PARI/GP `subcycloiwasawa`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subcycloiwasawa.lambda"></a>`lambda` | `int` |  |
| <a name="fld-subcycloiwasawa.mu"></a>`mu` | `int` |  |
| <a name="fld-subcycloiwasawa.nu"></a>`nu` | `int` |  |

### <a name="val-subcyclopclgp"></a>`subcycloPClGp`

```sml
val subcycloPClGp : IntInf.int * IntInf.int * AbelianGroup.subgroup -> AbelianGroup.t
```

`subcycloPClGp (p, conductor, sub)` computes the `p`\-part of the class group of an abelian subfield of `Q(zeta_conductor)`.

**Equivalents** PARI/GP `subcyclopclgp`.

---

<sub>Generated by runedoc from lib/math/nf/nf\_tables\_sig.sml; do not edit.</sub>
