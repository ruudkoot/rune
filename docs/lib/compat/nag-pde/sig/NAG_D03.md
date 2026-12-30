# signature NAG_D03

[NAG Compatibility: Partial Differential Equations &amp; Mesh Generation (D03, D06)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_D03**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/pde/nag\_d03\_sig.sml](../../../../../lib/compat/nag/pde/nag_d03_sig.sml) |

## Synopsis

```sml
signature NAG_D03
structure NagD03 :> NAG_D03
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagD03`](../str/NagD03.md) | NAG Mark 31.1 Chapter D03 compatibility facade delegating to `lib/math/pde`. | [lib/compat/nag/pde/nag\_d03.sml](../../../../../lib/compat/nag/pde/nag_d03.sml) |

NAG Mark 31.1 Chapter `D03` compatibility facade covering 2D/3D elliptic
SIP, FFT/DCT Helmholtz, multigrid, 1D Black-Scholes PDE/analytic/Asian,
1D parabolic/DAE/collocation/Keller-box/moving-mesh MOL, 1D hyperbolic
conservation laws and Euler Riemann fluxes, and 2D ALUGR parabolic MOL.

**Equivalents** NAG Mark 31.1 `D03` ([`d03ea`](#val-d03ea), [`d03eb`](#val-d03eb), [`d03ec`](#val-d03ec), [`d03ed`](#val-d03ed),
[`d03ee`](#val-d03ee), [`d03ef`](#val-d03ef), [`d03fa`](#val-d03fa), [`d03nc`](#val-d03nc), [`d03nd`](#val-d03nd), [`d03ne`](#val-d03ne), [`d03pc`](#val-d03pc), [`d03pd`](#val-d03pd),
[`d03pf`](#val-d03pf), [`d03ph`](#val-d03ph), [`d03pl`](#val-d03pl), [`d03pp`](#val-d03pp), [`d03pr`](#val-d03pr), [`d03ps`](#val-d03ps), [`d03pu`](#val-d03pu), [`d03pv`](#val-d03pv),
[`d03pw`](#val-d03pw), [`d03px`](#val-d03px), [`d03ra`](#val-d03ra), [`d03rb`](#val-d03rb), [`d03ua`](#val-d03ua)); [`Pde1dMol`](../../../math/pde/str/Pde1dMol.md), [`PdeHyperbolic`](../../../math/pde/str/PdeHyperbolic.md),
[`Pde2dMol`](../../../math/pde/str/Pde2dMol.md), [`PdeElliptic`](../../../math/pde/str/PdeElliptic.md), [`PdeBlackScholes`](../../../math/pde/str/PdeBlackScholes.md).

## Contents

[2D and 3D Elliptic Solvers (\`D03EA\`-\`D03EF\`, \`D03FA\`, \`D03UA\`)](#2d-and-3d-elliptic-solvers-d03ea-d03ef-d03fa-d03ua) &middot;
[1D Black-Scholes PDE (\`D03NC\`, \`D03ND\`, \`D03NE\`)](#1d-black-scholes-pde-d03nc-d03nd-d03ne) &middot;
[1D Parabolic/DAE Method of Lines (\`D03PC\`, \`D03PD\`, \`D03PH\`, \`D03PP\`, \`D03PR\`)](#1d-parabolicdae-method-of-lines-d03pc-d03pd-d03ph-d03pp-d03pr) &middot;
[1D Hyperbolic Conservation Laws &amp; Euler Riemann Solvers (\`D03PF\`, \`D03PL\`, \`D03PS\`, \`D03PU\`-\`D03PX\`)](#1d-hyperbolic-conservation-laws--euler-riemann-solvers-d03pf-d03pl-d03ps-d03pu-d03px) &middot;
[2D Adaptive Local Uniform Grid Refinement MOL (\`D03RA\`, \`D03RB\`)](#2d-adaptive-local-uniform-grid-refinement-mol-d03ra-d03rb)

## Interface

<pre>
signature NAG_D03 =
sig
  val <a href="#val-d03ea">d03ea</a> : PdeElliptic.sip_options -&gt; PdeElliptic.stencil_2d -&gt; PdeElliptic.result_2d
  val <a href="#val-nag_pde_2d_elliptic_sip">nag_pde_2d_elliptic_sip</a> : PdeElliptic.sip_options -&gt; PdeElliptic.stencil_2d -&gt; PdeElliptic.result_2d
  val <a href="#val-d03eb">d03eb</a> : PdeElliptic.sip_options -&gt; PdeElliptic.elliptic_2d -&gt; PdeElliptic.result_2d
  val <a href="#val-nag_pde_2d_elliptic_sip_iter">nag_pde_2d_elliptic_sip_iter</a> : PdeElliptic.sip_options -&gt; PdeElliptic.elliptic_2d -&gt; PdeElliptic.result_2d
  val <a href="#val-d03ec">d03ec</a> : PdeElliptic.sip_options -&gt; PdeElliptic.stencil_3d -&gt; PdeElliptic.result_3d
  val <a href="#val-nag_pde_3d_elliptic_sip">nag_pde_3d_elliptic_sip</a> : PdeElliptic.sip_options -&gt; PdeElliptic.stencil_3d -&gt; PdeElliptic.result_3d
  val <a href="#val-d03ed">d03ed</a> : PdeElliptic.mg_options -&gt; PdeElliptic.elliptic_2d -&gt; PdeElliptic.result_2d
  val <a href="#val-nag_pde_2d_elliptic_mg">nag_pde_2d_elliptic_mg</a> : PdeElliptic.mg_options -&gt; PdeElliptic.elliptic_2d -&gt; PdeElliptic.result_2d
  val <a href="#val-d03ee">d03ee</a> : PdeElliptic.elliptic_2d -&gt; {
    <a href="#fld-d03ee.stencil">stencil</a> : PdeElliptic.stencil_2d,
    <a href="#fld-d03ee.matrix">matrix</a> : SparseMat.f64,
    <a href="#fld-d03ee.rhs">rhs</a> : Tensor.f64
  }
  val <a href="#val-nag_pde_2d_elliptic_fd7">nag_pde_2d_elliptic_fd7</a> : PdeElliptic.elliptic_2d -&gt; {
    <a href="#fld-nag_pde_2d_elliptic_fd7.stencil">stencil</a> : PdeElliptic.stencil_2d,
    <a href="#fld-nag_pde_2d_elliptic_fd7.matrix">matrix</a> : SparseMat.f64,
    <a href="#fld-nag_pde_2d_elliptic_fd7.rhs">rhs</a> : Tensor.f64
  }
  val <a href="#val-d03ef">d03ef</a> : PdeElliptic.elliptic_2d -&gt; {
    <a href="#fld-d03ef.stencil">stencil</a> : PdeElliptic.stencil_2d,
    <a href="#fld-d03ef.matrix">matrix</a> : SparseMat.f64,
    <a href="#fld-d03ef.rhs">rhs</a> : Tensor.f64
  }
  val <a href="#val-nag_pde_2d_elliptic_fd5">nag_pde_2d_elliptic_fd5</a> : PdeElliptic.elliptic_2d -&gt; {
    <a href="#fld-nag_pde_2d_elliptic_fd5.stencil">stencil</a> : PdeElliptic.stencil_2d,
    <a href="#fld-nag_pde_2d_elliptic_fd5.matrix">matrix</a> : SparseMat.f64,
    <a href="#fld-nag_pde_2d_elliptic_fd5.rhs">rhs</a> : Tensor.f64
  }
  val <a href="#val-d03fa">d03fa</a> : {
    <a href="#fld-d03fa.xmin">xMin</a> : real,
    <a href="#fld-d03fa.xmax">xMax</a> : real,
    <a href="#fld-d03fa.ymin">yMin</a> : real,
    <a href="#fld-d03fa.ymax">yMax</a> : real,
    <a href="#fld-d03fa.zmin">zMin</a> : real,
    <a href="#fld-d03fa.zmax">zMax</a> : real,
    <a href="#fld-d03fa.nx">nx</a> : int,
    <a href="#fld-d03fa.ny">ny</a> : int,
    <a href="#fld-d03fa.nz">nz</a> : int,
    <a href="#fld-d03fa.lambda">lambda</a> : real,
    <a href="#fld-d03fa.xbc">xBc</a> : PdeElliptic.fast_bc,
    <a href="#fld-d03fa.ybc">yBc</a> : PdeElliptic.fast_bc,
    <a href="#fld-d03fa.zbc">zBc</a> : PdeElliptic.fast_bc,
    <a href="#fld-d03fa.rhs">rhs</a> : Tensor.f64,
    <a href="#fld-d03fa.xminface">xMinFace</a> : Tensor.f64 option,
    <a href="#fld-d03fa.xmaxface">xMaxFace</a> : Tensor.f64 option,
    <a href="#fld-d03fa.yminface">yMinFace</a> : Tensor.f64 option,
    <a href="#fld-d03fa.ymaxface">yMaxFace</a> : Tensor.f64 option,
    <a href="#fld-d03fa.zminface">zMinFace</a> : Tensor.f64 option,
    <a href="#fld-d03fa.zmaxface">zMaxFace</a> : Tensor.f64 option,
    <a href="#fld-d03fa.limits">limits</a> : PdeLimits.t option
  } -&gt; PdeElliptic.result_3d
  val <a href="#val-nag_pde_3d_helmholtz_fft">nag_pde_3d_helmholtz_fft</a> : {
    <a href="#fld-nag_pde_3d_helmholtz_fft.xmin">xMin</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.xmax">xMax</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.ymin">yMin</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.ymax">yMax</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.zmin">zMin</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.zmax">zMax</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.nx">nx</a> : int,
    <a href="#fld-nag_pde_3d_helmholtz_fft.ny">ny</a> : int,
    <a href="#fld-nag_pde_3d_helmholtz_fft.nz">nz</a> : int,
    <a href="#fld-nag_pde_3d_helmholtz_fft.lambda">lambda</a> : real,
    <a href="#fld-nag_pde_3d_helmholtz_fft.xbc">xBc</a> : PdeElliptic.fast_bc,
    <a href="#fld-nag_pde_3d_helmholtz_fft.ybc">yBc</a> : PdeElliptic.fast_bc,
    <a href="#fld-nag_pde_3d_helmholtz_fft.zbc">zBc</a> : PdeElliptic.fast_bc,
    <a href="#fld-nag_pde_3d_helmholtz_fft.rhs">rhs</a> : Tensor.f64,
    <a href="#fld-nag_pde_3d_helmholtz_fft.xminface">xMinFace</a> : Tensor.f64 option,
    <a href="#fld-nag_pde_3d_helmholtz_fft.xmaxface">xMaxFace</a> : Tensor.f64 option,
    <a href="#fld-nag_pde_3d_helmholtz_fft.yminface">yMinFace</a> : Tensor.f64 option,
    <a href="#fld-nag_pde_3d_helmholtz_fft.ymaxface">yMaxFace</a> : Tensor.f64 option,
    <a href="#fld-nag_pde_3d_helmholtz_fft.zminface">zMinFace</a> : Tensor.f64 option,
    <a href="#fld-nag_pde_3d_helmholtz_fft.zmaxface">zMaxFace</a> : Tensor.f64 option,
    <a href="#fld-nag_pde_3d_helmholtz_fft.limits">limits</a> : PdeLimits.t option
  } -&gt; PdeElliptic.result_3d
  val <a href="#val-d03ua">d03ua</a> : PdeElliptic.mg_options -&gt; PdeElliptic.elliptic_3d -&gt; PdeElliptic.result_3d
  val <a href="#val-nag_pde_3d_elliptic_mg">nag_pde_3d_elliptic_mg</a> : PdeElliptic.mg_options -&gt; PdeElliptic.elliptic_3d -&gt; PdeElliptic.result_3d
  val <a href="#val-d03nc">d03nc</a> : PdeBlackScholes.pde_options -&gt; {
    <a href="#fld-d03nc.kind">kind</a> : PdeBlackScholes.option_kind,
    <a href="#fld-d03nc.style">style</a> : PdeBlackScholes.exercise_style,
    <a href="#fld-d03nc.barrier">barrier</a> : PdeBlackScholes.barrier_spec,
    <a href="#fld-d03nc.params">params</a> : PdeBlackScholes.market_params
  } -&gt; PdeBlackScholes.pde_result
  val <a href="#val-nag_pde_1d_blackscholes_fd">nag_pde_1d_blackscholes_fd</a> : PdeBlackScholes.pde_options -&gt; {
    <a href="#fld-nag_pde_1d_blackscholes_fd.kind">kind</a> : PdeBlackScholes.option_kind,
    <a href="#fld-nag_pde_1d_blackscholes_fd.style">style</a> : PdeBlackScholes.exercise_style,
    <a href="#fld-nag_pde_1d_blackscholes_fd.barrier">barrier</a> : PdeBlackScholes.barrier_spec,
    <a href="#fld-nag_pde_1d_blackscholes_fd.params">params</a> : PdeBlackScholes.market_params
  } -&gt; PdeBlackScholes.pde_result
  val <a href="#val-d03nd">d03nd</a> : {
    <a href="#fld-d03nd.kind">kind</a> : PdeBlackScholes.option_kind,
    <a href="#fld-d03nd.barrier">barrier</a> : PdeBlackScholes.barrier_spec,
    <a href="#fld-d03nd.params">params</a> : PdeBlackScholes.market_params
  } -&gt; PdeBlackScholes.greeks
  val <a href="#val-nag_pde_1d_blackscholes_analytic">nag_pde_1d_blackscholes_analytic</a> : {
    <a href="#fld-nag_pde_1d_blackscholes_analytic.kind">kind</a> : PdeBlackScholes.option_kind,
    <a href="#fld-nag_pde_1d_blackscholes_analytic.barrier">barrier</a> : PdeBlackScholes.barrier_spec,
    <a href="#fld-nag_pde_1d_blackscholes_analytic.params">params</a> : PdeBlackScholes.market_params
  } -&gt; PdeBlackScholes.greeks
  val <a href="#val-d03ne">d03ne</a> : PdeBlackScholes.pde_options -&gt; {
    <a href="#fld-d03ne.kind">kind</a> : PdeBlackScholes.option_kind,
    <a href="#fld-d03ne.striketype">strikeType</a> : PdeBlackScholes.asian_strike,
    <a href="#fld-d03ne.params">params</a> : PdeBlackScholes.market_params
  } -&gt; PdeBlackScholes.asian_result
  val <a href="#val-nag_pde_1d_blackscholes_asian">nag_pde_1d_blackscholes_asian</a> : PdeBlackScholes.pde_options -&gt; {
    <a href="#fld-nag_pde_1d_blackscholes_asian.kind">kind</a> : PdeBlackScholes.option_kind,
    <a href="#fld-nag_pde_1d_blackscholes_asian.striketype">strikeType</a> : PdeBlackScholes.asian_strike,
    <a href="#fld-nag_pde_1d_blackscholes_asian.params">params</a> : PdeBlackScholes.market_params
  } -&gt; PdeBlackScholes.asian_result
  val <a href="#val-d03pc">d03pc</a> : Pde1dMol.fd_options -&gt; {
    <a href="#fld-d03pc.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-d03pc.xs">xs</a> : RealVector.vector,
    <a href="#fld-d03pc.t0">t0</a> : real,
    <a href="#fld-d03pc.t1">t1</a> : real,
    <a href="#fld-d03pc.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-nag_pde_1d_parab_fd">nag_pde_1d_parab_fd</a> : Pde1dMol.fd_options -&gt; {
    <a href="#fld-nag_pde_1d_parab_fd.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-nag_pde_1d_parab_fd.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_fd.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_parab_fd.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_parab_fd.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-d03pd">d03pd</a> : Pde1dMol.collocation_options -&gt; {
    <a href="#fld-d03pd.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-d03pd.breakpoints">breakpoints</a> : RealVector.vector,
    <a href="#fld-d03pd.t0">t0</a> : real,
    <a href="#fld-d03pd.t1">t1</a> : real,
    <a href="#fld-d03pd.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-nag_pde_1d_parab_coll">nag_pde_1d_parab_coll</a> : Pde1dMol.collocation_options -&gt; {
    <a href="#fld-nag_pde_1d_parab_coll.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-nag_pde_1d_parab_coll.breakpoints">breakpoints</a> : RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_coll.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_parab_coll.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_parab_coll.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-d03ph">d03ph</a> : Pde1dMol.fd_options -&gt; {
    <a href="#fld-d03ph.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-d03ph.xs">xs</a> : RealVector.vector,
    <a href="#fld-d03ph.t0">t0</a> : real,
    <a href="#fld-d03ph.t1">t1</a> : real,
    <a href="#fld-d03ph.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-nag_pde_1d_parab_dae_fd">nag_pde_1d_parab_dae_fd</a> : Pde1dMol.fd_options -&gt; {
    <a href="#fld-nag_pde_1d_parab_dae_fd.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-nag_pde_1d_parab_dae_fd.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_dae_fd.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_parab_dae_fd.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_parab_dae_fd.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-d03pp">d03pp</a> : Pde1dMol.moving_mesh_options -&gt; {
    <a href="#fld-d03pp.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-d03pp.xs">xs</a> : RealVector.vector,
    <a href="#fld-d03pp.t0">t0</a> : real,
    <a href="#fld-d03pp.t1">t1</a> : real,
    <a href="#fld-d03pp.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-nag_pde_1d_parab_remesh_fd">nag_pde_1d_parab_remesh_fd</a> : Pde1dMol.moving_mesh_options -&gt; {
    <a href="#fld-nag_pde_1d_parab_remesh_fd.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-nag_pde_1d_parab_remesh_fd.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_remesh_fd.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_parab_remesh_fd.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_parab_remesh_fd.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-d03pr">d03pr</a> : Pde1dMol.keller_options -&gt; {
    <a href="#fld-d03pr.numvars">numVars</a> : int,
    <a href="#fld-d03pr.numleftbc">numLeftBc</a> : int,
    <a href="#fld-d03pr.residual">residual</a> : {
      x : real,
      t : real,
      u : RealVector.vector,
      ux : RealVector.vector,
      ut : RealVector.vector
    } -&gt; RealVector.vector,
    <a href="#fld-d03pr.leftbc">leftBc</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d03pr.rightbc">rightBc</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d03pr.xs">xs</a> : RealVector.vector,
    <a href="#fld-d03pr.t0">t0</a> : real,
    <a href="#fld-d03pr.t1">t1</a> : real,
    <a href="#fld-d03pr.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-nag_pde_1d_parab_keller">nag_pde_1d_parab_keller</a> : Pde1dMol.keller_options -&gt; {
    <a href="#fld-nag_pde_1d_parab_keller.numvars">numVars</a> : int,
    <a href="#fld-nag_pde_1d_parab_keller.numleftbc">numLeftBc</a> : int,
    <a href="#fld-nag_pde_1d_parab_keller.residual">residual</a> : {
      x : real,
      t : real,
      u : RealVector.vector,
      ux : RealVector.vector,
      ut : RealVector.vector
    } -&gt; RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_keller.leftbc">leftBc</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_keller.rightbc">rightBc</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_keller.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_keller.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_parab_keller.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_parab_keller.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-d03pf">d03pf</a> : PdeHyperbolic.options -&gt; {
    <a href="#fld-d03pf.law">law</a> : PdeHyperbolic.conservation_law,
    <a href="#fld-d03pf.xmin">xMin</a> : real,
    <a href="#fld-d03pf.xmax">xMax</a> : real,
    <a href="#fld-d03pf.nx">nx</a> : int,
    <a href="#fld-d03pf.t0">t0</a> : real,
    <a href="#fld-d03pf.t1">t1</a> : real,
    <a href="#fld-d03pf.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-d03pf.leftbc">leftBc</a> : PdeHyperbolic.bc_kind,
    <a href="#fld-d03pf.rightbc">rightBc</a> : PdeHyperbolic.bc_kind
  } -&gt; PdeHyperbolic.solution
  val <a href="#val-nag_pde_1d_hyp_conv_diff">nag_pde_1d_hyp_conv_diff</a> : PdeHyperbolic.options -&gt; {
    <a href="#fld-nag_pde_1d_hyp_conv_diff.law">law</a> : PdeHyperbolic.conservation_law,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.xmin">xMin</a> : real,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.xmax">xMax</a> : real,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.nx">nx</a> : int,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.leftbc">leftBc</a> : PdeHyperbolic.bc_kind,
    <a href="#fld-nag_pde_1d_hyp_conv_diff.rightbc">rightBc</a> : PdeHyperbolic.bc_kind
  } -&gt; PdeHyperbolic.solution
  val <a href="#val-d03pl">d03pl</a> : PdeHyperbolic.options -&gt; {
    <a href="#fld-d03pl.law">law</a> : PdeHyperbolic.conservation_law,
    <a href="#fld-d03pl.xmin">xMin</a> : real,
    <a href="#fld-d03pl.xmax">xMax</a> : real,
    <a href="#fld-d03pl.nx">nx</a> : int,
    <a href="#fld-d03pl.t0">t0</a> : real,
    <a href="#fld-d03pl.t1">t1</a> : real,
    <a href="#fld-d03pl.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-d03pl.leftbc">leftBc</a> : PdeHyperbolic.bc_kind,
    <a href="#fld-d03pl.rightbc">rightBc</a> : PdeHyperbolic.bc_kind
  } -&gt; PdeHyperbolic.solution
  val <a href="#val-nag_pde_1d_hyp_remesh">nag_pde_1d_hyp_remesh</a> : PdeHyperbolic.options -&gt; {
    <a href="#fld-nag_pde_1d_hyp_remesh.law">law</a> : PdeHyperbolic.conservation_law,
    <a href="#fld-nag_pde_1d_hyp_remesh.xmin">xMin</a> : real,
    <a href="#fld-nag_pde_1d_hyp_remesh.xmax">xMax</a> : real,
    <a href="#fld-nag_pde_1d_hyp_remesh.nx">nx</a> : int,
    <a href="#fld-nag_pde_1d_hyp_remesh.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_hyp_remesh.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_hyp_remesh.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-nag_pde_1d_hyp_remesh.leftbc">leftBc</a> : PdeHyperbolic.bc_kind,
    <a href="#fld-nag_pde_1d_hyp_remesh.rightbc">rightBc</a> : PdeHyperbolic.bc_kind
  } -&gt; PdeHyperbolic.solution
  val <a href="#val-d03ps">d03ps</a> : PdeHyperbolic.options -&gt; {
    <a href="#fld-d03ps.law">law</a> : PdeHyperbolic.conservation_law,
    <a href="#fld-d03ps.xmin">xMin</a> : real,
    <a href="#fld-d03ps.xmax">xMax</a> : real,
    <a href="#fld-d03ps.nx">nx</a> : int,
    <a href="#fld-d03ps.t0">t0</a> : real,
    <a href="#fld-d03ps.t1">t1</a> : real,
    <a href="#fld-d03ps.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-d03ps.leftbc">leftBc</a> : PdeHyperbolic.bc_kind,
    <a href="#fld-d03ps.rightbc">rightBc</a> : PdeHyperbolic.bc_kind
  } -&gt; PdeHyperbolic.solution
  val <a href="#val-nag_pde_1d_hyp_keller_upwind">nag_pde_1d_hyp_keller_upwind</a> : PdeHyperbolic.options -&gt; {
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.law">law</a> : PdeHyperbolic.conservation_law,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.xmin">xMin</a> : real,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.xmax">xMax</a> : real,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.nx">nx</a> : int,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.leftbc">leftBc</a> : PdeHyperbolic.bc_kind,
    <a href="#fld-nag_pde_1d_hyp_keller_upwind.rightbc">rightBc</a> : PdeHyperbolic.bc_kind
  } -&gt; PdeHyperbolic.solution
  val <a href="#val-d03pu">d03pu</a> : {<a href="#fld-d03pu.gamma">gamma</a> : real, <a href="#fld-d03pu.left">left</a> : PdeHyperbolic.euler_state, <a href="#fld-d03pu.right">right</a> : PdeHyperbolic.euler_state} -&gt; RealVector.vector
  val <a href="#val-nag_pde_1d_euler_roe">nag_pde_1d_euler_roe</a> : {<a href="#fld-nag_pde_1d_euler_roe.gamma">gamma</a> : real, <a href="#fld-nag_pde_1d_euler_roe.left">left</a> : PdeHyperbolic.euler_state, <a href="#fld-nag_pde_1d_euler_roe.right">right</a> : PdeHyperbolic.euler_state} -&gt; RealVector.vector
  val <a href="#val-d03pv">d03pv</a> : {<a href="#fld-d03pv.gamma">gamma</a> : real, <a href="#fld-d03pv.left">left</a> : PdeHyperbolic.euler_state, <a href="#fld-d03pv.right">right</a> : PdeHyperbolic.euler_state} -&gt; RealVector.vector
  val <a href="#val-nag_pde_1d_euler_osher">nag_pde_1d_euler_osher</a> : {<a href="#fld-nag_pde_1d_euler_osher.gamma">gamma</a> : real, <a href="#fld-nag_pde_1d_euler_osher.left">left</a> : PdeHyperbolic.euler_state, <a href="#fld-nag_pde_1d_euler_osher.right">right</a> : PdeHyperbolic.euler_state} -&gt; RealVector.vector
  val <a href="#val-d03pw">d03pw</a> : {<a href="#fld-d03pw.gamma">gamma</a> : real, <a href="#fld-d03pw.left">left</a> : PdeHyperbolic.euler_state, <a href="#fld-d03pw.right">right</a> : PdeHyperbolic.euler_state} -&gt; RealVector.vector
  val <a href="#val-nag_pde_1d_euler_hll">nag_pde_1d_euler_hll</a> : {<a href="#fld-nag_pde_1d_euler_hll.gamma">gamma</a> : real, <a href="#fld-nag_pde_1d_euler_hll.left">left</a> : PdeHyperbolic.euler_state, <a href="#fld-nag_pde_1d_euler_hll.right">right</a> : PdeHyperbolic.euler_state} -&gt; RealVector.vector
  val <a href="#val-d03px">d03px</a> : {
    <a href="#fld-d03px.gamma">gamma</a> : real,
    <a href="#fld-d03px.left">left</a> : PdeHyperbolic.euler_state,
    <a href="#fld-d03px.right">right</a> : PdeHyperbolic.euler_state
  } -&gt; PdeHyperbolic.euler_riemann_solution
  val <a href="#val-nag_pde_1d_euler_exact">nag_pde_1d_euler_exact</a> : {
    <a href="#fld-nag_pde_1d_euler_exact.gamma">gamma</a> : real,
    <a href="#fld-nag_pde_1d_euler_exact.left">left</a> : PdeHyperbolic.euler_state,
    <a href="#fld-nag_pde_1d_euler_exact.right">right</a> : PdeHyperbolic.euler_state
  } -&gt; PdeHyperbolic.euler_riemann_solution
  val <a href="#val-d03ra">d03ra</a> : Pde2dMol.options -&gt; Pde2dMol.problem -&gt; Pde2dMol.solution
  val <a href="#val-nag_pde_2d_parab_alugr_init">nag_pde_2d_parab_alugr_init</a> : Pde2dMol.options -&gt; Pde2dMol.problem -&gt; Pde2dMol.solution
  val <a href="#val-d03rb">d03rb</a> : Pde2dMol.options -&gt; Pde2dMol.solution -&gt; {<a href="#fld-d03rb.t1">t1</a> : real, <a href="#fld-d03rb.prob">prob</a> : Pde2dMol.problem} -&gt; Pde2dMol.solution
  val <a href="#val-nag_pde_2d_parab_alugr_cont">nag_pde_2d_parab_alugr_cont</a> : Pde2dMol.options -&gt; Pde2dMol.solution -&gt; {<a href="#fld-nag_pde_2d_parab_alugr_cont.t1">t1</a> : real, <a href="#fld-nag_pde_2d_parab_alugr_cont.prob">prob</a> : Pde2dMol.problem} -&gt; Pde2dMol.solution
end
</pre>

## 2D and 3D Elliptic Solvers (\`D03EA\`-\`D03EF\`, \`D03FA\`, \`D03UA\`)

### <a name="val-d03ea"></a>`d03ea`

```sml
val d03ea : PdeElliptic.sip_options -> PdeElliptic.stencil_2d -> PdeElliptic.result_2d
```

`d03ea opts stencil` solves a 2D 5-point elliptic FD system via Stone's SIP.

**Equivalents** NAG [`d03ea`](#val-d03ea) ([`nag_pde_2d_elliptic_sip`](#val-nag_pde_2d_elliptic_sip)); [`PdeElliptic.solveSip2d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-solvesip2d).

### <a name="val-nag_pde_2d_elliptic_sip"></a>`nag_pde_2d_elliptic_sip`

```sml
val nag_pde_2d_elliptic_sip : PdeElliptic.sip_options -> PdeElliptic.stencil_2d -> PdeElliptic.result_2d
```

`nag_pde_2d_elliptic_sip opts stencil` solves a 2D 5-point system via Stone's SIP ([`d03ea`](#val-d03ea)).

### <a name="val-d03eb"></a>`d03eb`

```sml
val d03eb : PdeElliptic.sip_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d
```

`d03eb opts prob` discretizes and solves a general 2D elliptic PDE via Stone's SIP.

**Equivalents** NAG [`d03eb`](#val-d03eb) ([`nag_pde_2d_elliptic_sip_iter`](#val-nag_pde_2d_elliptic_sip_iter)); [`PdeElliptic.solve2d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-solve2d).

### <a name="val-nag_pde_2d_elliptic_sip_iter"></a>`nag_pde_2d_elliptic_sip_iter`

```sml
val nag_pde_2d_elliptic_sip_iter : PdeElliptic.sip_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d
```

`nag_pde_2d_elliptic_sip_iter opts prob` solves a general 2D elliptic PDE via SIP ([`d03eb`](#val-d03eb)).

### <a name="val-d03ec"></a>`d03ec`

```sml
val d03ec : PdeElliptic.sip_options -> PdeElliptic.stencil_3d -> PdeElliptic.result_3d
```

`d03ec opts stencil` solves a 3D 7-point elliptic FD system via Stone's 3D SIP.

**Equivalents** NAG [`d03ec`](#val-d03ec) ([`nag_pde_3d_elliptic_sip`](#val-nag_pde_3d_elliptic_sip)); [`PdeElliptic.solveSip3d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-solvesip3d).

### <a name="val-nag_pde_3d_elliptic_sip"></a>`nag_pde_3d_elliptic_sip`

```sml
val nag_pde_3d_elliptic_sip : PdeElliptic.sip_options -> PdeElliptic.stencil_3d -> PdeElliptic.result_3d
```

`nag_pde_3d_elliptic_sip opts stencil` solves a 3D 7-point system via Stone's 3D SIP ([`d03ec`](#val-d03ec)).

### <a name="val-d03ed"></a>`d03ed`

```sml
val d03ed : PdeElliptic.mg_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d
```

`d03ed opts prob` solves a general 2D elliptic PDE via geometric or algebraic multigrid.

**Equivalents** NAG [`d03ed`](#val-d03ed) ([`nag_pde_2d_elliptic_mg`](#val-nag_pde_2d_elliptic_mg)); [`PdeElliptic.solve2d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-solve2d).

### <a name="val-nag_pde_2d_elliptic_mg"></a>`nag_pde_2d_elliptic_mg`

```sml
val nag_pde_2d_elliptic_mg : PdeElliptic.mg_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d
```

`nag_pde_2d_elliptic_mg opts prob` solves a 2D elliptic PDE via multigrid ([`d03ed`](#val-d03ed)).

### <a name="val-d03ee"></a>`d03ee`

```sml
val d03ee : PdeElliptic.elliptic_2d -> {
  stencil : PdeElliptic.stencil_2d,
  matrix : SparseMat.f64,
  rhs : Tensor.f64
}
```

`d03ee prob` discretizes a general 2D elliptic PDE into a stencil and CSR sparse matrix.

**Equivalents** NAG [`d03ee`](#val-d03ee) ([`nag_pde_2d_elliptic_fd7`](#val-nag_pde_2d_elliptic_fd7)); [`PdeElliptic.assemble2d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-assemble2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03ee.stencil"></a>`stencil` | `PdeElliptic.stencil_2d` |  |
| <a name="fld-d03ee.matrix"></a>`matrix` | `SparseMat.f64` |  |
| <a name="fld-d03ee.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="val-nag_pde_2d_elliptic_fd7"></a>`nag_pde_2d_elliptic_fd7`

```sml
val nag_pde_2d_elliptic_fd7 : PdeElliptic.elliptic_2d -> {
  stencil : PdeElliptic.stencil_2d,
  matrix : SparseMat.f64,
  rhs : Tensor.f64
}
```

`nag_pde_2d_elliptic_fd7 prob` discretizes a general 2D elliptic PDE ([`d03ee`](#val-d03ee)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_2d_elliptic_fd7.stencil"></a>`stencil` | `PdeElliptic.stencil_2d` |  |
| <a name="fld-nag_pde_2d_elliptic_fd7.matrix"></a>`matrix` | `SparseMat.f64` |  |
| <a name="fld-nag_pde_2d_elliptic_fd7.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="val-d03ef"></a>`d03ef`

```sml
val d03ef : PdeElliptic.elliptic_2d -> {
  stencil : PdeElliptic.stencil_2d,
  matrix : SparseMat.f64,
  rhs : Tensor.f64
}
```

`d03ef prob` discretizes a 5-point 2D elliptic PDE into a stencil and CSR sparse matrix.

**Equivalents** NAG [`d03ef`](#val-d03ef) ([`nag_pde_2d_elliptic_fd5`](#val-nag_pde_2d_elliptic_fd5)); [`PdeElliptic.assemble2d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-assemble2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03ef.stencil"></a>`stencil` | `PdeElliptic.stencil_2d` |  |
| <a name="fld-d03ef.matrix"></a>`matrix` | `SparseMat.f64` |  |
| <a name="fld-d03ef.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="val-nag_pde_2d_elliptic_fd5"></a>`nag_pde_2d_elliptic_fd5`

```sml
val nag_pde_2d_elliptic_fd5 : PdeElliptic.elliptic_2d -> {
  stencil : PdeElliptic.stencil_2d,
  matrix : SparseMat.f64,
  rhs : Tensor.f64
}
```

`nag_pde_2d_elliptic_fd5 prob` discretizes a 5-point 2D elliptic PDE ([`d03ef`](#val-d03ef)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_2d_elliptic_fd5.stencil"></a>`stencil` | `PdeElliptic.stencil_2d` |  |
| <a name="fld-nag_pde_2d_elliptic_fd5.matrix"></a>`matrix` | `SparseMat.f64` |  |
| <a name="fld-nag_pde_2d_elliptic_fd5.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="val-d03fa"></a>`d03fa`

```sml
val d03fa : {
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  zMin : real,
  zMax : real,
  nx : int,
  ny : int,
  nz : int,
  lambda : real,
  xBc : PdeElliptic.fast_bc,
  yBc : PdeElliptic.fast_bc,
  zBc : PdeElliptic.fast_bc,
  rhs : Tensor.f64,
  xMinFace : Tensor.f64 option,
  xMaxFace : Tensor.f64 option,
  yMinFace : Tensor.f64 option,
  yMaxFace : Tensor.f64 option,
  zMinFace : Tensor.f64 option,
  zMaxFace : Tensor.f64 option,
  limits : PdeLimits.t option
} -> PdeElliptic.result_3d
```

`d03fa spec` solves the 3D Helmholtz/Poisson equation `-Delta u + lambda * u = f` via FFT/DCT/DST.

**Equivalents** NAG [`d03fa`](#val-d03fa) ([`nag_pde_3d_helmholtz_fft`](#val-nag_pde_3d_helmholtz_fft)); [`PdeElliptic.solveFastPoisson3d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-solvefastpoisson3d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03fa.xmin"></a>`xMin` | `real` |  |
| <a name="fld-d03fa.xmax"></a>`xMax` | `real` |  |
| <a name="fld-d03fa.ymin"></a>`yMin` | `real` |  |
| <a name="fld-d03fa.ymax"></a>`yMax` | `real` |  |
| <a name="fld-d03fa.zmin"></a>`zMin` | `real` |  |
| <a name="fld-d03fa.zmax"></a>`zMax` | `real` |  |
| <a name="fld-d03fa.nx"></a>`nx` | `int` |  |
| <a name="fld-d03fa.ny"></a>`ny` | `int` |  |
| <a name="fld-d03fa.nz"></a>`nz` | `int` |  |
| <a name="fld-d03fa.lambda"></a>`lambda` | `real` |  |
| <a name="fld-d03fa.xbc"></a>`xBc` | `PdeElliptic.fast_bc` |  |
| <a name="fld-d03fa.ybc"></a>`yBc` | `PdeElliptic.fast_bc` |  |
| <a name="fld-d03fa.zbc"></a>`zBc` | `PdeElliptic.fast_bc` |  |
| <a name="fld-d03fa.rhs"></a>`rhs` | `Tensor.f64` |  |
| <a name="fld-d03fa.xminface"></a>`xMinFace` | `Tensor.f64 option` |  |
| <a name="fld-d03fa.xmaxface"></a>`xMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-d03fa.yminface"></a>`yMinFace` | `Tensor.f64 option` |  |
| <a name="fld-d03fa.ymaxface"></a>`yMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-d03fa.zminface"></a>`zMinFace` | `Tensor.f64 option` |  |
| <a name="fld-d03fa.zmaxface"></a>`zMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-d03fa.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="val-nag_pde_3d_helmholtz_fft"></a>`nag_pde_3d_helmholtz_fft`

```sml
val nag_pde_3d_helmholtz_fft : {
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  zMin : real,
  zMax : real,
  nx : int,
  ny : int,
  nz : int,
  lambda : real,
  xBc : PdeElliptic.fast_bc,
  yBc : PdeElliptic.fast_bc,
  zBc : PdeElliptic.fast_bc,
  rhs : Tensor.f64,
  xMinFace : Tensor.f64 option,
  xMaxFace : Tensor.f64 option,
  yMinFace : Tensor.f64 option,
  yMaxFace : Tensor.f64 option,
  zMinFace : Tensor.f64 option,
  zMaxFace : Tensor.f64 option,
  limits : PdeLimits.t option
} -> PdeElliptic.result_3d
```

`nag_pde_3d_helmholtz_fft spec` solves the 3D Helmholtz equation via FFT/DCT/DST ([`d03fa`](#val-d03fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_3d_helmholtz_fft.xmin"></a>`xMin` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.xmax"></a>`xMax` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.ymin"></a>`yMin` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.ymax"></a>`yMax` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.zmin"></a>`zMin` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.zmax"></a>`zMax` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.nx"></a>`nx` | `int` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.ny"></a>`ny` | `int` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.nz"></a>`nz` | `int` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.lambda"></a>`lambda` | `real` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.xbc"></a>`xBc` | `PdeElliptic.fast_bc` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.ybc"></a>`yBc` | `PdeElliptic.fast_bc` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.zbc"></a>`zBc` | `PdeElliptic.fast_bc` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.rhs"></a>`rhs` | `Tensor.f64` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.xminface"></a>`xMinFace` | `Tensor.f64 option` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.xmaxface"></a>`xMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.yminface"></a>`yMinFace` | `Tensor.f64 option` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.ymaxface"></a>`yMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.zminface"></a>`zMinFace` | `Tensor.f64 option` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.zmaxface"></a>`zMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-nag_pde_3d_helmholtz_fft.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="val-d03ua"></a>`d03ua`

```sml
val d03ua : PdeElliptic.mg_options -> PdeElliptic.elliptic_3d -> PdeElliptic.result_3d
```

`d03ua opts prob` solves a general 3D elliptic PDE via geometric or algebraic multigrid.

**Equivalents** NAG [`d03ua`](#val-d03ua) ([`nag_pde_3d_elliptic_mg`](#val-nag_pde_3d_elliptic_mg)); [`PdeElliptic.solve3d`](../../../math/pde/sig/PDE_ELLIPTIC.md#val-solve3d).

### <a name="val-nag_pde_3d_elliptic_mg"></a>`nag_pde_3d_elliptic_mg`

```sml
val nag_pde_3d_elliptic_mg : PdeElliptic.mg_options -> PdeElliptic.elliptic_3d -> PdeElliptic.result_3d
```

`nag_pde_3d_elliptic_mg opts prob` solves a general 3D elliptic PDE via multigrid ([`d03ua`](#val-d03ua)).

## 1D Black-Scholes PDE (\`D03NC\`, \`D03ND\`, \`D03NE\`)

### <a name="val-d03nc"></a>`d03nc`

```sml
val d03nc : PdeBlackScholes.pde_options -> {
  kind : PdeBlackScholes.option_kind,
  style : PdeBlackScholes.exercise_style,
  barrier : PdeBlackScholes.barrier_spec,
  params : PdeBlackScholes.market_params
} -> PdeBlackScholes.pde_result
```

`d03nc opts spec` solves the 1D Black-Scholes PDE for European, American, or barrier options.

**Equivalents** NAG [`d03nc`](#val-d03nc) ([`nag_pde_1d_blackscholes_fd`](#val-nag_pde_1d_blackscholes_fd)); [`PdeBlackScholes.solvePde`](../../../math/pde/sig/PDE_BLACK_SCHOLES.md#val-solvepde).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03nc.kind"></a>`kind` | `PdeBlackScholes.option_kind` |  |
| <a name="fld-d03nc.style"></a>`style` | `PdeBlackScholes.exercise_style` |  |
| <a name="fld-d03nc.barrier"></a>`barrier` | `PdeBlackScholes.barrier_spec` |  |
| <a name="fld-d03nc.params"></a>`params` | `PdeBlackScholes.market_params` |  |

### <a name="val-nag_pde_1d_blackscholes_fd"></a>`nag_pde_1d_blackscholes_fd`

```sml
val nag_pde_1d_blackscholes_fd : PdeBlackScholes.pde_options -> {
  kind : PdeBlackScholes.option_kind,
  style : PdeBlackScholes.exercise_style,
  barrier : PdeBlackScholes.barrier_spec,
  params : PdeBlackScholes.market_params
} -> PdeBlackScholes.pde_result
```

`nag_pde_1d_blackscholes_fd opts spec` solves the 1D Black-Scholes PDE ([`d03nc`](#val-d03nc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_blackscholes_fd.kind"></a>`kind` | `PdeBlackScholes.option_kind` |  |
| <a name="fld-nag_pde_1d_blackscholes_fd.style"></a>`style` | `PdeBlackScholes.exercise_style` |  |
| <a name="fld-nag_pde_1d_blackscholes_fd.barrier"></a>`barrier` | `PdeBlackScholes.barrier_spec` |  |
| <a name="fld-nag_pde_1d_blackscholes_fd.params"></a>`params` | `PdeBlackScholes.market_params` |  |

### <a name="val-d03nd"></a>`d03nd`

```sml
val d03nd : {
  kind : PdeBlackScholes.option_kind,
  barrier : PdeBlackScholes.barrier_spec,
  params : PdeBlackScholes.market_params
} -> PdeBlackScholes.greeks
```

`d03nd spec` computes closed-form Black-Scholes price and Greeks for European or single-barrier options.

**Equivalents** NAG [`d03nd`](#val-d03nd) ([`nag_pde_1d_blackscholes_analytic`](#val-nag_pde_1d_blackscholes_analytic)); [`PdeBlackScholes.analytic`](../../../math/pde/sig/PDE_BLACK_SCHOLES.md#val-analytic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03nd.kind"></a>`kind` | `PdeBlackScholes.option_kind` |  |
| <a name="fld-d03nd.barrier"></a>`barrier` | `PdeBlackScholes.barrier_spec` |  |
| <a name="fld-d03nd.params"></a>`params` | `PdeBlackScholes.market_params` |  |

### <a name="val-nag_pde_1d_blackscholes_analytic"></a>`nag_pde_1d_blackscholes_analytic`

```sml
val nag_pde_1d_blackscholes_analytic : {
  kind : PdeBlackScholes.option_kind,
  barrier : PdeBlackScholes.barrier_spec,
  params : PdeBlackScholes.market_params
} -> PdeBlackScholes.greeks
```

`nag_pde_1d_blackscholes_analytic spec` evaluates analytic Black-Scholes price and Greeks ([`d03nd`](#val-d03nd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_blackscholes_analytic.kind"></a>`kind` | `PdeBlackScholes.option_kind` |  |
| <a name="fld-nag_pde_1d_blackscholes_analytic.barrier"></a>`barrier` | `PdeBlackScholes.barrier_spec` |  |
| <a name="fld-nag_pde_1d_blackscholes_analytic.params"></a>`params` | `PdeBlackScholes.market_params` |  |

### <a name="val-d03ne"></a>`d03ne`

```sml
val d03ne : PdeBlackScholes.pde_options -> {
  kind : PdeBlackScholes.option_kind,
  strikeType : PdeBlackScholes.asian_strike,
  params : PdeBlackScholes.market_params
} -> PdeBlackScholes.asian_result
```

`d03ne opts spec` prices continuously monitored arithmetic Asian options via Vecer's 1D PDE.

**Equivalents** NAG [`d03ne`](#val-d03ne) ([`nag_pde_1d_blackscholes_asian`](#val-nag_pde_1d_blackscholes_asian)); [`PdeBlackScholes.solveAveragePrice`](../../../math/pde/sig/PDE_BLACK_SCHOLES.md#val-solveaverageprice).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03ne.kind"></a>`kind` | `PdeBlackScholes.option_kind` |  |
| <a name="fld-d03ne.striketype"></a>`strikeType` | `PdeBlackScholes.asian_strike` |  |
| <a name="fld-d03ne.params"></a>`params` | `PdeBlackScholes.market_params` |  |

### <a name="val-nag_pde_1d_blackscholes_asian"></a>`nag_pde_1d_blackscholes_asian`

```sml
val nag_pde_1d_blackscholes_asian : PdeBlackScholes.pde_options -> {
  kind : PdeBlackScholes.option_kind,
  strikeType : PdeBlackScholes.asian_strike,
  params : PdeBlackScholes.market_params
} -> PdeBlackScholes.asian_result
```

`nag_pde_1d_blackscholes_asian opts spec` prices arithmetic Asian options via 1D PDE ([`d03ne`](#val-d03ne)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_blackscholes_asian.kind"></a>`kind` | `PdeBlackScholes.option_kind` |  |
| <a name="fld-nag_pde_1d_blackscholes_asian.striketype"></a>`strikeType` | `PdeBlackScholes.asian_strike` |  |
| <a name="fld-nag_pde_1d_blackscholes_asian.params"></a>`params` | `PdeBlackScholes.market_params` |  |

## 1D Parabolic/DAE Method of Lines (\`D03PC\`, \`D03PD\`, \`D03PH\`, \`D03PP\`, \`D03PR\`)

### <a name="val-d03pc"></a>`d03pc`

```sml
val d03pc : Pde1dMol.fd_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`d03pc opts spec` integrates a 1D flux-form parabolic PDE by Skeel-Berzins finite differences.

**Equivalents** NAG [`d03pc`](#val-d03pc) ([`nag_pde_1d_parab_fd`](#val-nag_pde_1d_parab_fd)); [`Pde1dMol.solveFd`](../../../math/pde/sig/PDE_1D_MOL.md#val-solvefd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pc.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-d03pc.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d03pc.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pc.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pc.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-nag_pde_1d_parab_fd"></a>`nag_pde_1d_parab_fd`

```sml
val nag_pde_1d_parab_fd : Pde1dMol.fd_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`nag_pde_1d_parab_fd opts spec` integrates a 1D parabolic PDE by Skeel-Berzins FD ([`d03pc`](#val-d03pc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_parab_fd.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-nag_pde_1d_parab_fd.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_fd.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_parab_fd.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_parab_fd.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-d03pd"></a>`d03pd`

```sml
val d03pd : Pde1dMol.collocation_options -> {
  pde : Pde1dMol.flux_pde,
  breakpoints : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`d03pd opts spec` integrates a 1D flux-form PDE by piecewise C0 Gauss-Legendre collocation.

**Equivalents** NAG [`d03pd`](#val-d03pd) ([`nag_pde_1d_parab_coll`](#val-nag_pde_1d_parab_coll)); [`Pde1dMol.solveCollocation`](../../../math/pde/sig/PDE_1D_MOL.md#val-solvecollocation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pd.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-d03pd.breakpoints"></a>`breakpoints` | `RealVector.vector` |  |
| <a name="fld-d03pd.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pd.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pd.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-nag_pde_1d_parab_coll"></a>`nag_pde_1d_parab_coll`

```sml
val nag_pde_1d_parab_coll : Pde1dMol.collocation_options -> {
  pde : Pde1dMol.flux_pde,
  breakpoints : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`nag_pde_1d_parab_coll opts spec` integrates a 1D PDE by piecewise C0 collocation ([`d03pd`](#val-d03pd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_parab_coll.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-nag_pde_1d_parab_coll.breakpoints"></a>`breakpoints` | `RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_coll.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_parab_coll.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_parab_coll.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-d03ph"></a>`d03ph`

```sml
val d03ph : Pde1dMol.fd_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`d03ph opts spec` integrates a 1D parabolic PDE coupled to auxiliary ODE/DAEs via Skeel-Berzins FD.

**Equivalents** NAG [`d03ph`](#val-d03ph) ([`nag_pde_1d_parab_dae_fd`](#val-nag_pde_1d_parab_dae_fd)); [`Pde1dMol.solveFd`](../../../math/pde/sig/PDE_1D_MOL.md#val-solvefd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03ph.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-d03ph.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d03ph.t0"></a>`t0` | `real` |  |
| <a name="fld-d03ph.t1"></a>`t1` | `real` |  |
| <a name="fld-d03ph.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-nag_pde_1d_parab_dae_fd"></a>`nag_pde_1d_parab_dae_fd`

```sml
val nag_pde_1d_parab_dae_fd : Pde1dMol.fd_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`nag_pde_1d_parab_dae_fd opts spec` integrates a coupled 1D PDE-ODE/DAE system ([`d03ph`](#val-d03ph)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_parab_dae_fd.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-nag_pde_1d_parab_dae_fd.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_dae_fd.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_parab_dae_fd.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_parab_dae_fd.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-d03pp"></a>`d03pp`

```sml
val d03pp : Pde1dMol.moving_mesh_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`d03pp opts spec` integrates a 1D parabolic PDE with adaptive `MMPDE5`/`MMPDE6` moving nodes.

**Equivalents** NAG [`d03pp`](#val-d03pp) ([`nag_pde_1d_parab_remesh_fd`](#val-nag_pde_1d_parab_remesh_fd)); [`Pde1dMol.solveMovingMesh`](../../../math/pde/sig/PDE_1D_MOL.md#val-solvemovingmesh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pp.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-d03pp.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d03pp.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pp.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pp.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-nag_pde_1d_parab_remesh_fd"></a>`nag_pde_1d_parab_remesh_fd`

```sml
val nag_pde_1d_parab_remesh_fd : Pde1dMol.moving_mesh_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`nag_pde_1d_parab_remesh_fd opts spec` integrates a 1D PDE with adaptive moving mesh ([`d03pp`](#val-d03pp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_parab_remesh_fd.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-nag_pde_1d_parab_remesh_fd.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_remesh_fd.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_parab_remesh_fd.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_parab_remesh_fd.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-d03pr"></a>`d03pr`

```sml
val d03pr : Pde1dMol.keller_options -> {
  numVars : int,
  numLeftBc : int,
  residual : {
    x : real,
    t : real,
    u : RealVector.vector,
    ux : RealVector.vector,
    ut : RealVector.vector
  } -> RealVector.vector,
  leftBc : real * RealVector.vector -> RealVector.vector,
  rightBc : real * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`d03pr opts spec` integrates a 1D first-order PDE system using the second-order Keller Box scheme.

**Equivalents** NAG [`d03pr`](#val-d03pr) ([`nag_pde_1d_parab_keller`](#val-nag_pde_1d_parab_keller)); [`Pde1dMol.solveKellerBox`](../../../math/pde/sig/PDE_1D_MOL.md#val-solvekellerbox).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pr.numvars"></a>`numVars` | `int` |  |
| <a name="fld-d03pr.numleftbc"></a>`numLeftBc` | `int` |  |
| <a name="fld-d03pr.residual"></a>`residual` | `{ x : real, t : real, u : RealVector.vector, ux : RealVector.vector, ut : RealVector.vector } -> RealVector.vector` |  |
| <a name="fld-d03pr.leftbc"></a>`leftBc` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d03pr.rightbc"></a>`rightBc` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d03pr.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d03pr.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pr.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pr.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-nag_pde_1d_parab_keller"></a>`nag_pde_1d_parab_keller`

```sml
val nag_pde_1d_parab_keller : Pde1dMol.keller_options -> {
  numVars : int,
  numLeftBc : int,
  residual : {
    x : real,
    t : real,
    u : RealVector.vector,
    ux : RealVector.vector,
    ut : RealVector.vector
  } -> RealVector.vector,
  leftBc : real * RealVector.vector -> RealVector.vector,
  rightBc : real * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`nag_pde_1d_parab_keller opts spec` integrates a 1D PDE system via Keller Box ([`d03pr`](#val-d03pr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_parab_keller.numvars"></a>`numVars` | `int` |  |
| <a name="fld-nag_pde_1d_parab_keller.numleftbc"></a>`numLeftBc` | `int` |  |
| <a name="fld-nag_pde_1d_parab_keller.residual"></a>`residual` | `{ x : real, t : real, u : RealVector.vector, ux : RealVector.vector, ut : RealVector.vector } -> RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_keller.leftbc"></a>`leftBc` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_keller.rightbc"></a>`rightBc` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_keller.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_keller.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_parab_keller.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_parab_keller.u0"></a>`u0` | `real -> RealVector.vector` |  |

## 1D Hyperbolic Conservation Laws &amp; Euler Riemann Solvers (\`D03PF\`, \`D03PL\`, \`D03PS\`, \`D03PU\`-\`D03PX\`)

### <a name="val-d03pf"></a>`d03pf`

```sml
val d03pf : PdeHyperbolic.options -> {
  law : PdeHyperbolic.conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : PdeHyperbolic.bc_kind,
  rightBc : PdeHyperbolic.bc_kind
} -> PdeHyperbolic.solution
```

`d03pf opts spec` integrates a 1D hyperbolic conservation law or convection-diffusion PDE.

**Equivalents** NAG [`d03pf`](#val-d03pf) ([`nag_pde_1d_hyp_conv_diff`](#val-nag_pde_1d_hyp_conv_diff)); [`PdeHyperbolic.solve`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pf.law"></a>`law` | `PdeHyperbolic.conservation_law` |  |
| <a name="fld-d03pf.xmin"></a>`xMin` | `real` |  |
| <a name="fld-d03pf.xmax"></a>`xMax` | `real` |  |
| <a name="fld-d03pf.nx"></a>`nx` | `int` |  |
| <a name="fld-d03pf.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pf.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pf.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-d03pf.leftbc"></a>`leftBc` | `PdeHyperbolic.bc_kind` |  |
| <a name="fld-d03pf.rightbc"></a>`rightBc` | `PdeHyperbolic.bc_kind` |  |

### <a name="val-nag_pde_1d_hyp_conv_diff"></a>`nag_pde_1d_hyp_conv_diff`

```sml
val nag_pde_1d_hyp_conv_diff : PdeHyperbolic.options -> {
  law : PdeHyperbolic.conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : PdeHyperbolic.bc_kind,
  rightBc : PdeHyperbolic.bc_kind
} -> PdeHyperbolic.solution
```

`nag_pde_1d_hyp_conv_diff opts spec` integrates a 1D hyperbolic/convection-diffusion PDE ([`d03pf`](#val-d03pf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_hyp_conv_diff.law"></a>`law` | `PdeHyperbolic.conservation_law` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.xmin"></a>`xMin` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.xmax"></a>`xMax` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.nx"></a>`nx` | `int` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.leftbc"></a>`leftBc` | `PdeHyperbolic.bc_kind` |  |
| <a name="fld-nag_pde_1d_hyp_conv_diff.rightbc"></a>`rightBc` | `PdeHyperbolic.bc_kind` |  |

### <a name="val-d03pl"></a>`d03pl`

```sml
val d03pl : PdeHyperbolic.options -> {
  law : PdeHyperbolic.conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : PdeHyperbolic.bc_kind,
  rightBc : PdeHyperbolic.bc_kind
} -> PdeHyperbolic.solution
```

`d03pl opts spec` integrates a stiff 1D hyperbolic/convection-diffusion system using BDF time stepping.

**Equivalents** NAG [`d03pl`](#val-d03pl) ([`nag_pde_1d_hyp_remesh`](#val-nag_pde_1d_hyp_remesh)); [`PdeHyperbolic.solve`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pl.law"></a>`law` | `PdeHyperbolic.conservation_law` |  |
| <a name="fld-d03pl.xmin"></a>`xMin` | `real` |  |
| <a name="fld-d03pl.xmax"></a>`xMax` | `real` |  |
| <a name="fld-d03pl.nx"></a>`nx` | `int` |  |
| <a name="fld-d03pl.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pl.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pl.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-d03pl.leftbc"></a>`leftBc` | `PdeHyperbolic.bc_kind` |  |
| <a name="fld-d03pl.rightbc"></a>`rightBc` | `PdeHyperbolic.bc_kind` |  |

### <a name="val-nag_pde_1d_hyp_remesh"></a>`nag_pde_1d_hyp_remesh`

```sml
val nag_pde_1d_hyp_remesh : PdeHyperbolic.options -> {
  law : PdeHyperbolic.conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : PdeHyperbolic.bc_kind,
  rightBc : PdeHyperbolic.bc_kind
} -> PdeHyperbolic.solution
```

`nag_pde_1d_hyp_remesh opts spec` integrates a stiff 1D hyperbolic/convection-diffusion system ([`d03pl`](#val-d03pl)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_hyp_remesh.law"></a>`law` | `PdeHyperbolic.conservation_law` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.xmin"></a>`xMin` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.xmax"></a>`xMax` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.nx"></a>`nx` | `int` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.leftbc"></a>`leftBc` | `PdeHyperbolic.bc_kind` |  |
| <a name="fld-nag_pde_1d_hyp_remesh.rightbc"></a>`rightBc` | `PdeHyperbolic.bc_kind` |  |

### <a name="val-d03ps"></a>`d03ps`

```sml
val d03ps : PdeHyperbolic.options -> {
  law : PdeHyperbolic.conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : PdeHyperbolic.bc_kind,
  rightBc : PdeHyperbolic.bc_kind
} -> PdeHyperbolic.solution
```

`d03ps opts spec` integrates a 1D hyperbolic conservation law with TVD MUSCL or WENO5 upwind fluxes.

**Equivalents** NAG [`d03ps`](#val-d03ps) ([`nag_pde_1d_hyp_keller_upwind`](#val-nag_pde_1d_hyp_keller_upwind)); [`PdeHyperbolic.solve`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03ps.law"></a>`law` | `PdeHyperbolic.conservation_law` |  |
| <a name="fld-d03ps.xmin"></a>`xMin` | `real` |  |
| <a name="fld-d03ps.xmax"></a>`xMax` | `real` |  |
| <a name="fld-d03ps.nx"></a>`nx` | `int` |  |
| <a name="fld-d03ps.t0"></a>`t0` | `real` |  |
| <a name="fld-d03ps.t1"></a>`t1` | `real` |  |
| <a name="fld-d03ps.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-d03ps.leftbc"></a>`leftBc` | `PdeHyperbolic.bc_kind` |  |
| <a name="fld-d03ps.rightbc"></a>`rightBc` | `PdeHyperbolic.bc_kind` |  |

### <a name="val-nag_pde_1d_hyp_keller_upwind"></a>`nag_pde_1d_hyp_keller_upwind`

```sml
val nag_pde_1d_hyp_keller_upwind : PdeHyperbolic.options -> {
  law : PdeHyperbolic.conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : PdeHyperbolic.bc_kind,
  rightBc : PdeHyperbolic.bc_kind
} -> PdeHyperbolic.solution
```

`nag_pde_1d_hyp_keller_upwind opts spec` integrates a 1D hyperbolic PDE with upwind flux ([`d03ps`](#val-d03ps)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.law"></a>`law` | `PdeHyperbolic.conservation_law` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.xmin"></a>`xMin` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.xmax"></a>`xMax` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.nx"></a>`nx` | `int` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.leftbc"></a>`leftBc` | `PdeHyperbolic.bc_kind` |  |
| <a name="fld-nag_pde_1d_hyp_keller_upwind.rightbc"></a>`rightBc` | `PdeHyperbolic.bc_kind` |  |

### <a name="val-d03pu"></a>`d03pu`

```sml
val d03pu : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector
```

`d03pu {gamma, left, right}` evaluates the 1D Euler Roe numerical interface flux with Harten entropy fix.

**Equivalents** NAG [`d03pu`](#val-d03pu) ([`nag_pde_1d_euler_roe`](#val-nag_pde_1d_euler_roe)); [`PdeHyperbolic.eulerLaw`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-eulerlaw).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pu.gamma"></a>`gamma` | `real` |  |
| <a name="fld-d03pu.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-d03pu.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-nag_pde_1d_euler_roe"></a>`nag_pde_1d_euler_roe`

```sml
val nag_pde_1d_euler_roe : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector
```

`nag_pde_1d_euler_roe args` evaluates the 1D Euler Roe flux ([`d03pu`](#val-d03pu)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_euler_roe.gamma"></a>`gamma` | `real` |  |
| <a name="fld-nag_pde_1d_euler_roe.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-nag_pde_1d_euler_roe.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-d03pv"></a>`d03pv`

```sml
val d03pv : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector
```

`d03pv {gamma, left, right}` evaluates the 1D Euler Osher-Solomon numerical interface flux.

**Equivalents** NAG [`d03pv`](#val-d03pv) ([`nag_pde_1d_euler_osher`](#val-nag_pde_1d_euler_osher)); [`PdeHyperbolic.eulerLaw`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-eulerlaw).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pv.gamma"></a>`gamma` | `real` |  |
| <a name="fld-d03pv.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-d03pv.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-nag_pde_1d_euler_osher"></a>`nag_pde_1d_euler_osher`

```sml
val nag_pde_1d_euler_osher : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector
```

`nag_pde_1d_euler_osher args` evaluates the 1D Euler Osher-Solomon flux ([`d03pv`](#val-d03pv)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_euler_osher.gamma"></a>`gamma` | `real` |  |
| <a name="fld-nag_pde_1d_euler_osher.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-nag_pde_1d_euler_osher.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-d03pw"></a>`d03pw`

```sml
val d03pw : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector
```

`d03pw {gamma, left, right}` evaluates the 1D Euler HLLC contact-resolving numerical interface flux.

**Equivalents** NAG [`d03pw`](#val-d03pw) ([`nag_pde_1d_euler_hll`](#val-nag_pde_1d_euler_hll)); [`PdeHyperbolic.eulerLaw`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-eulerlaw).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pw.gamma"></a>`gamma` | `real` |  |
| <a name="fld-d03pw.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-d03pw.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-nag_pde_1d_euler_hll"></a>`nag_pde_1d_euler_hll`

```sml
val nag_pde_1d_euler_hll : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector
```

`nag_pde_1d_euler_hll args` evaluates the 1D Euler HLLC numerical interface flux ([`d03pw`](#val-d03pw)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_euler_hll.gamma"></a>`gamma` | `real` |  |
| <a name="fld-nag_pde_1d_euler_hll.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-nag_pde_1d_euler_hll.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-d03px"></a>`d03px`

```sml
val d03px : {
  gamma : real,
  left : PdeHyperbolic.euler_state,
  right : PdeHyperbolic.euler_state
} -> PdeHyperbolic.euler_riemann_solution
```

`d03px {gamma, left, right}` solves the exact 1D ideal-gas Euler Riemann problem.

**Equivalents** NAG [`d03px`](#val-d03px) ([`nag_pde_1d_euler_exact`](#val-nag_pde_1d_euler_exact)); [`PdeHyperbolic.solveEulerRiemann`](../../../math/pde/sig/PDE_HYPERBOLIC.md#val-solveeulerriemann).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03px.gamma"></a>`gamma` | `real` |  |
| <a name="fld-d03px.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-d03px.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

### <a name="val-nag_pde_1d_euler_exact"></a>`nag_pde_1d_euler_exact`

```sml
val nag_pde_1d_euler_exact : {
  gamma : real,
  left : PdeHyperbolic.euler_state,
  right : PdeHyperbolic.euler_state
} -> PdeHyperbolic.euler_riemann_solution
```

`nag_pde_1d_euler_exact args` solves the exact 1D ideal-gas Euler Riemann problem ([`d03px`](#val-d03px)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_euler_exact.gamma"></a>`gamma` | `real` |  |
| <a name="fld-nag_pde_1d_euler_exact.left"></a>`left` | `PdeHyperbolic.euler_state` |  |
| <a name="fld-nag_pde_1d_euler_exact.right"></a>`right` | `PdeHyperbolic.euler_state` |  |

## 2D Adaptive Local Uniform Grid Refinement MOL (\`D03RA\`, \`D03RB\`)

### <a name="val-d03ra"></a>`d03ra`

```sml
val d03ra : Pde2dMol.options -> Pde2dMol.problem -> Pde2dMol.solution
```

`d03ra opts prob` integrates a 2D time-dependent PDE with ALUGR nested patch refinement.

**Equivalents** NAG [`d03ra`](#val-d03ra) ([`nag_pde_2d_parab_alugr_init`](#val-nag_pde_2d_parab_alugr_init)); [`Pde2dMol.solve`](../../../math/pde/sig/PDE_2D_MOL.md#val-solve).

### <a name="val-nag_pde_2d_parab_alugr_init"></a>`nag_pde_2d_parab_alugr_init`

```sml
val nag_pde_2d_parab_alugr_init : Pde2dMol.options -> Pde2dMol.problem -> Pde2dMol.solution
```

`nag_pde_2d_parab_alugr_init opts prob` starts a 2D ALUGR parabolic MOL integration ([`d03ra`](#val-d03ra)).

### <a name="val-d03rb"></a>`d03rb`

```sml
val d03rb : Pde2dMol.options -> Pde2dMol.solution -> {t1 : real, prob : Pde2dMol.problem} -> Pde2dMol.solution
```

`d03rb opts prev args` continues a 2D ALUGR parabolic MOL integration from `#tEnd prev` to `t1`.

**Equivalents** NAG [`d03rb`](#val-d03rb) ([`nag_pde_2d_parab_alugr_cont`](#val-nag_pde_2d_parab_alugr_cont)); [`Pde2dMol.continue`](../../../math/pde/sig/PDE_2D_MOL.md#val-continue).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03rb.t1"></a>`t1` | `real` |  |
| <a name="fld-d03rb.prob"></a>`prob` | `Pde2dMol.problem` |  |

### <a name="val-nag_pde_2d_parab_alugr_cont"></a>`nag_pde_2d_parab_alugr_cont`

```sml
val nag_pde_2d_parab_alugr_cont : Pde2dMol.options -> Pde2dMol.solution -> {t1 : real, prob : Pde2dMol.problem} -> Pde2dMol.solution
```

`nag_pde_2d_parab_alugr_cont opts prev args` continues a 2D ALUGR MOL integration ([`d03rb`](#val-d03rb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_2d_parab_alugr_cont.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_2d_parab_alugr_cont.prob"></a>`prob` | `Pde2dMol.problem` |  |

---

<sub>Generated by runedoc from lib/compat/nag/pde/nag\_d03\_sig.sml; do not edit.</sub>
