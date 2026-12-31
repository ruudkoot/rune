# signature BINFMT_AR

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_AR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_ar\_sig.sml](../../../../lib/binfmt/binfmt_ar_sig.sml) |

## Synopsis

```sml
signature BINFMT_AR
structure BinfmtAr :> BINFMT_AR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtAr`](../str/BinfmtAr.md) | Unix GNU/SysV, BSD/macOS, and Windows COFF static archive (.a / .lib) reader and writer with automatic symbol-index generation (docs/plans/lib/binfmt.md, M6). | [lib/binfmt/binfmt\_ar.sml](../../../../lib/binfmt/binfmt_ar.sml) |

Unix GNU/SysV, BSD/macOS, and Windows COFF static library archive (`.a` /
`.lib`, `!<arch>\n`) reader and writer with automatic symbol-index
generation (docs/plans/lib/binfmt.md, M6).

## Interface

<pre>
signature BINFMT_AR =
sig
  datatype <a href="#type-variant">variant</a> = <a href="#con-gnusysv">GnuSysV</a> | <a href="#con-bsdmacos">BsdMacOs</a> | <a href="#con-cofflib">CoffLib</a>
  type <a href="#type-member">member</a> = {
    <a href="#fld-member.name">name</a> : string,
    <a href="#fld-member.mtime">mtime</a> : IntInf.int,
    <a href="#fld-member.uid">uid</a> : int,
    <a href="#fld-member.gid">gid</a> : int,
    <a href="#fld-member.mode">mode</a> : int,
    <a href="#fld-member.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-symbol_entry">symbol_entry</a> = {
    <a href="#fld-symbol_entry.symbolname">symbolName</a> : string,
    <a href="#fld-symbol_entry.memberindex">memberIndex</a> : int
  }
  type <a href="#type-archive">archive</a> = {
    <a href="#fld-archive.variant">variant</a> : variant,
    <a href="#fld-archive.symbols">symbols</a> : symbol_entry list,
    <a href="#fld-archive.members">members</a> : member list
  }
  val <a href="#val-isarchive">isArchive</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; archive
  val <a href="#val-findmember">findMember</a> : string * archive -&gt; member option
  val <a href="#val-finddefiningmember">findDefiningMember</a> : string * archive -&gt; member option
  val <a href="#val-encode">encode</a> : {<a href="#fld-encode.variant">variant</a> : variant, <a href="#fld-encode.members">members</a> : (string * Word8Vector.vector) list} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-variant"></a>`variant`

```sml
datatype variant = GnuSysV | BsdMacOs | CoffLib
```

Archive flavor detected or requested for encoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gnusysv"></a>`GnuSysV` |  |  |
| <a name="con-bsdmacos"></a>`BsdMacOs` |  |  |
| <a name="con-cofflib"></a>`CoffLib` |  |  |

### <a name="type-member"></a>`member`

```sml
type member = {
  name : string,
  mtime : IntInf.int,
  uid : int,
  gid : int,
  mode : int,
  data : Word8Vector.vector
}
```

One regular member inside an `ar` archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-member.name"></a>`name` | `string` |  |
| <a name="fld-member.mtime"></a>`mtime` | `IntInf.int` |  |
| <a name="fld-member.uid"></a>`uid` | `int` |  |
| <a name="fld-member.gid"></a>`gid` | `int` |  |
| <a name="fld-member.mode"></a>`mode` | `int` |  |
| <a name="fld-member.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-symbol_entry"></a>`symbol_entry`

```sml
type symbol_entry = {
  symbolName : string,
  memberIndex : int
}
```

Symbol-index entry mapping an exported symbol name to the member index that defines it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbol_entry.symbolname"></a>`symbolName` | `string` |  |
| <a name="fld-symbol_entry.memberindex"></a>`memberIndex` | `int` |  |

### <a name="type-archive"></a>`archive`

```sml
type archive = {
  variant : variant,
  symbols : symbol_entry list,
  members : member list
}
```

Decoded `ar` static archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-archive.variant"></a>`variant` | `variant` |  |
| <a name="fld-archive.symbols"></a>`symbols` | `symbol_entry list` |  |
| <a name="fld-archive.members"></a>`members` | `member list` |  |

### <a name="val-isarchive"></a>`isArchive`

```sml
val isArchive : Word8Vector.vector -> bool
```

`isArchive bytes` returns `true` iff `bytes` begins with `"!<arch>\n"`.

**Example** `BinfmtAr.isArchive (Byte.stringToBytes "!<arch>\n")`

### <a name="val-parse"></a>`parse`

```sml
val parse : BinfmtLimits.limits -> Word8Vector.vector -> archive
```

`parse limits bytes` parses a GNU/SysV, BSD/macOS, or Windows COFF `ar` archive.

### <a name="val-findmember"></a>`findMember`

```sml
val findMember : string * archive -> member option
```

`findMember (name, ar)` returns the first member whose name matches `name`.

### <a name="val-finddefiningmember"></a>`findDefiningMember`

```sml
val findDefiningMember : string * archive -> member option
```

`findDefiningMember (symName, ar)` resolves `symName` through the archive symbol index to its defining [`member`](#type-member).

### <a name="val-encode"></a>`encode`

```sml
val encode : {variant : variant, members : (string * Word8Vector.vector) list} -> Word8Vector.vector
```

`encode {variant, members}` packs object members into a linkable `.a` / `.lib` archive.

Automatically scans ELF, COFF, and Mach-O member object files to build the
GNU `/` or BSD `__.SYMDEF` symbol index so `ld`/`gcc`/`llvm-ar` link it
directly, or both of a COFF library's linker members, which it has where
no member defines a symbol too: [`parse`](#val-parse) tells such a library by the second.

**Raises** [`BinfmtError.Error`](../sig/BINFMT_ERROR.md#exn-error) (`LimitExceeded`) of a COFF library of more than 65,535 members.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode.variant"></a>`variant` | `variant` |  |
| <a name="fld-encode.members"></a>`members` | `(string * Word8Vector.vector) list` |  |

## See also

[`BINFMT_ELF`](../sig/BINFMT_ELF.md), [`BINFMT_PE`](../sig/BINFMT_PE.md), [`BINFMT_MACHO`](../sig/BINFMT_MACHO.md), `BINFMT_OBJ`

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_ar\_sig.sml; do not edit.</sub>
