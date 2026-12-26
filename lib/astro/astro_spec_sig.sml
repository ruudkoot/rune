(* Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and
   Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength
   conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric
   radial velocity corrections, airmass, and Galactic dust extinction laws.

   Area: Science and engineering *)
signature ASTRO_SPEC =
sig
  (* ---- Flux & Magnitude Systems ---- *)

  (* `abMagToJy mag` converts AB magnitude to spectral flux density in Janskys (`3631 * 10^(-0.4 * mag)`). *)
  val abMagToJy : real -> real

  (* `jyToAbMag jy` converts spectral flux density in Janskys to AB magnitude. *)
  val jyToAbMag : real -> real

  (* `stMagToFlam mag` converts ST magnitude to `F_lambda` in `erg / (s * cm^2 * Angstrom)`. *)
  val stMagToFlam : real -> real

  (* `flamToStMag flam` converts `F_lambda` (`erg / (s * cm^2 * Angstrom)`) to ST magnitude. *)
  val flamToStMag : real -> real

  (* `fnuToFlam {fnuCgs, wavelengthAngstrom}` converts `F_nu` (`erg / (s * cm^2 * Hz)`) to `F_lambda` (`erg / (s * cm^2 * Angstrom)`). *)
  val fnuToFlam : {fnuCgs : real, wavelengthAngstrom : real} -> real

  (* `flamToFnu {flamCgs, wavelengthAngstrom}` converts `F_lambda` to `F_nu`. *)
  val flamToFnu : {flamCgs : real, wavelengthAngstrom : real} -> real

  (* `luptonAsinhMag {flux, f0, softeningB}` computes the SDSS/Lupton (1999) asinh magnitude `-2.5/ln(10) * (asinh(flux / (2*b*f0)) + ln(b))`. *)
  val luptonAsinhMag : {flux : real, f0 : real, softeningB : real} -> real

  (* `absoluteMag {apparentMag, distancePc}` returns `M = m - 5 * log10(d / 10 pc)`. *)
  val absoluteMag : {apparentMag : real, distancePc : real} -> real

  (* ---- Blackbody Radiation ---- *)

  (* `planckBnu {tempK, freqHz}` evaluates Planck spectral radiance `B_nu(T)` in `W / (m^2 * Hz * sr)`. *)
  val planckBnu : {tempK : real, freqHz : real} -> real

  (* `planckBlambda {tempK, wavelengthM}` evaluates Planck spectral radiance `B_lambda(T)` in `W / (m^3 * sr)`. *)
  val planckBlambda : {tempK : real, wavelengthM : real} -> real

  (* `wienPeakWavelengthM tempK` returns Wien's displacement peak wavelength in meters. *)
  val wienPeakWavelengthM : real -> real

  (* `stefanBoltzmannFlux tempK` returns bolometric surface flux `sigma * T^4` in `W / m^2`. *)
  val stefanBoltzmannFlux : real -> real

  (* ---- Wavelength, Air/Vacuum & Doppler / Radial Velocity ---- *)

  (* Air-to-vacuum index-of-refraction formula selection. *)
  datatype air_vac_model =
      Morton2000 (* IAU standard Morton (2000) / Birch & Downs formula. *)
    | Ciddor1996 (* High-precision Ciddor (1996) formula (200 nm - 2000 nm). *)

  (* `vacToAir (model, lambdaVacAngstrom)` converts vacuum wavelength in Angstroms to standard-air wavelength. *)
  val vacToAir : air_vac_model * real -> real

  (* `airToVac (model, lambdaAirAngstrom)` converts standard-air wavelength in Angstroms to vacuum wavelength. *)
  val airToVac : air_vac_model * real -> real

  (* Doppler velocity convention. *)
  datatype doppler_convention =
      DopplerOptical      (* `v = c * (lambda - lambda0) / lambda0 = c * z`. *)
    | DopplerRadio        (* `v = c * (nu0 - nu) / nu0 = c * z / (1 + z)`. *)
    | DopplerRelativistic (* `v = c * ((1+z)^2 - 1) / ((1+z)^2 + 1)`. *)

  (* `redshiftToVelocity (conv, z)` converts spectroscopic redshift `z` to radial velocity in m/s. *)
  val redshiftToVelocity : doppler_convention * real -> real

  (* `velocityToRedshift (conv, velMS)` converts radial velocity in m/s to redshift `z`. *)
  val velocityToRedshift : doppler_convention * real -> real

  (* `barycentricVelCorrFromState state obsCtx target` computes the barycentric velocity correction (m/s) toward `target` from Earth's state. *)
  val barycentricVelCorrFromState : {earthBaryState : {posKm : AstroConst.vec3, velKmS : AstroConst.vec3}} -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* `heliocentricVelCorrFromState state obsCtx target` computes the heliocentric velocity correction (m/s) toward `target` from Earth's state. *)
  val heliocentricVelCorrFromState : {earthHelioState : {posKm : AstroConst.vec3, velKmS : AstroConst.vec3}} -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* `barycentricTimeCorrFromState state obsCtx target` computes `(BJD_TDB - JD_TDB)` in seconds toward `target` from Earth/Sun positions. *)
  val barycentricTimeCorrFromState : {earthBaryPosKm : AstroConst.vec3, sunBaryPosKm : AstroConst.vec3} -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* ---- Atmospheric Airmass & Galactic Dust Extinction ---- *)

  (* Airmass approximation model as a function of true/apparent altitude. *)
  datatype airmass_model =
      PlaneParallel   (* `sec(z) = 1 / sin(alt)`. *)
    | KastenYoung1989 (* Kasten & Young (1989) spherical refracted atmosphere. *)
    | Pickering2002   (* Pickering (2002) apparent-altitude formula down to horizon. *)
    | Young1994       (* Young (1994) true zenith-distance formula. *)

  (* `airmass (model, alt)` evaluates atmospheric airmass `X(alt)` (`>= 1.0`). *)
  val airmass : airmass_model * AstroConst.angle -> real

  (* Galactic & extragalactic dust extinction law. *)
  datatype extinction_law =
      Ccm89 of {rv : real}         (* Cardelli, Clayton & Mathis (1989), canonical `rv = 3.1`. *)
    | ODonnell94 of {rv : real}    (* O'Donnell (1994) optical update to CCM89. *)
    | Fitzpatrick99 of {rv : real} (* Fitzpatrick (1999) UV-optical-IR cubic-spline law. *)
    | Calzetti00 of {rv : real}    (* Calzetti et al. (2000) starburst attenuation curve (`rv = 4.05`). *)

  (* `extinctionAv (law, av, wavelengthAngstrom)` returns extinction `A(lambda)` in magnitudes for visual extinction `A_V = av`. *)
  val extinctionAv : extinction_law * real * real -> real

  (* `dereddenFlux (law, ebv, wavelengthAngstrom, flux)` removes dust reddening for color excess `E(B-V) = ebv`. *)
  val dereddenFlux : extinction_law * real * real * real -> real
end
