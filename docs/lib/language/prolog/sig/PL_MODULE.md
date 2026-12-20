# signature PL_MODULE

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_MODULE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/modules/module\_sig.sml](../../../../../lib/language/prolog/modules/module_sig.sml) |

## Synopsis

```sml
signature PL_MODULE
structure PlModule :> PL_MODULE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlModule`](../str/PlModule.md) |  | [lib/language/prolog/modules/module.sml](../../../../../lib/language/prolog/modules/module.sml) |

Unified module IR and resolver for ISO/IEC 13211-2:2000 and Quintus/SWI
Prolog modules.

Supports strict ISO/IEC 13211-2:2000 (`module/1`..`end_module/1`,
`body/1`..`end_body/1`, strict `M:Goal` encapsulation) as the default mode
and Quintus/SWI file-scoped modules (`module/2`, `use_module/1,2`,
`reexport/1,2`, operator exports, DCG exports, `except`/`as`, `library/1`
search paths) behind [`Quintus`](#con-quintus) (`--modules=quintus`).

## Interface

<pre>
signature PL_MODULE =
sig
  datatype <a href="#type-module_mode">module_mode</a> =
      <a href="#con-iso13211_2">Iso13211_2</a>
    | <a href="#con-quintus">Quintus</a>
  type <a href="#type-pi">pi</a> = {<a href="#fld-pi.name">name</a> : string, <a href="#fld-pi.arity">arity</a> : int}
  type <a href="#type-qual_pi">qual_pi</a> = {<a href="#fld-qual_pi.module">module</a> : string, <a href="#fld-qual_pi.name">name</a> : string, <a href="#fld-qual_pi.arity">arity</a> : int}
  datatype <a href="#type-meta_arg">meta_arg</a> =
      <a href="#con-metagoal">MetaGoal</a> of int
    | <a href="#con-metacolon">MetaColon</a>
    | <a href="#con-metadcg">MetaDcg</a>
    | <a href="#con-metaexistential">MetaExistential</a>
    | <a href="#con-metanormal">MetaNormal</a>
  type <a href="#type-meta_spec">meta_spec</a> = {
    <a href="#fld-meta_spec.name">name</a> : string,
    <a href="#fld-meta_spec.arity">arity</a> : int,
    <a href="#fld-meta_spec.args">args</a> : meta_arg list,
    <a href="#fld-meta_spec.span">span</a> : PlSource.span
  }
  type <a href="#type-export_pred_info">export_pred_info</a> = {
    <a href="#fld-export_pred_info.name">name</a> : string,
    <a href="#fld-export_pred_info.arity">arity</a> : int,
    <a href="#fld-export_pred_info.isdcg">isDcg</a> : bool,
    <a href="#fld-export_pred_info.span">span</a> : PlSource.span
  }
  type <a href="#type-export_op_info">export_op_info</a> = {
    <a href="#fld-export_op_info.priority">priority</a> : int,
    <a href="#fld-export_op_info.fixity">fixity</a> : PlOp.fixity,
    <a href="#fld-export_op_info.name">name</a> : string,
    <a href="#fld-export_op_info.span">span</a> : PlSource.span
  }
  datatype <a href="#type-export_spec">export_spec</a> =
      <a href="#con-exportpred">ExportPred</a> of export_pred_info
    | <a href="#con-exportop">ExportOp</a> of export_op_info
  type <a href="#type-import_pred_info">import_pred_info</a> = {
    <a href="#fld-import_pred_info.frommodule">fromModule</a> : string,
    <a href="#fld-import_pred_info.origname">origName</a> : string,
    <a href="#fld-import_pred_info.localname">localName</a> : string,
    <a href="#fld-import_pred_info.arity">arity</a> : int,
    <a href="#fld-import_pred_info.origin">origin</a> : qual_pi,
    <a href="#fld-import_pred_info.span">span</a> : PlSource.span
  }
  type <a href="#type-import_op_info">import_op_info</a> = {
    <a href="#fld-import_op_info.frommodule">fromModule</a> : string,
    <a href="#fld-import_op_info.priority">priority</a> : int,
    <a href="#fld-import_op_info.fixity">fixity</a> : PlOp.fixity,
    <a href="#fld-import_op_info.name">name</a> : string,
    <a href="#fld-import_op_info.span">span</a> : PlSource.span
  }
  datatype <a href="#type-import_spec">import_spec</a> =
      <a href="#con-importpred">ImportPred</a> of import_pred_info
    | <a href="#con-importop">ImportOp</a> of import_op_info
  type <a href="#type-dir_op_info">dir_op_info</a> = {
    <a href="#fld-dir_op_info.priority">priority</a> : int,
    <a href="#fld-dir_op_info.fixity">fixity</a> : PlOp.fixity,
    <a href="#fld-dir_op_info.name">name</a> : string,
    <a href="#fld-dir_op_info.exported">exported</a> : bool,
    <a href="#fld-dir_op_info.span">span</a> : PlSource.span
  }
  datatype <a href="#type-mod_directive">mod_directive</a> =
      <a href="#con-dirinit">DirInit</a> of PlAst.term * PlSource.span
    | <a href="#con-dirdynamic">DirDynamic</a> of pi * PlAst.term option * PlSource.span
    | <a href="#con-dirmultifile">DirMultifile</a> of pi * PlSource.span
    | <a href="#con-dirdiscontiguous">DirDiscontiguous</a> of pi * PlSource.span
    | <a href="#con-dirtable">DirTable</a> of PlAst.term * PlSource.span
    | <a href="#con-dirchrconstraint">DirChrConstraint</a> of PlAst.term * PlSource.span
    | <a href="#con-dirchrtype">DirChrType</a> of PlAst.term * PlSource.span
    | <a href="#con-dirchroption">DirChrOption</a> of PlAst.term * PlAst.term * PlSource.span
    | <a href="#con-dirop">DirOp</a> of dir_op_info
    | <a href="#con-dirtransparent">DirTransparent</a> of pi * PlSource.span
    | <a href="#con-dirflag">DirFlag</a> of string * PlAst.term * PlSource.span
    | <a href="#con-dirother">DirOther</a> of PlAst.term * PlSource.span
  type <a href="#type-pred_def">pred_def</a> = {
    <a href="#fld-pred_def.pi">pi</a> : pi,
    <a href="#fld-pred_def.qualified">qualified</a> : qual_pi,
    <a href="#fld-pred_def.exported">exported</a> : bool,
    <a href="#fld-pred_def.importedfrom">importedFrom</a> : qual_pi option,
    <a href="#fld-pred_def.isdynamic">isDynamic</a> : bool,
    <a href="#fld-pred_def.ismultifile">isMultifile</a> : bool,
    <a href="#fld-pred_def.isdiscontiguous">isDiscontiguous</a> : bool,
    <a href="#fld-pred_def.istransparent">isTransparent</a> : bool,
    <a href="#fld-pred_def.meta">meta</a> : meta_spec option,
    <a href="#fld-pred_def.clauses">clauses</a> : (PlAst.term * PlSource.span) list
  }
  type <a href="#type-iface">iface</a> = {
    <a href="#fld-iface.name">name</a> : string,
    <a href="#fld-iface.mode">mode</a> : module_mode,
    <a href="#fld-iface.exportedpreds">exportedPreds</a> : (pi * qual_pi) list,
    <a href="#fld-iface.exportedops">exportedOps</a> : PlOp.entry list,
    <a href="#fld-iface.exportedmeta">exportedMeta</a> : meta_spec list,
    <a href="#fld-iface.dependencies">dependencies</a> : string list
  }
  type <a href="#type-resolved_module">resolved_module</a> = {
    <a href="#fld-resolved_module.name">name</a> : string,
    <a href="#fld-resolved_module.file">file</a> : string,
    <a href="#fld-resolved_module.exports">exports</a> : export_spec list,
    <a href="#fld-resolved_module.imports">imports</a> : import_spec list,
    <a href="#fld-resolved_module.ops">ops</a> : PlOp.table,
    <a href="#fld-resolved_module.exportedops">exportedOps</a> : PlOp.entry list,
    <a href="#fld-resolved_module.metapreds">metaPreds</a> : meta_spec list,
    <a href="#fld-resolved_module.directives">directives</a> : mod_directive list,
    <a href="#fld-resolved_module.preds">preds</a> : pred_def list,
    <a href="#fld-resolved_module.clauses">clauses</a> : (PlAst.term * PlSource.span) list,
    <a href="#fld-resolved_module.iface">iface</a> : iface
  }
  type <a href="#type-resolved_program">resolved_program</a> = {
    <a href="#fld-resolved_program.mode">mode</a> : module_mode,
    <a href="#fld-resolved_program.entrymodule">entryModule</a> : string,
    <a href="#fld-resolved_program.modules">modules</a> : resolved_module list,
    <a href="#fld-resolved_program.allclauses">allClauses</a> : (PlAst.term * PlSource.span) list,
    <a href="#fld-resolved_program.initgoals">initGoals</a> : (string * PlAst.term * PlSource.span) list
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.mode">mode</a> : module_mode,
    <a href="#fld-config.parserstate">parserState</a> : PlParser.state,
    <a href="#fld-config.librarypaths">libraryPaths</a> : string list,
    <a href="#fld-config.loadfile">loadFile</a> : string -&gt; string option
  }
  type <a href="#type-ext_flags">ext_flags</a> = {
    <a href="#fld-ext_flags.allowtabling">allowTabling</a> : bool,
    <a href="#fld-ext_flags.allowchr">allowChr</a> : bool
  }
  exception <a href="#exn-moduleerror">ModuleError</a> of {<a href="#fld-moduleerror.span">span</a> : PlSource.span, <a href="#fld-moduleerror.kind">kind</a> : string, <a href="#fld-moduleerror.message">message</a> : string}
  val <a href="#val-strictisoconfig">strictIsoConfig</a> : config
  val <a href="#val-quintusconfig">quintusConfig</a> : config
  val <a href="#val-strictisoextflags">strictIsoExtFlags</a> : ext_flags
  val <a href="#val-allextflags">allExtFlags</a> : ext_flags
  val <a href="#val-resolvesource">resolveSource</a> : config * string * string -&gt; resolved_program
  val <a href="#val-resolvesourcewith">resolveSourceWith</a> : config * ext_flags * string * string -&gt; resolved_program
  val <a href="#val-resolveitems">resolveItems</a> : config * string * PlAst.program_item list -&gt; resolved_program
  val <a href="#val-resolveitemswith">resolveItemsWith</a> : config * ext_flags * string * PlAst.program_item list -&gt; resolved_program
  val <a href="#val-findmodule">findModule</a> : resolved_program * string -&gt; resolved_module option
  val <a href="#val-isexported">isExported</a> : resolved_module * pi -&gt; bool
  val <a href="#val-resolvefilespec">resolveFileSpec</a> : config * string * PlAst.term * PlSource.span -&gt; (string * string) option
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : PlSource.span, <a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
end
</pre>

### <a name="type-module_mode"></a>`module_mode`

```sml
datatype module_mode =
    Iso13211_2
  | Quintus
```

Active module system semantics.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-iso13211_2"></a>`Iso13211_2` |  | strict ISO/IEC 13211-2:2000 modules (default) |
| <a name="con-quintus"></a>`Quintus` |  | Quintus/SWI file-scoped modules (`--modules=quintus`) |

### <a name="type-pi"></a>`pi`

```sml
type pi = {name : string, arity : int}
```

Unqualified predicate indicator `name/arity`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pi.name"></a>`name` | `string` |  |
| <a name="fld-pi.arity"></a>`arity` | `int` |  |

### <a name="type-qual_pi"></a>`qual_pi`

```sml
type qual_pi = {module : string, name : string, arity : int}
```

Module-qualified predicate indicator `module:name/arity`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qual_pi.module"></a>`module` | `string` |  |
| <a name="fld-qual_pi.name"></a>`name` | `string` |  |
| <a name="fld-qual_pi.arity"></a>`arity` | `int` |  |

### <a name="type-meta_arg"></a>`meta_arg`

```sml
datatype meta_arg =
    MetaGoal of int
  | MetaColon
  | MetaDcg
  | MetaExistential
  | MetaNormal
```

Meta-predicate argument annotation from `:- meta_predicate/1`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-metagoal"></a>`MetaGoal` | `int` | goal extended with `0..9` extra arguments |
| <a name="con-metacolon"></a>`MetaColon` |  | module-sensitive term (`:`) |
| <a name="con-metadcg"></a>`MetaDcg` |  | DCG grammar-body argument (`//`) |
| <a name="con-metaexistential"></a>`MetaExistential` |  | existential goal (`^`) |
| <a name="con-metanormal"></a>`MetaNormal` |  | non-meta argument (`+`, `-`, `?`, `*`, `_`) |

### <a name="type-meta_spec"></a>`meta_spec`

```sml
type meta_spec = {
  name : string,
  arity : int,
  args : meta_arg list,
  span : PlSource.span
}
```

Parsed `:- meta_predicate/1` declaration for a single predicate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meta_spec.name"></a>`name` | `string` |  |
| <a name="fld-meta_spec.arity"></a>`arity` | `int` |  |
| <a name="fld-meta_spec.args"></a>`args` | `meta_arg list` |  |
| <a name="fld-meta_spec.span"></a>`span` | `PlSource.span` |  |

### <a name="type-export_pred_info"></a>`export_pred_info`

```sml
type export_pred_info = {
  name : string,
  arity : int,
  isDcg : bool,
  span : PlSource.span
}
```

Exported predicate metadata in a module interface or export list.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-export_pred_info.name"></a>`name` | `string` |  |
| <a name="fld-export_pred_info.arity"></a>`arity` | `int` |  |
| <a name="fld-export_pred_info.isdcg"></a>`isDcg` | `bool` |  |
| <a name="fld-export_pred_info.span"></a>`span` | `PlSource.span` |  |

### <a name="type-export_op_info"></a>`export_op_info`

```sml
type export_op_info = {
  priority : int,
  fixity : PlOp.fixity,
  name : string,
  span : PlSource.span
}
```

Exported operator metadata in a module interface or export list.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-export_op_info.priority"></a>`priority` | `int` |  |
| <a name="fld-export_op_info.fixity"></a>`fixity` | `PlOp.fixity` |  |
| <a name="fld-export_op_info.name"></a>`name` | `string` |  |
| <a name="fld-export_op_info.span"></a>`span` | `PlSource.span` |  |

### <a name="type-export_spec"></a>`export_spec`

```sml
datatype export_spec =
    ExportPred of export_pred_info
  | ExportOp of export_op_info
```

Entity exported by a module.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exportpred"></a>`ExportPred` | `export_pred_info` | exported predicate or DCG nonterminal |
| <a name="con-exportop"></a>`ExportOp` | `export_op_info` | exported operator |

### <a name="type-import_pred_info"></a>`import_pred_info`

```sml
type import_pred_info = {
  fromModule : string,
  origName : string,
  localName : string,
  arity : int,
  origin : qual_pi,
  span : PlSource.span
}
```

Imported predicate binding in a module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import_pred_info.frommodule"></a>`fromModule` | `string` |  |
| <a name="fld-import_pred_info.origname"></a>`origName` | `string` |  |
| <a name="fld-import_pred_info.localname"></a>`localName` | `string` |  |
| <a name="fld-import_pred_info.arity"></a>`arity` | `int` |  |
| <a name="fld-import_pred_info.origin"></a>`origin` | `qual_pi` |  |
| <a name="fld-import_pred_info.span"></a>`span` | `PlSource.span` |  |

### <a name="type-import_op_info"></a>`import_op_info`

```sml
type import_op_info = {
  fromModule : string,
  priority : int,
  fixity : PlOp.fixity,
  name : string,
  span : PlSource.span
}
```

Imported operator binding in a module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import_op_info.frommodule"></a>`fromModule` | `string` |  |
| <a name="fld-import_op_info.priority"></a>`priority` | `int` |  |
| <a name="fld-import_op_info.fixity"></a>`fixity` | `PlOp.fixity` |  |
| <a name="fld-import_op_info.name"></a>`name` | `string` |  |
| <a name="fld-import_op_info.span"></a>`span` | `PlSource.span` |  |

### <a name="type-import_spec"></a>`import_spec`

```sml
datatype import_spec =
    ImportPred of import_pred_info
  | ImportOp of import_op_info
```

Entity imported into a module.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-importpred"></a>`ImportPred` | `import_pred_info` | imported predicate with optional alias |
| <a name="con-importop"></a>`ImportOp` | `import_op_info` | imported operator |

### <a name="type-dir_op_info"></a>`dir_op_info`

```sml
type dir_op_info = {
  priority : int,
  fixity : PlOp.fixity,
  name : string,
  exported : bool,
  span : PlSource.span
}
```

Recorded `:- op/3` directive metadata on a module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dir_op_info.priority"></a>`priority` | `int` |  |
| <a name="fld-dir_op_info.fixity"></a>`fixity` | `PlOp.fixity` |  |
| <a name="fld-dir_op_info.name"></a>`name` | `string` |  |
| <a name="fld-dir_op_info.exported"></a>`exported` | `bool` |  |
| <a name="fld-dir_op_info.span"></a>`span` | `PlSource.span` |  |

### <a name="type-mod_directive"></a>`mod_directive`

```sml
datatype mod_directive =
    DirInit of PlAst.term * PlSource.span
  | DirDynamic of pi * PlAst.term option * PlSource.span
  | DirMultifile of pi * PlSource.span
  | DirDiscontiguous of pi * PlSource.span
  | DirTable of PlAst.term * PlSource.span
  | DirChrConstraint of PlAst.term * PlSource.span
  | DirChrType of PlAst.term * PlSource.span
  | DirChrOption of PlAst.term * PlAst.term * PlSource.span
  | DirOp of dir_op_info
  | DirTransparent of pi * PlSource.span
  | DirFlag of string * PlAst.term * PlSource.span
  | DirOther of PlAst.term * PlSource.span
```

Categorized directives preserved on a resolved module.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirinit"></a>`DirInit` | `PlAst.term * PlSource.span` | `:- initialization/1` |
| <a name="con-dirdynamic"></a>`DirDynamic` | `pi * PlAst.term option * PlSource.span` | `:- dynamic/1` with raw term if annotated |
| <a name="con-dirmultifile"></a>`DirMultifile` | `pi * PlSource.span` | `:- multifile/1` |
| <a name="con-dirdiscontiguous"></a>`DirDiscontiguous` | `pi * PlSource.span` | `:- discontiguous/1` |
| <a name="con-dirtable"></a>`DirTable` | `PlAst.term * PlSource.span` | `:- table/1` |
| <a name="con-dirchrconstraint"></a>`DirChrConstraint` | `PlAst.term * PlSource.span` | `:- chr_constraint/1` |
| <a name="con-dirchrtype"></a>`DirChrType` | `PlAst.term * PlSource.span` | `:- chr_type/1` |
| <a name="con-dirchroption"></a>`DirChrOption` | `PlAst.term * PlAst.term * PlSource.span` | `:- chr_option/2` |
| <a name="con-dirop"></a>`DirOp` | `dir_op_info` | `:- op/3` |
| <a name="con-dirtransparent"></a>`DirTransparent` | `pi * PlSource.span` | `:- module_transparent/1` |
| <a name="con-dirflag"></a>`DirFlag` | `string * PlAst.term * PlSource.span` | `:- set_prolog_flag/2` |
| <a name="con-dirother"></a>`DirOther` | `PlAst.term * PlSource.span` | any other directive |

### <a name="type-pred_def"></a>`pred_def`

```sml
type pred_def = {
  pi : pi,
  qualified : qual_pi,
  exported : bool,
  importedFrom : qual_pi option,
  isDynamic : bool,
  isMultifile : bool,
  isDiscontiguous : bool,
  isTransparent : bool,
  meta : meta_spec option,
  clauses : (PlAst.term * PlSource.span) list
}
```

Resolved definition metadata for one predicate in a module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pred_def.pi"></a>`pi` | `pi` |  |
| <a name="fld-pred_def.qualified"></a>`qualified` | `qual_pi` |  |
| <a name="fld-pred_def.exported"></a>`exported` | `bool` |  |
| <a name="fld-pred_def.importedfrom"></a>`importedFrom` | `qual_pi option` |  |
| <a name="fld-pred_def.isdynamic"></a>`isDynamic` | `bool` |  |
| <a name="fld-pred_def.ismultifile"></a>`isMultifile` | `bool` |  |
| <a name="fld-pred_def.isdiscontiguous"></a>`isDiscontiguous` | `bool` |  |
| <a name="fld-pred_def.istransparent"></a>`isTransparent` | `bool` |  |
| <a name="fld-pred_def.meta"></a>`meta` | `meta_spec option` |  |
| <a name="fld-pred_def.clauses"></a>`clauses` | `(PlAst.term * PlSource.span) list` |  |

### <a name="type-iface"></a>`iface`

```sml
type iface = {
  name : string,
  mode : module_mode,
  exportedPreds : (pi * qual_pi) list,
  exportedOps : PlOp.entry list,
  exportedMeta : meta_spec list,
  dependencies : string list
}
```

Compact interface summary for separate compilation (`PlIface`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iface.name"></a>`name` | `string` |  |
| <a name="fld-iface.mode"></a>`mode` | `module_mode` |  |
| <a name="fld-iface.exportedpreds"></a>`exportedPreds` | `(pi * qual_pi) list` |  |
| <a name="fld-iface.exportedops"></a>`exportedOps` | `PlOp.entry list` |  |
| <a name="fld-iface.exportedmeta"></a>`exportedMeta` | `meta_spec list` |  |
| <a name="fld-iface.dependencies"></a>`dependencies` | `string list` |  |

### <a name="type-resolved_module"></a>`resolved_module`

```sml
type resolved_module = {
  name : string,
  file : string,
  exports : export_spec list,
  imports : import_spec list,
  ops : PlOp.table,
  exportedOps : PlOp.entry list,
  metaPreds : meta_spec list,
  directives : mod_directive list,
  preds : pred_def list,
  clauses : (PlAst.term * PlSource.span) list,
  iface : iface
}
```

A fully resolved Prolog module with qualified clauses and metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolved_module.name"></a>`name` | `string` |  |
| <a name="fld-resolved_module.file"></a>`file` | `string` |  |
| <a name="fld-resolved_module.exports"></a>`exports` | `export_spec list` |  |
| <a name="fld-resolved_module.imports"></a>`imports` | `import_spec list` |  |
| <a name="fld-resolved_module.ops"></a>`ops` | `PlOp.table` |  |
| <a name="fld-resolved_module.exportedops"></a>`exportedOps` | `PlOp.entry list` |  |
| <a name="fld-resolved_module.metapreds"></a>`metaPreds` | `meta_spec list` |  |
| <a name="fld-resolved_module.directives"></a>`directives` | `mod_directive list` |  |
| <a name="fld-resolved_module.preds"></a>`preds` | `pred_def list` |  |
| <a name="fld-resolved_module.clauses"></a>`clauses` | `(PlAst.term * PlSource.span) list` |  |
| <a name="fld-resolved_module.iface"></a>`iface` | `iface` |  |

### <a name="type-resolved_program"></a>`resolved_program`

```sml
type resolved_program = {
  mode : module_mode,
  entryModule : string,
  modules : resolved_module list,
  allClauses : (PlAst.term * PlSource.span) list,
  initGoals : (string * PlAst.term * PlSource.span) list
}
```

A fully resolved multi-module Prolog program.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolved_program.mode"></a>`mode` | `module_mode` |  |
| <a name="fld-resolved_program.entrymodule"></a>`entryModule` | `string` |  |
| <a name="fld-resolved_program.modules"></a>`modules` | `resolved_module list` |  |
| <a name="fld-resolved_program.allclauses"></a>`allClauses` | `(PlAst.term * PlSource.span) list` |  |
| <a name="fld-resolved_program.initgoals"></a>`initGoals` | `(string * PlAst.term * PlSource.span) list` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  mode : module_mode,
  parserState : PlParser.state,
  libraryPaths : string list,
  loadFile : string -> string option
}
```

Module resolver configuration including mode, parser state, and loader.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.mode"></a>`mode` | `module_mode` |  |
| <a name="fld-config.parserstate"></a>`parserState` | `PlParser.state` |  |
| <a name="fld-config.librarypaths"></a>`libraryPaths` | `string list` |  |
| <a name="fld-config.loadfile"></a>`loadFile` | `string -> string option` |  |

### <a name="type-ext_flags"></a>`ext_flags`

```sml
type ext_flags = {
  allowTabling : bool,
  allowChr : bool
}
```

Feature flags gating non-ISO extension directives during module
resolution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_flags.allowtabling"></a>`allowTabling` | `bool` | allow `:- table/1` directives |
| <a name="fld-ext_flags.allowchr"></a>`allowChr` | `bool` | allow `:- chr_constraint/1`, `:- chr_type/1`, and `:- chr_option/2` |

### <a name="exn-moduleerror"></a>`ModuleError`

```sml
exception ModuleError of {span : PlSource.span, kind : string, message : string}
```

Raised on any ISO 13211-2 or Quintus module resolution error.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-moduleerror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-moduleerror.kind"></a>`kind` | `string` |  |
| <a name="fld-moduleerror.message"></a>`message` | `string` |  |

### <a name="val-strictisoconfig"></a>`strictIsoConfig`

```sml
val strictIsoConfig : config
```

Default strict ISO/IEC 13211-2:2000 configuration with an empty loader.

### <a name="val-quintusconfig"></a>`quintusConfig`

```sml
val quintusConfig : config
```

Default Quintus/SWI configuration searching `share/rprolog/ext` and
`share/rprolog/iso`.

### <a name="val-strictisoextflags"></a>`strictIsoExtFlags`

```sml
val strictIsoExtFlags : ext_flags
```

Strict ISO extension flags with tabling and CHR directives disabled.

### <a name="val-allextflags"></a>`allExtFlags`

```sml
val allExtFlags : ext_flags
```

Extension flags with tabling and CHR directives enabled.

### <a name="val-resolvesource"></a>`resolveSource`

```sml
val resolveSource : config * string * string -> resolved_program
```

`resolveSource (cfg, file, src)` parses and resolves `src` under `cfg`.

Applies per-module operator scoping while reading terms, loads referenced
files via `cfg`, enforces export and encapsulation rules, and qualifies
all clauses and meta-predicate arguments.

**Raises** [`ModuleError`](#exn-moduleerror) on module violations or [`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror) on
parse errors.

