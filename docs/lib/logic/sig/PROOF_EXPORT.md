# signature PROOF_EXPORT

[Logic, universal algebra, term rewriting, and unification](../README.md) &rsaquo; Logic and solvers &rsaquo; **PROOF_EXPORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/logic/proof\_export\_sig.sml](../../../../lib/logic/proof_export_sig.sml) |

## Synopsis

```sml
signature PROOF_EXPORT
structure ProofExport :> PROOF_EXPORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ProofExport`](../str/ProofExport.md) |  | [lib/logic/proof\_export.sml](../../../../lib/logic/proof_export.sml) |

Pure-text proof and graph exporters: Rocq / Coq 9.3.0 `.v` proof scripts
for equational, rewrite, propositional, and lambda proofs, plus Graphviz DOT
diagrams for FOL refutations, Kripke models, ROBDDs, and congruence graphs.

## Interface

<pre>
signature PROOF_EXPORT =
sig
  val <a href="#val-birkhofftorocq">birkhoffToRocq</a> : {
    <a href="#fld-birkhofftorocq.theoremname">theoremName</a> : string,
    <a href="#fld-birkhofftorocq.sign">sign</a> : Signature.t,
    <a href="#fld-birkhofftorocq.axioms">axioms</a> : (string * Term.equation) list,
    <a href="#fld-birkhofftorocq.proof">proof</a> : UniversalAlgebra.birkhoff_proof
  } -&gt; string
  val <a href="#val-rewritetorocq">rewriteToRocq</a> : {
    <a href="#fld-rewritetorocq.theoremname">theoremName</a> : string,
    <a href="#fld-rewritetorocq.trs">trs</a> : Rewrite.trs,
    <a href="#fld-rewritetorocq.proof">proof</a> : Rewrite.rewrite_proof
  } -&gt; string
  val <a href="#val-eqprooftorocq">eqProofToRocq</a> : {
    <a href="#fld-eqprooftorocq.theoremname">theoremName</a> : string,
    <a href="#fld-eqprooftorocq.sign">sign</a> : Signature.t,
    <a href="#fld-eqprooftorocq.rules">rules</a> : Rewrite.rule list,
    <a href="#fld-eqprooftorocq.unorientable">unorientable</a> : Term.equation list,
    <a href="#fld-eqprooftorocq.proof">proof</a> : Completion.eq_proof
  } -&gt; string
  val <a href="#val-satruptorocq">satRupToRocq</a> : {
    <a href="#fld-satruptorocq.theoremname">theoremName</a> : string,
    <a href="#fld-satruptorocq.cnf">cnf</a> : Sat.cnf,
    <a href="#fld-satruptorocq.proof">proof</a> : Sat.rup_proof
  } -&gt; string
  val <a href="#val-hobetaetatorocq">hoBetaEtaToRocq</a> : {
    <a href="#fld-hobetaetatorocq.theoremname">theoremName</a> : string,
    <a href="#fld-hobetaetatorocq.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-hobetaetatorocq.lhs">lhs</a> : HoTerm.t,
    <a href="#fld-hobetaetatorocq.rhs">rhs</a> : HoTerm.t
  } -&gt; string
  val <a href="#val-folprooftodot">folProofToDot</a> : Signature.t * Fol.refutation_proof -&gt; string
  val <a href="#val-kripkemodeltodot">kripkeModelToDot</a> : Modal.kripke_model -&gt; string
  val <a href="#val-bddtodot">bddToDot</a> : Bdd.manager * (int * string) list * Bdd.node -&gt; string
  val <a href="#val-rewriteprooftodot">rewriteProofToDot</a> : Signature.t * Rewrite.rewrite_proof -&gt; string
end
</pre>

### <a name="val-birkhofftorocq"></a>`birkhoffToRocq`

```sml
val birkhoffToRocq : {
  theoremName : string,
  sign : Signature.t,
  axioms : (string * Term.equation) list,
  proof : UniversalAlgebra.birkhoff_proof
} -> string
```

`birkhoffToRocq spec` emits a self-contained Rocq/Coq 9.3.0 `.v` file checking `#proof spec`.

The emitted `.v` script compiles directly with `coqc` without external Coq libraries.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) val v = birkhoffToRocq {theoremName = "id_refl", sign = s, axioms = [], proof = UniversalAlgebra.BRefl x} in String.isSubstring "Theorem id_refl" v end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-birkhofftorocq.theoremname"></a>`theoremName` | `string` |  |
| <a name="fld-birkhofftorocq.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-birkhofftorocq.axioms"></a>`axioms` | `(string * Term.equation) list` |  |
| <a name="fld-birkhofftorocq.proof"></a>`proof` | `UniversalAlgebra.birkhoff_proof` |  |

