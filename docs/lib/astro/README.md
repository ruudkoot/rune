# Astronomy and astrophysics

Pure Standard ML '97 astronomy, astrophysics, FITS 4.0, WCS, IAU time scales
and reference frames, ephemerides, orbital mechanics, HEALPix/SHT, IVOA MOC 2.0,
cosmology, photometry, and blind plate solving.

`lib/astro` is 100% pure Standard ML '97 with zero C FFI (`no _prim`), and is
`RuneOnly` per `docs/plans/lib/astro.md` (`D1`, `D10`).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`ASTRO_CONST`](sig/ASTRO_CONST.md) | IAU 2012/2015 nominal astronomical and CODATA physical constants, sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision SOFA-compatible 3D spherical vector/matrix primitives. |
| [`ASTRO_COSMO`](sig/ASTRO_COSMO.md) | Flat, open, and closed FLRW cosmological models (`FlatLambdaCDM`, `LambdaCDM`, `FlatwCDM`, `wCDM`, `Flatw0waCDM`, `w0waCDM`), relativistic radiation and neutrinos, standard Planck/WMAP presets, comoving/luminosity/angular-diameter distances, lookback time, age, volume elements, and inverse `zAtValue`. |
| [`ASTRO_EPHEM`](sig/ASTRO_EPHEM.md) | Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00, full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory pure-SML JPL NAIF SPICE DAF/SPK &amp; JPL DE binary readers, PCK/LSK text kernels, physical ephemerides, and observational phenomena. |
| [`ASTRO_ERROR`](sig/ASTRO_ERROR.md) | Structured error diagnostics and unified pre-allocation DoS resource limits shared across `lib/astro`, `lib/astro/plot`, and `lib/astro/relation`. |
| [`ASTRO_FRAME`](sig/ASTRO_FRAME.md) | IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession- nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec, AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion, relativistic aberration &amp; light deflection, and SOFA atmospheric refraction. |
| [`ASTRO_MOC`](sig/ASTRO_MOC.md) | IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` ([`Fits`](str/Fits.md)) codecs. |
| [`ASTRO_ORBIT`](sig/ASTRO_ORBIT.md) | Two-body Keplerian/equinoctial orbital mechanics, universal-variable propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite propagation. |
| [`ASTRO_PHOT`](sig/ASTRO_PHOT.md) | 2D astronomical image analysis: SEP/SExtractor bicubic mesh background &amp; RMS estimation, DAOStarFinder matched-filter &amp; deblended segmentation source detection, exact analytical circular/elliptical aperture photometry, and Gaussian/Moffat/empirical ePSF photometry via `lib/math` `Optimize`. |
| [`ASTRO_SOLVE`](sig/ASTRO_SOLVE.md) | Blind geometric-asterism astronomical plate solving: Lang et al. (2010) 4-star quad hash index builder &amp; FITS-BINTABLE codec, Groth (1986) 3-star triangle similarity fallback, read-only upstream astrometry.net FITS index loader (`index-41xx`/`index-52xx`), Bayesian log-odds verification, and iterative `TAN` \+ `SIP` WCS fitting. |
| [`ASTRO_SPEC`](sig/ASTRO_SPEC.md) | Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric radial velocity corrections, airmass, and Galactic dust extinction laws. |
| [`ASTRO_TIME`](sig/ASTRO_TIME.md) | High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT, UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges. |
| [`ASTRO_VO`](sig/ASTRO_VO.md) | IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer (`TABLEDATA`, `BINARY`, `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel region codecs &amp; point-in-region tests, and spherical KD-tree / HEALPix catalog cone-search and cross-matching. |
| [`FITS`](sig/FITS.md) | Pure-SML FITS 4.0 container reader, validator, writer, tile-compression engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz` wrapper, `CHECKSUM`/`DATASUM` verifier, and lossless surgical HDU editor. |
| [`FITS_ARRAY`](sig/FITS_ARRAY.md) | Unboxed `Word8Vector`\-backed strided N-dimensional FITS array container (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, unsigned conventions, O(1) slicing, scoped mutable buffer, robust image statistics, and zero-copy raw byte descriptor for future `lib/tensor` handoff). |
| [`FITS_STREAM`](sig/FITS_STREAM.md) | Constant-memory \$O(1)\$ streaming FITS 4.0 reader and writer over `ByteSource.source` and `ByteSink.sink`, supporting huge multi-GB images, tile-compressed `ZIMAGE` streams, and multi-million-row `BINTABLE` catalogs within a fixed heap budget. |
| [`FITS_TABLE`](sig/FITS_TABLE.md) | Typed columnar FITS `TABLE` (ASCII) and `BINTABLE` (binary, including `P`/`Q` 32-bit/64-bit variable-length heap arrays and `TDIMn` multidimensional cells) container with `TSCALn`/`TZEROn`/`TNULLn` metadata and `Pretty` formatting. |
| [`HEALPIX`](sig/HEALPIX.md) | Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and `NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML Spherical Harmonic Transforms (`map2alm`, `alm2map`, `anafast`, `smoothMap`, `synfast`). |
| [`WCS`](sig/WCS.md) | Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &amp; Greisen spherical projections, Paper III spectral axes, Paper IV time axes, Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and tie-point tangent-plane WCS fitting. |

---

<sub>Generated by runedoc; do not edit.</sub>
