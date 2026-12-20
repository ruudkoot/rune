# signature PL_CHR

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_CHR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/expand/chr\_sig.sml](../../../../../lib/language/prolog/expand/chr_sig.sml) |

## Synopsis

```sml
signature PL_CHR
structure PlChr :> PL_CHR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlChr`](../str/PlChr.md) |  | [lib/language/prolog/expand/chr.sml](../../../../../lib/language/prolog/expand/chr.sml) |

Constraint Handling Rules (CHR) refined operational semantics (`omega_r`)
source-to-source compiler (Duck et al. 2004; Schrijvers &amp; Demoen 2004).

Compiles `:- chr_constraint/1`, `:- chr_type/1`, `:- chr_option/2`, and
simplification (`<=>`), propagation (`==>`), and simpagation (`\`) rules
into pure Prolog clauses targeting the CHR runtime store, propagation
history, and attributed-variable wakeup primitives.

## Interface

<pre>
signature PL_CHR =
sig
  exception <a href="#exn-chrerror">ChrError</a> of {<a href="#fld-chrerror.span">span</a> : PlSource.span, <a href="#fld-chrerror.kind">kind</a> : string, <a href="#fld-chrerror.message">message</a> : string}
  datatype <a href="#type-rule_kind">rule_kind</a> =
      <a href="#con-simplification">Simplification</a>
    | <a href="#con-propagation">Propagation</a>
    | <a href="#con-simpagation">Simpagation</a>
  type <a href="#type-constraint_decl">constraint_decl</a> = {
    <a href="#fld-constraint_decl.name">name</a> : string,
    <a href="#fld-constraint_decl.arity">arity</a> : int,
    <a href="#fld-constraint_decl.argspecs">argSpecs</a> : PlAst.term list option,
    <a href="#fld-constraint_decl.span">span</a> : PlSource.span
  }
  type <a href="#type-rule_head">rule_head</a> = {
    <a href="#fld-rule_head.name">name</a> : string,
    <a href="#fld-rule_head.arity">arity</a> : int,
    <a href="#fld-rule_head.args">args</a> : PlAst.term list,
    <a href="#fld-rule_head.kept">kept</a> : bool,
    <a href="#fld-rule_head.passive">passive</a> : bool,
    <a href="#fld-rule_head.headid">headId</a> : string option,
    <a href="#fld-rule_head.span">span</a> : PlSource.span
  }
  type <a href="#type-chr_rule">chr_rule</a> = {
    <a href="#fld-chr_rule.id">id</a> : int,
    <a href="#fld-chr_rule.rulename">ruleName</a> : string option,
    <a href="#fld-chr_rule.kind">kind</a> : rule_kind,
    <a href="#fld-chr_rule.heads">heads</a> : rule_head list,
    <a href="#fld-chr_rule.guard">guard</a> : PlAst.term option,
    <a href="#fld-chr_rule.body">body</a> : PlAst.term,
    <a href="#fld-chr_rule.pragmas">pragmas</a> : PlAst.term list,
    <a href="#fld-chr_rule.span">span</a> : PlSource.span
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.optimize">optimize</a> : bool,
    <a href="#fld-options.latestorage">lateStorage</a> : bool,
    <a href="#fld-options.checkguardbindings">checkGuardBindings</a> : bool,
    <a href="#fld-options.debug">debug</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.items">items</a> : PlAst.program_item list,
    <a href="#fld-result.constraints">constraints</a> : constraint_decl list,
    <a href="#fld-result.rules">rules</a> : chr_rule list,
    <a href="#fld-result.types">types</a> : PlAst.term list,
    <a href="#fld-result.options">options</a> : options
  }
  val <a href="#val-ischrrule">isChrRule</a> : PlAst.term -&gt; bool
  val <a href="#val-ischrdirective">isChrDirective</a> : PlAst.term -&gt; bool
  val <a href="#val-compileitems">compileItems</a> : PlAst.program_item list -&gt; result
  val <a href="#val-compileitemswith">compileItemsWith</a> : options * PlAst.program_item list -&gt; result
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : PlSource.span, <a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
end
</pre>

### <a name="exn-chrerror"></a>`ChrError`

```sml
exception ChrError of {span : PlSource.span, kind : string, message : string}
```

Raised when a CHR directive, option, pragma, or rule is malformed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chrerror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-chrerror.kind"></a>`kind` | `string` |  |
| <a name="fld-chrerror.message"></a>`message` | `string` |  |

### <a name="type-rule_kind"></a>`rule_kind`

```sml
datatype rule_kind =
    Simplification
  | Propagation
  | Simpagation
```

Classification of a CHR rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplification"></a>`Simplification` |  | `H1, ..., Hk <=> [Guard \|] Body` |
| <a name="con-propagation"></a>`Propagation` |  | `H1, ..., Hk ==> [Guard \|] Body` |
| <a name="con-simpagation"></a>`Simpagation` |  | `K1, ..., Km \ R1, ..., Rn <=> [Guard \|] Body` |

### <a name="type-constraint_decl"></a>`constraint_decl`

```sml
type constraint_decl = {
  name : string,
  arity : int,
  argSpecs : PlAst.term list option,
  span : PlSource.span
}
```

A declared CHR constraint from `:- chr_constraint/1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constraint_decl.name"></a>`name` | `string` |  |
| <a name="fld-constraint_decl.arity"></a>`arity` | `int` |  |
| <a name="fld-constraint_decl.argspecs"></a>`argSpecs` | `PlAst.term list option` |  |
| <a name="fld-constraint_decl.span"></a>`span` | `PlSource.span` |  |

### <a name="type-rule_head"></a>`rule_head`

```sml
type rule_head = {
  name : string,
  arity : int,
  args : PlAst.term list,
  kept : bool,
  passive : bool,
  headId : string option,
  span : PlSource.span
}
```

A single head constraint occurrence inside a parsed CHR rule.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule_head.name"></a>`name` | `string` |  |
| <a name="fld-rule_head.arity"></a>`arity` | `int` |  |
| <a name="fld-rule_head.args"></a>`args` | `PlAst.term list` |  |
| <a name="fld-rule_head.kept"></a>`kept` | `bool` |  |
| <a name="fld-rule_head.passive"></a>`passive` | `bool` |  |
| <a name="fld-rule_head.headid"></a>`headId` | `string option` |  |
| <a name="fld-rule_head.span"></a>`span` | `PlSource.span` |  |

### <a name="type-chr_rule"></a>`chr_rule`

```sml
type chr_rule = {
  id : int,
  ruleName : string option,
  kind : rule_kind,
  heads : rule_head list,
  guard : PlAst.term option,
  body : PlAst.term,
  pragmas : PlAst.term list,
  span : PlSource.span
}
```

A parsed CHR rule prior to `omega_r` lowering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chr_rule.id"></a>`id` | `int` |  |
| <a name="fld-chr_rule.rulename"></a>`ruleName` | `string option` |  |
| <a name="fld-chr_rule.kind"></a>`kind` | `rule_kind` |  |
| <a name="fld-chr_rule.heads"></a>`heads` | `rule_head list` |  |
| <a name="fld-chr_rule.guard"></a>`guard` | `PlAst.term option` |  |
| <a name="fld-chr_rule.body"></a>`body` | `PlAst.term` |  |
| <a name="fld-chr_rule.pragmas"></a>`pragmas` | `PlAst.term list` |  |
| <a name="fld-chr_rule.span"></a>`span` | `PlSource.span` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  optimize : bool,
  lateStorage : bool,
  checkGuardBindings : bool,
  debug : bool
}
```

Compilation options controlled by `:- chr_option/2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.optimize"></a>`optimize` | `bool` |  |
| <a name="fld-options.latestorage"></a>`lateStorage` | `bool` |  |
| <a name="fld-options.checkguardbindings"></a>`checkGuardBindings` | `bool` |  |
| <a name="fld-options.debug"></a>`debug` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default CHR options with optimization, late storage, and safe guard
entailment checking enabled.

