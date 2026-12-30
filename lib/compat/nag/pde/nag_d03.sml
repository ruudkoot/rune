(* NAG Mark 31.1 Chapter D03 compatibility facade delegating to `lib/math/pde`.

   Implements: NAG_D03 *)
structure NagD03 :> NAG_D03 =
struct
  (* ---- 2D and 3D Elliptic Solvers (`D03EA`-`D03EF`, `D03FA`, `D03UA`) ---- *)

  fun d03ea opts stencil = PdeElliptic.solveSip2d opts stencil
  fun nag_pde_2d_elliptic_sip opts stencil = d03ea opts stencil

  fun d03eb (opts : PdeElliptic.sip_options) (prob : PdeElliptic.elliptic_2d) =
    let
      val {stencil, ...} = PdeElliptic.assemble2d prob
    in
      PdeElliptic.solveSip2d opts stencil
    end
  fun nag_pde_2d_elliptic_sip_iter opts prob = d03eb opts prob

  fun d03ec opts stencil = PdeElliptic.solveSip3d opts stencil
  fun nag_pde_3d_elliptic_sip opts stencil = d03ec opts stencil

  fun d03ed opts prob = PdeElliptic.solve2d opts prob
  fun nag_pde_2d_elliptic_mg opts prob = d03ed opts prob

  fun d03ee prob = PdeElliptic.assemble2d prob
  fun nag_pde_2d_elliptic_fd7 prob = d03ee prob

  fun d03ef prob = PdeElliptic.assemble2d prob
  fun nag_pde_2d_elliptic_fd5 prob = d03ef prob

  fun d03fa spec = PdeElliptic.solveFastPoisson3d spec
  fun nag_pde_3d_helmholtz_fft spec = d03fa spec

  fun d03ua opts prob = PdeElliptic.solve3d opts prob
  fun nag_pde_3d_elliptic_mg opts prob = d03ua opts prob

  (* ---- 1D Black-Scholes PDE (`D03NC`, `D03ND`, `D03NE`) ---- *)

  fun d03nc opts spec = PdeBlackScholes.solvePde opts spec
  fun nag_pde_1d_blackscholes_fd opts spec = d03nc opts spec

  fun d03nd spec = PdeBlackScholes.analytic spec
  fun nag_pde_1d_blackscholes_analytic spec = d03nd spec

  fun d03ne opts spec = PdeBlackScholes.solveAveragePrice opts spec
  fun nag_pde_1d_blackscholes_asian opts spec = d03ne opts spec

  (* ---- 1D Parabolic/DAE Method of Lines (`D03PC`, `D03PD`, `D03PH`, `D03PP`, `D03PR`) ---- *)

  fun d03pc opts spec = Pde1dMol.solveFd opts spec
  fun nag_pde_1d_parab_fd opts spec = d03pc opts spec

  fun d03pd opts spec = Pde1dMol.solveCollocation opts spec
  fun nag_pde_1d_parab_coll opts spec = d03pd opts spec

  fun d03ph opts spec = Pde1dMol.solveFd opts spec
  fun nag_pde_1d_parab_dae_fd opts spec = d03ph opts spec

  fun d03pp opts spec = Pde1dMol.solveMovingMesh opts spec
  fun nag_pde_1d_parab_remesh_fd opts spec = d03pp opts spec

  fun d03pr opts spec = Pde1dMol.solveKellerBox opts spec
  fun nag_pde_1d_parab_keller opts spec = d03pr opts spec

  (* ---- 1D Hyperbolic Conservation Laws & Euler Riemann Solvers ---- *)

  fun d03pf opts spec = PdeHyperbolic.solve opts spec
  fun nag_pde_1d_hyp_conv_diff opts spec = d03pf opts spec

  fun d03pl (opts : PdeHyperbolic.options) spec =
    let
      val stiffOpts : PdeHyperbolic.options = {
        fluxScheme = #fluxScheme opts,
        reconstruction = #reconstruction opts,
        integrator = PdeHyperbolic.BdfStiff,
        cfl = #cfl opts,
        fixedDt = #fixedDt opts,
        entropyFix = #entropyFix opts,
        rtol = #rtol opts,
        atol = #atol opts,
        limits = #limits opts
      }
    in
      PdeHyperbolic.solve stiffOpts spec
    end
  fun nag_pde_1d_hyp_remesh opts spec = d03pl opts spec

  fun d03ps opts spec = PdeHyperbolic.solve opts spec
  fun nag_pde_1d_hyp_keller_upwind opts spec = d03ps opts spec

  fun d03pu {gamma, left, right} =
    let
      val law = PdeHyperbolic.eulerLaw {gamma = gamma}
      val uL = PdeHyperbolic.eulerPrimToCons {gamma = gamma} left
      val uR = PdeHyperbolic.eulerPrimToCons {gamma = gamma} right
    in
      case #roeFlux law of
        SOME f => f (uL, uR)
      | NONE => PdeError.fail (PdeError.InvalidConfig, "NagD03.d03pu: missing Euler Roe flux")
    end
  fun nag_pde_1d_euler_roe args = d03pu args

  fun d03pv {gamma, left, right} =
    let
      val law = PdeHyperbolic.eulerLaw {gamma = gamma}
      val uL = PdeHyperbolic.eulerPrimToCons {gamma = gamma} left
      val uR = PdeHyperbolic.eulerPrimToCons {gamma = gamma} right
    in
      case #osherFlux law of
        SOME f => f (uL, uR)
      | NONE => PdeError.fail (PdeError.InvalidConfig, "NagD03.d03pv: missing Euler Osher flux")
    end
  fun nag_pde_1d_euler_osher args = d03pv args

  fun d03pw {gamma, left, right} =
    let
      val law = PdeHyperbolic.eulerLaw {gamma = gamma}
      val uL = PdeHyperbolic.eulerPrimToCons {gamma = gamma} left
      val uR = PdeHyperbolic.eulerPrimToCons {gamma = gamma} right
    in
      case #hllcFlux law of
        SOME f => f (uL, uR)
      | NONE => PdeError.fail (PdeError.InvalidConfig, "NagD03.d03pw: missing Euler HLLC flux")
    end
  fun nag_pde_1d_euler_hll args = d03pw args

  fun d03px args = PdeHyperbolic.solveEulerRiemann args
  fun nag_pde_1d_euler_exact args = d03px args

  (* ---- 2D Adaptive Local Uniform Grid Refinement MOL (`D03RA`, `D03RB`) ---- *)

  fun d03ra opts prob = Pde2dMol.solve opts prob
  fun nag_pde_2d_parab_alugr_init opts prob = d03ra opts prob

  fun d03rb opts prev args = Pde2dMol.continue opts prev args
  fun nag_pde_2d_parab_alugr_cont opts prev args = d03rb opts prev args
end
