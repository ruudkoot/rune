# signature CL_SYM

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_SYM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 66 of 66 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/pkg/cl\_sym\_sig.sml](../../../../../lib/language/lisp/pkg/cl_sym_sig.sml) |

## Synopsis

```sml
signature CL_SYM
structure ClSym :> CL_SYM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClSym`](../str/ClSym.md) | Common Lisp Lisp-2 symbol descriptors and polymorphic cell registries. | [lib/language/lisp/pkg/cl\_sym.sml](../../../../../lib/language/lisp/pkg/cl_sym.sml) |

Common Lisp Lisp-2 symbol descriptors, canonical `CL:NIL` / `CL:T`
singletons, [`gensym`](#val-gensym), and polymorphic Lisp-2 symbol-cell registries
(docs/plans/language/lisp.md, M3).

Keeps symbol descriptors ([`sym`](#type-sym)) independent of [`ClVal`](../str/ClVal.md) while providing
a polymorphic `'v cell` / `'v registry` so `syntax`, `expand`, `core`,
and `runtime` can share symbol identity without circular dependencies.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Canonical package IDs and singletons](#canonical-package-ids-and-singletons) &middot;
[Symbol descriptor accessors and predicates](#symbol-descriptor-accessors-and-predicates) &middot;
[Symbol constructors and gensym](#symbol-constructors-and-gensym) &middot;
[Polymorphic Lisp-2 cell registry](#polymorphic-lisp-2-cell-registry)

## Interface

<pre>
signature CL_SYM =
sig
  type <a href="#type-sym">sym</a>
  type 'v <a href="#type-cell">cell</a>
  type 'v <a href="#type-registry">registry</a>
  type <a href="#type-gensym_state">gensym_state</a>
  datatype <a href="#type-gensym_arg">gensym_arg</a> =
      <a href="#con-gensymdefault">GensymDefault</a>
    | <a href="#con-gensymprefix">GensymPrefix</a> of string
    | <a href="#con-gensymcounter">GensymCounter</a> of IntInf.int
  exception <a href="#exn-unboundvariable">UnboundVariable</a> of sym
  exception <a href="#exn-undefinedfunction">UndefinedFunction</a> of sym
  exception <a href="#exn-constantsymbol">ConstantSymbol</a> of sym
  val <a href="#val-clpkgid">clPkgId</a> : int
  val <a href="#val-cluserpkgid">clUserPkgId</a> : int
  val <a href="#val-keywordpkgid">keywordPkgId</a> : int
  val <a href="#val-nilsym">nilSym</a> : sym
  val <a href="#val-tsym">tSym</a> : sym
  val <a href="#val-id">id</a> : sym -&gt; int
  val <a href="#val-name">name</a> : sym -&gt; string
  val <a href="#val-homepkgid">homePkgId</a> : sym -&gt; int option
  val <a href="#val-sethomepkgid">setHomePkgId</a> : sym * int option -&gt; unit
  val <a href="#val-isnil">isNil</a> : sym -&gt; bool
  val <a href="#val-ist">isT</a> : sym -&gt; bool
  val <a href="#val-iskeyword">isKeyword</a> : sym -&gt; bool
  val <a href="#val-isconstant">isConstant</a> : sym -&gt; bool
  val <a href="#val-setconstant">setConstant</a> : sym * bool -&gt; unit
  val <a href="#val-isspecial">isSpecial</a> : sym -&gt; bool
  val <a href="#val-setspecial">setSpecial</a> : sym * bool -&gt; unit
  val <a href="#val-isspecialop">isSpecialOp</a> : sym -&gt; bool
  val <a href="#val-setspecialop">setSpecialOp</a> : sym * bool -&gt; unit
  val <a href="#val-ismacro">isMacro</a> : sym -&gt; bool
  val <a href="#val-setmacro">setMacro</a> : sym * bool -&gt; unit
  val <a href="#val-isselfevaluating">isSelfEvaluating</a> : sym -&gt; bool
  val <a href="#val-equal">equal</a> : sym * sym -&gt; bool
  val <a href="#val-compare">compare</a> : sym * sym -&gt; order
  val <a href="#val-hash">hash</a> : sym -&gt; word
  val <a href="#val-makesymbol">makeSymbol</a> : string -&gt; sym
  val <a href="#val-makeinterned">makeInterned</a> : string * int -&gt; sym
  val <a href="#val-copysymbol">copySymbol</a> : sym * bool -&gt; sym
  val <a href="#val-newgensymstate">newGensymState</a> : unit -&gt; gensym_state
  val <a href="#val-gensymcounter">gensymCounter</a> : gensym_state -&gt; IntInf.int
  val <a href="#val-setgensymcounter">setGensymCounter</a> : gensym_state * IntInf.int -&gt; unit
  val <a href="#val-gensym">gensym</a> : gensym_state * gensym_arg -&gt; sym
  val <a href="#val-newregistry">newRegistry</a> : {
    <a href="#fld-newregistry.unbound">unbound</a> : 'v,
    <a href="#fld-newregistry.nilval">nilVal</a> : 'v,
    <a href="#fld-newregistry.tval">tVal</a> : 'v,
    <a href="#fld-newregistry.wrapsym">wrapSym</a> : sym -&gt; 'v
  } -&gt; 'v registry
  val <a href="#val-cellof">cellOf</a> : 'v registry * sym -&gt; 'v cell
  val <a href="#val-cellsym">cellSym</a> : 'v cell -&gt; sym
  val <a href="#val-cellvalref">cellValRef</a> : 'v cell -&gt; 'v ref
  val <a href="#val-cellboundref">cellBoundRef</a> : 'v cell -&gt; bool ref
  val <a href="#val-cellplistref">cellPlistRef</a> : 'v cell -&gt; 'v ref
  val <a href="#val-boundp">boundp</a> : 'v registry * sym -&gt; bool
  val <a href="#val-symbolvalue">symbolValue</a> : 'v registry * sym -&gt; 'v
  val <a href="#val-setsymbolvalue">setSymbolValue</a> : 'v registry * sym * 'v -&gt; unit
  val <a href="#val-setsymbolvalueinit">setSymbolValueInit</a> : 'v registry * sym * 'v -&gt; unit
  val <a href="#val-makunbound">makunbound</a> : 'v registry * sym -&gt; sym
  val <a href="#val-fboundp">fboundp</a> : 'v registry * sym -&gt; bool
  val <a href="#val-symbolfunction">symbolFunction</a> : 'v registry * sym -&gt; 'v
  val <a href="#val-setsymbolfunction">setSymbolFunction</a> : 'v registry * sym * 'v -&gt; unit
  val <a href="#val-fmakunbound">fmakunbound</a> : 'v registry * sym -&gt; sym
  val <a href="#val-setfboundp">setfBoundp</a> : 'v registry * sym -&gt; bool
  val <a href="#val-symbolsetffunction">symbolSetfFunction</a> : 'v registry * sym -&gt; 'v
  val <a href="#val-setsymbolsetffunction">setSymbolSetfFunction</a> : 'v registry * sym * 'v -&gt; unit
  val <a href="#val-fmakunboundsetf">fmakunboundSetf</a> : 'v registry * sym -&gt; sym
  val <a href="#val-symbolplist">symbolPlist</a> : 'v registry * sym -&gt; (sym * 'v) list
  val <a href="#val-setsymbolplist">setSymbolPlist</a> : 'v registry * sym * (sym * 'v) list -&gt; unit
  val <a href="#val-getprop">getProp</a> : 'v registry * sym * sym -&gt; 'v option
  val <a href="#val-putprop">putProp</a> : 'v registry * sym * sym * 'v -&gt; 'v
  val <a href="#val-remprop">remProp</a> : 'v registry * sym * sym -&gt; bool
  val <a href="#val-copysymbolcell">copySymbolCell</a> : 'v registry * sym * bool -&gt; sym
  val <a href="#val-setlazyfunhooks">setLazyFunHooks</a> :
    'v registry * {
      <a href="#fld-setlazyfunhooks.check">check</a> : sym -&gt; bool,
      <a href="#fld-setlazyfunhooks.lookup">lookup</a> : sym -&gt; 'v option,
      <a href="#fld-setlazyfunhooks.beforeunbind">beforeUnbind</a> : sym -&gt; unit
    } -&gt; unit
  val <a href="#val-resetlazyfuns">resetLazyFuns</a> : 'v registry -&gt; unit
end
</pre>

## Types and exceptions

### <a name="type-sym"></a>`sym`

```sml
type sym
```

Lisp-2 symbol descriptor carrying unique integer identity, print name,
optional home package ID, and mutable symbol flags.

### <a name="type-cell"></a>`cell`

```sml
type 'v cell
```

Polymorphic Lisp-2 symbol slot cell storing value, function, `setf`
function, and property-list references for a symbol.

### <a name="type-registry"></a>`registry`

```sml
type 'v registry
```

Polymorphic Lisp-2 slot registry mapping symbol IDs to `'v cell` records
with canonical `NIL`, `T`, and `KEYWORD` self-evaluating bindings.

### <a name="type-gensym_state"></a>`gensym_state`

```sml
type gensym_state
```

Mutable state tracking `*gensym-counter*` for [`gensym`](#val-gensym).

### <a name="type-gensym_arg"></a>`gensym_arg`

```sml
datatype gensym_arg =
    GensymDefault
  | GensymPrefix of string
  | GensymCounter of IntInf.int
```

Argument selector for [`gensym`](#val-gensym): default `"G"` and counter, explicit string
prefix, or explicit non-negative integer suffix without advancing the
counter.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gensymdefault"></a>`GensymDefault` |  |  |
| <a name="con-gensymprefix"></a>`GensymPrefix` | `string` |  |
| <a name="con-gensymcounter"></a>`GensymCounter` | `IntInf.int` |  |

### <a name="exn-unboundvariable"></a>`UnboundVariable`

```sml
exception UnboundVariable of sym
```

Raised when reading the value slot of an unbound symbol.

### <a name="exn-undefinedfunction"></a>`UndefinedFunction`

```sml
exception UndefinedFunction of sym
```

Raised when reading the function or `setf`\-function slot of an unbound
symbol.

### <a name="exn-constantsymbol"></a>`ConstantSymbol`

```sml
exception ConstantSymbol of sym
```

Raised when mutating or unbinding the value of a constant symbol such as
`NIL`, `T`, or a keyword.

## Canonical package IDs and singletons

### <a name="val-clpkgid"></a>`clPkgId`

```sml
val clPkgId : int
```

Canonical package ID (`0`) of `COMMON-LISP`.

### <a name="val-cluserpkgid"></a>`clUserPkgId`

```sml
val clUserPkgId : int
```

Canonical package ID (`1`) of `COMMON-LISP-USER`.

### <a name="val-keywordpkgid"></a>`keywordPkgId`

```sml
val keywordPkgId : int
```

Canonical package ID (`2`) of `KEYWORD`.

### <a name="val-nilsym"></a>`nilSym`

```sml
val nilSym : sym
```

Canonical `CL:NIL` symbol descriptor (`id = 0`, name `"NIL"`, home package
`CL`, constant).

### <a name="val-tsym"></a>`tSym`

```sml
val tSym : sym
```

Canonical `CL:T` symbol descriptor (`id = 1`, name `"T"`, home package
`CL`, constant).

## Symbol descriptor accessors and predicates

### <a name="val-id"></a>`id`

```sml
val id : sym -> int
```

`id s` returns the unique dense integer identifier of `s`.

### <a name="val-name"></a>`name`

```sml
val name : sym -> string
```

`name s` returns the print name of `s` (`symbol-name`).

### <a name="val-homepkgid"></a>`homePkgId`

```sml
val homePkgId : sym -> int option
```

`homePkgId s` returns the home package ID of `s`, or `NONE` if `s` is
uninterned.

### <a name="val-sethomepkgid"></a>`setHomePkgId`

```sml
val setHomePkgId : sym * int option -> unit
```

`setHomePkgId (s, pkgOpt)` updates the home package ID of `s` and keeps
its keyword flag synchronized with [`keywordPkgId`](#val-keywordpkgid).

### <a name="val-isnil"></a>`isNil`

```sml
val isNil : sym -> bool
```

`isNil s` returns `true` iff `s` is the canonical `CL:NIL` descriptor.

### <a name="val-ist"></a>`isT`

```sml
val isT : sym -> bool
```

`isT s` returns `true` iff `s` is the canonical `CL:T` descriptor.

### <a name="val-iskeyword"></a>`isKeyword`

```sml
val isKeyword : sym -> bool
```

`isKeyword s` returns `true` iff `s` has home package `KEYWORD`.

### <a name="val-isconstant"></a>`isConstant`

```sml
val isConstant : sym -> bool
```

`isConstant s` returns `true` iff `s` is marked constant (`constantp`).

### <a name="val-setconstant"></a>`setConstant`

```sml
val setConstant : sym * bool -> unit
```

`setConstant (s, flag)` sets or clears the constant flag on `s`.

### <a name="val-isspecial"></a>`isSpecial`

```sml
val isSpecial : sym -> bool
```

`isSpecial s` returns `true` iff `s` is proclaimed special.

### <a name="val-setspecial"></a>`setSpecial`

```sml
val setSpecial : sym * bool -> unit
```

`setSpecial (s, flag)` sets or clears the special-variable flag on `s`.

### <a name="val-isspecialop"></a>`isSpecialOp`

```sml
val isSpecialOp : sym -> bool
```

`isSpecialOp s` returns `true` iff `s` names an ANSI special operator.

### <a name="val-setspecialop"></a>`setSpecialOp`

```sml
val setSpecialOp : sym * bool -> unit
```

`setSpecialOp (s, flag)` sets or clears the special-operator flag on `s`.

### <a name="val-ismacro"></a>`isMacro`

```sml
val isMacro : sym -> bool
```

`isMacro s` returns `true` iff `s` is marked as a global macro.

### <a name="val-setmacro"></a>`setMacro`

```sml
val setMacro : sym * bool -> unit
```

`setMacro (s, flag)` sets or clears the macro flag on `s`.

### <a name="val-isselfevaluating"></a>`isSelfEvaluating`

```sml
val isSelfEvaluating : sym -> bool
```

`isSelfEvaluating s` returns `true` iff `s` evaluates to itself (`NIL`,
`T`, or a `KEYWORD` symbol).

### <a name="val-equal"></a>`equal`

```sml
val equal : sym * sym -> bool
```

`equal (a, b)` returns `true` iff `a` and `b` are the identical symbol
(`EQ`).

### <a name="val-compare"></a>`compare`

```sml
val compare : sym * sym -> order
```

`compare (a, b)` orders `a` and `b` deterministically by symbol ID.

### <a name="val-hash"></a>`hash`

```sml
val hash : sym -> word
```

`hash s` returns a deterministic hash word derived from `s`'s symbol ID.

## Symbol constructors and gensym

### <a name="val-makesymbol"></a>`makeSymbol`

```sml
val makeSymbol : string -> sym
```

`makeSymbol sname` creates a fresh uninterned symbol named `sname`.

### <a name="val-makeinterned"></a>`makeInterned`

```sml
val makeInterned : string * int -> sym
```

`makeInterned (sname, pkgId)` creates a fresh symbol named `sname` with
home package `pkgId`, marking it keyword and constant when `pkgId` is
[`keywordPkgId`](#val-keywordpkgid).

### <a name="val-copysymbol"></a>`copySymbol`

```sml
val copySymbol : sym * bool -> sym
```

`copySymbol (s, copyProps)` creates a fresh uninterned symbol with the
same print name as `s`.

### <a name="val-newgensymstate"></a>`newGensymState`

```sml
val newGensymState : unit -> gensym_state
```

`newGensymState ()` allocates a fresh `*gensym-counter*` initialized to `0`.

### <a name="val-gensymcounter"></a>`gensymCounter`

```sml
val gensymCounter : gensym_state -> IntInf.int
```

`gensymCounter st` returns the current `*gensym-counter*` of `st`.

### <a name="val-setgensymcounter"></a>`setGensymCounter`

```sml
val setGensymCounter : gensym_state * IntInf.int -> unit
```

`setGensymCounter (st, n)` sets `*gensym-counter*` of `st` to `n`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-gensym"></a>`gensym`

```sml
val gensym : gensym_state * gensym_arg -> sym
```

`gensym (st, arg)` creates a fresh uninterned symbol per `CL:GENSYM`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `arg` is `GensymCounter n` with `n < 0`.

## Polymorphic Lisp-2 cell registry

### <a name="val-newregistry"></a>`newRegistry`

```sml
val newRegistry : {
  unbound : 'v,
  nilVal : 'v,
  tVal : 'v,
  wrapSym : sym -> 'v
} -> 'v registry
```

`newRegistry {unbound, nilVal, tVal, wrapSym}` creates a Lisp-2 slot
registry parameterized over the host value representation `'v`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newregistry.unbound"></a>`unbound` | `'v` |  |
| <a name="fld-newregistry.nilval"></a>`nilVal` | `'v` |  |
| <a name="fld-newregistry.tval"></a>`tVal` | `'v` |  |
| <a name="fld-newregistry.wrapsym"></a>`wrapSym` | `sym -> 'v` |  |

### <a name="val-cellof"></a>`cellOf`

```sml
val cellOf : 'v registry * sym -> 'v cell
```

`cellOf (reg, s)` returns the canonical `'v cell` for `s` in `reg`,
initializing `NIL`, `T`, and `KEYWORD` self-values on first access.

### <a name="val-cellsym"></a>`cellSym`

```sml
val cellSym : 'v cell -> sym
```

`cellSym cell` returns the underlying symbol descriptor of `cell`.

### <a name="val-cellvalref"></a>`cellValRef`

```sml
val cellValRef : 'v cell -> 'v ref
```

`cellValRef cell` returns the mutable value reference of `cell` for fast
shallow dynamic binding (`SpecRef`/`SpecSet`).

### <a name="val-cellboundref"></a>`cellBoundRef`

```sml
val cellBoundRef : 'v cell -> bool ref
```

`cellBoundRef cell` returns the mutable bound-status reference of `cell`.

### <a name="val-cellplistref"></a>`cellPlistRef`

```sml
val cellPlistRef : 'v cell -> 'v ref
```

`cellPlistRef cell` returns a mutable raw plist value reference initialized
to `nilVal` for runtime cons-list plist integration.

### <a name="val-boundp"></a>`boundp`

```sml
val boundp : 'v registry * sym -> bool
```

`boundp (reg, s)` returns `true` iff `s` has a value binding in `reg`.

### <a name="val-symbolvalue"></a>`symbolValue`

```sml
val symbolValue : 'v registry * sym -> 'v
```

`symbolValue (reg, s)` returns the current value of `s` in `reg`.

**Raises** [`UnboundVariable`](#exn-unboundvariable) if `s` is unbound in `reg`.

### <a name="val-setsymbolvalue"></a>`setSymbolValue`

```sml
val setSymbolValue : 'v registry * sym * 'v -> unit
```

`setSymbolValue (reg, s, v)` binds the value of `s` to `v` in `reg`.

**Raises** [`ConstantSymbol`](#exn-constantsymbol) if `s` is constant (`NIL`, `T`, keyword, or
constant).

### <a name="val-setsymbolvalueinit"></a>`setSymbolValueInit`

```sml
val setSymbolValueInit : 'v registry * sym * 'v -> unit
```

`setSymbolValueInit (reg, s, v)` sets the value of `s` to `v` even when
`s` is marked constant, for `defconstant` and runtime boot.

### <a name="val-makunbound"></a>`makunbound`

```sml
val makunbound : 'v registry * sym -> sym
```

`makunbound (reg, s)` removes the value binding of `s` in `reg` and
returns `s`.

**Raises** [`ConstantSymbol`](#exn-constantsymbol) if `s` is constant.

### <a name="val-fboundp"></a>`fboundp`

```sml
val fboundp : 'v registry * sym -> bool
```

`fboundp (reg, s)` returns `true` iff `s` has a function binding in `reg`.

### <a name="val-symbolfunction"></a>`symbolFunction`

```sml
val symbolFunction : 'v registry * sym -> 'v
```

`symbolFunction (reg, s)` returns the function binding of `s` in `reg`.

**Raises** [`UndefinedFunction`](#exn-undefinedfunction) if `s` has no function binding.

### <a name="val-setsymbolfunction"></a>`setSymbolFunction`

```sml
val setSymbolFunction : 'v registry * sym * 'v -> unit
```

`setSymbolFunction (reg, s, f)` sets the function binding of `s` to `f`.

### <a name="val-fmakunbound"></a>`fmakunbound`

```sml
val fmakunbound : 'v registry * sym -> sym
```

`fmakunbound (reg, s)` removes the function binding of `s` in `reg` and
returns `s`.

### <a name="val-setfboundp"></a>`setfBoundp`

```sml
val setfBoundp : 'v registry * sym -> bool
```

`setfBoundp (reg, s)` returns `true` iff `(setf s)` has a function
binding in `reg`.

### <a name="val-symbolsetffunction"></a>`symbolSetfFunction`

```sml
val symbolSetfFunction : 'v registry * sym -> 'v
```

`symbolSetfFunction (reg, s)` returns the `(setf s)` function binding in
`reg`.

**Raises** [`UndefinedFunction`](#exn-undefinedfunction) if `(setf s)` is unbound.

### <a name="val-setsymbolsetffunction"></a>`setSymbolSetfFunction`

```sml
val setSymbolSetfFunction : 'v registry * sym * 'v -> unit
```

`setSymbolSetfFunction (reg, s, f)` binds the `(setf s)` function of `s`
to `f`.

### <a name="val-fmakunboundsetf"></a>`fmakunboundSetf`

```sml
val fmakunboundSetf : 'v registry * sym -> sym
```

`fmakunboundSetf (reg, s)` removes the `(setf s)` function binding of `s`
in `reg` and returns `s`.

### <a name="val-symbolplist"></a>`symbolPlist`

```sml
val symbolPlist : 'v registry * sym -> (sym * 'v) list
```

`symbolPlist (reg, s)` returns the property list pairs of `s` in `reg`.

### <a name="val-setsymbolplist"></a>`setSymbolPlist`

```sml
val setSymbolPlist : 'v registry * sym * (sym * 'v) list -> unit
```

`setSymbolPlist (reg, s, entries)` replaces the property list pairs of `s`
in `reg`.

### <a name="val-getprop"></a>`getProp`

```sml
val getProp : 'v registry * sym * sym -> 'v option
```

`getProp (reg, s, ind)` looks up indicator `ind` in `s`'s property list
using [`equal`](#val-equal).

### <a name="val-putprop"></a>`putProp`

```sml
val putProp : 'v registry * sym * sym * 'v -> 'v
```

`putProp (reg, s, ind, v)` sets indicator `ind` to `v` in `s`'s property
list and returns `v`.

### <a name="val-remprop"></a>`remProp`

```sml
val remProp : 'v registry * sym * sym -> bool
```

`remProp (reg, s, ind)` removes indicator `ind` from `s`'s property list,
returning `true` iff an entry was removed.

### <a name="val-copysymbolcell"></a>`copySymbolCell`

```sml
val copySymbolCell : 'v registry * sym * bool -> sym
```

`copySymbolCell (reg, s, copyProps)` creates an uninterned symbol like `s`.

When `copyProps` is `true`, copies value, function, `setf` function, and
property list entries in `reg`.

### <a name="val-setlazyfunhooks"></a>`setLazyFunHooks`

```sml
val setLazyFunHooks :
  'v registry * {
    check : sym -> bool,
    lookup : sym -> 'v option,
    beforeUnbind : sym -> unit
  } -> unit
```

`setLazyFunHooks (reg, hooks)` registers callbacks used when a symbol has
no materialized function cell yet, preserving lazy built-in primitives.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setlazyfunhooks.check"></a>`check` | `sym -> bool` |  |
| <a name="fld-setlazyfunhooks.lookup"></a>`lookup` | `sym -> 'v option` |  |
| <a name="fld-setlazyfunhooks.beforeunbind"></a>`beforeUnbind` | `sym -> unit` |  |

### <a name="val-resetlazyfuns"></a>`resetLazyFuns`

```sml
val resetLazyFuns : 'v registry -> unit
```

`resetLazyFuns reg` clears [`fmakunbound`](#val-fmakunbound) tombstones recorded in `reg`.

---

<sub>Generated by runedoc from lib/language/lisp/pkg/cl\_sym\_sig.sml; do not edit.</sub>
