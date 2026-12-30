# signature NAG_E04

[NAG Compatibility: Optimization &amp; Operations Research (E04, E05, H)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_E04**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 92 of 92 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/opt/nag\_e04\_sig.sml](../../../../../lib/compat/nag/opt/nag_e04_sig.sml) |

## Synopsis

```sml
signature NAG_E04
structure NagE04 :> NAG_E04
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagE04`](../str/NagE04.md) | NAG Mark 31.1 Chapter E04 compatibility facade delegating cleanly to `lib/math/opt` and `lib/math/opt/io` with purely immutable handles and pure step-state reverse communication. | [lib/compat/nag/opt/nag\_e04.sml](../../../../../lib/compat/nag/opt/nag_e04.sml) |

NAG Mark 31.1 Chapter `E04` compatibility facade covering the immutable
handle-based Optimization Modelling Suite ([`e04ra`](#val-e04ra)\-`e04zz`), MPS/SDPA/binary
codecs ([`e04sa`](#val-e04sa), [`e04sb`](#val-e04sb)), LP/QP/SOCP/SDP/NLP/NLLS/DFO solvers ([`e04mt`](#val-e04mt),
[`e04pt`](#val-e04pt), [`e04st`](#val-e04st), [`e04sr`](#val-e04sr), [`e04sv`](#val-e04sv), [`e04kf`](#val-e04kf), [`e04gg`](#val-e04gg), [`e04gn`](#val-e04gn), [`e04jd`](#val-e04jd)/
[`e04je`](#val-e04je), [`e04ff`](#val-e04ff)/[`e04fg`](#val-e04fg)), derivative checker ([`e04ya`](#val-e04ya)), legacy aliases
([`e04ab`](#val-e04ab), [`e04cb`](#val-e04cb), [`e04dg`](#val-e04dg), [`e04fc`](#val-e04fc), [`e04mf`](#val-e04mf), [`e04nc`](#val-e04nc), [`e04nf`](#val-e04nf), [`e04nk`](#val-e04nk),
[`e04nq`](#val-e04nq), [`e04uc`](#val-e04uc), [`e04uf`](#val-e04uf), [`e04wd`](#val-e04wd)), and pure step-state reverse
communication ([`revInit`](#val-revinit), [`revStep`](#val-revstep)).

**Equivalents** NAG Mark 31.1 `E04`; [`OptModel`](../../../math/opt/str/OptModel.md), [`OptCodec`](../../../math/opt/str/OptCodec.md), [`OptIo`](../../../math/opt-io/str/OptIo.md),
[`OptAutograd`](../../../math/opt/str/OptAutograd.md), [`OptLp`](../../../math/opt/str/OptLp.md), [`OptQp`](../../../math/opt/str/OptQp.md), [`OptSocp`](../../../math/opt/str/OptSocp.md), [`OptSdp`](../../../math/opt/str/OptSdp.md), [`OptNlp`](../../../math/opt/str/OptNlp.md), [`OptNls`](../../../math/opt/str/OptNls.md),
[`OptDfo`](../../../math/opt/str/OptDfo.md), [`OptPretty`](../../../math/opt/str/OptPretty.md), [`Optimize`](../../../math/float/str/Optimize.md).

## Contents

[Immutable NOMS Handle Lifecycle (\`e04ra\`, \`e04re\`-\`e04rz\`, \`e04zm\`)](#immutable-noms-handle-lifecycle-e04ra-e04re-e04rz-e04zm) &middot;
[Codecs &amp; Snapshots (\`e04sa\`, \`e04sb\`)](#codecs--snapshots-e04sa-e04sb) &middot;
[Handle-Based NOMS Solvers (\`e04mt\`, \`e04pt\`, \`e04st\`, \`e04sr\`, \`e04sv\`, \`e04kf\`, \`e04gg\`, \`e04gn\`, \`e04jd\`/\`je\`, \`e04ff\`/\`fg\`, \`e04ya\`)](#handle-based-noms-solvers-e04mt-e04pt-e04st-e04sr-e04sv-e04kf-e04gg-e04gn-e04jdje-e04fffg-e04ya) &middot;
[Legacy NAG Chapter \`E04\` Aliases](#legacy-nag-chapter-e04-aliases) &middot;
[Pure Step-State Reverse-Communication Adapter (\`irevcm\`)](#pure-step-state-reverse-communication-adapter-irevcm)

## Interface

<pre>
signature NAG_E04 =
sig
  type <a href="#type-noms_handle">noms_handle</a> = OptModel.t
  type <a href="#type-rev_state">rev_state</a>
  datatype <a href="#type-rev_action">rev_action</a> =
      <a href="#con-revevalobjgrad">RevEvalObjGrad</a> of RealVector.vector
    | <a href="#con-revdone">RevDone</a> of OptNlp.solution
  datatype <a href="#type-rev_response">rev_response</a> =
      <a href="#con-revobjgrad">RevObjGrad</a> of {
        <a href="#fld-revobjgrad.obj">obj</a> : real,
        <a href="#fld-revobjgrad.grad">grad</a> : RealVector.vector
      }
  val <a href="#val-e04ra">e04ra</a> : int -&gt; noms_handle
  val <a href="#val-nag_opt_handle_init">nag_opt_handle_init</a> : int -&gt; noms_handle
  val <a href="#val-e04re">e04re</a> : {<a href="#fld-e04re.coeffs">coeffs</a> : RealVector.vector, <a href="#fld-e04re.offset">offset</a> : real} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_linobj">nag_opt_handle_set_linobj</a> : {<a href="#fld-nag_opt_handle_set_linobj.coeffs">coeffs</a> : RealVector.vector, <a href="#fld-nag_opt_handle_set_linobj.offset">offset</a> : real} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rf">e04rf</a> : {<a href="#fld-e04rf.lin">lin</a> : RealVector.vector option, <a href="#fld-e04rf.quad">quad</a> : SparseMat.f64} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_quadobj">nag_opt_handle_set_quadobj</a> : {<a href="#fld-nag_opt_handle_set_quadobj.lin">lin</a> : RealVector.vector option, <a href="#fld-nag_opt_handle_set_quadobj.quad">quad</a> : SparseMat.f64} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rg">e04rg</a> : OptModel.nonlin_obj -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_nlnobj">nag_opt_handle_set_nlnobj</a> : OptModel.nonlin_obj -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rh">e04rh</a> : {<a href="#fld-e04rh.lower">lower</a> : RealVector.vector, <a href="#fld-e04rh.upper">upper</a> : RealVector.vector} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_simplebounds">nag_opt_handle_set_simplebounds</a> : {<a href="#fld-nag_opt_handle_set_simplebounds.lower">lower</a> : RealVector.vector, <a href="#fld-nag_opt_handle_set_simplebounds.upper">upper</a> : RealVector.vector} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rj">e04rj</a> : OptModel.lin_con list -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_linconstr">nag_opt_handle_set_linconstr</a> : OptModel.lin_con list -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rk">e04rk</a> : OptModel.nonlin_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_nlnconstr">nag_opt_handle_set_nlnconstr</a> : OptModel.nonlin_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rl">e04rl</a> : OptModel.quad_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_qconstr">nag_opt_handle_set_qconstr</a> : OptModel.quad_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rm">e04rm</a> : {
    <a href="#fld-e04rm.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-e04rm.evaljac">evalJac</a> : (RealVector.vector -&gt; Tensor.f64) option
  } -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_nlnls">nag_opt_handle_set_nlnls</a> : {
    <a href="#fld-nag_opt_handle_set_nlnls.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_opt_handle_set_nlnls.evaljac">evalJac</a> : (RealVector.vector -&gt; Tensor.f64) option
  } -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rn">e04rn</a> : OptModel.sdp_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_linmatineq">nag_opt_handle_set_linmatineq</a> : OptModel.sdp_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rp">e04rp</a> : {<a href="#fld-e04rp.idx">idx</a> : int, <a href="#fld-e04rp.kind">kind</a> : OptModel.var_kind} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_property">nag_opt_handle_set_property</a> : {<a href="#fld-nag_opt_handle_set_property.idx">idx</a> : int, <a href="#fld-nag_opt_handle_set_property.kind">kind</a> : OptModel.var_kind} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rq">e04rq</a> : OptModel.soc_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_qconstr_fac">nag_opt_handle_set_qconstr_fac</a> : OptModel.soc_con -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rr">e04rr</a> : {<a href="#fld-e04rr.name">name</a> : string option, <a href="#fld-e04rr.sense">sense</a> : OptLp.sense} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_group">nag_opt_handle_set_group</a> : {<a href="#fld-nag_opt_handle_set_group.name">name</a> : string option, <a href="#fld-nag_opt_handle_set_group.sense">sense</a> : OptLp.sense} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rs">e04rs</a> : (RealVector.vector -&gt; SparseMat.f64) -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_nlnhess">nag_opt_handle_set_nlnhess</a> : (RealVector.vector -&gt; SparseMat.f64) -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04rt">e04rt</a> : {<a href="#fld-e04rt.idx">idx</a> : int, <a href="#fld-e04rt.lower">lower</a> : real, <a href="#fld-e04rt.upper">upper</a> : real} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_set_bound">nag_opt_handle_set_bound</a> : {<a href="#fld-nag_opt_handle_set_bound.idx">idx</a> : int, <a href="#fld-nag_opt_handle_set_bound.lower">lower</a> : real, <a href="#fld-nag_opt_handle_set_bound.upper">upper</a> : real} -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04ru">e04ru</a> : noms_handle -&gt; string
  val <a href="#val-nag_opt_handle_print">nag_opt_handle_print</a> : noms_handle -&gt; string
  val <a href="#val-e04rv">e04rv</a> : string * noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_enable">nag_opt_handle_enable</a> : string * noms_handle -&gt; noms_handle
  val <a href="#val-e04rw">e04rw</a> : string * noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_disable">nag_opt_handle_disable</a> : string * noms_handle -&gt; noms_handle
  val <a href="#val-e04rx">e04rx</a> : noms_handle -&gt; OptModel.summary
  val <a href="#val-nag_opt_handle_get_info">nag_opt_handle_get_info</a> : noms_handle -&gt; OptModel.summary
  val <a href="#val-e04ry">e04ry</a> : string * noms_handle -&gt; OptModel.option_val option
  val <a href="#val-nag_opt_handle_opt_get">nag_opt_handle_opt_get</a> : string * noms_handle -&gt; OptModel.option_val option
  val <a href="#val-e04rz">e04rz</a> : noms_handle -&gt; unit
  val <a href="#val-nag_opt_handle_free">nag_opt_handle_free</a> : noms_handle -&gt; unit
  val <a href="#val-e04zm">e04zm</a> : string * OptModel.option_val -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-nag_opt_handle_opt_set">nag_opt_handle_opt_set</a> : string * OptModel.option_val -&gt; noms_handle -&gt; noms_handle
  val <a href="#val-e04sa">e04sa</a> : OptLimits.t -&gt; string -&gt; noms_handle
  val <a href="#val-e04safile">e04saFile</a> : OptLimits.t -&gt; string -&gt; noms_handle
  val <a href="#val-nag_opt_read_sdpa">nag_opt_read_sdpa</a> : OptLimits.t -&gt; string -&gt; noms_handle
  val <a href="#val-e04sb">e04sb</a> : noms_handle -&gt; Word8Vector.vector
  val <a href="#val-e04sbdecode">e04sbDecode</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; noms_handle
  val <a href="#val-nag_opt_handle_snapshot">nag_opt_handle_snapshot</a> : noms_handle -&gt; Word8Vector.vector
  val <a href="#val-e04mt">e04mt</a> : noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_lp_ipm">nag_opt_handle_solve_lp_ipm</a> : noms_handle -&gt; OptModel.solution
  val <a href="#val-e04pt">e04pt</a> : noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_socp">nag_opt_handle_solve_socp</a> : noms_handle -&gt; OptModel.solution
  val <a href="#val-e04st">e04st</a> : RealVector.vector * noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_ipopt">nag_opt_handle_solve_ipopt</a> : RealVector.vector * noms_handle -&gt; OptModel.solution
  val <a href="#val-e04sr">e04sr</a> : RealVector.vector * noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_sqp">nag_opt_handle_solve_sqp</a> : RealVector.vector * noms_handle -&gt; OptModel.solution
  val <a href="#val-e04sv">e04sv</a> : noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_pennon">nag_opt_handle_solve_pennon</a> : noms_handle -&gt; OptModel.solution
  val <a href="#val-e04kf">e04kf</a> : RealVector.vector * noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_bounds_foas">nag_opt_handle_solve_bounds_foas</a> : RealVector.vector * noms_handle -&gt; OptModel.solution
  val <a href="#val-e04gg">e04gg</a> : OptNls.options -&gt; OptNls.problem -&gt; OptNls.solution
  val <a href="#val-nag_opt_handle_solve_bxnl">nag_opt_handle_solve_bxnl</a> : OptNls.options -&gt; OptNls.problem -&gt; OptNls.solution
  val <a href="#val-e04gn">e04gn</a> : OptNls.options -&gt; OptNls.data_fit_problem -&gt; OptNls.solution
  val <a href="#val-nag_opt_handle_solve_nldf">nag_opt_handle_solve_nldf</a> : OptNls.options -&gt; OptNls.data_fit_problem -&gt; OptNls.solution
  val <a href="#val-e04jd">e04jd</a> : OptDfo.options -&gt; {
    <a href="#fld-e04jd.sense">sense</a> : OptLp.sense,
    <a href="#fld-e04jd.x0">x0</a> : RealVector.vector,
    <a href="#fld-e04jd.collower">colLower</a> : RealVector.vector,
    <a href="#fld-e04jd.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-e04jd.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; OptDfo.solution
  val <a href="#val-e04je">e04je</a> : OptDfo.options -&gt; {
    <a href="#fld-e04je.sense">sense</a> : OptLp.sense,
    <a href="#fld-e04je.x0">x0</a> : RealVector.vector,
    <a href="#fld-e04je.collower">colLower</a> : RealVector.vector,
    <a href="#fld-e04je.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-e04je.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; OptDfo.solution
  val <a href="#val-nag_opt_handle_solve_dfno">nag_opt_handle_solve_dfno</a> : OptDfo.options -&gt; {
    <a href="#fld-nag_opt_handle_solve_dfno.sense">sense</a> : OptLp.sense,
    <a href="#fld-nag_opt_handle_solve_dfno.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_opt_handle_solve_dfno.collower">colLower</a> : RealVector.vector,
    <a href="#fld-nag_opt_handle_solve_dfno.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-nag_opt_handle_solve_dfno.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; OptDfo.solution
  val <a href="#val-e04ff">e04ff</a> : OptDfo.options -&gt; {
    <a href="#fld-e04ff.x0">x0</a> : RealVector.vector,
    <a href="#fld-e04ff.collower">colLower</a> : RealVector.vector,
    <a href="#fld-e04ff.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-e04ff.m">m</a> : int,
    <a href="#fld-e04ff.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector
  } -&gt; OptDfo.ls_solution
  val <a href="#val-e04fg">e04fg</a> : OptDfo.options -&gt; {
    <a href="#fld-e04fg.x0">x0</a> : RealVector.vector,
    <a href="#fld-e04fg.collower">colLower</a> : RealVector.vector,
    <a href="#fld-e04fg.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-e04fg.m">m</a> : int,
    <a href="#fld-e04fg.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector
  } -&gt; OptDfo.ls_solution
  val <a href="#val-nag_opt_handle_solve_dfo_ls">nag_opt_handle_solve_dfo_ls</a> : OptDfo.options -&gt; {
    <a href="#fld-nag_opt_handle_solve_dfo_ls.x0">x0</a> : RealVector.vector,
    <a href="#fld-nag_opt_handle_solve_dfo_ls.collower">colLower</a> : RealVector.vector,
    <a href="#fld-nag_opt_handle_solve_dfo_ls.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-nag_opt_handle_solve_dfo_ls.m">m</a> : int,
    <a href="#fld-nag_opt_handle_solve_dfo_ls.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector
  } -&gt; OptDfo.ls_solution
  val <a href="#val-e04ya">e04ya</a> : OptAutograd.check_options -&gt; {
    <a href="#fld-e04ya.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-e04ya.grad">grad</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-e04ya.fcomplex">fComplex</a> : (Complex.t vector -&gt; Complex.t) option
  } -&gt; RealVector.vector -&gt; OptAutograd.check_report
  val <a href="#val-nag_opt_check_deriv">nag_opt_check_deriv</a> : OptAutograd.check_options -&gt; {
    <a href="#fld-nag_opt_check_deriv.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_opt_check_deriv.grad">grad</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_opt_check_deriv.fcomplex">fComplex</a> : (Complex.t vector -&gt; Complex.t) option
  } -&gt; RealVector.vector -&gt; OptAutograd.check_report
  val <a href="#val-e04ab">e04ab</a> : {<a href="#fld-e04ab.f">f</a> : real -&gt; real, <a href="#fld-e04ab.a">a</a> : real, <a href="#fld-e04ab.b">b</a> : real, <a href="#fld-e04ab.tol">tol</a> : real, <a href="#fld-e04ab.maxiter">maxIter</a> : int} -&gt; Optimize.min1d_result
  val <a href="#val-e04cb">e04cb</a> : OptDfo.options -&gt; {
    <a href="#fld-e04cb.sense">sense</a> : OptLp.sense,
    <a href="#fld-e04cb.x0">x0</a> : RealVector.vector,
    <a href="#fld-e04cb.step">step</a> : RealVector.vector option,
    <a href="#fld-e04cb.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; OptDfo.solution
  val <a href="#val-e04dg">e04dg</a> : {
    <a href="#fld-e04dg.objective">objective</a> : RealVector.vector -&gt; real,
    <a href="#fld-e04dg.grad">grad</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-e04dg.initial">initial</a> : RealVector.vector,
    <a href="#fld-e04dg.gradtol">gradTol</a> : real,
    <a href="#fld-e04dg.maxiter">maxIter</a> : int
  } -&gt; Optimize.opt_result
  val <a href="#val-e04fc">e04fc</a> : {
    <a href="#fld-e04fc.residuals">residuals</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-e04fc.initial">initial</a> : RealVector.vector,
    <a href="#fld-e04fc.tol">tol</a> : real,
    <a href="#fld-e04fc.maxiter">maxIter</a> : int
  } -&gt; Optimize.opt_result
  val <a href="#val-e04mf">e04mf</a> : OptLp.options -&gt; OptLp.problem -&gt; OptLp.solution
  val <a href="#val-e04nc">e04nc</a> : {
    <a href="#fld-e04nc.a">a</a> : Tensor.f64,
    <a href="#fld-e04nc.b">b</a> : RealVector.vector,
    <a href="#fld-e04nc.lower">lower</a> : RealVector.vector,
    <a href="#fld-e04nc.upper">upper</a> : RealVector.vector,
    <a href="#fld-e04nc.tol">tol</a> : real option,
    <a href="#fld-e04nc.maxiter">maxIter</a> : int option,
    <a href="#fld-e04nc.limits">limits</a> : OptLimits.t option
  } -&gt; OptQp.lsq_solution
  val <a href="#val-e04nf">e04nf</a> : OptQp.options -&gt; OptQp.problem -&gt; OptQp.solution
  val <a href="#val-e04nk">e04nk</a> : OptQp.options -&gt; OptQp.problem -&gt; OptQp.solution
  val <a href="#val-e04nq">e04nq</a> : OptQp.options -&gt; OptQp.problem -&gt; OptQp.solution
  val <a href="#val-e04uc">e04uc</a> : OptNlp.options -&gt; OptNlp.problem -&gt; OptNlp.solution
  val <a href="#val-e04uf">e04uf</a> : OptNlp.options -&gt; OptNlp.problem -&gt; OptNlp.solution
  val <a href="#val-e04wd">e04wd</a> : OptNlp.options -&gt; OptNlp.problem -&gt; OptNlp.solution
  val <a href="#val-revinit">revInit</a> : {
    <a href="#fld-revinit.x0">x0</a> : RealVector.vector,
    <a href="#fld-revinit.collower">colLower</a> : RealVector.vector,
    <a href="#fld-revinit.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-revinit.tol">tol</a> : real,
    <a href="#fld-revinit.maxiter">maxIter</a> : int
  } -&gt; rev_state * rev_action
  val <a href="#val-revstep">revStep</a> : rev_state * rev_response -&gt; rev_state * rev_action
end
</pre>

### <a name="type-noms_handle"></a>`noms_handle`

```sml
type noms_handle = OptModel.t
```

Immutable NOMS optimization handle backed directly by [`OptModel`](../../../math/opt/str/OptModel.md) (zero mutable references).

### <a name="type-rev_state"></a>`rev_state`

```sml
type rev_state
```

Pure immutable reverse-communication solver state (`irevcm` adapter, zero mutable references).

### <a name="type-rev_action"></a>`rev_action`

```sml
datatype rev_action =
    RevEvalObjGrad of RealVector.vector
  | RevDone of OptNlp.solution
```

Action requested from the caller by the pure reverse-communication adapter.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-revevalobjgrad"></a>`RevEvalObjGrad` | `RealVector.vector` | Evaluate objective and gradient at the requested point. |
| <a name="con-revdone"></a>`RevDone` | `OptNlp.solution` | Optimization terminated with final solution record. |

### <a name="type-rev_response"></a>`rev_response`

```sml
datatype rev_response =
    RevObjGrad of {
      obj : real,
      grad : RealVector.vector
    }
```

Caller response supplying objective and gradient values to [`revStep`](#val-revstep).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-revobjgrad"></a>`RevObjGrad` | `{ obj : real, grad : RealVector.vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-revobjgrad.obj"></a>`obj` | `real` | Evaluated scalar objective value `f(x)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-revobjgrad.grad"></a>`grad` | `RealVector.vector` | Evaluated gradient vector `grad f(x)`. |

## Immutable NOMS Handle Lifecycle (\`e04ra\`, \`e04re\`-\`e04rz\`, \`e04zm\`)

### <a name="val-e04ra"></a>`e04ra`

```sml
val e04ra : int -> noms_handle
```

`e04ra n` initializes an immutable NOMS handle with `n` unbounded continuous variables.

**Equivalents** NAG [`e04ra`](#val-e04ra) ([`nag_opt_handle_init`](#val-nag_opt_handle_init)).

### <a name="val-nag_opt_handle_init"></a>`nag_opt_handle_init`

```sml
val nag_opt_handle_init : int -> noms_handle
```

`nag_opt_handle_init n` initializes an immutable NOMS handle ([`e04ra`](#val-e04ra)).

### <a name="val-e04re"></a>`e04re`

```sml
val e04re : {coeffs : RealVector.vector, offset : real} -> noms_handle -> noms_handle
```

`e04re spec h` sets the linear objective coefficients and offset on handle `h`.

**Equivalents** NAG [`e04re`](#val-e04re) ([`nag_opt_handle_set_linobj`](#val-nag_opt_handle_set_linobj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04re.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-e04re.offset"></a>`offset` | `real` |  |

### <a name="val-nag_opt_handle_set_linobj"></a>`nag_opt_handle_set_linobj`

```sml
val nag_opt_handle_set_linobj : {coeffs : RealVector.vector, offset : real} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_linobj spec h` sets the linear objective on `h` ([`e04re`](#val-e04re)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_linobj.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_set_linobj.offset"></a>`offset` | `real` |  |

### <a name="val-e04rf"></a>`e04rf`

```sml
val e04rf : {lin : RealVector.vector option, quad : SparseMat.f64} -> noms_handle -> noms_handle
```

`e04rf spec h` sets linear and symmetric sparse quadratic objective terms on `h`.

**Equivalents** NAG [`e04rf`](#val-e04rf) ([`nag_opt_handle_set_quadobj`](#val-nag_opt_handle_set_quadobj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04rf.lin"></a>`lin` | `RealVector.vector option` |  |
| <a name="fld-e04rf.quad"></a>`quad` | `SparseMat.f64` |  |

### <a name="val-nag_opt_handle_set_quadobj"></a>`nag_opt_handle_set_quadobj`

```sml
val nag_opt_handle_set_quadobj : {lin : RealVector.vector option, quad : SparseMat.f64} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_quadobj spec h` sets the quadratic objective on `h` ([`e04rf`](#val-e04rf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_quadobj.lin"></a>`lin` | `RealVector.vector option` |  |
| <a name="fld-nag_opt_handle_set_quadobj.quad"></a>`quad` | `SparseMat.f64` |  |

### <a name="val-e04rg"></a>`e04rg`

```sml
val e04rg : OptModel.nonlin_obj -> noms_handle -> noms_handle
```

`e04rg obj h` attaches a smooth nonlinear objective callback bundle to `h`.

**Equivalents** NAG [`e04rg`](#val-e04rg) ([`nag_opt_handle_set_nlnobj`](#val-nag_opt_handle_set_nlnobj)).

### <a name="val-nag_opt_handle_set_nlnobj"></a>`nag_opt_handle_set_nlnobj`

```sml
val nag_opt_handle_set_nlnobj : OptModel.nonlin_obj -> noms_handle -> noms_handle
```

`nag_opt_handle_set_nlnobj obj h` attaches a nonlinear objective to `h` ([`e04rg`](#val-e04rg)).

### <a name="val-e04rh"></a>`e04rh`

```sml
val e04rh : {lower : RealVector.vector, upper : RealVector.vector} -> noms_handle -> noms_handle
```

`e04rh bounds h` sets simple box bounds for all variables in `h`.

**Equivalents** NAG [`e04rh`](#val-e04rh) ([`nag_opt_handle_set_simplebounds`](#val-nag_opt_handle_set_simplebounds)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04rh.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-e04rh.upper"></a>`upper` | `RealVector.vector` |  |

### <a name="val-nag_opt_handle_set_simplebounds"></a>`nag_opt_handle_set_simplebounds`

```sml
val nag_opt_handle_set_simplebounds : {lower : RealVector.vector, upper : RealVector.vector} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_simplebounds bounds h` sets simple variable bounds ([`e04rh`](#val-e04rh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_simplebounds.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_set_simplebounds.upper"></a>`upper` | `RealVector.vector` |  |

### <a name="val-e04rj"></a>`e04rj`

```sml
val e04rj : OptModel.lin_con list -> noms_handle -> noms_handle
```

`e04rj cons h` appends a list of linear constraints to `h`.

**Equivalents** NAG [`e04rj`](#val-e04rj) ([`nag_opt_handle_set_linconstr`](#val-nag_opt_handle_set_linconstr)).

### <a name="val-nag_opt_handle_set_linconstr"></a>`nag_opt_handle_set_linconstr`

```sml
val nag_opt_handle_set_linconstr : OptModel.lin_con list -> noms_handle -> noms_handle
```

`nag_opt_handle_set_linconstr cons h` appends linear constraints to `h` ([`e04rj`](#val-e04rj)).

### <a name="val-e04rk"></a>`e04rk`

```sml
val e04rk : OptModel.nonlin_con -> noms_handle -> noms_handle
```

`e04rk con h` appends a nonlinear vector constraint block to `h`.

**Equivalents** NAG [`e04rk`](#val-e04rk) ([`nag_opt_handle_set_nlnconstr`](#val-nag_opt_handle_set_nlnconstr)).

### <a name="val-nag_opt_handle_set_nlnconstr"></a>`nag_opt_handle_set_nlnconstr`

```sml
val nag_opt_handle_set_nlnconstr : OptModel.nonlin_con -> noms_handle -> noms_handle
```

`nag_opt_handle_set_nlnconstr con h` appends nonlinear constraints to `h` ([`e04rk`](#val-e04rk)).

### <a name="val-e04rl"></a>`e04rl`

```sml
val e04rl : OptModel.quad_con -> noms_handle -> noms_handle
```

`e04rl con h` appends a quadratic constraint to `h`.

**Equivalents** NAG [`e04rl`](#val-e04rl) ([`nag_opt_handle_set_qconstr`](#val-nag_opt_handle_set_qconstr)).

### <a name="val-nag_opt_handle_set_qconstr"></a>`nag_opt_handle_set_qconstr`

```sml
val nag_opt_handle_set_qconstr : OptModel.quad_con -> noms_handle -> noms_handle
```

`nag_opt_handle_set_qconstr con h` appends a quadratic constraint to `h` ([`e04rl`](#val-e04rl)).

### <a name="val-e04rm"></a>`e04rm`

```sml
val e04rm : {
  evalRes : RealVector.vector -> RealVector.vector,
  evalJac : (RealVector.vector -> Tensor.f64) option
} -> noms_handle -> noms_handle
```

`e04rm spec h` configures a nonlinear least-squares objective `0.5 ||r(x)||_2^2` on `h`.

**Equivalents** NAG [`e04rm`](#val-e04rm) ([`nag_opt_handle_set_nlnls`](#val-nag_opt_handle_set_nlnls)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04rm.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-e04rm.evaljac"></a>`evalJac` | `(RealVector.vector -> Tensor.f64) option` |  |

### <a name="val-nag_opt_handle_set_nlnls"></a>`nag_opt_handle_set_nlnls`

```sml
val nag_opt_handle_set_nlnls : {
  evalRes : RealVector.vector -> RealVector.vector,
  evalJac : (RealVector.vector -> Tensor.f64) option
} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_nlnls spec h` configures an NLLS objective on `h` ([`e04rm`](#val-e04rm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_nlnls.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_opt_handle_set_nlnls.evaljac"></a>`evalJac` | `(RealVector.vector -> Tensor.f64) option` |  |

### <a name="val-e04rn"></a>`e04rn`

```sml
val e04rn : OptModel.sdp_con -> noms_handle -> noms_handle
```

`e04rn con h` appends a linear or bilinear matrix inequality (SDP/BMI) constraint to `h`.

**Equivalents** NAG [`e04rn`](#val-e04rn) ([`nag_opt_handle_set_linmatineq`](#val-nag_opt_handle_set_linmatineq)).

### <a name="val-nag_opt_handle_set_linmatineq"></a>`nag_opt_handle_set_linmatineq`

```sml
val nag_opt_handle_set_linmatineq : OptModel.sdp_con -> noms_handle -> noms_handle
```

`nag_opt_handle_set_linmatineq con h` appends an SDP/BMI matrix inequality ([`e04rn`](#val-e04rn)).

### <a name="val-e04rp"></a>`e04rp`

```sml
val e04rp : {idx : int, kind : OptModel.var_kind} -> noms_handle -> noms_handle
```

`e04rp spec h` sets the integrality kind (`Continuous`, `Integer`, `Binary`) of variable `idx`.

**Equivalents** NAG [`e04rp`](#val-e04rp) ([`nag_opt_handle_set_property`](#val-nag_opt_handle_set_property)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04rp.idx"></a>`idx` | `int` |  |
| <a name="fld-e04rp.kind"></a>`kind` | `OptModel.var_kind` |  |

### <a name="val-nag_opt_handle_set_property"></a>`nag_opt_handle_set_property`

```sml
val nag_opt_handle_set_property : {idx : int, kind : OptModel.var_kind} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_property spec h` sets a variable integrality kind ([`e04rp`](#val-e04rp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_property.idx"></a>`idx` | `int` |  |
| <a name="fld-nag_opt_handle_set_property.kind"></a>`kind` | `OptModel.var_kind` |  |

### <a name="val-e04rq"></a>`e04rq`

```sml
val e04rq : OptModel.soc_con -> noms_handle -> noms_handle
```

`e04rq con h` appends a standard or rotated second-order cone constraint to `h`.

**Equivalents** NAG [`e04rq`](#val-e04rq) ([`nag_opt_handle_set_qconstr_fac`](#val-nag_opt_handle_set_qconstr_fac)).

### <a name="val-nag_opt_handle_set_qconstr_fac"></a>`nag_opt_handle_set_qconstr_fac`

```sml
val nag_opt_handle_set_qconstr_fac : OptModel.soc_con -> noms_handle -> noms_handle
```

`nag_opt_handle_set_qconstr_fac con h` appends a second-order cone constraint ([`e04rq`](#val-e04rq)).

### <a name="val-e04rr"></a>`e04rr`

```sml
val e04rr : {name : string option, sense : OptLp.sense} -> noms_handle -> noms_handle
```

`e04rr spec h` sets model name and optimization sense (`Minimize` or `Maximize`) on `h`.

**Equivalents** NAG [`e04rr`](#val-e04rr) ([`nag_opt_handle_set_group`](#val-nag_opt_handle_set_group)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04rr.name"></a>`name` | `string option` |  |
| <a name="fld-e04rr.sense"></a>`sense` | `OptLp.sense` |  |

### <a name="val-nag_opt_handle_set_group"></a>`nag_opt_handle_set_group`

```sml
val nag_opt_handle_set_group : {name : string option, sense : OptLp.sense} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_group spec h` sets model sense and name ([`e04rr`](#val-e04rr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_group.name"></a>`name` | `string option` |  |
| <a name="fld-nag_opt_handle_set_group.sense"></a>`sense` | `OptLp.sense` |  |

### <a name="val-e04rs"></a>`e04rs`

```sml
val e04rs : (RealVector.vector -> SparseMat.f64) -> noms_handle -> noms_handle
```

`e04rs hess h` attaches or replaces the sparse objective Hessian callback on `h`.

**Equivalents** NAG [`e04rs`](#val-e04rs) ([`nag_opt_handle_set_nlnhess`](#val-nag_opt_handle_set_nlnhess)).

### <a name="val-nag_opt_handle_set_nlnhess"></a>`nag_opt_handle_set_nlnhess`

```sml
val nag_opt_handle_set_nlnhess : (RealVector.vector -> SparseMat.f64) -> noms_handle -> noms_handle
```

`nag_opt_handle_set_nlnhess hess h` attaches an objective Hessian callback ([`e04rs`](#val-e04rs)).

### <a name="val-e04rt"></a>`e04rt`

```sml
val e04rt : {idx : int, lower : real, upper : real} -> noms_handle -> noms_handle
```

`e04rt spec h` updates the lower and upper bounds of a single variable `idx`.

**Equivalents** NAG [`e04rt`](#val-e04rt) ([`nag_opt_handle_set_bound`](#val-nag_opt_handle_set_bound)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04rt.idx"></a>`idx` | `int` |  |
| <a name="fld-e04rt.lower"></a>`lower` | `real` |  |
| <a name="fld-e04rt.upper"></a>`upper` | `real` |  |

### <a name="val-nag_opt_handle_set_bound"></a>`nag_opt_handle_set_bound`

```sml
val nag_opt_handle_set_bound : {idx : int, lower : real, upper : real} -> noms_handle -> noms_handle
```

`nag_opt_handle_set_bound spec h` updates a single variable's bounds ([`e04rt`](#val-e04rt)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_set_bound.idx"></a>`idx` | `int` |  |
| <a name="fld-nag_opt_handle_set_bound.lower"></a>`lower` | `real` |  |
| <a name="fld-nag_opt_handle_set_bound.upper"></a>`upper` | `real` |  |

### <a name="val-e04ru"></a>`e04ru`

```sml
val e04ru : noms_handle -> string
```

`e04ru h` formats a human-readable summary string of handle `h` via [`OptPretty`](../../../math/opt/str/OptPretty.md).

**Equivalents** NAG [`e04ru`](#val-e04ru) ([`nag_opt_handle_print`](#val-nag_opt_handle_print)).

### <a name="val-nag_opt_handle_print"></a>`nag_opt_handle_print`

```sml
val nag_opt_handle_print : noms_handle -> string
```

`nag_opt_handle_print h` formats handle `h` ([`e04ru`](#val-e04ru)).

### <a name="val-e04rv"></a>`e04rv`

```sml
val e04rv : string * noms_handle -> noms_handle
```

`e04rv (key, h)` enables boolean solver option `key` (`true`) on handle `h`.

**Equivalents** NAG [`e04rv`](#val-e04rv) ([`nag_opt_handle_enable`](#val-nag_opt_handle_enable)).

### <a name="val-nag_opt_handle_enable"></a>`nag_opt_handle_enable`

```sml
val nag_opt_handle_enable : string * noms_handle -> noms_handle
```

`nag_opt_handle_enable (key, h)` enables option `key` on `h` ([`e04rv`](#val-e04rv)).

### <a name="val-e04rw"></a>`e04rw`

```sml
val e04rw : string * noms_handle -> noms_handle
```

`e04rw (key, h)` disables boolean solver option `key` (`false`) on handle `h`.

**Equivalents** NAG [`e04rw`](#val-e04rw) ([`nag_opt_handle_disable`](#val-nag_opt_handle_disable)).

### <a name="val-nag_opt_handle_disable"></a>`nag_opt_handle_disable`

```sml
val nag_opt_handle_disable : string * noms_handle -> noms_handle
```

`nag_opt_handle_disable (key, h)` disables option `key` on `h` ([`e04rw`](#val-e04rw)).

### <a name="val-e04rx"></a>`e04rx`

```sml
val e04rx : noms_handle -> OptModel.summary
```

`e04rx h` returns structural summary metadata and inferred problem class of `h`.

**Equivalents** NAG [`e04rx`](#val-e04rx) ([`nag_opt_handle_get_info`](#val-nag_opt_handle_get_info)).

### <a name="val-nag_opt_handle_get_info"></a>`nag_opt_handle_get_info`

```sml
val nag_opt_handle_get_info : noms_handle -> OptModel.summary
```

`nag_opt_handle_get_info h` returns model summary metadata ([`e04rx`](#val-e04rx)).

### <a name="val-e04ry"></a>`e04ry`

```sml
val e04ry : string * noms_handle -> OptModel.option_val option
```

`e04ry (key, h)` queries solver option `key` on handle `h`.

**Equivalents** NAG [`e04ry`](#val-e04ry) ([`nag_opt_handle_opt_get`](#val-nag_opt_handle_opt_get)).

### <a name="val-nag_opt_handle_opt_get"></a>`nag_opt_handle_opt_get`

```sml
val nag_opt_handle_opt_get : string * noms_handle -> OptModel.option_val option
```

`nag_opt_handle_opt_get (key, h)` queries an option on `h` ([`e04ry`](#val-e04ry)).

### <a name="val-e04rz"></a>`e04rz`

```sml
val e04rz : noms_handle -> unit
```

`e04rz h` is a pure no-op lifecycle terminator for immutable handle `h`.

**Equivalents** NAG [`e04rz`](#val-e04rz) ([`nag_opt_handle_free`](#val-nag_opt_handle_free)).

### <a name="val-nag_opt_handle_free"></a>`nag_opt_handle_free`

```sml
val nag_opt_handle_free : noms_handle -> unit
```

`nag_opt_handle_free h` releases immutable handle `h` as a no-op ([`e04rz`](#val-e04rz)).

### <a name="val-e04zm"></a>`e04zm`

```sml
val e04zm : string * OptModel.option_val -> noms_handle -> noms_handle
```

`e04zm (key, value) h` sets typed solver option `key` to `value` on handle `h`.

**Equivalents** NAG [`e04zm`](#val-e04zm) ([`nag_opt_handle_opt_set`](#val-nag_opt_handle_opt_set)).

### <a name="val-nag_opt_handle_opt_set"></a>`nag_opt_handle_opt_set`

```sml
val nag_opt_handle_opt_set : string * OptModel.option_val -> noms_handle -> noms_handle
```

`nag_opt_handle_opt_set (key, value) h` sets a solver option on `h` ([`e04zm`](#val-e04zm)).

## Codecs &amp; Snapshots (\`e04sa\`, \`e04sb\`)

### <a name="val-e04sa"></a>`e04sa`

```sml
val e04sa : OptLimits.t -> string -> noms_handle
```

`e04sa lim text` parses MPS or SDPA text (auto-detecting `ENDATA` vs SDPA) into an immutable handle.

**Equivalents** NAG [`e04sa`](#val-e04sa) ([`nag_opt_read_sdpa`](#val-nag_opt_read_sdpa) / `nag_opt_read_mps`).

### <a name="val-e04safile"></a>`e04saFile`

```sml
val e04saFile : OptLimits.t -> string -> noms_handle
```

`e04saFile lim path` reads a plain or `.gz` MPS/QPS/SDPA/binary file into an immutable handle via [`OptIo`](../../../math/opt-io/str/OptIo.md).

### <a name="val-nag_opt_read_sdpa"></a>`nag_opt_read_sdpa`

```sml
val nag_opt_read_sdpa : OptLimits.t -> string -> noms_handle
```

`nag_opt_read_sdpa lim text` parses SDPA sparse text into an immutable handle ([`e04sa`](#val-e04sa)).

### <a name="val-e04sb"></a>`e04sb`

```sml
val e04sb : noms_handle -> Word8Vector.vector
```

`e04sb h` encodes handle `h` into a compact deterministic binary byte vector via [`OptCodec`](../../../math/opt/str/OptCodec.md).

**Equivalents** NAG [`e04sb`](#val-e04sb) ([`nag_opt_handle_snapshot`](#val-nag_opt_handle_snapshot)).

### <a name="val-e04sbdecode"></a>`e04sbDecode`

```sml
val e04sbDecode : OptLimits.t -> Word8Vector.vector -> noms_handle
```

`e04sbDecode lim bytes` decodes a binary snapshot byte vector back into an immutable handle.

### <a name="val-nag_opt_handle_snapshot"></a>`nag_opt_handle_snapshot`

```sml
val nag_opt_handle_snapshot : noms_handle -> Word8Vector.vector
```

`nag_opt_handle_snapshot h` encodes handle `h` into a binary snapshot ([`e04sb`](#val-e04sb)).

## Handle-Based NOMS Solvers (\`e04mt\`, \`e04pt\`, \`e04st\`, \`e04sr\`, \`e04sv\`, \`e04kf\`, \`e04gg\`, \`e04gn\`, \`e04jd\`/\`je\`, \`e04ff\`/\`fg\`, \`e04ya\`)

### <a name="val-e04mt"></a>`e04mt`

```sml
val e04mt : noms_handle -> OptModel.solution
```

`e04mt h` solves an LP handle using sparse primal-dual IPM ([`OptLp`](../../../math/opt/str/OptLp.md)).

**Equivalents** NAG [`e04mt`](#val-e04mt) ([`nag_opt_handle_solve_lp_ipm`](#val-nag_opt_handle_solve_lp_ipm)).

### <a name="val-nag_opt_handle_solve_lp_ipm"></a>`nag_opt_handle_solve_lp_ipm`

```sml
val nag_opt_handle_solve_lp_ipm : noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_lp_ipm h` solves an LP handle via IPM ([`e04mt`](#val-e04mt)).

### <a name="val-e04pt"></a>`e04pt`

```sml
val e04pt : noms_handle -> OptModel.solution
```

`e04pt h` solves a QP, QCQP, or SOCP handle via [`OptModel`](../../../math/opt/str/OptModel.md) dispatch.

**Equivalents** NAG [`e04pt`](#val-e04pt) ([`nag_opt_handle_solve_socp`](#val-nag_opt_handle_solve_socp)).

### <a name="val-nag_opt_handle_solve_socp"></a>`nag_opt_handle_solve_socp`

```sml
val nag_opt_handle_solve_socp : noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_socp h` solves a QP/QCQP/SOCP handle ([`e04pt`](#val-e04pt)).

### <a name="val-e04st"></a>`e04st`

```sml
val e04st : RealVector.vector * noms_handle -> OptModel.solution
```

`e04st (x0, h)` solves a general smooth NLP handle via IPOPT-class IPM ([`OptNlp`](../../../math/opt/str/OptNlp.md)).

**Equivalents** NAG [`e04st`](#val-e04st) ([`nag_opt_handle_solve_ipopt`](#val-nag_opt_handle_solve_ipopt)).

### <a name="val-nag_opt_handle_solve_ipopt"></a>`nag_opt_handle_solve_ipopt`

```sml
val nag_opt_handle_solve_ipopt : RealVector.vector * noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_ipopt (x0, h)` solves an NLP handle via IPM ([`e04st`](#val-e04st)).

### <a name="val-e04sr"></a>`e04sr`

```sml
val e04sr : RealVector.vector * noms_handle -> OptModel.solution
```

`e04sr (x0, h)` solves a general smooth NLP handle via active-set SQP ([`OptNlp`](../../../math/opt/str/OptNlp.md)).

**Equivalents** NAG [`e04sr`](#val-e04sr) ([`nag_opt_handle_solve_sqp`](#val-nag_opt_handle_solve_sqp)).

### <a name="val-nag_opt_handle_solve_sqp"></a>`nag_opt_handle_solve_sqp`

```sml
val nag_opt_handle_solve_sqp : RealVector.vector * noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_sqp (x0, h)` solves an NLP handle via SQP ([`e04sr`](#val-e04sr)).

### <a name="val-e04sv"></a>`e04sv`

```sml
val e04sv : noms_handle -> OptModel.solution
```

`e04sv h` solves an SDP or BMI-SDP handle via [`OptSdp`](../../../math/opt/str/OptSdp.md) / PENNON.

**Equivalents** NAG [`e04sv`](#val-e04sv) ([`nag_opt_handle_solve_pennon`](#val-nag_opt_handle_solve_pennon)).

### <a name="val-nag_opt_handle_solve_pennon"></a>`nag_opt_handle_solve_pennon`

```sml
val nag_opt_handle_solve_pennon : noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_pennon h` solves an SDP/BMI-SDP handle ([`e04sv`](#val-e04sv)).

### <a name="val-e04kf"></a>`e04kf`

```sml
val e04kf : RealVector.vector * noms_handle -> OptModel.solution
```

`e04kf (x0, h)` solves a box-constrained smooth handle via first-order active-set L-BFGS-B.

**Equivalents** NAG [`e04kf`](#val-e04kf) ([`nag_opt_handle_solve_bounds_foas`](#val-nag_opt_handle_solve_bounds_foas)).

### <a name="val-nag_opt_handle_solve_bounds_foas"></a>`nag_opt_handle_solve_bounds_foas`

```sml
val nag_opt_handle_solve_bounds_foas : RealVector.vector * noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_bounds_foas (x0, h)` solves a box-constrained handle via FOAS ([`e04kf`](#val-e04kf)).

### <a name="val-e04gg"></a>`e04gg`

```sml
val e04gg : OptNls.options -> OptNls.problem -> OptNls.solution
```

`e04gg opts prob` solves bound-constrained nonlinear least squares via TRF/Dogbox ([`OptNls`](../../../math/opt/str/OptNls.md)).

**Equivalents** NAG [`e04gg`](#val-e04gg) ([`nag_opt_handle_solve_bxnl`](#val-nag_opt_handle_solve_bxnl)).

### <a name="val-nag_opt_handle_solve_bxnl"></a>`nag_opt_handle_solve_bxnl`

```sml
val nag_opt_handle_solve_bxnl : OptNls.options -> OptNls.problem -> OptNls.solution
```

`nag_opt_handle_solve_bxnl opts prob` solves bound-constrained NLLS ([`e04gg`](#val-e04gg)).

### <a name="val-e04gn"></a>`e04gn`

```sml
val e04gn : OptNls.options -> OptNls.data_fit_problem -> OptNls.solution
```

`e04gn opts prob` solves general constrained robust data fitting ([`OptNls`](../../../math/opt/str/OptNls.md)).

**Equivalents** NAG [`e04gn`](#val-e04gn) ([`nag_opt_handle_solve_nldf`](#val-nag_opt_handle_solve_nldf)).

### <a name="val-nag_opt_handle_solve_nldf"></a>`nag_opt_handle_solve_nldf`

```sml
val nag_opt_handle_solve_nldf : OptNls.options -> OptNls.data_fit_problem -> OptNls.solution
```

`nag_opt_handle_solve_nldf opts prob` solves robust data fitting ([`e04gn`](#val-e04gn)).

### <a name="val-e04jd"></a>`e04jd`

```sml
val e04jd : OptDfo.options -> {
  sense : OptLp.sense,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  evalObj : RealVector.vector -> real
} -> OptDfo.solution
```

`e04jd opts prob` solves bound-constrained derivative-free optimization via Powell BOBYQA ([`OptDfo`](../../../math/opt/str/OptDfo.md)).

**Equivalents** NAG [`e04jd`](#val-e04jd) ([`nag_opt_handle_solve_dfno`](#val-nag_opt_handle_solve_dfno)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04jd.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-e04jd.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-e04jd.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-e04jd.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-e04jd.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

### <a name="val-e04je"></a>`e04je`

```sml
val e04je : OptDfo.options -> {
  sense : OptLp.sense,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  evalObj : RealVector.vector -> real
} -> OptDfo.solution
```

`e04je opts prob` solves bound-constrained derivative-free optimization via BOBYQA ([`e04jd`](#val-e04jd)).

**Equivalents** NAG [`e04je`](#val-e04je) (`nag_opt_handle_solve_bobyqa`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04je.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-e04je.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-e04je.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-e04je.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-e04je.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

### <a name="val-nag_opt_handle_solve_dfno"></a>`nag_opt_handle_solve_dfno`

```sml
val nag_opt_handle_solve_dfno : OptDfo.options -> {
  sense : OptLp.sense,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  evalObj : RealVector.vector -> real
} -> OptDfo.solution
```

`nag_opt_handle_solve_dfno opts prob` solves bound-constrained DFO via BOBYQA ([`e04jd`](#val-e04jd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_solve_dfno.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-nag_opt_handle_solve_dfno.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_solve_dfno.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_solve_dfno.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_solve_dfno.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

### <a name="val-e04ff"></a>`e04ff`

```sml
val e04ff : OptDfo.options -> {
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  m : int,
  evalRes : RealVector.vector -> RealVector.vector
} -> OptDfo.ls_solution
```

`e04ff opts prob` solves derivative-free nonlinear least squares via DFO-LS ([`OptDfo`](../../../math/opt/str/OptDfo.md)).

**Equivalents** NAG [`e04ff`](#val-e04ff) ([`nag_opt_handle_solve_dfo_ls`](#val-nag_opt_handle_solve_dfo_ls)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04ff.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-e04ff.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-e04ff.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-e04ff.m"></a>`m` | `int` |  |
| <a name="fld-e04ff.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` |  |

### <a name="val-e04fg"></a>`e04fg`

```sml
val e04fg : OptDfo.options -> {
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  m : int,
  evalRes : RealVector.vector -> RealVector.vector
} -> OptDfo.ls_solution
```

`e04fg opts prob` solves derivative-free bound-constrained NLLS via DFO-LS ([`e04ff`](#val-e04ff)).

**Equivalents** NAG [`e04fg`](#val-e04fg) (`nag_opt_handle_solve_dfo_ls_bounds`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04fg.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-e04fg.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-e04fg.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-e04fg.m"></a>`m` | `int` |  |
| <a name="fld-e04fg.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` |  |

### <a name="val-nag_opt_handle_solve_dfo_ls"></a>`nag_opt_handle_solve_dfo_ls`

```sml
val nag_opt_handle_solve_dfo_ls : OptDfo.options -> {
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  m : int,
  evalRes : RealVector.vector -> RealVector.vector
} -> OptDfo.ls_solution
```

`nag_opt_handle_solve_dfo_ls opts prob` solves derivative-free NLLS via DFO-LS ([`e04ff`](#val-e04ff)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_handle_solve_dfo_ls.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_solve_dfo_ls.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_solve_dfo_ls.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-nag_opt_handle_solve_dfo_ls.m"></a>`m` | `int` |  |
| <a name="fld-nag_opt_handle_solve_dfo_ls.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` |  |

### <a name="val-e04ya"></a>`e04ya`

```sml
val e04ya : OptAutograd.check_options -> {
  f : RealVector.vector -> real,
  grad : RealVector.vector -> RealVector.vector,
  fComplex : (Complex.t vector -> Complex.t) option
} -> RealVector.vector -> OptAutograd.check_report
```

`e04ya opts spec x` verifies analytic gradients against numerical finite differences ([`OptAutograd`](../../../math/opt/str/OptAutograd.md)).

**Equivalents** NAG [`e04ya`](#val-e04ya) ([`nag_opt_check_deriv`](#val-nag_opt_check_deriv)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04ya.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-e04ya.grad"></a>`grad` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-e04ya.fcomplex"></a>`fComplex` | `(Complex.t vector -> Complex.t) option` |  |

### <a name="val-nag_opt_check_deriv"></a>`nag_opt_check_deriv`

```sml
val nag_opt_check_deriv : OptAutograd.check_options -> {
  f : RealVector.vector -> real,
  grad : RealVector.vector -> RealVector.vector,
  fComplex : (Complex.t vector -> Complex.t) option
} -> RealVector.vector -> OptAutograd.check_report
```

`nag_opt_check_deriv opts spec x` checks analytic gradients ([`e04ya`](#val-e04ya)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_check_deriv.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_opt_check_deriv.grad"></a>`grad` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_opt_check_deriv.fcomplex"></a>`fComplex` | `(Complex.t vector -> Complex.t) option` |  |

## Legacy NAG Chapter \`E04\` Aliases

### <a name="val-e04ab"></a>`e04ab`

```sml
val e04ab : {f : real -> real, a : real, b : real, tol : real, maxIter : int} -> Optimize.min1d_result
```

`e04ab spec` performs 1-D bounded derivative-free minimization via Brent's method ([`Optimize`](../../../math/float/str/Optimize.md)).

**Equivalents** NAG [`e04ab`](#val-e04ab) (`nag_opt_one_var_no_deriv`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04ab.f"></a>`f` | `real -> real` |  |
| <a name="fld-e04ab.a"></a>`a` | `real` |  |
| <a name="fld-e04ab.b"></a>`b` | `real` |  |
| <a name="fld-e04ab.tol"></a>`tol` | `real` |  |
| <a name="fld-e04ab.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-e04cb"></a>`e04cb`

```sml
val e04cb : OptDfo.options -> {
  sense : OptLp.sense,
  x0 : RealVector.vector,
  step : RealVector.vector option,
  evalObj : RealVector.vector -> real
} -> OptDfo.solution
```

`e04cb opts prob` performs unconstrained Nelder-Mead simplex minimization ([`OptDfo`](../../../math/opt/str/OptDfo.md)).

**Equivalents** NAG [`e04cb`](#val-e04cb) (`nag_opt_simplex`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04cb.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-e04cb.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-e04cb.step"></a>`step` | `RealVector.vector option` |  |
| <a name="fld-e04cb.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

### <a name="val-e04dg"></a>`e04dg`

```sml
val e04dg : {
  objective : RealVector.vector -> real,
  grad : RealVector.vector -> RealVector.vector,
  initial : RealVector.vector,
  gradTol : real,
  maxIter : int
} -> Optimize.opt_result
```

`e04dg spec` performs Polak-Ribiere+ conjugate gradient minimization ([`Optimize`](../../../math/float/str/Optimize.md)).

**Equivalents** NAG [`e04dg`](#val-e04dg) (`nag_opt_conj_grad`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04dg.objective"></a>`objective` | `RealVector.vector -> real` |  |
| <a name="fld-e04dg.grad"></a>`grad` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-e04dg.initial"></a>`initial` | `RealVector.vector` |  |
| <a name="fld-e04dg.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-e04dg.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-e04fc"></a>`e04fc`

```sml
val e04fc : {
  residuals : RealVector.vector -> RealVector.vector,
  initial : RealVector.vector,
  tol : real,
  maxIter : int
} -> Optimize.opt_result
```

`e04fc spec` solves unconstrained nonlinear least squares via Levenberg-Marquardt ([`Optimize`](../../../math/float/str/Optimize.md)).

**Equivalents** NAG [`e04fc`](#val-e04fc) (`nag_opt_lsq_no_deriv`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04fc.residuals"></a>`residuals` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-e04fc.initial"></a>`initial` | `RealVector.vector` |  |
| <a name="fld-e04fc.tol"></a>`tol` | `real` |  |
| <a name="fld-e04fc.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-e04mf"></a>`e04mf`

```sml
val e04mf : OptLp.options -> OptLp.problem -> OptLp.solution
```

`e04mf opts prob` solves a linear program via dual revised simplex ([`OptLp`](../../../math/opt/str/OptLp.md)).

**Equivalents** NAG [`e04mf`](#val-e04mf) (`nag_opt_lp_solve`).

### <a name="val-e04nc"></a>`e04nc`

```sml
val e04nc : {
  a : Tensor.f64,
  b : RealVector.vector,
  lower : RealVector.vector,
  upper : RealVector.vector,
  tol : real option,
  maxIter : int option,
  limits : OptLimits.t option
} -> OptQp.lsq_solution
```

`e04nc spec` solves bounded-variable linear least squares via Stark-Parker BVLS ([`OptQp`](../../../math/opt/str/OptQp.md)).

**Equivalents** NAG [`e04nc`](#val-e04nc) (`nag_opt_lsq_lin_constr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e04nc.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-e04nc.b"></a>`b` | `RealVector.vector` |  |
| <a name="fld-e04nc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-e04nc.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-e04nc.tol"></a>`tol` | `real option` |  |
| <a name="fld-e04nc.maxiter"></a>`maxIter` | `int option` |  |
| <a name="fld-e04nc.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-e04nf"></a>`e04nf`

```sml
val e04nf : OptQp.options -> OptQp.problem -> OptQp.solution
```

`e04nf opts prob` solves a quadratic program via active-set QP ([`OptQp`](../../../math/opt/str/OptQp.md)).

**Equivalents** NAG [`e04nf`](#val-e04nf) (`nag_opt_qp_solve`).

### <a name="val-e04nk"></a>`e04nk`

```sml
val e04nk : OptQp.options -> OptQp.problem -> OptQp.solution
```

`e04nk opts prob` solves a sparse quadratic program via [`OptQp`](../../../math/opt/str/OptQp.md).

**Equivalents** NAG [`e04nk`](#val-e04nk) (`nag_opt_qp_sparse`).

### <a name="val-e04nq"></a>`e04nq`

```sml
val e04nq : OptQp.options -> OptQp.problem -> OptQp.solution
```

`e04nq opts prob` solves a sparse convex quadratic program via [`OptQp`](../../../math/opt/str/OptQp.md).

**Equivalents** NAG [`e04nq`](#val-e04nq) (`nag_opt_qp_sparse_sqp`).

### <a name="val-e04uc"></a>`e04uc`

```sml
val e04uc : OptNlp.options -> OptNlp.problem -> OptNlp.solution
```

`e04uc opts prob` solves a dense/general smooth NLP via active-set SQP ([`OptNlp`](../../../math/opt/str/OptNlp.md)).

**Equivalents** NAG [`e04uc`](#val-e04uc) (`nag_opt_nlp_solve`).

### <a name="val-e04uf"></a>`e04uf`

```sml
val e04uf : OptNlp.options -> OptNlp.problem -> OptNlp.solution
```

`e04uf opts prob` solves a smooth NLP via active-set SQP ([`e04uc`](#val-e04uc)).

**Equivalents** NAG [`e04uf`](#val-e04uf) (`nag_opt_nlp_sqp`).

### <a name="val-e04wd"></a>`e04wd`

```sml
val e04wd : OptNlp.options -> OptNlp.problem -> OptNlp.solution
```

`e04wd opts prob` solves a sparse smooth NLP via active-set SQP ([`OptNlp`](../../../math/opt/str/OptNlp.md)).

**Equivalents** NAG [`e04wd`](#val-e04wd) (`nag_opt_nlp_sparse_sqp`).

## Pure Step-State Reverse-Communication Adapter (\`irevcm\`)

### <a name="val-revinit"></a>`revInit`

```sml
val revInit : {
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  tol : real,
  maxIter : int
} -> rev_state * rev_action
```

`revInit spec` initializes a pure immutable reverse-communication box-constrained optimizer.

Returns `(state, action)` requesting the first objective and gradient evaluation at `x0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-revinit.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-revinit.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-revinit.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-revinit.tol"></a>`tol` | `real` |  |
| <a name="fld-revinit.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-revstep"></a>`revStep`

```sml
val revStep : rev_state * rev_response -> rev_state * rev_action
```

`revStep (state, response)` advances the pure reverse-communication optimizer by one evaluation step.

Returns `(state', action')` with either the next evaluation point or the final [`OptNlp`](../../../math/opt/str/OptNlp.md) solution.

---

<sub>Generated by runedoc from lib/compat/nag/opt/nag\_e04\_sig.sml; do not edit.</sub>