### <a name="val-resolvesourcewith"></a>`resolveSourceWith`

```sml
val resolveSourceWith : config * ext_flags * string * string -> resolved_program
```

`resolveSourceWith (cfg, ext, file, src)` parses and resolves `src` under
`cfg` with explicit extension directive flags `ext`.

**Raises** [`ModuleError`](#exn-moduleerror) on module or disabled-extension violations or
[`PlSource.SyntaxError`](../sig/PL_SOURCE.md#exn-syntaxerror) on parse errors.

### <a name="val-resolveitems"></a>`resolveItems`

```sml
val resolveItems : config * string * PlAst.program_item list -> resolved_program
```

`resolveItems (cfg, file, items)` resolves pre-parsed `items` under `cfg`.

**Raises** [`ModuleError`](#exn-moduleerror) on module violations.

### <a name="val-resolveitemswith"></a>`resolveItemsWith`

```sml
val resolveItemsWith : config * ext_flags * string * PlAst.program_item list -> resolved_program
```

`resolveItemsWith (cfg, ext, file, items)` resolves pre-parsed `items`
under `cfg` with explicit extension directive flags `ext`.

**Raises** [`ModuleError`](#exn-moduleerror) on module or disabled-extension violations.

### <a name="val-findmodule"></a>`findModule`

```sml
val findModule : resolved_program * string -> resolved_module option
```

`findModule (prog, name)` looks up a resolved module named `name`.

### <a name="val-isexported"></a>`isExported`

```sml
val isExported : resolved_module * pi -> bool
```

`isExported (m, pi)` is `true` when `m` exports predicate `pi`.

### <a name="val-resolvefilespec"></a>`resolveFileSpec`

```sml
val resolveFileSpec : config * string * PlAst.term * PlSource.span -> (string * string) option
```

`resolveFileSpec (cfg, fromFile, spec, sp)` resolves a file specification.

Supports plain atom paths, slash-separated paths, and `library(Name)`
searched across `libraryPaths` in `cfg`.

**Raises** [`ModuleError`](#exn-moduleerror) if `spec` is not a valid file specification.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : PlSource.span, kind : string, message : string} -> string
```

`formatError {span, kind, message}` formats a module error diagnostic.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

---

<sub>Generated by runedoc from lib/language/prolog/modules/module\_sig.sml; do not edit.</sub>
