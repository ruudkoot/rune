# signature SAT_CORE

[Propositional SAT, Pseudo-Boolean, and MaxSAT](../README.md) &rsaquo; Logic and solvers &rsaquo; **SAT_CORE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/logic/sat/sat\_core\_sig.sml](../../../../lib/logic/sat/sat_core_sig.sml) |

## Synopsis

```sml
signature SAT_CORE
structure SatCore :> SAT_CORE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SatCore`](../str/SatCore.md) | Pure zero-BDD CDCL propositional SAT solver core extracted from `lib/logic`. | [lib/logic/sat/sat\_core.sml](../../../../lib/logic/sat/sat_core.sml) |

Pure zero-BDD CDCL propositional SAT solver core extracted from `lib/logic`.

Provides 2-watched literals, 1-UIP conflict learning, VSIDS/EVSIDS, Luby and
Glucose LBD restarts, incremental assumption solving, UNSAT core extraction,
inprocessing (probing, vivification, subsumption, BVE), RUP/DRAT/LRAT proof
logging, and bounded DIMACS CNF codecs.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/sat_solver.h`,
`sat_inprocessing.h`, `vivification.h`, `sat_sweeping.h`, `sat_cnf_reader.h`;
MiniSat / CaDiCaL / Glucose.

## Interface

<pre>
signature SAT_CORE =
sig
  type <a href="#type-lit">lit</a> = int
  type <a href="#type-clause">clause</a> = lit vector
  type <a href="#type-cnf">cnf</a> = {<a href="#fld-cnf.numvars">numVars</a> : int, <a href="#fld-cnf.clauses">clauses</a> : clause vector}
  type <a href="#type-model">model</a> = (int * bool) list
  type <a href="#type-rup_proof">rup_proof</a> = {<a href="#fld-rup_proof.lemmas">lemmas</a> : clause list}
  datatype <a href="#type-drat_step">drat_step</a> =
      <a href="#con-dratadd">DratAdd</a> of clause
    | <a href="#con-dratdelete">DratDelete</a> of clause
  datatype <a href="#type-lrat_step">lrat_step</a> =
      <a href="#con-lratadd">LratAdd</a> of {<a href="#fld-lratadd.id">id</a> : int, <a href="#fld-lratadd.clause">clause</a> : clause, <a href="#fld-lratadd.hints">hints</a> : int list}
    | <a href="#con-lratdelete">LratDelete</a> of {<a href="#fld-lratdelete.id">id</a> : int, <a href="#fld-lratdelete.deleteids">deleteIds</a> : int list}
  datatype <a href="#type-proof">proof</a> =
      <a href="#con-noproof">NoProof</a>
    | <a href="#con-proofrup">ProofRup</a> of rup_proof
    | <a href="#con-proofdrat">ProofDrat</a> of drat_step list
    | <a href="#con-prooflrat">ProofLrat</a> of lrat_step list
  datatype <a href="#type-proof_mode">proof_mode</a> =
      <a href="#con-lognone">LogNone</a>
    | <a href="#con-logrup">LogRup</a>
    | <a href="#con-logdrat">LogDrat</a>
    | <a href="#con-loglrat">LogLrat</a>
  datatype <a href="#type-restart_policy">restart_policy</a> =
      <a href="#con-luby">Luby</a> of int
    | <a href="#con-glucoselbd">GlucoseLbd</a> of {<a href="#fld-glucoselbd.window">window</a> : int, <a href="#fld-glucoselbd.ratio">ratio</a> : real}
    | <a href="#con-fixedinterval">FixedInterval</a> of int
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxvars">maxVars</a> : int,
    <a href="#fld-limits.maxclauses">maxClauses</a> : int,
    <a href="#fld-limits.maxtotallits">maxTotalLits</a> : int,
    <a href="#fld-limits.maxconflicts">maxConflicts</a> : int,
    <a href="#fld-limits.maxdecisions">maxDecisions</a> : int,
    <a href="#fld-limits.maxbytes">maxBytes</a> : IntInf.int
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.restarts">restarts</a> : restart_policy,
    <a href="#fld-options.inprocessing">inprocessing</a> : bool,
    <a href="#fld-options.phasesaving">phaseSaving</a> : bool,
    <a href="#fld-options.proofmode">proofMode</a> : proof_mode,
    <a href="#fld-options.limits">limits</a> : limits
  }
  datatype <a href="#type-result">result</a> =
      <a href="#con-sat">Sat</a> of {<a href="#fld-sat.model">model</a> : model, <a href="#fld-sat.conflicts">conflicts</a> : int, <a href="#fld-sat.decisions">decisions</a> : int, <a href="#fld-sat.propagations">propagations</a> : int}
    | <a href="#con-unsat">Unsat</a> of {<a href="#fld-unsat.proof">proof</a> : proof, <a href="#fld-unsat.core">core</a> : lit list, <a href="#fld-unsat.conflicts">conflicts</a> : int, <a href="#fld-unsat.decisions">decisions</a> : int}
    | <a href="#con-unknown">Unknown</a> of {<a href="#fld-unknown.reason">reason</a> : string, <a href="#fld-unknown.conflicts">conflicts</a> : int, <a href="#fld-unknown.decisions">decisions</a> : int}
  type <a href="#type-t">t</a>
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-validatelimits">validateLimits</a> : limits -&gt; unit
  val <a href="#val-validatecnf">validateCnf</a> : limits -&gt; cnf -&gt; unit
  val <a href="#val-fromcnf">fromCnf</a> : options -&gt; cnf -&gt; t
  val <a href="#val-addclause">addClause</a> : clause * t -&gt; t
  val <a href="#val-solvewithassumptions">solveWithAssumptions</a> : lit list * t -&gt; result
  val <a href="#val-solve">solve</a> : options -&gt; cnf -&gt; result
  val <a href="#val-simplify">simplify</a> : options -&gt; cnf -&gt; cnf
  val <a href="#val-verifymodel">verifyModel</a> : cnf * model -&gt; bool
  val <a href="#val-parsedimacs">parseDimacs</a> : limits -&gt; string -&gt; cnf
  val <a href="#val-formatdimacs">formatDimacs</a> : cnf -&gt; string
end
</pre>

### <a name="type-lit"></a>`lit`

```sml
type lit = int
```

Signed 1-based literal (`+k` for variable `k >= 1`, `~k` for negation of `k`).

### <a name="type-clause"></a>`clause`

```sml
type clause = lit vector
```

Disjunctive clause of signed literals.

### <a name="type-cnf"></a>`cnf`

```sml
type cnf = {numVars : int, clauses : clause vector}
```

Compact propositional CNF formula with `numVars` variables and `clauses`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cnf.numvars"></a>`numVars` | `int` |  |
| <a name="fld-cnf.clauses"></a>`clauses` | `clause vector` |  |

### <a name="type-model"></a>`model`

```sml
type model = (int * bool) list
```

Satisfying Boolean assignment mapping variable index `1..numVars` to [`bool`](../../basis/sig/BOOL.md#type-bool).

### <a name="type-rup_proof"></a>`rup_proof`

```sml
type rup_proof = {lemmas : clause list}
```

Checkable Reverse Unit Propagation (RUP) clause-addition refutation proof.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rup_proof.lemmas"></a>`lemmas` | `clause list` |  |

### <a name="type-drat_step"></a>`drat_step`

```sml
datatype drat_step =
    DratAdd of clause
  | DratDelete of clause