### <a name="type-result"></a>`result`

```sml
type result = {
  items : PlAst.program_item list,
  constraints : constraint_decl list,
  rules : chr_rule list,
  types : PlAst.term list,
  options : options
}
```

Result of compiling CHR directives and rules into pure Prolog clauses.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.items"></a>`items` | `PlAst.program_item list` |  |
| <a name="fld-result.constraints"></a>`constraints` | `constraint_decl list` |  |
| <a name="fld-result.rules"></a>`rules` | `chr_rule list` |  |
| <a name="fld-result.types"></a>`types` | `PlAst.term list` |  |
| <a name="fld-result.options"></a>`options` | `options` |  |

### <a name="val-ischrrule"></a>`isChrRule`

```sml
val isChrRule : PlAst.term -> bool
```

`isChrRule term` is `true` when `term` is a CHR rule term.

### <a name="val-ischrdirective"></a>`isChrDirective`

```sml
val isChrDirective : PlAst.term -> bool
```

`isChrDirective goal` is `true` when `goal` is a CHR directive.

### <a name="val-compileitems"></a>`compileItems`

```sml
val compileItems : PlAst.program_item list -> result
```

`compileItems items` compiles all CHR directives and rules in `items`
under [`defaultOptions`](#val-defaultoptions).

Non-CHR directives and ordinary Prolog clauses are preserved unchanged.

**Raises** [`ChrError`](#exn-chrerror) on undeclared head constraints, invalid pragmas,
malformed rules, or unsupported options.

### <a name="val-compileitemswith"></a>`compileItemsWith`

```sml
val compileItemsWith : options * PlAst.program_item list -> result
```

`compileItemsWith (opts, items)` compiles CHR directives and rules in
`items` starting from `opts`.

**Raises** [`ChrError`](#exn-chrerror) on any invalid CHR declaration, option, or rule.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : PlSource.span, kind : string, message : string} -> string
```

`formatError {span, kind, message}` formats a CHR error diagnostic line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

---

<sub>Generated by runedoc from lib/language/prolog/expand/chr\_sig.sml; do not edit.</sub>
