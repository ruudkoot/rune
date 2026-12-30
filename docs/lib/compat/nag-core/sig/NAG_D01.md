# signature NAG_D01

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_D01**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 60 of 60 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_d01\_sig.sml](../../../../../lib/compat/nag/core/nag_d01_sig.sml) |

## Synopsis

```sml
signature NAG_D01
structure NagD01 :> NAG_D01
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagD01`](../str/NagD01.md) | NAG Mark 31.1 Chapter D01 1D and multidimensional quadrature facade. | [lib/compat/nag/core/nag\_d01.sml](../../../../../lib/compat/nag/core/nag_d01.sml) |

NAG Mark 31.1 Chapter `D01` 1D and multidimensional quadrature facade.

Shallow delegation over [`Integrate`](../../../math/float/str/Integrate.md) exposing canonical NAG `D01` short names
([`d01aj`](#val-d01aj), [`d01ak`](#val-d01ak), [`d01al`](#val-d01al), [`d01am`](#val-d01am), [`d01an`](#val-d01an), [`d01ap`](#val-d01ap), [`d01aq`](#val-d01aq), [`d01da`](#val-d01da),
[`d01es`](#val-d01es), [`d01fc`](#val-d01fc), [`d01ga`](#val-d01ga), [`d01gb`](#val-d01gb), [`d01ra`](#val-d01ra), [`d01rj`](#val-d01rj), [`d01rk`](#val-d01rk), [`d01tb`](#val-d01tb),
[`d01xb`](#val-d01xb)), descriptive long aliases, and pure immutable step-state
reverse-communication adapters for [`d01ra`](#val-d01ra) and [`d01rk`](#val-d01rk).

**Equivalents** NAG Mark 31.1 `D01` ([`d01aj`](#val-d01aj), [`d01ak`](#val-d01ak), [`d01al`](#val-d01al), [`d01am`](#val-d01am),
[`d01an`](#val-d01an), [`d01ap`](#val-d01ap), [`d01aq`](#val-d01aq), [`d01da`](#val-d01da), [`d01es`](#val-d01es), [`d01fc`](#val-d01fc), [`d01ga`](#val-d01ga), [`d01gb`](#val-d01gb),
[`d01ra`](#val-d01ra), [`d01rj`](#val-d01rj), [`d01rk`](#val-d01rk), [`d01tb`](#val-d01tb), [`d01xb`](#val-d01xb)); [`Integrate`](../../../math/float/str/Integrate.md).

## Contents

[Re-exported domain types and defaults](#re-exported-domain-types-and-defaults) &middot;
[Pure immutable reverse-communication types (\`d01ra\`, \`d01rk\`)](#pure-immutable-reverse-communication-types-d01ra-d01rk) &middot;
[Canonical NAG D01 short names](#canonical-nag-d01-short-names) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_D01 =
sig
  type <a href="#type-bound">bound</a> = Integrate.bound
  type <a href="#type-osc_weight">osc_weight</a> = Integrate.osc_weight
  type <a href="#type-sparse_rule">sparse_rule</a> = Integrate.sparse_rule
  type <a href="#type-quad_opts">quad_opts</a> = Integrate.quad_opts
  type <a href="#type-quad_result">quad_result</a> = Integrate.quad_result
  type <a href="#type-cubature_opts">cubature_opts</a> = Integrate.cubature_opts
  type <a href="#type-mc_result">mc_result</a> = Integrate.mc_result
  type <a href="#type-qmc_sequence">qmc_sequence</a> = Qmc.sequence
  datatype <a href="#type-gauss_rule">gauss_rule</a> =
      <a href="#con-gausslegendre">GaussLegendre</a>
    | <a href="#con-gausshermite">GaussHermite</a>
    | <a href="#con-gausslaguerre">GaussLaguerre</a> of real
    | <a href="#con-gaussjacobi">GaussJacobi</a> of real * real
    | <a href="#con-gausschebyshev1">GaussChebyshev1</a>
    | <a href="#con-gausschebyshev2">GaussChebyshev2</a>
    | <a href="#con-gausslobatto">GaussLobatto</a>
    | <a href="#con-gaussradau">GaussRadau</a>
    | <a href="#con-clenshawcurtis">ClenshawCurtis</a>
  val <a href="#val-defaultquadopts">defaultQuadOpts</a> : quad_opts
  val <a href="#val-defaultcubatureopts">defaultCubatureOpts</a> : cubature_opts
  type <a href="#type-d01ra_state">d01ra_state</a>
  datatype <a href="#type-d01ra_input">d01ra_input</a> =
      <a href="#con-d01rastart">D01raStart</a> of {
        <a href="#fld-d01rastart.opts">opts</a> : quad_opts,
        <a href="#fld-d01rastart.a">a</a> : bound,
        <a href="#fld-d01rastart.b">b</a> : bound
      }
    | <a href="#con-d01raeval">D01raEval</a> of {
        <a href="#fld-d01raeval.state">state</a> : d01ra_state,
        <a href="#fld-d01raeval.values">values</a> : RealVector.vector
      }
  datatype <a href="#type-d01ra_step">d01ra_step</a> =
      <a href="#con-d01raneedeval">D01raNeedEval</a> of {
        <a href="#fld-d01raneedeval.points">points</a> : RealVector.vector,
        <a href="#fld-d01raneedeval.state">state</a> : d01ra_state
      }
    | <a href="#con-d01radone">D01raDone</a> of quad_result
  type <a href="#type-d01rk_state">d01rk_state</a>
  datatype <a href="#type-d01rk_input">d01rk_input</a> =
      <a href="#con-d01rkstart">D01rkStart</a> of {
        <a href="#fld-d01rkstart.opts">opts</a> : quad_opts,
        <a href="#fld-d01rkstart.a">a</a> : bound,
        <a href="#fld-d01rkstart.b">b</a> : bound
      }
    | <a href="#con-d01rkeval">D01rkEval</a> of {
        <a href="#fld-d01rkeval.state">state</a> : d01rk_state,
        <a href="#fld-d01rkeval.fx">fx</a> : real
      }
  datatype <a href="#type-d01rk_step">d01rk_step</a> =
      <a href="#con-d01rkneedeval">D01rkNeedEval</a> of {
        <a href="#fld-d01rkneedeval.x">x</a> : real,
        <a href="#fld-d01rkneedeval.state">state</a> : d01rk_state
      }
    | <a href="#con-d01rkdone">D01rkDone</a> of quad_result
  val <a href="#val-d01aj">d01aj</a> : quad_opts -&gt; (real -&gt; real) * real * real -&gt; quad_result
  val <a href="#val-d01ak">d01ak</a> : quad_opts -&gt; (real -&gt; real) * real * real -&gt; quad_result
  val <a href="#val-d01al">d01al</a> : quad_opts -&gt; (real -&gt; real) * real * real * RealVector.vector -&gt; quad_result
  val <a href="#val-d01am">d01am</a> : quad_opts -&gt; (real -&gt; real) * bound * bound -&gt; quad_result
  val <a href="#val-d01an">d01an</a> : quad_opts -&gt; {
    <a href="#fld-d01an.f">f</a> : real -&gt; real,
    <a href="#fld-d01an.a">a</a> : real,
    <a href="#fld-d01an.b">b</a> : real,
    <a href="#fld-d01an.omega">omega</a> : real,
    <a href="#fld-d01an.weight">weight</a> : osc_weight
  } -&gt; quad_result
  val <a href="#val-d01ap">d01ap</a> : quad_opts -&gt; {
    <a href="#fld-d01ap.f">f</a> : real -&gt; real,
    <a href="#fld-d01ap.a">a</a> : real,
    <a href="#fld-d01ap.b">b</a> : real,
    <a href="#fld-d01ap.alpha">alpha</a> : real,
    <a href="#fld-d01ap.beta">beta</a> : real,
    <a href="#fld-d01ap.mu">mu</a> : int,
    <a href="#fld-d01ap.nu">nu</a> : int
  } -&gt; quad_result
  val <a href="#val-d01aq">d01aq</a> : quad_opts -&gt; {
    <a href="#fld-d01aq.f">f</a> : real -&gt; real,
    <a href="#fld-d01aq.a">a</a> : real,
    <a href="#fld-d01aq.b">b</a> : real,
    <a href="#fld-d01aq.c">c</a> : real
  } -&gt; quad_result
  val <a href="#val-d01da">d01da</a> : quad_opts -&gt; {
    <a href="#fld-d01da.f">f</a> : real * real -&gt; real,
    <a href="#fld-d01da.xmin">xMin</a> : real,
    <a href="#fld-d01da.xmax">xMax</a> : real,
    <a href="#fld-d01da.ymin">yMin</a> : real -&gt; real,
    <a href="#fld-d01da.ymax">yMax</a> : real -&gt; real
  } -&gt; quad_result
  val <a href="#val-d01es">d01es</a> : {
    <a href="#fld-d01es.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-d01es.lower">lower</a> : RealVector.vector,
    <a href="#fld-d01es.upper">upper</a> : RealVector.vector,
    <a href="#fld-d01es.level">level</a> : int,
    <a href="#fld-d01es.rule">rule</a> : sparse_rule,
    <a href="#fld-d01es.maxeval">maxEval</a> : int
  } -&gt; quad_result
  val <a href="#val-d01fc">d01fc</a> : cubature_opts -&gt; {
    <a href="#fld-d01fc.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-d01fc.lower">lower</a> : RealVector.vector,
    <a href="#fld-d01fc.upper">upper</a> : RealVector.vector
  } -&gt; quad_result
  val <a href="#val-d01ga">d01ga</a> : RealVector.vector * RealVector.vector -&gt; {<a href="#fld-d01ga.value">value</a> : real, <a href="#fld-d01ga.abserror">absError</a> : real}
  val <a href="#val-d01gb">d01gb</a> : {
    <a href="#fld-d01gb.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-d01gb.lower">lower</a> : RealVector.vector,
    <a href="#fld-d01gb.upper">upper</a> : RealVector.vector,
    <a href="#fld-d01gb.samples">samples</a> : int,
    <a href="#fld-d01gb.antithetic">antithetic</a> : bool,
    <a href="#fld-d01gb.rng">rng</a> : Random.gen
  } -&gt; mc_result
  val <a href="#val-d01ra">d01ra</a> : d01ra_input -&gt; d01ra_step
  val <a href="#val-d01rainit">d01raInit</a> : quad_opts -&gt; bound * bound -&gt; d01ra_step
  val <a href="#val-d01rastep">d01raStep</a> : d01ra_state * RealVector.vector -&gt; d01ra_step
  val <a href="#val-d01rj">d01rj</a> : quad_opts -&gt; (real -&gt; real) * bound * bound -&gt; quad_result
  val <a href="#val-d01rk">d01rk</a> : d01rk_input -&gt; d01rk_step
  val <a href="#val-d01rkinit">d01rkInit</a> : quad_opts -&gt; bound * bound -&gt; d01rk_step
  val <a href="#val-d01rkstep">d01rkStep</a> : d01rk_state * real -&gt; d01rk_step
  val <a href="#val-d01tb">d01tb</a> : gauss_rule * int -&gt; {<a href="#fld-d01tb.nodes">nodes</a> : RealVector.vector, <a href="#fld-d01tb.weights">weights</a> : RealVector.vector}
  val <a href="#val-d01xb">d01xb</a> : {
    <a href="#fld-d01xb.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-d01xb.lower">lower</a> : RealVector.vector,
    <a href="#fld-d01xb.upper">upper</a> : RealVector.vector,
    <a href="#fld-d01xb.samples">samples</a> : int,
    <a href="#fld-d01xb.shifts">shifts</a> : int,
    <a href="#fld-d01xb.sequence">sequence</a> : qmc_sequence,
    <a href="#fld-d01xb.rng">rng</a> : Random.gen
  } -&gt; mc_result
  val <a href="#val-nag_quad_1d_fin_gen">nag_quad_1d_fin_gen</a> : quad_opts -&gt; (real -&gt; real) * real * real -&gt; quad_result
  val <a href="#val-nag_quad_1d_osc_gen">nag_quad_1d_osc_gen</a> : quad_opts -&gt; (real -&gt; real) * real * real -&gt; quad_result
  val <a href="#val-nag_quad_1d_fin_breakpts">nag_quad_1d_fin_breakpts</a> : quad_opts -&gt; (real -&gt; real) * real * real * RealVector.vector -&gt; quad_result
  val <a href="#val-nag_quad_1d_inf">nag_quad_1d_inf</a> : quad_opts -&gt; (real -&gt; real) * bound * bound -&gt; quad_result
  val <a href="#val-nag_quad_1d_fin_wt_trig">nag_quad_1d_fin_wt_trig</a> : quad_opts -&gt; {
    <a href="#fld-nag_quad_1d_fin_wt_trig.f">f</a> : real -&gt; real,
    <a href="#fld-nag_quad_1d_fin_wt_trig.a">a</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_trig.b">b</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_trig.omega">omega</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_trig.weight">weight</a> : osc_weight
  } -&gt; quad_result
  val <a href="#val-nag_quad_1d_inf_wt_trig">nag_quad_1d_inf_wt_trig</a> : quad_opts -&gt; {
    <a href="#fld-nag_quad_1d_inf_wt_trig.f">f</a> : real -&gt; real,
    <a href="#fld-nag_quad_1d_inf_wt_trig.a">a</a> : real,
    <a href="#fld-nag_quad_1d_inf_wt_trig.omega">omega</a> : real,
    <a href="#fld-nag_quad_1d_inf_wt_trig.weight">weight</a> : osc_weight
  } -&gt; quad_result
  val <a href="#val-nag_quad_1d_fin_wt_alglog">nag_quad_1d_fin_wt_alglog</a> : quad_opts -&gt; {
    <a href="#fld-nag_quad_1d_fin_wt_alglog.f">f</a> : real -&gt; real,
    <a href="#fld-nag_quad_1d_fin_wt_alglog.a">a</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_alglog.b">b</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_alglog.alpha">alpha</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_alglog.beta">beta</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_alglog.mu">mu</a> : int,
    <a href="#fld-nag_quad_1d_fin_wt_alglog.nu">nu</a> : int
  } -&gt; quad_result
  val <a href="#val-nag_quad_1d_fin_wt_cauchy">nag_quad_1d_fin_wt_cauchy</a> : quad_opts -&gt; {
    <a href="#fld-nag_quad_1d_fin_wt_cauchy.f">f</a> : real -&gt; real,
    <a href="#fld-nag_quad_1d_fin_wt_cauchy.a">a</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_cauchy.b">b</a> : real,
    <a href="#fld-nag_quad_1d_fin_wt_cauchy.c">c</a> : real
  } -&gt; quad_result
  val <a href="#val-nag_quad_1d_tanh_sinh">nag_quad_1d_tanh_sinh</a> : quad_opts -&gt; (real -&gt; real) * real * real -&gt; quad_result
  val <a href="#val-nag_quad_1d_gen">nag_quad_1d_gen</a> : quad_opts -&gt; (real -&gt; real) * bound * bound -&gt; quad_result
  val <a href="#val-nag_quad_1d_gen_vec_multi_rcomm">nag_quad_1d_gen_vec_multi_rcomm</a> : d01ra_input -&gt; d01ra_step
  val <a href="#val-nag_quad_1d_gen_rcomm">nag_quad_1d_gen_rcomm</a> : d01rk_input -&gt; d01rk_step
  val <a href="#val-nag_quad_gauss_weights">nag_quad_gauss_weights</a> : gauss_rule * int -&gt; {<a href="#fld-nag_quad_gauss_weights.nodes">nodes</a> : RealVector.vector, <a href="#fld-nag_quad_gauss_weights.weights">weights</a> : RealVector.vector}
  val <a href="#val-nag_quad_1d_data">nag_quad_1d_data</a> : RealVector.vector * RealVector.vector -&gt; {<a href="#fld-nag_quad_1d_data.value">value</a> : real, <a href="#fld-nag_quad_1d_data.abserror">absError</a> : real}
  val <a href="#val-nag_quad_1d_trapz">nag_quad_1d_trapz</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_quad_1d_simpson">nag_quad_1d_simpson</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_quad_2d_fin">nag_quad_2d_fin</a> : quad_opts -&gt; {
    <a href="#fld-nag_quad_2d_fin.f">f</a> : real * real -&gt; real,
    <a href="#fld-nag_quad_2d_fin.xmin">xMin</a> : real,
    <a href="#fld-nag_quad_2d_fin.xmax">xMax</a> : real,
    <a href="#fld-nag_quad_2d_fin.ymin">yMin</a> : real -&gt; real,
    <a href="#fld-nag_quad_2d_fin.ymax">yMax</a> : real -&gt; real
  } -&gt; quad_result
  val <a href="#val-nag_quad_3d_fin">nag_quad_3d_fin</a> : quad_opts -&gt; {
    <a href="#fld-nag_quad_3d_fin.f">f</a> : real * real * real -&gt; real,
    <a href="#fld-nag_quad_3d_fin.xmin">xMin</a> : real,
    <a href="#fld-nag_quad_3d_fin.xmax">xMax</a> : real,
    <a href="#fld-nag_quad_3d_fin.ymin">yMin</a> : real -&gt; real,
    <a href="#fld-nag_quad_3d_fin.ymax">yMax</a> : real -&gt; real,
    <a href="#fld-nag_quad_3d_fin.zmin">zMin</a> : real * real -&gt; real,
    <a href="#fld-nag_quad_3d_fin.zmax">zMax</a> : real * real -&gt; real
  } -&gt; quad_result
  val <a href="#val-nag_quad_md_sgq_multi_vec">nag_quad_md_sgq_multi_vec</a> : {
    <a href="#fld-nag_quad_md_sgq_multi_vec.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_quad_md_sgq_multi_vec.lower">lower</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_sgq_multi_vec.upper">upper</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_sgq_multi_vec.level">level</a> : int,
    <a href="#fld-nag_quad_md_sgq_multi_vec.rule">rule</a> : sparse_rule,
    <a href="#fld-nag_quad_md_sgq_multi_vec.maxeval">maxEval</a> : int
  } -&gt; quad_result
  val <a href="#val-nag_quad_md_adapt">nag_quad_md_adapt</a> : cubature_opts -&gt; {
    <a href="#fld-nag_quad_md_adapt.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_quad_md_adapt.lower">lower</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_adapt.upper">upper</a> : RealVector.vector
  } -&gt; quad_result
  val <a href="#val-nag_quad_md_mc">nag_quad_md_mc</a> : {
    <a href="#fld-nag_quad_md_mc.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_quad_md_mc.lower">lower</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_mc.upper">upper</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_mc.samples">samples</a> : int,
    <a href="#fld-nag_quad_md_mc.antithetic">antithetic</a> : bool,
    <a href="#fld-nag_quad_md_mc.rng">rng</a> : Random.gen
  } -&gt; mc_result
  val <a href="#val-nag_quad_md_qmc">nag_quad_md_qmc</a> : {
    <a href="#fld-nag_quad_md_qmc.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_quad_md_qmc.lower">lower</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_qmc.upper">upper</a> : RealVector.vector,
    <a href="#fld-nag_quad_md_qmc.samples">samples</a> : int,
    <a href="#fld-nag_quad_md_qmc.shifts">shifts</a> : int,
    <a href="#fld-nag_quad_md_qmc.sequence">sequence</a> : qmc_sequence,
    <a href="#fld-nag_quad_md_qmc.rng">rng</a> : Random.gen
  } -&gt; mc_result
end
</pre>

## Re-exported domain types and defaults

### <a name="type-bound"></a>`bound`

```sml
type bound = Integrate.bound
```

Integration endpoint bound ([`Integrate.bound`](../../../math/float/sig/INTEGRATE.md#type-bound)).

### <a name="type-osc_weight"></a>`osc_weight`

```sml
type osc_weight = Integrate.osc_weight
```

Oscillatory kernel weight ([`Integrate.osc_weight`](../../../math/float/sig/INTEGRATE.md#type-osc_weight)).

### <a name="type-sparse_rule"></a>`sparse_rule`

```sml
type sparse_rule = Integrate.sparse_rule
```

Nested 1D rule family for Smolyak sparse grids ([`Integrate.sparse_rule`](../../../math/float/sig/INTEGRATE.md#type-sparse_rule)).

### <a name="type-quad_opts"></a>`quad_opts`

```sml
type quad_opts = Integrate.quad_opts
```

Adaptive 1D quadrature options ([`Integrate.quad_opts`](../../../math/float/sig/INTEGRATE.md#type-quad_opts)).

### <a name="type-quad_result"></a>`quad_result`

```sml
type quad_result = Integrate.quad_result
```

Deterministic quadrature result ([`Integrate.quad_result`](../../../math/float/sig/INTEGRATE.md#type-quad_result)).

### <a name="type-cubature_opts"></a>`cubature_opts`

```sml
type cubature_opts = Integrate.cubature_opts
```

Multidimensional adaptive cubature options ([`Integrate.cubature_opts`](../../../math/float/sig/INTEGRATE.md#type-cubature_opts)).

### <a name="type-mc_result"></a>`mc_result`

```sml
type mc_result = Integrate.mc_result
```

Monte Carlo and QMC quadrature result ([`Integrate.mc_result`](../../../math/float/sig/INTEGRATE.md#type-mc_result)).

### <a name="type-qmc_sequence"></a>`qmc_sequence`

```sml
type qmc_sequence = Qmc.sequence
```

QMC low-discrepancy sequence family ([`Qmc.sequence`](../../../random/sig/QMC.md#type-sequence)).

### <a name="type-gauss_rule"></a>`gauss_rule`

```sml
datatype gauss_rule =
    GaussLegendre
  | GaussHermite
  | GaussLaguerre of real
  | GaussJacobi of real * real
  | GaussChebyshev1
  | GaussChebyshev2
  | GaussLobatto
  | GaussRadau
  | ClenshawCurtis
```

Weight-function selector for [`d01tb`](#val-d01tb) ([`nag_quad_gauss_weights`](#val-nag_quad_gauss_weights)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gausslegendre"></a>`GaussLegendre` |  | Gauss-Legendre rule on `[-1, 1]` for weight `1`. |
| <a name="con-gausshermite"></a>`GaussHermite` |  | Physicists' Gauss-Hermite rule on `(-inf, inf)` for `exp(-x^2)`. |
| <a name="con-gausslaguerre"></a>`GaussLaguerre` | `real` | Generalized Gauss-Laguerre rule on `[0, inf)` for `x^alpha * exp(-x)`. |
| <a name="con-gaussjacobi"></a>`GaussJacobi` | `real * real` | Gauss-Jacobi rule on `[-1, 1]` for `(1 - x)^alpha * (1 + x)^beta`. |
| <a name="con-gausschebyshev1"></a>`GaussChebyshev1` |  | Gauss-Chebyshev first-kind rule on `[-1, 1]`. |
| <a name="con-gausschebyshev2"></a>`GaussChebyshev2` |  | Gauss-Chebyshev second-kind rule on `[-1, 1]`. |
| <a name="con-gausslobatto"></a>`GaussLobatto` |  | Gauss-Lobatto-Legendre rule on `[-1, 1]` including endpoints. |
| <a name="con-gaussradau"></a>`GaussRadau` |  | Left Gauss-Radau-Legendre rule on `[-1, 1]` including `~1.0`. |
| <a name="con-clenshawcurtis"></a>`ClenshawCurtis` |  | Clenshaw-Curtis quadrature rule on `[-1, 1]`. |

### <a name="val-defaultquadopts"></a>`defaultQuadOpts`

```sml
val defaultQuadOpts : quad_opts
```

Default 1D adaptive quadrature options ([`Integrate.defaultQuadOpts`](../../../math/float/sig/INTEGRATE.md#val-defaultquadopts)).

### <a name="val-defaultcubatureopts"></a>`defaultCubatureOpts`

```sml
val defaultCubatureOpts : cubature_opts
```

Default multidimensional cubature options ([`Integrate.defaultCubatureOpts`](../../../math/float/sig/INTEGRATE.md#val-defaultcubatureopts)).

## Pure immutable reverse-communication types (\`d01ra\`, \`d01rk\`)

### <a name="type-d01ra_state"></a>`d01ra_state`

```sml
type d01ra_state
```

Pure immutable state for vectorized reverse-communication quadrature [`d01ra`](#val-d01ra).

### <a name="type-d01ra_input"></a>`d01ra_input`

```sml
datatype d01ra_input =
    D01raStart of {
      opts : quad_opts,
      a : bound,
      b : bound
    }
  | D01raEval of {
      state : d01ra_state,
      values : RealVector.vector
    }
```

Input step passed to [`d01ra`](#val-d01ra).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-d01rastart"></a>`D01raStart` | `{ opts : quad_opts, a : bound, b : bound }` | Start a reverse-communication 1D quadrature over `[a, b]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rastart.opts"></a>`opts` | `quad_opts` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rastart.a"></a>`a` | `bound` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rastart.b"></a>`b` | `bound` |  |
| <a name="con-d01raeval"></a>`D01raEval` | `{ state : d01ra_state, values : RealVector.vector }` | Supply integrand values matching the previously requested `points`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01raeval.state"></a>`state` | `d01ra_state` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01raeval.values"></a>`values` | `RealVector.vector` |  |

### <a name="type-d01ra_step"></a>`d01ra_step`

```sml
datatype d01ra_step =
    D01raNeedEval of {
      points : RealVector.vector,
      state : d01ra_state
    }
  | D01raDone of quad_result
```

Output step returned by [`d01ra`](#val-d01ra).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-d01raneedeval"></a>`D01raNeedEval` | `{ points : RealVector.vector, state : d01ra_state }` | Caller should evaluate the integrand at `points` and feed `values` back. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01raneedeval.points"></a>`points` | `RealVector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01raneedeval.state"></a>`state` | `d01ra_state` |  |
| <a name="con-d01radone"></a>`D01raDone` | `quad_result` | Quadrature terminated with [`quad_result`](#type-quad_result). |

### <a name="type-d01rk_state"></a>`d01rk_state`

```sml
type d01rk_state
```

Pure immutable state for scalar reverse-communication quadrature [`d01rk`](#val-d01rk).

### <a name="type-d01rk_input"></a>`d01rk_input`

```sml
datatype d01rk_input =
    D01rkStart of {
      opts : quad_opts,
      a : bound,
      b : bound
    }
  | D01rkEval of {
      state : d01rk_state,
      fx : real
    }
```

Input step passed to [`d01rk`](#val-d01rk).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-d01rkstart"></a>`D01rkStart` | `{ opts : quad_opts, a : bound, b : bound }` | Start a scalar reverse-communication 1D quadrature over `[a, b]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkstart.opts"></a>`opts` | `quad_opts` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkstart.a"></a>`a` | `bound` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkstart.b"></a>`b` | `bound` |  |
| <a name="con-d01rkeval"></a>`D01rkEval` | `{ state : d01rk_state, fx : real }` | Supply scalar integrand value `fx = f x` for the previously requested `x`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkeval.state"></a>`state` | `d01rk_state` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkeval.fx"></a>`fx` | `real` |  |

### <a name="type-d01rk_step"></a>`d01rk_step`

```sml
datatype d01rk_step =
    D01rkNeedEval of {
      x : real,
      state : d01rk_state
    }
  | D01rkDone of quad_result
```

Output step returned by [`d01rk`](#val-d01rk).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-d01rkneedeval"></a>`D01rkNeedEval` | `{ x : real, state : d01rk_state }` | Caller should evaluate `f x` and pass it back with `state`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkneedeval.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-d01rkneedeval.state"></a>`state` | `d01rk_state` |  |
| <a name="con-d01rkdone"></a>`D01rkDone` | `quad_result` | Quadrature terminated with [`quad_result`](#type-quad_result). |

## Canonical NAG D01 short names

### <a name="val-d01aj"></a>`d01aj`

```sml
val d01aj : quad_opts -> (real -> real) * real * real -> quad_result
```

`d01aj opts (f, a, b)` integrates `f` on finite `[a, b]` via adaptive Gauss-Kronrod QAGS.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, non-finite bounds, or non-finite values.

**Equivalents** NAG [`d01aj`](#val-d01aj) ([`nag_quad_1d_fin_gen`](#val-nag_quad_1d_fin_gen)); [`Integrate.quad`](../../../math/float/sig/INTEGRATE.md#val-quad).

### <a name="val-d01ak"></a>`d01ak`

```sml
val d01ak : quad_opts -> (real -> real) * real * real -> quad_result
```

`d01ak opts (f, a, b)` integrates smooth or oscillatory `f` on finite `[a, b]`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, non-finite bounds, or non-finite values.

**Equivalents** NAG [`d01ak`](#val-d01ak) ([`nag_quad_1d_osc_gen`](#val-nag_quad_1d_osc_gen)); [`Integrate.quad`](../../../math/float/sig/INTEGRATE.md#val-quad).

### <a name="val-d01al"></a>`d01al`

```sml
val d01al : quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result
```

`d01al opts (f, a, b, points)` integrates `f` on `[a, b]` splitting at breakpoints `points`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, breakpoints, or non-finite values.

**Equivalents** NAG [`d01al`](#val-d01al) ([`nag_quad_1d_fin_breakpts`](#val-nag_quad_1d_fin_breakpts)); [`Integrate.quadPoints`](../../../math/float/sig/INTEGRATE.md#val-quadpoints).

### <a name="val-d01am"></a>`d01am`

```sml
val d01am : quad_opts -> (real -> real) * bound * bound -> quad_result
```

`d01am opts (f, a, b)` integrates `f` over finite, semi-infinite, or infinite bounds.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite evaluations.

**Equivalents** NAG [`d01am`](#val-d01am) ([`nag_quad_1d_inf`](#val-nag_quad_1d_inf)); [`Integrate.quad`](../../../math/float/sig/INTEGRATE.md#val-quad).

### <a name="val-d01an"></a>`d01an`

```sml
val d01an : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  omega : real,
  weight : osc_weight
} -> quad_result
```

`d01an opts spec` integrates `f(x)` with cosine or sine weight over `[a, b]` (QAWO).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, non-finite parameters, or non-finite values.

**Equivalents** NAG [`d01an`](#val-d01an) ([`nag_quad_1d_fin_wt_trig`](#val-nag_quad_1d_fin_wt_trig)); [`Integrate.quadOsc`](../../../math/float/sig/INTEGRATE.md#val-quadosc).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01an.f"></a>`f` | `real -> real` |  |
| <a name="fld-d01an.a"></a>`a` | `real` |  |
| <a name="fld-d01an.b"></a>`b` | `real` |  |
| <a name="fld-d01an.omega"></a>`omega` | `real` |  |
| <a name="fld-d01an.weight"></a>`weight` | `osc_weight` |  |

### <a name="val-d01ap"></a>`d01ap`

```sml
val d01ap : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  alpha : real,
  beta : real,
  mu : int,
  nu : int
} -> quad_result
```

`d01ap opts spec` integrates `f(x)` with algebraic-logarithmic endpoint singularities (QAWS).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid exponents, flags, options, bounds, or values.

**Equivalents** NAG [`d01ap`](#val-d01ap) ([`nag_quad_1d_fin_wt_alglog`](#val-nag_quad_1d_fin_wt_alglog)); [`Integrate.quadAlgLog`](../../../math/float/sig/INTEGRATE.md#val-quadalglog).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01ap.f"></a>`f` | `real -> real` |  |
| <a name="fld-d01ap.a"></a>`a` | `real` |  |
| <a name="fld-d01ap.b"></a>`b` | `real` |  |
| <a name="fld-d01ap.alpha"></a>`alpha` | `real` |  |
| <a name="fld-d01ap.beta"></a>`beta` | `real` |  |
| <a name="fld-d01ap.mu"></a>`mu` | `int` |  |
| <a name="fld-d01ap.nu"></a>`nu` | `int` |  |

### <a name="val-d01aq"></a>`d01aq`

```sml
val d01aq : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  c : real
} -> quad_result
```

`d01aq opts spec` computes the Cauchy principal value of `f(x) / (x - c)` on `[a, b]` (QAWC).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `c` equals `a` or `b`, or on invalid inputs.

**Equivalents** NAG [`d01aq`](#val-d01aq) ([`nag_quad_1d_fin_wt_cauchy`](#val-nag_quad_1d_fin_wt_cauchy)); [`Integrate.quadCauchy`](../../../math/float/sig/INTEGRATE.md#val-quadcauchy).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01aq.f"></a>`f` | `real -> real` |  |
| <a name="fld-d01aq.a"></a>`a` | `real` |  |
| <a name="fld-d01aq.b"></a>`b` | `real` |  |
| <a name="fld-d01aq.c"></a>`c` | `real` |  |

### <a name="val-d01da"></a>`d01da`

```sml
val d01da : quad_opts -> {
  f : real * real -> real,
  xMin : real,
  xMax : real,
  yMin : real -> real,
  yMax : real -> real
} -> quad_result
```

`d01da opts spec` computes an iterated 2D integral with variable `y` bounds.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, non-finite bounds, or non-finite values.

**Equivalents** NAG [`d01da`](#val-d01da) ([`nag_quad_2d_fin`](#val-nag_quad_2d_fin)); [`Integrate.dblQuad`](../../../math/float/sig/INTEGRATE.md#val-dblquad).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01da.f"></a>`f` | `real * real -> real` |  |
| <a name="fld-d01da.xmin"></a>`xMin` | `real` |  |
| <a name="fld-d01da.xmax"></a>`xMax` | `real` |  |
| <a name="fld-d01da.ymin"></a>`yMin` | `real -> real` |  |
| <a name="fld-d01da.ymax"></a>`yMax` | `real -> real` |  |

### <a name="val-d01es"></a>`d01es`

```sml
val d01es : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  level : int,
  rule : sparse_rule,
  maxEval : int
} -> quad_result
```

`d01es spec` integrates a multivariate function over a hyper-rectangle via Smolyak sparse grids.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, level, bounds, or node budget overflow.

**Equivalents** NAG [`d01es`](#val-d01es) ([`nag_quad_md_sgq_multi_vec`](#val-nag_quad_md_sgq_multi_vec)); [`Integrate.sparseGrid`](../../../math/float/sig/INTEGRATE.md#val-sparsegrid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01es.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-d01es.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-d01es.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-d01es.level"></a>`level` | `int` |  |
| <a name="fld-d01es.rule"></a>`rule` | `sparse_rule` |  |
| <a name="fld-d01es.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-d01fc"></a>`d01fc`

```sml
val d01fc : cubature_opts -> {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector
} -> quad_result
```

`d01fc opts spec` integrates a multivariate function via Genz-Malik adaptive cubature.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on mismatched dimensions, `dim > 15`, or invalid bounds/options.

**Equivalents** NAG [`d01fc`](#val-d01fc) ([`nag_quad_md_adapt`](#val-nag_quad_md_adapt)); [`Integrate.cubature`](../../../math/float/sig/INTEGRATE.md#val-cubature).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01fc.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-d01fc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-d01fc.upper"></a>`upper` | `RealVector.vector` |  |

### <a name="val-d01ga"></a>`d01ga`

```sml
val d01ga : RealVector.vector * RealVector.vector -> {value : real, absError : real}
```

`d01ga (xs, ys)` integrates tabulated values `ys` over `xs` via Gill-Miller 4th-order quadrature.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if lengths differ, `length xs < 4`, or `xs` is not monotonic.

**Equivalents** NAG [`d01ga`](#val-d01ga) ([`nag_quad_1d_data`](#val-nag_quad_1d_data)); [`Integrate.gillMiller`](../../../math/float/sig/INTEGRATE.md#val-gillmiller).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01ga.value"></a>`value` | `real` |  |
| <a name="fld-d01ga.abserror"></a>`absError` | `real` |  |

### <a name="val-d01gb"></a>`d01gb`

```sml
val d01gb : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  samples : int,
  antithetic : bool,
  rng : Random.gen
} -> mc_result
```

`d01gb spec` integrates a multivariate function over `[lower, upper]` via Monte Carlo sampling.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty/mismatched bounds, `samples < 1`, or non-finite values.

**Equivalents** NAG [`d01gb`](#val-d01gb) ([`nag_quad_md_mc`](#val-nag_quad_md_mc)); [`Integrate.quadMc`](../../../math/float/sig/INTEGRATE.md#val-quadmc).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01gb.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-d01gb.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-d01gb.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-d01gb.samples"></a>`samples` | `int` |  |
| <a name="fld-d01gb.antithetic"></a>`antithetic` | `bool` |  |
| <a name="fld-d01gb.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-d01ra"></a>`d01ra`

```sml
val d01ra : d01ra_input -> d01ra_step
```

`d01ra input` advances a pure step-state vectorized reverse-communication 1D quadrature.

Delegates every step to [`Integrate.quad`](../../../math/float/sig/INTEGRATE.md#val-quad) via a persistent immutable evaluation table.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options/bounds, mismatched `values` length, or non-finite values.

**Equivalents** NAG [`d01ra`](#val-d01ra) ([`nag_quad_1d_gen_vec_multi_rcomm`](#val-nag_quad_1d_gen_vec_multi_rcomm)).

### <a name="val-d01rainit"></a>`d01raInit`

```sml
val d01raInit : quad_opts -> bound * bound -> d01ra_step
```

`d01raInit opts (a, b)` initializes a vectorized reverse-communication 1D quadrature ([`d01ra`](#val-d01ra)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options or non-finite finite bounds.

**Equivalents** NAG [`d01ra`](#val-d01ra) (`irevcm = 0`).

### <a name="val-d01rastep"></a>`d01raStep`

```sml
val d01raStep : d01ra_state * RealVector.vector -> d01ra_step
```

`d01raStep (state, values)` advances [`d01ra`](#val-d01ra) with integrand evaluations `values`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on mismatched vector length or non-finite values.

**Equivalents** NAG [`d01ra`](#val-d01ra) (`irevcm = 1`).

### <a name="val-d01rj"></a>`d01rj`

```sml
val d01rj : quad_opts -> (real -> real) * bound * bound -> quad_result
```

`d01rj opts (f, a, b)` integrates `f` over `[a, b]` via general adaptive Gauss-Kronrod quadrature.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite values.

**Equivalents** NAG [`d01rj`](#val-d01rj) ([`nag_quad_1d_gen`](#val-nag_quad_1d_gen)); [`Integrate.quad`](../../../math/float/sig/INTEGRATE.md#val-quad).

### <a name="val-d01rk"></a>`d01rk`

```sml
val d01rk : d01rk_input -> d01rk_step
```

`d01rk input` advances a pure step-state scalar reverse-communication 1D quadrature.

Delegates every step to [`Integrate.quad`](../../../math/float/sig/INTEGRATE.md#val-quad) via a persistent immutable evaluation table.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options/bounds or non-finite `fx`.

**Equivalents** NAG [`d01rk`](#val-d01rk) ([`nag_quad_1d_gen_rcomm`](#val-nag_quad_1d_gen_rcomm)).

### <a name="val-d01rkinit"></a>`d01rkInit`

```sml
val d01rkInit : quad_opts -> bound * bound -> d01rk_step
```

`d01rkInit opts (a, b)` initializes a scalar reverse-communication 1D quadrature ([`d01rk`](#val-d01rk)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options or non-finite finite bounds.

**Equivalents** NAG [`d01rk`](#val-d01rk) (`irevcm = 0`).

### <a name="val-d01rkstep"></a>`d01rkStep`

```sml
val d01rkStep : d01rk_state * real -> d01rk_step
```

`d01rkStep (state, fx)` advances [`d01rk`](#val-d01rk) with scalar integrand evaluation `fx`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on non-finite `fx`.

**Equivalents** NAG [`d01rk`](#val-d01rk) (`irevcm = 1`).

### <a name="val-d01tb"></a>`d01tb`

```sml
val d01tb : gauss_rule * int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`d01tb (rule, n)` computes `n`\-point Gaussian or Clenshaw-Curtis nodes and weights.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid `n` or weight-function parameters.

**Equivalents** NAG [`d01tb`](#val-d01tb) ([`nag_quad_gauss_weights`](#val-nag_quad_gauss_weights)); [`Integrate.gaussLegendre`](../../../math/float/sig/INTEGRATE.md#val-gausslegendre).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01tb.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-d01tb.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-d01xb"></a>`d01xb`

```sml
val d01xb : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  samples : int,
  shifts : int,
  sequence : qmc_sequence,
  rng : Random.gen
} -> mc_result
```

`d01xb spec` integrates a multivariate function via randomized quasi-Monte Carlo sampling.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, `samples < 1`, `shifts < 1`, or non-finite values.

**Equivalents** NAG [`d01xb`](#val-d01xb) ([`nag_quad_md_qmc`](#val-nag_quad_md_qmc)); [`Integrate.quadQmc`](../../../math/float/sig/INTEGRATE.md#val-quadqmc).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d01xb.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-d01xb.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-d01xb.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-d01xb.samples"></a>`samples` | `int` |  |
| <a name="fld-d01xb.shifts"></a>`shifts` | `int` |  |
| <a name="fld-d01xb.sequence"></a>`sequence` | `qmc_sequence` |  |
| <a name="fld-d01xb.rng"></a>`rng` | `Random.gen` |  |

## Descriptive long-name aliases

### <a name="val-nag_quad_1d_fin_gen"></a>`nag_quad_1d_fin_gen`

```sml
val nag_quad_1d_fin_gen : quad_opts -> (real -> real) * real * real -> quad_result
```

`nag_quad_1d_fin_gen opts (f, a, b)` integrates `f` over finite `[a, b]` ([`d01aj`](#val-d01aj)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite values.

**Equivalents** NAG [`d01aj`](#val-d01aj).

### <a name="val-nag_quad_1d_osc_gen"></a>`nag_quad_1d_osc_gen`

```sml
val nag_quad_1d_osc_gen : quad_opts -> (real -> real) * real * real -> quad_result
```

`nag_quad_1d_osc_gen opts (f, a, b)` integrates smooth or oscillatory `f` on `[a, b]` ([`d01ak`](#val-d01ak)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite values.

**Equivalents** NAG [`d01ak`](#val-d01ak).

### <a name="val-nag_quad_1d_fin_breakpts"></a>`nag_quad_1d_fin_breakpts`

```sml
val nag_quad_1d_fin_breakpts : quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result
```

`nag_quad_1d_fin_breakpts opts (f, a, b, points)` integrates `f` with interior breakpoints ([`d01al`](#val-d01al)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, breakpoints, or values.

**Equivalents** NAG [`d01al`](#val-d01al); [`Integrate.quadPoints`](../../../math/float/sig/INTEGRATE.md#val-quadpoints).

### <a name="val-nag_quad_1d_inf"></a>`nag_quad_1d_inf`

```sml
val nag_quad_1d_inf : quad_opts -> (real -> real) * bound * bound -> quad_result
```

`nag_quad_1d_inf opts (f, a, b)` integrates `f` over finite or infinite intervals ([`d01am`](#val-d01am)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite values.

**Equivalents** NAG [`d01am`](#val-d01am).

### <a name="val-nag_quad_1d_fin_wt_trig"></a>`nag_quad_1d_fin_wt_trig`

```sml
val nag_quad_1d_fin_wt_trig : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  omega : real,
  weight : osc_weight
} -> quad_result
```

`nag_quad_1d_fin_wt_trig opts spec` integrates `f` with trigonometric weight on `[a, b]` ([`d01an`](#val-d01an)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, parameters, or values.

**Equivalents** NAG [`d01an`](#val-d01an).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_1d_fin_wt_trig.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_quad_1d_fin_wt_trig.a"></a>`a` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_trig.b"></a>`b` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_trig.omega"></a>`omega` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_trig.weight"></a>`weight` | `osc_weight` |  |

### <a name="val-nag_quad_1d_inf_wt_trig"></a>`nag_quad_1d_inf_wt_trig`

```sml
val nag_quad_1d_inf_wt_trig : quad_opts -> {
  f : real -> real,
  a : real,
  omega : real,
  weight : osc_weight
} -> quad_result
```

`nag_quad_1d_inf_wt_trig opts spec` integrates `f` with Fourier weight on `[a, +inf)` (QAWF).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, parameters, or values.

**Equivalents** QUADPACK `QAWF`; [`Integrate.quadFourier`](../../../math/float/sig/INTEGRATE.md#val-quadfourier).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_1d_inf_wt_trig.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_quad_1d_inf_wt_trig.a"></a>`a` | `real` |  |
| <a name="fld-nag_quad_1d_inf_wt_trig.omega"></a>`omega` | `real` |  |
| <a name="fld-nag_quad_1d_inf_wt_trig.weight"></a>`weight` | `osc_weight` |  |

### <a name="val-nag_quad_1d_fin_wt_alglog"></a>`nag_quad_1d_fin_wt_alglog`

```sml
val nag_quad_1d_fin_wt_alglog : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  alpha : real,
  beta : real,
  mu : int,
  nu : int
} -> quad_result
```

`nag_quad_1d_fin_wt_alglog opts spec` integrates `f` with algebraic-log endpoint weights ([`d01ap`](#val-d01ap)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid exponents, flags, options, bounds, or values.

**Equivalents** NAG [`d01ap`](#val-d01ap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_1d_fin_wt_alglog.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_quad_1d_fin_wt_alglog.a"></a>`a` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_alglog.b"></a>`b` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_alglog.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_alglog.beta"></a>`beta` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_alglog.mu"></a>`mu` | `int` |  |
| <a name="fld-nag_quad_1d_fin_wt_alglog.nu"></a>`nu` | `int` |  |

### <a name="val-nag_quad_1d_fin_wt_cauchy"></a>`nag_quad_1d_fin_wt_cauchy`

```sml
val nag_quad_1d_fin_wt_cauchy : quad_opts -> {
  f : real -> real,
  a : real,
  b : real,
  c : real
} -> quad_result
```

`nag_quad_1d_fin_wt_cauchy opts spec` computes a Cauchy principal value integral ([`d01aq`](#val-d01aq)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid singularity location, options, bounds, or values.

**Equivalents** NAG [`d01aq`](#val-d01aq).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_1d_fin_wt_cauchy.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_quad_1d_fin_wt_cauchy.a"></a>`a` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_cauchy.b"></a>`b` | `real` |  |
| <a name="fld-nag_quad_1d_fin_wt_cauchy.c"></a>`c` | `real` |  |

### <a name="val-nag_quad_1d_tanh_sinh"></a>`nag_quad_1d_tanh_sinh`

```sml
val nag_quad_1d_tanh_sinh : quad_opts -> (real -> real) * real * real -> quad_result
```

`nag_quad_1d_tanh_sinh opts (f, a, b)` integrates `f` on `[a, b]` via tanh-sinh quadrature.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite values.

**Equivalents** [`Integrate.tanhSinh`](../../../math/float/sig/INTEGRATE.md#val-tanhsinh).

### <a name="val-nag_quad_1d_gen"></a>`nag_quad_1d_gen`

```sml
val nag_quad_1d_gen : quad_opts -> (real -> real) * bound * bound -> quad_result
```

`nag_quad_1d_gen opts (f, a, b)` integrates `f` over `[a, b]` ([`d01rj`](#val-d01rj)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite values.

**Equivalents** NAG [`d01rj`](#val-d01rj).

### <a name="val-nag_quad_1d_gen_vec_multi_rcomm"></a>`nag_quad_1d_gen_vec_multi_rcomm`

```sml
val nag_quad_1d_gen_vec_multi_rcomm : d01ra_input -> d01ra_step
```

`nag_quad_1d_gen_vec_multi_rcomm input` advances vectorized reverse-communication quadrature ([`d01ra`](#val-d01ra)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options/bounds, mismatched lengths, or non-finite values.

**Equivalents** NAG [`d01ra`](#val-d01ra) ([`nag_quad_1d_gen_vec_multi_rcomm`](#val-nag_quad_1d_gen_vec_multi_rcomm)).

### <a name="val-nag_quad_1d_gen_rcomm"></a>`nag_quad_1d_gen_rcomm`

```sml
val nag_quad_1d_gen_rcomm : d01rk_input -> d01rk_step
```

`nag_quad_1d_gen_rcomm input` advances scalar reverse-communication quadrature ([`d01rk`](#val-d01rk)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options/bounds or non-finite values.

**Equivalents** NAG [`d01rk`](#val-d01rk).

### <a name="val-nag_quad_gauss_weights"></a>`nag_quad_gauss_weights`

```sml
val nag_quad_gauss_weights : gauss_rule * int -> {nodes : RealVector.vector, weights : RealVector.vector}
```

`nag_quad_gauss_weights (rule, n)` computes Gaussian or Clenshaw-Curtis nodes and weights ([`d01tb`](#val-d01tb)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid `n` or rule parameters.

**Equivalents** NAG [`d01tb`](#val-d01tb) ([`nag_quad_gauss_weights`](#val-nag_quad_gauss_weights)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_gauss_weights.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-nag_quad_gauss_weights.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-nag_quad_1d_data"></a>`nag_quad_1d_data`

```sml
val nag_quad_1d_data : RealVector.vector * RealVector.vector -> {value : real, absError : real}
```

`nag_quad_1d_data (xs, ys)` integrates tabulated data via Gill-Miller quadrature ([`d01ga`](#val-d01ga)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on mismatched lengths, too few points, or non-monotonic `xs`.

**Equivalents** NAG [`d01ga`](#val-d01ga) ([`nag_quad_1d_data`](#val-nag_quad_1d_data)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_1d_data.value"></a>`value` | `real` |  |
| <a name="fld-nag_quad_1d_data.abserror"></a>`absError` | `real` |  |

### <a name="val-nag_quad_1d_trapz"></a>`nag_quad_1d_trapz`

```sml
val nag_quad_1d_trapz : RealVector.vector * RealVector.vector -> real
```

`nag_quad_1d_trapz (xs, ys)` integrates tabulated data via the composite trapezoidal rule.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid lengths or non-finite inputs.

**Equivalents** [`Integrate.trapz`](../../../math/float/sig/INTEGRATE.md#val-trapz).

### <a name="val-nag_quad_1d_simpson"></a>`nag_quad_1d_simpson`

```sml
val nag_quad_1d_simpson : RealVector.vector * RealVector.vector -> real
```

`nag_quad_1d_simpson (xs, ys)` integrates tabulated data via composite Simpson's rule.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid lengths, non-monotonic `xs`, or non-finite inputs.

**Equivalents** [`Integrate.simpson`](../../../math/float/sig/INTEGRATE.md#val-simpson).

### <a name="val-nag_quad_2d_fin"></a>`nag_quad_2d_fin`

```sml
val nag_quad_2d_fin : quad_opts -> {
  f : real * real -> real,
  xMin : real,
  xMax : real,
  yMin : real -> real,
  yMax : real -> real
} -> quad_result
```

`nag_quad_2d_fin opts spec` computes a 2D iterated integral with variable bounds ([`d01da`](#val-d01da)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite evaluations.

**Equivalents** NAG [`d01da`](#val-d01da).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_2d_fin.f"></a>`f` | `real * real -> real` |  |
| <a name="fld-nag_quad_2d_fin.xmin"></a>`xMin` | `real` |  |
| <a name="fld-nag_quad_2d_fin.xmax"></a>`xMax` | `real` |  |
| <a name="fld-nag_quad_2d_fin.ymin"></a>`yMin` | `real -> real` |  |
| <a name="fld-nag_quad_2d_fin.ymax"></a>`yMax` | `real -> real` |  |

### <a name="val-nag_quad_3d_fin"></a>`nag_quad_3d_fin`

```sml
val nag_quad_3d_fin : quad_opts -> {
  f : real * real * real -> real,
  xMin : real,
  xMax : real,
  yMin : real -> real,
  yMax : real -> real,
  zMin : real * real -> real,
  zMax : real * real -> real
} -> quad_result
```

`nag_quad_3d_fin opts spec` computes a 3D iterated integral with variable bounds.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options, bounds, or non-finite evaluations.

**Equivalents** [`Integrate.tplQuad`](../../../math/float/sig/INTEGRATE.md#val-tplquad).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_3d_fin.f"></a>`f` | `real * real * real -> real` |  |
| <a name="fld-nag_quad_3d_fin.xmin"></a>`xMin` | `real` |  |
| <a name="fld-nag_quad_3d_fin.xmax"></a>`xMax` | `real` |  |
| <a name="fld-nag_quad_3d_fin.ymin"></a>`yMin` | `real -> real` |  |
| <a name="fld-nag_quad_3d_fin.ymax"></a>`yMax` | `real -> real` |  |
| <a name="fld-nag_quad_3d_fin.zmin"></a>`zMin` | `real * real -> real` |  |
| <a name="fld-nag_quad_3d_fin.zmax"></a>`zMax` | `real * real -> real` |  |

### <a name="val-nag_quad_md_sgq_multi_vec"></a>`nag_quad_md_sgq_multi_vec`

```sml
val nag_quad_md_sgq_multi_vec : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  level : int,
  rule : sparse_rule,
  maxEval : int
} -> quad_result
```

`nag_quad_md_sgq_multi_vec spec` integrates via Smolyak sparse grids ([`d01es`](#val-d01es)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, level, or node budget overflow.

**Equivalents** NAG [`d01es`](#val-d01es) ([`nag_quad_md_sgq_multi_vec`](#val-nag_quad_md_sgq_multi_vec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_md_sgq_multi_vec.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_quad_md_sgq_multi_vec.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_sgq_multi_vec.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_sgq_multi_vec.level"></a>`level` | `int` |  |
| <a name="fld-nag_quad_md_sgq_multi_vec.rule"></a>`rule` | `sparse_rule` |  |
| <a name="fld-nag_quad_md_sgq_multi_vec.maxeval"></a>`maxEval` | `int` |  |

### <a name="val-nag_quad_md_adapt"></a>`nag_quad_md_adapt`

```sml
val nag_quad_md_adapt : cubature_opts -> {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector
} -> quad_result
```

`nag_quad_md_adapt opts spec` integrates via Genz-Malik adaptive cubature ([`d01fc`](#val-d01fc)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid dimensions, options, bounds, or evaluations.

**Equivalents** NAG [`d01fc`](#val-d01fc) ([`nag_quad_md_adapt`](#val-nag_quad_md_adapt)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_md_adapt.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_quad_md_adapt.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_adapt.upper"></a>`upper` | `RealVector.vector` |  |

### <a name="val-nag_quad_md_mc"></a>`nag_quad_md_mc`

```sml
val nag_quad_md_mc : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  samples : int,
  antithetic : bool,
  rng : Random.gen
} -> mc_result
```

`nag_quad_md_mc spec` integrates via Monte Carlo sampling ([`d01gb`](#val-d01gb)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, sample count, or non-finite evaluations.

**Equivalents** NAG [`d01gb`](#val-d01gb) ([`nag_quad_md_mc`](#val-nag_quad_md_mc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_md_mc.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_quad_md_mc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_mc.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_mc.samples"></a>`samples` | `int` |  |
| <a name="fld-nag_quad_md_mc.antithetic"></a>`antithetic` | `bool` |  |
| <a name="fld-nag_quad_md_mc.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_quad_md_qmc"></a>`nag_quad_md_qmc`

```sml
val nag_quad_md_qmc : {
  f : RealVector.vector -> real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  samples : int,
  shifts : int,
  sequence : qmc_sequence,
  rng : Random.gen
} -> mc_result
```

`nag_quad_md_qmc spec` integrates via randomized quasi-Monte Carlo sampling ([`d01xb`](#val-d01xb)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, sample/shift counts, or non-finite values.

**Equivalents** NAG [`d01xb`](#val-d01xb) ([`nag_quad_md_qmc`](#val-nag_quad_md_qmc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_quad_md_qmc.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_quad_md_qmc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_qmc.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-nag_quad_md_qmc.samples"></a>`samples` | `int` |  |
| <a name="fld-nag_quad_md_qmc.shifts"></a>`shifts` | `int` |  |
| <a name="fld-nag_quad_md_qmc.sequence"></a>`sequence` | `qmc_sequence` |  |
| <a name="fld-nag_quad_md_qmc.rng"></a>`rng` | `Random.gen` |  |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_d01\_sig.sml; do not edit.</sub>
