# structure ClVal

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClVal**

|  |  |
| --- | --- |
| Signature | [`CL_VAL`](../sig/CL_VAL.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_val.sml](../../../../../lib/language/lisp/runtime/cl_val.sml) |

## Synopsis

```sml
structure ClVal :> CL_VAL
```

Core Common Lisp runtime value representation, canonical `CL:NIL`/`CL:T`
registries, and GC-safe lazy object identity ([`CL_VAL`](../sig/CL_VAL.md)).

## Members

What each means is on [`CL_VAL`](../sig/CL_VAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cl_array`](../sig/CL_VAL.md#type-cl_array) | `ClArray` |
| datatype | [`cl_array_data`](../sig/CL_VAL.md#type-cl_array_data) | `DataNil` &#124; `DataBit` &#124; `DataU8` &#124; `DataChar` &#124; `DataDFloat` &#124; `DataT` |
| datatype | [`cl_array_elem_type`](../sig/CL_VAL.md#type-cl_array_elem_type) | `ElemNil` &#124; `ElemBit` &#124; `ElemU8` &#124; `ElemChar` &#124; `ElemDFloat` &#124; `ElemT` |
| datatype | [`cl_clos_instance`](../sig/CL_VAL.md#type-cl_clos_instance) | `ClClosInstance` |
| datatype | [`cl_fun`](../sig/CL_VAL.md#type-cl_fun) | `Fun0` &#124; `Fun1` &#124; `Fun2` &#124; `Fun3` &#124; `Fun4` &#124; `FunN` &#124; `FunNamed` |
| datatype | [`cl_hashtab`](../sig/CL_VAL.md#type-cl_hashtab) | `ClHashTab` |
| datatype | [`cl_pathname`](../sig/CL_VAL.md#type-cl_pathname) | `ClPathname` |
| datatype | [`cl_readtable`](../sig/CL_VAL.md#type-cl_readtable) | `ClReadtable` |
| datatype | [`cl_real`](../sig/CL_VAL.md#type-cl_real) | `Big` &#124; `DoubleFloat` &#124; `Fix` &#124; `Ratio` &#124; `SingleFloat` |
| datatype | [`cl_restart`](../sig/CL_VAL.md#type-cl_restart) | `ClRestart` |
| datatype | [`cl_stream`](../sig/CL_VAL.md#type-cl_stream) | `ClStream` |
| datatype | [`cl_struct`](../sig/CL_VAL.md#type-cl_struct) | `ClStruct` |
| datatype | [`cl_struct_desc`](../sig/CL_VAL.md#type-cl_struct_desc) | `ClStructDesc` |
| datatype | [`cl_val`](../sig/CL_VAL.md#type-cl_val) | `Arr` &#124; `Bignum` &#124; `Char` &#124; `Clos` &#124; `Complex` &#124; `Cons` &#124; `DFloat` &#124; `Fixnum` &#124; `Fun` &#124; `HashTab` &#124; `Nil` &#124; `Pathname` &#124; `Pkg` &#124; `RandomState` &#124; `Rat` &#124; `Readtable` &#124; `Restart` &#124; `SFloat` &#124; `Stream` &#124; `Struct` &#124; `Sym` &#124; `Unbound` |
| datatype | [`class_wrapper`](../sig/CL_VAL.md#type-class_wrapper) | `ClassWrapper` |
| datatype | [`hashtab_test`](../sig/CL_VAL.md#type-hashtab_test) | `HtEq` &#124; `HtEql` &#124; `HtEqual` &#124; `HtEqualp` |
| datatype | [`path_comp`](../sig/CL_VAL.md#type-path_comp) | `PathUnspec` &#124; `PathNil` &#124; `PathWild` &#124; `PathExact` &#124; `PathWildStr` |
| datatype | [`path_dir`](../sig/CL_VAL.md#type-path_dir) | `DirUnspec` &#124; `DirAbs` &#124; `DirRel` |
| datatype | [`path_dir_item`](../sig/CL_VAL.md#type-path_dir_item) | `DirLit` &#124; `DirWild` &#124; `DirWildInferiors` &#124; `DirUp` &#124; `DirBack` |
| datatype | [`path_version`](../sig/CL_VAL.md#type-path_version) | `VerUnspec` &#124; `VerNil` &#124; `VerNewest` &#124; `VerWild` &#124; `VerInt` |
| datatype | [`stream_backing`](../sig/CL_VAL.md#type-stream_backing) | `StreamStdIn` &#124; `StreamStdOut` &#124; `StreamStdErr` &#124; `StreamTextFileIn` &#124; `StreamTextFileOut` &#124; `StreamBinFileIn` &#124; `StreamBinFileOut` &#124; `StreamStringIn` &#124; `StreamStringOut` &#124; `StreamSynonym` &#124; `StreamBroadcast` &#124; `StreamConcatenated` &#124; `StreamTwoWay` &#124; `StreamEcho` &#124; `StreamGray` |
| datatype | [`stream_dir`](../sig/CL_VAL.md#type-stream_dir) | `StreamIn` &#124; `StreamOut` &#124; `StreamInOut` &#124; `StreamProbe` |
| datatype | [`stream_elem_type`](../sig/CL_VAL.md#type-stream_elem_type) | `StreamChar` &#124; `StreamU8` &#124; `StreamS8` |
| val | [`boolVal`](../sig/CL_VAL.md#val-boolval) | `bool -> cl_val` |
| val | [`cons`](../sig/CL_VAL.md#val-cons) | `cl_val * cl_val -> cl_val` |
| val | [`fitsFixnum`](../sig/CL_VAL.md#val-fitsfixnum) | `IntInf.int -> bool` |
| val | [`fixMax`](../sig/CL_VAL.md#val-fixmax) | `IntInf.int` |
| val | [`fixMin`](../sig/CL_VAL.md#val-fixmin) | `IntInf.int` |
| val | [`fixnumWidth`](../sig/CL_VAL.md#val-fixnumwidth) | `int` |
| val | [`freshObjId`](../sig/CL_VAL.md#val-freshobjid) | `unit -> int` |
| val | [`funTag`](../sig/CL_VAL.md#val-funtag) | `cl_fun -> int` |
| val | [`intInfToVal`](../sig/CL_VAL.md#val-intinftoval) | `IntInf.int -> cl_val` |
| val | [`internCl`](../sig/CL_VAL.md#val-interncl) | `string -> cl_val` |
| val | [`internInPkg`](../sig/CL_VAL.md#val-interninpkg) | `string * string -> cl_val` |
| val | [`internKw`](../sig/CL_VAL.md#val-internkw) | `string -> cl_val` |
| val | [`isTruthy`](../sig/CL_VAL.md#val-istruthy) | `cl_val -> bool` |
| val | [`listToSml`](../sig/CL_VAL.md#val-listtosml) | `cl_val -> cl_val list option` |
| val | [`makeComplex`](../sig/CL_VAL.md#val-makecomplex) | `cl_real * cl_real -> cl_val` |
| val | [`makeString`](../sig/CL_VAL.md#val-makestring) | `string -> cl_val` |
| val | [`makeUninterned`](../sig/CL_VAL.md#val-makeuninterned) | `string -> cl_val` |
| val | [`objId`](../sig/CL_VAL.md#val-objid) | `cl_val -> int` |
| val | [`pkgRegistry`](../sig/CL_VAL.md#val-pkgregistry) | `ClPackage.registry` |
| val | [`ratToVal`](../sig/CL_VAL.md#val-rattoval) | `Rational.t -> cl_val` |
| val | [`realTag`](../sig/CL_VAL.md#val-realtag) | `cl_real -> int` |
| val | [`realToSingle`](../sig/CL_VAL.md#val-realtosingle) | `real -> real` |
| val | [`realToVal`](../sig/CL_VAL.md#val-realtoval) | `cl_real -> cl_val` |
| val | [`resolveSym`](../sig/CL_VAL.md#val-resolvesym) | `cl_val -> ClSym.sym option` |
| val | [`smlToList`](../sig/CL_VAL.md#val-smltolist) | `cl_val list -> cl_val` |
| val | [`strToUtf8`](../sig/CL_VAL.md#val-strtoutf8) | `cl_array -> string` |
| val | [`symRegistry`](../sig/CL_VAL.md#val-symregistry) | `cl_val ClSym.registry` |
| val | [`symToVal`](../sig/CL_VAL.md#val-symtoval) | `ClSym.sym -> cl_val` |
| val | [`tVal`](../sig/CL_VAL.md#val-tval) | `cl_val` |
| val | [`valTag`](../sig/CL_VAL.md#val-valtag) | `cl_val -> int` |
| val | [`valToIntInf`](../sig/CL_VAL.md#val-valtointinf) | `cl_val -> IntInf.int option` |
| val | [`valToReal`](../sig/CL_VAL.md#val-valtoreal) | `cl_val -> cl_real option` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_val.sml; do not edit.</sub>
