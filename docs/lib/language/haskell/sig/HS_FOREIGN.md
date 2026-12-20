# signature HS_FOREIGN

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **HS_FOREIGN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/foreign\_sig.sml](../../../../../lib/language/haskell/foreign_sig.sml) |

## Synopsis

```sml
signature HS_FOREIGN
structure HsForeign :> HS_FOREIGN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsForeign`](../str/HsForeign.md) |  | [lib/language/haskell/foreign.sml](../../../../../lib/language/haskell/foreign.sml) |

Haskell 2010's foreign declarations as rhc reads them (the Report's
chapter 8; the haskell2010 roadmap's M15, D27, D28 and D32): the calling
conventions rhc compiles, an import's entity (8.5.1), and the basic
foreign types (8.4.2) with the codes RuneForeign passes them by
(lib/basis/rune\_foreign\_sig.sml).

The renamer refuses what rhc does not compile ([`read`](#val-read)), with D7's "not
supported by rhc" where the Report allows an implementation to leave a
convention or a form out: a `foreign export` (D28), a convention other
than `ccall`, and `stdcall` on a target without it (D27's (i)). The
checker and HsLint each hold 8.4.2's rule over the basic types named
here (D32); the desugarer makes an import's Core over CorePrimFfi.

## Interface

<pre>
signature HS_FOREIGN =
sig
  datatype <a href="#type-convention">convention</a> = <a href="#con-ccall">CCall</a> | <a href="#con-stdcall">StdCall</a>
  datatype <a href="#type-entity">entity</a> =
      <a href="#con-static">Static</a> of {<a href="#fld-static.header">header</a> : string option, <a href="#fld-static.symbol">symbol</a> : string, <a href="#fld-static.address">address</a> : bool}
    | <a href="#con-dynamic">Dynamic</a>
    | <a href="#con-wrapper">Wrapper</a>
  datatype <a href="#type-reading">reading</a> = <a href="#con-import">Import</a> of convention * entity | <a href="#con-refused">Refused</a> of string
  val <a href="#val-read">read</a> : {<a href="#fld-read.export">export</a> : bool, <a href="#fld-read.convention">convention</a> : string, <a href="#fld-read.entity">entity</a> : string option, <a href="#fld-read.var">var</a> : string} -&gt; reading
  val <a href="#val-ofdecl">ofDecl</a> : {<a href="#fld-ofdecl.export">export</a> : bool, <a href="#fld-ofdecl.callconv">callconv</a> : HsAst.name, <a href="#fld-ofdecl.entity">entity</a> : HsAst.lit option, <a href="#fld-ofdecl.var">var</a> : HsAst.name} -&gt; reading
  val <a href="#val-abi">abi</a> : convention -&gt; int
  datatype <a href="#type-basic">basic</a> =
      <a href="#con-integral">Integral</a> of {<a href="#fld-integral.code">code</a> : int, <a href="#fld-integral.signed">signed</a> : bool}
    | <a href="#con-floating">Floating</a> of int
    | <a href="#con-character">Character</a>
    | <a href="#con-boolean">Boolean</a>
    | <a href="#con-pointer">Pointer</a>
  val <a href="#val-code">code</a> : basic -&gt; int
  val <a href="#val-prelude">prelude</a> : string list
  val <a href="#val-preludebasic">preludeBasic</a> : string -&gt; basic option
  val <a href="#val-librarybasic">libraryBasic</a> : string * string -&gt; basic option
end
</pre>

### <a name="type-convention"></a>`convention`

```sml
datatype convention = CCall | StdCall
```

A calling convention rhc compiles: `ccall`, and `stdcall` where the
target has it, x86 Windows (8.4.1, 8.5.2; D27's (i)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ccall"></a>`CCall` |  |  |
| <a name="con-stdcall"></a>`StdCall` |  |  |

### <a name="type-entity"></a>`entity`

```sml
datatype entity =
    Static of {header : string option, symbol : string, address : bool}
  | Dynamic
  | Wrapper
```

An import's entity (8.5.1): a C function or object by its symbol,
`dynamic` or `wrapper`.

A static entity is a C function, or with `&` the address of a C
object, by its symbol, its header named or not; `dynamic` is a call
of a function pointer; `wrapper`, a function pointer made of a
Haskell function.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-static"></a>`Static` | `{header : string option, symbol : string, address : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-static.header"></a>`header` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-static.symbol"></a>`symbol` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-static.address"></a>`address` | `bool` |  |
| <a name="con-dynamic"></a>`Dynamic` |  |  |
| <a name="con-wrapper"></a>`Wrapper` |  |  |

### <a name="type-reading"></a>`reading`

```sml
datatype reading = Import of convention * entity | Refused of string
```

What [`read`](#val-read) makes of a declaration: an import rhc compiles, or the
text of its refusal.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-import"></a>`Import` | `convention * entity` |  |
| <a name="con-refused"></a>`Refused` | `string` |  |

### <a name="val-read"></a>`read`

```sml
val read : {export : bool, convention : string, entity : string option, var : string} -> reading
```

`read {export, convention, entity, var}` reads a foreign declaration
of the variable `var`.

`var` is its name as written, `convention` its convention as
written, and `entity` its entity's string where it has one. An
import whose entity is left out is the static import of the C
function named as the variable (8.5.1). The safety, `safe` or
`unsafe`, changes nothing (D27: a callback runs during the call
either way).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read.export"></a>`export` | `bool` |  |
| <a name="fld-read.convention"></a>`convention` | `string` |  |
| <a name="fld-read.entity"></a>`entity` | `string option` |  |
| <a name="fld-read.var"></a>`var` | `string` |  |

### <a name="val-ofdecl"></a>`ofDecl`

```sml
val ofDecl : {export : bool, callconv : HsAst.name, entity : HsAst.lit option, var : HsAst.name} -> reading
```

`ofDecl {export, callconv, entity, var}` is [`read`](#val-read) of a foreign
declaration's tree, its entity's string by its code points.

The renamer, the checker, HsLint and the desugarer read it alike.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ofdecl.export"></a>`export` | `bool` |  |
| <a name="fld-ofdecl.callconv"></a>`callconv` | `HsAst.name` |  |
| <a name="fld-ofdecl.entity"></a>`entity` | `HsAst.lit option` |  |
| <a name="fld-ofdecl.var"></a>`var` | `HsAst.name` |  |

### <a name="val-abi"></a>`abi`

```sml
val abi : convention -> int
```

`abi c` is RuneForeign's ABI of the convention: 0 the target's, 1
x86 Windows' stdcall.

### <a name="type-basic"></a>`basic`

```sml
datatype basic =
    Integral of {code : int, signed : bool}
  | Floating of int
  | Character
  | Boolean
  | Pointer
```

A basic foreign type (8.4.2), as a value of it is passed.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-integral"></a>`Integral` | `{code : int, signed : bool}` | `Int`, the `IntN` and the `WordN` |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-integral.code"></a>`code` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-integral.signed"></a>`signed` | `bool` |  |
| <a name="con-floating"></a>`Floating` | `int` | `Float` (9) and `Double` (10) |
| <a name="con-character"></a>`Character` |  | `Char`: an unsigned 32 bits, its code point |
| <a name="con-boolean"></a>`Boolean` |  | `Bool`: a C int, 0 or 1 (8.6's HsBool) |
| <a name="con-pointer"></a>`Pointer` |  | `Ptr a`, `FunPtr a` and `StablePtr a` |

### <a name="val-code"></a>`code`

```sml
val code : basic -> int
```

`code b` is RuneForeign's type code of `b`: 1 to 8 the integers of 8
to 64 bits, signed and unsigned in turn, 9 float, 10 double, 11 a
pointer.

### <a name="val-prelude"></a><a name="val-preludebasic"></a>`prelude`, `preludeBasic`

```sml
val prelude : string list
val preludeBasic : string -> basic option
```

[`prelude`](#val-prelude) is the names of the Prelude's basic types: [`Char`](../../../basis/str/Char.md), [`Int`](../../../basis/str/Int.md),
`Double`, `Float` and [`Bool`](../../../basis/str/Bool.md). `preludeBasic n` is the basic type of
the Prelude's type `n`.

### <a name="val-librarybasic"></a>`libraryBasic`

```sml
val libraryBasic : string * string -> basic option
```

`libraryBasic (m, n)` is the basic type of the type `n` that the
library's module `m` defines.

They are `Ptr` and `FunPtr`, which PreludeRuntime2010 defines and
Foreign.Ptr exports (M15), `StablePtr`, Foreign.StablePtr's, passed
as an address too (M16), and the `IntN` and `WordN` of Data.Int and
Data.Word (M14), [`Word64`](../../../basis/str/Word64.md) PreludeRuntime2010's, which Data.Word
exports. The checker and HsLint pass an integral one only where an
Int holds it, which [`Int64`](../../../basis/str/Int64.md) and [`Word64`](../../../basis/str/Word64.md) it does not (64 bits); an
`&` import's type is a `Ptr` or a `FunPtr`, not a `StablePtr`
(8.5.1).

---

<sub>Generated by runedoc from lib/language/haskell/foreign\_sig.sml; do not edit.</sub>