### <a name="val-rewritetorocq"></a>`rewriteToRocq`

```sml
val rewriteToRocq : {
  theoremName : string,
  trs : Rewrite.trs,
  proof : Rewrite.rewrite_proof
} -> string
```

`rewriteToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a [`Rewrite.rewrite_proof`](../../logic-rewrite/sig/REWRITE.md#type-rewrite_proof).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rewritetorocq.theoremname"></a>`theoremName` | `string` |  |
| <a name="fld-rewritetorocq.trs"></a>`trs` | `Rewrite.trs` |  |
| <a name="fld-rewritetorocq.proof"></a>`proof` | `Rewrite.rewrite_proof` |  |

### <a name="val-eqprooftorocq"></a>`eqProofToRocq`

```sml
val eqProofToRocq : {
  theoremName : string,
  sign : Signature.t,
  rules : Rewrite.rule list,
  unorientable : Term.equation list,
  proof : Completion.eq_proof
} -> string
```

`eqProofToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a [`Completion.eq_proof`](../../logic-rewrite/sig/COMPLETION.md#type-eq_proof).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eqprooftorocq.theoremname"></a>`theoremName` | `string` |  |
| <a name="fld-eqprooftorocq.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-eqprooftorocq.rules"></a>`rules` | `Rewrite.rule list` |  |
| <a name="fld-eqprooftorocq.unorientable"></a>`unorientable` | `Term.equation list` |  |
| <a name="fld-eqprooftorocq.proof"></a>`proof` | `Completion.eq_proof` |  |

### <a name="val-satruptorocq"></a>`satRupToRocq`

```sml
val satRupToRocq : {
  theoremName : string,
  cnf : Sat.cnf,
  proof : Sat.rup_proof
} -> string
```

`satRupToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a propositional RUP refutation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-satruptorocq.theoremname"></a>`theoremName` | `string` |  |
| <a name="fld-satruptorocq.cnf"></a>`cnf` | `Sat.cnf` |  |
| <a name="fld-satruptorocq.proof"></a>`proof` | `Sat.rup_proof` |  |

### <a name="val-hobetaetatorocq"></a>`hoBetaEtaToRocq`

```sml
val hoBetaEtaToRocq : {
  theoremName : string,
  hoSig : HoTerm.ho_sig,
  lhs : HoTerm.t,
  rhs : HoTerm.t
} -> string
```

`hoBetaEtaToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof verifying beta-eta equality of `lhs` and `rhs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hobetaetatorocq.theoremname"></a>`theoremName` | `string` |  |
| <a name="fld-hobetaetatorocq.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-hobetaetatorocq.lhs"></a>`lhs` | `HoTerm.t` |  |
| <a name="fld-hobetaetatorocq.rhs"></a>`rhs` | `HoTerm.t` |  |

### <a name="val-folprooftodot"></a>`folProofToDot`

```sml
val folProofToDot : Signature.t * Fol.refutation_proof -> string
```

`folProofToDot (sig0, pf)` renders a [`Fol.refutation_proof`](../sig/FOL.md#type-refutation_proof) derivation DAG in Graphviz DOT format.

### <a name="val-kripkemodeltodot"></a>`kripkeModelToDot`

```sml
val kripkeModelToDot : Modal.kripke_model -> string
```

`kripkeModelToDot model` renders a finite [`Modal.kripke_model`](../sig/MODAL.md#type-kripke_model) as a labelled Graphviz DOT graph.

### <a name="val-bddtodot"></a>`bddToDot`

```sml
val bddToDot : Bdd.manager * (int * string) list * Bdd.node -> string
```

`bddToDot (mgr, varNames, root)` renders a canonical ROBDD subgraph rooted at `root` in DOT format.

### <a name="val-rewriteprooftodot"></a>`rewriteProofToDot`

```sml
val rewriteProofToDot : Signature.t * Rewrite.rewrite_proof -> string
```

`rewriteProofToDot (sig0, pf)` renders a rewrite reduction chain in Graphviz DOT format.

---

<sub>Generated by runedoc from lib/logic/proof\_export\_sig.sml; do not edit.</sub>
