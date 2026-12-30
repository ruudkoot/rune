# signature TERM

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **TERM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/term\_sig.sml](../../../../lib/logic/rewrite/term_sig.sml) |

## Synopsis

```sml
signature TERM
structure Term :> TERM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Term`](../str/Term.md) |  | [lib/logic/rewrite/term.sml](../../../../lib/logic/rewrite/term.sml) |

Binder-free many-sorted first-order terms, positions, equations, and
substitutions for unification, rewriting, completion, and clausal ATP.

## Interface

<pre>
signature TERM =
sig
  type <a href="#type-var">var</a> = {<a href="#fld-var.name">name</a> : string, <a href="#fld-var.index">index</a> : int, <a href="#fld-var.sort">sort</a> : Signature.sort_id}
  datatype <a href="#type-t">t</a> =
      <a href="#con-var">Var</a> of var
    | <a href="#con-app">App</a> of Signature.symbol_id * t list
  type <a href="#type-equation">equation</a> = t * t
  type <a href="#type-pos">pos</a> = int list
  type <a href="#type-subst">subst</a>
  val <a href="#val-maxtermdepth">maxTermDepth</a> : int
  val <a href="#val-maxtermnodes">maxTermNodes</a> : int
  val <a href="#val-mkvar">mkVar</a> : string * Signature.sort_id -&gt; var
  val <a href="#val-mkconst">mkConst</a> : Signature.symbol_id -&gt; t
  val <a href="#val-comparevar">compareVar</a> : var * var -&gt; order
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-sortof">sortOf</a> : Signature.t * t -&gt; Signature.sort_id
  val <a href="#val-validate">validate</a> : Signature.t * t -&gt; unit
  val <a href="#val-size">size</a> : t -&gt; int
  val <a href="#val-depth">depth</a> : t -&gt; int
  val <a href="#val-vars">vars</a> : t -&gt; var list
  val <a href="#val-isground">isGround</a> : t -&gt; bool
  val <a href="#val-occurs">occurs</a> : var * t -&gt; bool
  val <a href="#val-positions">positions</a> : t -&gt; pos list
  val <a href="#val-nonvarpositions">nonVarPositions</a> : t -&gt; pos list
  val <a href="#val-subtermat">subtermAt</a> : t * pos -&gt; t
  val <a href="#val-replaceat">replaceAt</a> : t * pos * t -&gt; t
  val <a href="#val-emptysubst">emptySubst</a> : subst
  val <a href="#val-singletonsubst">singletonSubst</a> : var * t -&gt; subst
  val <a href="#val-substfromlist">substFromList</a> : (var * t) list -&gt; subst
  val <a href="#val-substtolist">substToList</a> : subst -&gt; (var * t) list
  val <a href="#val-substdomain">substDomain</a> : subst -&gt; var list
  val <a href="#val-lookupsubst">lookupSubst</a> : subst * var -&gt; t option
  val <a href="#val-extendsubst">extendSubst</a> : subst * var * t -&gt; subst
  val <a href="#val-applysubst">applySubst</a> : subst * t -&gt; t
  val <a href="#val-composesubst">composeSubst</a> : subst * subst -&gt; subst
  val <a href="#val-restrictsubst">restrictSubst</a> : subst * var list -&gt; subst
  val <a href="#val-renameapart">renameApart</a> : var list * t -&gt; t * subst
  val <a href="#val-isrenaming">isRenaming</a> : subst -&gt; bool
  val <a href="#val-variant">variant</a> : t * t -&gt; bool
end
</pre>

### <a name="type-var"></a>`var`

```sml
type var = {name : string, index : int, sort : Signature.sort_id}
```

First-order sorted variable identified by name, integer index, and sort.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-var.name"></a>`name` | `string` |  |
| <a name="fld-var.index"></a>`index` | `int` |  |
| <a name="fld-var.sort"></a>`sort` | `Signature.sort_id` |  |

### <a name="type-t"></a>`t`

```sml
datatype t =
    Var of var
  | App of Signature.symbol_id * t list
```

Binder-free many-sorted first-order term AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-var"></a>`Var` | `var` | Sorted variable. |
| <a name="con-app"></a>`App` | `Signature.symbol_id * t list` | Function or constant application `f(t1, ..., tn)`. |

### <a name="type-equation"></a>`equation`

```sml
type equation = t * t
```

Oriented or unoriented equational pair `lhs = rhs` of matching sorts.

### <a name="type-pos"></a>`pos`

```sml
type pos = int list
```

Tree position as a 0-based child index path from the root (`[]` is root).

### <a name="type-subst"></a>`subst`

```sml
type subst
```

