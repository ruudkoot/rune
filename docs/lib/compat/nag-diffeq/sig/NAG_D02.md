# signature NAG_D02

[NAG Compatibility: Differential &amp; Integral Equations (D02, D05)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_D02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/diffeq/nag\_d02\_sig.sml](../../../../../lib/compat/nag/diffeq/nag_d02_sig.sml) |

## Synopsis

```sml
signature NAG_D02
structure NagD02 :> NAG_D02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagD02`](../str/NagD02.md) | NAG Mark 31.1 Chapter D02 compatibility facade delegating to `lib/math/diffeq`. | [lib/compat/nag/diffeq/nag\_d02.sml](../../../../../lib/compat/nag/diffeq/nag_d02.sml) |

NAG Mark 31.1 Chapter `D02` compatibility facade covering Adams, stiff BDF,
explicit RK, DAE, Lobatto collocation BVP, deferred-correction FD BVP,
shooting BVP, and regular/singular Sturm-Liouville routines.

**Equivalents** NAG Mark 31.1 `D02` ([`d02cj`](#val-d02cj), [`d02ej`](#val-d02ej), [`d02ga`](#val-d02ga), [`d02gb`](#val-d02gb),
[`d02ha`](#val-d02ha), [`d02ka`](#val-d02ka), [`d02kd`](#val-d02kd), [`d02ke`](#val-d02ke), [`d02mv`](#val-d02mv), [`d02nb`](#val-d02nb), [`d02nc`](#val-d02nc), [`d02ne`](#val-d02ne),
[`d02pe`](#val-d02pe), [`d02pv`](#val-d02pv), [`d02qf`](#val-d02qf), [`d02tk`](#val-d02tk), [`d02tv`](#val-d02tv), [`d02tz`](#val-d02tz)); [`Ivp`](../../../math/diffeq/str/Ivp.md), [`Dae`](../../../math/diffeq/str/Dae.md),
[`Bvp`](../../../math/diffeq/str/Bvp.md), [`SturmLiouville`](../../../math/diffeq/str/SturmLiouville.md).

## Contents

[Explicit Runge-Kutta IVP (\`D02PV\`, \`D02PE\`)](#explicit-runge-kutta-ivp-d02pv-d02pe) &middot;
[Variable-Order Adams IVP (\`D02CJ\`, \`D02QF\`)](#variable-order-adams-ivp-d02cj-d02qf) &middot;
[Stiff BDF &amp; DAE Solvers (\`D02EJ\`, \`D02MV\`, \`D02NB\`, \`D02NC\`, \`D02NE\`)](#stiff-bdf--dae-solvers-d02ej-d02mv-d02nb-d02nc-d02ne) &middot;
[Boundary-Value Problems (\`D02GA\`, \`D02GB\`, \`D02HA\`, \`D02TV\`, \`D02TK\`, \`D02TZ\`)](#boundary-value-problems-d02ga-d02gb-d02ha-d02tv-d02tk-d02tz) &middot;
[Sturm-Liouville Eigenvalue Problems (\`D02KA\`, \`D02KD\`, \`D02KE\`)](#sturm-liouville-eigenvalue-problems-d02ka-d02kd-d02ke)

## Interface

<pre>
signature NAG_D02 =
sig
  val <a href="#val-d02pv">d02pv</a> : {
    <a href="#fld-d02pv.method">method</a> : Ivp.method,
    <a href="#fld-d02pv.rtol">rtol</a> : real,
    <a href="#fld-d02pv.atol">atol</a> : real,
    <a href="#fld-d02pv.initialstep">initialStep</a> : real option,
    <a href="#fld-d02pv.maxstep">maxStep</a> : real option
  } -&gt; Ivp.options
  val <a href="#val-nag_ode_ivp_rk_setup">nag_ode_ivp_rk_setup</a> : {
    <a href="#fld-nag_ode_ivp_rk_setup.method">method</a> : Ivp.method,
    <a href="#fld-nag_ode_ivp_rk_setup.rtol">rtol</a> : real,
    <a href="#fld-nag_ode_ivp_rk_setup.atol">atol</a> : real,
    <a href="#fld-nag_ode_ivp_rk_setup.initialstep">initialStep</a> : real option,
    <a href="#fld-nag_ode_ivp_rk_setup.maxstep">maxStep</a> : real option
  } -&gt; Ivp.options
  val <a href="#val-d02pe">d02pe</a> : Ivp.options -&gt; {
    <a href="#fld-d02pe.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02pe.t0">t0</a> : real,
    <a href="#fld-d02pe.t1">t1</a> : real,
    <a href="#fld-d02pe.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02pe.events">events</a> : Ivp.event_spec list
  } -&gt; Ivp.solution
  val <a href="#val-nag_ode_ivp_rk_range">nag_ode_ivp_rk_range</a> : Ivp.options -&gt; {
    <a href="#fld-nag_ode_ivp_rk_range.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_rk_range.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_rk_range.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_rk_range.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_rk_range.events">events</a> : Ivp.event_spec list
  } -&gt; Ivp.solution
  val <a href="#val-d02cj">d02cj</a> : {
    <a href="#fld-d02cj.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02cj.t0">t0</a> : real,
    <a href="#fld-d02cj.t1">t1</a> : real,
    <a href="#fld-d02cj.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02cj.tol">tol</a> : real,
    <a href="#fld-d02cj.event">event</a> : (real * RealVector.vector -&gt; real) option
  } -&gt; Ivp.solution
  val <a href="#val-nag_ode_ivp_adams_roots">nag_ode_ivp_adams_roots</a> : {
    <a href="#fld-nag_ode_ivp_adams_roots.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_adams_roots.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_adams_roots.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_adams_roots.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_adams_roots.tol">tol</a> : real,
    <a href="#fld-nag_ode_ivp_adams_roots.event">event</a> : (real * RealVector.vector -&gt; real) option
  } -&gt; Ivp.solution
  val <a href="#val-d02qf">d02qf</a> : {
    <a href="#fld-d02qf.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02qf.t0">t0</a> : real,
    <a href="#fld-d02qf.t1">t1</a> : real,
    <a href="#fld-d02qf.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02qf.rtol">rtol</a> : real,
    <a href="#fld-d02qf.atol">atol</a> : real,
    <a href="#fld-d02qf.events">events</a> : Ivp.event_spec list
  } -&gt; Ivp.solution
  val <a href="#val-nag_ode_ivp_adams_gen">nag_ode_ivp_adams_gen</a> : {
    <a href="#fld-nag_ode_ivp_adams_gen.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_adams_gen.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_adams_gen.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_adams_gen.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_adams_gen.rtol">rtol</a> : real,
    <a href="#fld-nag_ode_ivp_adams_gen.atol">atol</a> : real,
    <a href="#fld-nag_ode_ivp_adams_gen.events">events</a> : Ivp.event_spec list
  } -&gt; Ivp.solution
  val <a href="#val-d02ej">d02ej</a> : {
    <a href="#fld-d02ej.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02ej.jacobian">jacobian</a> : (real * RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-d02ej.t0">t0</a> : real,
    <a href="#fld-d02ej.t1">t1</a> : real,
    <a href="#fld-d02ej.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02ej.tol">tol</a> : real,
    <a href="#fld-d02ej.event">event</a> : (real * RealVector.vector -&gt; real) option
  } -&gt; Ivp.solution
  val <a href="#val-nag_ode_ivp_bdf_roots">nag_ode_ivp_bdf_roots</a> : {
    <a href="#fld-nag_ode_ivp_bdf_roots.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_bdf_roots.jacobian">jacobian</a> : (real * RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-nag_ode_ivp_bdf_roots.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_bdf_roots.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_bdf_roots.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_bdf_roots.tol">tol</a> : real,
    <a href="#fld-nag_ode_ivp_bdf_roots.event">event</a> : (real * RealVector.vector -&gt; real) option
  } -&gt; Ivp.solution
  val <a href="#val-d02mv">d02mv</a> : {
    <a href="#fld-d02mv.rtol">rtol</a> : real,
    <a href="#fld-d02mv.atol">atol</a> : real,
    <a href="#fld-d02mv.maxorder">maxOrder</a> : int option,
    <a href="#fld-d02mv.initialstep">initialStep</a> : real option,
    <a href="#fld-d02mv.maxstep">maxStep</a> : real option
  } -&gt; Dae.options
  val <a href="#val-nag_ode_ivp_stiff_dassl_setup">nag_ode_ivp_stiff_dassl_setup</a> : {
    <a href="#fld-nag_ode_ivp_stiff_dassl_setup.rtol">rtol</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_dassl_setup.atol">atol</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_dassl_setup.maxorder">maxOrder</a> : int option,
    <a href="#fld-nag_ode_ivp_stiff_dassl_setup.initialstep">initialStep</a> : real option,
    <a href="#fld-nag_ode_ivp_stiff_dassl_setup.maxstep">maxStep</a> : real option
  } -&gt; Dae.options
  val <a href="#val-d02nb">d02nb</a> : Dae.options -&gt; {
    <a href="#fld-d02nb.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02nb.jacobian">jacobian</a> : (real * RealVector.vector * RealVector.vector * real -&gt; Tensor.f64) option,
    <a href="#fld-d02nb.t0">t0</a> : real,
    <a href="#fld-d02nb.t1">t1</a> : real,
    <a href="#fld-d02nb.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02nb.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-d02nb.varkinds">varKinds</a> : Dae.var_kind vector option
  } -&gt; Dae.solution
  val <a href="#val-nag_ode_ivp_stiff_full_jac">nag_ode_ivp_stiff_full_jac</a> : Dae.options -&gt; {
    <a href="#fld-nag_ode_ivp_stiff_full_jac.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_full_jac.jacobian">jacobian</a> : (real * RealVector.vector * RealVector.vector * real -&gt; Tensor.f64) option,
    <a href="#fld-nag_ode_ivp_stiff_full_jac.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_full_jac.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_full_jac.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_full_jac.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_full_jac.varkinds">varKinds</a> : Dae.var_kind vector option
  } -&gt; Dae.solution
  val <a href="#val-d02nc">d02nc</a> : Dae.options -&gt; {
    <a href="#fld-d02nc.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02nc.ml">ml</a> : int,
    <a href="#fld-d02nc.mu">mu</a> : int,
    <a href="#fld-d02nc.t0">t0</a> : real,
    <a href="#fld-d02nc.t1">t1</a> : real,
    <a href="#fld-d02nc.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02nc.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-d02nc.varkinds">varKinds</a> : Dae.var_kind vector option
  } -&gt; Dae.solution
  val <a href="#val-nag_ode_ivp_stiff_band_jac">nag_ode_ivp_stiff_band_jac</a> : Dae.options -&gt; {
    <a href="#fld-nag_ode_ivp_stiff_band_jac.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.ml">ml</a> : int,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.mu">mu</a> : int,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_band_jac.varkinds">varKinds</a> : Dae.var_kind vector option
  } -&gt; Dae.solution
  val <a href="#val-d02ne">d02ne</a> : Dae.options -&gt; {
    <a href="#fld-d02ne.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02ne.pattern">pattern</a> : SparseMat.bool_t option,
    <a href="#fld-d02ne.jacobian">jacobian</a> : (real * RealVector.vector * RealVector.vector * real -&gt; SparseMat.f64) option,
    <a href="#fld-d02ne.t0">t0</a> : real,
    <a href="#fld-d02ne.t1">t1</a> : real,
    <a href="#fld-d02ne.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02ne.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-d02ne.varkinds">varKinds</a> : Dae.var_kind vector option
  } -&gt; Dae.solution
  val <a href="#val-nag_ode_ivp_stiff_spar_jac">nag_ode_ivp_stiff_spar_jac</a> : Dae.options -&gt; {
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.pattern">pattern</a> : SparseMat.bool_t option,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.jacobian">jacobian</a> : (real * RealVector.vector * RealVector.vector * real -&gt; SparseMat.f64) option,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_stiff_spar_jac.varkinds">varKinds</a> : Dae.var_kind vector option
  } -&gt; Dae.solution
  val <a href="#val-d02ga">d02ga</a> : {
    <a href="#fld-d02ga.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02ga.bc">bc</a> : RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02ga.xs">xs</a> : RealVector.vector,
    <a href="#fld-d02ga.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-d02ga.tol">tol</a> : real
  } -&gt; Bvp.solution
  val <a href="#val-nag_ode_bvp_fd_nonlin_fixedbc">nag_ode_bvp_fd_nonlin_fixedbc</a> : {
    <a href="#fld-nag_ode_bvp_fd_nonlin_fixedbc.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_fd_nonlin_fixedbc.bc">bc</a> : RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_fd_nonlin_fixedbc.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_ode_bvp_fd_nonlin_fixedbc.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-nag_ode_bvp_fd_nonlin_fixedbc.tol">tol</a> : real
  } -&gt; Bvp.solution
  val <a href="#val-d02gb">d02gb</a> : {
    <a href="#fld-d02gb.coeffc">coeffC</a> : real -&gt; Tensor.f64,
    <a href="#fld-d02gb.forcingd">forcingD</a> : real -&gt; RealVector.vector,
    <a href="#fld-d02gb.bca">bcA</a> : Tensor.f64,
    <a href="#fld-d02gb.bcb">bcB</a> : Tensor.f64,
    <a href="#fld-d02gb.gamma">gamma</a> : RealVector.vector,
    <a href="#fld-d02gb.xs">xs</a> : RealVector.vector,
    <a href="#fld-d02gb.tol">tol</a> : real
  } -&gt; Bvp.solution
  val <a href="#val-nag_ode_bvp_fd_lin_gen">nag_ode_bvp_fd_lin_gen</a> : {
    <a href="#fld-nag_ode_bvp_fd_lin_gen.coeffc">coeffC</a> : real -&gt; Tensor.f64,
    <a href="#fld-nag_ode_bvp_fd_lin_gen.forcingd">forcingD</a> : real -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_fd_lin_gen.bca">bcA</a> : Tensor.f64,
    <a href="#fld-nag_ode_bvp_fd_lin_gen.bcb">bcB</a> : Tensor.f64,
    <a href="#fld-nag_ode_bvp_fd_lin_gen.gamma">gamma</a> : RealVector.vector,
    <a href="#fld-nag_ode_bvp_fd_lin_gen.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_ode_bvp_fd_lin_gen.tol">tol</a> : real
  } -&gt; Bvp.solution
  val <a href="#val-d02ha">d02ha</a> : {
    <a href="#fld-d02ha.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02ha.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02ha.xs">xs</a> : RealVector.vector,
    <a href="#fld-d02ha.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-d02ha.pinit">pInit</a> : RealVector.vector,
    <a href="#fld-d02ha.tol">tol</a> : real
  } -&gt; Bvp.solution
  val <a href="#val-nag_ode_bvp_shoot_bval">nag_ode_bvp_shoot_bval</a> : {
    <a href="#fld-nag_ode_bvp_shoot_bval.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_shoot_bval.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_shoot_bval.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_ode_bvp_shoot_bval.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-nag_ode_bvp_shoot_bval.pinit">pInit</a> : RealVector.vector,
    <a href="#fld-nag_ode_bvp_shoot_bval.tol">tol</a> : real
  } -&gt; Bvp.solution
  val <a href="#val-d02tv">d02tv</a> : {
    <a href="#fld-d02tv.order">order</a> : Bvp.collocation_order,
    <a href="#fld-d02tv.tol">tol</a> : real,
    <a href="#fld-d02tv.maxmeshnodes">maxMeshNodes</a> : int
  } -&gt; Bvp.collocate_options
  val <a href="#val-nag_ode_bvp_coll_nlin_setup">nag_ode_bvp_coll_nlin_setup</a> : {
    <a href="#fld-nag_ode_bvp_coll_nlin_setup.order">order</a> : Bvp.collocation_order,
    <a href="#fld-nag_ode_bvp_coll_nlin_setup.tol">tol</a> : real,
    <a href="#fld-nag_ode_bvp_coll_nlin_setup.maxmeshnodes">maxMeshNodes</a> : int
  } -&gt; Bvp.collocate_options
  val <a href="#val-d02tk">d02tk</a> : Bvp.collocate_options -&gt; {
    <a href="#fld-d02tk.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02tk.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02tk.xs">xs</a> : RealVector.vector,
    <a href="#fld-d02tk.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-d02tk.pinit">pInit</a> : RealVector.vector
  } -&gt; Bvp.solution
  val <a href="#val-nag_ode_bvp_coll_nlin_solve">nag_ode_bvp_coll_nlin_solve</a> : Bvp.collocate_options -&gt; {
    <a href="#fld-nag_ode_bvp_coll_nlin_solve.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_coll_nlin_solve.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_bvp_coll_nlin_solve.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_ode_bvp_coll_nlin_solve.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-nag_ode_bvp_coll_nlin_solve.pinit">pInit</a> : RealVector.vector
  } -&gt; Bvp.solution
  val <a href="#val-d02tz">d02tz</a> : Bvp.solution * real -&gt; {<a href="#fld-d02tz.y">y</a> : RealVector.vector, <a href="#fld-d02tz.yp">yp</a> : RealVector.vector}
  val <a href="#val-nag_ode_bvp_coll_nlin_interp">nag_ode_bvp_coll_nlin_interp</a> : Bvp.solution * real -&gt; {<a href="#fld-nag_ode_bvp_coll_nlin_interp.y">y</a> : RealVector.vector, <a href="#fld-nag_ode_bvp_coll_nlin_interp.yp">yp</a> : RealVector.vector}
  val <a href="#val-d02ka">d02ka</a> : {
    <a href="#fld-d02ka.p">p</a> : real -&gt; real,
    <a href="#fld-d02ka.q">q</a> : real -&gt; real,
    <a href="#fld-d02ka.w">w</a> : real -&gt; real,
    <a href="#fld-d02ka.a">a</a> : real,
    <a href="#fld-d02ka.b">b</a> : real,
    <a href="#fld-d02ka.alphaa">alphaA</a> : real,
    <a href="#fld-d02ka.betaa">betaA</a> : real,
    <a href="#fld-d02ka.alphab">alphaB</a> : real,
    <a href="#fld-d02ka.betab">betaB</a> : real,
    <a href="#fld-d02ka.k">k</a> : int,
    <a href="#fld-d02ka.tol">tol</a> : real
  } -&gt; SturmLiouville.eigenvalue_result
  val <a href="#val-nag_ode_sl2_reg_finite">nag_ode_sl2_reg_finite</a> : {
    <a href="#fld-nag_ode_sl2_reg_finite.p">p</a> : real -&gt; real,
    <a href="#fld-nag_ode_sl2_reg_finite.q">q</a> : real -&gt; real,
    <a href="#fld-nag_ode_sl2_reg_finite.w">w</a> : real -&gt; real,
    <a href="#fld-nag_ode_sl2_reg_finite.a">a</a> : real,
    <a href="#fld-nag_ode_sl2_reg_finite.b">b</a> : real,
    <a href="#fld-nag_ode_sl2_reg_finite.alphaa">alphaA</a> : real,
    <a href="#fld-nag_ode_sl2_reg_finite.betaa">betaA</a> : real,
    <a href="#fld-nag_ode_sl2_reg_finite.alphab">alphaB</a> : real,
    <a href="#fld-nag_ode_sl2_reg_finite.betab">betaB</a> : real,
    <a href="#fld-nag_ode_sl2_reg_finite.k">k</a> : int,
    <a href="#fld-nag_ode_sl2_reg_finite.tol">tol</a> : real
  } -&gt; SturmLiouville.eigenvalue_result
  val <a href="#val-d02kd">d02kd</a> : {
    <a href="#fld-d02kd.problem">problem</a> : SturmLiouville.problem,
    <a href="#fld-d02kd.k">k</a> : int,
    <a href="#fld-d02kd.tol">tol</a> : real,
    <a href="#fld-d02kd.splitpoint">splitPoint</a> : real option
  } -&gt; SturmLiouville.eigenvalue_result
  val <a href="#val-nag_ode_sl2_brk_finite">nag_ode_sl2_brk_finite</a> : {
    <a href="#fld-nag_ode_sl2_brk_finite.problem">problem</a> : SturmLiouville.problem,
    <a href="#fld-nag_ode_sl2_brk_finite.k">k</a> : int,
    <a href="#fld-nag_ode_sl2_brk_finite.tol">tol</a> : real,
    <a href="#fld-nag_ode_sl2_brk_finite.splitpoint">splitPoint</a> : real option
  } -&gt; SturmLiouville.eigenvalue_result
  val <a href="#val-d02ke">d02ke</a> : {
    <a href="#fld-d02ke.problem">problem</a> : SturmLiouville.problem,
    <a href="#fld-d02ke.k">k</a> : int,
    <a href="#fld-d02ke.tol">tol</a> : real,
    <a href="#fld-d02ke.splitpoint">splitPoint</a> : real option,
    <a href="#fld-d02ke.outputnodes">outputNodes</a> : int
  } -&gt; SturmLiouville.eigenpair_result
  val <a href="#val-nag_ode_sl2_brk_finite_ef">nag_ode_sl2_brk_finite_ef</a> : {
    <a href="#fld-nag_ode_sl2_brk_finite_ef.problem">problem</a> : SturmLiouville.problem,
    <a href="#fld-nag_ode_sl2_brk_finite_ef.k">k</a> : int,
    <a href="#fld-nag_ode_sl2_brk_finite_ef.tol">tol</a> : real,
    <a href="#fld-nag_ode_sl2_brk_finite_ef.splitpoint">splitPoint</a> : real option,
    <a href="#fld-nag_ode_sl2_brk_finite_ef.outputnodes">outputNodes</a> : int
  } -&gt; SturmLiouville.eigenpair_result
end
</pre>

## Explicit Runge-Kutta IVP (\`D02PV\`, \`D02PE\`)

### <a name="val-d02pv"></a>`d02pv`

```sml
val d02pv : {
  method : Ivp.method,
  rtol : real,
  atol : real,
  initialStep : real option,
  maxStep : real option
} -> Ivp.options
```

`d02pv args` constructs explicit RK solver options for `RK23`, `RK45`, or `DOP853`.

**Equivalents** NAG [`d02pv`](#val-d02pv) ([`nag_ode_ivp_rk_setup`](#val-nag_ode_ivp_rk_setup)); [`Ivp.defaultOptions`](../../../math/diffeq/sig/IVP.md#val-defaultoptions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02pv.method"></a>`method` | `Ivp.method` |  |
| <a name="fld-d02pv.rtol"></a>`rtol` | `real` |  |
| <a name="fld-d02pv.atol"></a>`atol` | `real` |  |
| <a name="fld-d02pv.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-d02pv.maxstep"></a>`maxStep` | `real option` |  |

### <a name="val-nag_ode_ivp_rk_setup"></a>`nag_ode_ivp_rk_setup`

```sml
val nag_ode_ivp_rk_setup : {
  method : Ivp.method,
  rtol : real,
  atol : real,
  initialStep : real option,
  maxStep : real option
} -> Ivp.options
```

`nag_ode_ivp_rk_setup args` constructs explicit RK solver options ([`d02pv`](#val-d02pv)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_rk_setup.method"></a>`method` | `Ivp.method` |  |
| <a name="fld-nag_ode_ivp_rk_setup.rtol"></a>`rtol` | `real` |  |
| <a name="fld-nag_ode_ivp_rk_setup.atol"></a>`atol` | `real` |  |
| <a name="fld-nag_ode_ivp_rk_setup.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-nag_ode_ivp_rk_setup.maxstep"></a>`maxStep` | `real option` |  |

### <a name="val-d02pe"></a>`d02pe`

```sml
val d02pe : Ivp.options -> {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  events : Ivp.event_spec list
} -> Ivp.solution
```

`d02pe opts prob` integrates a non-stiff IVP over `[t0, t1]` using explicit RK setup `opts`.

**Equivalents** NAG [`d02pe`](#val-d02pe) ([`nag_ode_ivp_rk_range`](#val-nag_ode_ivp_rk_range)); [`Ivp.solve`](../../../math/diffeq/sig/IVP.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02pe.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02pe.t0"></a>`t0` | `real` |  |
| <a name="fld-d02pe.t1"></a>`t1` | `real` |  |
| <a name="fld-d02pe.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02pe.events"></a>`events` | `Ivp.event_spec list` |  |

### <a name="val-nag_ode_ivp_rk_range"></a>`nag_ode_ivp_rk_range`

```sml
val nag_ode_ivp_rk_range : Ivp.options -> {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  events : Ivp.event_spec list
} -> Ivp.solution
```

`nag_ode_ivp_rk_range opts prob` integrates an explicit RK IVP ([`d02pe`](#val-d02pe)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_rk_range.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_rk_range.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_rk_range.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_rk_range.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_rk_range.events"></a>`events` | `Ivp.event_spec list` |  |

## Variable-Order Adams IVP (\`D02CJ\`, \`D02QF\`)

### <a name="val-d02cj"></a>`d02cj`

```sml
val d02cj : {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  tol : real,
  event : (real * RealVector.vector -> real) option
} -> Ivp.solution
```

`d02cj prob` integrates a non-stiff IVP via variable-order Adams with optional root stopping.

**Equivalents** NAG [`d02cj`](#val-d02cj) ([`nag_ode_ivp_adams_roots`](#val-nag_ode_ivp_adams_roots)); [`Ivp.solve`](../../../math/diffeq/sig/IVP.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02cj.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02cj.t0"></a>`t0` | `real` |  |
| <a name="fld-d02cj.t1"></a>`t1` | `real` |  |
| <a name="fld-d02cj.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02cj.tol"></a>`tol` | `real` |  |
| <a name="fld-d02cj.event"></a>`event` | `(real * RealVector.vector -> real) option` |  |

### <a name="val-nag_ode_ivp_adams_roots"></a>`nag_ode_ivp_adams_roots`

```sml
val nag_ode_ivp_adams_roots : {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  tol : real,
  event : (real * RealVector.vector -> real) option
} -> Ivp.solution
```

`nag_ode_ivp_adams_roots prob` integrates via Adams with root stopping ([`d02cj`](#val-d02cj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_adams_roots.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_adams_roots.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_roots.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_roots.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_adams_roots.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_roots.event"></a>`event` | `(real * RealVector.vector -> real) option` |  |

### <a name="val-d02qf"></a>`d02qf`

```sml
val d02qf : {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  rtol : real,
  atol : real,
  events : Ivp.event_spec list
} -> Ivp.solution
```

`d02qf prob` integrates a general IVP via variable-order Adams-Bashforth-Moulton (orders 1-12).

**Equivalents** NAG [`d02qf`](#val-d02qf) ([`nag_ode_ivp_adams_gen`](#val-nag_ode_ivp_adams_gen)); [`Ivp.solve`](../../../math/diffeq/sig/IVP.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02qf.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02qf.t0"></a>`t0` | `real` |  |
| <a name="fld-d02qf.t1"></a>`t1` | `real` |  |
| <a name="fld-d02qf.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02qf.rtol"></a>`rtol` | `real` |  |
| <a name="fld-d02qf.atol"></a>`atol` | `real` |  |
| <a name="fld-d02qf.events"></a>`events` | `Ivp.event_spec list` |  |

### <a name="val-nag_ode_ivp_adams_gen"></a>`nag_ode_ivp_adams_gen`

```sml
val nag_ode_ivp_adams_gen : {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  rtol : real,
  atol : real,
  events : Ivp.event_spec list
} -> Ivp.solution
```

`nag_ode_ivp_adams_gen prob` integrates a general IVP via Adams-Bashforth-Moulton ([`d02qf`](#val-d02qf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_adams_gen.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_adams_gen.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_gen.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_gen.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_adams_gen.rtol"></a>`rtol` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_gen.atol"></a>`atol` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_gen.events"></a>`events` | `Ivp.event_spec list` |  |

## Stiff BDF &amp; DAE Solvers (\`D02EJ\`, \`D02MV\`, \`D02NB\`, \`D02NC\`, \`D02NE\`)

### <a name="val-d02ej"></a>`d02ej`

```sml
val d02ej : {
  rhs : real * RealVector.vector -> RealVector.vector,
  jacobian : (real * RealVector.vector -> Tensor.f64) option,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  tol : real,
  event : (real * RealVector.vector -> real) option
} -> Ivp.solution
```

`d02ej prob` integrates a stiff IVP via BDF with optional analytic Jacobian and root stopping.

**Equivalents** NAG [`d02ej`](#val-d02ej) ([`nag_ode_ivp_bdf_roots`](#val-nag_ode_ivp_bdf_roots)); [`Ivp.solve`](../../../math/diffeq/sig/IVP.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02ej.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02ej.jacobian"></a>`jacobian` | `(real * RealVector.vector -> Tensor.f64) option` |  |
| <a name="fld-d02ej.t0"></a>`t0` | `real` |  |
| <a name="fld-d02ej.t1"></a>`t1` | `real` |  |
| <a name="fld-d02ej.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02ej.tol"></a>`tol` | `real` |  |
| <a name="fld-d02ej.event"></a>`event` | `(real * RealVector.vector -> real) option` |  |

### <a name="val-nag_ode_ivp_bdf_roots"></a>`nag_ode_ivp_bdf_roots`

```sml
val nag_ode_ivp_bdf_roots : {
  rhs : real * RealVector.vector -> RealVector.vector,
  jacobian : (real * RealVector.vector -> Tensor.f64) option,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  tol : real,
  event : (real * RealVector.vector -> real) option
} -> Ivp.solution
```

`nag_ode_ivp_bdf_roots prob` integrates a stiff IVP via BDF with root stopping ([`d02ej`](#val-d02ej)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_bdf_roots.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_bdf_roots.jacobian"></a>`jacobian` | `(real * RealVector.vector -> Tensor.f64) option` |  |
| <a name="fld-nag_ode_ivp_bdf_roots.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_bdf_roots.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_bdf_roots.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_bdf_roots.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_ode_ivp_bdf_roots.event"></a>`event` | `(real * RealVector.vector -> real) option` |  |

### <a name="val-d02mv"></a>`d02mv`

```sml
val d02mv : {
  rtol : real,
  atol : real,
  maxOrder : int option,
  initialStep : real option,
  maxStep : real option
} -> Dae.options
```

`d02mv args` constructs stiff BDF/DASSL solver options for [`d02nb`](#val-d02nb), [`d02nc`](#val-d02nc), and [`d02ne`](#val-d02ne).

**Equivalents** NAG [`d02mv`](#val-d02mv) ([`nag_ode_ivp_stiff_dassl_setup`](#val-nag_ode_ivp_stiff_dassl_setup)); [`Dae.defaultOptions`](../../../math/diffeq/sig/DAE.md#val-defaultoptions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02mv.rtol"></a>`rtol` | `real` |  |
| <a name="fld-d02mv.atol"></a>`atol` | `real` |  |
| <a name="fld-d02mv.maxorder"></a>`maxOrder` | `int option` |  |
| <a name="fld-d02mv.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-d02mv.maxstep"></a>`maxStep` | `real option` |  |

### <a name="val-nag_ode_ivp_stiff_dassl_setup"></a>`nag_ode_ivp_stiff_dassl_setup`

```sml
val nag_ode_ivp_stiff_dassl_setup : {
  rtol : real,
  atol : real,
  maxOrder : int option,
  initialStep : real option,
  maxStep : real option
} -> Dae.options
```

`nag_ode_ivp_stiff_dassl_setup args` constructs stiff BDF/DASSL options ([`d02mv`](#val-d02mv)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_stiff_dassl_setup.rtol"></a>`rtol` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_dassl_setup.atol"></a>`atol` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_dassl_setup.maxorder"></a>`maxOrder` | `int option` |  |
| <a name="fld-nag_ode_ivp_stiff_dassl_setup.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-nag_ode_ivp_stiff_dassl_setup.maxstep"></a>`maxStep` | `real option` |  |

### <a name="val-d02nb"></a>`d02nb`

```sml
val d02nb : Dae.options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  jacobian : (real * RealVector.vector * RealVector.vector * real -> Tensor.f64) option,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : Dae.var_kind vector option
} -> Dae.solution
```

`d02nb opts prob` integrates an implicit stiff ODE/DAE `F(t, y, y') = 0` using a dense Jacobian.

**Equivalents** NAG [`d02nb`](#val-d02nb) ([`nag_ode_ivp_stiff_full_jac`](#val-nag_ode_ivp_stiff_full_jac)); [`Dae.solve`](../../../math/diffeq/sig/DAE.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02nb.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02nb.jacobian"></a>`jacobian` | `(real * RealVector.vector * RealVector.vector * real -> Tensor.f64) option` |  |
| <a name="fld-d02nb.t0"></a>`t0` | `real` |  |
| <a name="fld-d02nb.t1"></a>`t1` | `real` |  |
| <a name="fld-d02nb.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02nb.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-d02nb.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |

### <a name="val-nag_ode_ivp_stiff_full_jac"></a>`nag_ode_ivp_stiff_full_jac`

```sml
val nag_ode_ivp_stiff_full_jac : Dae.options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  jacobian : (real * RealVector.vector * RealVector.vector * real -> Tensor.f64) option,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : Dae.var_kind vector option
} -> Dae.solution
```

`nag_ode_ivp_stiff_full_jac opts prob` integrates a stiff DAE with dense Jacobian ([`d02nb`](#val-d02nb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_stiff_full_jac.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_full_jac.jacobian"></a>`jacobian` | `(real * RealVector.vector * RealVector.vector * real -> Tensor.f64) option` |  |
| <a name="fld-nag_ode_ivp_stiff_full_jac.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_full_jac.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_full_jac.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_full_jac.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_full_jac.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |

### <a name="val-d02nc"></a>`d02nc`

```sml
val d02nc : Dae.options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  ml : int,
  mu : int,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : Dae.var_kind vector option
} -> Dae.solution
```

`d02nc opts prob` integrates an implicit stiff ODE/DAE using a banded Jacobian of bandwidth `(ml, mu)`.

**Equivalents** NAG [`d02nc`](#val-d02nc) ([`nag_ode_ivp_stiff_band_jac`](#val-nag_ode_ivp_stiff_band_jac)); [`Dae.solve`](../../../math/diffeq/sig/DAE.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02nc.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02nc.ml"></a>`ml` | `int` |  |
| <a name="fld-d02nc.mu"></a>`mu` | `int` |  |
| <a name="fld-d02nc.t0"></a>`t0` | `real` |  |
| <a name="fld-d02nc.t1"></a>`t1` | `real` |  |
| <a name="fld-d02nc.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02nc.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-d02nc.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |

### <a name="val-nag_ode_ivp_stiff_band_jac"></a>`nag_ode_ivp_stiff_band_jac`

```sml
val nag_ode_ivp_stiff_band_jac : Dae.options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  ml : int,
  mu : int,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : Dae.var_kind vector option
} -> Dae.solution
```

`nag_ode_ivp_stiff_band_jac opts prob` integrates a stiff DAE with banded Jacobian ([`d02nc`](#val-d02nc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_stiff_band_jac.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.ml"></a>`ml` | `int` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.mu"></a>`mu` | `int` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_band_jac.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |

### <a name="val-d02ne"></a>`d02ne`

```sml
val d02ne : Dae.options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  pattern : SparseMat.bool_t option,
  jacobian : (real * RealVector.vector * RealVector.vector * real -> SparseMat.f64) option,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : Dae.var_kind vector option
} -> Dae.solution
```

`d02ne opts prob` integrates an implicit stiff ODE/DAE using a sparse Jacobian or pattern.

**Equivalents** NAG [`d02ne`](#val-d02ne) ([`nag_ode_ivp_stiff_spar_jac`](#val-nag_ode_ivp_stiff_spar_jac)); [`Dae.solve`](../../../math/diffeq/sig/DAE.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02ne.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02ne.pattern"></a>`pattern` | `SparseMat.bool_t option` |  |
| <a name="fld-d02ne.jacobian"></a>`jacobian` | `(real * RealVector.vector * RealVector.vector * real -> SparseMat.f64) option` |  |
| <a name="fld-d02ne.t0"></a>`t0` | `real` |  |
| <a name="fld-d02ne.t1"></a>`t1` | `real` |  |
| <a name="fld-d02ne.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02ne.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-d02ne.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |

### <a name="val-nag_ode_ivp_stiff_spar_jac"></a>`nag_ode_ivp_stiff_spar_jac`

```sml
val nag_ode_ivp_stiff_spar_jac : Dae.options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  pattern : SparseMat.bool_t option,
  jacobian : (real * RealVector.vector * RealVector.vector * real -> SparseMat.f64) option,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : Dae.var_kind vector option
} -> Dae.solution
```

`nag_ode_ivp_stiff_spar_jac opts prob` integrates a stiff DAE with sparse Jacobian ([`d02ne`](#val-d02ne)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.pattern"></a>`pattern` | `SparseMat.bool_t option` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.jacobian"></a>`jacobian` | `(real * RealVector.vector * RealVector.vector * real -> SparseMat.f64) option` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_stiff_spar_jac.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |

## Boundary-Value Problems (\`D02GA\`, \`D02GB\`, \`D02HA\`, \`D02TV\`, \`D02TK\`, \`D02TZ\`)

### <a name="val-d02ga"></a>`d02ga`

```sml
val d02ga : {
  rhs : real * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  tol : real
} -> Bvp.solution
```

`d02ga prob` solves a nonlinear two-point BVP via finite differences with deferred correction.

**Equivalents** NAG [`d02ga`](#val-d02ga) ([`nag_ode_bvp_fd_nonlin_fixedbc`](#val-nag_ode_bvp_fd_nonlin_fixedbc)); [`Bvp.deferredCorr`](../../../math/diffeq/sig/BVP.md#val-deferredcorr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02ga.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02ga.bc"></a>`bc` | `RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02ga.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d02ga.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-d02ga.tol"></a>`tol` | `real` |  |

### <a name="val-nag_ode_bvp_fd_nonlin_fixedbc"></a>`nag_ode_bvp_fd_nonlin_fixedbc`

```sml
val nag_ode_bvp_fd_nonlin_fixedbc : {
  rhs : real * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  tol : real
} -> Bvp.solution
```

`nag_ode_bvp_fd_nonlin_fixedbc prob` solves a nonlinear BVP via deferred-correction FD ([`d02ga`](#val-d02ga)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_bvp_fd_nonlin_fixedbc.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_fd_nonlin_fixedbc.bc"></a>`bc` | `RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_fd_nonlin_fixedbc.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_fd_nonlin_fixedbc.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-nag_ode_bvp_fd_nonlin_fixedbc.tol"></a>`tol` | `real` |  |

### <a name="val-d02gb"></a>`d02gb`

```sml
val d02gb : {
  coeffC : real -> Tensor.f64,
  forcingD : real -> RealVector.vector,
  bcA : Tensor.f64,
  bcB : Tensor.f64,
  gamma : RealVector.vector,
  xs : RealVector.vector,
  tol : real
} -> Bvp.solution
```

`d02gb prob` solves a linear two-point BVP `y' = C(x) y + d(x)`, `A y(a) + B y(b) = gamma` via deferred-correction FD.

**Equivalents** NAG [`d02gb`](#val-d02gb) ([`nag_ode_bvp_fd_lin_gen`](#val-nag_ode_bvp_fd_lin_gen)); [`Bvp.deferredCorr`](../../../math/diffeq/sig/BVP.md#val-deferredcorr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02gb.coeffc"></a>`coeffC` | `real -> Tensor.f64` |  |
| <a name="fld-d02gb.forcingd"></a>`forcingD` | `real -> RealVector.vector` |  |
| <a name="fld-d02gb.bca"></a>`bcA` | `Tensor.f64` |  |
| <a name="fld-d02gb.bcb"></a>`bcB` | `Tensor.f64` |  |
| <a name="fld-d02gb.gamma"></a>`gamma` | `RealVector.vector` |  |
| <a name="fld-d02gb.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d02gb.tol"></a>`tol` | `real` |  |

### <a name="val-nag_ode_bvp_fd_lin_gen"></a>`nag_ode_bvp_fd_lin_gen`

```sml
val nag_ode_bvp_fd_lin_gen : {
  coeffC : real -> Tensor.f64,
  forcingD : real -> RealVector.vector,
  bcA : Tensor.f64,
  bcB : Tensor.f64,
  gamma : RealVector.vector,
  xs : RealVector.vector,
  tol : real
} -> Bvp.solution
```

`nag_ode_bvp_fd_lin_gen prob` solves a general linear two-point BVP via deferred-correction FD ([`d02gb`](#val-d02gb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_bvp_fd_lin_gen.coeffc"></a>`coeffC` | `real -> Tensor.f64` |  |
| <a name="fld-nag_ode_bvp_fd_lin_gen.forcingd"></a>`forcingD` | `real -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_fd_lin_gen.bca"></a>`bcA` | `Tensor.f64` |  |
| <a name="fld-nag_ode_bvp_fd_lin_gen.bcb"></a>`bcB` | `Tensor.f64` |  |
| <a name="fld-nag_ode_bvp_fd_lin_gen.gamma"></a>`gamma` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_fd_lin_gen.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_fd_lin_gen.tol"></a>`tol` | `real` |  |

### <a name="val-d02ha"></a>`d02ha`

```sml
val d02ha : {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector,
  tol : real
} -> Bvp.solution
```

`d02ha prob` solves a nonlinear two-point BVP with optional unknown parameters via shooting.

**Equivalents** NAG [`d02ha`](#val-d02ha) ([`nag_ode_bvp_shoot_bval`](#val-nag_ode_bvp_shoot_bval)); [`Bvp.shooting`](../../../math/diffeq/sig/BVP.md#val-shooting).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02ha.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02ha.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02ha.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d02ha.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-d02ha.pinit"></a>`pInit` | `RealVector.vector` |  |
| <a name="fld-d02ha.tol"></a>`tol` | `real` |  |

### <a name="val-nag_ode_bvp_shoot_bval"></a>`nag_ode_bvp_shoot_bval`

```sml
val nag_ode_bvp_shoot_bval : {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector,
  tol : real
} -> Bvp.solution
```

`nag_ode_bvp_shoot_bval prob` solves a two-point BVP via single or multiple shooting ([`d02ha`](#val-d02ha)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_bvp_shoot_bval.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_shoot_bval.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_shoot_bval.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_shoot_bval.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-nag_ode_bvp_shoot_bval.pinit"></a>`pInit` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_shoot_bval.tol"></a>`tol` | `real` |  |

### <a name="val-d02tv"></a>`d02tv`

```sml
val d02tv : {
  order : Bvp.collocation_order,
  tol : real,
  maxMeshNodes : int
} -> Bvp.collocate_options
```

`d02tv args` constructs Lobatto IIIA collocation BVP setup options for [`d02tk`](#val-d02tk).

**Equivalents** NAG [`d02tv`](#val-d02tv) ([`nag_ode_bvp_coll_nlin_setup`](#val-nag_ode_bvp_coll_nlin_setup)); [`Bvp.defaultCollocateOptions`](../../../math/diffeq/sig/BVP.md#val-defaultcollocateoptions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02tv.order"></a>`order` | `Bvp.collocation_order` |  |
| <a name="fld-d02tv.tol"></a>`tol` | `real` |  |
| <a name="fld-d02tv.maxmeshnodes"></a>`maxMeshNodes` | `int` |  |

### <a name="val-nag_ode_bvp_coll_nlin_setup"></a>`nag_ode_bvp_coll_nlin_setup`

```sml
val nag_ode_bvp_coll_nlin_setup : {
  order : Bvp.collocation_order,
  tol : real,
  maxMeshNodes : int
} -> Bvp.collocate_options
```

`nag_ode_bvp_coll_nlin_setup args` constructs collocation BVP setup options ([`d02tv`](#val-d02tv)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_bvp_coll_nlin_setup.order"></a>`order` | `Bvp.collocation_order` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_setup.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_setup.maxmeshnodes"></a>`maxMeshNodes` | `int` |  |

### <a name="val-d02tk"></a>`d02tk`

```sml
val d02tk : Bvp.collocate_options -> {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector
} -> Bvp.solution
```

`d02tk opts prob` solves a nonlinear two-point BVP with unknown parameters via Lobatto IIIA collocation.

**Equivalents** NAG [`d02tk`](#val-d02tk) ([`nag_ode_bvp_coll_nlin_solve`](#val-nag_ode_bvp_coll_nlin_solve)); [`Bvp.collocate`](../../../math/diffeq/sig/BVP.md#val-collocate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02tk.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02tk.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02tk.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d02tk.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-d02tk.pinit"></a>`pInit` | `RealVector.vector` |  |

### <a name="val-nag_ode_bvp_coll_nlin_solve"></a>`nag_ode_bvp_coll_nlin_solve`

```sml
val nag_ode_bvp_coll_nlin_solve : Bvp.collocate_options -> {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector
} -> Bvp.solution
```

`nag_ode_bvp_coll_nlin_solve opts prob` solves a nonlinear BVP via collocation ([`d02tk`](#val-d02tk)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_bvp_coll_nlin_solve.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_solve.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_solve.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_solve.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_solve.pinit"></a>`pInit` | `RealVector.vector` |  |

### <a name="val-d02tz"></a>`d02tz`

```sml
val d02tz : Bvp.solution * real -> {y : RealVector.vector, yp : RealVector.vector}
```

`d02tz (sol, x)` evaluates collocation BVP solution `sol` and its first derivative at `x`.

**Equivalents** NAG [`d02tz`](#val-d02tz) ([`nag_ode_bvp_coll_nlin_interp`](#val-nag_ode_bvp_coll_nlin_interp)); [`Bvp.solution`](../../../math/diffeq/sig/BVP.md#type-solution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02tz.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-d02tz.yp"></a>`yp` | `RealVector.vector` |  |

### <a name="val-nag_ode_bvp_coll_nlin_interp"></a>`nag_ode_bvp_coll_nlin_interp`

```sml
val nag_ode_bvp_coll_nlin_interp : Bvp.solution * real -> {y : RealVector.vector, yp : RealVector.vector}
```

`nag_ode_bvp_coll_nlin_interp (sol, x)` evaluates collocation BVP solution and derivative ([`d02tz`](#val-d02tz)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_bvp_coll_nlin_interp.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-nag_ode_bvp_coll_nlin_interp.yp"></a>`yp` | `RealVector.vector` |  |

## Sturm-Liouville Eigenvalue Problems (\`D02KA\`, \`D02KD\`, \`D02KE\`)

### <a name="val-d02ka"></a>`d02ka`

```sml
val d02ka : {
  p : real -> real,
  q : real -> real,
  w : real -> real,
  a : real,
  b : real,
  alphaA : real,
  betaA : real,
  alphaB : real,
  betaB : real,
  k : int,
  tol : real
} -> SturmLiouville.eigenvalue_result
```

`d02ka prob` computes the `k`\-th eigenvalue of a regular finite-domain Sturm-Liouville problem.

**Equivalents** NAG [`d02ka`](#val-d02ka) ([`nag_ode_sl2_reg_finite`](#val-nag_ode_sl2_reg_finite)); [`SturmLiouville.eigenvalue`](../../../math/diffeq/sig/STURM_LIOUVILLE.md#val-eigenvalue).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02ka.p"></a>`p` | `real -> real` |  |
| <a name="fld-d02ka.q"></a>`q` | `real -> real` |  |
| <a name="fld-d02ka.w"></a>`w` | `real -> real` |  |
| <a name="fld-d02ka.a"></a>`a` | `real` |  |
| <a name="fld-d02ka.b"></a>`b` | `real` |  |
| <a name="fld-d02ka.alphaa"></a>`alphaA` | `real` |  |
| <a name="fld-d02ka.betaa"></a>`betaA` | `real` |  |
| <a name="fld-d02ka.alphab"></a>`alphaB` | `real` |  |
| <a name="fld-d02ka.betab"></a>`betaB` | `real` |  |
| <a name="fld-d02ka.k"></a>`k` | `int` |  |
| <a name="fld-d02ka.tol"></a>`tol` | `real` |  |

### <a name="val-nag_ode_sl2_reg_finite"></a>`nag_ode_sl2_reg_finite`

```sml
val nag_ode_sl2_reg_finite : {
  p : real -> real,
  q : real -> real,
  w : real -> real,
  a : real,
  b : real,
  alphaA : real,
  betaA : real,
  alphaB : real,
  betaB : real,
  k : int,
  tol : real
} -> SturmLiouville.eigenvalue_result
```

`nag_ode_sl2_reg_finite prob` computes a regular Sturm-Liouville eigenvalue ([`d02ka`](#val-d02ka)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_sl2_reg_finite.p"></a>`p` | `real -> real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.q"></a>`q` | `real -> real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.w"></a>`w` | `real -> real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.a"></a>`a` | `real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.b"></a>`b` | `real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.alphaa"></a>`alphaA` | `real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.betaa"></a>`betaA` | `real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.alphab"></a>`alphaB` | `real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.betab"></a>`betaB` | `real` |  |
| <a name="fld-nag_ode_sl2_reg_finite.k"></a>`k` | `int` |  |
| <a name="fld-nag_ode_sl2_reg_finite.tol"></a>`tol` | `real` |  |

### <a name="val-d02kd"></a>`d02kd`

```sml
val d02kd : {
  problem : SturmLiouville.problem,
  k : int,
  tol : real,
  splitPoint : real option
} -> SturmLiouville.eigenvalue_result
```

`d02kd prob` computes the `k`\-th eigenvalue of a general regular or singular Sturm-Liouville problem.

**Equivalents** NAG [`d02kd`](#val-d02kd) ([`nag_ode_sl2_brk_finite`](#val-nag_ode_sl2_brk_finite)); [`SturmLiouville.eigenvalue`](../../../math/diffeq/sig/STURM_LIOUVILLE.md#val-eigenvalue).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02kd.problem"></a>`problem` | `SturmLiouville.problem` |  |
| <a name="fld-d02kd.k"></a>`k` | `int` |  |
| <a name="fld-d02kd.tol"></a>`tol` | `real` |  |
| <a name="fld-d02kd.splitpoint"></a>`splitPoint` | `real option` |  |

### <a name="val-nag_ode_sl2_brk_finite"></a>`nag_ode_sl2_brk_finite`

```sml
val nag_ode_sl2_brk_finite : {
  problem : SturmLiouville.problem,
  k : int,
  tol : real,
  splitPoint : real option
} -> SturmLiouville.eigenvalue_result
```

`nag_ode_sl2_brk_finite prob` computes a general Sturm-Liouville eigenvalue ([`d02kd`](#val-d02kd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_sl2_brk_finite.problem"></a>`problem` | `SturmLiouville.problem` |  |
| <a name="fld-nag_ode_sl2_brk_finite.k"></a>`k` | `int` |  |
| <a name="fld-nag_ode_sl2_brk_finite.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_ode_sl2_brk_finite.splitpoint"></a>`splitPoint` | `real option` |  |

### <a name="val-d02ke"></a>`d02ke`

```sml
val d02ke : {
  problem : SturmLiouville.problem,
  k : int,
  tol : real,
  splitPoint : real option,
  outputNodes : int
} -> SturmLiouville.eigenpair_result
```

`d02ke prob` computes the `k`\-th eigenvalue and L2-normalized eigenfunction of a Sturm-Liouville problem.

**Equivalents** NAG [`d02ke`](#val-d02ke) ([`nag_ode_sl2_brk_finite_ef`](#val-nag_ode_sl2_brk_finite_ef)); [`SturmLiouville.eigenpair`](../../../math/diffeq/sig/STURM_LIOUVILLE.md#val-eigenpair).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02ke.problem"></a>`problem` | `SturmLiouville.problem` |  |
| <a name="fld-d02ke.k"></a>`k` | `int` |  |
| <a name="fld-d02ke.tol"></a>`tol` | `real` |  |
| <a name="fld-d02ke.splitpoint"></a>`splitPoint` | `real option` |  |
| <a name="fld-d02ke.outputnodes"></a>`outputNodes` | `int` |  |

### <a name="val-nag_ode_sl2_brk_finite_ef"></a>`nag_ode_sl2_brk_finite_ef`

```sml
val nag_ode_sl2_brk_finite_ef : {
  problem : SturmLiouville.problem,
  k : int,
  tol : real,
  splitPoint : real option,
  outputNodes : int
} -> SturmLiouville.eigenpair_result
```

`nag_ode_sl2_brk_finite_ef prob` computes a Sturm-Liouville eigenvalue and eigenfunction ([`d02ke`](#val-d02ke)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_sl2_brk_finite_ef.problem"></a>`problem` | `SturmLiouville.problem` |  |
| <a name="fld-nag_ode_sl2_brk_finite_ef.k"></a>`k` | `int` |  |
| <a name="fld-nag_ode_sl2_brk_finite_ef.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_ode_sl2_brk_finite_ef.splitpoint"></a>`splitPoint` | `real option` |  |
| <a name="fld-nag_ode_sl2_brk_finite_ef.outputnodes"></a>`outputNodes` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/diffeq/nag\_d02\_sig.sml; do not edit.</sub>
