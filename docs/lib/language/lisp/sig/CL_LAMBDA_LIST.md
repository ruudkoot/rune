# signature CL_LAMBDA_LIST

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_LAMBDA_LIST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/expand/cl\_lambda\_list\_sig.sml](../../../../../lib/language/lisp/expand/cl_lambda_list_sig.sml) |

## Synopsis

```sml
signature CL_LAMBDA_LIST
structure ClLambdaList :> CL_LAMBDA_LIST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClLambdaList`](../str/ClLambdaList.md) | Parser and destructuring compiler for all 10 ANSI Common Lisp section 3.4 lambda-list kinds. | [lib/language/lisp/expand/cl\_lambda\_list.sml](../../../../../lib/language/lisp/expand/cl_lambda_list.sml) |

Parser and destructuring compiler for all 10 ANSI Common Lisp section 3.4
lambda-list kinds (docs/plans/language/lisp.md, M5).

Covers Ordinary, GenericFunction, Specialized, Macro, Destructuring, BOA,
DEFSETF, DEFTYPE (with `*` default for omitted `&optional`/`&key` init-forms
per CLHS section 3.4.8), DEFINE-MODIFY-MACRO, and DEFINE-METHOD-COMBINATION.

## Contents

[Lambda-list kinds and parsed AST](#lambda-list-kinds-and-parsed-ast) &middot;
[Parsing and inspection](#parsing-and-inspection) &middot;
[Destructuring compiler](#destructuring-compiler)

## Interface

<pre>
signature CL_LAMBDA_LIST =
sig
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-ordinary">Ordinary</a>
    | <a href="#con-genericfunction">GenericFunction</a>
    | <a href="#con-specialized">Specialized</a>
    | <a href="#con-macro">Macro</a>
    | <a href="#con-destructuring">Destructuring</a>
    | <a href="#con-boa">Boa</a>
    | <a href="#con-defsetf">Defsetf</a>
    | <a href="#con-deftype">Deftype</a>
    | <a href="#con-definemodifymacro">DefineModifyMacro</a>
    | <a href="#con-definemethodcombination">DefineMethodCombination</a>
  exception <a href="#exn-lambdalisterror">LambdaListError</a> of ClSource.span * string
  datatype <a href="#type-pattern">pattern</a> =
      <a href="#con-patvar">PatVar</a> of ClSym.sym * ClSource.span
    | <a href="#con-pattree">PatTree</a> of parsed
  and <a href="#type-parsed">parsed</a> = <a href="#con-parsed">Parsed</a> of {
    <a href="#fld-parsed.kind">kind</a> : kind,
    <a href="#fld-parsed.whole">whole</a> : (pattern * ClSource.span) option,
    <a href="#fld-parsed.env">env</a> : (ClSym.sym * ClSource.span) option,
    <a href="#fld-parsed.req">req</a> : {pat : pattern, specializer : ClReader.spanned option, span : ClSource.span} list,
    <a href="#fld-parsed.opt">opt</a> : {pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list,
    <a href="#fld-parsed.rest">rest</a> : (pattern * bool * ClSource.span) option,
    <a href="#fld-parsed.dottedrest">dottedRest</a> : bool,
    <a href="#fld-parsed.key">key</a> : {key : ClSym.sym, pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list,
    <a href="#fld-parsed.haskey">hasKey</a> : bool,
    <a href="#fld-parsed.allowotherkeys">allowOtherKeys</a> : bool,
    <a href="#fld-parsed.aux">aux</a> : {var : ClSym.sym, init : ClReader.spanned option, span : ClSource.span} list,
    <a href="#fld-parsed.span">span</a> : ClSource.span
  }
  type <a href="#type-req_param">req_param</a> = {
    <a href="#fld-req_param.pat">pat</a> : pattern,
    <a href="#fld-req_param.specializer">specializer</a> : ClReader.spanned option,
    <a href="#fld-req_param.span">span</a> : ClSource.span
  }
  type <a href="#type-opt_param">opt_param</a> = {
    <a href="#fld-opt_param.pat">pat</a> : pattern,
    <a href="#fld-opt_param.init">init</a> : ClReader.spanned option,
    <a href="#fld-opt_param.suppliedp">suppliedP</a> : (ClSym.sym * ClSource.span) option,
    <a href="#fld-opt_param.span">span</a> : ClSource.span
  }
  type <a href="#type-key_param">key_param</a> = {
    <a href="#fld-key_param.key">key</a> : ClSym.sym,
    <a href="#fld-key_param.pat">pat</a> : pattern,
    <a href="#fld-key_param.init">init</a> : ClReader.spanned option,
    <a href="#fld-key_param.suppliedp">suppliedP</a> : (ClSym.sym * ClSource.span) option,
    <a href="#fld-key_param.span">span</a> : ClSource.span
  }
  type <a href="#type-aux_param">aux_param</a> = {
    <a href="#fld-aux_param.var">var</a> : ClSym.sym,
    <a href="#fld-aux_param.init">init</a> : ClReader.spanned option,
    <a href="#fld-aux_param.span">span</a> : ClSource.span
  }
  val <a href="#val-kindname">kindName</a> : kind -&gt; string
  val <a href="#val-islambdalistkeyword">isLambdaListKeyword</a> : ClSym.sym -&gt; bool
  val <a href="#val-parse">parse</a> : kind * ClPackage.registry * ClReader.spanned -&gt; parsed
  val <a href="#val-boundvars">boundVars</a> : parsed -&gt; (ClSym.sym * ClSource.span) list
  val <a href="#val-effectiveoptinit">effectiveOptInit</a> : ClPackage.registry * parsed * opt_param -&gt; ClReader.spanned
  val <a href="#val-effectivekeyinit">effectiveKeyInit</a> : ClPackage.registry * parsed * key_param -&gt; ClReader.spanned
  type 'env <a href="#type-compile_hooks">compile_hooks</a> = {
    <a href="#fld-compile_hooks.pkgreg">pkgReg</a> : ClPackage.registry,
    <a href="#fld-compile_hooks.freshstamp">freshStamp</a> : unit -&gt; int,
    <a href="#fld-compile_hooks.compileinit">compileInit</a> : 'env * ClReader.spanned -&gt; ClCore.cl_exp,
    <a href="#fld-compile_hooks.bindsym">bindSym</a> : 'env * ClSym.sym * int * ClSource.span -&gt; 'env * bool,
    <a href="#fld-compile_hooks.symref">symRef</a> : ClSym.sym -&gt; ClCore.sym_ref,
    <a href="#fld-compile_hooks.span">span</a> : ClSource.span
  }
  val <a href="#val-compiledestructure">compileDestructure</a> :
    'env compile_hooks *
    parsed *
    {<a href="#fld-compiledestructure.wholeexp">wholeExp</a> : ClCore.cl_exp, <a href="#fld-compiledestructure.argsexp">argsExp</a> : ClCore.cl_exp, <a href="#fld-compiledestructure.envexp">envExp</a> : ClCore.cl_exp option} *
    ('env -&gt; ClCore.cl_exp) *
    'env -&gt;
    ClCore.cl_exp
end
</pre>

## Lambda-list kinds and parsed AST

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    Ordinary
  | GenericFunction
  | Specialized
  | Macro
  | Destructuring
  | Boa
  | Defsetf
  | Deftype
  | DefineModifyMacro
  | DefineMethodCombination
```

Classification of the 10 ANSI Common Lisp section 3.4 lambda-list forms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ordinary"></a>`Ordinary` |  | CLHS section 3.4.1 ordinary function lambda list |
| <a name="con-genericfunction"></a>`GenericFunction` |  | CLHS section 3.4.2 generic function lambda list |
| <a name="con-specialized"></a>`Specialized` |  | CLHS section 3.4.3 `defmethod` specialized lambda list |
| <a name="con-macro"></a>`Macro` |  | CLHS section 3.4.4 `defmacro`/`macrolet`/`define-compiler-macro` |
| <a name="con-destructuring"></a>`Destructuring` |  | CLHS section 3.4.5 `destructuring-bind` lambda list |
| <a name="con-boa"></a>`Boa` |  | CLHS section 3.4.6 `defstruct` BOA constructor lambda list |
| <a name="con-defsetf"></a>`Defsetf` |  | CLHS section 3.4.7 `defsetf` long-form lambda list |
| <a name="con-deftype"></a>`Deftype` |  | CLHS section 3.4.8 `deftype` lambda list with `*` defaults |
| <a name="con-definemodifymacro"></a>`DefineModifyMacro` |  | CLHS section 3.4.9 `define-modify-macro` lambda list |
| <a name="con-definemethodcombination"></a>`DefineMethodCombination` |  | CLHS section 3.4.10 `define-method-combination` lambda list |

### <a name="exn-lambdalisterror"></a>`LambdaListError`

```sml
exception LambdaListError of ClSource.span * string
```

Raised when a lambda list violates section 3.4 syntax, ordering, or binder rules.

### <a name="type-pattern"></a>`pattern`

```sml
datatype pattern =
    PatVar of ClSym.sym * ClSource.span
  | PatTree of parsed
```

Parameter target pattern: either a variable symbol or nested destructuring.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-patvar"></a>`PatVar` | `ClSym.sym * ClSource.span` | simple parameter variable |
| <a name="con-pattree"></a>`PatTree` | `parsed` | nested destructuring lambda list |

### <a name="type-parsed"></a>`parsed`

```sml
datatype parsed = Parsed of {
  kind : kind,
  whole : (pattern * ClSource.span) option,
  env : (ClSym.sym * ClSource.span) option,
  req : {pat : pattern, specializer : ClReader.spanned option, span : ClSource.span} list,
  opt : {pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list,
  rest : (pattern * bool * ClSource.span) option,
  dottedRest : bool,
  key : {key : ClSym.sym, pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list,
  hasKey : bool,
  allowOtherKeys : bool,
  aux : {var : ClSym.sym, init : ClReader.spanned option, span : ClSource.span} list,
  span : ClSource.span
}
```

Parsed lambda list preserving section structure, defaults, and spans.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-parsed"></a>`Parsed` | `{ kind : kind, whole : (pattern * ClSource.span) option, env : (ClSym.sym * ClSource.span) option, req : {pat : pattern, specializer : ClReader.spanned option, span : ClSource.span} list, opt : {pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list, rest : (pattern * bool * ClSource.span) option, dottedRest : bool, key : {key : ClSym.sym, pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list, hasKey : bool, allowOtherKeys : bool, aux : {var : ClSym.sym, init : ClReader.spanned option, span : ClSource.span} list, span : ClSource.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.kind"></a>`kind` | `kind` | lambda-list kind |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.whole"></a>`whole` | `(pattern * ClSource.span) option` | `&whole` pattern or variable |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.env"></a>`env` | `(ClSym.sym * ClSource.span) option` | `&environment` variable |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.req"></a>`req` | `{pat : pattern, specializer : ClReader.spanned option, span : ClSource.span} list` | required parameters |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.opt"></a>`opt` | `{pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list` | `&optional` parameters |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.rest"></a>`rest` | `(pattern * bool * ClSource.span) option` | `&rest` (`false`) or `&body` (`true`) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.dottedrest"></a>`dottedRest` | `bool` | `true` when rest came from `. var` |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.key"></a>`key` | `{key : ClSym.sym, pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list` | `&key` parameters |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.haskey"></a>`hasKey` | `bool` | `true` when `&key` appeared |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.allowotherkeys"></a>`allowOtherKeys` | `bool` | `true` when `&allow-other-keys` appeared |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.aux"></a>`aux` | `{var : ClSym.sym, init : ClReader.spanned option, span : ClSource.span} list` | `&aux` local bindings |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parsed.span"></a>`span` | `ClSource.span` | whole lambda-list span |

### <a name="type-req_param"></a>`req_param`

```sml
type req_param = {
  pat : pattern,
  specializer : ClReader.spanned option,
  span : ClSource.span
}
```

Required parameter descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-req_param.pat"></a>`pat` | `pattern` |  |
| <a name="fld-req_param.specializer"></a>`specializer` | `ClReader.spanned option` |  |
| <a name="fld-req_param.span"></a>`span` | `ClSource.span` |  |

### <a name="type-opt_param"></a>`opt_param`

```sml
type opt_param = {
  pat : pattern,
  init : ClReader.spanned option,
  suppliedP : (ClSym.sym * ClSource.span) option,
  span : ClSource.span
}
```

Optional `&optional` parameter descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opt_param.pat"></a>`pat` | `pattern` |  |
| <a name="fld-opt_param.init"></a>`init` | `ClReader.spanned option` |  |
| <a name="fld-opt_param.suppliedp"></a>`suppliedP` | `(ClSym.sym * ClSource.span) option` |  |
| <a name="fld-opt_param.span"></a>`span` | `ClSource.span` |  |

### <a name="type-key_param"></a>`key_param`

```sml
type key_param = {
  key : ClSym.sym,
  pat : pattern,
  init : ClReader.spanned option,
  suppliedP : (ClSym.sym * ClSource.span) option,
  span : ClSource.span
}
```

Keyword `&key` parameter descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-key_param.key"></a>`key` | `ClSym.sym` |  |
| <a name="fld-key_param.pat"></a>`pat` | `pattern` |  |
| <a name="fld-key_param.init"></a>`init` | `ClReader.spanned option` |  |
| <a name="fld-key_param.suppliedp"></a>`suppliedP` | `(ClSym.sym * ClSource.span) option` |  |
| <a name="fld-key_param.span"></a>`span` | `ClSource.span` |  |

### <a name="type-aux_param"></a>`aux_param`

```sml
type aux_param = {
  var : ClSym.sym,
  init : ClReader.spanned option,
  span : ClSource.span
}
```

Auxiliary `&aux` parameter descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aux_param.var"></a>`var` | `ClSym.sym` |  |
| <a name="fld-aux_param.init"></a>`init` | `ClReader.spanned option` |  |
| <a name="fld-aux_param.span"></a>`span` | `ClSource.span` |  |

## Parsing and inspection

### <a name="val-kindname"></a>`kindName`

```sml
val kindName : kind -> string
```

`kindName k` returns the human-readable ANSI name of lambda-list kind `k`.

### <a name="val-islambdalistkeyword"></a>`isLambdaListKeyword`

```sml
val isLambdaListKeyword : ClSym.sym -> bool
```

`isLambdaListKeyword sym` returns `true` iff `sym` is one of the 8 ANSI
`lambda-list-keywords`.

### <a name="val-parse"></a>`parse`

```sml
val parse : kind * ClPackage.registry * ClReader.spanned -> parsed
```

`parse (k, reg, form)` parses `form` as a lambda list of kind `k` in `reg`.

**Raises** [`LambdaListError`](#exn-lambdalisterror) on invalid syntax, ordering, or duplicate binders.

### <a name="val-boundvars"></a>`boundVars`

```sml
val boundVars : parsed -> (ClSym.sym * ClSource.span) list
```

`boundVars p` returns all parameter and `supplied-p`/`&aux` variables bound by `p`
in binding order.

### <a name="val-effectiveoptinit"></a>`effectiveOptInit`

```sml
val effectiveOptInit : ClPackage.registry * parsed * opt_param -> ClReader.spanned
```

`effectiveOptInit (reg, p, opt)` returns the default init-form of `opt`
(`'*` for omitted [`Deftype`](#con-deftype) parameters, `NIL` otherwise).

### <a name="val-effectivekeyinit"></a>`effectiveKeyInit`

```sml
val effectiveKeyInit : ClPackage.registry * parsed * key_param -> ClReader.spanned
```

`effectiveKeyInit (reg, p, kp)` returns the default init-form of `kp`
(`'*` for omitted [`Deftype`](#con-deftype) parameters, `NIL` otherwise).

## Destructuring compiler

### <a name="type-compile_hooks"></a>`compile_hooks`

```sml
type 'env compile_hooks = {
  pkgReg : ClPackage.registry,
  freshStamp : unit -> int,
  compileInit : 'env * ClReader.spanned -> ClCore.cl_exp,
  bindSym : 'env * ClSym.sym * int * ClSource.span -> 'env * bool,
  symRef : ClSym.sym -> ClCore.sym_ref,
  span : ClSource.span
}
```

Callbacks supplied by the expander to compile init-forms and bind lexical
or special variables during destructuring compilation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compile_hooks.pkgreg"></a>`pkgReg` | `ClPackage.registry` |  |
| <a name="fld-compile_hooks.freshstamp"></a>`freshStamp` | `unit -> int` |  |
| <a name="fld-compile_hooks.compileinit"></a>`compileInit` | `'env * ClReader.spanned -> ClCore.cl_exp` |  |
| <a name="fld-compile_hooks.bindsym"></a>`bindSym` | `'env * ClSym.sym * int * ClSource.span -> 'env * bool` |  |
| <a name="fld-compile_hooks.symref"></a>`symRef` | `ClSym.sym -> ClCore.sym_ref` |  |
| <a name="fld-compile_hooks.span"></a>`span` | `ClSource.span` |  |

### <a name="val-compiledestructure"></a>`compileDestructure`

```sml
val compileDestructure :
  'env compile_hooks *
  parsed *
  {wholeExp : ClCore.cl_exp, argsExp : ClCore.cl_exp, envExp : ClCore.cl_exp option} *
  ('env -> ClCore.cl_exp) *
  'env ->
  ClCore.cl_exp
```

`compileDestructure (hooks, p, inputs, bodyFn, env)` compiles `p` into a
[`ClCore.cl_exp`](../sig/CL_CORE.md#type-cl_exp) binding parameters from `inputs` and continuing with `bodyFn`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiledestructure.wholeexp"></a>`wholeExp` | `ClCore.cl_exp` |  |
| <a name="fld-compiledestructure.argsexp"></a>`argsExp` | `ClCore.cl_exp` |  |
| <a name="fld-compiledestructure.envexp"></a>`envExp` | `ClCore.cl_exp option` |  |

---

<sub>Generated by runedoc from lib/language/lisp/expand/cl\_lambda\_list\_sig.sml; do not edit.</sub>
