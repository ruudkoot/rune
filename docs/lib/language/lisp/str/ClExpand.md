# structure ClExpand

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClExpand**

|  |  |
| --- | --- |
| Signature | [`CL_EXPAND`](../sig/CL_EXPAND.md) |
| Status | required |
| Members | 57 |
| Tests | not listed |
| Source | [lib/language/lisp/expand/cl\_expand.sml](../../../../../lib/language/lisp/expand/cl_expand.sml) |

## Synopsis

```sml
structure ClExpand :> CL_EXPAND
```

Full ANSI Common Lisp macroexpander and compile-time evaluator.

## Members

What each means is on [`CL_EXPAND`](../sig/CL_EXPAND.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`env`](../sig/CL_EXPAND.md#type-env) | *a type of its own* |
| datatype | [`eval_when_action`](../sig/CL_EXPAND.md#type-eval_when_action) | `ActionCTT` &#124; `ActionNCT` &#124; `ActionEvaluate` &#124; `ActionDiscard` |
| type | [`eval_when_situations`](../sig/CL_EXPAND.md#type-eval_when_situations) | `{compileToplevel : bool, execute : bool, loadToplevel : bool}` |
| type | [`expand_result`](../sig/CL_EXPAND.md#type-expand_result) | `{env : env, macros : exported_macro list, maxLamId : int, maxStamp : int, program : {decls : {name : string, pkg : string option} list, init : ClCore.cl_exp, package : string option}, warnings : string list}` |
| type | [`exported_macro`](../sig/CL_EXPAND.md#type-exported_macro) | `{core : {body : ClCore.cl_exp, id : int, name : ClCore.fun_name option, span : {col : int, file : string, line : int}, spec : {allowOtherKeys : bool, aux : {init : ClCore.cl_exp, var : int} list, key : {init : ClCore.cl_exp, key : {name : string, pkg : string option}, suppliedP : int option, var : int} list, opt : {init : ClCore.cl_exp, suppliedP : int option, var : int} list, req : int list, rest : int option}}, name : {name : string, pkg : string option}}` |
| datatype | [`inline_status`](../sig/CL_EXPAND.md#type-inline_status) | `InlineDefault` &#124; `InlineYes` &#124; `InlineNo` |
| type | [`optimize_settings`](../sig/CL_EXPAND.md#type-optimize_settings) | `{compilationSpeed : int, debug : int, safety : int, space : int, speed : int}` |
| datatype | [`processing_mode`](../sig/CL_EXPAND.md#type-processing_mode) | `EvalLoad` &#124; `CompileFileCTT` &#124; `CompileFileNCT` |
| exception | [`ExpandError`](../sig/CL_EXPAND.md#exn-expanderror) | `of {col : int, endCol : int, endLine : int, file : string, line : int} * string` |
| val | [`compilerMacroFunction`](../sig/CL_EXPAND.md#val-compilermacrofunction) | `env * ClCore.fun_name -> ClInterp.value option` |
| val | [`constantp`](../sig/CL_EXPAND.md#val-constantp) | `env * ClReader.spanned -> bool` |
| val | [`currentPackage`](../sig/CL_EXPAND.md#val-currentpackage) | `env -> ClPackage.package` |
| val | [`customDeclarations`](../sig/CL_EXPAND.md#val-customdeclarations) | `env -> string list` |
| val | [`evalSource`](../sig/CL_EXPAND.md#val-evalsource) | `env * string * string -> ClInterp.value list * env` |
| val | [`evalWhenTransition`](../sig/CL_EXPAND.md#val-evalwhentransition) | `processing_mode * eval_when_situations -> eval_when_action` |
| val | [`expand`](../sig/CL_EXPAND.md#val-expand) | `env * ClReader.spanned list -> expand_result` |
| val | [`expandBackquote`](../sig/CL_EXPAND.md#val-expandbackquote) | `ClPackage.registry * ClReader.spanned -> ClReader.spanned` |
| val | [`expandCompileFile`](../sig/CL_EXPAND.md#val-expandcompilefile) | `env * ClReader.spanned list -> expand_result` |
| val | [`expandCompileFileSource`](../sig/CL_EXPAND.md#val-expandcompilefilesource) | `env * string * string -> expand_result` |
| val | [`expandCompilerMacro`](../sig/CL_EXPAND.md#val-expandcompilermacro) | `env * ClReader.spanned -> ClReader.spanned * bool` |
| val | [`expandOne`](../sig/CL_EXPAND.md#val-expandone) | `env * ClReader.spanned -> ClCore.cl_exp * env` |
| val | [`expandSource`](../sig/CL_EXPAND.md#val-expandsource) | `env * string * string -> expand_result` |
| val | [`expandStdlibSource`](../sig/CL_EXPAND.md#val-expandstdlibsource) | `env * string * string -> expand_result` |
| val | [`expandTopLevel`](../sig/CL_EXPAND.md#val-expandtoplevel) | `env * processing_mode * ClReader.spanned list -> expand_result` |
| val | [`extractMacroEnv`](../sig/CL_EXPAND.md#val-extractmacroenv) | `ClInterp.value -> env option` |
| val | [`formatError`](../sig/CL_EXPAND.md#val-formaterror) | `{col : int, endCol : int, endLine : int, file : string, line : int} * string -> string` |
| val | [`funFtypeDecl`](../sig/CL_EXPAND.md#val-funftypedecl) | `env * ClCore.fun_name -> ClReader.spanned option` |
| val | [`getMacroexpandHook`](../sig/CL_EXPAND.md#val-getmacroexpandhook) | `env -> ClInterp.value` |
| val | [`initialEnv`](../sig/CL_EXPAND.md#val-initialenv) | `ClPackage.registry -> env` |
| val | [`initialEnvWithReader`](../sig/CL_EXPAND.md#val-initialenvwithreader) | `{defaultFloatFormat : ClReader.float_format ref, evalHook : (ClReader.spanned -> ClReader.spanned) option ref, features : ClSym.sym list ref, package : ClPackage.package ref, pkgReg : ClPackage.registry, readBase : int ref, readEval : bool ref, readSuppress : bool ref, readtable : ClReader.spanned ClReadtable.readtable ref} -> env` |
| val | [`inlineStatus`](../sig/CL_EXPAND.md#val-inlinestatus) | `env * ClCore.fun_name -> inline_status` |
| val | [`installLazyMacro`](../sig/CL_EXPAND.md#val-installlazymacro) | `env * ClSym.sym * (unit -> ClInterp.value) -> unit` |
| val | [`interpVm`](../sig/CL_EXPAND.md#val-interpvm) | `env -> ClInterp.vm` |
| val | [`isDynamicExtent`](../sig/CL_EXPAND.md#val-isdynamicextent) | `env * ClSym.sym -> bool` |
| val | [`isIgnored`](../sig/CL_EXPAND.md#val-isignored) | `env * ClSym.sym -> bool` |
| val | [`isSpecialVar`](../sig/CL_EXPAND.md#val-isspecialvar) | `env * ClSym.sym -> bool` |
| val | [`lookupUninternedSymById`](../sig/CL_EXPAND.md#val-lookupuninternedsymbyid) | `env * int -> (int * ClSym.sym) option` |
| val | [`macroFunction`](../sig/CL_EXPAND.md#val-macrofunction) | `env * ClSym.sym -> ClInterp.value option` |
| val | [`macroexpand`](../sig/CL_EXPAND.md#val-macroexpand) | `env * ClReader.spanned -> ClReader.spanned * bool` |
| val | [`macroexpand1`](../sig/CL_EXPAND.md#val-macroexpand1) | `env * ClReader.spanned -> ClReader.spanned * bool` |
| val | [`optimizeSettings`](../sig/CL_EXPAND.md#val-optimizesettings) | `env -> optimize_settings` |
| val | [`pkgRegistry`](../sig/CL_EXPAND.md#val-pkgregistry) | `env -> ClPackage.registry` |
| val | [`setBeforeVmHook`](../sig/CL_EXPAND.md#val-setbeforevmhook) | `env * (unit -> unit) -> unit` |
| val | [`setCurrentPackage`](../sig/CL_EXPAND.md#val-setcurrentpackage) | `env * ClPackage.package -> env` |
| val | [`setExternalEvalHooks`](../sig/CL_EXPAND.md#val-setexternalevalhooks) | `{apply : ClInterp.value * ClInterp.value list -> ClInterp.outcome, evalExp : ClCore.cl_exp -> ClInterp.outcome, getFun : ClCore.fun_name -> ClInterp.value option, getMacroexpandHook : unit -> ClInterp.value option, opaqueToSpanned : exn * {col : int, endCol : int, endLine : int, file : string, line : int} -> ClReader.spanned option, resolveUninternedSym : int -> ClSym.sym option} option -> unit` |
| val | [`setExternalInlineHook`](../sig/CL_EXPAND.md#val-setexternalinlinehook) | `(ClCore.fun_name -> inline_status option) -> unit` |
| val | [`setExternalMacroHook`](../sig/CL_EXPAND.md#val-setexternalmacrohook) | `(ClSym.sym -> ClInterp.value option) -> unit` |
| val | [`setExternalOpaqueStrHook`](../sig/CL_EXPAND.md#val-setexternalopaquestrhook) | `(ClSym.sym -> string option) -> unit` |
| val | [`setExternalOpaqueValHook`](../sig/CL_EXPAND.md#val-setexternalopaquevalhook) | `(ClSym.sym -> ClInterp.value option) -> unit` |
| val | [`setGlobalInlineKey`](../sig/CL_EXPAND.md#val-setglobalinlinekey) | `env * string * inline_status -> unit` |
| val | [`setInlineStatus`](../sig/CL_EXPAND.md#val-setinlinestatus) | `env * ClCore.fun_name * bool -> unit` |
| val | [`setMacroexpandHook`](../sig/CL_EXPAND.md#val-setmacroexpandhook) | `env * ClInterp.value -> unit` |
| val | [`specialOperatorP`](../sig/CL_EXPAND.md#val-specialoperatorp) | `ClSym.sym -> bool` |
| val | [`syncReaderConfig`](../sig/CL_EXPAND.md#val-syncreaderconfig) | `env * {defaultFloatFormat : ClReader.float_format ref, evalHook : (ClReader.spanned -> ClReader.spanned) option ref, features : ClSym.sym list ref, package : ClPackage.package ref, pkgReg : ClPackage.registry, readBase : int ref, readEval : bool ref, readSuppress : bool ref, readtable : ClReader.spanned ClReadtable.readtable ref} -> unit` |
| val | [`undefGlobalMacro`](../sig/CL_EXPAND.md#val-undefglobalmacro) | `env * ClSym.sym -> unit` |
| val | [`varTypeDecl`](../sig/CL_EXPAND.md#val-vartypedecl) | `env * ClSym.sym -> ClReader.spanned option` |
| val | [`wrapMacroEnv`](../sig/CL_EXPAND.md#val-wrapmacroenv) | `env -> ClInterp.value` |

---

<sub>Generated by runedoc from lib/language/lisp/expand/cl\_expand.sml; do not edit.</sub>
