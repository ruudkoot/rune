(* NAG Mark 31.1 Chapter `D03` compatibility facade covering 2D/3D elliptic
   SIP, FFT/DCT Helmholtz, multigrid, 1D Black-Scholes PDE/analytic/Asian,
   1D parabolic/DAE/collocation/Keller-box/moving-mesh MOL, 1D hyperbolic
   conservation laws and Euler Riemann fluxes, and 2D ALUGR parabolic MOL.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D03` (`d03ea`, `d03eb`, `d03ec`, `d03ed`,
   `d03ee`, `d03ef`, `d03fa`, `d03nc`, `d03nd`, `d03ne`, `d03pc`, `d03pd`,
   `d03pf`, `d03ph`, `d03pl`, `d03pp`, `d03pr`, `d03ps`, `d03pu`, `d03pv`,
   `d03pw`, `d03px`, `d03ra`, `d03rb`, `d03ua`); `Pde1dMol`, `PdeHyperbolic`,
   `Pde2dMol`, `PdeElliptic`, `PdeBlackScholes`. *)
signature NAG_D03 =
sig
  (* ---- 2D and 3D Elliptic Solvers (`D03EA`-`D03EF`, `D03FA`, `D03UA`) ---- *)

  (* `d03ea opts stencil` solves a 2D 5-point elliptic FD system via Stone's SIP.

     Equivalents: NAG `d03ea` (`nag_pde_2d_elliptic_sip`); `PdeElliptic.solveSip2d`. *)
  val d03ea : PdeElliptic.sip_options -> PdeElliptic.stencil_2d -> PdeElliptic.result_2d

  (* `nag_pde_2d_elliptic_sip opts stencil` solves a 2D 5-point system via Stone's SIP (`d03ea`). *)
  val nag_pde_2d_elliptic_sip : PdeElliptic.sip_options -> PdeElliptic.stencil_2d -> PdeElliptic.result_2d

  (* `d03eb opts prob` discretizes and solves a general 2D elliptic PDE via Stone's SIP.

     Equivalents: NAG `d03eb` (`nag_pde_2d_elliptic_sip_iter`); `PdeElliptic.solve2d`. *)
  val d03eb : PdeElliptic.sip_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d

  (* `nag_pde_2d_elliptic_sip_iter opts prob` solves a general 2D elliptic PDE via SIP (`d03eb`). *)
  val nag_pde_2d_elliptic_sip_iter : PdeElliptic.sip_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d

  (* `d03ec opts stencil` solves a 3D 7-point elliptic FD system via Stone's 3D SIP.

     Equivalents: NAG `d03ec` (`nag_pde_3d_elliptic_sip`); `PdeElliptic.solveSip3d`. *)
  val d03ec : PdeElliptic.sip_options -> PdeElliptic.stencil_3d -> PdeElliptic.result_3d

  (* `nag_pde_3d_elliptic_sip opts stencil` solves a 3D 7-point system via Stone's 3D SIP (`d03ec`). *)
  val nag_pde_3d_elliptic_sip : PdeElliptic.sip_options -> PdeElliptic.stencil_3d -> PdeElliptic.result_3d

  (* `d03ed opts prob` solves a general 2D elliptic PDE via geometric or algebraic multigrid.

     Equivalents: NAG `d03ed` (`nag_pde_2d_elliptic_mg`); `PdeElliptic.solve2d`. *)
  val d03ed : PdeElliptic.mg_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d

  (* `nag_pde_2d_elliptic_mg opts prob` solves a 2D elliptic PDE via multigrid (`d03ed`). *)
  val nag_pde_2d_elliptic_mg : PdeElliptic.mg_options -> PdeElliptic.elliptic_2d -> PdeElliptic.result_2d

  (* `d03ee prob` discretizes a general 2D elliptic PDE into a stencil and CSR sparse matrix.

     Equivalents: NAG `d03ee` (`nag_pde_2d_elliptic_fd7`); `PdeElliptic.assemble2d`. *)
  val d03ee : PdeElliptic.elliptic_2d -> {
    stencil : PdeElliptic.stencil_2d,
    matrix : SparseMat.f64,
    rhs : Tensor.f64
  }

  (* `nag_pde_2d_elliptic_fd7 prob` discretizes a general 2D elliptic PDE (`d03ee`). *)
  val nag_pde_2d_elliptic_fd7 : PdeElliptic.elliptic_2d -> {
    stencil : PdeElliptic.stencil_2d,
    matrix : SparseMat.f64,
    rhs : Tensor.f64
  }

  (* `d03ef prob` discretizes a 5-point 2D elliptic PDE into a stencil and CSR sparse matrix.

     Equivalents: NAG `d03ef` (`nag_pde_2d_elliptic_fd5`); `PdeElliptic.assemble2d`. *)
  val d03ef : PdeElliptic.elliptic_2d -> {
    stencil : PdeElliptic.stencil_2d,
    matrix : SparseMat.f64,
    rhs : Tensor.f64
  }

  (* `nag_pde_2d_elliptic_fd5 prob` discretizes a 5-point 2D elliptic PDE (`d03ef`). *)
  val nag_pde_2d_elliptic_fd5 : PdeElliptic.elliptic_2d -> {
    stencil : PdeElliptic.stencil_2d,
    matrix : SparseMat.f64,
    rhs : Tensor.f64
  }

  (* `d03fa spec` solves the 3D Helmholtz/Poisson equation `-Delta u + lambda * u = f` via FFT/DCT/DST.

     Equivalents: NAG `d03fa` (`nag_pde_3d_helmholtz_fft`); `PdeElliptic.solveFastPoisson3d`. *)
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

  (* `nag_pde_3d_helmholtz_fft spec` solves the 3D Helmholtz equation via FFT/DCT/DST (`d03fa`). *)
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

  (* `d03ua opts prob` solves a general 3D elliptic PDE via geometric or algebraic multigrid.

     Equivalents: NAG `d03ua` (`nag_pde_3d_elliptic_mg`); `PdeElliptic.solve3d`. *)
  val d03ua : PdeElliptic.mg_options -> PdeElliptic.elliptic_3d -> PdeElliptic.result_3d

  (* `nag_pde_3d_elliptic_mg opts prob` solves a general 3D elliptic PDE via multigrid (`d03ua`). *)
  val nag_pde_3d_elliptic_mg : PdeElliptic.mg_options -> PdeElliptic.elliptic_3d -> PdeElliptic.result_3d

  (* ---- 1D Black-Scholes PDE (`D03NC`, `D03ND`, `D03NE`) ---- *)

  (* `d03nc opts spec` solves the 1D Black-Scholes PDE for European, American, or barrier options.

     Equivalents: NAG `d03nc` (`nag_pde_1d_blackscholes_fd`); `PdeBlackScholes.solvePde`. *)
  val d03nc : PdeBlackScholes.pde_options -> {
    kind : PdeBlackScholes.option_kind,
    style : PdeBlackScholes.exercise_style,
    barrier : PdeBlackScholes.barrier_spec,
    params : PdeBlackScholes.market_params
  } -> PdeBlackScholes.pde_result

  (* `nag_pde_1d_blackscholes_fd opts spec` solves the 1D Black-Scholes PDE (`d03nc`). *)
  val nag_pde_1d_blackscholes_fd : PdeBlackScholes.pde_options -> {
    kind : PdeBlackScholes.option_kind,
    style : PdeBlackScholes.exercise_style,
    barrier : PdeBlackScholes.barrier_spec,
    params : PdeBlackScholes.market_params
  } -> PdeBlackScholes.pde_result

  (* `d03nd spec` computes closed-form Black-Scholes price and Greeks for European or single-barrier options.

     Equivalents: NAG `d03nd` (`nag_pde_1d_blackscholes_analytic`); `PdeBlackScholes.analytic`. *)
  val d03nd : {
    kind : PdeBlackScholes.option_kind,
    barrier : PdeBlackScholes.barrier_spec,
    params : PdeBlackScholes.market_params
  } -> PdeBlackScholes.greeks

  (* `nag_pde_1d_blackscholes_analytic spec` evaluates analytic Black-Scholes price and Greeks (`d03nd`). *)
  val nag_pde_1d_blackscholes_analytic : {
    kind : PdeBlackScholes.option_kind,
    barrier : PdeBlackScholes.barrier_spec,
    params : PdeBlackScholes.market_params
  } -> PdeBlackScholes.greeks

  (* `d03ne opts spec` prices continuously monitored arithmetic Asian options via Vecer's 1D PDE.

     Equivalents: NAG `d03ne` (`nag_pde_1d_blackscholes_asian`); `PdeBlackScholes.solveAveragePrice`. *)
  val d03ne : PdeBlackScholes.pde_options -> {
    kind : PdeBlackScholes.option_kind,
    strikeType : PdeBlackScholes.asian_strike,
    params : PdeBlackScholes.market_params
  } -> PdeBlackScholes.asian_result

  (* `nag_pde_1d_blackscholes_asian opts spec` prices arithmetic Asian options via 1D PDE (`d03ne`). *)
  val nag_pde_1d_blackscholes_asian : PdeBlackScholes.pde_options -> {
    kind : PdeBlackScholes.option_kind,
    strikeType : PdeBlackScholes.asian_strike,
    params : PdeBlackScholes.market_params
  } -> PdeBlackScholes.asian_result

  (* ---- 1D Parabolic/DAE Method of Lines (`D03PC`, `D03PD`, `D03PH`, `D03PP`, `D03PR`) ---- *)

  (* `d03pc opts spec` integrates a 1D flux-form parabolic PDE by Skeel-Berzins finite differences.

     Equivalents: NAG `d03pc` (`nag_pde_1d_parab_fd`); `Pde1dMol.solveFd`. *)
  val d03pc : Pde1dMol.fd_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `nag_pde_1d_parab_fd opts spec` integrates a 1D parabolic PDE by Skeel-Berzins FD (`d03pc`). *)
  val nag_pde_1d_parab_fd : Pde1dMol.fd_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `d03pd opts spec` integrates a 1D flux-form PDE by piecewise C0 Gauss-Legendre collocation.

     Equivalents: NAG `d03pd` (`nag_pde_1d_parab_coll`); `Pde1dMol.solveCollocation`. *)
  val d03pd : Pde1dMol.collocation_options -> {
    pde : Pde1dMol.flux_pde,
    breakpoints : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `nag_pde_1d_parab_coll opts spec` integrates a 1D PDE by piecewise C0 collocation (`d03pd`). *)
  val nag_pde_1d_parab_coll : Pde1dMol.collocation_options -> {
    pde : Pde1dMol.flux_pde,
    breakpoints : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `d03ph opts spec` integrates a 1D parabolic PDE coupled to auxiliary ODE/DAEs via Skeel-Berzins FD.

     Equivalents: NAG `d03ph` (`nag_pde_1d_parab_dae_fd`); `Pde1dMol.solveFd`. *)
  val d03ph : Pde1dMol.fd_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `nag_pde_1d_parab_dae_fd opts spec` integrates a coupled 1D PDE-ODE/DAE system (`d03ph`). *)
  val nag_pde_1d_parab_dae_fd : Pde1dMol.fd_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `d03pp opts spec` integrates a 1D parabolic PDE with adaptive `MMPDE5`/`MMPDE6` moving nodes.

     Equivalents: NAG `d03pp` (`nag_pde_1d_parab_remesh_fd`); `Pde1dMol.solveMovingMesh`. *)
  val d03pp : Pde1dMol.moving_mesh_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `nag_pde_1d_parab_remesh_fd opts spec` integrates a 1D PDE with adaptive moving mesh (`d03pp`). *)
  val nag_pde_1d_parab_remesh_fd : Pde1dMol.moving_mesh_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `d03pr opts spec` integrates a 1D first-order PDE system using the second-order Keller Box scheme.

     Equivalents: NAG `d03pr` (`nag_pde_1d_parab_keller`); `Pde1dMol.solveKellerBox`. *)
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

  (* `nag_pde_1d_parab_keller opts spec` integrates a 1D PDE system via Keller Box (`d03pr`). *)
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

  (* ---- 1D Hyperbolic Conservation Laws & Euler Riemann Solvers (`D03PF`, `D03PL`, `D03PS`, `D03PU`-`D03PX`) ---- *)

  (* `d03pf opts spec` integrates a 1D hyperbolic conservation law or convection-diffusion PDE.

     Equivalents: NAG `d03pf` (`nag_pde_1d_hyp_conv_diff`); `PdeHyperbolic.solve`. *)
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

  (* `nag_pde_1d_hyp_conv_diff opts spec` integrates a 1D hyperbolic/convection-diffusion PDE (`d03pf`). *)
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

  (* `d03pl opts spec` integrates a stiff 1D hyperbolic/convection-diffusion system using BDF time stepping.

     Equivalents: NAG `d03pl` (`nag_pde_1d_hyp_remesh`); `PdeHyperbolic.solve`. *)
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

  (* `nag_pde_1d_hyp_remesh opts spec` integrates a stiff 1D hyperbolic/convection-diffusion system (`d03pl`). *)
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

  (* `d03ps opts spec` integrates a 1D hyperbolic conservation law with TVD MUSCL or WENO5 upwind fluxes.

     Equivalents: NAG `d03ps` (`nag_pde_1d_hyp_keller_upwind`); `PdeHyperbolic.solve`. *)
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

  (* `nag_pde_1d_hyp_keller_upwind opts spec` integrates a 1D hyperbolic PDE with upwind flux (`d03ps`). *)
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

  (* `d03pu {gamma, left, right}` evaluates the 1D Euler Roe numerical interface flux with Harten entropy fix.

     Equivalents: NAG `d03pu` (`nag_pde_1d_euler_roe`); `PdeHyperbolic.eulerLaw`. *)
  val d03pu : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector

  (* `nag_pde_1d_euler_roe args` evaluates the 1D Euler Roe flux (`d03pu`). *)
  val nag_pde_1d_euler_roe : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector

  (* `d03pv {gamma, left, right}` evaluates the 1D Euler Osher-Solomon numerical interface flux.

     Equivalents: NAG `d03pv` (`nag_pde_1d_euler_osher`); `PdeHyperbolic.eulerLaw`. *)
  val d03pv : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector

  (* `nag_pde_1d_euler_osher args` evaluates the 1D Euler Osher-Solomon flux (`d03pv`). *)
  val nag_pde_1d_euler_osher : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector

  (* `d03pw {gamma, left, right}` evaluates the 1D Euler HLLC contact-resolving numerical interface flux.

     Equivalents: NAG `d03pw` (`nag_pde_1d_euler_hll`); `PdeHyperbolic.eulerLaw`. *)
  val d03pw : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector

  (* `nag_pde_1d_euler_hll args` evaluates the 1D Euler HLLC numerical interface flux (`d03pw`). *)
  val nag_pde_1d_euler_hll : {gamma : real, left : PdeHyperbolic.euler_state, right : PdeHyperbolic.euler_state} -> RealVector.vector

  (* `d03px {gamma, left, right}` solves the exact 1D ideal-gas Euler Riemann problem.

     Equivalents: NAG `d03px` (`nag_pde_1d_euler_exact`); `PdeHyperbolic.solveEulerRiemann`. *)
  val d03px : {
    gamma : real,
    left : PdeHyperbolic.euler_state,
    right : PdeHyperbolic.euler_state
  } -> PdeHyperbolic.euler_riemann_solution

  (* `nag_pde_1d_euler_exact args` solves the exact 1D ideal-gas Euler Riemann problem (`d03px`). *)
  val nag_pde_1d_euler_exact : {
    gamma : real,
    left : PdeHyperbolic.euler_state,
    right : PdeHyperbolic.euler_state
  } -> PdeHyperbolic.euler_riemann_solution

  (* ---- 2D Adaptive Local Uniform Grid Refinement MOL (`D03RA`, `D03RB`) ---- *)

  (* `d03ra opts prob` integrates a 2D time-dependent PDE with ALUGR nested patch refinement.

     Equivalents: NAG `d03ra` (`nag_pde_2d_parab_alugr_init`); `Pde2dMol.solve`. *)
  val d03ra : Pde2dMol.options -> Pde2dMol.problem -> Pde2dMol.solution

  (* `nag_pde_2d_parab_alugr_init opts prob` starts a 2D ALUGR parabolic MOL integration (`d03ra`). *)
  val nag_pde_2d_parab_alugr_init : Pde2dMol.options -> Pde2dMol.problem -> Pde2dMol.solution

  (* `d03rb opts prev args` continues a 2D ALUGR parabolic MOL integration from `#tEnd prev` to `t1`.

     Equivalents: NAG `d03rb` (`nag_pde_2d_parab_alugr_cont`); `Pde2dMol.continue`. *)
  val d03rb : Pde2dMol.options -> Pde2dMol.solution -> {t1 : real, prob : Pde2dMol.problem} -> Pde2dMol.solution

  (* `nag_pde_2d_parab_alugr_cont opts prev args` continues a 2D ALUGR MOL integration (`d03rb`). *)
  val nag_pde_2d_parab_alugr_cont : Pde2dMol.options -> Pde2dMol.solution -> {t1 : real, prob : Pde2dMol.problem} -> Pde2dMol.solution
end
