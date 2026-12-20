# signature SCM_SYNTAX_OBJ

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_SYNTAX_OBJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/expand/scm\_syntax\_obj\_sig.sml](../../../../../lib/language/scheme/expand/scm_syntax_obj_sig.sml) |

## Synopsis

```sml
signature SCM_SYNTAX_OBJ
structure ScmSyntaxObj :> SCM_SYNTAX_OBJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmSyntaxObj`](../str/ScmSyntaxObj.md) |  | [lib/language/scheme/expand/scm\_syntax\_obj.sml](../../../../../lib/language/scheme/expand/scm_syntax_obj.sml) |

Syntax objects with lazy scope propagation and source spans
(docs/plans/language/scheme.md, D5 and M5).

Wraps [`ScmDatum`](../str/ScmDatum.md) / [`ScmDatum.spanned`](../sig/SCM_DATUM.md#type-spanned) nodes with [`ScmScopes.t`](../sig/SCM_SCOPES.md#type-t) scope sets
and [`ScmSource.span`](../sig/SCM_SOURCE.md#type-span) locations, supporting `syntax->datum`, `datum->syntax`
(including cyclic `#n=`/`#n#` datum graphs), `identifier?`,
`bound-identifier=?`, `free-identifier=?`, [`addScope`](#val-addscope), [`flipScope`](#val-flipscope), and
[`useSiteScope`](#val-usesitescope).

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Conversions and constructors](#conversions-and-constructors) &middot;
[Predicates and identifier operations](#predicates-and-identifier-operations) &middot;
[Scope operations and spans](#scope-operations-and-spans) &middot;
[Destructuring and formatting](#destructuring-and-formatting)

## Interface

<pre>
signature SCM_SYNTAX_OBJ =
sig
  exception <a href="#exn-syntaxerror">SyntaxError</a> of ScmSource.span * string
  type <a href="#type-stx">stx</a>
  val <a href="#val-fromdatum">fromDatum</a> : ScmDatum.datum -&gt; stx
  val <a href="#val-fromspanned">fromSpanned</a> : ScmDatum.spanned -&gt; stx
  val <a href="#val-syntaxtodatum">syntaxToDatum</a> : stx -&gt; ScmDatum.datum
  val <a href="#val-datumtosyntax">datumToSyntax</a> : stx * ScmDatum.datum -&gt; stx
  val <a href="#val-datumtosyntaxwithspan">datumToSyntaxWithSpan</a> : stx * ScmDatum.datum * ScmSource.span -&gt; stx
  val <a href="#val-makeident">makeIdent</a> : string * ScmScopes.t * ScmSource.span -&gt; stx
  val <a href="#val-makepair">makePair</a> : stx * stx * ScmSource.span -&gt; stx
  val <a href="#val-makelist">makeList</a> : stx list * ScmSource.span -&gt; stx
  val <a href="#val-makeimproperlist">makeImproperList</a> : stx list * stx * ScmSource.span -&gt; stx
  val <a href="#val-makevector">makeVector</a> : stx vector * ScmSource.span -&gt; stx
  val <a href="#val-isidentifier">isIdentifier</a> : stx -&gt; bool
  val <a href="#val-identname">identName</a> : stx -&gt; string option
  val <a href="#val-identscopes">identScopes</a> : stx -&gt; ScmScopes.t option
  val <a href="#val-boundidentifiereq">boundIdentifierEq</a> : stx * stx -&gt; bool
  val <a href="#val-freeidentifiereq">freeIdentifierEq</a> : (stx -&gt; int option) -&gt; stx * stx -&gt; bool
  val <a href="#val-addscope">addScope</a> : stx * ScmScopes.scope -&gt; stx
  val <a href="#val-addscopes">addScopes</a> : stx * ScmScopes.t -&gt; stx
  val <a href="#val-flipscope">flipScope</a> : stx * ScmScopes.scope -&gt; stx
  val <a href="#val-removescopes">removeScopes</a> : stx * ScmScopes.t -&gt; stx
  val <a href="#val-usesitescope">useSiteScope</a> : stx * ScmScopes.scope -&gt; stx
  val <a href="#val-syntaxsourcespan">syntaxSourceSpan</a> : stx -&gt; ScmSource.span
  val <a href="#val-withspan">withSpan</a> : stx * ScmSource.span -&gt; stx
  val <a href="#val-isnull">isNull</a> : stx -&gt; bool
  val <a href="#val-syntaxpair">syntaxPair</a> : stx -&gt; (stx * stx) option
  val <a href="#val-syntaxlist">syntaxList</a> : stx -&gt; stx list option
  val <a href="#val-syntaximproperlist">syntaxImproperList</a> : stx -&gt; stx list * stx
  val <a href="#val-syntaxvector">syntaxVector</a> : stx -&gt; stx vector option
  val <a href="#val-formatstx">formatStx</a> : stx -&gt; string
end
</pre>

## Types and exceptions

### <a name="exn-syntaxerror"></a>`SyntaxError`

```sml
exception SyntaxError of ScmSource.span * string
```

Raised when an invalid syntax object operation (such as `datum->syntax`
with a non-identifier template) is attempted.

### <a name="type-stx"></a>`stx`

```sml
type stx
```

Hygiene-annotated Scheme syntax object preserving source spans and
cyclic datum graph labels.

## Conversions and constructors

### <a name="val-fromdatum"></a>`fromDatum`

```sml
val fromDatum : ScmDatum.datum -> stx
```

`fromDatum d` wraps an unspanned [`ScmDatum.datum`](../sig/SCM_DATUM.md#type-datum) with empty scopes and [`ScmSource.noSpan`](../sig/SCM_SOURCE.md#val-nospan).

### <a name="val-fromspanned"></a>`fromSpanned`

```sml
val fromSpanned : ScmDatum.spanned -> stx
```

`fromSpanned sp` wraps a spanned datum from [`ScmReader`](../str/ScmReader.md) with empty scopes, preserving spans.

### <a name="val-syntaxtodatum"></a>`syntaxToDatum`

```sml
val syntaxToDatum : stx -> ScmDatum.datum
```

`syntaxToDatum s` strips all scope sets and source spans from `s`.

### <a name="val-datumtosyntax"></a>`datumToSyntax`

```sml
val datumToSyntax : stx * ScmDatum.datum -> stx
```

`datumToSyntax (tmpl, d)` wraps datum `d` with the scopes and source span
of identifier `tmpl`, preserving cyclic datum structure.

**Raises** [`SyntaxError`](#exn-syntaxerror) if `tmpl` is not an identifier.

### <a name="val-datumtosyntaxwithspan"></a>`datumToSyntaxWithSpan`

```sml
val datumToSyntaxWithSpan : stx * ScmDatum.datum * ScmSource.span -> stx
```

`datumToSyntaxWithSpan (tmpl, d, sp)` wraps `d` with `tmpl`'s scopes and span `sp`.

**Raises** [`SyntaxError`](#exn-syntaxerror) if `tmpl` is not an identifier.

### <a name="val-makeident"></a>`makeIdent`

```sml
val makeIdent : string * ScmScopes.t * ScmSource.span -> stx
```

`makeIdent (name, scopes, sp)` creates an identifier syntax object directly.

### <a name="val-makepair"></a>`makePair`

```sml
val makePair : stx * stx * ScmSource.span -> stx
```

`makePair (a, d, sp)` constructs a pair syntax object from `a` and `d`.

### <a name="val-makelist"></a>`makeList`

```sml
val makeList : stx list * ScmSource.span -> stx
```

`makeList (elems, sp)` constructs a proper list syntax object from `elems`.

### <a name="val-makeimproperlist"></a>`makeImproperList`

```sml
val makeImproperList : stx list * stx * ScmSource.span -> stx
```

`makeImproperList (elems, tail, sp)` constructs a dotted list syntax object.

### <a name="val-makevector"></a>`makeVector`

```sml
val makeVector : stx vector * ScmSource.span -> stx
```

`makeVector (elems, sp)` constructs a vector syntax object from `elems`.

## Predicates and identifier operations

### <a name="val-isidentifier"></a>`isIdentifier`

```sml
val isIdentifier : stx -> bool
```

`isIdentifier s` returns `true` iff `s` represents a Scheme identifier.

### <a name="val-identname"></a>`identName`

```sml
val identName : stx -> string option
```

`identName s` returns `SOME sym` if `s` is an identifier, or `NONE` otherwise.

### <a name="val-identscopes"></a>`identScopes`

```sml
val identScopes : stx -> ScmScopes.t option
```

`identScopes s` returns `SOME scopes` if `s` is an identifier, or `NONE` otherwise.

### <a name="val-boundidentifiereq"></a>`boundIdentifierEq`

```sml
val boundIdentifierEq : stx * stx -> bool
```

`boundIdentifierEq (a, b)` returns `true` iff `a` and `b` are identifiers
with the same symbol name and identical scope sets (`bound-identifier=?`).

### <a name="val-freeidentifiereq"></a>`freeIdentifierEq`

```sml
val freeIdentifierEq : (stx -> int option) -> stx * stx -> bool
```

`freeIdentifierEq resolve (a, b)` checks free-identifier equivalence.

Returns `true` iff `a` and `b` are identifiers that `resolve` maps to the
same binding key (or both are unbound with the same symbol name).

## Scope operations and spans

### <a name="val-addscope"></a>`addScope`

```sml
val addScope : stx * ScmScopes.scope -> stx
```

`addScope (s, sc)` adds scope `sc` to syntax object `s`.

### <a name="val-addscopes"></a>`addScopes`

```sml
val addScopes : stx * ScmScopes.t -> stx
```

`addScopes (s, scs)` adds all scopes in `scs` to syntax object `s`.

### <a name="val-flipscope"></a>`flipScope`

```sml
val flipScope : stx * ScmScopes.scope -> stx
```

`flipScope (s, sc)` flips scope `sc` (symmetric difference) on syntax object `s`.

### <a name="val-removescopes"></a>`removeScopes`

```sml
val removeScopes : stx * ScmScopes.t -> stx
```

`removeScopes (s, scs)` removes all scopes in `scs` from syntax object `s`.

### <a name="val-usesitescope"></a>`useSiteScope`

```sml
val useSiteScope : stx * ScmScopes.scope -> stx
```

`useSiteScope (s, sc)` attaches use-site scope `sc` to syntax object `s`.

### <a name="val-syntaxsourcespan"></a>`syntaxSourceSpan`

```sml
val syntaxSourceSpan : stx -> ScmSource.span
```

`syntaxSourceSpan s` returns the source span attached to `s`.

### <a name="val-withspan"></a>`withSpan`

```sml
val withSpan : stx * ScmSource.span -> stx
```

`withSpan (s, sp)` returns `s` with its top-level source span replaced by `sp`.

## Destructuring and formatting

### <a name="val-isnull"></a>`isNull`

```sml
val isNull : stx -> bool
```

`isNull s` returns `true` iff `s` represents the empty list `()`.

### <a name="val-syntaxpair"></a>`syntaxPair`

```sml
val syntaxPair : stx -> (stx * stx) option
```

`syntaxPair s` unpacks one pair layer (pushing any pending scopes), or returns `NONE`.

### <a name="val-syntaxlist"></a>`syntaxList`

```sml
val syntaxList : stx -> stx list option
```

`syntaxList s` unpacks a proper list of syntax objects, or returns `NONE`.

### <a name="val-syntaximproperlist"></a>`syntaxImproperList`

```sml
val syntaxImproperList : stx -> stx list * stx
```

`syntaxImproperList s` unpacks `(prefix, tail)` where `tail` is not a pair.

### <a name="val-syntaxvector"></a>`syntaxVector`

```sml
val syntaxVector : stx -> stx vector option
```

`syntaxVector s` unpacks a vector of syntax objects (pushing pending scopes), or returns `NONE`.

### <a name="val-formatstx"></a>`formatStx`

```sml
val formatStx : stx -> string
```

`formatStx s` formats `s` as a readable Scheme datum string.

---

<sub>Generated by runedoc from lib/language/scheme/expand/scm\_syntax\_obj\_sig.sml; do not edit.</sub>
