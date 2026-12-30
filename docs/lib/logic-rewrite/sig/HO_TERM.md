# signature HO_TERM

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **HO_TERM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/ho\_term\_sig.sml](../../../../lib/logic/rewrite/ho_term_sig.sml) |

## Synopsis

```sml
signature HO_TERM
structure HoTerm :> HO_TERM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HoTerm`](../str/HoTerm.md) |  | [lib/logic/rewrite/ho\_term.sml](../../../../lib/logic/rewrite/ho_term.sml) |

Simply-typed higher-order signatures and locally nameless lambda terms
supporting HOL, quantified FOL, lambda calculus, beta-eta normalization,
and lossless embeddings from binder-free first-order terms.

## Interface

<pre>
signature HO_TERM =
sig
  datatype <a href="#type-ty">ty</a> =
      <a href="#con-base">Base</a> of Signature.sort_id
    | <a href="#con-arrow">Arrow</a> of ty * ty
  eqtype <a href="#type-ho_sym_id">ho_sym_id</a>
  type <a href="#type-ho_var">ho_var</a> = {<a href="#fld-ho_var.name">name</a> : string, <a href="#fld-ho_var.index">index</a> : int, <a href="#fld-ho_var.ty">ty</a> : ty}
  type <a href="#type-meta_var">meta_var</a> = {<a href="#fld-meta_var.name">name</a> : string, <a href="#fld-meta_var.index">index</a> : int, <a href="#fld-meta_var.ty">ty</a> : ty}
  type <a href="#type-binder_spec">binder_spec</a> = {
    <a href="#fld-binder_spec.keyword">keyword</a> : string,
    <a href="#fld-binder_spec.unicodekeyword">unicodeKeyword</a> : string option,
    <a href="#fld-binder_spec.separator">separator</a> : string,
    <a href="#fld-binder_spec.precedence">precedence</a> : int
  }
  type <a href="#type-ho_sym_info">ho_sym_info</a> = {
    <a href="#fld-ho_sym_info.id">id</a> : ho_sym_id,
    <a href="#fld-ho_sym_info.name">name</a> : string,
    <a href="#fld-ho_sym_info.ty">ty</a> : ty,
    <a href="#fld-ho_sym_info.syntax">syntax</a> : Signature.syntax_spec option,
    <a href="#fld-ho_sym_info.binder">binder</a> : binder_spec option
  }
  type <a href="#type-ho_sig">ho_sig</a>
  datatype <a href="#type-t">t</a> =
      <a href="#con-bound">Bound</a> of int
    | <a href="#con-free">Free</a> of ho_var
    | <a href="#con-meta">Meta</a> of meta_var
    | <a href="#con-const">Const</a> of ho_sym_id
    | <a href="#con-lam">Lam</a> of string * ty * t
    | <a href="#con-app">App</a> of t * t
  type <a href="#type-meta_subst">meta_subst</a>
  val <a href="#val-maxbetasteps">maxBetaSteps</a> : int
  val <a href="#val-mkarrow">mkArrow</a> : ty list * ty -&gt; ty
  val <a href="#val-splitarrow">splitArrow</a> : ty -&gt; ty list * ty
  val <a href="#val-comparety">compareTy</a> : ty * ty -&gt; order
  val <a href="#val-fromfosig">fromFoSig</a> : Signature.t -&gt; ho_sig
  val <a href="#val-fosig">foSig</a> : ho_sig -&gt; Signature.t
  val <a href="#val-addsort">addSort</a> : ho_sig * string -&gt; ho_sig * Signature.sort_id
  val <a href="#val-addconst">addConst</a> : ho_sig * {
    <a href="#fld-addconst.name">name</a> : string,
    <a href="#fld-addconst.ty">ty</a> : ty,
    <a href="#fld-addconst.syntax">syntax</a> : Signature.syntax_spec option,
    <a href="#fld-addconst.binder">binder</a> : binder_spec option
  } -&gt; ho_sig * ho_sym_id
  val <a href="#val-findconst">findConst</a> : ho_sig * string -&gt; ho_sym_id option
  val <a href="#val-requireconst">requireConst</a> : ho_sig * string -&gt; ho_sym_id
  val <a href="#val-constinfo">constInfo</a> : ho_sig * ho_sym_id -&gt; ho_sym_info
  val <a href="#val-consts">consts</a> : ho_sig -&gt; ho_sym_id list
  val <a href="#val-comparesym">compareSym</a> : ho_sym_id * ho_sym_id -&gt; order
  val <a href="#val-comparevar">compareVar</a> : ho_var * ho_var -&gt; order
  val <a href="#val-comparemeta">compareMeta</a> : meta_var * meta_var -&gt; order
  val <a href="#val-mkapp">mkApp</a> : t * t list -&gt; t
  val <a href="#val-stripapp">stripApp</a> : t -&gt; t * t list
  val <a href="#val-mklam">mkLam</a> : ho_var list * t -&gt; t
  val <a href="#val-openterm">openTerm</a> : t * t -&gt; t
  val <a href="#val-closeterm">closeTerm</a> : ho_var * t -&gt; t
  val <a href="#val-alphaequal">alphaEqual</a> : t * t -&gt; bool
  val <a href="#val-typeof">typeOf</a> : ho_sig * t -&gt; ty
  val <a href="#val-freevars">freeVars</a> : t -&gt; ho_var list
  val <a href="#val-metavars">metaVars</a> : t -&gt; meta_var list
  val <a href="#val-substfree">substFree</a> : ho_var * t * t -&gt; t
  val <a href="#val-emptymetasubst">emptyMetaSubst</a> : meta_subst
  val <a href="#val-extendmetasubst">extendMetaSubst</a> : meta_subst * meta_var * t -&gt; meta_subst
  val <a href="#val-lookupmetasubst">lookupMetaSubst</a> : meta_subst * meta_var -&gt; t option
  val <a href="#val-metasubsttolist">metaSubstToList</a> : meta_subst -&gt; (meta_var * t) list
  val <a href="#val-applymetasubst">applyMetaSubst</a> : meta_subst * t -&gt; t
  val <a href="#val-composemetasubst">composeMetaSubst</a> : meta_subst * meta_subst -&gt; meta_subst
  val <a href="#val-betanormalize">betaNormalize</a> : {<a href="#fld-betanormalize.maxsteps">maxSteps</a> : int} -&gt; t -&gt; t
  val <a href="#val-betaetanormalize">betaEtaNormalize</a> : {<a href="#fld-betaetanormalize.maxsteps">maxSteps</a> : int} -&gt; ho_sig * t -&gt; t
  val <a href="#val-fromfoterm">fromFoTerm</a> : ho_sig * Term.t -&gt; t
  val <a href="#val-tofoterm">toFoTerm</a> : ho_sig * t -&gt; Term.t option
