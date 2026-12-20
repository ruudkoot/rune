# structure PlModule

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlModule**

|  |  |
| --- | --- |
| Signature | [`PL_MODULE`](../sig/PL_MODULE.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/language/prolog/modules/module.sml](../../../../../lib/language/prolog/modules/module.sml) |

## Synopsis

```sml
structure PlModule :> PL_MODULE
```

## Members

What each means is on [`PL_MODULE`](../sig/PL_MODULE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/PL_MODULE.md#type-config) | `{libraryPaths : string list, loadFile : string -> string option, mode : module_mode, parserState : {lexer : {backQuotes : PlLexer.back_quotes, charConvTable : PlLexer.char_conv, charConversion : bool, characterEscapes : bool, doubleQuotes : PlLexer.double_quotes, rationals : bool, swiDicts : bool, swiStrings : bool, unicodeIdentifiers : bool}, ops : PlOp.table}}` |
| type | [`dir_op_info`](../sig/PL_MODULE.md#type-dir_op_info) | `{exported : bool, fixity : PlOp.fixity, name : string, priority : int, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| type | [`export_op_info`](../sig/PL_MODULE.md#type-export_op_info) | `{fixity : PlOp.fixity, name : string, priority : int, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| type | [`export_pred_info`](../sig/PL_MODULE.md#type-export_pred_info) | `{arity : int, isDcg : bool, name : string, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| datatype | [`export_spec`](../sig/PL_MODULE.md#type-export_spec) | `ExportPred` &#124; `ExportOp` |
| type | [`ext_flags`](../sig/PL_MODULE.md#type-ext_flags) | `{allowChr : bool, allowTabling : bool}` |
| type | [`iface`](../sig/PL_MODULE.md#type-iface) | `{dependencies : string list, exportedMeta : meta_spec list, exportedOps : {fixity : PlOp.fixity, name : string, priority : int} list, exportedPreds : (pi * qual_pi) list, mode : module_mode, name : string}` |
| type | [`import_op_info`](../sig/PL_MODULE.md#type-import_op_info) | `{fixity : PlOp.fixity, fromModule : string, name : string, priority : int, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| type | [`import_pred_info`](../sig/PL_MODULE.md#type-import_pred_info) | `{arity : int, fromModule : string, localName : string, origName : string, origin : qual_pi, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| datatype | [`import_spec`](../sig/PL_MODULE.md#type-import_spec) | `ImportPred` &#124; `ImportOp` |
| datatype | [`meta_arg`](../sig/PL_MODULE.md#type-meta_arg) | `MetaGoal` &#124; `MetaColon` &#124; `MetaDcg` &#124; `MetaExistential` &#124; `MetaNormal` |
| type | [`meta_spec`](../sig/PL_MODULE.md#type-meta_spec) | `{args : meta_arg list, arity : int, name : string, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| datatype | [`mod_directive`](../sig/PL_MODULE.md#type-mod_directive) | `DirInit` &#124; `DirDynamic` &#124; `DirMultifile` &#124; `DirDiscontiguous` &#124; `DirTable` &#124; `DirChrConstraint` &#124; `DirChrType` &#124; `DirChrOption` &#124; `DirOp` &#124; `DirTransparent` &#124; `DirFlag` &#124; `DirOther` |
| datatype | [`module_mode`](../sig/PL_MODULE.md#type-module_mode) | `Iso13211_2` &#124; `Quintus` |
| type | [`pi`](../sig/PL_MODULE.md#type-pi) | `{arity : int, name : string}` |
| type | [`pred_def`](../sig/PL_MODULE.md#type-pred_def) | `{clauses : (PlAst.term * {column : int, file : string, line : int, start : int, stop : int}) list, exported : bool, importedFrom : qual_pi option, isDiscontiguous : bool, isDynamic : bool, isMultifile : bool, isTransparent : bool, meta : meta_spec option, pi : pi, qualified : qual_pi}` |
| type | [`qual_pi`](../sig/PL_MODULE.md#type-qual_pi) | `{arity : int, module : string, name : string}` |
| type | [`resolved_module`](../sig/PL_MODULE.md#type-resolved_module) | `{clauses : (PlAst.term * {column : int, file : string, line : int, start : int, stop : int}) list, directives : mod_directive list, exportedOps : {fixity : PlOp.fixity, name : string, priority : int} list, exports : export_spec list, file : string, iface : iface, imports : import_spec list, metaPreds : meta_spec list, name : string, ops : PlOp.table, preds : pred_def list}` |
| type | [`resolved_program`](../sig/PL_MODULE.md#type-resolved_program) | `{allClauses : (PlAst.term * {column : int, file : string, line : int, start : int, stop : int}) list, entryModule : string, initGoals : (string * PlAst.term * {column : int, file : string, line : int, start : int, stop : int}) list, mode : module_mode, modules : resolved_module list}` |
| exception | [`ModuleError`](../sig/PL_MODULE.md#exn-moduleerror) | `of {kind : string, message : string, span : {column : int, file : string, line : int, start : int, stop : int}}` |
| val | [`allExtFlags`](../sig/PL_MODULE.md#val-allextflags) | `ext_flags` |
| val | [`findModule`](../sig/PL_MODULE.md#val-findmodule) | `resolved_program * string -> resolved_module option` |
| val | [`formatError`](../sig/PL_MODULE.md#val-formaterror) | `{kind : string, message : string, span : {column : int, file : string, line : int, start : int, stop : int}} -> string` |
| val | [`isExported`](../sig/PL_MODULE.md#val-isexported) | `resolved_module * pi -> bool` |
| val | [`quintusConfig`](../sig/PL_MODULE.md#val-quintusconfig) | `config` |
| val | [`resolveFileSpec`](../sig/PL_MODULE.md#val-resolvefilespec) | `config * string * PlAst.term * {column : int, file : string, line : int, start : int, stop : int} -> (string * string) option` |
| val | [`resolveItems`](../sig/PL_MODULE.md#val-resolveitems) | `config * string * PlAst.program_item list -> resolved_program` |
| val | [`resolveItemsWith`](../sig/PL_MODULE.md#val-resolveitemswith) | `config * ext_flags * string * PlAst.program_item list -> resolved_program` |
| val | [`resolveSource`](../sig/PL_MODULE.md#val-resolvesource) | `config * string * string -> resolved_program` |
| val | [`resolveSourceWith`](../sig/PL_MODULE.md#val-resolvesourcewith) | `config * ext_flags * string * string -> resolved_program` |
| val | [`strictIsoConfig`](../sig/PL_MODULE.md#val-strictisoconfig) | `config` |
| val | [`strictIsoExtFlags`](../sig/PL_MODULE.md#val-strictisoextflags) | `ext_flags` |

---

<sub>Generated by runedoc from lib/language/prolog/modules/module.sml; do not edit.</sub>
