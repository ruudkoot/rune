# structure ScmVal

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmVal**

|  |  |
| --- | --- |
| Signature | [`SCM_VAL`](../sig/SCM_VAL.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_val.sml](../../../../../lib/language/scheme/runtime/scm_val.sml) |

## Synopsis

```sml
structure ScmVal :> SCM_VAL
```

## Members

What each means is on [`SCM_VAL`](../sig/SCM_VAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`buffer_mode`](../sig/SCM_VAL.md#type-buffer_mode) | `BufNone` &#124; `BufLine` &#124; `BufBlock` |
| datatype | [`cont_val`](../sig/SCM_VAL.md#type-cont_val) | `ContVal` |
| datatype | [`custom_port_ops`](../sig/SCM_VAL.md#type-custom_port_ops) | `CustomPortOps` |
| datatype | [`enum_universe`](../sig/SCM_VAL.md#type-enum_universe) | `EnumUniverse` |
| datatype | [`hashtab_kind`](../sig/SCM_VAL.md#type-hashtab_kind) | `HtEq` &#124; `HtEqv` &#124; `HtGeneric` |
| datatype | [`hashtable_state`](../sig/SCM_VAL.md#type-hashtable_state) | `HashtabState` |
| datatype | [`port_backing`](../sig/SCM_VAL.md#type-port_backing) | `BackStdIn` &#124; `BackStdOut` &#124; `BackStdErr` &#124; `BackFile` &#124; `BackBytesIn` &#124; `BackBytesOut` &#124; `BackStrIn` &#124; `BackStrOut` &#124; `BackCustomBin` &#124; `BackCustomTxt` &#124; `BackTranscoded` |
| datatype | [`port_codec`](../sig/SCM_VAL.md#type-port_codec) | `CodecLatin1` &#124; `CodecUtf8` &#124; `CodecUtf16` |
| datatype | [`port_dir`](../sig/SCM_VAL.md#type-port_dir) | `PortIn` &#124; `PortOut` &#124; `PortInOut` |
| datatype | [`port_eol`](../sig/SCM_VAL.md#type-port_eol) | `EolNone` &#124; `EolLf` &#124; `EolCr` &#124; `EolCrlf` &#124; `EolNel` &#124; `EolCrnel` &#124; `EolLs` |
| datatype | [`port_err_mode`](../sig/SCM_VAL.md#type-port_err_mode) | `ErrIgnore` &#124; `ErrRaise` &#124; `ErrReplace` |
| datatype | [`port_state`](../sig/SCM_VAL.md#type-port_state) | `PortState` |
| datatype | [`proc_val`](../sig/SCM_VAL.md#type-proc_val) | `CaseLam` &#124; `Proc0` &#124; `Proc1` &#124; `Proc2` &#124; `Proc3` &#124; `Proc4` &#124; `ProcN` |
| datatype | [`promise_state`](../sig/SCM_VAL.md#type-promise_state) | `PromiseDone` &#124; `PromiseLazy` |
| datatype | [`rcd`](../sig/SCM_VAL.md#type-rcd) | `Rcd` |
| datatype | [`real_num`](../sig/SCM_VAL.md#type-real_num) | `RBig` &#124; `RFix` &#124; `RFlo` &#124; `RRat` |
| datatype | [`rtd`](../sig/SCM_VAL.md#type-rtd) | `Rtd` |
| datatype | [`scm_val`](../sig/SCM_VAL.md#type-scm_val) | `Big` &#124; `Bool` &#124; `Box` &#124; `Bytevec` &#124; `Char` &#124; `Comp` &#124; `Cond` &#124; `Cont` &#124; `EnumSet` &#124; `Env` &#124; `Eof` &#124; `Fix` &#124; `Flo` &#124; `Hashtab` &#124; `MultiVal` &#124; `Nil` &#124; `Pair` &#124; `Param` &#124; `Port` &#124; `Proc` &#124; `Promise` &#124; `Rat` &#124; `Record` &#124; `Str` &#124; `Sym` &#124; `Syntax` &#124; `Uninit` &#124; `Vec` &#124; `Void` |
| datatype | [`transcoder`](../sig/SCM_VAL.md#type-transcoder) | `Transcoder` |
| datatype | [`winder`](../sig/SCM_VAL.md#type-winder) | `Winder` |
| val | [`cons`](../sig/SCM_VAL.md#val-cons) | `scm_val * scm_val -> scm_val` |
| val | [`consImm`](../sig/SCM_VAL.md#val-consimm) | `scm_val * scm_val -> scm_val` |
| val | [`eq`](../sig/SCM_VAL.md#val-eq) | `scm_val * scm_val -> bool` |
| val | [`eqv`](../sig/SCM_VAL.md#val-eqv) | `scm_val * scm_val -> bool` |
| val | [`eqvReal`](../sig/SCM_VAL.md#val-eqvreal) | `real * real -> bool` |
| val | [`fitsFixnum`](../sig/SCM_VAL.md#val-fitsfixnum) | `IntInf.int -> bool` |
| val | [`fixMax`](../sig/SCM_VAL.md#val-fixmax) | `IntInf.int` |
| val | [`fixMin`](../sig/SCM_VAL.md#val-fixmin) | `IntInf.int` |
| val | [`fixnumWidth`](../sig/SCM_VAL.md#val-fixnumwidth) | `int` |
| val | [`formatSimple`](../sig/SCM_VAL.md#val-formatsimple) | `scm_val -> string` |
| val | [`freshEnumId`](../sig/SCM_VAL.md#val-freshenumid) | `unit -> int` |
| val | [`freshHashtabId`](../sig/SCM_VAL.md#val-freshhashtabid) | `unit -> int` |
| val | [`freshParamId`](../sig/SCM_VAL.md#val-freshparamid) | `unit -> int` |
| val | [`freshPortId`](../sig/SCM_VAL.md#val-freshportid) | `unit -> int` |
| val | [`freshRtdId`](../sig/SCM_VAL.md#val-freshrtdid) | `unit -> int` |
| val | [`intInfToVal`](../sig/SCM_VAL.md#val-intinftoval) | `IntInf.int -> scm_val` |
| val | [`internSym`](../sig/SCM_VAL.md#val-internsym) | `string -> scm_val` |
| val | [`isExactZeroReal`](../sig/SCM_VAL.md#val-isexactzeroreal) | `real_num -> bool` |
| val | [`isTruthy`](../sig/SCM_VAL.md#val-istruthy) | `scm_val -> bool` |
| val | [`lazyObjId`](../sig/SCM_VAL.md#val-lazyobjid) | `scm_val -> int` |
| val | [`listToSml`](../sig/SCM_VAL.md#val-listtosml) | `scm_val -> scm_val list option` |
| val | [`makeComp`](../sig/SCM_VAL.md#val-makecomp) | `real_num * real_num -> scm_val` |
| val | [`makeStr`](../sig/SCM_VAL.md#val-makestr) | `string * bool -> scm_val` |
| val | [`objTag`](../sig/SCM_VAL.md#val-objtag) | `scm_val -> int` |
| val | [`ratToVal`](../sig/SCM_VAL.md#val-rattoval) | `Rational.t -> scm_val` |
| val | [`realNumToVal`](../sig/SCM_VAL.md#val-realnumtoval) | `real_num -> scm_val` |
| val | [`smlToList`](../sig/SCM_VAL.md#val-smltolist) | `scm_val list -> scm_val` |
| val | [`smlToListImm`](../sig/SCM_VAL.md#val-smltolistimm) | `scm_val list -> scm_val` |
| val | [`strToUtf8`](../sig/SCM_VAL.md#val-strtoutf8) | `int array -> string` |
| val | [`symId`](../sig/SCM_VAL.md#val-symid) | `scm_val -> int` |
| val | [`symName`](../sig/SCM_VAL.md#val-symname) | `scm_val -> string` |
| val | [`valToRealNum`](../sig/SCM_VAL.md#val-valtorealnum) | `scm_val -> real_num option` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_val.sml; do not edit.</sub>
