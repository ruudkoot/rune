# signature CL_CORE

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_CORE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/core/cl\_core\_sig.sml](../../../../../lib/language/lisp/core/cl_core_sig.sml) |

## Synopsis

```sml
signature CL_CORE
structure ClCore :> CL_CORE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClCore`](../str/ClCore.md) |  | [lib/language/lisp/core/cl\_core.sml](../../../../../lib/language/lisp/core/cl_core.sml) |

Direct-style core intermediate representation for rlisp
(docs/plans/language/lisp.md, D3, D4, and M6).

Defines source spans, symbol/function references, immutable constant datums
(including cyclic `#=`/`##` graphs), ANSI lambda-list specifications, the
direct-style [`cl_exp`](#type-cl_exp) AST (with zero CPS nodes), top-level programs,
primitive arity specifications, and AST traversal utilities.

## Contents

[Source spans and symbol/function names](#source-spans-and-symbolfunction-names) &middot;
[Constant datums](#constant-datums) &middot;
[Lambda lists and direct-style core expressions](#lambda-lists-and-direct-style-core-expressions) &middot;
[Lambda-spec helpers and primitive registry](#lambda-spec-helpers-and-primitive-registry) &middot;
[Pure AST traversal utilities](#pure-ast-traversal-utilities)

## Interface

<pre>
signature CL_CORE =
sig
  type <a href="#type-span">span</a> = {<a href="#fld-span.file">file</a> : string, <a href="#fld-span.line">line</a> : int, <a href="#fld-span.col">col</a> : int}
  val <a href="#val-nospan">noSpan</a> : span
  val <a href="#val-formatspan">formatSpan</a> : span -&gt; string
  type <a href="#type-sym_ref">sym_ref</a> = {<a href="#fld-sym_ref.pkg">pkg</a> : string option, <a href="#fld-sym_ref.name">name</a> : string}
  val <a href="#val-symrefeq">symRefEq</a> : sym_ref * sym_ref -&gt; bool
  val <a href="#val-symrefcompare">symRefCompare</a> : sym_ref * sym_ref -&gt; order
  val <a href="#val-symreftostring">symRefToString</a> : sym_ref -&gt; string
  datatype <a href="#type-fun_name">fun_name</a> =
      <a href="#con-funsym">FunSym</a> of sym_ref
    | <a href="#con-funsetf">FunSetf</a> of sym_ref
  val <a href="#val-funnameeq">funNameEq</a> : fun_name * fun_name -&gt; bool
  val <a href="#val-funnametostring">funNameToString</a> : fun_name -&gt; string
  datatype <a href="#type-tag_label">tag_label</a> =
      <a href="#con-tagsym">TagSym</a> of sym_ref
    | <a href="#con-tagint">TagInt</a> of IntInf.int
  datatype <a href="#type-graph_node">graph_node</a> =
      <a href="#con-gatom">GAtom</a> of const_datum
    | <a href="#con-gcons">GCons</a> of int * int
    | <a href="#con-gvec">GVec</a> of int vector
  and <a href="#type-const_datum">const_datum</a> =
      <a href="#con-cnil">CNil</a>
    | <a href="#con-ct">CT</a>
    | <a href="#con-cchar">CChar</a> of int
    | <a href="#con-cstr">CStr</a> of string
    | <a href="#con-csym">CSym</a> of sym_ref
    | <a href="#con-cfix">CFix</a> of IntInf.int
    | <a href="#con-crat">CRat</a> of IntInf.int * IntInf.int
    | <a href="#con-csfloat">CSFloat</a> of real
    | <a href="#con-cdfloat">CDFloat</a> of real
    | <a href="#con-ccomp">CComp</a> of const_datum * const_datum
    | <a href="#con-ccons">CCons</a> of const_datum * const_datum
    | <a href="#con-cvec">CVec</a> of const_datum vector
    | <a href="#con-cbitvec">CBitVec</a> of bool vector
    | <a href="#con-cpath">CPath</a> of string
    | <a href="#con-cgraph">CGraph</a> of {<a href="#fld-cgraph.root">root</a> : int, <a href="#fld-cgraph.nodes">nodes</a> : graph_node vector}
  datatype <a href="#type-cl_exp">cl_exp</a> =
      <a href="#con-lit">Lit</a> of const_datum
    | <a href="#con-lexref">LexRef</a> of int
    | <a href="#con-lexset">LexSet</a> of int * cl_exp
    | <a href="#con-specref">SpecRef</a> of sym_ref
    | <a href="#con-specset">SpecSet</a> of sym_ref * cl_exp
    | <a href="#con-specbind">SpecBind</a> of (sym_ref * cl_exp) list * cl_exp
    | <a href="#con-progv">Progv</a> of cl_exp * cl_exp * cl_exp
    | <a href="#con-funref">FunRef</a> of fun_name
    | <a href="#con-lam">Lam</a> of {
        <a href="#fld-lam.id">id</a> : int,
        <a href="#fld-lam.name">name</a> : fun_name option,
        <a href="#fld-lam.spec">spec</a> : {
          req : int list,
          opt : {var : int, init : cl_exp, suppliedP : int option} list,
          rest : int option,
          key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list,
          allowOtherKeys : bool,
          aux : {var : int, init : cl_exp} list
        },
        <a href="#fld-lam.body">body</a> : cl_exp,
        <a href="#fld-lam.span">span</a> : span
      }
    | <a href="#con-app">App</a> of cl_exp * cl_exp list * span
    | <a href="#con-mvcall">MVCall</a> of cl_exp * cl_exp list * span
    | <a href="#con-mvprog1">MVProg1</a> of cl_exp * cl_exp list
    | <a href="#con-values">Values</a> of cl_exp list
    | <a href="#con-if">If</a> of cl_exp * cl_exp * cl_exp
    | <a href="#con-progn">Progn</a> of cl_exp list
    | <a href="#con-let">Let</a> of (int * cl_exp) list * cl_exp
    | <a href="#con-labels">Labels</a> of (int * {
        id : int,
        name : fun_name option,
        spec : {
          req : int list,
          opt : {var : int, init : cl_exp, suppliedP : int option} list,
          rest : int option,
          key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list,
          allowOtherKeys : bool,
          aux : {var : int, init : cl_exp} list
        },
        body : cl_exp,
        span : span
      }) list * cl_exp
    | <a href="#con-block">Block</a> of {
        <a href="#fld-block.id">id</a> : int,
        <a href="#fld-block.name">name</a> : sym_ref,
        <a href="#fld-block.escapes">escapes</a> : bool,
        <a href="#fld-block.body">body</a> : cl_exp,
        <a href="#fld-block.span">span</a> : span
      }
    | <a href="#con-returnfrom">ReturnFrom</a> of {
        <a href="#fld-returnfrom.id">id</a> : int,
        <a href="#fld-returnfrom.value">value</a> : cl_exp,
        <a href="#fld-returnfrom.span">span</a> : span
      }
    | <a href="#con-tagbody">Tagbody</a> of {
        <a href="#fld-tagbody.id">id</a> : int,
        <a href="#fld-tagbody.escapes">escapes</a> : bool,
        <a href="#fld-tagbody.entry">entry</a> : cl_exp,
        <a href="#fld-tagbody.segments">segments</a> : (int * tag_label * cl_exp) list,
        <a href="#fld-tagbody.span">span</a> : span
      }
    | <a href="#con-go">Go</a> of {
        <a href="#fld-go.tagbodyid">tagbodyId</a> : int,
        <a href="#fld-go.segid">segId</a> : int,
        <a href="#fld-go.span">span</a> : span
      }
    | <a href="#con-catch">Catch</a> of cl_exp * cl_exp * span
    | <a href="#con-throw">Throw</a> of cl_exp * cl_exp * span
    | <a href="#con-unwindprotect">UnwindProtect</a> of cl_exp * cl_exp * span
    | <a href="#con-loadtimevalue">LoadTimeValue</a> of {
        <a href="#fld-loadtimevalue.id">id</a> : int,
        <a href="#fld-loadtimevalue.form">form</a> : cl_exp,
        <a href="#fld-loadtimevalue.readonly">readOnly</a> : bool,
        <a href="#fld-loadtimevalue.span">span</a> : span
      }
    | <a href="#con-primop">PrimOp</a> of string * cl_exp list * span
  type <a href="#type-opt_param">opt_param</a> = {
    <a href="#fld-opt_param.var">var</a> : int,
    <a href="#fld-opt_param.init">init</a> : cl_exp,
    <a href="#fld-opt_param.suppliedp">suppliedP</a> : int option
  }
  type <a href="#type-key_param">key_param</a> = {
    <a href="#fld-key_param.key">key</a> : sym_ref,
    <a href="#fld-key_param.var">var</a> : int,
    <a href="#fld-key_param.init">init</a> : cl_exp,
    <a href="#fld-key_param.suppliedp">suppliedP</a> : int option
  }
  type <a href="#type-aux_param">aux_param</a> = {
    <a href="#fld-aux_param.var">var</a> : int,
    <a href="#fld-aux_param.init">init</a> : cl_exp
  }
  type <a href="#type-lambda_spec">lambda_spec</a> = {
    <a href="#fld-lambda_spec.req">req</a> : int list,
    <a href="#fld-lambda_spec.opt">opt</a> : opt_param list,
    <a href="#fld-lambda_spec.rest">rest</a> : int option,
    <a href="#fld-lambda_spec.key">key</a> : key_param list,
    <a href="#fld-lambda_spec.allowotherkeys">allowOtherKeys</a> : bool,
    <a href="#fld-lambda_spec.aux">aux</a> : aux_param list
  }
  type <a href="#type-cl_lam">cl_lam</a> = {
    <a href="#fld-cl_lam.id">id</a> : int,
    <a href="#fld-cl_lam.name">name</a> : fun_name option,
    <a href="#fld-cl_lam.spec">spec</a> : lambda_spec,
    <a href="#fld-cl_lam.body">body</a> : cl_exp,
    <a href="#fld-cl_lam.span">span</a> : span
  }
  type <a href="#type-program">program</a> = {
    <a href="#fld-program.package">package</a> : string option,
    <a href="#fld-program.decls">decls</a> : sym_ref list,
    <a href="#fld-program.init">init</a> : cl_exp
  }
  val <a href="#val-simplelambdaspec">simpleLambdaSpec</a> : int list -&gt; lambda_spec
  val <a href="#val-lambdaminarity">lambdaMinArity</a> : lambda_spec -&gt; int
  val <a href="#val-lambdamaxarity">lambdaMaxArity</a> : lambda_spec -&gt; int option
  val <a href="#val-lambdaallstamps">lambdaAllStamps</a> : lambda_spec -&gt; int list
  val <a href="#val-multiplevalueslimit">multipleValuesLimit</a> : int
  datatype <a href="#type-prim_arity">prim_arity</a> =
      <a href="#con-primexact">PrimExact</a> of int
    | <a href="#con-primrange">PrimRange</a> of int * int
    | <a href="#con-primatleast">PrimAtLeast</a> of int
  val <a href="#val-primoparity">primOpArity</a> : string -&gt; prim_arity option
  val <a href="#val-primopaccepts">primOpAccepts</a> : string * int -&gt; bool
  val <a href="#val-ispureprimop">isPurePrimOp</a> : string -&gt; bool
  val <a href="#val-istotalprimop">isTotalPrimOp</a> : string -&gt; bool
  val <a href="#val-freevars">freeVars</a> : cl_exp -&gt; IntSet.set
  val <a href="#val-assignedvars">assignedVars</a> : cl_exp -&gt; IntSet.set
  val <a href="#val-maxstampexp">maxStampExp</a> : cl_exp -&gt; int
  val <a href="#val-maxstampprog">maxStampProg</a> : program -&gt; int
  val <a href="#val-maxlamidexp">maxLamIdExp</a> : cl_exp -&gt; int
  val <a href="#val-maxlamidprog">maxLamIdProg</a> : program -&gt; int
  val <a href="#val-mapchildren">mapChildren</a> : (cl_exp -&gt; cl_exp) -&gt; cl_exp -&gt; cl_exp
  val <a href="#val-collectloadtimevalues">collectLoadTimeValues</a> : cl_exp -&gt; (int * cl_exp * bool) list
end
</pre>

## Source spans and symbol/function names

### <a name="type-span"></a>`span`

```sml
type span = {file : string, line : int, col : int}
```

Lightweight source location attached to core forms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.file"></a>`file` | `string` |  |
| <a name="fld-span.line"></a>`line` | `int` |  |
| <a name="fld-span.col"></a>`col` | `int` |  |

### <a name="val-nospan"></a>`noSpan`

```sml
val noSpan : span
```

Empty synthetic source span.

### <a name="val-formatspan"></a>`formatSpan`

```sml
val formatSpan : span -> string
```

`formatSpan sp` formats `sp` as `"file:line:col"` or `"<unknown>"`.

### <a name="type-sym_ref"></a>`sym_ref`

```sml
type sym_ref = {pkg : string option, name : string}
```

Package-qualified or uninterned symbol reference.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sym_ref.pkg"></a>`pkg` | `string option` |  |
| <a name="fld-sym_ref.name"></a>`name` | `string` |  |

### <a name="val-symrefeq"></a>`symRefEq`

```sml
val symRefEq : sym_ref * sym_ref -> bool
```

`symRefEq (a, b)` returns `true` iff `a` and `b` have equal package and name.

### <a name="val-symrefcompare"></a>`symRefCompare`

```sml
val symRefCompare : sym_ref * sym_ref -> order
```

`symRefCompare (a, b)` orders two symbol references lexicographically.

### <a name="val-symreftostring"></a>`symRefToString`

```sml
val symRefToString : sym_ref -> string
```

`symRefToString r` formats `r` in human-readable form.

### <a name="type-fun_name"></a>`fun_name`

```sml
datatype fun_name =
    FunSym of sym_ref
  | FunSetf of sym_ref
```

Common Lisp function name: either a symbol or `(SETF symbol)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-funsym"></a>`FunSym` | `sym_ref` | named function symbol |
| <a name="con-funsetf"></a>`FunSetf` | `sym_ref` | `(setf sym)` writer function name |

### <a name="val-funnameeq"></a>`funNameEq`

```sml
val funNameEq : fun_name * fun_name -> bool
```

`funNameEq (a, b)` returns `true` iff `a` and `b` denote the same function name.

### <a name="val-funnametostring"></a>`funNameToString`

```sml
val funNameToString : fun_name -> string
```

`funNameToString f` formats `f` as `"pkg:name"` or `"(SETF pkg:name)"`.

### <a name="type-tag_label"></a>`tag_label`

```sml
datatype tag_label =
    TagSym of sym_ref
  | TagInt of IntInf.int
```

`TAGBODY` segment label: either a symbol or an integer tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tagsym"></a>`TagSym` | `sym_ref` | symbol tag |
| <a name="con-tagint"></a>`TagInt` | `IntInf.int` | integer tag |

## Constant datums

### <a name="type-graph_node"></a>`graph_node`

```sml
datatype graph_node =
    GAtom of const_datum
  | GCons of int * int
  | GVec of int vector
```

Node inside an explicit cyclic/shared constant datum graph.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gatom"></a>`GAtom` | `const_datum` | non-graph leaf datum |
| <a name="con-gcons"></a>`GCons` | `int * int` | cons cell referencing `(carNodeIdx, cdrNodeIdx)` |
| <a name="con-gvec"></a>`GVec` | `int vector` | vector referencing element node indices |

### <a name="type-const_datum"></a>`const_datum`

```sml
datatype const_datum =
    CNil
  | CT
  | CChar of int
  | CStr of string
  | CSym of sym_ref
  | CFix of IntInf.int
  | CRat of IntInf.int * IntInf.int
  | CSFloat of real
  | CDFloat of real
  | CComp of const_datum * const_datum
  | CCons of const_datum * const_datum
  | CVec of const_datum vector
  | CBitVec of bool vector
  | CPath of string
  | CGraph of {root : int, nodes : graph_node vector}
```

Immutable constant datum in [`Lit`](#con-lit).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cnil"></a>`CNil` |  | `CL:NIL` / empty list `()` |
| <a name="con-ct"></a>`CT` |  | `CL:T` |
| <a name="con-cchar"></a>`CChar` | `int` | Unicode scalar value |
| <a name="con-cstr"></a>`CStr` | `string` | UTF-8 string literal |
| <a name="con-csym"></a>`CSym` | `sym_ref` | symbol literal |
| <a name="con-cfix"></a>`CFix` | `IntInf.int` | exact fixnum or bignum |
| <a name="con-crat"></a>`CRat` | `IntInf.int * IntInf.int` | exact rational `num / den` |
| <a name="con-csfloat"></a>`CSFloat` | `real` | IEEE-754 binary32 single-float |
| <a name="con-cdfloat"></a>`CDFloat` | `real` | IEEE-754 binary64 double-float |
| <a name="con-ccomp"></a>`CComp` | `const_datum * const_datum` | complex `re + im*i` |
| <a name="con-ccons"></a>`CCons` | `const_datum * const_datum` | immutable cons cell |
| <a name="con-cvec"></a>`CVec` | `const_datum vector` | immutable simple vector |
| <a name="con-cbitvec"></a>`CBitVec` | `bool vector` | immutable simple bit-vector |
| <a name="con-cpath"></a>`CPath` | `string` | literal pathname namestring from \#P"..." |
| <a name="con-cgraph"></a>`CGraph` | `{root : int, nodes : graph_node vector}` | cyclic/shared datum graph |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cgraph.root"></a>`root` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cgraph.nodes"></a>`nodes` | `graph_node vector` |  |

## Lambda lists and direct-style core expressions

### <a name="type-cl_exp"></a>`cl_exp`

```sml
datatype cl_exp =
    Lit of const_datum
  | LexRef of int
  | LexSet of int * cl_exp
  | SpecRef of sym_ref
  | SpecSet of sym_ref * cl_exp
  | SpecBind of (sym_ref * cl_exp) list * cl_exp
  | Progv of cl_exp * cl_exp * cl_exp
  | FunRef of fun_name
  | Lam of {
      id : int,
      name : fun_name option,
      spec : {
        req : int list,
        opt : {var : int, init : cl_exp, suppliedP : int option} list,
        rest : int option,
        key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list,
        allowOtherKeys : bool,
        aux : {var : int, init : cl_exp} list
      },
      body : cl_exp,
      span : span
    }
  | App of cl_exp * cl_exp list * span
  | MVCall of cl_exp * cl_exp list * span
  | MVProg1 of cl_exp * cl_exp list
  | Values of cl_exp list
  | If of cl_exp * cl_exp * cl_exp
  | Progn of cl_exp list
  | Let of (int * cl_exp) list * cl_exp
  | Labels of (int * {
      id : int,
      name : fun_name option,
      spec : {
        req : int list,
        opt : {var : int, init : cl_exp, suppliedP : int option} list,
        rest : int option,
        key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list,
        allowOtherKeys : bool,
        aux : {var : int, init : cl_exp} list
      },
      body : cl_exp,
      span : span
    }) list * cl_exp
  | Block of {
      id : int,
      name : sym_ref,
      escapes : bool,
      body : cl_exp,
      span : span
    }
  | ReturnFrom of {
      id : int,
      value : cl_exp,
      span : span
    }
  | Tagbody of {
      id : int,
      escapes : bool,
      entry : cl_exp,
      segments : (int * tag_label * cl_exp) list,
      span : span
    }
  | Go of {
      tagbodyId : int,
      segId : int,
      span : span
    }
  | Catch of cl_exp * cl_exp * span
  | Throw of cl_exp * cl_exp * span
  | UnwindProtect of cl_exp * cl_exp * span
  | LoadTimeValue of {
      id : int,
      form : cl_exp,
      readOnly : bool,
      span : span
    }
  | PrimOp of string * cl_exp list * span
```

Direct-style Common Lisp core expression AST (no CPS nodes).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lit"></a>`Lit` | `const_datum` |  |
| <a name="con-lexref"></a>`LexRef` | `int` |  |
| <a name="con-lexset"></a>`LexSet` | `int * cl_exp` |  |
| <a name="con-specref"></a>`SpecRef` | `sym_ref` |  |
| <a name="con-specset"></a>`SpecSet` | `sym_ref * cl_exp` |  |
| <a name="con-specbind"></a>`SpecBind` | `(sym_ref * cl_exp) list * cl_exp` |  |
| <a name="con-progv"></a>`Progv` | `cl_exp * cl_exp * cl_exp` |  |
| <a name="con-funref"></a>`FunRef` | `fun_name` |  |
| <a name="con-lam"></a>`Lam` | `{ id : int, name : fun_name option, spec : { req : int list, opt : {var : int, init : cl_exp, suppliedP : int option} list, rest : int option, key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list, allowOtherKeys : bool, aux : {var : int, init : cl_exp} list }, body : cl_exp, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.name"></a>`name` | `fun_name option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.spec"></a>`spec` | `{ req : int list, opt : {var : int, init : cl_exp, suppliedP : int option} list, rest : int option, key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list, allowOtherKeys : bool, aux : {var : int, init : cl_exp} list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.body"></a>`body` | `cl_exp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.span"></a>`span` | `span` |  |
| <a name="con-app"></a>`App` | `cl_exp * cl_exp list * span` |  |
| <a name="con-mvcall"></a>`MVCall` | `cl_exp * cl_exp list * span` |  |
| <a name="con-mvprog1"></a>`MVProg1` | `cl_exp * cl_exp list` |  |
| <a name="con-values"></a>`Values` | `cl_exp list` |  |
| <a name="con-if"></a>`If` | `cl_exp * cl_exp * cl_exp` |  |
| <a name="con-progn"></a>`Progn` | `cl_exp list` |  |
| <a name="con-let"></a>`Let` | `(int * cl_exp) list * cl_exp` |  |
| <a name="con-labels"></a>`Labels` | `(int * { id : int, name : fun_name option, spec : { req : int list, opt : {var : int, init : cl_exp, suppliedP : int option} list, rest : int option, key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list, allowOtherKeys : bool, aux : {var : int, init : cl_exp} list }, body : cl_exp, span : span }) list * cl_exp` |  |
| <a name="con-block"></a>`Block` | `{ id : int, name : sym_ref, escapes : bool, body : cl_exp, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-block.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-block.name"></a>`name` | `sym_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-block.escapes"></a>`escapes` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-block.body"></a>`body` | `cl_exp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-block.span"></a>`span` | `span` |  |
| <a name="con-returnfrom"></a>`ReturnFrom` | `{ id : int, value : cl_exp, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-returnfrom.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-returnfrom.value"></a>`value` | `cl_exp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-returnfrom.span"></a>`span` | `span` |  |
| <a name="con-tagbody"></a>`Tagbody` | `{ id : int, escapes : bool, entry : cl_exp, segments : (int * tag_label * cl_exp) list, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagbody.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagbody.escapes"></a>`escapes` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagbody.entry"></a>`entry` | `cl_exp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagbody.segments"></a>`segments` | `(int * tag_label * cl_exp) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagbody.span"></a>`span` | `span` |  |
| <a name="con-go"></a>`Go` | `{ tagbodyId : int, segId : int, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-go.tagbodyid"></a>`tagbodyId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-go.segid"></a>`segId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-go.span"></a>`span` | `span` |  |
| <a name="con-catch"></a>`Catch` | `cl_exp * cl_exp * span` |  |
| <a name="con-throw"></a>`Throw` | `cl_exp * cl_exp * span` |  |
| <a name="con-unwindprotect"></a>`UnwindProtect` | `cl_exp * cl_exp * span` |  |
| <a name="con-loadtimevalue"></a>`LoadTimeValue` | `{ id : int, form : cl_exp, readOnly : bool, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-loadtimevalue.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-loadtimevalue.form"></a>`form` | `cl_exp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-loadtimevalue.readonly"></a>`readOnly` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-loadtimevalue.span"></a>`span` | `span` |  |
| <a name="con-primop"></a>`PrimOp` | `string * cl_exp list * span` |  |

### <a name="type-opt_param"></a>`opt_param`

```sml
type opt_param = {
  var : int,
  init : cl_exp,
  suppliedP : int option
}
```

Optional `&optional` parameter with default expression and optional `supplied-p` stamp.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opt_param.var"></a>`var` | `int` |  |
| <a name="fld-opt_param.init"></a>`init` | `cl_exp` |  |
| <a name="fld-opt_param.suppliedp"></a>`suppliedP` | `int option` |  |

### <a name="type-key_param"></a>`key_param`

```sml
type key_param = {
  key : sym_ref,
  var : int,
  init : cl_exp,
  suppliedP : int option
}
```

Keyword `&key` parameter with keyword symbol, variable stamp, default, and `supplied-p`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-key_param.key"></a>`key` | `sym_ref` |  |
| <a name="fld-key_param.var"></a>`var` | `int` |  |
| <a name="fld-key_param.init"></a>`init` | `cl_exp` |  |
| <a name="fld-key_param.suppliedp"></a>`suppliedP` | `int option` |  |

### <a name="type-aux_param"></a>`aux_param`

```sml
type aux_param = {
  var : int,
  init : cl_exp
}
```

Auxiliary `&aux` local binding with variable stamp and initializer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aux_param.var"></a>`var` | `int` |  |
| <a name="fld-aux_param.init"></a>`init` | `cl_exp` |  |

### <a name="type-lambda_spec"></a>`lambda_spec`

```sml
type lambda_spec = {
  req : int list,
  opt : opt_param list,
  rest : int option,
  key : key_param list,
  allowOtherKeys : bool,
  aux : aux_param list
}
```

Full ANSI Common Lisp ordinary lambda-list specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lambda_spec.req"></a>`req` | `int list` |  |
| <a name="fld-lambda_spec.opt"></a>`opt` | `opt_param list` |  |
| <a name="fld-lambda_spec.rest"></a>`rest` | `int option` |  |
| <a name="fld-lambda_spec.key"></a>`key` | `key_param list` |  |
| <a name="fld-lambda_spec.allowotherkeys"></a>`allowOtherKeys` | `bool` |  |
| <a name="fld-lambda_spec.aux"></a>`aux` | `aux_param list` |  |

### <a name="type-cl_lam"></a>`cl_lam`

```sml
type cl_lam = {
  id : int,
  name : fun_name option,
  spec : lambda_spec,
  body : cl_exp,
  span : span
}
```

Lambda abstraction descriptor shared by [`Lam`](#con-lam) and [`Labels`](#con-labels).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cl_lam.id"></a>`id` | `int` |  |
| <a name="fld-cl_lam.name"></a>`name` | `fun_name option` |  |
| <a name="fld-cl_lam.spec"></a>`spec` | `lambda_spec` |  |
| <a name="fld-cl_lam.body"></a>`body` | `cl_exp` |  |
| <a name="fld-cl_lam.span"></a>`span` | `span` |  |

### <a name="type-program"></a>`program`

```sml
type program = {
  package : string option,
  decls : sym_ref list,
  init : cl_exp
}
```

Top-level core program unit: default package, proclaimed symbols, and init form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-program.package"></a>`package` | `string option` |  |
| <a name="fld-program.decls"></a>`decls` | `sym_ref list` |  |
| <a name="fld-program.init"></a>`init` | `cl_exp` |  |

## Lambda-spec helpers and primitive registry

### <a name="val-simplelambdaspec"></a>`simpleLambdaSpec`

```sml
val simpleLambdaSpec : int list -> lambda_spec
```

`simpleLambdaSpec req` constructs a fixed-arity [`lambda_spec`](#type-lambda_spec) with required parameters `req`.

### <a name="val-lambdaminarity"></a>`lambdaMinArity`

```sml
val lambdaMinArity : lambda_spec -> int
```

`lambdaMinArity spec` returns the minimum number of arguments required by `spec`.

### <a name="val-lambdamaxarity"></a>`lambdaMaxArity`

```sml
val lambdaMaxArity : lambda_spec -> int option
```

`lambdaMaxArity spec` returns `SOME n` if `spec` accepts at most `n` arguments, else `NONE`.

### <a name="val-lambdaallstamps"></a>`lambdaAllStamps`

```sml
val lambdaAllStamps : lambda_spec -> int list
```

`lambdaAllStamps spec` returns all parameter and `supplied-p`/`&aux` stamps bound by `spec`.

### <a name="val-multiplevalueslimit"></a>`multipleValuesLimit`

```sml
val multipleValuesLimit : int
```

Maximum number of values supported in a single [`Values`](#con-values) node.

### <a name="type-prim_arity"></a>`prim_arity`

```sml
datatype prim_arity =
    PrimExact of int
  | PrimRange of int * int
  | PrimAtLeast of int
```

Admissible argument count for a [`PrimOp`](#con-primop).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-primexact"></a>`PrimExact` | `int` |  |
| <a name="con-primrange"></a>`PrimRange` | `int * int` |  |
| <a name="con-primatleast"></a>`PrimAtLeast` | `int` |  |

### <a name="val-primoparity"></a>`primOpArity`

```sml
val primOpArity : string -> prim_arity option
```

`primOpArity name` returns `SOME spec` for a known primitive `name`, else `NONE`.

### <a name="val-primopaccepts"></a>`primOpAccepts`

```sml
val primOpAccepts : string * int -> bool
```

`primOpAccepts (name, argc)` returns `true` iff `name` is a known primitive accepting `argc` arguments.

### <a name="val-ispureprimop"></a>`isPurePrimOp`

```sml
val isPurePrimOp : string -> bool
```

`isPurePrimOp name` returns `true` iff `name` neither mutates state nor performs non-local control nor I/O.

### <a name="val-istotalprimop"></a>`isTotalPrimOp`

```sml
val isTotalPrimOp : string -> bool
```

`isTotalPrimOp name` returns `true` iff `name` is pure and never signals an error on valid core inputs.

## Pure AST traversal utilities

### <a name="val-freevars"></a>`freeVars`

```sml
val freeVars : cl_exp -> IntSet.set
```

`freeVars e` returns the set of free lexical variable stamps in `e`.

### <a name="val-assignedvars"></a>`assignedVars`

```sml
val assignedVars : cl_exp -> IntSet.set
```

`assignedVars e` returns the set of lexical variable stamps assigned by [`LexSet`](#con-lexset) in `e`.

### <a name="val-maxstampexp"></a>`maxStampExp`

```sml
val maxStampExp : cl_exp -> int
```

`maxStampExp e` returns the maximum lexical variable stamp appearing in `e`, or `0` if none.

### <a name="val-maxstampprog"></a>`maxStampProg`

```sml
val maxStampProg : program -> int
```

`maxStampProg p` returns the maximum lexical variable stamp appearing in `p`, or `0` if none.

### <a name="val-maxlamidexp"></a>`maxLamIdExp`

```sml
val maxLamIdExp : cl_exp -> int
```

`maxLamIdExp e` returns the maximum [`Lam`](#con-lam)/[`Labels`](#con-labels) identifier appearing in `e`, or `0` if none.

### <a name="val-maxlamidprog"></a>`maxLamIdProg`

```sml
val maxLamIdProg : program -> int
```

`maxLamIdProg p` returns the maximum [`Lam`](#con-lam)/[`Labels`](#con-labels) identifier appearing in `p`, or `0` if none.

### <a name="val-mapchildren"></a>`mapChildren`

```sml
val mapChildren : (cl_exp -> cl_exp) -> cl_exp -> cl_exp
```

`mapChildren f e` applies `f` to every immediate child expression of `e`.

### <a name="val-collectloadtimevalues"></a>`collectLoadTimeValues`

```sml
val collectLoadTimeValues : cl_exp -> (int * cl_exp * bool) list
```

`collectLoadTimeValues e` collects all `(id, form, readOnly)` entries in `e` in pre-order.

---

<sub>Generated by runedoc from lib/language/lisp/core/cl\_core\_sig.sml; do not edit.</sub>
