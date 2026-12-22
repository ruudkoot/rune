# structure ClSym

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClSym**

|  |  |
| --- | --- |
| Signature | [`CL_SYM`](../sig/CL_SYM.md) |
| Status | required |
| Members | 66 |
| Tests | not listed |
| Source | [lib/language/lisp/pkg/cl\_sym.sml](../../../../../lib/language/lisp/pkg/cl_sym.sml) |

## Synopsis

```sml
structure ClSym :> CL_SYM
```

Common Lisp Lisp-2 symbol descriptors and polymorphic cell registries.

## Members

What each means is on [`CL_SYM`](../sig/CL_SYM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cell`](../sig/CL_SYM.md#type-cell) | *a type of its own* |
| datatype | [`gensym_arg`](../sig/CL_SYM.md#type-gensym_arg) | `GensymDefault` &#124; `GensymPrefix` &#124; `GensymCounter` |
| type | [`gensym_state`](../sig/CL_SYM.md#type-gensym_state) | *a type of its own* |
| type | [`registry`](../sig/CL_SYM.md#type-registry) | *a type of its own* |
| type | [`sym`](../sig/CL_SYM.md#type-sym) | *a type of its own* |
| exception | [`ConstantSymbol`](../sig/CL_SYM.md#exn-constantsymbol) | `of sym` |
| exception | [`UnboundVariable`](../sig/CL_SYM.md#exn-unboundvariable) | `of sym` |
| exception | [`UndefinedFunction`](../sig/CL_SYM.md#exn-undefinedfunction) | `of sym` |
| val | [`boundp`](../sig/CL_SYM.md#val-boundp) | `'a registry * sym -> bool` |
| val | [`cellBoundRef`](../sig/CL_SYM.md#val-cellboundref) | `'a cell -> bool ref` |
| val | [`cellOf`](../sig/CL_SYM.md#val-cellof) | `'a registry * sym -> 'a cell` |
| val | [`cellPlistRef`](../sig/CL_SYM.md#val-cellplistref) | `'a cell -> 'a ref` |
| val | [`cellSym`](../sig/CL_SYM.md#val-cellsym) | `'a cell -> sym` |
| val | [`cellValRef`](../sig/CL_SYM.md#val-cellvalref) | `'a cell -> 'a ref` |
| val | [`clPkgId`](../sig/CL_SYM.md#val-clpkgid) | `int` |
| val | [`clUserPkgId`](../sig/CL_SYM.md#val-cluserpkgid) | `int` |
| val | [`compare`](../sig/CL_SYM.md#val-compare) | `sym * sym -> order` |
| val | [`copySymbol`](../sig/CL_SYM.md#val-copysymbol) | `sym * bool -> sym` |
| val | [`copySymbolCell`](../sig/CL_SYM.md#val-copysymbolcell) | `'a registry * sym * bool -> sym` |
| val | [`equal`](../sig/CL_SYM.md#val-equal) | `sym * sym -> bool` |
| val | [`fboundp`](../sig/CL_SYM.md#val-fboundp) | `'a registry * sym -> bool` |
| val | [`fmakunbound`](../sig/CL_SYM.md#val-fmakunbound) | `'a registry * sym -> sym` |
| val | [`fmakunboundSetf`](../sig/CL_SYM.md#val-fmakunboundsetf) | `'a registry * sym -> sym` |
| val | [`gensym`](../sig/CL_SYM.md#val-gensym) | `gensym_state * gensym_arg -> sym` |
| val | [`gensymCounter`](../sig/CL_SYM.md#val-gensymcounter) | `gensym_state -> IntInf.int` |
| val | [`getProp`](../sig/CL_SYM.md#val-getprop) | `'a registry * sym * sym -> 'a option` |
| val | [`hash`](../sig/CL_SYM.md#val-hash) | `sym -> word` |
| val | [`homePkgId`](../sig/CL_SYM.md#val-homepkgid) | `sym -> int option` |
| val | [`id`](../sig/CL_SYM.md#val-id) | `sym -> int` |
| val | [`isConstant`](../sig/CL_SYM.md#val-isconstant) | `sym -> bool` |
| val | [`isKeyword`](../sig/CL_SYM.md#val-iskeyword) | `sym -> bool` |
| val | [`isMacro`](../sig/CL_SYM.md#val-ismacro) | `sym -> bool` |
| val | [`isNil`](../sig/CL_SYM.md#val-isnil) | `sym -> bool` |
| val | [`isSelfEvaluating`](../sig/CL_SYM.md#val-isselfevaluating) | `sym -> bool` |
| val | [`isSpecial`](../sig/CL_SYM.md#val-isspecial) | `sym -> bool` |
| val | [`isSpecialOp`](../sig/CL_SYM.md#val-isspecialop) | `sym -> bool` |
| val | [`isT`](../sig/CL_SYM.md#val-ist) | `sym -> bool` |
| val | [`keywordPkgId`](../sig/CL_SYM.md#val-keywordpkgid) | `int` |
| val | [`makeInterned`](../sig/CL_SYM.md#val-makeinterned) | `string * int -> sym` |
| val | [`makeSymbol`](../sig/CL_SYM.md#val-makesymbol) | `string -> sym` |
| val | [`makunbound`](../sig/CL_SYM.md#val-makunbound) | `'a registry * sym -> sym` |
| val | [`name`](../sig/CL_SYM.md#val-name) | `sym -> string` |
| val | [`newGensymState`](../sig/CL_SYM.md#val-newgensymstate) | `unit -> gensym_state` |
| val | [`newRegistry`](../sig/CL_SYM.md#val-newregistry) | `{nilVal : 'a, tVal : 'a, unbound : 'a, wrapSym : sym -> 'a} -> 'a registry` |
| val | [`nilSym`](../sig/CL_SYM.md#val-nilsym) | `sym` |
| val | [`putProp`](../sig/CL_SYM.md#val-putprop) | `'a registry * sym * sym * 'a -> 'a` |
| val | [`remProp`](../sig/CL_SYM.md#val-remprop) | `'a registry * sym * sym -> bool` |
| val | [`resetLazyFuns`](../sig/CL_SYM.md#val-resetlazyfuns) | `'a registry -> unit` |
| val | [`setConstant`](../sig/CL_SYM.md#val-setconstant) | `sym * bool -> unit` |
| val | [`setGensymCounter`](../sig/CL_SYM.md#val-setgensymcounter) | `gensym_state * IntInf.int -> unit` |
| val | [`setHomePkgId`](../sig/CL_SYM.md#val-sethomepkgid) | `sym * int option -> unit` |
| val | [`setLazyFunHooks`](../sig/CL_SYM.md#val-setlazyfunhooks) | `'a registry * {beforeUnbind : sym -> unit, check : sym -> bool, lookup : sym -> 'a option} -> unit` |
| val | [`setMacro`](../sig/CL_SYM.md#val-setmacro) | `sym * bool -> unit` |
| val | [`setSpecial`](../sig/CL_SYM.md#val-setspecial) | `sym * bool -> unit` |
| val | [`setSpecialOp`](../sig/CL_SYM.md#val-setspecialop) | `sym * bool -> unit` |
| val | [`setSymbolFunction`](../sig/CL_SYM.md#val-setsymbolfunction) | `'a registry * sym * 'a -> unit` |
| val | [`setSymbolPlist`](../sig/CL_SYM.md#val-setsymbolplist) | `'a registry * sym * (sym * 'a) list -> unit` |
| val | [`setSymbolSetfFunction`](../sig/CL_SYM.md#val-setsymbolsetffunction) | `'a registry * sym * 'a -> unit` |
| val | [`setSymbolValue`](../sig/CL_SYM.md#val-setsymbolvalue) | `'a registry * sym * 'a -> unit` |
| val | [`setSymbolValueInit`](../sig/CL_SYM.md#val-setsymbolvalueinit) | `'a registry * sym * 'a -> unit` |
| val | [`setfBoundp`](../sig/CL_SYM.md#val-setfboundp) | `'a registry * sym -> bool` |
| val | [`symbolFunction`](../sig/CL_SYM.md#val-symbolfunction) | `'a registry * sym -> 'a` |
| val | [`symbolPlist`](../sig/CL_SYM.md#val-symbolplist) | `'a registry * sym -> (sym * 'a) list` |
| val | [`symbolSetfFunction`](../sig/CL_SYM.md#val-symbolsetffunction) | `'a registry * sym -> 'a` |
| val | [`symbolValue`](../sig/CL_SYM.md#val-symbolvalue) | `'a registry * sym -> 'a` |
| val | [`tSym`](../sig/CL_SYM.md#val-tsym) | `sym` |

---

<sub>Generated by runedoc from lib/language/lisp/pkg/cl\_sym.sml; do not edit.</sub>
