# signature NAG_E05

[NAG Compatibility: Optimization &amp; Operations Research (E04, E05, H)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_E05**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/opt/nag\_e05\_sig.sml](../../../../../lib/compat/nag/opt/nag_e05_sig.sml) |

## Synopsis

```sml
signature NAG_E05
structure NagE05 :> NAG_E05
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagE05`](../str/NagE05.md) | NAG Mark 31.1 Chapter E05 Global Optimization compatibility facade delegating directly to `OptGlobal`. | [lib/compat/nag/opt/nag\_e05.sml](../../../../../lib/compat/nag/opt/nag_e05.sml) |

NAG Mark 31.1 Chapter `E05` Global Optimization compatibility facade
covering deterministic Multi-Level Coordinate Search ([`e05jb`](#val-e05jb)), Particle
Swarm Optimization ([`e05sa`](#val-e05sa), [`e05sb`](#val-e05sb)), Multi-Start Constrained Local
Optimization ([`e05uc`](#val-e05uc)), Differential Evolution, Dual Annealing, and
Gaussian Process Bayesian Optimization over [`OptGlobal`](../../../math/opt/str/OptGlobal.md).

**Equivalents** NAG Mark 31.1 `E05` ([`e05jb`](#val-e05jb), [`e05sa`](#val-e05sa), [`e05sb`](#val-e05sb), [`e05uc`](#val-e05uc));
[`OptGlobal`](../../../math/opt/str/OptGlobal.md).

## Interface

<pre>
signature NAG_E05 =
sig
  val <a href="#val-e05jb">e05jb</a> : OptGlobal.mcs_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-nag_glopt_bnd_mcs_solve">nag_glopt_bnd_mcs_solve</a> : OptGlobal.mcs_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-e05sa">e05sa</a> : OptGlobal.pso_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-nag_glopt_bnd_pso">nag_glopt_bnd_pso</a> : OptGlobal.pso_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-e05sb">e05sb</a> : OptGlobal.pso_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-nag_glopt_nlp_pso">nag_glopt_nlp_pso</a> : OptGlobal.pso_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-e05uc">e05uc</a> : OptGlobal.multistart_options -&gt; OptNlp.problem -&gt; OptGlobal.multistart_solution
  val <a href="#val-nag_glopt_nlp_multistart_sqp">nag_glopt_nlp_multistart_sqp</a> : OptGlobal.multistart_options -&gt; OptNlp.problem -&gt; OptGlobal.multistart_solution
  val <a href="#val-nag_glopt_de">nag_glopt_de</a> : OptGlobal.de_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-nag_glopt_dual_annealing">nag_glopt_dual_annealing</a> : OptGlobal.da_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-nag_glopt_bayes_opt">nag_glopt_bayes_opt</a> : OptGlobal.bo_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
end
</pre>

### <a name="val-e05jb"></a>`e05jb`

```sml
val e05jb : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`e05jb opts prob` performs deterministic Huyer-Neumaier Multi-Level Coordinate Search ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

**Equivalents** NAG [`e05jb`](#val-e05jb) ([`nag_glopt_bnd_mcs_solve`](#val-nag_glopt_bnd_mcs_solve)).

### <a name="val-nag_glopt_bnd_mcs_solve"></a>`nag_glopt_bnd_mcs_solve`

```sml
val nag_glopt_bnd_mcs_solve : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_bnd_mcs_solve opts prob` runs deterministic MCS ([`e05jb`](#val-e05jb)).

### <a name="val-e05sa"></a>`e05sa`

```sml
val e05sa : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`e05sa opts prob` performs bound-constrained Particle Swarm Optimization ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

**Equivalents** NAG [`e05sa`](#val-e05sa) ([`nag_glopt_bnd_pso`](#val-nag_glopt_bnd_pso)).

### <a name="val-nag_glopt_bnd_pso"></a>`nag_glopt_bnd_pso`

```sml
val nag_glopt_bnd_pso : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_bnd_pso opts prob` runs bound-constrained PSO ([`e05sa`](#val-e05sa)).

### <a name="val-e05sb"></a>`e05sb`

```sml
val e05sb : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`e05sb opts prob` performs nonlinearly constrained Particle Swarm Optimization ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

**Equivalents** NAG [`e05sb`](#val-e05sb) ([`nag_glopt_nlp_pso`](#val-nag_glopt_nlp_pso)).

### <a name="val-nag_glopt_nlp_pso"></a>`nag_glopt_nlp_pso`

```sml
val nag_glopt_nlp_pso : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_nlp_pso opts prob` runs constrained PSO ([`e05sb`](#val-e05sb)).

### <a name="val-e05uc"></a>`e05uc`

```sml
val e05uc : OptGlobal.multistart_options -> OptNlp.problem -> OptGlobal.multistart_solution
```

`e05uc opts prob` performs QMC multi-start clustered constrained SQP/IPM ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

**Equivalents** NAG [`e05uc`](#val-e05uc) ([`nag_glopt_nlp_multistart_sqp`](#val-nag_glopt_nlp_multistart_sqp)).

### <a name="val-nag_glopt_nlp_multistart_sqp"></a>`nag_glopt_nlp_multistart_sqp`

```sml
val nag_glopt_nlp_multistart_sqp : OptGlobal.multistart_options -> OptNlp.problem -> OptGlobal.multistart_solution
```

`nag_glopt_nlp_multistart_sqp opts prob` runs multi-start constrained NLP ([`e05uc`](#val-e05uc)).

### <a name="val-nag_glopt_de"></a>`nag_glopt_de`

```sml
val nag_glopt_de : OptGlobal.de_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_de opts prob` performs Differential Evolution ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

### <a name="val-nag_glopt_dual_annealing"></a>`nag_glopt_dual_annealing`

```sml
val nag_glopt_dual_annealing : OptGlobal.da_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_dual_annealing opts prob` performs Dual Annealing ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

### <a name="val-nag_glopt_bayes_opt"></a>`nag_glopt_bayes_opt`

```sml
val nag_glopt_bayes_opt : OptGlobal.bo_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_bayes_opt opts prob` performs standalone GP Bayesian Optimization ([`OptGlobal`](../../../math/opt/str/OptGlobal.md)).

---

<sub>Generated by runedoc from lib/compat/nag/opt/nag\_e05\_sig.sml; do not edit.</sub>
