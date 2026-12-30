# signature THEORIES

[Logic, universal algebra, term rewriting, and unification](../README.md) &rsaquo; Logic and solvers &rsaquo; **THEORIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/logic/theories\_sig.sml](../../../../lib/logic/theories_sig.sml) |

## Synopsis

```sml
signature THEORIES
structure Theories :> THEORIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Theories`](../str/Theories.md) |  | [lib/logic/theories.sml](../../../../lib/logic/theories.sml) |

Built-in catalog of standard logic and universal algebra signatures (with
rich mixfix syntax and Unicode aliases), canonical axiom suites, and classic
finite benchmark algebras.

## Interface

<pre>
signature THEORIES =
sig
  val <a href="#val-propminimal">propMinimal</a> : {
    <a href="#fld-propminimal.sign">sign</a> : Signature.t,
    <a href="#fld-propminimal.encoding">encoding</a> : Sat.prop_encoding
  }
  val <a href="#val-propfull">propFull</a> : {
    <a href="#fld-propfull.sign">sign</a> : Signature.t,
    <a href="#fld-propfull.encoding">encoding</a> : Sat.prop_encoding
  }
  val <a href="#val-folnoeq">folNoEq</a> : {
    <a href="#fld-folnoeq.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-folnoeq.encoding">encoding</a> : Fol.ho_fol_encoding
  }
  val <a href="#val-foleq">folEq</a> : {
    <a href="#fld-foleq.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-foleq.encoding">encoding</a> : Fol.ho_fol_encoding
  }
  val <a href="#val-modalmono">modalMono</a> : {
    <a href="#fld-modalmono.sign">sign</a> : Signature.t,
    <a href="#fld-modalmono.encoding">encoding</a> : Modal.modal_encoding
  }
  val <a href="#val-modalmulti">modalMulti</a> : string list -&gt; {
    <a href="#fld-modalmulti.sign">sign</a> : Signature.t,
    <a href="#fld-modalmulti.encoding">encoding</a> : Modal.modal_encoding
  }
  val <a href="#val-hol">hol</a> : {
    <a href="#fld-hol.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-hol.propsort">propSort</a> : Signature.sort_id,
    <a href="#fld-hol.indsort">indSort</a> : Signature.sort_id
  }
  val <a href="#val-untypedlambda">untypedLambda</a> : {
    <a href="#fld-untypedlambda.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-untypedlambda.univsort">univSort</a> : Signature.sort_id
  }
  val <a href="#val-simplytypedlambda">simplyTypedLambda</a> : {
    <a href="#fld-simplytypedlambda.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-simplytypedlambda.sorta">sortA</a> : Signature.sort_id,
    <a href="#fld-simplytypedlambda.sortb">sortB</a> : Signature.sort_id,
    <a href="#fld-simplytypedlambda.sortc">sortC</a> : Signature.sort_id
  }
  val <a href="#val-skicombinators">skiCombinators</a> : {
    <a href="#fld-skicombinators.sign">sign</a> : Signature.t,
    <a href="#fld-skicombinators.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-semigroup">semigroup</a> : {
    <a href="#fld-semigroup.sign">sign</a> : Signature.t,
    <a href="#fld-semigroup.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-monoid">monoid</a> : {
    <a href="#fld-monoid.sign">sign</a> : Signature.t,
    <a href="#fld-monoid.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-group">group</a> : {
    <a href="#fld-group.sign">sign</a> : Signature.t,
    <a href="#fld-group.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-abeliangroup">abelianGroup</a> : {
    <a href="#fld-abeliangroup.sign">sign</a> : Signature.t,
    <a href="#fld-abeliangroup.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-ring">ring</a> : {
    <a href="#fld-ring.sign">sign</a> : Signature.t,
    <a href="#fld-ring.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-commutativering">commutativeRing</a> : {
    <a href="#fld-commutativering.sign">sign</a> : Signature.t,
    <a href="#fld-commutativering.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-booleanring">booleanRing</a> : {
    <a href="#fld-booleanring.sign">sign</a> : Signature.t,
    <a href="#fld-booleanring.xorsym">xorSym</a> : Signature.symbol_id,
    <a href="#fld-booleanring.andsym">andSym</a> : Signature.symbol_id,
    <a href="#fld-booleanring.zerosym">zeroSym</a> : Signature.symbol_id,
    <a href="#fld-booleanring.onesym">oneSym</a> : Signature.symbol_id,
    <a href="#fld-booleanring.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-lattice">lattice</a> : {
    <a href="#fld-lattice.sign">sign</a> : Signature.t,
    <a href="#fld-lattice.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-heytingalgebra">heytingAlgebra</a> : {
    <a href="#fld-heytingalgebra.sign">sign</a> : Signature.t,
    <a href="#fld-heytingalgebra.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-booleanalgebra">booleanAlgebra</a> : {
    <a href="#fld-booleanalgebra.sign">sign</a> : Signature.t,
    <a href="#fld-booleanalgebra.axioms">axioms</a> : (string * Term.equation) list
  }
  val <a href="#val-field">field</a> : {
    <a href="#fld-field.sign">sign</a> : Signature.t,
    <a href="#fld-field.folaxioms">folAxioms</a> : (string * Fol.formula) list
  }
  val <a href="#val-kleinfourgroup">kleinFourGroup</a> : UniversalAlgebra.finite_algebra
  val <a href="#val-symmetricgroups3">symmetricGroupS3</a> : UniversalAlgebra.finite_algebra
  val <a href="#val-boolalg2">boolAlg2</a> : UniversalAlgebra.finite_algebra
  val <a href="#val-heytingchain3">heytingChain3</a> : UniversalAlgebra.finite_algebra
  val <a href="#val-zmodn">zModN</a> : int -&gt; UniversalAlgebra.finite_algebra
end
</pre>

### <a name="val-propminimal"></a>`propMinimal`

```sml
val propMinimal : {
  sign : Signature.t,
  encoding : Sat.prop_encoding
}
```

Propositional logic minimal signature ([`not`](../../basis/sig/BOOL.md#val-not), `and`, `or`) with [`Sat.prop_encoding`](../sig/SAT.md#type-prop_encoding).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propminimal.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-propminimal.encoding"></a>`encoding` | `Sat.prop_encoding` |  |

### <a name="val-propfull"></a>`propFull`

```sml
val propFull : {
  sign : Signature.t,
  encoding : Sat.prop_encoding
}
```

Propositional logic full signature (`top`, `bot`, [`not`](../../basis/sig/BOOL.md#val-not), `and`, `or`, `xor`, `implies`, `iff`, `if _ then _ else _`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propfull.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-propfull.encoding"></a>`encoding` | `Sat.prop_encoding` |  |

### <a name="val-folnoeq"></a>`folNoEq`

```sml
val folNoEq : {
  hoSig : HoTerm.ho_sig,
  encoding : Fol.ho_fol_encoding
}
```

First-order logic without built-in equality symbol (quantified [`HoTerm.ho_sig`](../../logic-rewrite/sig/HO_TERM.md#type-ho_sig) \+ [`Fol`](../str/Fol.md) encoding).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-folnoeq.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-folnoeq.encoding"></a>`encoding` | `Fol.ho_fol_encoding` |  |

### <a name="val-foleq"></a>`folEq`

```sml
val folEq : {
  hoSig : HoTerm.ho_sig,
  encoding : Fol.ho_fol_encoding
}
```

First-order logic with built-in equality symbol (`=`) and quantifiers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foleq.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-foleq.encoding"></a>`encoding` | `Fol.ho_fol_encoding` |  |

### <a name="val-modalmono"></a>`modalMono`

```sml
val modalMono : {
  sign : Signature.t,
  encoding : Modal.modal_encoding
}
```

Mono-modal logic signature (`[] _`, `<> _`, Boolean connectives) for `K/T/D/B/K4/S4/S5`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modalmono.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-modalmono.encoding"></a>`encoding` | `Modal.modal_encoding` |  |

### <a name="val-modalmulti"></a>`modalMulti`

```sml
val modalMulti : string list -> {
  sign : Signature.t,
  encoding : Modal.modal_encoding
}
```

`modalMulti agents` builds a multi-modal mixfix signature (`[a] _`, `<a> _`) for `agents`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modalmulti.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-modalmulti.encoding"></a>`encoding` | `Modal.modal_encoding` |  |

### <a name="val-hol"></a>`hol`

```sml
val hol : {
  hoSig : HoTerm.ho_sig,
  propSort : Signature.sort_id,
  indSort : Signature.sort_id
}
```

Higher-Order Logic (Church simple type theory with [`o`](../../basis/sig/GENERAL.md#val-o), `i`, `=`, connectives, quantifiers).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hol.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-hol.propsort"></a>`propSort` | `Signature.sort_id` |  |
| <a name="fld-hol.indsort"></a>`indSort` | `Signature.sort_id` |  |

### <a name="val-untypedlambda"></a>`untypedLambda`

```sml
val untypedLambda : {
  hoSig : HoTerm.ho_sig,
  univSort : Signature.sort_id
}
```

Untyped lambda calculus signature (`lam`, curried application, single universal sort `u`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-untypedlambda.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-untypedlambda.univsort"></a>`univSort` | `Signature.sort_id` |  |

### <a name="val-simplytypedlambda"></a>`simplyTypedLambda`

```sml
val simplyTypedLambda : {
  hoSig : HoTerm.ho_sig,
  sortA : Signature.sort_id,
  sortB : Signature.sort_id,
  sortC : Signature.sort_id
}
```

Simply-typed lambda calculus base signature with base sorts `a`, `b`, `c`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simplytypedlambda.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-simplytypedlambda.sorta"></a>`sortA` | `Signature.sort_id` |  |
| <a name="fld-simplytypedlambda.sortb"></a>`sortB` | `Signature.sort_id` |  |
| <a name="fld-simplytypedlambda.sortc"></a>`sortC` | `Signature.sort_id` |  |

### <a name="val-skicombinators"></a>`skiCombinators`

```sml
val skiCombinators : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

SKI combinatory logic first-order signature and reduction equations (`S`, `K`, `I`, [`app`](../../basis/sig/LIST.md#val-app)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skicombinators.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-skicombinators.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-semigroup"></a>`semigroup`

```sml
val semigroup : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Semigroup signature (`*`, associative) and associativity axiom.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-semigroup.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-semigroup.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-monoid"></a>`monoid`

```sml
val monoid : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Monoid signature (`*`, `1`) and monoid equational axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-monoid.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-monoid.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-group"></a>`group`

```sml
val group : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Group signature (`*`, `inv`, `1`) and classic left-identity/left-inverse equational axioms.

**Example** `length (#axioms group) = 3`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-group.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-group.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-abeliangroup"></a>`abelianGroup`

```sml
val abelianGroup : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Abelian group signature (`+` marked AC1 with `0`, unary `-`) and axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abeliangroup.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-abeliangroup.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-ring"></a>`ring`

```sml
val ring : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Unital ring signature (`+`, `-`, `*`, `0`, `1`) and ring equational axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-ring.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-commutativering"></a>`commutativeRing`

```sml
val commutativeRing : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Commutative unital ring signature (`+` and `*` AC1) and axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-commutativering.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-commutativering.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-booleanring"></a>`booleanRing`

```sml
val booleanRing : {
  sign : Signature.t,
  xorSym : Signature.symbol_id,
  andSym : Signature.symbol_id,
  zeroSym : Signature.symbol_id,
  oneSym : Signature.symbol_id,
  axioms : (string * Term.equation) list
}
```

Boolean ring signature (`+` XOR, `*` AND, `0`, `1`) and Boolean-ring equational axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-booleanring.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-booleanring.xorsym"></a>`xorSym` | `Signature.symbol_id` |  |
| <a name="fld-booleanring.andsym"></a>`andSym` | `Signature.symbol_id` |  |
| <a name="fld-booleanring.zerosym"></a>`zeroSym` | `Signature.symbol_id` |  |
| <a name="fld-booleanring.onesym"></a>`oneSym` | `Signature.symbol_id` |  |
| <a name="fld-booleanring.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-lattice"></a>`lattice`

```sml
val lattice : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Bounded lattice signature (`/\`, `\/`, `0`, `1`) and lattice equational axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lattice.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-lattice.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-heytingalgebra"></a>`heytingAlgebra`

```sml
val heytingAlgebra : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Heyting algebra signature (intuitionistic logic algebra) and axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heytingalgebra.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-heytingalgebra.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-booleanalgebra"></a>`booleanAlgebra`

```sml
val booleanAlgebra : {
  sign : Signature.t,
  axioms : (string * Term.equation) list
}
```

Boolean algebra signature (`/\`, `\/`, `~`, `0`, `1`) and Huntington/Robbins axioms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-booleanalgebra.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-booleanalgebra.axioms"></a>`axioms` | `(string * Term.equation) list` |  |

### <a name="val-field"></a>`field`

```sml
val field : {
  sign : Signature.t,
  folAxioms : (string * Fol.formula) list
}
```

Field signature and FOL-with-equality axioms (`x <> 0 -> x * inv(x) = 1`, non-equational variety).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-field.folaxioms"></a>`folAxioms` | `(string * Fol.formula) list` |  |

### <a name="val-kleinfourgroup"></a>`kleinFourGroup`

```sml
val kleinFourGroup : UniversalAlgebra.finite_algebra
```

Finite benchmark algebra: Klein four-group `V4` over [`group`](#val-group).

### <a name="val-symmetricgroups3"></a>`symmetricGroupS3`

```sml
val symmetricGroupS3 : UniversalAlgebra.finite_algebra
```

Finite benchmark algebra: non-Abelian symmetric group `S3` (order 6) over [`group`](#val-group).

### <a name="val-boolalg2"></a>`boolAlg2`

```sml
val boolAlg2 : UniversalAlgebra.finite_algebra
```

Finite benchmark algebra: 2-element Boolean algebra `B2` over [`booleanAlgebra`](#val-booleanalgebra).

### <a name="val-heytingchain3"></a>`heytingChain3`

```sml
val heytingChain3 : UniversalAlgebra.finite_algebra
```

Finite benchmark algebra: 3-element Heyting chain `H3` (refutes Peirce's law / LEM).

### <a name="val-zmodn"></a>`zModN`

```sml
val zModN : int -> UniversalAlgebra.finite_algebra
```

`zModN n` builds the finite commutative ring `Z / nZ` for `n >= 2` over [`ring`](#val-ring).

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) if `n < 2`.

---

<sub>Generated by runedoc from lib/logic/theories\_sig.sml; do not edit.</sub>
