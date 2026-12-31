# signature SAT_PROOF

[Propositional SAT, Pseudo-Boolean, and MaxSAT](../README.md) &rsaquo; Logic and solvers &rsaquo; **SAT_PROOF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/logic/sat/sat\_proof\_sig.sml](../../../../lib/logic/sat/sat_proof_sig.sml) |

## Synopsis

```sml
signature SAT_PROOF
structure SatProof :> SAT_PROOF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SatProof`](../str/SatProof.md) | Independent propositional refutation proof checkers and codecs. | [lib/logic/sat/sat\_proof.sml](../../../../lib/logic/sat/sat_proof.sml) |

Independent propositional refutation proof checkers and codecs.

Verifies RUP, DRAT (Deletion Resolution Asymmetric Tautology), and linear-time
LRAT refutation proofs emitted by [`SatCore`](../str/SatCore.md) and CP-SAT.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/drat_checker.h`,
`ortools/sat/lrat_checker.h`; `drat-trim`; `cake_lpr`.

## Interface

<pre>
signature SAT_PROOF =
sig
  type <a href="#type-lit">lit</a> = SatCore.lit
  type <a href="#type-clause">clause</a> = SatCore.clause
  type <a href="#type-cnf">cnf</a> = SatCore.cnf
  datatype <a href="#type-check_result">check_result</a> =
      <a href="#con-valid">Valid</a> of {<a href="#fld-valid.stepschecked">stepsChecked</a> : int}
    | <a href="#con-invalid">Invalid</a> of {<a href="#fld-invalid.stepindex">stepIndex</a> : int, <a href="#fld-invalid.reason">reason</a> : string}
  val <a href="#val-checkrup">checkRup</a> : cnf * SatCore.rup_proof -&gt; check_result
  val <a href="#val-checkdrat">checkDrat</a> : cnf * SatCore.drat_step list -&gt; check_result
  val <a href="#val-checklrat">checkLrat</a> : cnf * SatCore.lrat_step list -&gt; check_result
  val <a href="#val-parsedrat">parseDrat</a> : SatCore.limits -&gt; string -&gt; SatCore.drat_step list
  val <a href="#val-formatdrat">formatDrat</a> : SatCore.drat_step list -&gt; string
  val <a href="#val-parselrat">parseLrat</a> : SatCore.limits -&gt; string -&gt; SatCore.lrat_step list
  val <a href="#val-formatlrat">formatLrat</a> : SatCore.lrat_step list -&gt; string
end
</pre>

### <a name="type-lit"></a>`lit`

```sml
type lit = SatCore.lit
```

Signed 1-based Boolean literal shared with [`SatCore.lit`](../sig/SAT_CORE.md#type-lit).

### <a name="type-clause"></a>`clause`

```sml
type clause = SatCore.clause
```

Disjunctive clause shared with [`SatCore.clause`](../sig/SAT_CORE.md#type-clause).

### <a name="type-cnf"></a>`cnf`

```sml
type cnf = SatCore.cnf
```

Propositional CNF formula shared with [`SatCore.cnf`](../sig/SAT_CORE.md#type-cnf).

### <a name="type-check_result"></a>`check_result`

```sml
datatype check_result =
    Valid of {stepsChecked : int}
  | Invalid of {stepIndex : int, reason : string}
```

Structured verification outcome returned by proof checkers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valid"></a>`Valid` | `{stepsChecked : int}` | Proof validly derives the empty clause. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-valid.stepschecked"></a>`stepsChecked` | `int` |  |
| <a name="con-invalid"></a>`Invalid` | `{stepIndex : int, reason : string}` | First failing proof step with diagnostic. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-invalid.stepindex"></a>`stepIndex` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-invalid.reason"></a>`reason` | `string` |  |

### <a name="val-checkrup"></a>`checkRup`

```sml
val checkRup : cnf * SatCore.rup_proof -> check_result
```

`checkRup (cnf, pf)` independently verifies every RUP lemma in `pf` down to the empty clause.

**Equivalents** `Sat.verifyRupProof`.

### <a name="val-checkdrat"></a>`checkDrat`

```sml
val checkDrat : cnf * SatCore.drat_step list -> check_result
```

`checkDrat (cnf, steps)` independently verifies a DRAT addition/deletion proof against `cnf`.

Checks both RUP and asymmetric tautology (RAT) resolution conditions on every
added clause and requires derivation of the empty clause.

**Equivalents** OR-Tools `DratChecker::Check`.

### <a name="val-checklrat"></a>`checkLrat`

```sml
val checkLrat : cnf * SatCore.lrat_step list -> check_result
```

`checkLrat (cnf, steps)` verifies an indexed LRAT proof against `cnf` using explicit hints.

**Equivalents** OR-Tools `LratChecker::Check`.

### <a name="val-parsedrat"></a>`parseDrat`

```sml
val parseDrat : SatCore.limits -> string -> SatCore.drat_step list
```

`parseDrat lim text` parses ASCII DRAT proof text bounded by `lim`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`).

### <a name="val-formatdrat"></a>`formatDrat`

```sml
val formatDrat : SatCore.drat_step list -> string
```

`formatDrat steps` formats DRAT proof steps into canonical ASCII DRAT text.

### <a name="val-parselrat"></a>`parseLrat`

```sml
val parseLrat : SatCore.limits -> string -> SatCore.lrat_step list
```

`parseLrat lim text` parses ASCII LRAT proof text bounded by `lim`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`).

### <a name="val-formatlrat"></a>`formatLrat`

```sml
val formatLrat : SatCore.lrat_step list -> string
```

`formatLrat steps` formats LRAT proof steps into canonical ASCII LRAT text.

## See also

[`SAT_ERROR`](../sig/SAT_ERROR.md), [`SAT_CORE`](../sig/SAT_CORE.md)

---

<sub>Generated by runedoc from lib/logic/sat/sat\_proof\_sig.sml; do not edit.</sub>
