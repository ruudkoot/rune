(* Flat, open, and closed FLRW cosmological models (`FlatLambdaCDM`, `LambdaCDM`,
   `FlatwCDM`, `wCDM`, `Flatw0waCDM`, `w0waCDM`), relativistic radiation and
   neutrinos, standard Planck/WMAP presets, comoving/luminosity/angular-diameter
   distances, lookback time, age, volume elements, and inverse `zAtValue`.

   Area: Science and engineering *)
signature ASTRO_COSMO =
sig
  (* ---- Types & Models ---- *)

  (* Dark-energy equation-of-state parameterization `w(z)`. *)
  datatype dark_energy =
      Lambda                               (* Constant cosmological constant `w = -1`. *)
    | ConstantW of real                    (* Constant equation-of-state `w0`. *)
    | ChevallierPolarskiLinder of {w0 : real, wa : real} (* CPL `w(a) = w0 + wa * (1 - a)`. *)

  (* Complete FLRW cosmological parameter specification. *)
  type params = {
    name : string,
    h0 : real,           (* Present Hubble constant `H_0` in km/s/Mpc (`> 0`). *)
    omegaM0 : real,      (* Present total matter density parameter `Omega_m,0` (`>= 0`). *)
    omegaDe0 : real,     (* Present dark-energy density parameter `Omega_de,0`. *)
    omegaB0 : real option, (* Optional present baryon density `Omega_b,0`. *)
    tCmb0K : real,       (* Present CMB temperature in Kelvin (`0.0` disables photons/neutrinos). *)
    nEff : real,         (* Effective number of relativistic neutrino species (e.g. `3.046`). *)
    mNuEv : real list,   (* Individual neutrino masses in eV (empty = massless). *)
    darkEnergy : dark_energy
  }

  (* Validated immutable FLRW cosmology instance. *)
  type t

  (* ---- Constructors & Standard Presets ---- *)

  (* `make p` validates parameters `p` and constructs an FLRW cosmology `t`. *)
  val make : params -> t

  (* `flatLambdaCdm {h0, omegaM0, tCmb0K}` constructs a spatially flat `Omega_k = 0` LambdaCDM model. *)
  val flatLambdaCdm : {h0 : real, omegaM0 : real, tCmb0K : real} -> t

  (* Planck 2018 TT,TE,EE+lowE+lensing+BAO flat LambdaCDM (`H0 = 67.66`, `Om0 = 0.30966`, `Ob0 = 0.04897`, `Tcmb0 = 2.7255 K`, `Neff = 3.046`, `m_nu = [0, 0, 0.06] eV`). *)
  val planck18 : t

  (* Planck 2015 flat LambdaCDM (`H0 = 67.74`, `Om0 = 0.3075`). *)
  val planck15 : t

  (* WMAP 9-year flat LambdaCDM (`H0 = 69.32`, `Om0 = 0.2865`). *)
  val wmap9 : t

  (* WMAP 7-year flat LambdaCDM (`H0 = 70.4`, `Om0 = 0.272`). *)
  val wmap7 : t

  (* `paramsOf c` returns the resolved `params` of `c`. *)
  val paramsOf : t -> params

  (* `omegaK0 c` returns present curvature density `1 - Omega_m0 - Omega_de0 - Omega_r0`. *)
  val omegaK0 : t -> real

  (* `hubbleDistanceMpc c` returns `c / H_0` in Mpc. *)
  val hubbleDistanceMpc : t -> real

  (* `hubbleTimeGyr c` returns `1 / H_0` in Gyr. *)
  val hubbleTimeGyr : t -> real

  (* ---- Expansion History & Density Parameters ---- *)

  (* `efunc c z` evaluates dimensionless expansion factor `E(z) = H(z) / H_0`. *)
  val efunc : t -> real -> real

  (* `invEfunc c z` evaluates `1 / E(z)`. *)
  val invEfunc : t -> real -> real

  (* `hubbleZ c z` returns `H(z)` in km/s/Mpc. *)
  val hubbleZ : t -> real -> real

  (* `omegaM c z` returns matter density parameter `Omega_m(z)`. *)
  val omegaM : t -> real -> real

  (* `omegaDe c z` returns dark-energy density parameter `Omega_de(z)`. *)
  val omegaDe : t -> real -> real

  (* `criticalDensityKgM3 c z` returns critical density `rho_c(z) = 3 H(z)^2 / (8 pi G)` in kg/m^3. *)
  val criticalDensityKgM3 : t -> real -> real

  (* ---- Distances, Volumes & Times ---- *)

  (* `comovingDistanceMpc c z` returns line-of-sight comoving distance `D_C(z)` in Mpc. *)
  val comovingDistanceMpc : t -> real -> real

  (* `comovingTransverseDistanceMpc c z` returns transverse comoving distance `D_M(z)` in Mpc. *)
  val comovingTransverseDistanceMpc : t -> real -> real

  (* `angularDiameterDistanceMpc c z` returns `D_A(z) = D_M(z) / (1 + z)` in Mpc. *)
  val angularDiameterDistanceMpc : t -> real -> real

  (* `angularDiameterDistanceZ1Z2Mpc c (z1, z2)` returns angular diameter distance between redshifts `z1` and `z2` in Mpc. *)
  val angularDiameterDistanceZ1Z2Mpc : t -> real * real -> real

  (* `luminosityDistanceMpc c z` returns `D_L(z) = (1 + z) * D_M(z)` in Mpc. *)
  val luminosityDistanceMpc : t -> real -> real

  (* `distanceModulus c z` returns distance modulus `mu(z) = 5 log10(D_L / 10 pc)`. *)
  val distanceModulus : t -> real -> real

  (* `comovingVolumeMpc3 c z` returns total comoving volume out to `z` in Mpc^3. *)
  val comovingVolumeMpc3 : t -> real -> real

  (* `differentialComovingVolumeMpc3Sr c z` returns `dV_c / (dz dOmega)` in Mpc^3 / sr. *)
  val differentialComovingVolumeMpc3Sr : t -> real -> real

  (* `lookbackTimeGyr c z` returns lookback time `t_L(z)` in Gyr. *)
  val lookbackTimeGyr : t -> real -> real

  (* `ageGyr c z` returns age of the universe at redshift `z` in Gyr. *)
  val ageGyr : t -> real -> real

  (* `kpcProperPerArcmin c z` returns transverse proper scale in kpc/arcmin at `z`. *)
  val kpcProperPerArcmin : t -> real -> real

  (* `arcsecPerKpcProper c z` returns apparent angular size in arcsec/kpc at `z`. *)
  val arcsecPerKpcProper : t -> real -> real

  (* `zAtValue {func, target, zMin, zMax, tol}` inverts monotonic cosmological quantity `func` for redshift `z in [zMin, zMax]`. *)
  val zAtValue : {
    func : real -> real,
    target : real,
    zMin : real,
    zMax : real,
    tol : real
  } -> real
end
