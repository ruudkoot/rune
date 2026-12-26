# Astronomy and astrophysics (core)

Pure Standard ML '97 astronomy and astrophysics core: error model, IAU/CODATA
constants, IAU time scales, ICRS/CIRS/ITRS/galactic frames, Keplerian/SGP4
orbits, FITS WCS transformations, IVOA MOC 2.0 interval algebra, FLRW
cosmology, spectroscopic &amp; dust models, 2D aperture/PSF photometry, and
blind plate solving.

Sub-libraries:
\- `lib/astro/io`: FITS 4.0 images/tables/streaming, VOTable/SAO/DS9 regions, and I/O adapters (`AstroIo`)
\- `lib/astro/ephem`: VSOP87, ELP2000-82B, NAIF SPK, and JPL DE ephemerides
\- `lib/astro/healpix`: HEALPix tessellation and spherical harmonic transforms (SHT)

`lib/astro` is 100% pure Standard ML '97 with zero C FFI (`no _prim`).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`ASTRO_CONST`](sig/ASTRO_CONST.md) | IAU 2012/2015 nominal astronomical and CODATA physical constants, sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision SOFA-compatible 3D spherical vector/matrix primitives. |
| [`ASTRO_COSMO`](sig/ASTRO_COSMO.md) | Flat, open, and closed FLRW cosmological models (`FlatLambdaCDM`, `LambdaCDM`, `FlatwCDM`, `wCDM`, `Flatw0waCDM`, `w0waCDM`), relativistic radiation and neutrinos, standard Planck/WMAP presets, comoving/luminosity/angular-diameter distances, lookback time, age, volume elements, and inverse `zAtValue`. |
| [`ASTRO_ERROR`](sig/ASTRO_ERROR.md) | Structured error diagnostics shared across `lib/astro`, `lib/astro/io`, `lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`, and `lib/astro/relation`. |
| [`ASTRO_FRAME`](sig/ASTRO_FRAME.md) | IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession- nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec, AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion, relativistic aberration &amp; light deflection, and SOFA atmospheric refraction. |
| [`ASTRO_LIMITS`](sig/ASTRO_LIMITS.md) | Unified pre-allocation DoS resource limits shared across `lib/astro`, `lib/astro/io`, `lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`, and `lib/astro/relation`. |
| [`ASTRO_MOC`](sig/ASTRO_MOC.md) | IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and lossless ASCII codecs. (JSON and FITS `NUNIQ` codecs live in `AstroIo`.) |
| [`ASTRO_ORBIT`](sig/ASTRO_ORBIT.md) | Two-body Keplerian/equinoctial orbital mechanics, universal-variable propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite propagation. |
| [`ASTRO_PHOT`](sig/ASTRO_PHOT.md) | 2D astronomical image analysis: SEP/SExtractor bicubic mesh background &amp; RMS estimation, DAOStarFinder matched-filter &amp; deblended segmentation source detection, exact analytical circular/elliptical aperture photometry, and Gaussian/Moffat/empirical ePSF photometry via `lib/math` `Optimize`. |
| [`ASTRO_REPL`](sig/ASTRO_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core `lib/astro` opaque types ([`AstroConst.angle`](sig/ASTRO_CONST.md#type-angle), [`AstroTime.t`](sig/ASTRO_TIME.md#type-t), [`AstroTime.eop_table`](sig/ASTRO_TIME.md#type-eop_table), [`AstroOrbit.sgp4_sat`](sig/ASTRO_ORBIT.md#type-sgp4_sat), [`Wcs.t`](sig/WCS.md#type-t), [`AstroMoc.smoc`](sig/ASTRO_MOC.md#type-smoc), [`AstroMoc.tmoc`](sig/ASTRO_MOC.md#type-tmoc), [`AstroMoc.stmoc`](sig/ASTRO_MOC.md#type-stmoc), [`AstroCosmo.t`](sig/ASTRO_COSMO.md#type-t), [`AstroPhot.epsf`](sig/ASTRO_PHOT.md#type-epsf), and [`AstroSolve.quad_index`](sig/ASTRO_SOLVE.md#type-quad_index)). |
| [`ASTRO_SOLVE`](sig/ASTRO_SOLVE.md) | Blind geometric-asterism astronomical plate solving: Lang et al. (2010) 4-star quad hash index builder, Groth (1986) 3-star triangle similarity fallback, Bayesian log-odds verification, and iterative `TAN` \+ `SIP` WCS fitting. (FITS/index persistence codecs live in `AstroIo`.) |
| [`ASTRO_SPEC`](sig/ASTRO_SPEC.md) | Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric radial velocity corrections, airmass, and Galactic dust extinction laws. |
| [`ASTRO_TIME`](sig/ASTRO_TIME.md) | High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT, UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges. |
| [`WCS`](sig/WCS.md) | Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &amp; Greisen spherical projections, Paper III spectral axes, Paper IV time axes, Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and tie-point tangent-plane WCS fitting. |

---

<sub>Generated by runedoc; do not edit.</sub>