end
</pre>

### <a name="type-ty"></a>`ty`

```sml
datatype ty =
    Base of Signature.sort_id
  | Arrow of ty * ty
```

Church simple type built over first-order base sorts and function arrows.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-base"></a>`Base` | `Signature.sort_id` | Base sort type (e.g. individuals `i` or booleans `o`). |
| <a name="con-arrow"></a>`Arrow` | `ty * ty` | Right-associative function type `a -> b`. |

### <a name="type-ho_sym_id"></a>`ho_sym_id`

```sml
eqtype ho_sym_id
```

Opaque higher-order constant symbol identifier.

### <a name="type-ho_var"></a>`ho_var`

```sml
type ho_var = {name : string, index : int, ty : ty}
```

Free variable carrying display name, index, and simple type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ho_var.name"></a>`name` | `string` |  |
| <a name="fld-ho_var.index"></a>`index` | `int` |  |
| <a name="fld-ho_var.ty"></a>`ty` | `ty` |  |

### <a name="type-meta_var"></a>`meta_var`

```sml
type meta_var = {name : string, index : int, ty : ty}
```

Metavariable (logic unification variable) for higher-order pattern unification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meta_var.name"></a>`name` | `string` |  |
| <a name="fld-meta_var.index"></a>`index` | `int` |  |
| <a name="fld-meta_var.ty"></a>`ty` | `ty` |  |

