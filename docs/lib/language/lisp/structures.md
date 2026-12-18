# Structures and what they implement

[Common Lisp front end, direct-style core IR, expander, and runtime support](README.md)

Every public structure of the library, with the signature it says it implements. Each has a page of
its own, which shows its members with the types it gives them; the signature's page says what they
mean. A signature of *none* means that no signature of the library names the structure: its own page
is then the only place it is described. *in* before a signature means that the signature of the
structure around it specifies this one.

`:>` before a signature means that the source seals the structure with it, so that its types are its
own; `:` that it matches it, which the test suite checks. Either way a program sees the members that
the signature names and no others.

| Structure |  | Signature | Realisations |  | Source |
| --- | --- | --- | --- | --- | --- |
| [`ClArray`](str/ClArray.md) | :> | [`CL_ARRAY`](sig/CL_ARRAY.md) |  |  | [lib/language/lisp/runtime/cl\_array.sml](../../../../lib/language/lisp/runtime/cl_array.sml) |
| [`ClClosRt`](str/ClClosRt.md) | :> | [`CL_CLOS_RT`](sig/CL_CLOS_RT.md) |  |  | [lib/language/lisp/runtime/cl\_clos\_rt.sml](../../../../lib/language/lisp/runtime/cl_clos_rt.sml) |
| [`ClControl`](str/ClControl.md) | :> | [`CL_CONTROL`](sig/CL_CONTROL.md) |  |  | [lib/language/lisp/runtime/cl\_control.sml](../../../../lib/language/lisp/runtime/cl_control.sml) |
| [`ClCore`](str/ClCore.md) | :> | [`CL_CORE`](sig/CL_CORE.md) |  |  | [lib/language/lisp/core/cl\_core.sml](../../../../lib/language/lisp/core/cl_core.sml) |
| [`ClCoreLint`](str/ClCoreLint.md) | :> | [`CL_CORE_LINT`](sig/CL_CORE_LINT.md) |  |  | [lib/language/lisp/core/cl\_core\_lint.sml](../../../../lib/language/lisp/core/cl_core_lint.sml) |
| [`ClCoreText`](str/ClCoreText.md) | :> | [`CL_CORE_TEXT`](sig/CL_CORE_TEXT.md) |  |  | [lib/language/lisp/core/cl\_core\_text.sml](../../../../lib/language/lisp/core/cl_core_text.sml) |
| [`ClEqual`](str/ClEqual.md) | :> | [`CL_EQUAL`](sig/CL_EQUAL.md) |  |  | [lib/language/lisp/runtime/cl\_equal.sml](../../../../lib/language/lisp/runtime/cl_equal.sml) |
| [`ClExpand`](str/ClExpand.md) | :> | [`CL_EXPAND`](sig/CL_EXPAND.md) |  |  | [lib/language/lisp/expand/cl\_expand.sml](../../../../lib/language/lisp/expand/cl_expand.sml) |
| [`ClExpandLint`](str/ClExpandLint.md) | :> | [`CL_EXPAND_LINT`](sig/CL_EXPAND_LINT.md) |  |  | [lib/language/lisp/expand/cl\_expand\_lint.sml](../../../../lib/language/lisp/expand/cl_expand_lint.sml) |
| [`ClFasl`](str/ClFasl.md) | :> | [`CL_FASL`](sig/CL_FASL.md) |  |  | [lib/language/lisp/core/cl\_fasl.sml](../../../../lib/language/lisp/core/cl_fasl.sml) |
| [`ClHashtab`](str/ClHashtab.md) | :> | [`CL_HASHTAB`](sig/CL_HASHTAB.md) |  |  | [lib/language/lisp/runtime/cl\_hashtab.sml](../../../../lib/language/lisp/runtime/cl_hashtab.sml) |
| [`ClInterp`](str/ClInterp.md) | :> | [`CL_INTERP`](sig/CL_INTERP.md) |  |  | [lib/language/lisp/core/cl\_interp.sml](../../../../lib/language/lisp/core/cl_interp.sml) |
| [`ClLambdaList`](str/ClLambdaList.md) | :> | [`CL_LAMBDA_LIST`](sig/CL_LAMBDA_LIST.md) |  |  | [lib/language/lisp/expand/cl\_lambda\_list.sml](../../../../lib/language/lisp/expand/cl_lambda_list.sml) |
| [`ClLibrary`](str/ClLibrary.md) | :> | [`CL_LIBRARY`](sig/CL_LIBRARY.md) |  |  | [lib/language/lisp/library/cl\_library.sml](../../../../lib/language/lisp/library/cl_library.sml) |
| [`ClNum`](str/ClNum.md) | :> | [`CL_NUM`](sig/CL_NUM.md) |  |  | [lib/language/lisp/runtime/cl\_num.sml](../../../../lib/language/lisp/runtime/cl_num.sml) |
| [`ClPackage`](str/ClPackage.md) | :> | [`CL_PACKAGE`](sig/CL_PACKAGE.md) |  |  | [lib/language/lisp/pkg/cl\_package.sml](../../../../lib/language/lisp/pkg/cl_package.sml) |
| [`ClPathname`](str/ClPathname.md) | :> | [`CL_PATHNAME`](sig/CL_PATHNAME.md) |  |  | [lib/language/lisp/runtime/cl\_pathname.sml](../../../../lib/language/lisp/runtime/cl_pathname.sml) |
| [`ClPrims`](str/ClPrims.md) | :> | [`CL_PRIMS`](sig/CL_PRIMS.md) |  |  | [lib/language/lisp/runtime/cl\_prims.sml](../../../../lib/language/lisp/runtime/cl_prims.sml) |
| [`ClPrint`](str/ClPrint.md) | :> | [`CL_PRINT`](sig/CL_PRINT.md) |  |  | [lib/language/lisp/syntax/cl\_print.sml](../../../../lib/language/lisp/syntax/cl_print.sml) |
| [`ClReader`](str/ClReader.md) | :> | [`CL_READER`](sig/CL_READER.md) |  |  | [lib/language/lisp/syntax/cl\_reader.sml](../../../../lib/language/lisp/syntax/cl_reader.sml) |
| [`ClReadtable`](str/ClReadtable.md) | :> | [`CL_READTABLE`](sig/CL_READTABLE.md) |  |  | [lib/language/lisp/syntax/cl\_readtable.sml](../../../../lib/language/lisp/syntax/cl_readtable.sml) |
| [`ClSource`](str/ClSource.md) | :> | [`CL_SOURCE`](sig/CL_SOURCE.md) |  |  | [lib/language/lisp/syntax/cl\_source.sml](../../../../lib/language/lisp/syntax/cl_source.sml) |
| [`ClSpecial`](str/ClSpecial.md) | :> | [`CL_SPECIAL`](sig/CL_SPECIAL.md) |  |  | [lib/language/lisp/runtime/cl\_special.sml](../../../../lib/language/lisp/runtime/cl_special.sml) |
| [`ClStream`](str/ClStream.md) | :> | [`CL_STREAM`](sig/CL_STREAM.md) |  |  | [lib/language/lisp/runtime/cl\_stream.sml](../../../../lib/language/lisp/runtime/cl_stream.sml) |
| [`ClSubtype`](str/ClSubtype.md) | :> | [`CL_SUBTYPE`](sig/CL_SUBTYPE.md) |  |  | [lib/language/lisp/runtime/cl\_subtype.sml](../../../../lib/language/lisp/runtime/cl_subtype.sml) |
| [`ClSupport`](str/ClSupport.md) | :> | [`CL_SUPPORT`](sig/CL_SUPPORT.md) |  |  | [lib/language/lisp/runtime/cl\_support.sml](../../../../lib/language/lisp/runtime/cl_support.sml) |
| [`ClSym`](str/ClSym.md) | :> | [`CL_SYM`](sig/CL_SYM.md) |  |  | [lib/language/lisp/pkg/cl\_sym.sml](../../../../lib/language/lisp/pkg/cl_sym.sml) |
| [`ClVal`](str/ClVal.md) | :> | [`CL_VAL`](sig/CL_VAL.md) |  |  | [lib/language/lisp/runtime/cl\_val.sml](../../../../lib/language/lisp/runtime/cl_val.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
