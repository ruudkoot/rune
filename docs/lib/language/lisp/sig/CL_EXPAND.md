# signature CL_EXPAND

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_EXPAND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 57 of 57 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/expand/cl\_expand\_sig.sml](../../../../../lib/language/lisp/expand/cl_expand_sig.sml) |

## Synopsis

```sml
signature CL_EXPAND
structure ClExpand :> CL_EXPAND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClExpand`](../str/ClExpand.md) | Full ANSI Common Lisp macroexpander and compile-time evaluator. | [lib/language/lisp/expand/cl\_expand.sml](../../../../../lib/language/lisp/expand/cl_expand.sml) |

Full ANSI Common Lisp macroexpander and compile-time evaluator interface
(docs/plans/language/lisp.md, M5).

Expands surface Common Lisp forms into direct-style [`ClCore.program`](../sig/CL_CORE.md#type-program) /
[`ClCore.cl_exp`](../sig/CL_CORE.md#type-cl_exp), executing compile-time macroexpanders via [`ClInterp`](../str/ClInterp.md).
Covers all 25 ANSI special operators, `defmacro`/`macrolet`,
`symbol-macrolet`/`define-symbol-macro`, `define-compiler-macro`,
`*macroexpand-hook*`, exact CLHS section 3.2.3.1 `EVAL-WHEN` processing-mode
transitions, declarations, backquote expansion, and `CL:NIL` duality.

## Contents

[Exceptions, modes, and metadata types](#exceptions-modes-and-metadata-types) &middot;
[Environment construction and queries](#environment-construction-and-queries) &middot;
[EVAL-WHEN matrix and ANSI introspection](#eval-when-matrix-and-ansi-introspection) &middot;
[Expansion and compile-time evaluation](#expansion-and-compile-time-evaluation) &middot;
[Runtime eval-bridge integration hooks](#runtime-eval-bridge-integration-hooks)

## Interface

<pre>
signature CL_EXPAND =
sig
  exception <a href="#exn-expanderror">ExpandError</a> of ClSource.span * string
  val <a href="#val-formaterror">formatError</a> : ClSource.span * string -&gt; string
  datatype <a href="#type-processing_mode">processing_mode</a> =
      <a href="#con-evalload">EvalLoad</a>
    | <a href="#con-compilefilectt">CompileFileCTT</a>
    | <a href="#con-compilefilenct">CompileFileNCT</a>
  datatype <a href="#type-eval_when_action">eval_when_action</a> =
      <a href="#con-actionctt">ActionCTT</a>
    | <a href="#con-actionnct">ActionNCT</a>
    | <a href="#con-actionevaluate">ActionEvaluate</a>
    | <a href="#con-actiondiscard">ActionDiscard</a>
  type <a href="#type-eval_when_situations">eval_when_situations</a> = {
    <a href="#fld-eval_when_situations.compiletoplevel">compileToplevel</a> : bool,
    <a href="#fld-eval_when_situations.loadtoplevel">loadToplevel</a> : bool,
    <a href="#fld-eval_when_situations.execute">execute</a> : bool
  }
  datatype <a href="#type-inline_status">inline_status</a> =
      <a href="#con-inlinedefault">InlineDefault</a>
    | <a href="#con-inlineyes">InlineYes</a>
    | <a href="#con-inlineno">InlineNo</a>
  type <a href="#type-optimize_settings">optimize_settings</a> = {
    <a href="#fld-optimize_settings.speed">speed</a> : int,
    <a href="#fld-optimize_settings.safety">safety</a> : int,
    <a href="#fld-optimize_settings.space">space</a> : int,
    <a href="#fld-optimize_settings.debug">debug</a> : int,
    <a href="#fld-optimize_settings.compilationspeed">compilationSpeed</a> : int
  }
  type <a href="#type-exported_macro">exported_macro</a> = {
    <a href="#fld-exported_macro.name">name</a> : ClCore.sym_ref,
    <a href="#fld-exported_macro.core">core</a> : ClCore.cl_lam
  }
  type <a href="#type-env">env</a>
  type <a href="#type-expand_result">expand_result</a> = {
    <a href="#fld-expand_result.program">program</a> : ClCore.program,
    <a href="#fld-expand_result.macros">macros</a> : exported_macro list,
    <a href="#fld-expand_result.env">env</a> : env,
    <a href="#fld-expand_result.maxstamp">maxStamp</a> : int,
    <a href="#fld-expand_result.maxlamid">maxLamId</a> : int,
    <a href="#fld-expand_result.warnings">warnings</a> : string list
  }
  val <a href="#val-initialenv">initialEnv</a> : ClPackage.registry -&gt; env
  val <a href="#val-initialenvwithreader">initialEnvWithReader</a> : ClReader.config -&gt; env
  val <a href="#val-pkgregistry">pkgRegistry</a> : env -&gt; ClPackage.registry
  val <a href="#val-currentpackage">currentPackage</a> : env -&gt; ClPackage.package
  val <a href="#val-setcurrentpackage">setCurrentPackage</a> : env * ClPackage.package -&gt; env
  val <a href="#val-interpvm">interpVm</a> : env -&gt; ClInterp.vm
  val <a href="#val-getmacroexpandhook">getMacroexpandHook</a> : env -&gt; ClInterp.value
  val <a href="#val-setmacroexpandhook">setMacroexpandHook</a> : env * ClInterp.value -&gt; unit
  val <a href="#val-isspecialvar">isSpecialVar</a> : env * ClSym.sym -&gt; bool
  val <a href="#val-inlinestatus">inlineStatus</a> : env * ClCore.fun_name -&gt; inline_status
  val <a href="#val-vartypedecl">varTypeDecl</a> : env * ClSym.sym -&gt; ClReader.spanned option
  val <a href="#val-funftypedecl">funFtypeDecl</a> : env * ClCore.fun_name -&gt; ClReader.spanned option
  val <a href="#val-isignored">isIgnored</a> : env * ClSym.sym -&gt; bool
  val <a href="#val-isdynamicextent">isDynamicExtent</a> : env * ClSym.sym -&gt; bool
  val <a href="#val-optimizesettings">optimizeSettings</a> : env -&gt; optimize_settings
  val <a href="#val-customdeclarations">customDeclarations</a> : env -&gt; string list
  val <a href="#val-evalwhentransition">evalWhenTransition</a> : processing_mode * eval_when_situations -&gt; eval_when_action
  val <a href="#val-macrofunction">macroFunction</a> : env * ClSym.sym -&gt; ClInterp.value option
  val <a href="#val-compilermacrofunction">compilerMacroFunction</a> : env * ClCore.fun_name -&gt; ClInterp.value option
  val <a href="#val-macroexpand1">macroexpand1</a> : env * ClReader.spanned -&gt; ClReader.spanned * bool
  val <a href="#val-macroexpand">macroexpand</a> : env * ClReader.spanned -&gt; ClReader.spanned * bool
  val <a href="#val-expandcompilermacro">expandCompilerMacro</a> : env * ClReader.spanned -&gt; ClReader.spanned * bool
  val <a href="#val-expandbackquote">expandBackquote</a> : ClPackage.registry * ClReader.spanned -&gt; ClReader.spanned
  val <a href="#val-constantp">constantp</a> : env * ClReader.spanned -&gt; bool
  val <a href="#val-specialoperatorp">specialOperatorP</a> : ClSym.sym -&gt; bool
  val <a href="#val-expandtoplevel">expandTopLevel</a> : env * processing_mode * ClReader.spanned list -&gt; expand_result
  val <a href="#val-expand">expand</a> : env * ClReader.spanned list -&gt; expand_result
  val <a href="#val-expandcompilefile">expandCompileFile</a> : env * ClReader.spanned list -&gt; expand_result
  val <a href="#val-expandone">expandOne</a> : env * ClReader.spanned -&gt; ClCore.cl_exp * env
  val <a href="#val-expandsource">expandSource</a> : env * string * string -&gt; expand_result
  val <a href="#val-expandcompilefilesource">expandCompileFileSource</a> : env * string * string -&gt; expand_result
  val <a href="#val-expandstdlibsource">expandStdlibSource</a> : env * string * string -&gt; expand_result
  val <a href="#val-evalsource">evalSource</a> : env * string * string -&gt; ClInterp.value list * env
  val <a href="#val-setexternalmacrohook">setExternalMacroHook</a> : (ClSym.sym -&gt; ClInterp.value option) -&gt; unit
  val <a href="#val-setexternalinlinehook">setExternalInlineHook</a> : (ClCore.fun_name -&gt; inline_status option) -&gt; unit
  val <a href="#val-setexternalopaquestrhook">setExternalOpaqueStrHook</a> : (ClSym.sym -&gt; string option) -&gt; unit
  val <a href="#val-setexternalopaquevalhook">setExternalOpaqueValHook</a> : (ClSym.sym -&gt; ClInterp.value option) -&gt; unit
  val <a href="#val-setglobalinlinekey">setGlobalInlineKey</a> : env * string * inline_status -&gt; unit
  val <a href="#val-setinlinestatus">setInlineStatus</a> : env * ClCore.fun_name * bool -&gt; unit
  val <a href="#val-installlazymacro">installLazyMacro</a> : env * ClSym.sym * (unit -&gt; ClInterp.value) -&gt; unit
  val <a href="#val-setbeforevmhook">setBeforeVmHook</a> : env * (unit -&gt; unit) -&gt; unit
  val <a href="#val-setexternalevalhooks">setExternalEvalHooks</a> : {
    <a href="#fld-setexternalevalhooks.evalexp">evalExp</a> : ClCore.cl_exp -&gt; ClInterp.outcome,
    <a href="#fld-setexternalevalhooks.apply">apply</a> : ClInterp.value * ClInterp.value list -&gt; ClInterp.outcome,
    <a href="#fld-setexternalevalhooks.getmacroexpandhook">getMacroexpandHook</a> : unit -&gt; ClInterp.value option,
    <a href="#fld-setexternalevalhooks.getfun">getFun</a> : ClCore.fun_name -&gt; ClInterp.value option,
    <a href="#fld-setexternalevalhooks.opaquetospanned">opaqueToSpanned</a> : exn * ClSource.span -&gt; ClReader.spanned option,
    <a href="#fld-setexternalevalhooks.resolveuninternedsym">resolveUninternedSym</a> : int -&gt; ClSym.sym option
  } option -&gt; unit
  val <a href="#val-lookupuninternedsymbyid">lookupUninternedSymById</a> : env * int -&gt; (int * ClSym.sym) option
  val <a href="#val-extractmacroenv">extractMacroEnv</a> : ClInterp.value -&gt; env option
  val <a href="#val-wrapmacroenv">wrapMacroEnv</a> : env -&gt; ClInterp.value
  val <a href="#val-undefglobalmacro">undefGlobalMacro</a> : env * ClSym.sym -&gt; unit
  val <a href="#val-syncreaderconfig">syncReaderConfig</a> : env * ClReader.config -&gt; unit
end
</pre>

## Exceptions, modes, and metadata types

### <a name="exn-expanderror"></a>`ExpandError`

```sml
exception ExpandError of ClSource.span * string
```

Raised on syntax, macroexpansion, binding, or declaration errors.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : ClSource.span * string -> string
```

`formatError (sp, msg)` formats an expansion error as
`FILE:LINE:COL: expand error: MSG`.

### <a name="type-processing_mode"></a>`processing_mode`

```sml
datatype processing_mode =
    EvalLoad
  | CompileFileCTT
  | CompileFileNCT
```

Top-level evaluation and `compile-file` processing mode (CLHS section 3.2.3.1).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-evalload"></a>`EvalLoad` |  | `eval` / `load` mode: evaluates `:execute` forms |
| <a name="con-compilefilectt"></a>`CompileFileCTT` |  | `compile-file` compile-time-too mode |
| <a name="con-compilefilenct"></a>`CompileFileNCT` |  | `compile-file` not-compile-time mode |

### <a name="type-eval_when_action"></a>`eval_when_action`

```sml
datatype eval_when_action =
    ActionCTT
  | ActionNCT
  | ActionEvaluate
  | ActionDiscard
```

Action determined by the CLHS section 3.2.3.1 `EVAL-WHEN` matrix.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-actionctt"></a>`ActionCTT` |  | process body as top-level forms in [`CompileFileCTT`](#con-compilefilectt) |
| <a name="con-actionnct"></a>`ActionNCT` |  | process body as top-level forms in [`CompileFileNCT`](#con-compilefilenct) |
| <a name="con-actionevaluate"></a>`ActionEvaluate` |  | evaluate body at compile time only; emit `NIL` |
| <a name="con-actiondiscard"></a>`ActionDiscard` |  | neither evaluate nor emit |

### <a name="type-eval_when_situations"></a>`eval_when_situations`

```sml
type eval_when_situations = {
  compileToplevel : bool,
  loadToplevel : bool,
  execute : bool
}
```

Parsed `EVAL-WHEN` situation flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eval_when_situations.compiletoplevel"></a>`compileToplevel` | `bool` |  |
| <a name="fld-eval_when_situations.loadtoplevel"></a>`loadToplevel` | `bool` |  |
| <a name="fld-eval_when_situations.execute"></a>`execute` | `bool` |  |

### <a name="type-inline_status"></a>`inline_status`

```sml
datatype inline_status =
    InlineDefault
  | InlineYes
  | InlineNo
```

Function inlining declaration status (`inline` / `notinline`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inlinedefault"></a>`InlineDefault` |  | no explicit `inline` or `notinline` declaration |
| <a name="con-inlineyes"></a>`InlineYes` |  | declared `inline` |
| <a name="con-inlineno"></a>`InlineNo` |  | declared `notinline`; suppresses compiler macros |

### <a name="type-optimize_settings"></a>`optimize_settings`

```sml
type optimize_settings = {
  speed : int,
  safety : int,
  space : int,
  debug : int,
  compilationSpeed : int
}
```

Compiler optimization priorities (`0..3`) from `optimize` declarations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optimize_settings.speed"></a>`speed` | `int` |  |
| <a name="fld-optimize_settings.safety"></a>`safety` | `int` |  |
| <a name="fld-optimize_settings.space"></a>`space` | `int` |  |
| <a name="fld-optimize_settings.debug"></a>`debug` | `int` |  |
| <a name="fld-optimize_settings.compilationspeed"></a>`compilationSpeed` | `int` |  |

### <a name="type-exported_macro"></a>`exported_macro`

```sml
type exported_macro = {
  name : ClCore.sym_ref,
  core : ClCore.cl_lam
}
```

Compiled macro transformer entry exported for FASL and `ClIface`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exported_macro.name"></a>`name` | `ClCore.sym_ref` |  |
| <a name="fld-exported_macro.core"></a>`core` | `ClCore.cl_lam` |  |

### <a name="type-env"></a>`env`

```sml
type env
```

Mutable/persistent expander environment holding lexical/global bindings,
declarations, package registry, and expand-time [`ClInterp.vm`](../sig/CL_INTERP.md#type-vm) state.

### <a name="type-expand_result"></a>`expand_result`

```sml
type expand_result = {
  program : ClCore.program,
  macros : exported_macro list,
  env : env,
  maxStamp : int,
  maxLamId : int,
  warnings : string list
}
```

Result of expanding a sequence of top-level forms or source text.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expand_result.program"></a>`program` | `ClCore.program` |  |
| <a name="fld-expand_result.macros"></a>`macros` | `exported_macro list` |  |
| <a name="fld-expand_result.env"></a>`env` | `env` |  |
| <a name="fld-expand_result.maxstamp"></a>`maxStamp` | `int` |  |
| <a name="fld-expand_result.maxlamid"></a>`maxLamId` | `int` |  |
| <a name="fld-expand_result.warnings"></a>`warnings` | `string list` |  |

## Environment construction and queries

### <a name="val-initialenv"></a>`initialEnv`

```sml
val initialEnv : ClPackage.registry -> env
```

`initialEnv reg` creates an ANSI Common Lisp expander environment over
package registry `reg`.

### <a name="val-initialenvwithreader"></a>`initialEnvWithReader`

```sml
val initialEnvWithReader : ClReader.config -> env
```

`initialEnvWithReader cfg` creates an expander environment synchronized
with reader configuration `cfg` (including `#.` read-time evaluation).

### <a name="val-pkgregistry"></a>`pkgRegistry`

```sml
val pkgRegistry : env -> ClPackage.registry
```

`pkgRegistry e` returns the [`ClPackage.registry`](../sig/CL_PACKAGE.md#type-registry) associated with `e`.

### <a name="val-currentpackage"></a>`currentPackage`

```sml
val currentPackage : env -> ClPackage.package
```

`currentPackage e` returns the active compile-time package of `e`.

### <a name="val-setcurrentpackage"></a>`setCurrentPackage`

```sml
val setCurrentPackage : env * ClPackage.package -> env
```

`setCurrentPackage (e, pkg)` sets the active package of `e` (and its
attached reader config, if any).

### <a name="val-interpvm"></a>`interpVm`

```sml
val interpVm : env -> ClInterp.vm
```

`interpVm e` returns the compile-time [`ClInterp.vm`](../sig/CL_INTERP.md#type-vm) used by `e`.

### <a name="val-getmacroexpandhook"></a>`getMacroexpandHook`

```sml
val getMacroexpandHook : env -> ClInterp.value
```

`getMacroexpandHook e` returns the current `*macroexpand-hook*` function
value in `e`.

### <a name="val-setmacroexpandhook"></a>`setMacroexpandHook`

```sml
val setMacroexpandHook : env * ClInterp.value -> unit
```

`setMacroexpandHook (e, fnVal)` sets `*macroexpand-hook*` in `e`.

### <a name="val-isspecialvar"></a>`isSpecialVar`

```sml
val isSpecialVar : env * ClSym.sym -> bool
```

`isSpecialVar (e, sym)` returns `true` iff `sym` is currently special
(globally proclaimed or lexically declared) in `e`.

### <a name="val-inlinestatus"></a>`inlineStatus`

```sml
val inlineStatus : env * ClCore.fun_name -> inline_status
```

`inlineStatus (e, fnName)` returns the active `inline`/`notinline`
declaration for `fnName` in `e`.

### <a name="val-vartypedecl"></a>`varTypeDecl`

```sml
val varTypeDecl : env * ClSym.sym -> ClReader.spanned option
```

`varTypeDecl (e, sym)` returns the declared type specifier datum for
variable `sym` in `e`, if any.

### <a name="val-funftypedecl"></a>`funFtypeDecl`

```sml
val funFtypeDecl : env * ClCore.fun_name -> ClReader.spanned option
```

`funFtypeDecl (e, fnName)` returns the declared `ftype` specifier datum
for `fnName` in `e`, if any.

### <a name="val-isignored"></a>`isIgnored`

```sml
val isIgnored : env * ClSym.sym -> bool
```

`isIgnored (e, sym)` returns `true` iff `sym` is declared [`ignore`](../../../basis/sig/GENERAL.md#val-ignore) or
`ignorable` in `e`.

### <a name="val-isdynamicextent"></a>`isDynamicExtent`

```sml
val isDynamicExtent : env * ClSym.sym -> bool
```

`isDynamicExtent (e, sym)` returns `true` iff `sym` is declared
`dynamic-extent` in `e`.

### <a name="val-optimizesettings"></a>`optimizeSettings`

```sml
val optimizeSettings : env -> optimize_settings
```

`optimizeSettings e` returns the active `optimize` quality levels in `e`.

### <a name="val-customdeclarations"></a>`customDeclarations`

```sml
val customDeclarations : env -> string list
```

`customDeclarations e` returns all custom declaration identifiers
registered via `declaim`/`proclaim` `(declaration ...)` in `e`.

## EVAL-WHEN matrix and ANSI introspection

### <a name="val-evalwhentransition"></a>`evalWhenTransition`

```sml
val evalWhenTransition : processing_mode * eval_when_situations -> eval_when_action
```

`evalWhenTransition (mode, sits)` computes the CLHS section 3.2.3.1 action for
processing mode `mode` and situations `sits`.

### <a name="val-macrofunction"></a>`macroFunction`

```sml
val macroFunction : env * ClSym.sym -> ClInterp.value option
```

`macroFunction (e, sym)` returns the active macro expander function for
`sym` in `e` (`macrolet` shadowing `flet`/`labels`, else global `defmacro`).

### <a name="val-compilermacrofunction"></a>`compilerMacroFunction`

```sml
val compilerMacroFunction : env * ClCore.fun_name -> ClInterp.value option
```

`compilerMacroFunction (e, fnName)` returns the active compiler-macro
expander for `fnName` in `e` (`NONE` when lexically shadowed).

### <a name="val-macroexpand1"></a>`macroexpand1`

```sml
val macroexpand1 : env * ClReader.spanned -> ClReader.spanned * bool
```

`macroexpand1 (e, form)` performs one step of macro or symbol-macro
expansion in `e`, returning `(form', didExpand)`.

**Raises** [`ExpandError`](#exn-expanderror) if macro execution signals an error or fails.

### <a name="val-macroexpand"></a>`macroexpand`

```sml
val macroexpand : env * ClReader.spanned -> ClReader.spanned * bool
```

`macroexpand (e, form)` repeatedly expands `form` via [`macroexpand1`](#val-macroexpand1) until
no further macro or symbol-macro expansion applies.

**Raises** [`ExpandError`](#exn-expanderror) on infinite expansion or transformer errors.

### <a name="val-expandcompilermacro"></a>`expandCompilerMacro`

```sml
val expandCompilerMacro : env * ClReader.spanned -> ClReader.spanned * bool
```

`expandCompilerMacro (e, form)` invokes an applicable compiler macro if
present and not `notinline`, returning `(form', false)` when declined.

**Raises** [`ExpandError`](#exn-expanderror) if compiler-macro execution signals an error.

### <a name="val-expandbackquote"></a>`expandBackquote`

```sml
val expandBackquote : ClPackage.registry * ClReader.spanned -> ClReader.spanned
```

`expandBackquote (reg, form)` expands a backquoted datum (`quasiquote`,
`unquote`, `unquote-splicing`, `unquote-nsplicing`) into standard CL forms.

**Raises** [`ExpandError`](#exn-expanderror) on invalid backquote/unquote nesting or syntax.

### <a name="val-constantp"></a>`constantp`

```sml
val constantp : env * ClReader.spanned -> bool
```

`constantp (e, form)` returns `true` iff `form` is constant in `e`
(self-evaluating, `quote`, or constant variable).

### <a name="val-specialoperatorp"></a>`specialOperatorP`

```sml
val specialOperatorP : ClSym.sym -> bool
```

`specialOperatorP sym` returns `true` iff `sym` names one of the 25 ANSI
Common Lisp special operators.

## Expansion and compile-time evaluation

### <a name="val-expandtoplevel"></a>`expandTopLevel`

```sml
val expandTopLevel : env * processing_mode * ClReader.spanned list -> expand_result
```

`expandTopLevel (e, mode, forms)` expands top-level forms `forms` under
processing mode `mode`.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, macro, binding, or declaration errors.

### <a name="val-expand"></a>`expand`

```sml
val expand : env * ClReader.spanned list -> expand_result
```

`expand (e, forms)` expands top-level forms `forms` in [`EvalLoad`](#con-evalload) mode.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, macro, binding, or declaration errors.

### <a name="val-expandcompilefile"></a>`expandCompileFile`

```sml
val expandCompileFile : env * ClReader.spanned list -> expand_result
```

`expandCompileFile (e, forms)` expands top-level forms `forms` starting in
[`CompileFileNCT`](#con-compilefilenct) mode per CLHS section 3.2.3.1.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, macro, binding, or declaration errors.

### <a name="val-expandone"></a>`expandOne`

```sml
val expandOne : env * ClReader.spanned -> ClCore.cl_exp * env
```

`expandOne (e, form)` expands a single form `form` into a [`ClCore.cl_exp`](../sig/CL_CORE.md#type-cl_exp)
and updated environment `e'`.

**Raises** [`ExpandError`](#exn-expanderror) on syntax, macro, binding, or declaration errors.

### <a name="val-expandsource"></a>`expandSource`

```sml
val expandSource : env * string * string -> expand_result
```

`expandSource (e, file, src)` reads and expands UTF-8 Common Lisp source
`src` incrementally in [`EvalLoad`](#con-evalload) mode (handling `in-package`/`defpackage`).

**Raises** [`ClReader.ReadError`](../sig/CL_READER.md#exn-readerror) or [`ExpandError`](#exn-expanderror).

### <a name="val-expandcompilefilesource"></a>`expandCompileFileSource`

```sml
val expandCompileFileSource : env * string * string -> expand_result
```

`expandCompileFileSource (e, file, src)` reads and expands `src`
incrementally in [`CompileFileNCT`](#con-compilefilenct) mode per CLHS section 3.2.3.1.

**Raises** [`ClReader.ReadError`](../sig/CL_READER.md#exn-readerror) or [`ExpandError`](#exn-expanderror).

### <a name="val-expandstdlibsource"></a>`expandStdlibSource`

```sml
val expandStdlibSource : env * string * string -> expand_result
```

`expandStdlibSource (e, file, src)` reads and expands `src` incrementally in
[`CompileFileCTT`](#con-compilefilectt) mode.

Definitions and `(:compile-toplevel :load-toplevel)` blocks both execute at
expand time and emit into the runtime program.

**Raises** [`ClReader.ReadError`](../sig/CL_READER.md#exn-readerror) or [`ExpandError`](#exn-expanderror).

### <a name="val-evalsource"></a>`evalSource`

```sml
val evalSource : env * string * string -> ClInterp.value list * env
```

`evalSource (e, file, src)` reads, expands, and evaluates `src` in `e`'s
[`ClInterp.vm`](../sig/CL_INTERP.md#type-vm), returning the final form's values and updated [`env`](#type-env).

**Raises** [`ClReader.ReadError`](../sig/CL_READER.md#exn-readerror) or [`ExpandError`](#exn-expanderror).

## Runtime eval-bridge integration hooks

### <a name="val-setexternalmacrohook"></a>`setExternalMacroHook`

```sml
val setExternalMacroHook : (ClSym.sym -> ClInterp.value option) -> unit
```

`setExternalMacroHook fnOpt` installs a fallback global macro lookup
callback consulted after lexical and local `globalMacros` bindings.

### <a name="val-setexternalinlinehook"></a>`setExternalInlineHook`

```sml
val setExternalInlineHook : (ClCore.fun_name -> inline_status option) -> unit
```

`setExternalInlineHook fnOpt` installs a fallback global `inline`/`notinline`
lookup callback consulted after lexical and local `globalInlines` declarations.

### <a name="val-setexternalopaquestrhook"></a>`setExternalOpaqueStrHook`

```sml
val setExternalOpaqueStrHook : (ClSym.sym -> string option) -> unit
```

`setExternalOpaqueStrHook fnOpt` installs a callback extracting the string
payload of an opaque bridge marker symbol.

Used so docstrings and string designators remain recognized in syntax forms.

### <a name="val-setexternalopaquevalhook"></a>`setExternalOpaqueValHook`

```sml
val setExternalOpaqueValHook : (ClSym.sym -> ClInterp.value option) -> unit
```

`setExternalOpaqueValHook fnOpt` installs a callback converting an opaque
bridge marker symbol back into its underlying [`ClInterp.value`](../sig/CL_INTERP.md#type-value).

Consulted when passing macro arguments into Lisp macro functions.

### <a name="val-setglobalinlinekey"></a>`setGlobalInlineKey`

```sml
val setGlobalInlineKey : env * string * inline_status -> unit
```

`setGlobalInlineKey (e, fnKey, status)` updates the global `inline`/`notinline`
declaration table of `e` for canonical function key `fnKey`.

### <a name="val-setinlinestatus"></a>`setInlineStatus`

```sml
val setInlineStatus : env * ClCore.fun_name * bool -> unit
```

`setInlineStatus (e, fnName, isInline)` sets the global inline status of
`fnName` in `e` to [`InlineYes`](#con-inlineyes) when `isInline` is `true`, or [`InlineNo`](#con-inlineno)
when `isInline` is `false`.

### <a name="val-installlazymacro"></a>`installLazyMacro`

```sml
val installLazyMacro : env * ClSym.sym * (unit -> ClInterp.value) -> unit
```

`installLazyMacro (e, sym, thunk)` registers a lazy macro expander `thunk`
for `sym` in `e`.

Marks `sym` as a macro; `thunk ()` is forced at most once on first lookup
and its resulting [`ClInterp.value`](../sig/CL_INTERP.md#type-value) is cached.

### <a name="val-setbeforevmhook"></a>`setBeforeVmHook`

```sml
val setBeforeVmHook : env * (unit -> unit) -> unit
```

`setBeforeVmHook (e, hook)` installs `hook` on `e` to run before entering
the compile-time [`ClInterp`](../str/ClInterp.md) VM for arbitrary user evaluation.

### <a name="val-setexternalevalhooks"></a>`setExternalEvalHooks`

```sml
val setExternalEvalHooks : {
  evalExp : ClCore.cl_exp -> ClInterp.outcome,
  apply : ClInterp.value * ClInterp.value list -> ClInterp.outcome,
  getMacroexpandHook : unit -> ClInterp.value option,
  getFun : ClCore.fun_name -> ClInterp.value option,
  opaqueToSpanned : exn * ClSource.span -> ClReader.spanned option,
  resolveUninternedSym : int -> ClSym.sym option
} option -> unit
```

`setExternalEvalHooks hooksOpt` installs runtime eval, apply, and symbol
lookup callbacks for compile-time evaluation in a booted Lisp runtime.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setexternalevalhooks.evalexp"></a>`evalExp` | `ClCore.cl_exp -> ClInterp.outcome` |  |
| <a name="fld-setexternalevalhooks.apply"></a>`apply` | `ClInterp.value * ClInterp.value list -> ClInterp.outcome` |  |
| <a name="fld-setexternalevalhooks.getmacroexpandhook"></a>`getMacroexpandHook` | `unit -> ClInterp.value option` |  |
| <a name="fld-setexternalevalhooks.getfun"></a>`getFun` | `ClCore.fun_name -> ClInterp.value option` |  |
| <a name="fld-setexternalevalhooks.opaquetospanned"></a>`opaqueToSpanned` | `exn * ClSource.span -> ClReader.spanned option` |  |
| <a name="fld-setexternalevalhooks.resolveuninternedsym"></a>`resolveUninternedSym` | `int -> ClSym.sym option` |  |

### <a name="val-lookupuninternedsymbyid"></a>`lookupUninternedSymById`

```sml
val lookupUninternedSymById : env * int -> (int * ClSym.sym) option
```

`lookupUninternedSymById (e, symId)` returns `SOME (valId, sym)` if
uninterned symbol `symId` is registered in `e`.

`valId` is its interpreter symbol identifier.

### <a name="val-extractmacroenv"></a>`extractMacroEnv`

```sml
val extractMacroEnv : ClInterp.value -> env option
```

`extractMacroEnv v` extracts the lexical expander environment carried by an
opaque `&environment` value `v`, or `NONE` if `v` is not a macro environment.

### <a name="val-wrapmacroenv"></a>`wrapMacroEnv`

```sml
val wrapMacroEnv : env -> ClInterp.value
```

`wrapMacroEnv e` wraps expander environment `e` as an opaque `&environment`
[`ClInterp.value`](../sig/CL_INTERP.md#type-value).

### <a name="val-undefglobalmacro"></a>`undefGlobalMacro`

```sml
val undefGlobalMacro : env * ClSym.sym -> unit
```

`undefGlobalMacro (e, sym)` removes any compile-time global macro entry
for `sym` in `e`.

### <a name="val-syncreaderconfig"></a>`syncReaderConfig`

```sml
val syncReaderConfig : env * ClReader.config -> unit
```

`syncReaderConfig (e, cfg)` refreshes `e`'s attached reader configuration
and active package from `cfg`.

---

<sub>Generated by runedoc from lib/language/lisp/expand/cl\_expand\_sig.sml; do not edit.</sub>