Finite deterministic mapping from [`var`](#type-var) to [`t`](#type-t).

### <a name="val-maxtermdepth"></a>`maxTermDepth`

```sml
val maxTermDepth : int
```

Maximum nesting depth permitted in validated terms (`512`).

### <a name="val-maxtermnodes"></a>`maxTermNodes`

```sml
val maxTermNodes : int
```

Maximum total node count permitted in validated terms (`200000`).

### <a name="val-mkvar"></a>`mkVar`

```sml
val mkVar : string * Signature.sort_id -> var
```

`mkVar (name, sort)` builds a variable with index `0` and sort `sort`.

**Example** `let val (_, i) = Signature.addSort (Signature.empty, "i") val v = mkVar ("x", i) in #index v = 0 end`

### <a name="val-mkconst"></a>`mkConst`

```sml
val mkConst : Signature.symbol_id -> t
```

`mkConst sym` builds a nullary constant application `App (sym, [])`.

### <a name="val-comparevar"></a>`compareVar`

```sml
val compareVar : var * var -> order
```

`compareVar (a, b)` defines a deterministic total order on [`var`](#type-var).

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` defines a deterministic total order on [`t`](#type-t).

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (a, b)` tests structural equality of two first-order terms.

### <a name="val-sortof"></a>`sortOf`

```sml
val sortOf : Signature.t * t -> Signature.sort_id
```

`sortOf (sig0, tm)` checks well-sortedness of `tm` under `sig0` and returns its result sort.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) on arity/sort mismatch or depth/node-cap violation.

### <a name="val-validate"></a>`validate`

```sml
val validate : Signature.t * t -> unit
```

`validate (sig0, tm)` verifies well-sortedness and DoS depth/node bounds for `tm`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `tm` is ill-sorted or exceeds resource limits.

### <a name="val-size"></a>`size`

```sml
val size : t -> int
```

`size tm` returns the total number of variable and application nodes in `tm`.

**Example** `let val (_, i) = Signature.addSort (Signature.empty, "i") in size (Var (mkVar ("x", i))) = 1 end`

### <a name="val-depth"></a>`depth`

```sml
val depth : t -> int
```

`depth tm` returns the maximum root-to-leaf nesting depth of `tm`.

### <a name="val-vars"></a>`vars`

```sml
val vars : t -> var list
```

`vars tm` returns all distinct variables occurring in `tm` in sorted order.

### <a name="val-isground"></a>`isGround`

```sml
val isGround : t -> bool
```

`isGround tm` returns `true` iff `tm` contains no variables.

### <a name="val-occurs"></a>`occurs`

```sml
val occurs : var * t -> bool
```

`occurs (v, tm)` returns `true` iff variable `v` occurs anywhere inside `tm`.

### <a name="val-positions"></a>`positions`

```sml
val positions : t -> pos list
```

`positions tm` returns all valid tree positions of `tm` in preorder.

### <a name="val-nonvarpositions"></a>`nonVarPositions`

```sml
val nonVarPositions : t -> pos list
```

`nonVarPositions tm` returns all non-variable tree positions of `tm` in preorder.

### <a name="val-subtermat"></a>`subtermAt`

```sml
val subtermAt : t * pos -> t
```

`subtermAt (tm, p)` retrieves the subterm at position `p`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `p` is out of bounds.

### <a name="val-replaceat"></a>`replaceAt`

```sml
val replaceAt : t * pos * t -> t
```

`replaceAt (tm, p, replacement)` replaces the subterm at `p` with `replacement`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `p` is out of bounds.

### <a name="val-emptysubst"></a>`emptySubst`

```sml
val emptySubst : subst
```

The empty identity substitution.

### <a name="val-singletonsubst"></a>`singletonSubst`

```sml
val singletonSubst : var * t -> subst
```

`singletonSubst (v, tm)` builds a substitution mapping `v` to `tm`.

### <a name="val-substfromlist"></a>`substFromList`

```sml
val substFromList : (var * t) list -> subst
```

`substFromList bindings` builds a substitution from `(var * t)` pairs.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) on duplicate distinct bindings for the same variable.

### <a name="val-substtolist"></a>`substToList`

```sml
val substToList : subst -> (var * t) list
```

`substToList sub` returns the canonical sorted binding list of `sub`.

### <a name="val-substdomain"></a>`substDomain`

```sml
val substDomain : subst -> var list
```

`substDomain sub` returns the sorted list of variables bound by `sub`.

### <a name="val-lookupsubst"></a>`lookupSubst`

```sml
val lookupSubst : subst * var -> t option
```

`lookupSubst (sub, v)` returns `SOME tm` if `v` is bound in `sub`.

### <a name="val-extendsubst"></a>`extendSubst`

```sml
val extendSubst : subst * var * t -> subst
```

`extendSubst (sub, v, tm)` inserts or updates `v |-> tm` in `sub`.

### <a name="val-applysubst"></a>`applySubst`

```sml
val applySubst : subst * t -> t
```

`applySubst (sub, tm)` applies `sub` simultaneously to all variables in `tm`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if the result exceeds [`maxTermNodes`](#val-maxtermnodes) or [`maxTermDepth`](#val-maxtermdepth).

### <a name="val-composesubst"></a>`composeSubst`

```sml
val composeSubst : subst * subst -> subst
```

`composeSubst (s2, s1)` computes `s2 o s1` such that `apply (s2 o s1, t) = apply (s2, apply (s1, t))`.

### <a name="val-restrictsubst"></a>`restrictSubst`

```sml
val restrictSubst : subst * var list -> subst
```

`restrictSubst (sub, vs)` restricts `sub` to bindings whose variable is in `vs`.

### <a name="val-renameapart"></a>`renameApart`

```sml
val renameApart : var list * t -> t * subst
```

`renameApart (avoidVars, tm)` renames all variables in `tm` disjoint from `avoidVars`.

### <a name="val-isrenaming"></a>`isRenaming`

```sml
val isRenaming : subst -> bool
```

`isRenaming sub` returns `true` iff `sub` is a bijective variable-to-variable map.

### <a name="val-variant"></a>`variant`

```sml
val variant : t * t -> bool
```

`variant (a, b)` returns `true` iff `a` and `b` are equal up to bijective variable renaming.

---

<sub>Generated by runedoc from lib/logic/rewrite/term\_sig.sml; do not edit.</sub>
