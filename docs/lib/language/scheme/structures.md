# Structures and what they implement

[Scheme front end, core IR, hygienic expander, and runtime support](README.md)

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
| [`ScmAssignConv`](str/ScmAssignConv.md) | :> | [`SCM_ASSIGN_CONV`](sig/SCM_ASSIGN_CONV.md) |  |  | [lib/language/scheme/core/scm\_assign\_conv.sml](../../../../lib/language/scheme/core/scm_assign_conv.sml) |
| [`ScmBytevec`](str/ScmBytevec.md) | :> | [`SCM_BYTEVEC`](sig/SCM_BYTEVEC.md) |  |  | [lib/language/scheme/runtime/scm\_bytevec.sml](../../../../lib/language/scheme/runtime/scm_bytevec.sml) |
| [`ScmControl`](str/ScmControl.md) | :> | [`SCM_CONTROL`](sig/SCM_CONTROL.md) |  |  | [lib/language/scheme/runtime/scm\_control.sml](../../../../lib/language/scheme/runtime/scm_control.sml) |
| [`ScmCore`](str/ScmCore.md) | :> | [`SCM_CORE`](sig/SCM_CORE.md) |  |  | [lib/language/scheme/core/scm\_core.sml](../../../../lib/language/scheme/core/scm_core.sml) |
| [`ScmCoreLint`](str/ScmCoreLint.md) | :> | [`SCM_CORE_LINT`](sig/SCM_CORE_LINT.md) |  |  | [lib/language/scheme/core/scm\_core\_lint.sml](../../../../lib/language/scheme/core/scm_core_lint.sml) |
| [`ScmCoreText`](str/ScmCoreText.md) | :> | [`SCM_CORE_TEXT`](sig/SCM_CORE_TEXT.md) |  |  | [lib/language/scheme/core/scm\_core\_text.sml](../../../../lib/language/scheme/core/scm_core_text.sml) |
| [`ScmDatum`](str/ScmDatum.md) | :> | [`SCM_DATUM`](sig/SCM_DATUM.md) |  |  | [lib/language/scheme/syntax/scm\_datum.sml](../../../../lib/language/scheme/syntax/scm_datum.sml) |
| [`ScmDialect`](str/ScmDialect.md) | :> | [`SCM_DIALECT`](sig/SCM_DIALECT.md) |  |  | [lib/language/scheme/syntax/scm\_dialect.sml](../../../../lib/language/scheme/syntax/scm_dialect.sml) |
| [`ScmEnums`](str/ScmEnums.md) | :> | [`SCM_ENUMS`](sig/SCM_ENUMS.md) |  |  | [lib/language/scheme/runtime/scm\_enums.sml](../../../../lib/language/scheme/runtime/scm_enums.sml) |
| [`ScmEqual`](str/ScmEqual.md) | :> | [`SCM_EQUAL`](sig/SCM_EQUAL.md) |  |  | [lib/language/scheme/runtime/scm\_equal.sml](../../../../lib/language/scheme/runtime/scm_equal.sml) |
| [`ScmExpand`](str/ScmExpand.md) | :> | [`SCM_EXPAND`](sig/SCM_EXPAND.md) |  |  | [lib/language/scheme/expand/scm\_expand.sml](../../../../lib/language/scheme/expand/scm_expand.sml) |
| [`ScmExpandLint`](str/ScmExpandLint.md) | :> | [`SCM_EXPAND_LINT`](sig/SCM_EXPAND_LINT.md) |  |  | [lib/language/scheme/expand/scm\_expand\_lint.sml](../../../../lib/language/scheme/expand/scm_expand_lint.sml) |
| [`ScmHashtab`](str/ScmHashtab.md) | :> | [`SCM_HASHTAB`](sig/SCM_HASHTAB.md) |  |  | [lib/language/scheme/runtime/scm\_hashtab.sml](../../../../lib/language/scheme/runtime/scm_hashtab.sml) |
| [`ScmInterp`](str/ScmInterp.md) | :> | [`SCM_INTERP`](sig/SCM_INTERP.md) |  |  | [lib/language/scheme/core/scm\_interp.sml](../../../../lib/language/scheme/core/scm_interp.sml) |
| [`ScmLetrec`](str/ScmLetrec.md) | :> | [`SCM_LETREC`](sig/SCM_LETREC.md) |  |  | [lib/language/scheme/core/scm\_letrec.sml](../../../../lib/language/scheme/core/scm_letrec.sml) |
| [`ScmLexer`](str/ScmLexer.md) | :> | [`SCM_LEXER`](sig/SCM_LEXER.md) |  |  | [lib/language/scheme/syntax/scm\_lexer.sml](../../../../lib/language/scheme/syntax/scm_lexer.sml) |
| [`ScmLibrary`](str/ScmLibrary.md) | :> | [`SCM_LIBRARY`](sig/SCM_LIBRARY.md) |  |  | [lib/language/scheme/library/scm\_library.sml](../../../../lib/language/scheme/library/scm_library.sml) |
| [`ScmNum`](str/ScmNum.md) | :> | [`SCM_NUM`](sig/SCM_NUM.md) |  |  | [lib/language/scheme/runtime/scm\_num.sml](../../../../lib/language/scheme/runtime/scm_num.sml) |
| [`ScmPorts`](str/ScmPorts.md) | :> | [`SCM_PORTS`](sig/SCM_PORTS.md) |  |  | [lib/language/scheme/runtime/scm\_ports.sml](../../../../lib/language/scheme/runtime/scm_ports.sml) |
| [`ScmPrims`](str/ScmPrims.md) | :> | [`SCM_PRIMS`](sig/SCM_PRIMS.md) |  |  | [lib/language/scheme/runtime/scm\_prims.sml](../../../../lib/language/scheme/runtime/scm_prims.sml) |
| [`ScmPrint`](str/ScmPrint.md) | :> | [`SCM_PRINT`](sig/SCM_PRINT.md) |  |  | [lib/language/scheme/syntax/scm\_print.sml](../../../../lib/language/scheme/syntax/scm_print.sml) |
| [`ScmR6rsLib`](str/ScmR6rsLib.md) | :> | [`SCM_R6RS_LIB`](sig/SCM_R6RS_LIB.md) |  |  | [lib/language/scheme/library/scm\_r6rs\_lib.sml](../../../../lib/language/scheme/library/scm_r6rs_lib.sml) |
| [`ScmReader`](str/ScmReader.md) | :> | [`SCM_READER`](sig/SCM_READER.md) |  |  | [lib/language/scheme/syntax/scm\_reader.sml](../../../../lib/language/scheme/syntax/scm_reader.sml) |
| [`ScmRecords`](str/ScmRecords.md) | :> | [`SCM_RECORDS`](sig/SCM_RECORDS.md) |  |  | [lib/language/scheme/runtime/scm\_records.sml](../../../../lib/language/scheme/runtime/scm_records.sml) |
| [`ScmScopes`](str/ScmScopes.md) | :> | [`SCM_SCOPES`](sig/SCM_SCOPES.md) |  |  | [lib/language/scheme/expand/scm\_scopes.sml](../../../../lib/language/scheme/expand/scm_scopes.sml) |
| [`ScmSource`](str/ScmSource.md) | :> | [`SCM_SOURCE`](sig/SCM_SOURCE.md) |  |  | [lib/language/scheme/syntax/scm\_source.sml](../../../../lib/language/scheme/syntax/scm_source.sml) |
| [`ScmSupport`](str/ScmSupport.md) | :> | [`SCM_SUPPORT`](sig/SCM_SUPPORT.md) |  |  | [lib/language/scheme/runtime/scm\_support.sml](../../../../lib/language/scheme/runtime/scm_support.sml) |
| [`ScmSyntaxObj`](str/ScmSyntaxObj.md) | :> | [`SCM_SYNTAX_OBJ`](sig/SCM_SYNTAX_OBJ.md) |  |  | [lib/language/scheme/expand/scm\_syntax\_obj.sml](../../../../lib/language/scheme/expand/scm_syntax_obj.sml) |
| [`ScmVal`](str/ScmVal.md) | :> | [`SCM_VAL`](sig/SCM_VAL.md) |  |  | [lib/language/scheme/runtime/scm\_val.sml](../../../../lib/language/scheme/runtime/scm_val.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
