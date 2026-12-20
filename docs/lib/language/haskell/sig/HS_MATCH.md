# signature HS_MATCH

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **HS_MATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/match\_sig.sml](../../../../../lib/language/haskell/match_sig.sml) |

## Synopsis

```sml
signature HS_MATCH
structure HsMatch :> HS_MATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsMatch`](../str/HsMatch.md) |  | [lib/language/haskell/match.sml](../../../../../lib/language/haskell/match.sml) |

Pattern matching in the Report's order (the haskell98 roadmap's M15,
D34), and decision trees in Sestoft's order.

The rules of 3.17.3 are taken literally at `-O0` and `-O1`; the trees
are rhc's at `-O2` and above (D34, the owner's decision of 2026-11-15).

The Report's order: the clauses one after another, and in each the
patterns from left to right, each from the outside in (3.17.2). A
clause that fails goes to the next, which a lazy `let` of the rest of
the match holds (rule (c)'s `y`), so no clause is copied (defect 14).
A constructor's pattern forces its value and matches its fields left
to right (rule (g)); a newtype's casts and forces nothing (rules (k),
(l)); a numeric literal compares by `==` at its type with the
dictionaries the checker chose (rule (h)), a character literal by a
case on its code point, a string literal as the list of its characters
(defect 7); `~p` binds each variable of `p` to a match of its own that
is made only when the variable is forced (rule (d)), but where `p` has
two variables or more, the tuple form's selectors ([`tupleForm`](#val-tupleform)), and
where its one variable is a field of what a variable holds, that
field's selector ([`oneField`](#val-onefield)), each marked for the collector (the
roadmap's D17, C); `x@p` binds `x`
to the value (rule (e)); `n+k` compares by `>=` and binds `n` to the
value less `k` (rule (s)); a record pattern tests its constructor and
matches its fields in the pattern's order (rules (m) to (o)); `!p`
(BangPatterns) evaluates the value, where matching `p` would not, and
then matches `p` (GHC's rule (w), its users' guide's strict.rst);
`(e -> p)` (ViewPatterns) applies `e` to the value and matches its
result against `p`, `e` in the scope of the variables the patterns
before it bind (GHC's users' guide, view\_patterns.rst); `(p1; ...; pn)`
(OrPatterns) matches where the first of its alternatives that matches
does, none binding a variable, and what follows it is made once, no
alternative tried again where it falls (GHC's users' guide,
or\_patterns.rst).

Sestoft's order (Sestoft 1996) matches the same patterns in the same
order, but makes no test whose outcome the tests made already decide:
a decision tree whose right-hand sides are functions of their
variables, so that none is copied. Its only freedom is in tests on
values already forced (D34). A clause with a pattern it does not take
apart (a literal, `~p`, `n+k`, a newtype's or a record's, a view or an
or-pattern) is matched
from there on in the Report's way. A bang is taken apart: it evaluates
the value where no test on the tree's path has, and the value is then
known evaluated. A pattern guard whose expression is
a variable of the clause's patterns is a test of the tree too, made
once the clause's patterns have matched, where the Report's order
makes it, so that what a guard that fails tested is known to the
clauses after it (the haskell2010 roadmap's D14, C).

## Interface

<pre>
signature HS_MATCH =
sig
  datatype <a href="#type-order">order</a> = <a href="#con-report">Report</a> | <a href="#con-sestoft">Sestoft</a>
  val <a href="#val-order">order</a> : order ref
  type <a href="#type-occurrence">occurrence</a> = Core.atom * Core.ty
  type <a href="#type-viewer">viewer</a> = HsDsEnv.env * HsAst.exp -&gt; HsDsCore.texp
  val <a href="#val-viewexp">viewExp</a> : viewer ref
  val <a href="#val-tupleform">tupleForm</a> : int -&gt; bool
  val <a href="#val-plaintuple">plainTuple</a> : HsAst.pat -&gt; bool
  val <a href="#val-selector">selector</a> : string * Core.ty * (string * Core.ty) list * int -&gt; HsDsCore.texp
  val <a href="#val-marks">marks</a> : string * Core.ty * (string * Core.ty) list * HsDsCore.texp -&gt; HsDsCore.texp
  val <a href="#val-markfields">markFields</a> : Core.atom * Core.ty * (int * string * Core.ty) list * HsDsCore.texp -&gt; HsDsCore.texp
  val <a href="#val-onefield">oneField</a> : HsAst.pat -&gt; (string * int) option
  val <a href="#val-field">field</a> : Core.atom * Core.ty * string * int -&gt; HsDsCore.texp
  type <a href="#type-clause">clause</a> = HsAst.pat list * (HsDsEnv.env * HsDsCore.texp -&gt; HsDsCore.texp)
  val <a href="#val-clauses">clauses</a> : HsDsEnv.env * occurrence list * clause list * (Core.ty -&gt; HsDsCore.texp) -&gt; HsDsCore.texp
  val <a href="#val-guardtests">guardTests</a> : bool ref
  val <a href="#val-takes">takes</a> : HsAst.pat -&gt; bool
  type <a href="#type-arm">arm</a> = (HsAst.name * HsAst.pat) list * (HsDsEnv.env * HsDsCore.texp -&gt; HsDsCore.texp)
  val <a href="#val-guarded">guarded</a> : HsDsEnv.env * occurrence list * (clause * arm list option) list * (Core.ty -&gt; HsDsCore.texp)
                -&gt; HsDsCore.texp
  val <a href="#val-pattern">pattern</a> : HsDsEnv.env * occurrence * HsAst.pat * (HsDsEnv.env -&gt; HsDsCore.texp) * HsDsCore.texp
                -&gt; HsDsCore.texp
  val <a href="#val-variables">variables</a> : HsAst.pat -&gt; HsAst.name list
  val <a href="#val-lazy">lazy</a> : HsAst.pat -&gt; bool
end
</pre>

### <a name="type-order"></a>`order`

```sml
datatype order = Report | Sestoft
```

How clauses are matched.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-report"></a>`Report` |  |  |
| <a name="con-sestoft"></a>`Sestoft` |  |  |

### <a name="val-order"></a>`order`

```sml
val order : order ref
```

[`order`](#val-order) is the order of every match: [`Report`](#con-report) unless set; rhc sets it
by `--match`, or by the level, [`Sestoft`](#con-sestoft) at `-O2` and above.

### <a name="type-occurrence"></a>`occurrence`

```sml
type occurrence = Core.atom * Core.ty
```

What is matched: an atom of Core and its type.

### <a name="type-viewer"></a>`viewer`

```sml
type viewer = HsDsEnv.env * HsAst.exp -> HsDsCore.texp
```

How the expression of a view pattern is desugared: given `env` and
the `e` of `(e -> p)`, `e` desugared in `env`, which binds the
variables the patterns before it bind.

### <a name="val-viewexp"></a>`viewExp`

```sml
val viewExp : viewer ref
```

The desugarer's [`viewer`](#type-viewer) (HsDesugar), which sets it.

### <a name="val-tupleform"></a>`tupleForm`

```sml
val tupleForm : int -> bool
```

`tupleForm n` is whether a pattern binding or a lazy pattern of `n`
variables takes the tuple form (the roadmap's D17, C).

The tuple of the variables' components is bound once, and each variable
is its selector, which the collector reduces once the tuple is
evaluated (Wadler 1987); otherwise rule (d), each variable a match of
its own.

### <a name="val-plaintuple"></a>`plainTuple`

```sml
val plainTuple : HsAst.pat -> bool
```

`plainTuple p` is whether `p` is a tuple of variables alone, whose
value is the tuple of their components already.

### <a name="val-selector"></a>`selector`

```sml
val selector : string * Core.ty * (string * Core.ty) list * int -> HsDsCore.texp
```

`selector (t, tupleTy, vs, i)` is the selector of the i-th of the
variables `vs` from `t`, the tuple of their components: its i-th field.

`vs` are Core names and types, and `tupleTy` the tuple's type.

### <a name="val-marks"></a>`marks`

```sml
val marks : string * Core.ty * (string * Core.ty) list * HsDsCore.texp -> HsDsCore.texp
```

`marks (t, tupleTy, vs, body)` is `body` after each of the selectors
`vs` of the tuple `t` is marked one for the collector (sel\_mark, the
VM's thunk\_selector).

Only those `body` names are marked: one nothing names Mid drops,
unless a mark names it.

### <a name="val-markfields"></a>`markFields`

```sml
val markFields : Core.atom * Core.ty * (int * string * Core.ty) list * HsDsCore.texp -> HsDsCore.texp
```

`markFields (a, t, fs, body)` is `body` after each selector of `fs`
is marked one for the collector, of its field of the value `a`, of type
`t`.

Each of `fs` is the field's index and the selector's Core name and
type. A selector nothing names is to be left out: Mid drops it, unless
a mark names it.

### <a name="val-onefield"></a>`oneField`

```sml
val oneField : HsAst.pat -> (string * int) option
```

`oneField p` is the constructor's Core name and the field's index where
`p`, of one variable, takes it from a field of the constructor.

`p` is a tuple, or a constructor of a data type of one constructor,
each of whose patterns is `_` but the variable (the roadmap's D17, C,
for one variable); NONE for any other.

### <a name="val-field"></a>`field`

```sml
val field : Core.atom * Core.ty * string * int -> HsDsCore.texp
```

`field (a, t, k, i)` is field `i` of the value `a`, of type `t`, which
the constructor `k` made, the type's one constructor.

### <a name="type-clause"></a>`clause`

```sml
type clause = HsAst.pat list * (HsDsEnv.env * HsDsCore.texp -> HsDsCore.texp)
```

A clause: its patterns, and its right-hand side, made in the scope of
the patterns' variables and given what to do where its guards all
fail.

### <a name="val-clauses"></a>`clauses`

```sml
val clauses : HsDsEnv.env * occurrence list * clause list * (Core.ty -> HsDsCore.texp) -> HsDsCore.texp
```

`clauses (env, occurrences, rows, failure)` matches the occurrences
against each clause of `rows` in turn.

Each pattern is matched against its occurrence; the match is the
right-hand side of the first clause that matches, or `failure t` where
none does, `t` the type of the match.

### <a name="val-guardtests"></a>`guardTests`

```sml
val guardTests : bool ref
```

[`guardTests`](#val-guardtests) is whether Sestoft's order takes a clause's arms (the
haskell2010 roadmap's D14, C): true unless set.

rhc sets it false by `--guards=opaque`, which keeps every guard in its
clause's right-hand side at every order, A's translation, the oracle
of D14's test.

### <a name="val-takes"></a>`takes`

```sml
val takes : HsAst.pat -> bool
```

`takes p` is whether Sestoft's tree takes `p` apart.

It takes a variable, `_`, `x@q`, a tuple, a list or a data type's
constructor, of such patterns; not a literal, `~q`, `n+k`, a newtype's
constructor or a record.

### <a name="type-arm"></a>`arm`

```sml
type arm = (HsAst.name * HsAst.pat) list * (HsDsEnv.env * HsDsCore.texp -> HsDsCore.texp)
```

An arm of a clause's guards, as Sestoft's tree takes them: its tests
and its right-hand side.

Each test is a variable and a pattern, and the right-hand side is made
in the scope of the clause's variables and the tests' and given what
to do where it fails. A test's variable is one the clause's patterns
bind or one a test before it in the arm binds, and its pattern one the
tree takes apart ([`takes`](#val-takes)).

### <a name="val-guarded"></a>`guarded`

```sml
val guarded : HsDsEnv.env * occurrence list * (clause * arm list option) list * (Core.ty -> HsDsCore.texp)
              -> HsDsCore.texp
```

`guarded (env, occurrences, rows, failure)` is [`clauses`](#val-clauses), each clause
with its arms or NONE.

In Sestoft's order, with [`guardTests`](#val-guardtests), a clause whose patterns the
tree takes apart and that has arms is matched as them, in turn: once
its patterns match, an arm's tests are made in order, and where each
matches the arm's right-hand side, which falls to the next arm, and
where one does not the next arm, the clause's last falling to the
next clause. The arms are to mean what the clause's own right-hand
side means, which the Report's order makes.

### <a name="val-pattern"></a>`pattern`

```sml
val pattern : HsDsEnv.env * occurrence * HsAst.pat * (HsDsEnv.env -> HsDsCore.texp) * HsDsCore.texp
              -> HsDsCore.texp
```

`pattern (env, occurrence, p, success, failure)` matches one
occurrence against `p` in the Report's way.

It is `success` in the scope of `p`'s variables where it matches, and
`failure`, an atom, where it does not.

### <a name="val-variables"></a>`variables`

```sml
val variables : HsAst.pat -> HsAst.name list
```

`variables p` is the variables `p` binds, in order, by their names in
the renamed tree.

### <a name="val-lazy"></a>`lazy`

```sml
val lazy : HsAst.pat -> bool
```

`lazy p` is whether `p` never fails and forces nothing: a variable,
`_`, `~p` and `x@p` of one of these.

---

<sub>Generated by runedoc from lib/language/haskell/match\_sig.sml; do not edit.</sub>