### <a name="type-binder_spec"></a>`binder_spec`

```sml
type binder_spec = {
  keyword : string,
  unicodeKeyword : string option,
  separator : string,
  precedence : int
}
```

Concrete binder notation specification (e.g. `forall x : i. P x`, `\x. t`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binder_spec.keyword"></a>`keyword` | `string` |  |
| <a name="fld-binder_spec.unicodekeyword"></a>`unicodeKeyword` | `string option` |  |
| <a name="fld-binder_spec.separator"></a>`separator` | `string` |  |
| <a name="fld-binder_spec.precedence"></a>`precedence` | `int` |  |

### <a name="type-ho_sym_info"></a>`ho_sym_info`

```sml
type ho_sym_info = {
  id : ho_sym_id,
  name : string,
  ty : ty,
  syntax : Signature.syntax_spec option,
  binder : binder_spec option
}
```

Immutable declaration metadata for one higher-order constant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ho_sym_info.id"></a>`id` | `ho_sym_id` |  |
| <a name="fld-ho_sym_info.name"></a>`name` | `string` |  |
| <a name="fld-ho_sym_info.ty"></a>`ty` | `ty` |  |
| <a name="fld-ho_sym_info.syntax"></a>`syntax` | `Signature.syntax_spec option` |  |
| <a name="fld-ho_sym_info.binder"></a>`binder` | `binder_spec option` |  |

### <a name="type-ho_sig"></a>`ho_sig`

```sml
type ho_sig
```

Immutable simply-typed higher-order signature extending a base [`Signature.t`](../sig/SIGNATURE.md#type-t).

### <a name="type-t"></a>`t`

```sml
datatype t =
    Bound of int
  | Free of ho_var
  | Meta of meta_var
  | Const of ho_sym_id
  | Lam of string * ty * t
  | App of t * t
```

Locally nameless higher-order term (de Bruijn indices for bound vars, named free/meta vars).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bound"></a>`Bound` | `int` | Locally bound de Bruijn index (`0` \= innermost lambda). |
| <a name="con-free"></a>`Free` | `ho_var` | Named free variable. |
| <a name="con-meta"></a>`Meta` | `meta_var` | Logic metavariable solved by higher-order unification. |
| <a name="con-const"></a>`Const` | `ho_sym_id` | Declared higher-order constant. |
| <a name="con-lam"></a>`Lam` | `string * ty * t` | Lambda abstraction carrying hint name, domain type, body. |
| <a name="con-app"></a>`App` | `t * t` | Curried higher-order application `f x`. |

### <a name="type-meta_subst"></a>`meta_subst`

```sml
type meta_subst
```

Finite substitution over metavariables (`meta_var |-> t`).

### <a name="val-maxbetasteps"></a>`maxBetaSteps`

```sml
val maxBetaSteps : int
```

Maximum beta-reduction steps allowed in a single normalization call (`200000`).

### <a name="val-mkarrow"></a>`mkArrow`

```sml
val mkArrow : ty list * ty -> ty
```

`mkArrow (args, res)` folds `args` right-associatively into `a1 -> ... -> an -> res`.

**Example** `let val (_, i) = Signature.addSort (Signature.empty, "i") in mkArrow ([Base i], Base i) = Arrow (Base i, Base i) end`

### <a name="val-splitarrow"></a>`splitArrow`

```sml
val splitArrow : ty -> ty list * ty
```

`splitArrow ty` splits a curried arrow type into `(argTypes, finalResultType)`.

### <a name="val-comparety"></a>`compareTy`

```sml
val compareTy : ty * ty -> order
```

`compareTy (a, b)` defines a deterministic total order on [`ty`](#type-ty).

### <a name="val-fromfosig"></a>`fromFoSig`

```sml
val fromFoSig : Signature.t -> ho_sig
```

`fromFoSig foSig` lifts every sort and first-order symbol of `foSig` into a [`ho_sig`](#type-ho_sig).

### <a name="val-fosig"></a>`foSig`

```sml
val foSig : ho_sig -> Signature.t
```

`foSig hs` returns the underlying first-order base signature of `hs`.

### <a name="val-addsort"></a>`addSort`

```sml
val addSort : ho_sig * string -> ho_sig * Signature.sort_id
```

`addSort (hs, name)` adds a new base sort to `hs`.

### <a name="val-addconst"></a>`addConst`

```sml
val addConst : ho_sig * {
  name : string,
  ty : ty,
  syntax : Signature.syntax_spec option,
  binder : binder_spec option
} -> ho_sig * ho_sym_id
```

`addConst (hs, spec)` declares a higher-order constant with optional mixfix or binder syntax.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) on duplicate name, unknown sort, or invalid binder type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addconst.name"></a>`name` | `string` |  |
| <a name="fld-addconst.ty"></a>`ty` | `ty` |  |
| <a name="fld-addconst.syntax"></a>`syntax` | `Signature.syntax_spec option` |  |
| <a name="fld-addconst.binder"></a>`binder` | `binder_spec option` |  |

### <a name="val-findconst"></a>`findConst`

```sml
val findConst : ho_sig * string -> ho_sym_id option
```

`findConst (hs, name)` looks up a higher-order constant by name.

### <a name="val-requireconst"></a>`requireConst`

```sml
val requireConst : ho_sig * string -> ho_sym_id
```

`requireConst (hs, name)` returns the [`ho_sym_id`](#type-ho_sym_id) for `name` or raises [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror).

### <a name="val-constinfo"></a>`constInfo`

```sml
val constInfo : ho_sig * ho_sym_id -> ho_sym_info
```

`constInfo (hs, id)` returns the declaration metadata of `id`.

### <a name="val-consts"></a>`consts`

```sml
val consts : ho_sig -> ho_sym_id list
```

`consts hs` returns all declared higher-order constants in declaration order.

### <a name="val-comparesym"></a>`compareSym`

```sml
val compareSym : ho_sym_id * ho_sym_id -> order
```

`compareSym (a, b)` defines a deterministic total order on [`ho_sym_id`](#type-ho_sym_id).

### <a name="val-comparevar"></a>`compareVar`

```sml
val compareVar : ho_var * ho_var -> order
```

`compareVar (a, b)` defines a deterministic total order on [`ho_var`](#type-ho_var).

### <a name="val-comparemeta"></a>`compareMeta`

```sml
val compareMeta : meta_var * meta_var -> order
```

`compareMeta (a, b)` defines a deterministic total order on [`meta_var`](#type-meta_var).

### <a name="val-mkapp"></a>`mkApp`

```sml
val mkApp : t * t list -> t
```

`mkApp (head, args)` builds left-associated curried application `((head a1) ... an)`.

### <a name="val-stripapp"></a>`stripApp`

```sml
val stripApp : t -> t * t list
```

`stripApp tm` decomposes left-associated applications into `(head, args)`.

### <a name="val-mklam"></a>`mkLam`

```sml
val mkLam : ho_var list * t -> t
```

`mkLam (binders, body)` abstracts free variables `binders` into nested [`Lam`](#con-lam) nodes.

### <a name="val-openterm"></a>`openTerm`

```sml
val openTerm : t * t -> t
```

`openTerm (body, replacement)` replaces dangling `Bound 0` in `body` with `replacement`.

### <a name="val-closeterm"></a>`closeTerm`

```sml
val closeTerm : ho_var * t -> t
```

`closeTerm (v, body)` abstracts free variable `v` in `body` into `Bound 0`.

### <a name="val-alphaequal"></a>`alphaEqual`

```sml
val alphaEqual : t * t -> bool
```

`alphaEqual (a, b)` tests alpha-equivalence ignoring lambda binder display hints.

**Example** `let val (_, i) = Signature.addSort (Signature.empty, "i") in alphaEqual (Lam ("x", Base i, Bound 0), Lam ("y", Base i, Bound 0)) end`

### <a name="val-typeof"></a>`typeOf`

```sml
val typeOf : ho_sig * t -> ty
```

`typeOf (hs, tm)` checks simple well-typedness and local closure of `tm` under `hs`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) on type mismatch, dangling [`Bound`](#con-bound), or depth/size overflow.

### <a name="val-freevars"></a>`freeVars`

```sml
val freeVars : t -> ho_var list
```

`freeVars tm` returns sorted distinct free variables of `tm`.

### <a name="val-metavars"></a>`metaVars`

```sml
val metaVars : t -> meta_var list
```

`metaVars tm` returns sorted distinct metavariables of `tm`.

### <a name="val-substfree"></a>`substFree`

```sml
val substFree : ho_var * t * t -> t
```

`substFree (v, replacement, tm)` performs capture-avoiding substitution `[v := replacement] tm`.

### <a name="val-emptymetasubst"></a>`emptyMetaSubst`

```sml
val emptyMetaSubst : meta_subst
```

The empty metavariable substitution.

### <a name="val-extendmetasubst"></a>`extendMetaSubst`

```sml
val extendMetaSubst : meta_subst * meta_var * t -> meta_subst
```

`extendMetaSubst (sub, mv, tm)` adds `mv |-> tm` to `sub`.

### <a name="val-lookupmetasubst"></a>`lookupMetaSubst`

```sml
val lookupMetaSubst : meta_subst * meta_var -> t option
```

`lookupMetaSubst (sub, mv)` looks up `mv` in `sub`.

### <a name="val-metasubsttolist"></a>`metaSubstToList`

```sml
val metaSubstToList : meta_subst -> (meta_var * t) list
```

`metaSubstToList sub` returns the canonical sorted binding list of `sub`.

### <a name="val-applymetasubst"></a>`applyMetaSubst`

```sml
val applyMetaSubst : meta_subst * t -> t
```

`applyMetaSubst (sub, tm)` applies `sub` to all metavariables in `tm`.

### <a name="val-composemetasubst"></a>`composeMetaSubst`

```sml
val composeMetaSubst : meta_subst * meta_subst -> meta_subst
```

`composeMetaSubst (s2, s1)` computes `s2 o s1` over metavariables.

### <a name="val-betanormalize"></a>`betaNormalize`

```sml
val betaNormalize : {maxSteps : int} -> t -> t
```

`betaNormalize {maxSteps} tm` reduces beta-redexes to normal form within `maxSteps`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `maxSteps` or node limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betanormalize.maxsteps"></a>`maxSteps` | `int` |  |

### <a name="val-betaetanormalize"></a>`betaEtaNormalize`

```sml
val betaEtaNormalize : {maxSteps : int} -> ho_sig * t -> t
```

`betaEtaNormalize {maxSteps} (hs, tm)` computes the long/short beta-eta normal form of `tm`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `tm` is ill-typed or exceeds `maxSteps`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betaetanormalize.maxsteps"></a>`maxSteps` | `int` |  |

### <a name="val-fromfoterm"></a>`fromFoTerm`

```sml
val fromFoTerm : ho_sig * Term.t -> t
```

`fromFoTerm (hs, tm)` losslessly embeds a first-order [`Term.t`](../sig/TERM.md#type-t) into [`HoTerm.t`](#type-t).

### <a name="val-tofoterm"></a>`toFoTerm`

```sml
val toFoTerm : ho_sig * t -> Term.t option
```

`toFoTerm (hs, tm)` projects a binder-free first-order [`HoTerm.t`](#type-t) back to `Term.t option`.

---

<sub>Generated by runedoc from lib/logic/rewrite/ho\_term\_sig.sml; do not edit.</sub>
