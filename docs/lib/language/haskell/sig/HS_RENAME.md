# signature HS_RENAME

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **HS_RENAME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 4 of 4 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/rename\_sig.sml](../../../../../lib/language/haskell/rename_sig.sml) |

## Synopsis

```sml
signature HS_RENAME
structure HsRename :> HS_RENAME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsRename`](../str/HsRename.md) |  | [lib/language/haskell/rename.sml](../../../../../lib/language/haskell/rename.sml) |

Haskell 98's renamer (the haskell98 roadmap's M12): every name of a
module's tree resolved to what it stands for, in the scope that
[`HsModules`](../str/HsModules.md) gives the module and the scopes its own bindings make.

The renamed tree is a tree of [`HsAst`](../str/HsAst.md), with every name rewritten: a name
of the top level is its entity, qualified by the identity of the module
that defines it (`{qual = home, name = name}`), and a local one, a
variable a pattern or a local declaration binds, is unqualified and made
unique with a `#` and a number, which no name of the source can hold.
Type variables and the built-in names (`()`, `[]`, `:`, the tuples',
`(->)`) stay as they are written. The static checks that need names
are made here: a name in scope, and standing for one entity; a
constructor applied to as many patterns as it takes; one definition of a
name in a group of bindings, its clauses together; a signature or a
fixity declaration only for what its group defines; an instance's method
one of its class's.

GHC's names of records (the haskell2010 roadmap's M19) are read here
too: a field of a construction or a pattern is one of its constructor's
type (DisambiguateRecordFields), a name of an update's that stands for
several types' fields the one of the type that has a field of each name
it gives (DuplicateRecordFields), a record's `..` the constructor's
fields (RecordWildCards), and a field without its selector names no
value (NoFieldSelectors).

## Interface

<pre>
signature HS_RENAME =
sig
  type <a href="#type-fixity">fixity</a> = HsAst.fixity * int
  type <a href="#type-renamed">renamed</a> = {<a href="#fld-renamed.module">module</a> : HsAst.module, <a href="#fld-renamed.localfixities">localFixities</a> : fixity StringMap.map,
                  <a href="#fld-renamed.errors">errors</a> : (HsSource.span * string) list}
  val <a href="#val-rename">rename</a> : {<a href="#fld-rename.id">id</a> : string, <a href="#fld-rename.scope">scope</a> : HsModules.scope, <a href="#fld-rename.defof">defOf</a> : string -&gt; HsModules.def option, <a href="#fld-rename.language">language</a> : HsLanguage.t,
                <a href="#fld-rename.fieldsof">fieldsOf</a> : string -&gt; string list option, <a href="#fld-rename.withheld">withheld</a> : HsModules.entity list}
               -&gt; HsAst.module -&gt; renamed
  val <a href="#val-topfixities">topFixities</a> : string * HsAst.module -&gt; (string * fixity) list
end
</pre>

### <a name="type-fixity"></a>`fixity`

```sml
type fixity = HsAst.fixity * int
```

The associativity and the precedence of an operator.

### <a name="type-renamed"></a>`renamed`

```sml
type renamed = {module : HsAst.module, localFixities : fixity StringMap.map,
                errors : (HsSource.span * string) list}
```

What a module's renaming gives: the tree, the fixities declared for
its local operators, by their unique names, and the errors, in the
order of the source.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-renamed.module"></a>`module` | `HsAst.module` |  |
| <a name="fld-renamed.localfixities"></a>`localFixities` | `fixity StringMap.map` |  |
| <a name="fld-renamed.errors"></a>`errors` | `(HsSource.span * string) list` |  |

### <a name="val-rename"></a>`rename`

```sml
val rename : {id : string, scope : HsModules.scope, defOf : string -> HsModules.def option, language : HsLanguage.t,
              fieldsOf : string -> string list option, withheld : HsModules.entity list}
             -> HsAst.module -> renamed
```

`rename {id, scope, defOf, language, fieldsOf, withheld} m` renames
the module `m` of identity `id`, whose scope is `scope`, read under
`language`.

`defOf` gives the definition of every entity of the program by
[`HsModules.key`](../sig/HS_MODULES.md#val-key), and `fieldsOf` the fields' names of a constructor
declared with fields, in order, by its key (HsModules.recordFields),
NONE for any other. `withheld` is what the Prelude exports where the
module's language leaves out its implicit import (NoImplicitPrelude),
else nothing: the error of a name not in scope that is one of these
gives the hint of ImplicitPrelude (the haskell2010 roadmap's D11).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rename.id"></a>`id` | `string` |  |
| <a name="fld-rename.scope"></a>`scope` | `HsModules.scope` |  |
| <a name="fld-rename.defof"></a>`defOf` | `string -> HsModules.def option` |  |
| <a name="fld-rename.language"></a>`language` | `HsLanguage.t` |  |
| <a name="fld-rename.fieldsof"></a>`fieldsOf` | `string -> string list option` |  |
| <a name="fld-rename.withheld"></a>`withheld` | `HsModules.entity list` |  |

### <a name="val-topfixities"></a>`topFixities`

```sml
val topFixities : string * HsAst.module -> (string * fixity) list
```

`topFixities (id, m)` is the fixities that the module `m` of identity
`id` declares at its top level and in its classes, by the key of the
operator's entity.

---

<sub>Generated by runedoc from lib/language/haskell/rename\_sig.sml; do not edit.</sub>