```

Single clause-addition or clause-deletion step in a DRAT proof.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dratadd"></a>`DratAdd` | `clause` | Derive and append redundant clause by RUP/RAT. |
| <a name="con-dratdelete"></a>`DratDelete` | `clause` | Remove redundant or subsumed clause from proof state. |

### <a name="type-lrat_step"></a>`lrat_step`

```sml
datatype lrat_step =
    LratAdd of {id : int, clause : clause, hints : int list}
  | LratDelete of {id : int, deleteIds : int list}
```

Single indexed addition or deletion step in an LRAT proof with hint IDs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lratadd"></a>`LratAdd` | `{id : int, clause : clause, hints : int list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lratadd.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lratadd.clause"></a>`clause` | `clause` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lratadd.hints"></a>`hints` | `int list` |  |
| <a name="con-lratdelete"></a>`LratDelete` | `{id : int, deleteIds : int list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lratdelete.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lratdelete.deleteids"></a>`deleteIds` | `int list` |  |

### <a name="type-proof"></a>`proof`

```sml
datatype proof =
    NoProof
  | ProofRup of rup_proof
  | ProofDrat of drat_step list
  | ProofLrat of lrat_step list
```

Refutation proof emitted when CDCL proves unsatisfiability.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noproof"></a>`NoProof` |  |  |
| <a name="con-proofrup"></a>`ProofRup` | `rup_proof` |  |
| <a name="con-proofdrat"></a>`ProofDrat` | `drat_step list` |  |
| <a name="con-prooflrat"></a>`ProofLrat` | `lrat_step list` |  |

### <a name="type-proof_mode"></a>`proof_mode`

```sml
datatype proof_mode =
    LogNone
  | LogRup
  | LogDrat
  | LogLrat
```

Proof logging format requested from the CDCL solver.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lognone"></a>`LogNone` |  | Disable proof recording for maximum solving throughput. |
| <a name="con-logrup"></a>`LogRup` |  | Record RUP learned-clause lemmas. |
| <a name="con-logdrat"></a>`LogDrat` |  | Record DRAT addition and deletion steps. |
| <a name="con-loglrat"></a>`LogLrat` |  | Record indexed LRAT steps with unit-propagation resolution hints. |

### <a name="type-restart_policy"></a>`restart_policy`

```sml
datatype restart_policy =
    Luby of int
  | GlucoseLbd of {window : int, ratio : real}
  | FixedInterval of int
```

Restart schedule policy for CDCL conflict search.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-luby"></a>`Luby` | `int` | Luby sequence scaled by base conflict unit. |
| <a name="con-glucoselbd"></a>`GlucoseLbd` | `{window : int, ratio : real}` | Moving-average LBD restart trigger. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-glucoselbd.window"></a>`window` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-glucoselbd.ratio"></a>`ratio` | `real` |  |
| <a name="con-fixedinterval"></a>`FixedInterval` | `int` | Fixed conflict interval between restarts. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxVars : int,
  maxClauses : int,
  maxTotalLits : int,
  maxConflicts : int,
  maxDecisions : int,
  maxBytes : IntInf.int
}
```

Pre-allocation and search resource bounds guarding against adversarial inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxvars"></a>`maxVars` | `int` | Maximum allowed propositional variables. |
| <a name="fld-limits.maxclauses"></a>`maxClauses` | `int` | Maximum allowed input plus learned clauses. |
| <a name="fld-limits.maxtotallits"></a>`maxTotalLits` | `int` | Maximum total literal occurrences across input clauses. |
| <a name="fld-limits.maxconflicts"></a>`maxConflicts` | `int` | Maximum CDCL conflicts before returning [`Unknown`](#con-unknown). |
| <a name="fld-limits.maxdecisions"></a>`maxDecisions` | `int` | Maximum branching decisions before returning [`Unknown`](#con-unknown). |
| <a name="fld-limits.maxbytes"></a>`maxBytes` | `IntInf.int` | Maximum DIMACS or proof text byte length. |

### <a name="type-options"></a>`options`

```sml
type options = {
  restarts : restart_policy,
  inprocessing : bool,
  phaseSaving : bool,
  proofMode : proof_mode,
  limits : limits
}
```

Configuration options for CDCL solving and inprocessing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.restarts"></a>`restarts` | `restart_policy` | Conflict restart policy. |
| <a name="fld-options.inprocessing"></a>`inprocessing` | `bool` | Enable probing, vivification, subsumption, and BVE. |
| <a name="fld-options.phasesaving"></a>`phaseSaving` | `bool` | Reuse last assigned polarity per variable on branch. |
| <a name="fld-options.proofmode"></a>`proofMode` | `proof_mode` | Refutation proof recording format. |
| <a name="fld-options.limits"></a>`limits` | `limits` | Pre-allocation and search step limits. |

### <a name="type-result"></a>`result`

```sml
datatype result =
    Sat of {model : model, conflicts : int, decisions : int, propagations : int}
  | Unsat of {proof : proof, core : lit list, conflicts : int, decisions : int}
  | Unknown of {reason : string, conflicts : int, decisions : int}
```

CDCL verdict carrying a verifiable model, UNSAT proof/core, or resource reason.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sat"></a>`Sat` | `{model : model, conflicts : int, decisions : int, propagations : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sat.model"></a>`model` | `model` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sat.conflicts"></a>`conflicts` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sat.decisions"></a>`decisions` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sat.propagations"></a>`propagations` | `int` |  |
| <a name="con-unsat"></a>`Unsat` | `{proof : proof, core : lit list, conflicts : int, decisions : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unsat.proof"></a>`proof` | `proof` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unsat.core"></a>`core` | `lit list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unsat.conflicts"></a>`conflicts` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unsat.decisions"></a>`decisions` | `int` |  |
| <a name="con-unknown"></a>`Unknown` | `{reason : string, conflicts : int, decisions : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.reason"></a>`reason` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.conflicts"></a>`conflicts` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.decisions"></a>`decisions` | `int` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable incremental CDCL solver snapshot supporting clause and assumption solving.

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default SAT limits suitable for general optimization workloads.

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Tight SAT limits proven safe inside a 16 MiB fixed-heap VM.

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default CDCL options ([`GlucoseLbd`](#con-glucoselbd), inprocessing and phase saving enabled, [`LogNone`](#con-lognone)).

### <a name="val-validatelimits"></a>`validateLimits`

```sml
val validateLimits : limits -> unit
```

`validateLimits lim` checks that every numeric cap in `lim` is strictly positive.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) with [`SatError.LimitExceeded`](../sig/SAT_ERROR.md#con-limitexceeded) if any cap is `<= 0`.

### <a name="val-validatecnf"></a>`validateCnf`

```sml
val validateCnf : limits -> cnf -> unit
```

`validateCnf lim cnf` verifies variable bounds and clause/literal caps of `cnf`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`InvalidLiteral`, `InvalidFormula`, or `LimitExceeded`).

### <a name="val-fromcnf"></a>`fromCnf`

```sml
val fromCnf : options -> cnf -> t
```

`fromCnf opts cnf` validates `cnf` and constructs an immutable solver state.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) on invalid literals, options, or limits.

### <a name="val-addclause"></a>`addClause`

```sml
val addClause : clause * t -> t
```

`addClause (cl, st)` returns a new solver state extending `st` with clause `cl`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`InvalidLiteral` or `LimitExceeded`).

### <a name="val-solvewithassumptions"></a>`solveWithAssumptions`

```sml
val solveWithAssumptions : lit list * t -> result
```

`solveWithAssumptions (assumptions, st)` solves `st` under unit assumption literals.

When unsatisfiable, `#core` contains a subset of `assumptions` sufficient to derive conflict.

**Equivalents** OR-Tools `SatSolver::SolveWithAssumptions`; MiniSat `solve(assumps)`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`InvalidLiteral`) if any assumption is out of range.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> cnf -> result
```

`solve opts cnf` solves `cnf` directly via CDCL under options `opts`.

**Equivalents** OR-Tools `SatSolver::Solve`; CaDiCaL [`solve`](#val-solve).

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) on invalid CNF, options, or limits.

### <a name="val-simplify"></a>`simplify`

```sml
val simplify : options -> cnf -> cnf
```

`simplify opts cnf` runs bounded SAT preprocessing (UP, subsumption, probing, vivification, BVE).

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) on invalid CNF, options, or limits.

### <a name="val-verifymodel"></a>`verifyModel`

```sml
val verifyModel : cnf * model -> bool
```

`verifyModel (cnf, m)` returns `true` iff `m` satisfies every clause of `cnf`.

### <a name="val-parsedimacs"></a>`parseDimacs`

```sml
val parseDimacs : limits -> string -> cnf
```

`parseDimacs lim text` parses DIMACS CNF text bounded by `lim`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`CodecError`, `InvalidLiteral`, or `LimitExceeded`).

### <a name="val-formatdimacs"></a>`formatDimacs`

```sml
val formatDimacs : cnf -> string
```

`formatDimacs cnf` formats `cnf` in canonical DIMACS CNF text format.

## See also

[`SAT_ERROR`](../sig/SAT_ERROR.md), [`SAT_PB`](../sig/SAT_PB.md), [`SAT_MAX`](../sig/SAT_MAX.md), [`SAT_PROOF`](../sig/SAT_PROOF.md)

---

<sub>Generated by runedoc from lib/logic/sat/sat\_core\_sig.sml; do not edit.</sub>
