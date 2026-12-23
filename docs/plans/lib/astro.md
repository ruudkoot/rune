# Roadmap: Pure Standard ML Astronomy, Astrophysics, FITS 4.0, WCS, Ephemeris, HEALPix, Photometry & Blind Plate-Solving Stack (`lib/astro`, `lib/astro/plot`, `lib/astro/relation`)

**Status:** Planned (`M0`–`M19`, 2026-12-21; promoted from `CAP-A079` of `docs/plans/lib/missing1.md` after a 12-branch `/grill-me` design review confirming `D1`–`D12`).

Building strictly additively on Rune's sealed pure-SML libraries (`lib/binary`,
`lib/collections`, `lib/unicode`, `lib/io`, `lib/compress`, `lib/checksum`,
`lib/pretty`, `lib/json`, `lib/xml`, `lib/calendar`, `lib/math`, `lib/random`,
plus `lib/color`, `lib/geom2d`, `lib/image`, `lib/font`, `lib/draw`, `lib/viz`,
`lib/plot`, and `lib/relation` in the sibling bridges) — while keeping every
existing Rune library (`lib/calendar/`, `lib/math/`, `lib/image/`, `lib/plot/`,
`lib/relation/`, `lib/basis/`, `lib/compiler/`), all compiler build plans
(`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** —
this roadmap specifies **three strictly acyclic, 100% pure-SML '97, zero-FFI
(`no _prim`), Rune-only libraries** under a new 17th canonical
`Area: Science and engineering`:

1. **`lib/astro` (Zero-Graphics, Zero-Database Core — 18 Sealed Demand-Loaded Modules):**
   - **Errors, Limits & IAU Constants (`AstroError`, `AstroConst`):** Structured
     diagnostic error codes, unified pre-allocation DoS `limits`, IAU 2012/2015
     nominal & CODATA constants, opaque `angle` with strict/flexible sexagesimal
     HMS/DMS parsers & IAU J2000 designations, and SOFA-compatible double-precision
     `vec3` / `pv3` / `mat3` primitives.
   - **High-Precision Astronomical Time (`AstroTime`):** SOFA/ERFA two-part
     Julian Date `(jd1, jd2)` across all 8 IAU time scales (`UTC`, `TAI`, `TT`,
     `UT1`, `TCG`, `TCB`, `TDB` via Fairhead & Bretagnon 1990 / SOFA `iauDtdb`
     with topocentric observer terms, `GPS`), Earth Rotation Angle (`ERA`),
     `GMST`/`GAST`/`LMST`/`LAST`, IERS Earth Orientation Parameter parsers
     (`finals2000A.all`, `eopc04`) with Espenak–Meeus historical $\Delta T$
     fallback, and lossless bidirectional bridges to `lib/calendar`
     (`DateTime.instant`, `DateTime.leap_table`, `CivilDate.t`).
   - **IAU 2006/2000A Astrometry & Reference Frames (`AstroFrame`):** Complete
     1,365-term IAU 2000A luni-solar + planetary nutation (sub-microarcsecond
     ERFA parity) plus fast 77-term IAU 2000B mode, Capitaine–Wallace P03
     precession, CIO/TIO locators (`s`, `s'`), WGS84/GRS80 `EarthLocation`, full
     reference-frame graph (`ICRS`, `GCRS`, `CIRS`, `TIRS`, `ITRS`, `HADec`,
     `AltAz`, `Galactic`, `Supergalactic`, Mean/True Geocentric/Heliocentric/
     Barycentric `Ecliptic`, `FK5`, `FK4` with E-terms), 6D space-motion
     propagation (`iauPmsafe`), annual/diurnal aberration, solar gravitational
     light deflection, SOFA `iauRefco` atmospheric refraction, and Vincenty
     spherical separation / position angle / offset.
   - **Multi-Backend Ephemeris & Orbital Mechanics (`AstroEphem`, `AstroOrbit`):**
     Fast built-in ERFA `iauEpv00` Earth state, **full untruncated IMCCE VSOP87**
     (Mercury–Neptune) + **full untruncated ELP2000-82B** (Moon) + Pluto in
     demand-loaded SHA-256-verified packed binary tables, $O(1)$-memory
     `ByteSource`-backed pure-SML readers for **JPL NAIF SPICE DAF/SPK**
     (Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21 + multi-kernel center-chaining +
     `PCK`/`LSK` text kernels) and **JPL DE binary** (`DE405`–`DE440`),
     observational phenomena (rise/set/transit, twilights, lunar phases, solar &
     lunar eclipses), universal-variable Kepler/Equinoctial propagation,
     Gooding/Izzo Lambert solver, MPC asteroid/comet parsers, NORAD TLE & CCSDS
     OMM (XML/JSON) codecs, and complete **Vallado (2006) SGP4/SDP4** Earth
     satellite propagation.
   - **FITS 4.0 Containers, N-D Arrays, Tables, Tile Compression & Streaming (`FitsArray`, `FitsTable`, `Fits`, `FitsStream`):**
     Self-contained unboxed `Word8Vector`-backed strided N-dimensional
     `FitsArray.t` (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`,
     $O(1)$ slicing, scoped mutable `Buffer`, clean zero-copy raw-bytes handoff
     for future `lib/tensor`); typed columnar `FitsTable` (`TABLE` & `BINTABLE`
     with all 11 FITS types, `TDIMn`, and 32/64-bit `P`/`Q` VLA heaps); full
     FITS 4.0 headers (`CONTINUE`, `HIERARCH`, `CHECKSUM`/`DATASUM`), **all 5
     tile-compression codecs** (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`,
     `HCOMPRESS_1`) + quantization dithering, transparent `.fits.gz`, lossless
     surgical header updating, and $O(1)$-memory `FitsStream` reader/writer.
   - **WCS Papers I–IV, HEALPix + SHT & IVOA MOC 2.0 (`Wcs`, `Healpix`, `AstroMoc`):**
     All 27 Calabretta & Greisen Paper II spherical projections, Paper III
     spectral axes (`-LOG`/`-GRI`/`-TAB`), Paper IV time axes, `SIP`/`TPV`/`-TAB`
     distortions, alternating `WCSa`, tie-point `fitTanSip`; exact 64-bit
     Gorski et al. (2005) `RING`/`NESTED` HEALPix to `Nside = 2^29`, queries,
     interpolation, `udGrade`, FITS HEALPix I/O, pure-SML **Spherical Harmonic
     Transforms** (`map2alm`, `alm2map`, `anafast` $C_\ell$, `smoothMap`,
     `synfast`); and complete IVOA MOC 2.0 (`SMOC`, `TMOC`, `STMOC`) set algebra
     and ASCII/JSON/FITS codecs.
   - **Astrophysics, Virtual Observatory, Photometry & Blind Plate Solving (`AstroCosmo`, `AstroSpec`, `AstroVo`, `AstroPhot`, `AstroSolve`):**
     FLRW Cosmology (`FlatLambdaCDM`/`LambdaCDM`/`wCDM`/`w0waCDM`, `planck18`/
     `wmap9`, Gauss–Kronrod distances/volumes/times, `zAtValue`); AB/ST/Vega/Jy/
     Lupton magnitudes, Planck blackbody, Morton/Ciddor air-vacuum, Doppler,
     cm/s barycentric/heliocentric RV & BJD corrections, airmass, CCM89/OD94/
     F99/Calzetti00 dust extinction; IVOA VOTable 1.4/1.5 (`TABLEDATA`/`BINARY`/
     `BINARY2` over `lib/xml`), DS9/CRTF regions, spherical KD-tree cone search
     & cross-matching; SEP/SExtractor bicubic mesh background, `daoStarFind` +
     multi-threshold saddle-deblended segmentation, exact analytical circular/
     elliptical aperture photometry, Gaussian/Moffat/empirical `ePSF` crowded-
     field fitting; and Lang et al. (2010) 4-star quad-hash index builder +
     Groth (1986) 3-star triangle matcher + native read-only upstream
     `astrometry.net` (`index-41xx`/`index-52xx` `libkd`) loader + Bayesian
     log-odds `TAN`/`SIP` blind plate solving.
2. **`lib/astro/plot` (Visualization & Image Bridge — 2 Sealed Demand-Loaded Modules):**
   - `AstroImage` (IRAF `ZScale`/percentile intervals, Linear/Sqrt/Log/Asinh/
     HistEq stretches, `ColorPalette` colormaps, Lupton et al. 2004 RGB
     3-band color composites to `Image.t`).
   - `AstroPlot` (WCS finder-chart `VizFigure.panel` with curved celestial
     graticules, HMS/DMS ticks, N/E compass, apertures & regions; all-sky
     Mollweide/Aitoff/Hammer/Orthographic/Gnomonic HEALPix & MOC panels; HR
     diagrams, SEDs, light curves, $C_\ell$/$D_\ell$ power spectra, and night
     visibility plots).
3. **`lib/astro/relation` (Relational DataFrame Bridge — 1 Sealed Demand-Loaded Module):**
   - `AstroRel` (bidirectional `FitsTable.t` / `AstroVo.votable_table` /
     `AstroPhot.source` <-> `Rel.t` columnar DataFrames + spherical `skyJoin`).

Written on 2026-12-21 on the `astro_library_roadmap` branch. All twelve
architectural decisions (`D1`–`D12`) were resolved through a `/grill-me` design
review, and **all 21 verbatim SML '97 signatures (`481` `val` specifications,
100% ASCII) below were verified live against `RUNE_LINT=2 rune --library astro
--library astro/plot --library astro/relation --basis-check` (`OK`, `864` files)
and `RUNE_LINT=2 rune --typecheck-only` (`0` errors, `0` warnings) in an
isolated scratch harness with zero modifications to `lib/`.**

What it rests on:

- **The codebase.** Existing sealed foundations across
  [date_time_sig.sml](../../../lib/calendar/date_time_sig.sml),
  [cal_astro.sml](../../../lib/calendar/cal_astro.sml),
  [linalg_sig.sml](../../../lib/math/linalg_sig.sml),
  [special_sig.sml](../../../lib/math/special_sig.sml),
  [complex_sig.sml](../../../lib/math/complex_sig.sml),
  [byte_source_sig.sml](../../../lib/io/byte_source_sig.sml),
  [byte_sink_sig.sml](../../../lib/io/byte_sink_sig.sml),
  [lib/compress/library.build](../../../lib/compress/library.build),
  [xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [json_sig.sml](../../../lib/json/json_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml),
  [draw_sig.sml](../../../lib/draw/draw_sig.sml),
  [viz_figure_sig.sml](../../../lib/viz/viz_figure_sig.sml),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml),
  [plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml),
  [rel_sig.sml](../../../lib/relation/rel_sig.sml),
  [rel_col_sig.sml](../../../lib/relation/rel_col_sig.sml), and repository
  wiring in [buildchecks.sml](../../../tests/runner/buildchecks.sml),
  [external-main.sml](../../../tests/runner/external-main.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [Makefile](../../../Makefile), and [AGENTS.md](../../../AGENTS.md).
- **The specifications & standards.** FITS Standard Version 4.0 (IAU FWG, 2016),
  FITS WCS Papers I–IV (Greisen & Calabretta 2002; Calabretta & Greisen 2002;
  Greisen et al. 2006; Rots et al. 2015), Shupe et al. (2005) SIP convention,
  TPV convention, IAU 2000/2006 Resolutions (SOFA / ERFA), Gorski et al. (2005)
  HEALPix, IVOA MOC 2.0 (2022), IVOA VOTable 1.4/1.5 (2019/2024), NAIF SPICE
  DAF/SPK/PCK/LSK Specifications, CCSDS 502.0-B-3 OMM, NORAD/Vallado (2006)
  SGP4/SDP4, DS9 & CASA CRTF Region Specifications.
- **The literature & reference oracles.** Bretagnon & Francou (1988, VSOP87,
  CDS `VI/81`), Chapront-Touze & Chapront (1983/1988, ELP2000-82B, CDS `VI/79`),
  Fairhead & Bretagnon (1990), Capitaine et al. (2003, P03), Espenak & Meeus
  (2006), Meeus (1998), Hogg (1999), Cardelli, Clayton & Mathis (1989),
  O'Donnell (1994), Fitzpatrick (1999), Calzetti et al. (2000), Morton (2000),
  Ciddor (1996), Lupton et al. (1999/2004), Stetson (1987, DAOPHOT), Bertin &
  Arnouts (1996, SExtractor / SEP), Lang et al. (2010, `astrometry.net`), Groth
  (1986), and external conformance oracles (`Astropy`, `pyerfa`/`liberfa`,
  `libcfitsio`, `WCSLIB`, `healpy`/`libhealpix`, `CALCEPH`/`jplephem`,
  `python-sgp4`, `photutils`/`sep`, `MOCPy`, `astrometry.net`).

---

## Status & Milestone DAG (`M0`–`M19`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap `docs/plans/lib/astro.md` and register the 17th canonical `Area: Science and engineering` in `tests/runner/buildchecks.sml` and `Makefile` | Owner approval | Planned |
| **M1** | **Foundation (`AstroError`, `AstroConst`):** Error codes, DoS `limits`, IAU 2012/2015 & CODATA constants, opaque `angle`, strict/flexible HMS/DMS codecs, IAU J2000 designations, SOFA `vec3`/`pv3`/`mat3` | M0 | Planned |
| **M2** | **Astronomical Time (`AstroTime`):** Two-part JD `(jd1, jd2)`, all 8 IAU scales (`UTC`/`TAI`/`TT`/`UT1`/`TCG`/`TCB`/`TDB`/`GPS`), Fairhead–Bretagnon/SOFA `dtdb`, `ERA`/`GMST`/`GAST`/`LMST`/`LAST`, IERS `finals2000A`/`eopc04` parsers + Espenak–Meeus $\Delta T$ fallback, lossless `lib/calendar` `DateTime` bridges | M1 | Planned |
| **M3** | **Astrometry & Reference Frames (`AstroFrame`):** Demand-loaded IAU 2000A 1,365-term + IAU 2000B 77-term nutation, P03 precession, `C2I`/`C2T`, WGS84/GRS80 `EarthLocation`, complete CIO + Galactic/Supergalactic/Ecliptic/FK5/FK4 frame graph, 6D space motion (`iauPmsafe`), annual/diurnal aberration, solar deflection, SOFA `iauRefco` refraction, Vincenty separation/PA/offset | M2 | Planned |
| **M4** | **Ephemeris Part 1 — Analytical & Data Provenance (`AstroEphem` core):** ERFA `iauEpv00`, SHA-256-verified generator packing official IMCCE/CDS `VI/81` full untruncated VSOP87 & `VI/79` full untruncated ELP2000-82B into demand-loaded binary tables (`astro_vsop87_data.sml`, `astro_elp2000_data.sml`), Meeus Pluto, physical ephemerides, rise/set/transit/twilight/moon phases/eclipses | M3 | Planned |
| **M5** | **Ephemeris Part 2 — Binary Kernels (`AstroEphem` kernels):** $O(1)$-memory `ByteSource` pure-SML readers for big/little-endian JPL NAIF SPICE `DAF/SPK` (Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21 + multi-kernel center-chaining), `PCK`/`LSK` text kernel parser, and binary JPL DE (`DE405`–`DE440`) Chebyshev reader | M4 | Planned |
| **M6** | **Orbital Mechanics & Satellites (`AstroOrbit`):** Keplerian/Equinoctial/Cartesian universal-variable propagation, Gooding/Izzo Lambert solver, MPC asteroid/comet parsers, NORAD TLE & CCSDS OMM (XML/JSON) codecs, complete Vallado SGP4/SDP4 propagator, TEME -> ITRS/AltAz pass prediction | M3 | Planned |
| **M7** | **FITS Arrays & Tables (`FitsArray`, `FitsTable`):** Unboxed `Word8Vector` strided N-D `FitsArray.t` (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, $O(1)$ slicing/plane extraction, scoped `Buffer`, sigma-clipped stats); typed columnar `FitsTable` (`L/X/B/I/J/K/A/E/D/C/M`, `TDIMn`, `P`/`Q` 32/64-bit VLA heaps, `Pretty` formatting) | M1 | Planned |
| **M8** | **FITS 4.0 Container, Tile Compression & Streaming (`Fits`, `FitsStream`):** 80-byte card headers (`CONTINUE`, `HIERARCH`), Primary/IMAGE/TABLE/BINTABLE, `CHECKSUM`/`DATASUM`, all 5 tile-compression codecs (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`) + quantization dithering, `.fits.gz`, $O(1)$ `inspectSource`, lossless surgical `updateHeaders`, constant-memory `FitsStream` reader & writer | M7 | Planned |
| **M9** | **FITS WCS Papers I–IV (`Wcs`):** All 27 Calabretta–Greisen Paper II spherical projections, Paper III spectral axes (`-LOG`/`-GRI`/`-TAB`), Paper IV time axes, `SIP`/`TPV`/`-TAB` spatial distortions, alternating `WCSa`, `calcFootprint`, tie-point `fitTanSip` | M3, M8 | Planned |
| **M10** | **HEALPix + SHT & IVOA MOC 2.0 (`Healpix`, `AstroMoc`):** Exact 64-bit Gorski et al. `RING`/`NESTED` to `Nside = 2^29`, `neighbors`/`boundaries`/`interpolate`/`queryDisc`/`queryPolygon`/`queryStrip`/`udGrade`, FITS HEALPix `BINTABLE` I/O, internal pure-SML 1D real FFT + spherical harmonic transforms (`map2alm`/`alm2map`/`anafast`/`smoothMap`/`synfast`), and IVOA MOC 2.0 `SMOC`/`TMOC`/`STMOC` set algebra + ASCII/JSON/FITS codecs | M2, M8 | Planned |
| **M11** | **Cosmology & Spectroscopy/Photometry (`AstroCosmo`, `AstroSpec`):** FLRW `FlatLambdaCDM`/`LambdaCDM`/`wCDM`/`w0waCDM` + radiation/neutrinos + `planck18`/`wmap9` presets + Gauss–Kronrod distances/volumes/times + `zAtValue`; AB/ST/Vega/Jy/Lupton magnitudes, Planck blackbody, Morton/Ciddor air-vac, Doppler, cm/s barycentric/heliocentric RV & BJD corrections, airmass, CCM89/OD94/F99/Calzetti00 dust extinction | M4 | Planned |
| **M12** | **Virtual Observatory & Spatial Indexing (`AstroVo`):** IVOA VOTable 1.4/1.5 XML (`TABLEDATA`/`BINARY`/`BINARY2` over `lib/xml`), DS9 & CRTF sky/pixel regions + inclusion tests, spherical 3D KD-tree `buildSkyIndex`/`coneSearch`/`nearestK`/`crossMatch` | M8, M9 | Planned |
| **M13** | **2D Source Detection & Photometry (`AstroPhot`):** SEP/SExtractor bicubic sigma-clipped mesh background & RMS maps, `daoStarFind` matched Gaussian detector, multi-threshold saddle-deblended segmentation with Kron/shape moments, exact analytical circular/elliptical aperture photometry + sky annuli, Levenberg–Marquardt Gaussian/Moffat PSF & oversampled empirical `ePSF` crowded-field group fitting | M7 | Planned |
| **M14** | **Blind Plate Solving (`AstroSolve`):** Lang et al. (2010) HEALPix 4-star quad-hash index builder & Rune FITS-BINTABLE codec, native read-only upstream `astrometry.net` (`index-41xx`/`index-52xx` `libkd`) loader, Groth (1986) 3-star triangle matcher, Bayesian log-odds verification, RANSAC + iterative `TAN`/`SIP` WCS solver | M9, M10, M12, M13 | Planned |
| **M15** | **Visualization & Relational Bridges (`lib/astro/plot`, `lib/astro/relation`):** `AstroImage` (ZScale/percentile/Asinh/Log/Sqrt/HistEq stretches & Lupton RGB composites to `Image.t`), `AstroPlot` (WCS finder charts, all-sky Mollweide/Aitoff/Hammer/Ortho/Gnomonic HEALPix/MOC panels, HR/SED/lightcurve/$C_\ell$/visibility plots), and `AstroRel` (bidirectional `FitsTable`/`VOTable`/`AstroPhot` <-> `Rel.t` + spherical `skyJoin`) | M10, M12, M13, M14 | Planned |
| **M16** | **Unit, QuickCheck, Benchmark & 16 MiB Fixed-Heap Bomb Proof:** `tests/lib/astro/*`, `tests/lib/astro/plot/*`, `tests/lib/astro/relation/*`, `-O2 --count` benchmarks, and `tests/runner/astro-bomb-bound.sml` (`lib/astro/@bomb-bound`: 10+ adversarial FITS/SPK/VOTable/MOC bombs rejected + >1M streamed pixels/rows in 16 MiB heap) | M5, M6, M11, M15 | Planned |
| **M17** | **3-Tier External Conformance Runner (`bin/rune-external astroconf`):** Tier 1 offline KATs (SOFA/ERFA, WCS Papers II–III, Vallado SGP4, IMCCE VSOP87/ELP2000, FITS/HEALPix/MOC/Cosmo/Phot/Solve), Tier 2 live differential oracles (`astropy`, `pyerfa`, `cfitsio`, `wcslib`, `healpy`, `sgp4`, `photutils`, `jplephem`/`calceph`; enforced under `--require-oracles`), Tier 3 corpus hooks (`--fits-corpus`, `--spk-file`, `--astrometry-index`) | M16 | Planned |
| **M18** | **6 Standalone Examples (`examples/astro/`, `RuneOnly`):** Full end-to-end observatory pipelines exercising FITS/WCS/Ephemeris/SGP4/HEALPix/MOC/Cosmo/Phot/Solve/Plot/Relation | M15 | Planned |
| **M19** | **Repo Wiring, `runedoc` & Final Verification Sign-Off:** `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `docs/lib/{astro,astro-plot,astro-relation,README.md}`, `make docs && make check-docs`, full `bin/rune-test` across all touched components, and `bin/rune-external astroconf` | M17, M18 | Planned |

```mermaid
flowchart TD
  M0["M0: Roadmap & Area"] --> M1["M1: AstroError + AstroConst"]
  M1 --> M2["M2: AstroTime"]
  M1 --> M7["M7: FitsArray + FitsTable"]
  M2 --> M3["M3: AstroFrame (IAU 2006/2000A)"]
  M3 --> M4["M4: AstroEphem (VSOP87 + ELP2000)"]
  M4 --> M5["M5: AstroEphem (SPK/DAF + JPL DE)"]
  M3 --> M6["M6: AstroOrbit (Kepler + SGP4)"]
  M4 --> M11["M11: AstroCosmo + AstroSpec"]
  M7 --> M8["M8: Fits 4.0 + Tile + FitsStream"]
  M7 --> M13["M13: AstroPhot (SEP/DAO/ePSF)"]
  M3 --> M9["M9: Wcs (Papers I-IV + SIP/TPV)"]
  M8 --> M9
  M2 --> M10["M10: Healpix + SHT + AstroMoc"]
  M8 --> M10
  M8 --> M12["M12: AstroVo (VOTable/DS9/KDTree)"]
  M9 --> M12
  M9 --> M14["M14: AstroSolve (Quad + astrometry.net)"]
  M10 --> M14
  M12 --> M14
  M13 --> M14
  M10 --> M15["M15: lib/astro/plot + lib/astro/relation"]
  M12 --> M15
  M13 --> M15
  M14 --> M15
  M5 --> M16["M16: Tests, QuickCheck, Bench & 16 MiB Bomb"]
  M6 --> M16
  M11 --> M16
  M15 --> M16
  M16 --> M17["M17: bin/rune-external astroconf"]
  M15 --> M18["M18: 6 Standalone Examples"]
  M17 --> M19["M19: Repo Wiring, runedoc & Final Gate"]
  M18 --> M19
```

Parallelism in the DAG:

- After `M1` lands, the **astrometric/ephemeris track (`M2 -> M3 -> M4 -> M5` + `M6` + `M11`)** and the **FITS/imaging track (`M7 -> M8` + `M13`)** have zero mutual dependencies and proceed fully in parallel.
- Once `M3` and `M8` complete, **`M9` (`Wcs`)** and **`M10` (`Healpix` + `AstroMoc`)** run concurrently.
- Once `M15` lands, **`M16 -> M17` (tests/bomb-bound/astroconf)** and **`M18` (examples)** run in parallel prior to `M19` wiring.

---

## Architectural Decisions (`D1`–`D12`)

```mermaid
flowchart BT
  subgraph ExistingZeroGfx["Existing Core / Format / Math Libraries (Untouched)"]
    bin["binary, collections, unicode, io, compress, checksum, pretty, json, xml, random"]
    cal["calendar (DateTime, CivilDate)"]
    math["math (Complex, Special, LinAlg, Optimize, Spline, Stats)"]
  end

  subgraph ExistingVizRel["Existing Graphics & Data Libraries (Untouched)"]
    gfx["color, geom2d, image, font, draw, viz, plot"]
    rel["relation (Rel, RelCol)"]
  end

  astro["lib/astro (NEW, pure SML, zero graphics, zero DB, 18 modules)"]
  aplot["lib/astro/plot (NEW, AstroImage + AstroPlot)"]
  arel["lib/astro/relation (NEW, AstroRel)"]

  astro --> bin
  astro --> cal
  astro --> math
  aplot --> astro
  aplot --> gfx
  arel --> astro
  arel --> rel
  arel --> cal
```

### `D1` — 100% Pure SML Architecture (Zero C FFI, Zero `_prim`)

Although `missing1.md` initially sketched `CAP-A079` as a hybrid wrapper over
`libcfitsio`/`liberfa`/`libwcstools`, every data-format and scientific library
in Rune (`lib/calendar`, `lib/math`, `lib/realinf`, `lib/tiff`, `lib/jpeg`,
`lib/png`, `lib/wav`, `lib/flac`, `lib/binfmt`, `lib/sqlite`, `lib/relation`,
`lib/cube`, `lib/finance`) is 100% Pure SML with zero C runtime dependencies.
`lib/astro` follows the exact same discipline: all algorithms (FITS 4.0 + tile
compression, WCS Papers I–IV, IAU 2006/2000A astrometry, full VSOP87 &
ELP2000-82B, NAIF SPK/DAF & JPL DE readers, Vallado SGP4/SDP4, HEALPix + SHT +
MOC, cosmology, photometry, and blind plate solving) are implemented natively in
Standard ML '97, while C/Python libraries (`astropy`, `pyerfa`, `cfitsio`,
`wcslib`, `healpy`, `sgp4`, `photutils`, `jplephem`, `calceph`) serve strictly
as **external differential conformance oracles** under
`bin/rune-external astroconf`.

### `D2` — Maximum Observatory Suite Scope

Rather than a minimal container-only library, `lib/astro` delivers a complete
end-to-end observatory software stack:
1. Astronomical time scales & IERS EOP (`AstroTime`).
2. Microarcsecond astrometry & reference frames (`AstroFrame`).
3. Analytical + binary Solar System ephemerides & observational phenomena (`AstroEphem`).
4. Celestial mechanics, MPC, TLE/OMM & SGP4/SDP4 satellite propagation (`AstroOrbit`).
5. FITS 4.0 N-D arrays, tables, tile compression, surgical edits & $O(1)$ streaming (`FitsArray`, `FitsTable`, `Fits`, `FitsStream`).
6. FITS WCS Papers I–IV + `SIP`/`TPV`/`-TAB` distortions (`Wcs`).
7. Exact 64-bit HEALPix pixelization, spherical harmonic transforms & IVOA MOC 2.0 (`Healpix`, `AstroMoc`).
8. FLRW cosmology, photometry/blackbody, barycentric RV & dust extinction (`AstroCosmo`, `AstroSpec`).
9. IVOA VOTable 1.4/1.5, DS9/CRTF regions & spherical KD-tree cross-matching (`AstroVo`).
10. 2D SEP/SExtractor background modeling, `DAOStarFinder` + deblended segmentation, exact analytical aperture photometry & Gaussian/Moffat/empirical `ePSF` fitting (`AstroPhot`).
11. Blind geometric-asterism plate solving with native quad-index builder + upstream `astrometry.net` FITS index reader (`AstroSolve`).

### `D3` — SOFA Two-Part Julian Dates & Untouched `lib/calendar` Bridge

A single IEEE-754 `real` holding `JD ~ 2.46e6` has only ~20 microseconds of
ULP resolution, which destroys pulsar timing, VLBI, and sub-millisecond
barycentric radial velocity calculations. `AstroTime.t` therefore stores a
canonical SOFA/ERFA two-part Julian Date `(jd1, jd2)` (typically integer or
half-integer `jd1` plus fractional day `jd2 in [-0.5, 0.5]`) tagged with one of
all 8 IAU scales (`UTC`, `TAI`, `TT`, `UT1`, `TCG`, `TCB`, `TDB`, `GPS`),
delivering ~20 picosecond resolution across millennia. `TT <-> TDB` uses the
Fairhead & Bretagnon (1990) / SOFA `iauDtdb` relativistic series with optional
topocentric observer coordinates. `lib/calendar` stays completely untouched;
`AstroTime` reuses `DateTime.leap_table` (`defaultIersLeapTable`,
`parseLeapSecondsList`) directly and provides lossless bidirectional conversions
with `DateTime.instant` and `CivilDate.t`.

### `D4` — Full IAU 2006/2000A (1,365 Terms) + Fast IAU 2000B (77 Terms) Astrometry

`AstroFrame` implements the full **IAU 2006/2000A** CIO-based precession-
nutation chain (Capitaine–Wallace P03 precession + all 678 luni-solar and 687
planetary nutation terms matching SOFA/ERFA `iauNut00a` / `iauPnm06a` /
`iauC2i06a` / `iauAtco13` to sub-microarcsecond precision), while offering
`Iau2006_2000B` (77 terms, ~1 mas over 1995–2050) for high-throughput batch
workloads. The full reference-frame graph covers `ICRS`, `GCRS`, `CIRS`, `TIRS`,
`ITRS`, `HADec`, `AltAz`, `Galactic`, `Supergalactic`, Mean/True Geocentric/
Heliocentric/Barycentric `Ecliptic`, `FK5`, and legacy `FK4` (including E-terms
of aberration), with 6D space motion (`iauPmsafe`), annual/diurnal aberration,
solar gravitational light deflection, and SOFA `iauRefco` atmospheric refraction.

### `D5` — Full Untruncated VSOP87 + ELP2000-82B + $O(1)$ SPICE SPK/DAF & JPL DE + SGP4

`AstroEphem` provides four composable `provider` backends:
- `BuiltInEpv00`: fast ERFA `iauEpv00` (~500 terms) for Earth heliocentric/
  barycentric position and velocity (~10 m / 0.005 mas) powering `AstroFrame`
  aberration, light deflection, and `AstroSpec` barycentric RV corrections with
  minimal per-call cost.
- `BuiltInFull`: **full untruncated IMCCE VSOP87** (Mercury–Neptune, CDS `VI/81`)
  + **full untruncated ELP2000-82B** (Moon, CDS `VI/79`) + Meeus Pluto, backed
  by demand-loaded compact packed binary tables (see *Data-Table Provenance*
  below) so non-ephemeris users pay zero compile-time or heap cost.
- `SpkStack`: pure-SML $O(1)$-memory `ByteSource`-backed reader for big- and
  little-endian **JPL NAIF SPICE DAF/SPK** files supporting SPK Types 1, 2, 3,
  5, 8, 9, 12, 13, 20, and 21, multi-kernel segment priority & automatic
  center-chaining across arbitrary NAIF body IDs, plus text `PCK`/`LSK` kernel
  parsers.
- `JplDe`: pure-SML $O(1)$-memory `ByteSource`-backed reader for classic binary
  **JPL DE405/DE421/DE430/DE440** Chebyshev ephemeris files.

`AstroOrbit` complements this with universal-variable Keplerian/Equinoctial/
Cartesian conversion across elliptic/parabolic/hyperbolic orbits, Gooding/Izzo
Lambert transfer solver, MPC asteroid/comet parsers, NORAD TLE & CCSDS OMM
(XML/JSON) codecs, and complete **Vallado (2006) SGP4/SDP4** propagation.

### `D6` — Self-Contained Unboxed `FitsArray.t` (Zero `lib/tensor` Blocker) & Full FITS 4.0

Because `lib/tensor` (`CAP-A048`) does not yet exist in Rune, `lib/astro` does
not block on it. Mirroring `Image.t` (`lib/image`) and `Audio.t` (`lib/audio`),
`FitsArray.t` stores N-dimensional pixel/voxel payloads unboxed in a contiguous
native-endian `Word8Vector.vector` with explicit FITS-order `shape`, byte
`stridesBytes`, byte `offsetBytes`, `BITPIX` (`U8`/`I16`/`I32`/`I64`/`F32`/
`F64`), `BZERO`/`BSCALE`/`BLANK`, $O(1)$ zero-copy N-D slicing / 2D plane
extraction, scoped mutable `Buffer`, and `rawDescriptor` providing an exact
zero-copy handoff once `lib/tensor` lands.

`Fits` + `FitsTable` + `FitsStream` implement full FITS 4.0: `Primary`, `IMAGE`,
`TABLE`, `BINTABLE` (all 11 types `L/X/B/I/J/K/A/E/D/C/M`, `TDIMn`, 32/64-bit
`P`/`Q` VLA heaps), `CONTINUE` long strings, ESO `HIERARCH`, `CHECKSUM`/
`DATASUM`, **all 5 tile-compression algorithms** (`RICE_1`, `GZIP_1`, `GZIP_2`,
`PLIO_1`, `HCOMPRESS_1`) + quantization dithering over `lib/compress`,
transparent `.fits.gz`, lossless surgical `updateHeaders` copying untouched HDU
payloads verbatim, and $O(1)$-memory `FitsStream` streaming.

### `D7` — Full WCS Papers I–IV, 64-Bit HEALPix + Pure-SML SHT & IVOA MOC 2.0

- **`Wcs`** implements all 27 Calabretta & Greisen Paper II spherical
  projections, Paper III spectral axes (`-LOG`, `-GRI`, `-TAB`), Paper IV time
  axes, Spitzer `SIP`, `TPV`, and `-TAB`/`CPDIS`/`CQDIS`/`D2IM` lookup
  distortions, alternating `WCSa` (`A`..`Z`), footprint polygons, and tie-point
  `fitTanSip`.
- **`Healpix`** implements Gorski et al. (2005) `RING` and `NESTED` up to
  `order = 29` (`Nside = 2^29`, `Npix = 12 * 4^29 < 2^62`) in exact 64-bit
  integer Morton bit-interleaving (zero 31-bit or float precision issues),
  8-neighbor lookup, bilinear interpolation, disc/polygon/strip queries,
  `udGrade`, FITS HEALPix `BINTABLE` I/O, **plus** pure-SML **Spherical Harmonic
  Transforms** (`map2alm`, `alm2map`, `anafast` $C_\ell$, `smoothMap`, `synfast`)
  built over an internal pure-SML 1D real FFT (radix-2 Cooley–Tukey + Bluestein
  for arbitrary ring lengths; cleanly delegatable to future `lib/fft`).
- **`AstroMoc`** implements IVOA MOC 2.0 `SMOC` (order 0..29), `TMOC`
  (order 0..61), and `STMOC` using canonical disjoint half-open interval vectors
  with $O(n + m)$ set algebra and lossless ASCII, JSON, and FITS `NUNIQ` codecs.

### `D8` — Observatory Photometry (`AstroPhot`) & Dual-Format Blind Plate Solving (`AstroSolve`)

- **`AstroPhot`** combines SEP/SExtractor bicubic sigma-clipped mesh background
  and RMS modeling, `DAOStarFinder` Gaussian matched-filter detection,
  multi-threshold saddle-deblended segmentation with Kron/Petrosian/2nd-moment
  shape measurements, **exact analytical circular and elliptical polygon-pixel
  overlap aperture photometry** (plus subpixel and center modes + local sky
  annuli), and Levenberg–Marquardt Gaussian/Moffat PSF & oversampled empirical
  `ePSF` simultaneous crowded-field fitting via `lib/math` `Optimize`.
- **`AstroSolve`** implements Lang et al. (2010) 4-star geometric-hash quad
  indexing over HEALPix multi-scale sky tiles + Groth (1986) 3-star triangle
  fallback for sparse fields, Bayesian log-odds hypothesis verification, and
  iterative `TAN` + `SIP` WCS fitting. It supports **both**:
  1. Building and serializing portable Rune quad indexes (`buildIndex`,
     `writeIndex`, `readIndex`) as standard FITS `BINTABLE` files from any
     input catalog (shipping a tiny embedded bright-star test catalog so the
     repo stays free of multi-GB index blobs), **and**
  2. Native **read-only loading of upstream `astrometry.net` FITS index files**
     (`index-41xx.fits` / `index-52xx.fits`, decoding `libkd` `KDTREE_DATA`,
     `KDTREE_LR`, `KDTREE_SPLIT`, `KDTREE_BB`, `QUADS`, and `STARS` FITS
     extensions directly via `Fits`) so prebuilt Tycho-2 / Gaia index files work
     out of the box.

### `D9` — Strict 3-Library Acyclic Split (Zero-Graphics Core + Plot & Relation Bridges)

Mirroring `lib/svg` + `lib/svg/draw` and `lib/pdf` + `lib/pdf/draw`:
- **`lib/astro`** has **zero** graphics (`color`, `image`, `draw`, `font`,
  `plot`) and **zero** database (`sqlite`, `relation`) dependencies:
  `requires binary collections unicode io compress checksum pretty json xml calendar math random end`.
- **`lib/astro/plot`** (`AstroImage`, `AstroPlot`) owns FITS-to-`Image.t`
  stretches, Lupton RGB composites, WCS finder charts, all-sky HEALPix/MOC
  projections, and HR/SED/lightcurve/$C_\ell$/visibility plots.
- **`lib/astro/relation`** (`AstroRel`) owns bidirectional `FitsTable`/`VOTable`/
  `AstroPhot` <-> `Rel.t` DataFrame conversions and spherical `skyJoin`.
- All existing Rune libraries remain 100% untouched.

### `D10` — `RuneOnly` Policy, 16 MiB Fixed-Heap Bomb-Bound & 3-Tier `bin/rune-external astroconf`

Following Rune's post-2026-12-20 policy (`AGENTS.md`, `docs/plans/lib/audio.md`
D4, `docs/plans/lib/binfmt.md` D4):
- `lib/astro`, `lib/astro/plot`, `lib/astro/relation`, and `examples/astro/*`
  are marked `RuneOnly` (compiled and tested exclusively by `bin/rune` on
  `bin/runevm`; omitted from `tests/runner/libhosts.sml`, `make test-lib-hosts`,
  and `make check-cross`).
- `tests/runner/astro-bomb-bound.sml` (`lib/astro/@bomb-bound`) proves under a
  fixed `16 MiB` VM heap that 10+ adversarial FITS/SPK/VOTable/MOC bombs are
  rejected deterministically before bulk allocation, and that `FitsStream`
  streams `> 1,000,000` pixels and `> 250,000` `BINTABLE` rows in $O(1)$ live
  memory.
- `bin/rune-external astroconf` implements a 3-tier verification runner: Tier 1
  offline official KATs (`--no-oracle`), Tier 2 live differential parity against
  installed C/Python astronomy ecosystems (`--require-oracles`), and Tier 3
  real-world corpus hooks (`--fits-corpus DIR`, `--spk-file FILE`,
  `--astrometry-index DIR`).

### `D11` — New 17th Canonical Area `"Science and engineering"`

`tests/runner/buildchecks.sml` enforces a closed `canonicalAreas` list (16 areas
as of 2026-12-20). `M0` adds `"Science and engineering"` as the 17th canonical
area in `tests/runner/buildchecks.sml` and `Makefile`, placing `lib/astro`,
`lib/astro/plot`, and `lib/astro/relation` together and providing the clean
canonical home for future scientific libraries in `missing1.md` (`lib/gis`,
`lib/bio`, `lib/chem`, `lib/physics`, `lib/units`).

### `D12` — Comprehensive Specification Roadmap with Live-Verified Verbatim Signatures

`docs/plans/lib/astro.md` specifies all 21 public SML '97 signatures verbatim
(checked live with `RUNE_LINT=2 rune --basis-check` and `--typecheck-only`, plus
100% ASCII and `docs/doc-comments.md` usage-head audit), alongside data-table
provenance rules and external library API cross-reference tables (per
`docs/plans/math/math.md`).

---

## Data-Table Provenance & Demand-Loaded Compact Binary Packing

Because `D4` (full 1,365-term IAU 2000A nutation) and `D5` (full untruncated
VSOP87 + full untruncated ELP2000-82B) embed ~38,000–65,000 authentic
astronomical series coefficients, three strict engineering invariants govern
their generation and storage:

1. **Zero Hand-Fabricated Astronomical Tables:** Every coefficient table is
   generated deterministically from verbatim upstream reference archives verified
   by committed SHA-256 manifests (`tools/astro/checksums.sha256` and
   `tools/astro/gen_tables.sml` or `scripts/gen-astro-tables.py`):
   - **IAU 2000A Nutation (`astro_iau2000a_data.sml`):** Official IAU SOFA /
     ERFA `nut00a.c` (678 luni-solar + 687 planetary terms; ~1,365 rows).
   - **Full Untruncated VSOP87 (`astro_vsop87_data.sml`):** Official IMCCE /
     CDS VizieR catalogue **`VI/81`** (`VSOP87D` spherical heliocentric
     `L, B, R` for Mercury–Neptune, or `VSOP87E` barycentric rectangular
     `X, Y, Z` for Sun + Mercury–Neptune — using `VSOP87E` gives direct ICRF/
     ecliptic barycentric positions & velocities cleanly for all 8 planets +
     Sun, ~31,000 terms total).
   - **Full Untruncated ELP2000-82B (`astro_elp2000_data.sml`):** Official
     IMCCE / CDS VizieR catalogue **`VI/79`** (`ELP1`–`ELP36` main problem +
     Earth/planetary/tidal/relativistic perturbations, ~37,800 terms total).
   - **Embedded Bright-Star Test Catalog (`astro_bright_test_data.sml`, test-only):**
     ~1,500 brightest stars (`V < 5.0`) derived from Hipparcos/Yale Bright Star
     Catalogue `V/50` placed strictly under `tests/lib/astro/` and
     `examples/astro/` (never inflating `lib/astro` runtime size).
2. **Packed Byte-Vector Encoding (Fast Compile Time & Small Bytecode):**
   Writing 65,000 SML real-tuple literals directly as AST expressions bloats
   elaboration, Mid IR, and bytecode size. Instead, the generator packs each
   table into compact Base64/byte-escaped `Word8Vector.vector` (or raw binary
   IEEE-754 `F64` / delta-varint integer multipliers) inside private
   `annotate "demand"` modules (`astro_iau2000a_data.sml`,
   `astro_vsop87_data.sml`, `astro_elp2000_data.sml`), unpacked lazily once into
   unboxed arrays on first call.
3. **Zero Cost When Unused (`annotate "demand"`):** Because Rune's library
   index tracks per-file demand, any program importing `Fits`, `Wcs`, `Healpix`,
   `AstroCosmo`, `AstroPhot`, or `AstroTime` alone compiles and links **zero**
   VSOP87/ELP2000 data files.

---

## External Library Parity & API Cross-Reference

Per Rune's mathematical library documentation guideline (`docs/plans/math/math.md`),
every module and core operation in `lib/astro`, `lib/astro/plot`, and
`lib/astro/relation` maps explicitly to its established counterparts across the
C, Python, and observatory ecosystems:

| Rune Module | Key Rune Types & Operations | Astropy / Python | C / C++ / Observatory Counterparts |
|---|---|---|---|
| `AstroConst` | `auMeters`, `c`, `gmSun`, `angle`, `parseHms`/`formatDms`, `vec3`/`mat3` | `astropy.constants`, `astropy.coordinates.Angle` | IAU SOFA/ERFA `erfam.h`, `iauA2tf`/`iauA2af`, `iauS2c`/`iauRx` |
| `AstroTime` | `t` `(jd1, jd2)`, `scale` (8 IAU), `convert`, `dtdb`, `earthRotationAngle`, `gmst`/`gast`, `parseIersFinals2000A` | `astropy.time.Time`, `astropy.utils.iers.IERS_Auto` | ERFA `iauUtctai`, `iauTaitt`, `iauTttdb`, `iauDtdb`, `iauEra00`, `iauGst06a` |
| `AstroFrame` | `frame` (15 frames), `earth_location`, `nutation`, `c2iMatrix`/`c2tMatrix`, `propagateSpaceMotion`, `catalogToObserved`, `applyRefraction`, `separation` | `astropy.coordinates.SkyCoord`, `EarthLocation`, `ICRS`/`GCRS`/`CIRS`/`ITRS`/`AltAz`/`Galactic`/`FK5`/`FK4` | ERFA `iauNut00a`/`00b`, `iauPnm06a`, `iauC2i06a`, `iauC2t06a`, `iauPmsafe`, `iauAtco13`, `iauAtoc13`, `iauRefco`, `iauIcrs2g` |
| `AstroEphem` | `BuiltInEpv00`, `BuiltInFull` (VSOP87 + ELP2000-82B), `openSpk`/`openJplDe`, `parseTextKernel`, `stateRelative`, `findRiseSetTransit`, `findEclipses` | `astropy.coordinates.get_body`, `jplephem.spk.SPK`, `skyfield.api` | ERFA `iauEpv00`, NAIF CSPICE `furnsh_c`/`spkezr_c`/`dafopr_c`, `libcalceph`, IMCCE VSOP87/ELP2000 |
| `AstroOrbit` | `solveKeplerElliptic`/`Hyperbolic`, `keplerToState`, `propagateKepler`, `solveLambert`, `parseTle`/`parseOmmXml`, `initSgp4`/`propagateSgp4Time`, `predictPasses` | `poliastro`, `python-sgp4` (`Satrec`), `skyfield.sgp4lib` | Vallado `SGP4.cpp`, Orekit, CCSDS OMM 502.0-B-3 |
| `FitsArray` | `bitpix`, `scaling`, `fromBigEndianBytes`, `slice`, `extractPlane2d`, `computeStats`, `sigmaClipStats`, `Buffer` | `numpy.ndarray`, `astropy.stats.sigma_clipped_stats` | `libcfitsio` `fits_read_img` / `fits_write_img` |
| `FitsTable` | `col_type`, `repeat` (`Fixed`/`VarArray32`/`VarArray64`), `getReals`, `getStrings`, `parseTform` | `astropy.io.fits.FITS_rec`, `astropy.table.Table` | `libcfitsio` `fits_read_col` / `fits_read_descript` |
| `Fits` | `header`, `card`, `tile_compression` (5 codecs), `inspectSource`, `readFile`, `writeFile`, `updateHeaders`, `datasum`/`encodeChecksum` | `astropy.io.fits` (`open`, `HDUList`, `CompImageHDU`, `Header`, `verify_checksum`) | `libcfitsio` (`ffopen`, `ffimcp`, `ffpcks`, `ffvcks`), `fpack`/`funpack` |
| `FitsStream` | `openReader`, `streamImageRows`, `streamTableRows`, `openWriter`, `beginImage`, `beginBinTable` | `fitsio` row/slice iterators | `libcfitsio` streaming `fits_read_subset` / `fits_write_tblbytes` |
| `Wcs` | `projection` (all 27), `spectral_type`, `sip_distortion`, `tpv_distortion`, `fromFitsHeader`, `pixToWorld`/`worldToPix`, `pixToSky`/`skyToPix`, `fitTanSip` | `astropy.wcs.WCS`, `astropy.wcs.utils.fit_wcs_from_points` | `WCSLIB` (`wcspih`, `wcsp2s`, `wcss2p`, `celset`, `spcset`, `tabset`), `libwcstools` |
| `Healpix` | `ang2pix`/`pix2ang`/`vec2pix`, `nest2ring`/`ring2nest`, `neighbors`, `interpolate`, `queryDisc`/`queryPolygon`/`queryStrip`, `udGrade`, `readFitsMap`, `map2alm`/`alm2map`/`anafast`/`smoothMap`/`synfast` | `healpy`, `astropy-healpix` | `HEALPix C++` (`Healpix_Base2`, `alm_healpix_tools`, `anafast`, `synfast`) |
| `AstroMoc` | `smoc`, `tmoc`, `stmoc`, `smocUnion`/`Intersection`/`Difference`/`Complement`, `smocFromCone`/`Polygon`, `smocFromAscii`/`Json`/`Fits` | `mocpy.MOC`, `mocpy.TimeMOC`, `mocpy.STMOC` | `cds-moc-rust`, IVOA MOC 2.0 Reference |
| `AstroCosmo` | `planck18`/`wmap9`, `efunc`, `comovingDistanceMpc`, `luminosityDistanceMpc`, `angularDiameterDistanceMpc`, `distanceModulus`, `lookbackTimeGyr`, `ageGyr`, `zAtValue` | `astropy.cosmology` (`FlatLambdaCDM`, `LambdaCDM`, `Flatw0waCDM`, `z_at_value`) | `CCL` (Core Cosmology Library), Ned Wright Cosmology Calculator |
| `AstroSpec` | `abMagToJy`, `stMagToFlam`, `luptonAsinhMag`, `planckBnu`/`Blambda`, `vacToAir`/`airToVac`, `barycentricVelCorr`, `barycentricTimeCorr`, `airmass`, `extinctionAv` | `astropy.units.equivalencies`, `astropy.modeling.physical_models.BlackBody`, `SkyCoord.radial_velocity_correction`, `extinction` | `dust_extinction`, `barycorrpy`, IAU Morton (2000) / Ciddor (1996) |
| `AstroVo` | `parseVotable`/`toVotableXml`, `parseDs9Regions`/`parseCrtfRegions`, `buildSkyIndex`, `coneSearch`, `crossMatch` | `astropy.io.votable`, `regions` (`DS9Parser`, `CRTFParser`), `match_coordinates_sky` | `STIL`/`TOPCAT`, `libcds`, SAOImageDS9, CASA |
| `AstroPhot` | `estimateBackground`, `daoStarFind`, `detectSources`, `aperturePhotometry`, `fitPsfStar`, `buildEpsf`, `fitEpsfGroup` | `photutils` (`Background2D`, `DAOStarFinder`, `SourceCatalog`, `CircularAperture`, `EPSFBuilder`, `PSFPhotometry`), `sep` | `SExtractor`, `SEP` (C), `DAOPHOT` (Stetson) |
| `AstroSolve` | `buildIndex`, `writeIndex`/`readIndex`, `readAstrometryNetIndex`, `solve`, `solveTriangleInMemory` | `astroquery.astrometry_net`, `twirl`, `tetra3` | `astrometry.net` (`solve-field`, `build-astrometry-index`, `libkd`), Groth (1986) |
| `AstroImage` | `interval` (`ZScale`, `Percentile`), `stretch` (`Asinh`, `Log`, `Sqrt`, `HistEq`), `toImage`, `luptonRgb` | `astropy.visualization` (`ZScaleInterval`, `AsinhStretch`, `make_lupton_rgb`) | IRAF `zscale`, `STIFF`, `APLpy` |
| `AstroPlot` | `wcsImagePanel`, `healpixPanel`, `mocPanel`, `hrDiagram`, `sedPlot`, `lightCurvePlot`, `powerSpectrumPlot`, `skyVisibilityPlot` | `astropy.visualization.wcsaxes`, `healpy.mollview`, `astroplan.plots` | `APLpy`, `WCSAxes`, `Aladin` |
| `AstroRel` | `fitsTableToRel`/`relToFitsTable`, `votableToRel`, `sourcesToRel`, `skyJoin` | `astropy.table.Table.to_pandas`, `TOPCAT` sky join | `STILTS` `tskymatch2` |

---

## Library Build Manifests & Verbatim SML '97 Signatures

Every `library.build` manifest and signature below was elaborated and checked
verbatim against Rune's worktree libraries (`RUNE_LINT=2 rune --basis-check`
-> `OK (864 files)`; `RUNE_LINT=2 rune --typecheck-only` -> exit `0`, zero
warnings; doc-comment audit -> `21` signatures, `481` `val`s, 100% ASCII).

### `lib/astro/library.build`

```sml
(* Pure Standard ML '97 astronomy, astrophysics, FITS 4.0, WCS, IAU time/frames,
   VSOP87/ELP2000/SPICE/DE ephemerides, SGP4 orbits, HEALPix/SHT/MOC, cosmology,
   VOTable, aperture/PSF photometry, and blind plate solving (docs/plans/lib/astro.md). *)
requires binary collections unicode io compress checksum pretty json xml calendar math random end
exports (signature ASTRO_ERROR, structure AstroError,
         signature ASTRO_CONST, structure AstroConst,
         signature ASTRO_TIME, structure AstroTime,
         signature ASTRO_FRAME, structure AstroFrame,
         signature ASTRO_EPHEM, structure AstroEphem,
         signature ASTRO_ORBIT, structure AstroOrbit,
         signature FITS_ARRAY, structure FitsArray,
         signature FITS_TABLE, structure FitsTable,
         signature FITS, structure Fits,
         signature FITS_STREAM, structure FitsStream,
         signature WCS, structure Wcs,
         signature HEALPIX, structure Healpix,
         signature ASTRO_MOC, structure AstroMoc,
         signature ASTRO_COSMO, structure AstroCosmo,
         signature ASTRO_SPEC, structure AstroSpec,
         signature ASTRO_VO, structure AstroVo,
         signature ASTRO_PHOT, structure AstroPhot,
         signature ASTRO_SOLVE, structure AstroSolve)
annotate "demand" in
  astro_error_sig.sml
  astro_error.sml
  astro_const_sig.sml
  astro_const.sml
  astro_time_sig.sml
  astro_time.sml
  astro_frame_sig.sml
  astro_frame.sml
  astro_ephem_sig.sml
  astro_ephem.sml
  astro_orbit_sig.sml
  astro_orbit.sml
  fits_array_sig.sml
  fits_array.sml
  fits_table_sig.sml
  fits_table.sml
  fits_sig.sml
  fits.sml
  fits_stream_sig.sml
  fits_stream.sml
  wcs_sig.sml
  wcs.sml
  healpix_sig.sml
  healpix.sml
  astro_moc_sig.sml
  astro_moc.sml
  astro_cosmo_sig.sml
  astro_cosmo.sml
  astro_spec_sig.sml
  astro_spec.sml
  astro_vo_sig.sml
  astro_vo.sml
  astro_phot_sig.sml
  astro_phot.sml
  astro_solve_sig.sml
  astro_solve.sml
end
```

### `lib/astro/plot/library.build`

```sml
(* Astronomical FITS image stretches, Lupton RGB composites, WCS finder charts,
   all-sky HEALPix/MOC projections, and astrophysical plots (docs/plans/lib/astro.md). *)
requires collections color geom2d image font draw viz plot astro end
exports (signature ASTRO_IMAGE, structure AstroImage,
         signature ASTRO_PLOT, structure AstroPlot)
annotate "demand" in
  astro_image_sig.sml
  astro_image.sml
  astro_plot_sig.sml
  astro_plot.sml
end
```

### `lib/astro/relation/library.build`

```sml
(* Relational DataFrame bridge between lib/astro catalogs and lib/relation
   (docs/plans/lib/astro.md). *)
requires collections calendar relation astro end
exports (signature ASTRO_REL, structure AstroRel)
annotate "demand" in
  astro_rel_sig.sml
  astro_rel.sml
end
```

### 1. `AstroError` (`lib/astro/astro_error_sig.sml`)

```sml
(* Structured error diagnostics and unified pre-allocation DoS resource limits
   shared across `lib/astro`, `lib/astro/plot`, and `lib/astro/relation`.

   Area: Science and engineering *)
signature ASTRO_ERROR =
sig
  (* ---- Error Categories ---- *)

  (* Structured failure classification carried by `AstroError`. *)
  datatype code =
      InvalidArgument     (* Non-finite, out-of-domain, or inconsistent caller input. *)
    | OutOfRange          (* Coordinate, pixel index, HDU index, epoch, or table row out of bounds. *)
    | SingularTransform   (* Non-invertible WCS projection, Jacobian, or coordinate matrix. *)
    | ConvergenceFailure  (* Iterative solver (Kepler, Lambert, WCS inverse, PSF fit, or zAtValue) did not converge. *)
    | FormatError         (* Malformed FITS, SPK/DAF, JPL DE, IERS EOP, TLE/OMM, VOTable, MOC, or region syntax. *)
    | ChecksumMismatch    (* Invalid FITS CHECKSUM/DATASUM or TLE modulo-10 checksum. *)
    | LimitExceeded       (* Input exceeded a configured `limits` memory, dimension, or iteration cap. *)
    | UnsupportedFeature  (* Unrecognized FITS extension, SPK data type, WCS projection, or schema version. *)
    | MissingData         (* Required EOP epoch, SPK body segment, header keyword, or column is absent. *)
    | IoError             (* Underlying `ByteSource` / `ByteSink` or file-system read/write failure. *)
    | SolveFailure        (* Blind plate solver could not find a verified astrometric match. *)

  (* Raised on invalid astronomical inputs, malformed files, convergence failures, or limit breaches. *)
  exception AstroError of {
    code : code,
    context : string,
    message : string
  }

  (* ---- Pre-Allocation & Parsing Resource Limits ---- *)

  (* Bounded DoS limits enforced before bulk allocation across all parsers and solvers. *)
  type limits = {
    maxFileBytes : IntInf.int,     (* Maximum total byte length read into memory (`default: 512 MiB`). *)
    maxHeaderCards : int,          (* Maximum 80-byte FITS header cards per HDU (`default: 65536`). *)
    maxHdus : int,                 (* Maximum HDUs inspected or loaded per FITS file (`default: 4096`). *)
    maxAxes : int,                 (* Maximum FITS array rank `NAXIS` (`default: 16`). *)
    maxElements : IntInf.int,      (* Maximum array elements materialized in one `FitsArray.t` (`default: 67108864`). *)
    maxHeapBytes : IntInf.int,     (* Maximum FITS `BINTABLE` VLA heap bytes (`default: 128 MiB`). *)
    maxTileBytes : int,            (* Maximum uncompressed single FITS tile byte size (`default: 32 MiB`). *)
    maxTableRows : int,            (* Maximum rows materialized in one `FitsTable.t` or VOTable (`default: 2000000`). *)
    maxTableCols : int,            (* Maximum columns in one FITS or VOTable (`default: 2048`). *)
    maxSpkSegments : int,          (* Maximum SPK/DAF segments indexed per kernel (`default: 16384`). *)
    maxMocRanges : int,            (* Maximum disjoint intervals in one `AstroMoc` (`default: 2000000`). *)
    maxSources : int,              (* Maximum detected sources or plate-solve catalog stars (`default: 500000`). *)
    maxXmlDepth : int              (* Maximum nesting depth for VOTable / OMM XML parsing (`default: 128`). *)
  }

  (* Production default limits suitable for observatory images, catalogs, and JPL kernels. *)
  val defaultLimits : limits

  (* Tight limits suitable for untrusted network or multi-tenant file inspection (`16 MiB` caps). *)
  val strictLimits : limits

  (* `codeToString c` formats error code `c` as an uppercase ASCII identifier. *)
  val codeToString : code -> string

  (* `format {code, context, message}` renders a concise diagnostic line for logs and errors. *)
  val format : {code : code, context : string, message : string} -> string

  (* `validateLimits lim` raises `AstroError` (`InvalidArgument`) if any bound in `lim` is non-positive. *)
  val validateLimits : limits -> unit
end
```

### 2. `AstroConst` (`lib/astro/astro_const_sig.sml`)

```sml
(* IAU 2012/2015 nominal astronomical and CODATA physical constants,
   sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision
   SOFA-compatible 3D spherical vector/matrix primitives.

   Area: Science and engineering *)
signature ASTRO_CONST =
sig
  (* ---- Mathematical & Angular Constants ---- *)

  (* Mathematical constant pi. *)
  val pi : real

  (* Two times pi (`2 * pi` radians = 360 degrees). *)
  val twoPi : real

  (* Radians per degree (`pi / 180`). *)
  val degToRad : real

  (* Degrees per radian (`180 / pi`). *)
  val radToDeg : real

  (* Radians per arcsecond (`pi / 648000`). *)
  val arcsecToRad : real

  (* Arcseconds per radian (`648000 / pi`). *)
  val radToArcsec : real

  (* Radians per milliarcsecond (`arcsecToRad / 1000`). *)
  val masToRad : real

  (* ---- IAU 2012 / 2015 Nominal & CODATA Physical Constants (SI) ---- *)

  (* Exact speed of light in vacuum (`299792458.0 m/s`). *)
  val c : real

  (* Exact IAU 2012 Astronomical Unit (`149597870700.0 m`). *)
  val auMeters : real

  (* Exact parsec (`648000 / pi * auMeters` m). *)
  val pcMeters : real

  (* Exact Julian light-year (`c * 365.25 * 86400` m). *)
  val lyMeters : real

  (* IAU 2015 nominal solar mass parameter `GM_sun` (`1.3271244e20 m^3/s^2`). *)
  val gmSun : real

  (* IAU 2015 nominal terrestrial mass parameter `GM_earth` (`3.986004e14 m^3/s^2`). *)
  val gmEarth : real

  (* IAU 2015 nominal solar equatorial radius (`6.957e8 m`). *)
  val solarRadius : real

  (* IAU 2015 nominal solar luminosity (`3.828e26 W`). *)
  val solarLuminosity : real

  (* CODATA gravitational constant `G` (`6.67430e-11 m^3/(kg*s^2)`). *)
  val gravConst : real

  (* Exact Planck constant `h` (`6.62607015e-34 J*s`). *)
  val hPlanck : real

  (* Exact Boltzmann constant `k_B` (`1.380649e-23 J/K`). *)
  val kBoltzmann : real

  (* Stefan-Boltzmann constant `sigma` (`5.670374419e-8 W/(m^2*K^4)`). *)
  val sigmaStefan : real

  (* WGS84 Earth equatorial radius `a` (`6378137.0 m`). *)
  val earthRadiusWgs84 : real

  (* WGS84 Earth flattening `f` (`1.0 / 298.257223563`). *)
  val earthFlatteningWgs84 : real

  (* GRS80 Earth flattening `f` (`1.0 / 298.257222101`). *)
  val earthFlatteningGrs80 : real

  (* Standard J2000.0 epoch Julian Date (`2451545.0`). *)
  val j2000Jd : real

  (* Offset between Julian Date and Modified Julian Date (`2400000.5`). *)
  val mjdOffset : real

  (* Standard Besselian B1950.0 epoch Julian Date (`2433282.42345905`). *)
  val b1950Jd : real

  (* Exact length of one Julian year in days (`365.25`). *)
  val julianYearDays : real

  (* Exact length of one Julian century in days (`36525.0`). *)
  val julianCenturyDays : real

  (* Exact length of one SI day in seconds (`86400.0`). *)
  val secondsPerDay : real

  (* ---- Angles & Sexagesimal Formatting ---- *)

  (* Opaque finite angle stored canonically in radians. *)
  type angle

  (* Signed sexagesimal components `{negative, units, minutes, seconds}` (hours or degrees). *)
  type sexagesimal = {
    negative : bool,
    units : int,
    minutes : int,
    seconds : real
  }

  (* `rad r` constructs an angle from `r` radians; raises `AstroError` (`InvalidArgument`) if non-finite. *)
  val rad : real -> angle

  (* `deg d` constructs an angle from `d` degrees. *)
  val deg : real -> angle

  (* `arcmin m` constructs an angle from `m` arcminutes. *)
  val arcmin : real -> angle

  (* `arcsec s` constructs an angle from `s` arcseconds. *)
  val arcsec : real -> angle

  (* `mas m` constructs an angle from `m` milliarcseconds. *)
  val mas : real -> angle

  (* `hours h` constructs an angle from `h` right-ascension hours (`15` degrees per hour). *)
  val hours : real -> angle

  (* `fromDms s` constructs an angle from signed degree-minute-second sexagesimal components. *)
  val fromDms : sexagesimal -> angle

  (* `fromHms s` constructs an angle from signed hour-minute-second sexagesimal components. *)
  val fromHms : sexagesimal -> angle

  (* `toRad a` returns `a` in radians. *)
  val toRad : angle -> real

  (* `toDeg a` returns `a` in degrees. *)
  val toDeg : angle -> real

  (* `toArcsec a` returns `a` in arcseconds. *)
  val toArcsec : angle -> real

  (* `toMas a` returns `a` in milliarcseconds. *)
  val toMas : angle -> real

  (* `toHours a` returns `a` in hours (`toDeg a / 15.0`). *)
  val toHours : angle -> real

  (* `toDms a` decomposes `a` into signed degrees, arcminutes, and arcseconds. *)
  val toDms : angle -> sexagesimal

  (* `toHms a` decomposes `a` normalized into `[0, 24)` hours into hours, minutes, and seconds. *)
  val toHms : angle -> sexagesimal

  (* `wrap2Pi a` normalizes `a` into `[0, 2*pi)`. *)
  val wrap2Pi : angle -> angle

  (* `wrapPi a` normalizes `a` into `[-pi, pi)`. *)
  val wrapPi : angle -> angle

  (* `parseDms text` parses DMS text (`+12:34:56.78`, `-12d34m56.78s`, `-12 34 56.78`, or decimal degrees). *)
  val parseDms : string -> angle

  (* `parseHms text` parses HMS text (`12:34:56.789`, `12h34m56.789s`, `12 34 56.789`, or decimal hours). *)
  val parseHms : string -> angle

  (* `formatDms {precision, sep, alwaysSign} a` formats `a` as DMS text (`sep = ":"` or `"dms"` or `" "`). *)
  val formatDms : {precision : int, sep : string, alwaysSign : bool} -> angle -> string

  (* `formatHms {precision, sep} a` formats `a` wrapped into `[0, 24h)` as HMS text. *)
  val formatHms : {precision : int, sep : string} -> angle -> string

  (* `formatIauDesignation {prefix, ra, dec}` formats an IAU J2000 source name (e.g. `"J123456.78-012345.6"`). *)
  val formatIauDesignation : {prefix : string, ra : angle, dec : angle} -> string

  (* ---- SOFA-Compatible 3D Vectors, Position-Velocity Pairs & 3x3 Matrices ---- *)

  (* 3D Cartesian vector `(x, y, z)` matching SOFA `p`-vector conventions. *)
  type vec3 = {x : real, y : real, z : real}

  (* 3D position and velocity state `{pos, vel}` matching SOFA `pv`-vector conventions. *)
  type pv3 = {pos : vec3, vel : vec3}

  (* Row-major 3x3 real matrix matching SOFA `r`-matrix conventions. *)
  type mat3 = {
    r00 : real, r01 : real, r02 : real,
    r10 : real, r11 : real, r12 : real,
    r20 : real, r21 : real, r22 : real
  }

  (* `vec3 (x, y, z)` builds `{x = x, y = y, z = z}`. *)
  val vec3 : real * real * real -> vec3

  (* `vecAdd (a, b)` returns componentwise `a + b`. *)
  val vecAdd : vec3 * vec3 -> vec3

  (* `vecSub (a, b)` returns componentwise `a - b`. *)
  val vecSub : vec3 * vec3 -> vec3

  (* `vecScale (s, v)` returns `s * v`. *)
  val vecScale : real * vec3 -> vec3

  (* `vecDot (a, b)` returns the Euclidean inner product `a . b`. *)
  val vecDot : vec3 * vec3 -> real

  (* `vecCross (a, b)` returns the right-handed cross product `a x b`. *)
  val vecCross : vec3 * vec3 -> vec3

  (* `vecNorm v` returns the overflow-safe Euclidean length `|v|`. *)
  val vecNorm : vec3 -> real

  (* `vecUnit v` returns `v / |v|` and its original norm, raising `SingularTransform` if zero. *)
  val vecUnit : vec3 -> vec3 * real

  (* `sphericalToUnit {lon, lat}` converts `(lon, lat)` to a unit `vec3` (SOFA `iauS2c`). *)
  val sphericalToUnit : {lon : angle, lat : angle} -> vec3

  (* `unitToSpherical v` converts `v` to `{lon, lat}` with `lon in [0, 2*pi)` (SOFA `iauC2s`). *)
  val unitToSpherical : vec3 -> {lon : angle, lat : angle}

  (* `mat3Identity` is the 3x3 identity rotation matrix. *)
  val mat3Identity : mat3

  (* `mat3RotX a` builds the right-handed frame rotation about the X axis by `a` (SOFA `iauRx`). *)
  val mat3RotX : angle -> mat3

  (* `mat3RotY a` builds the right-handed frame rotation about the Y axis by `a` (SOFA `iauRy`). *)
  val mat3RotY : angle -> mat3

  (* `mat3RotZ a` builds the right-handed frame rotation about the Z axis by `a` (SOFA `iauRz`). *)
  val mat3RotZ : angle -> mat3

  (* `mat3Mul (a, b)` computes matrix product `a * b`. *)
  val mat3Mul : mat3 * mat3 -> mat3

  (* `mat3Transpose m` returns the transpose `m^T`. *)
  val mat3Transpose : mat3 -> mat3

  (* `mat3Apply (m, v)` computes `m * v`. *)
  val mat3Apply : mat3 * vec3 -> vec3

  (* `mat3ApplyPv (m, pv)` applies rotation `m` to both position and velocity of `pv`. *)
  val mat3ApplyPv : mat3 * pv3 -> pv3
end
```

### 3. `AstroTime` (`lib/astro/astro_time_sig.sml`)

```sml
(* High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT,
   UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth
   Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges.

   Area: Science and engineering *)
signature ASTRO_TIME =
sig
  (* ---- Types ---- *)

  (* All 8 IAU/SOFA astronomical time scales. *)
  datatype scale =
      UTC (* Coordinated Universal Time (civil atomic time with leap seconds). *)
    | TAI (* International Atomic Time (`TT = TAI + 32.184 s`). *)
    | TT  (* Terrestrial Time (ideal clock on the rotating geoid). *)
    | UT1 (* Universal Time determined by actual Earth rotation angle (`ERA`). *)
    | TCG (* Geocentric Coordinate Time (non-rotating geocentric metric). *)
    | TCB (* Barycentric Coordinate Time (Solar System barycenter metric). *)
    | TDB (* Barycentric Dynamical Time (scaled TCB for JPL/INPOP ephemerides). *)
    | GPS (* Global Positioning System time (`TAI - 19.0 s`). *)

  (* Immutable astronomical instant represented canonically as a SOFA two-part
     Julian Date `(jd1, jd2)` tagged with its `scale`, maintaining ~20 ps
     resolution across millennia without double-precision cancellation. *)
  type t

  (* Single IERS Earth Orientation Parameter (EOP) daily record at `mjdUtc`. *)
  type eop_entry = {
    mjdUtc : real,       (* Integer MJD (UTC midnight) of the IERS entry. *)
    dut1Sec : real,      (* `UT1 - UTC` in seconds. *)
    xpArcsec : real,     (* Terrestrial pole x-coordinate in arcseconds. *)
    ypArcsec : real,     (* Terrestrial pole y-coordinate in arcseconds. *)
    dXMas : real,        (* IAU 2006/2000A celestial pole offset dX in milliarcseconds. *)
    dYMas : real         (* IAU 2006/2000A celestial pole offset dY in milliarcseconds. *)
  }

  (* Immutable sorted table of IERS EOP records with fallback Delta-T policy. *)
  type eop_table

  (* Policy when querying `eop_table` outside its tabulated MJD span. *)
  datatype eop_fallback =
      FallbackEspenakMeeus (* Estimate `UT1 - TT` via Espenak & Meeus (2006) polynomials; zero pole offsets. *)
    | FallbackZeroDut1     (* Assume `dUT1 = 0`, `xp = yp = dX = dY = 0`. *)
    | FallbackReject       (* Raise `AstroError` (`MissingData`) outside the table range. *)

  (* Context supplying leap seconds and Earth orientation parameters for scale conversions. *)
  type context = {
    leapTable : DateTime.leap_table,
    eopTable : eop_table,
    eopFallback : eop_fallback
  }

  (* Geocentric topocentric observer parameters for relativistic `TT <-> TDB` `dtdb`. *)
  type tdb_site = {
    eastLonRad : real,    (* East longitude in radians. *)
    uKm : real,           (* Distance from Earth spin axis in km. *)
    vKm : real            (* Distance north of equatorial plane in km. *)
  }

  (* ---- Context & IERS EOP Tables ---- *)

  (* Empty EOP table relying solely on `eopFallback`. *)
  val emptyEop : eop_table

  (* Default time context using `DateTime.defaultIersLeapTable`, `emptyEop`, and `FallbackEspenakMeeus`. *)
  val defaultContext : context

  (* `eopFromEntries entries` validates and indexes `entries` sorted by `mjdUtc`. *)
  val eopFromEntries : eop_entry list -> eop_table

  (* `parseIersFinals2000A lim src` parses an IERS Bulletin A/B `finals2000A.all` or `.data` file. *)
  val parseIersFinals2000A : AstroError.limits -> ByteSource.source -> eop_table

  (* `parseIersEopc04 lim src` parses an IERS `eopc04` 14/20 C04 daily EOP series file. *)
  val parseIersEopc04 : AstroError.limits -> ByteSource.source -> eop_table

  (* `eopAt ctx tm` interpolates `{dut1Sec, xpArcsec, ypArcsec, dXMas, dYMas}` at instant `tm`. *)
  val eopAt : context -> t -> eop_entry

  (* `deltaTSeconds year` evaluates the Espenak & Meeus (2006) historical `Delta T = TT - UT1` polynomial in seconds. *)
  val deltaTSeconds : real -> real

  (* ---- Constructors & Projections ---- *)

  (* The J2000.0 TT epoch (`JD 2451545.0 TT`). *)
  val j2000TT : t

  (* The J2000.0 TDB epoch (`JD 2451545.0 TDB`). *)
  val j2000TDB : t

  (* `fromJd2 (sc, jd1, jd2)` constructs an instant in scale `sc` from two-part Julian Date `(jd1, jd2)`. *)
  val fromJd2 : scale * real * real -> t

  (* `fromJd (sc, jd)` constructs an instant in scale `sc` from a single-double Julian Date. *)
  val fromJd : scale * real -> t

  (* `fromMjd2 (sc, mjd1, mjd2)` constructs an instant in scale `sc` from two-part Modified Julian Date. *)
  val fromMjd2 : scale * real * real -> t

  (* `fromMjd (sc, mjd)` constructs an instant in scale `sc` from a single-double Modified Julian Date. *)
  val fromMjd : scale * real -> t

  (* `fromJulianEpoch (sc, epoch)` constructs an instant from Julian epoch (e.g. `2000.0` -> J2000.0). *)
  val fromJulianEpoch : scale * real -> t

  (* `fromBesselianEpoch (sc, epoch)` constructs an instant from Besselian epoch (e.g. `1950.0` -> B1950.0). *)
  val fromBesselianEpoch : scale * real -> t

  (* `fromYmdHms (sc, {year, month, day, hour, minute, second})` builds an instant (allowing `second in [60, 61)` on UTC leap seconds). *)
  val fromYmdHms : scale * {year : int, month : int, day : int, hour : int, minute : int, second : real} -> t

  (* `fromIsoUtc text` parses an ISO-8601 / FITS `YYYY-MM-DDThh:mm:ss.sss` UTC timestamp (including `:60`). *)
  val fromIsoUtc : string -> t

  (* `scaleOf tm` returns the time scale tag of `tm`. *)
  val scaleOf : t -> scale

  (* `toJd2 tm` returns normalized two-part Julian Date `(jd1, jd2)`. *)
  val toJd2 : t -> real * real

  (* `toJd tm` returns `jd1 + jd2`. *)
  val toJd : t -> real

  (* `toMjd2 tm` returns two-part Modified Julian Date `(mjd1, mjd2)`. *)
  val toMjd2 : t -> real * real

  (* `toMjd tm` returns `toJd tm - 2400000.5`. *)
  val toMjd : t -> real

  (* `toJulianEpoch tm` returns the Julian epoch `2000.0 + ((jd1 - 2451545.0) + jd2) / 365.25`. *)
  val toJulianEpoch : t -> real

  (* `toBesselianEpoch tm` returns the Besselian epoch (SOFA `iauEpb`). *)
  val toBesselianEpoch : t -> real

  (* `toIsoUtc prec tm` formats UTC instant `tm` as `"YYYY-MM-DDThh:mm:ss.sss"` with `prec` fractional digits. *)
  val toIsoUtc : int -> t -> string

  (* ---- Lossless `lib/calendar` Bridges ---- *)

  (* `fromCalendarInstant inst` lifts a `DateTime.instant` into a two-part `UTC` `AstroTime.t`. *)
  val fromCalendarInstant : DateTime.instant -> t

  (* `toCalendarInstant ctx tm` converts `tm` (via UTC) to the nearest nanosecond `DateTime.instant`. *)
  val toCalendarInstant : context -> t -> DateTime.instant

  (* `fromCivilDate (sc, d)` constructs midnight `00:00:00` of civil date `d` in scale `sc`. *)
  val fromCivilDate : scale * CivilDate.t -> t

  (* ---- Scale Conversions & Arithmetic ---- *)

  (* `convert ctx targetScale tm` converts `tm` accurately to `targetScale` across all 8 IAU scales. *)
  val convert : context -> scale -> t -> t

  (* `convertWithSite ctx site targetScale tm` converts `tm` using topocentric observer `site` for `TT <-> TDB`. *)
  val convertWithSite : context -> tdb_site -> scale -> t -> t

  (* `dtdb (tt1, tt2, utFrac, site)` evaluates the Fairhead & Bretagnon (1990) / SOFA `iauDtdb` `TDB - TT` offset in seconds. *)
  val dtdb : real * real * real * tdb_site -> real

  (* `addDays (tm, days)` advances `tm` by `days` days in its own scale. *)
  val addDays : t * real -> t

  (* `addSeconds (tm, secs)` advances `tm` by `secs` seconds in its own scale. *)
  val addSeconds : t * real -> t

  (* `diffDays ctx (a, b)` returns exact `(a - b)` in days after aligning scales through TAI/TT. *)
  val diffDays : context -> t * t -> real

  (* `diffSeconds ctx (a, b)` returns exact `(a - b)` in seconds after aligning scales through TAI/TT. *)
  val diffSeconds : context -> t * t -> real

  (* `compare ctx (a, b)` orders two astronomical instants chronologically. *)
  val compare : context -> t * t -> order

  (* ---- Earth Rotation Angle & Sidereal Time ---- *)

  (* `earthRotationAngle ctx tm` returns the IAU 2000 Earth Rotation Angle `ERA` (SOFA `iauEra00`). *)
  val earthRotationAngle : context -> t -> AstroConst.angle

  (* `gmst ctx tm` returns IAU 2006 Greenwich Mean Sidereal Time (SOFA `iauGmst06`). *)
  val gmst : context -> t -> AstroConst.angle

  (* `gast ctx tm` returns IAU 2006/2000A Greenwich Apparent Sidereal Time (SOFA `iauGst06a`). *)
  val gast : context -> t -> AstroConst.angle

  (* `lmst ctx eastLon tm` returns Local Mean Sidereal Time at east longitude `eastLon`. *)
  val lmst : context -> AstroConst.angle -> t -> AstroConst.angle

  (* `last ctx eastLon tm` returns Local Apparent Sidereal Time at east longitude `eastLon`. *)
  val last : context -> AstroConst.angle -> t -> AstroConst.angle

  (* `scaleToString sc` returns the canonical FITS/IAU scale string (`"UTC"`, `"TT"`, `"TDB"`, etc.). *)
  val scaleToString : scale -> string

  (* `scaleFromString s` parses a case-insensitive IAU/FITS scale name. *)
  val scaleFromString : string -> scale option
end
```

### 4. `AstroFrame` (`lib/astro/astro_frame_sig.sml`)

```sml
(* IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession-
   nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec,
   AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion,
   relativistic aberration & light deflection, and SOFA atmospheric refraction.

   Area: Science and engineering *)
signature ASTRO_FRAME =
sig
  (* ---- Types ---- *)

  (* Precession-nutation model selection. *)
  datatype nutation_model =
      Iau2006_2000A (* Full 1,365-term luni-solar + planetary nutation (sub-microarcsecond ERFA parity). *)
    | Iau2006_2000B (* Fast 77-term truncated nutation (~1 mas accuracy over 1995-2050). *)

  (* Reference ellipsoid for geodetic <-> ITRS ECEF conversions. *)
  datatype ellipsoid =
      Wgs84
    | Grs80
    | CustomEllipsoid of {equatorialRadiusM : real, flattening : real}

  (* Topocentric observer location on or above Earth's surface. *)
  type earth_location = {
    lon : AstroConst.angle, (* Geodetic east longitude (`[-pi, pi]`). *)
    lat : AstroConst.angle, (* Geodetic latitude (`[-pi/2, pi/2]`). *)
    heightM : real,         (* Ellipsoidal height in meters. *)
    ellipsoid : ellipsoid
  }

  (* Atmospheric weather & wavelength parameters for SOFA `iauRefco` refraction. *)
  type weather = {
    pressureHpa : real,     (* Ambient pressure in hPa / mbar (`0.0` disables refraction). *)
    tempC : real,           (* Ambient temperature in degrees Celsius. *)
    relHumidity : real,     (* Relative humidity in `[0.0, 1.0]`. *)
    wavelengthUm : real     (* Effective observing wavelength in micrometers (`0.55` optical, `> 100.0` radio). *)
  }

  (* Full astronomical observation context governing frame transformations. *)
  type obs_context = {
    time : AstroTime.t,
    timeCtx : AstroTime.context,
    location : earth_location option,
    weather : weather,
    nutation : nutation_model
  }

  (* Supported celestial, terrestrial, and horizontal reference frames. *)
  datatype frame =
      ICRS                                 (* International Celestial Reference System (barycentric). *)
    | GCRS                                 (* Geocentric Celestial Reference System. *)
    | CIRS                                 (* Celestial Intermediate Reference System (CIO-based). *)
    | TIRS                                 (* Terrestrial Intermediate Reference System. *)
    | ITRS                                 (* International Terrestrial Reference System (Earth-fixed). *)
    | HADec                                (* Topocentric Hour Angle & Declination. *)
    | AltAz                                (* Topocentric Azimuth (N=0, E=90) & Altitude. *)
    | Galactic                             (* IAU 1958 Galactic System II (Hipparcos/ERFA matrix). *)
    | Supergalactic                        (* de Vaucouleurs Supergalactic coordinates. *)
    | GeocentricMeanEcliptic of AstroTime.t  (* Mean ecliptic of given equinox epoch. *)
    | GeocentricTrueEcliptic of AstroTime.t  (* True ecliptic of date (including nutation). *)
    | HeliocentricMeanEcliptic of AstroTime.t (* Heliocentric mean ecliptic of equinox. *)
    | BarycentricMeanEcliptic of AstroTime.t  (* Barycentric mean ecliptic of equinox. *)
    | FK5 of AstroTime.t                   (* IAU 1976 FK5 mean equator & equinox of epoch (e.g. J2000). *)
    | FK4 of AstroTime.t                   (* Legacy B1950 FK4 equator & equinox (including E-terms). *)

  (* Spherical sky position tagged with its reference `frame` and optional distance in parsecs. *)
  type sky_coord = {
    frame : frame,
    lon : AstroConst.angle,
    lat : AstroConst.angle,
    distancePc : real option
  }

  (* 6D astrometric catalog star record matching Hipparcos / Gaia / SOFA `iauPmsafe`. *)
  type catalog_star = {
    ra : AstroConst.angle,
    dec : AstroConst.angle,
    pmRaCosDecMasYr : real, (* Proper motion in RA * cos(Dec) in mas/yr. *)
    pmDecMasYr : real,      (* Proper motion in Dec in mas/yr. *)
    parallaxMas : real,     (* Trigonometric parallax in mas (`0.0` if unknown). *)
    radialVelKmS : real,    (* Barycentric radial velocity in km/s (`+` receding). *)
    epoch : AstroTime.t     (* Catalog reference epoch (e.g. `J2000.0` or Gaia `J2016.0`). *)
  }

  (* Complete astrometric reduction output from ICRS catalog star to observed AltAz/CIRS. *)
  type observed_place = {
    azimuth : AstroConst.angle,       (* Observed azimuth (N=0, E=90). *)
    altitude : AstroConst.angle,      (* Observed refracted altitude (`90 deg - zenithDist`). *)
    zenithDist : AstroConst.angle,    (* Observed refracted zenith distance. *)
    hourAngle : AstroConst.angle,     (* Local hour angle. *)
    observedDec : AstroConst.angle,   (* Observed topocentric declination. *)
    observedRa : AstroConst.angle,    (* Observed topocentric right ascension (CIO-based). *)
    cirsRa : AstroConst.angle,        (* Geocentric CIRS right ascension. *)
    cirsDec : AstroConst.angle        (* Geocentric CIRS declination. *)
  }

  (* ---- Default Weather & Observer Locations ---- *)

  (* Vacuum weather (`pressureHpa = 0.0`, disables atmospheric refraction). *)
  val vacuumWeather : weather

  (* Standard optical observing weather (`1013.25 hPa`, `10 C`, `50% RH`, `0.55 um`). *)
  val standardWeather : weather

  (* `makeLocation {lonDeg, latDeg, heightM}` builds a WGS84 `earth_location`. *)
  val makeLocation : {lonDeg : real, latDeg : real, heightM : real} -> earth_location

  (* `defaultObsContext tm` constructs an observation context at `tm` with `Iau2006_2000A` and `standardWeather`. *)
  val defaultObsContext : AstroTime.t -> obs_context

  (* `geodeticToItrs loc` converts geodetic `loc` to geocentric ITRS Cartesian meters (SOFA `iauGd2gc`). *)
  val geodeticToItrs : earth_location -> AstroConst.vec3

  (* `itrsToGeodetic (ellip, xyzM)` converts geocentric ITRS Cartesian meters to geodetic `earth_location` (SOFA `iauGc2gd`). *)
  val itrsToGeodetic : ellipsoid * AstroConst.vec3 -> earth_location

  (* ---- IAU 2006/2000A Precession, Nutation & Bias Matrices ---- *)

  (* `nutation (model, tt)` computes nutation in longitude and obliquity `{dPsi, dEps}` (SOFA `iauNut00a`/`iauNut00b`). *)
  val nutation : nutation_model * AstroTime.t -> {dPsi : AstroConst.angle, dEps : AstroConst.angle}

  (* `meanObliquity06 tt` returns IAU 2006 mean obliquity of the ecliptic (SOFA `iauObl06`). *)
  val meanObliquity06 : AstroTime.t -> AstroConst.angle

  (* `cipXY (model, tt)` returns Celestial Intermediate Pole coordinates `{x, y}` and CIO locator `s` (SOFA `iauXys06a`). *)
  val cipXY : nutation_model * AstroTime.t -> {x : real, y : real, s : real}

  (* `c2iMatrix ctx` computes the GCRS-to-CIRS matrix `C` including optional IERS `(dX, dY)` offsets (SOFA `iauC2i06a`). *)
  val c2iMatrix : obs_context -> AstroConst.mat3

  (* `c2tMatrix ctx` computes the full GCRS-to-ITRS celestial-to-terrestrial rotation matrix (SOFA `iauC2t06a`). *)
  val c2tMatrix : obs_context -> AstroConst.mat3

  (* `icrsToGalacticMatrix` is the exact IAU/Hipparcos/ERFA `ICRS -> Galactic` 3x3 rotation matrix. *)
  val icrsToGalacticMatrix : AstroConst.mat3

  (* `galacticToSupergalacticMatrix` is the de Vaucouleurs `Galactic -> Supergalactic` 3x3 rotation matrix. *)
  val galacticToSupergalacticMatrix : AstroConst.mat3

  (* ---- Sky Coordinates, Space Motion & Frame Transforms ---- *)

  (* `icrsDeg (raDeg, decDeg)` builds an `ICRS` `sky_coord` from degrees. *)
  val icrsDeg : real * real -> sky_coord

  (* `transform ctx targetFrame coord` transforms `coord` from its frame to `targetFrame`. *)
  val transform : obs_context -> frame -> sky_coord -> sky_coord

  (* `propagateSpaceMotion (star, targetEpoch)` propagates a 6D catalog star to `targetEpoch` (SOFA `iauPmsafe`). *)
  val propagateSpaceMotion : catalog_star * AstroTime.t -> catalog_star

  (* `catalogToObserved ctx star` runs the full ERFA `iauAtco13` chain (space motion, parallax, light deflection, aberration, CIO, refraction). *)
  val catalogToObserved : obs_context -> catalog_star -> observed_place

  (* `observedToIcrs ctx {azimuth, altitude}` inverts observed AltAz back to astrometric ICRS (SOFA `iauAtoc13`). *)
  val observedToIcrs : obs_context -> {azimuth : AstroConst.angle, altitude : AstroConst.angle} -> sky_coord

  (* `refractionConstants w` returns SOFA `iauRefco` constants `{refa, refb}` in radians. *)
  val refractionConstants : weather -> {refa : real, refb : real}

  (* `applyRefraction (w, trueAlt)` computes apparent refracted altitude from unrefracted `trueAlt`. *)
  val applyRefraction : weather * AstroConst.angle -> AstroConst.angle

  (* `removeRefraction (w, appAlt)` inverts atmospheric refraction to recover unrefracted altitude. *)
  val removeRefraction : weather * AstroConst.angle -> AstroConst.angle

  (* ---- Spherical Geometry Helpers ---- *)

  (* `separation (a, b)` computes exact great-circle angular separation via the numerically stable Vincenty formula (requires matching frames). *)
  val separation : sky_coord * sky_coord -> AstroConst.angle

  (* `positionAngle (from, to)` returns the East-of-North position angle from `from` to `to` in `[0, 2*pi)`. *)
  val positionAngle : sky_coord * sky_coord -> AstroConst.angle

  (* `offsetBy {origin, posAngle, separation}` steps along the great circle from `origin` by `separation` at `posAngle`. *)
  val offsetBy : {origin : sky_coord, posAngle : AstroConst.angle, separation : AstroConst.angle} -> sky_coord
end
```

### 5. `AstroEphem` (`lib/astro/astro_ephem_sig.sml`)

```sml
(* Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00,
   full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory
   pure-SML JPL NAIF SPICE DAF/SPK & JPL DE binary readers, PCK/LSK text
   kernels, physical ephemerides, and observational phenomena.

   Area: Science and engineering *)
signature ASTRO_EPHEM =
sig
  (* ---- Bodies & State Vectors ---- *)

  (* Standard Solar System bodies with NAIF SPICE integer ID mappings. *)
  datatype body =
      SolarSystemBarycenter (* NAIF 0 *)
    | MercuryBarycenter     (* NAIF 1 *)
    | VenusBarycenter       (* NAIF 2 *)
    | EarthMoonBarycenter   (* NAIF 3 *)
    | MarsBarycenter        (* NAIF 4 *)
    | JupiterBarycenter     (* NAIF 5 *)
    | SaturnBarycenter      (* NAIF 6 *)
    | UranusBarycenter      (* NAIF 7 *)
    | NeptuneBarycenter     (* NAIF 8 *)
    | PlutoBarycenter       (* NAIF 9 *)
    | Sun                   (* NAIF 10 *)
    | Mercury               (* NAIF 199 *)
    | Venus                 (* NAIF 299 *)
    | Earth                 (* NAIF 399 *)
    | Moon                  (* NAIF 301 *)
    | Mars                  (* NAIF 499 *)
    | Jupiter               (* NAIF 599 *)
    | Saturn                (* NAIF 699 *)
    | Uranus                (* NAIF 799 *)
    | Neptune               (* NAIF 899 *)
    | Pluto                 (* NAIF 999 *)
    | NaifId of int         (* Arbitrary NAIF SPICE integer ID (satellites, asteroids, spacecraft). *)

  (* ICRF barycentric/relative Cartesian state `{posKm, velKmS}` in km and km/s. *)
  type state_km = {
    posKm : AstroConst.vec3,
    velKmS : AstroConst.vec3
  }

  (* Aberration & light-time mode matching NAIF SPICE `abcorr`. *)
  datatype light_time_mode =
      Geometric (* Instantaneous geometric state (no light-time or aberration). *)
    | LightTime (* Astrometric position corrected for one-way light travel time (`LT`). *)
    | Apparent  (* Full apparent place including light time and stellar aberration (`LT+S`). *)

  (* ---- Ephemeris Providers & Binary Kernels ---- *)

  (* Open handle to an $O(1)$-memory random-access NAIF SPICE DAF/SPK binary file. *)
  type spk_kernel

  (* Open handle to an $O(1)$-memory random-access JPL DE binary ephemeris (DE405-DE440). *)
  type jpl_de_kernel

  (* Metadata summary of a single SPK segment inside a DAF file. *)
  type spk_segment_info = {
    targetId : int,
    centerId : int,
    frameId : int,
    dataType : int,      (* SPK Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21. *)
    startEtSec : real,   (* TDB seconds past J2000.0. *)
    stopEtSec : real,
    descriptor : string
  }

  (* Parsed NAIF text kernel (`PCK` planetary constants or `LSK` leapseconds). *)
  type text_kernel

  (* Unified ephemeris provider combining built-in analytical series and external binary kernels. *)
  datatype provider =
      BuiltInEpv00              (* Fast built-in ERFA `iauEpv00` Earth/Sun state (~10 m / 0.005 mas). *)
    | BuiltInFull               (* Full untruncated IMCCE VSOP87 (Mercury-Neptune) + full ELP2000-82B (Moon) + Pluto. *)
    | SpkStack of spk_kernel list (* Priority-ordered list of SPICE SPK kernels with automatic center-chaining. *)
    | JplDe of jpl_de_kernel    (* Binary JPL DE405/DE421/DE430/DE440 Chebyshev kernel. *)

  (* ---- NAIF IDs & Kernel I/O ---- *)

  (* `bodyToNaifId b` returns the canonical NAIF integer ID of `b`. *)
  val bodyToNaifId : body -> int

  (* `openSpk lim src` indexes DAF/SPK headers from `src` in $O(1)$ data memory without reading Chebyshev records. *)
  val openSpk : AstroError.limits -> ByteSource.source -> spk_kernel

  (* `spkSegments k` lists metadata for every SPK segment indexed in `k`. *)
  val spkSegments : spk_kernel -> spk_segment_info list

  (* `closeSpk k` releases the underlying `ByteSource` of `k` (idempotent). *)
  val closeSpk : spk_kernel -> unit

  (* `openJplDe lim src` indexes a binary JPL DE file (auto-detecting endianness, DE number, and constants). *)
  val openJplDe : AstroError.limits -> ByteSource.source -> jpl_de_kernel

  (* `jplDeInfo k` returns metadata `{deNumber, startJd, stopJd, stepDays, auKm, emrat}` of `k`. *)
  val jplDeInfo : jpl_de_kernel -> {
    deNumber : int,
    startJd : real,
    stopJd : real,
    stepDays : real,
    auKm : real,
    emrat : real
  }

  (* `closeJplDe k` releases the underlying `ByteSource` of `k`. *)
  val closeJplDe : jpl_de_kernel -> unit

  (* `parseTextKernel lim text` parses a NAIF SPICE text kernel (`PCK` / `LSK` `KPL/...` `\begindata` assignments). *)
  val parseTextKernel : AstroError.limits -> string -> text_kernel

  (* `textKernelReals (k, name)` looks up a numeric array variable in `k`. *)
  val textKernelReals : text_kernel * string -> real vector option

  (* `textKernelStrings (k, name)` looks up a string array variable in `k`. *)
  val textKernelStrings : text_kernel * string -> string vector option

  (* ---- State Vectors, Earth Ephemeris & Apparent Positions ---- *)

  (* `epv00 tdb` evaluates ERFA `iauEpv00` returning `{heliocentric, barycentric}` Earth `pv3` in AU and AU/day. *)
  val epv00 : AstroTime.t -> {heliocentric : AstroConst.pv3, barycentric : AstroConst.pv3}

  (* `stateRelative prov {target, observer, time, mode}` computes the ICRF state of `target` relative to `observer`. *)
  val stateRelative : provider -> {
    target : body,
    observer : body,
    time : AstroTime.t,
    mode : light_time_mode
  } -> {state : state_km, lightTimeSec : real}

  (* `skyPosition prov obsCtx mode target` returns the sky coordinate (ICRS/GCRS or topocentric if `location` is set) and distance in AU. *)
  val skyPosition : provider -> AstroFrame.obs_context -> light_time_mode -> body -> {
    coord : AstroFrame.sky_coord,
    distanceAu : real,
    lightTimeSec : real
  }

  (* Physical illumination and apparent-size data for a Solar System body. *)
  type physical_ephem = {
    elongation : AstroConst.angle,
    phaseAngle : AstroConst.angle,
    illuminatedFraction : real,
    angularDiameter : AstroConst.angle,
    apparentMag : real option
  }

  (* `physicalEphem prov obsCtx target` computes phase angle, elongation, illuminated fraction, angular diameter, and visual magnitude. *)
  val physicalEphem : provider -> AstroFrame.obs_context -> body -> physical_ephem

  (* ---- Observational Phenomena ---- *)

  (* Horizon altitude convention for rise/set/twilight calculations. *)
  datatype horizon =
      StandardRefracted      (* `-0.5667 deg` (stars/planets), `-0.8333 deg` (Sun upper limb). *)
    | CivilTwilight          (* `-6.0 deg` geometric Sun center. *)
    | NauticalTwilight       (* `-12.0 deg` geometric Sun center. *)
    | AstronomicalTwilight   (* `-18.0 deg` geometric Sun center. *)
    | CustomAltitude of AstroConst.angle

  (* Rise, transit, or set event result on a searched time window. *)
  datatype event_kind = Rise | UpperTransit | Set | LowerTransit

  (* Single timestamped phenomenon event. *)
  type rise_set_event = {
    kind : event_kind,
    time : AstroTime.t,
    azimuth : AstroConst.angle,
    altitude : AstroConst.angle
  }

  (* `findRiseSetTransit prov obsCtx {body, horizon, start, stop}` finds all rise, set, and transit instants in `[start, stop]`. *)
  val findRiseSetTransit : provider -> AstroFrame.obs_context -> {
    body : body,
    horizon : horizon,
    start : AstroTime.t,
    stop : AstroTime.t
  } -> rise_set_event list

  (* Principal lunar phase tag. *)
  datatype moon_phase = NewMoon | FirstQuarter | FullMoon | LastQuarter

  (* `nextMoonPhase prov timeCtx {phase, after}` finds the earliest instant >= `after` of `phase`. *)
  val nextMoonPhase : provider -> AstroTime.context -> {phase : moon_phase, after : AstroTime.t} -> AstroTime.t

  (* Solar/lunar eclipse classification. *)
  datatype eclipse_kind =
      SolarTotal | SolarAnnular | SolarHybrid | SolarPartial
    | LunarTotal | LunarPartial | LunarPenumbral

  (* Summary prediction for one solar or lunar eclipse. *)
  type eclipse_event = {
    kind : eclipse_kind,
    greatestTime : AstroTime.t,
    magnitude : real,
    gamma : real,
    durationSec : real option
  }

  (* `findEclipses prov timeCtx {start, stop}` finds all solar and lunar eclipses in `[start, stop]`. *)
  val findEclipses : provider -> AstroTime.context -> {start : AstroTime.t, stop : AstroTime.t} -> eclipse_event list
end
```

### 6. `AstroOrbit` (`lib/astro/astro_orbit_sig.sml`)

```sml
(* Two-body Keplerian/equinoctial orbital mechanics, universal-variable
   propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit
   parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite
   propagation.

   Area: Science and engineering *)
signature ASTRO_ORBIT =
sig
  (* ---- Classical & Equinoctial Two-Body Elements ---- *)

  (* Classical Keplerian orbital elements around a body with gravitational parameter `muKm3S2`. *)
  type kepler_elements = {
    muKm3S2 : real,                 (* Central body GM in km^3/s^2. *)
    epoch : AstroTime.t,            (* Osculating epoch. *)
    periapsisKm : real,             (* Periapsis distance `q` in km (valid for elliptic, parabolic, and hyperbolic orbits). *)
    eccentricity : real,            (* Orbital eccentricity `e >= 0`. *)
    inclination : AstroConst.angle, (* Inclination `i` in `[0, pi]`. *)
    raan : AstroConst.angle,        (* Longitude of ascending node `Omega` in `[0, 2*pi)`. *)
    argPeriapsis : AstroConst.angle,(* Argument of periapsis `omega` in `[0, 2*pi)`. *)
    trueAnomaly : AstroConst.angle  (* True anomaly `nu` at `epoch` in `(-pi, pi]`. *)
  }

  (* Non-singular equinoctial orbital elements `(p, f, g, h, k, L)`. *)
  type equinoctial_elements = {
    muKm3S2 : real,
    epoch : AstroTime.t,
    semiLatusKm : real,
    f : real,
    g : real,
    h : real,
    k : real,
    trueLongitude : AstroConst.angle
  }

  (* Cartesian orbital state `{posKm, velKmS}` in km and km/s. *)
  type state = {
    posKm : AstroConst.vec3,
    velKmS : AstroConst.vec3
  }

  (* `solveKeplerElliptic (meanAnomalyRad, ecc)` solves `M = E - e*sin(E)` to `< 1e-14 rad`. *)
  val solveKeplerElliptic : real * real -> real

  (* `solveKeplerHyperbolic (meanAnomalyRad, ecc)` solves `M = e*sinh(H) - H` to `< 1e-14 rad`. *)
  val solveKeplerHyperbolic : real * real -> real

  (* `keplerToState el` converts classical Keplerian elements to Cartesian `(r, v)`. *)
  val keplerToState : kepler_elements -> state

  (* `stateToKepler {muKm3S2, epoch, state}` converts Cartesian `(r, v)` to classical Keplerian elements. *)
  val stateToKepler : {muKm3S2 : real, epoch : AstroTime.t, state : state} -> kepler_elements

  (* `keplerToEquinoctial el` converts classical elements to non-singular equinoctial elements. *)
  val keplerToEquinoctial : kepler_elements -> equinoctial_elements

  (* `equinoctialToKepler eq` converts equinoctial elements back to classical elements. *)
  val equinoctialToKepler : equinoctial_elements -> kepler_elements

  (* `propagateKepler {muKm3S2, state, dtSec}` propagates two-body `state` by `dtSec` via universal variables (Stumpff functions). *)
  val propagateKepler : {muKm3S2 : real, state : state, dtSec : real} -> state

  (* `solveLambert {muKm3S2, r1Km, r2Km, dtSec, prograde, maxRevs}` solves Lambert's boundary-value problem returning `(v1, v2)` transfer solutions. *)
  val solveLambert : {
    muKm3S2 : real,
    r1Km : AstroConst.vec3,
    r2Km : AstroConst.vec3,
    dtSec : real,
    prograde : bool,
    maxRevs : int
  } -> {v1KmS : AstroConst.vec3, v2KmS : AstroConst.vec3} list

  (* ---- Minor Planet Center (MPC) Elements ---- *)

  (* Parsed MPC asteroid or comet record. *)
  type mpc_orbit = {
    designation : string,
    elements : kepler_elements,
    absMagH : real option,
    slopeG : real option
  }

  (* `parseMpcAsteroidLine line` parses a fixed-width MPCORB 1-line minor-planet record. *)
  val parseMpcAsteroidLine : string -> mpc_orbit

  (* `parseMpcCometLine line` parses a fixed-width MPC 1-line comet orbital-element record. *)
  val parseMpcCometLine : string -> mpc_orbit

  (* ---- NORAD TLE, CCSDS OMM & Vallado SGP4 / SDP4 ---- *)

  (* Gravity constant model for SGP4/SDP4 propagation. *)
  datatype sgp4_gravity = Sgp4Wgs72 | Sgp4Wgs84

  (* General Perturbations orbital element set (from NORAD TLE or CCSDS OMM). *)
  type gp_elements = {
    objectName : string option,
    noradId : int,
    classification : char,
    intlDesignator : string,
    epoch : AstroTime.t,            (* UTC epoch of the TLE/OMM. *)
    meanMotionDot : real,           (* First derivative of mean motion (rev/day^2). *)
    meanMotionDdot : real,          (* Second derivative of mean motion (rev/day^3). *)
    bstar : real,                   (* SGP4 drag term `B*` in 1/Earth-radii. *)
    ephemerisType : int,
    elementSetNo : int,
    inclinationDeg : real,
    raanDeg : real,
    eccentricity : real,
    argPeriapsisDeg : real,
    meanAnomalyDeg : real,
    meanMotionRevDay : real,
    revAtEpoch : int
  }

  (* Compiled Vallado (2006) SGP4 / SDP4 propagator state. *)
  type sgp4_sat

  (* `parseTle {line0, line1, line2}` parses and checksum-validates a NORAD 2-line or 3-line element set. *)
  val parseTle : {line0 : string option, line1 : string, line2 : string} -> gp_elements

  (* `formatTle gp` formats `gp` as canonical checksummed `(line1, line2)` NORAD TLE strings. *)
  val formatTle : gp_elements -> string * string

  (* `parseOmmXml doc` parses CCSDS OMM (Orbit Mean-Elements Message) XML elements via `lib/xml`. *)
  val parseOmmXml : Xml.document -> gp_elements list

  (* `parseOmmJson v` parses CCSDS / Celestrak OMM JSON elements via `lib/json`. *)
  val parseOmmJson : Json.value -> gp_elements list

  (* `initSgp4 (grav, gp)` initializes a Vallado SGP4 (near-Earth) or SDP4 (deep-space, period >= 225 min) propagator. *)
  val initSgp4 : sgp4_gravity * gp_elements -> sgp4_sat

  (* `isDeepSpace sat` returns `true` iff `sat` uses SDP4 deep-space lunar-solar resonance perturbations. *)
  val isDeepSpace : sgp4_sat -> bool

  (* `propagateSgp4Minutes (sat, tsinceMin)` propagates `sat` to `tsinceMin` minutes from epoch in the TEME frame. *)
  val propagateSgp4Minutes : sgp4_sat * real -> state

  (* `propagateSgp4Time ctx (sat, tm)` propagates `sat` to instant `tm`, returning TEME state, ITRS ECEF position, and sub-satellite geodetic location. *)
  val propagateSgp4Time : AstroTime.context -> sgp4_sat * AstroTime.t -> {
    teme : state,
    itrsKm : AstroConst.vec3,
    subSat : AstroFrame.earth_location
  }

  (* Topocentric satellite visibility pass summary. *)
  type sat_pass = {
    aosTime : AstroTime.t,
    tcaTime : AstroTime.t,
    losTime : AstroTime.t,
    maxElevation : AstroConst.angle,
    aosAzimuth : AstroConst.angle,
    losAzimuth : AstroConst.angle
  }

  (* `predictPasses obsCtx {sat, start, stop, minElevation, stepSec}` finds satellite visibility passes above `minElevation`. *)
  val predictPasses : AstroFrame.obs_context -> {
    sat : sgp4_sat,
    start : AstroTime.t,
    stop : AstroTime.t,
    minElevation : AstroConst.angle,
    stepSec : real
  } -> sat_pass list
end
```

### 7. `FitsArray` (`lib/astro/fits_array_sig.sml`)

```sml
(* Unboxed `Word8Vector`-backed strided N-dimensional FITS array container
   (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, unsigned conventions,
   O(1) slicing, scoped mutable buffer, robust image statistics, and zero-copy
   raw byte descriptor for future `lib/tensor` handoff).

   Area: Science and engineering *)
signature FITS_ARRAY =
sig
  (* ---- Types ---- *)

  (* Standard FITS 4.0 `BITPIX` wire storage types (stored native-endian in memory, big-endian in FITS files). *)
  datatype bitpix =
      U8   (* `BITPIX = 8`: unsigned 8-bit integer (`0..255`). *)
    | I16  (* `BITPIX = 16`: signed 16-bit two's-complement integer. *)
    | I32  (* `BITPIX = 32`: signed 32-bit two's-complement integer. *)
    | I64  (* `BITPIX = 64`: signed 64-bit two's-complement integer. *)
    | F32  (* `BITPIX = -32`: IEEE-754 binary32 single-precision float. *)
    | F64  (* `BITPIX = -64`: IEEE-754 binary64 double-precision float. *)

  (* Physical scaling metadata `physical = bzero + bscale * raw` and integer `BLANK` sentinel. *)
  type scaling = {
    bscale : real,
    bzero : real,
    blank : Int64.int option
  }

  (* Immutable unboxed strided N-dimensional FITS array (`NAXIS` axes in Fortran/FITS fastest-first order `[NAXIS1, NAXIS2, ...]`). *)
  type t

  (* Summary statistics computed over finite, non-BLANK physical samples. *)
  type stats = {
    validCount : int,
    nanOrBlankCount : int,
    minVal : real,
    maxVal : real,
    mean : real,
    stdDev : real,
    median : real,
    madStd : real (* `1.4826 * MAD` robust standard deviation estimator. *)
  }

  (* ---- Scaling & BITPIX Helpers ---- *)

  (* Identity scaling (`bscale = 1.0`, `bzero = 0.0`, `blank = NONE`). *)
  val unitScaling : scaling

  (* Standard FITS unsigned-16 convention (`BITPIX = 16`, `bzero = 32768.0`, `bscale = 1.0`). *)
  val u16Scaling : scaling

  (* Standard FITS unsigned-32 convention (`BITPIX = 32`, `bzero = 2147483648.0`, `bscale = 1.0`). *)
  val u32Scaling : scaling

  (* `bitpixToInt bp` returns the FITS integer `BITPIX` code (`8`, `16`, `32`, `64`, `~32`, `~64`). *)
  val bitpixToInt : bitpix -> int

  (* `bitpixFromInt n` parses a FITS `BITPIX` integer, returning `NONE` if unrecognized. *)
  val bitpixFromInt : int -> bitpix option

  (* `bytesPerElement bp` returns the element width in bytes (`1`, `2`, `4`, or `8`). *)
  val bytesPerElement : bitpix -> int

  (* ---- Metadata & Shape Queries ---- *)

  (* `bitpixOf a` returns the unboxed element storage type of `a`. *)
  val bitpixOf : t -> bitpix

  (* `scalingOf a` returns the physical scaling metadata `{bscale, bzero, blank}` of `a`. *)
  val scalingOf : t -> scaling

  (* `shape a` returns FITS axis dimensions `[NAXIS1, NAXIS2, ...]` (empty list for `NAXIS = 0`). *)
  val shape : t -> int list

  (* `rank a` returns `NAXIS` (`List.length (shape a)`). *)
  val rank : t -> int

  (* `length a` returns the total element count `product (shape a)`. *)
  val length : t -> int

  (* `stridesBytes a` returns the per-axis byte strides corresponding to `shape a`. *)
  val stridesBytes : t -> int list

  (* `isCompact a` is `true` iff `a` is contiguous from byte offset 0 with minimal FITS-order strides. *)
  val isCompact : t -> bool

  (* ---- Construction & Raw Zero-Copy Views ---- *)

  (* `empty bp` constructs a rank-0 (`NAXIS = 0`) empty FITS array with `bitpix = bp`. *)
  val empty : bitpix -> t

  (* `fromNativeBytes {bitpix, shape, scaling, bytes}` wraps compact native-endian `bytes` without copying. *)
  val fromNativeBytes : {
    bitpix : bitpix,
    shape : int list,
    scaling : scaling,
    bytes : Word8Vector.vector
  } -> t

  (* `fromBigEndianBytes lim {bitpix, shape, scaling, bytes}` decodes wire big-endian FITS bytes into native-endian `t`. *)
  val fromBigEndianBytes : AstroError.limits -> {
    bitpix : bitpix,
    shape : int list,
    scaling : scaling,
    bytes : Word8Vector.vector
  } -> t

  (* `toBigEndianBytes a` encodes `a` as compact big-endian FITS wire bytes. *)
  val toBigEndianBytes : t -> Word8Vector.vector

  (* `fromReals2d {width, height, bitpix} f` builds a 2D `[width, height]` FITS array evaluating `f (x, y)`. *)
  val fromReals2d : {width : int, height : int, bitpix : bitpix} -> (int * int -> real) -> t

  (* `fromRealVector {shape, bitpix} v` constructs a compact FITS array from flat FITS-order `real vector` `v`. *)
  val fromRealVector : {shape : int list, bitpix : bitpix} -> real vector -> t

  (* `rawDescriptor a` exposes the underlying native-endian byte buffer, byte offset, and byte strides in O(1) for future `lib/tensor` handoff. *)
  val rawDescriptor : t -> {
    bitpix : bitpix,
    shape : int list,
    stridesBytes : int list,
    offsetBytes : int,
    bytes : Word8Vector.vector
  }

  (* ---- Indexing, Slicing & Materialization ---- *)

  (* `getPhysical (a, idx)` reads element at FITS-order coordinates `idx` (`[i1, i2, ...]`) with `BZERO`/`BSCALE` applied (`NONE` if `BLANK` or `NaN`). *)
  val getPhysical : t * int list -> real option

  (* `getPhysical2d (a, x, y)` fast-path reads 2D element `(x, y)` (returning `NaN` for `BLANK` or `NaN`). *)
  val getPhysical2d : t * int * int -> real

  (* `getRawInt64 (a, idx)` reads raw unscaled integer element at `idx` (for integer `bitpix`). *)
  val getRawInt64 : t * int list -> Int64.int

  (* `slice (a, ranges)` returns an O(1) zero-copy strided N-D sub-array view over `(start, stop, step)` axis slices. *)
  val slice : t * (int * int * int) list -> t

  (* `extractPlane2d (a, higherIdx)` returns an O(1) zero-copy 2D `[NAXIS1, NAXIS2]` plane fixed at higher-axis indices `higherIdx`. *)
  val extractPlane2d : t * int list -> t

  (* `toCompact a` returns a tightly packed copy (or `a` directly in O(1) if `isCompact a`). *)
  val toCompact : t -> t

  (* `toPhysicalReals a` materializes all elements of `a` into a flat FITS-order `real vector` (`NaN` for `BLANK`). *)
  val toPhysicalReals : t -> real vector

  (* `withScaling (sc, a)` returns an O(1) zero-copy view of `a` retagged with scaling `sc`. *)
  val withScaling : scaling * t -> t

  (* ---- Robust Image Statistics ---- *)

  (* `computeStats a` computes min, max, mean, stdDev, median, and `1.4826 * MAD` over finite non-BLANK elements. *)
  val computeStats : t -> stats

  (* `sigmaClipStats {sigmaLow, sigmaHigh, maxIters} a` computes iterative sigma-clipped `{mean, median, stdDev, count}`. *)
  val sigmaClipStats : {sigmaLow : real, sigmaHigh : real, maxIters : int} -> t -> {
    mean : real,
    median : real,
    stdDev : real,
    count : int
  }

  (* `percentiles (ps, a)` evaluates sorted percentiles `ps` (in `[0.0, 100.0]`) over finite non-BLANK samples. *)
  val percentiles : real list * t -> real list

  (* ---- Scoped Mutable Buffer ---- *)

  (* Scoped mutable native-endian N-D array builder for codecs and in-place numerical fills. *)
  structure Buffer :
  sig
    (* Mutable compact FITS array buffer. *)
    type buffer

    (* `create {bitpix, shape, scaling}` allocates a zero-initialized mutable buffer. *)
    val create : {bitpix : bitpix, shape : int list, scaling : scaling} -> buffer

    (* `withBuffer spec f` creates a buffer, invokes `f`, and freezes it into an immutable `FitsArray.t`. *)
    val withBuffer : {bitpix : bitpix, shape : int list, scaling : scaling} -> (buffer -> unit) -> t

    (* `setPhysical2d (b, x, y, v)` writes physical value `v` (applying inverse scaling) to 2D coordinate `(x, y)`. *)
    val setPhysical2d : buffer * int * int * real -> unit

    (* `setRawInt64 (b, idx, v)` writes raw unscaled integer `v` at N-D index `idx`. *)
    val setRawInt64 : buffer * int list * Int64.int -> unit

    (* `setRawReal (b, idx, v)` writes raw float `v` at N-D index `idx`. *)
    val setRawReal : buffer * int list * real -> unit

    (* `snapshot b` freezes a copy of `b` into an immutable `FitsArray.t`. *)
    val snapshot : buffer -> t
  end
end
```

### 8. `FitsTable` (`lib/astro/fits_table_sig.sml`)

```sml
(* Typed columnar FITS `TABLE` (ASCII) and `BINTABLE` (binary, including `P`/`Q`
   32-bit/64-bit variable-length heap arrays and `TDIMn` multidimensional cells)
   container with `TSCALn`/`TZEROn`/`TNULLn` metadata and `Pretty` formatting.

   Area: Science and engineering *)
signature FITS_TABLE =
sig
  (* ---- Types ---- *)

  (* FITS 4.0 scalar and array column element types (`TFORMn`). *)
  datatype col_type =
      ColLogical    (* `L`: 1-byte boolean `'T'`/`'F'` (or NUL null). *)
    | ColBit        (* `X`: packed MSB-first bit array. *)
    | ColByte       (* `B`: unsigned 8-bit byte. *)
    | ColInt16      (* `I`: signed 16-bit integer. *)
    | ColInt32      (* `J`: signed 32-bit integer. *)
    | ColInt64      (* `K`: signed 64-bit integer. *)
    | ColAscii      (* `A`: fixed-length ASCII string / character array. *)
    | ColFloat32    (* `E`: IEEE-754 binary32 float. *)
    | ColFloat64    (* `D`: IEEE-754 binary64 float. *)
    | ColComplex32  (* `C`: pair of IEEE-754 binary32 floats. *)
    | ColComplex64  (* `M`: pair of IEEE-754 binary64 floats. *)

  (* Column multiplicity: fixed repeat count (`rT`) or 32-bit `P` / 64-bit `Q` variable-length heap array. *)
  datatype repeat =
      Fixed of int      (* Fixed repeat count `r >= 0` (`1` for scalar). *)
    | VarArray32 of int (* `P`-descriptor 32-bit heap pointer with max-length hint `maxLen`. *)
    | VarArray64 of int (* `Q`-descriptor 64-bit heap pointer with max-length hint `maxLen`. *)

  (* Full FITS 4.0 column schema descriptor (`TTYPEn`, `TFORMn`, `TUNITn`, `TDIMn`, `TSCALn`, `TZEROn`, `TNULLn`, `TDISPn`). *)
  type column_spec = {
    name : string,
    colType : col_type,
    repeat : repeat,
    tdim : int list option,
    unit : string option,
    tscale : real option,
    tzero : real option,
    tnull : Int64.int option,
    tdisp : string option,
    comment : string option
  }

  (* Typed dynamic FITS cell value for generic row inspection and construction. *)
  datatype cell =
      NullCell
    | LogicalCell of bool vector
    | BitCell of bool vector
    | ByteCell of Word8Vector.vector
    | Int16Cell of int vector
    | Int32Cell of Int32.int vector
    | Int64Cell of Int64.int vector
    | AsciiCell of string
    | Float32Cell of real vector
    | Float64Cell of real vector
    | Complex32Cell of Complex.t vector
    | Complex64Cell of Complex.t vector

  (* Columnar payload paired with its `column_spec`. *)
  type column = {
    spec : column_spec,
    cells : cell vector
  }

  (* Immutable FITS table (`TABLE` or `BINTABLE`). *)
  type t

  (* ---- Construction & Metadata ---- *)

  (* `empty specs` builds a zero-row FITS table with schema `specs`. *)
  val empty : column_spec list -> t

  (* `fromColumns cols` builds a FITS table from equal-row-count columns. *)
  val fromColumns : column list -> t

  (* `nrows tbl` returns the number of rows (`NAXIS2`). *)
  val nrows : t -> int

  (* `ncols tbl` returns the number of columns (`TFIELDS`). *)
  val ncols : t -> int

  (* `schema tbl` returns the ordered list of `column_spec` descriptors. *)
  val schema : t -> column_spec list

  (* `columnIndex (tbl, name)` looks up the 0-based column index matching `name` (case-insensitive per FITS convention). *)
  val columnIndex : t * string -> int option

  (* `columnSpec (tbl, name)` returns the `column_spec` for column `name`. *)
  val columnSpec : t * string -> column_spec option

  (* ---- Typed Column & Row Accessors ---- *)

  (* `getCell (tbl, row, colName)` reads cell `(row, colName)`. *)
  val getCell : t * int * string -> cell

  (* `getColumn (tbl, colName)` returns the raw `cell vector` of column `colName`. *)
  val getColumn : t * string -> cell vector

  (* `getReals (tbl, colName)` extracts a scalar numeric column as `real option vector` with `TSCALn`/`TZEROn` applied (`NONE` for `TNULLn`/`NaN`). *)
  val getReals : t * string -> real option vector

  (* `getInt64s (tbl, colName)` extracts a scalar integer column as `Int64.int option vector` (`NONE` for `TNULLn`). *)
  val getInt64s : t * string -> Int64.int option vector

  (* `getStrings (tbl, colName)` extracts an `A`-column as trimmed `string vector`. *)
  val getStrings : t * string -> string vector

  (* `getBools (tbl, colName)` extracts a scalar `L`-column as `bool option vector`. *)
  val getBools : t * string -> bool option vector

  (* `sliceRows (tbl, start, len)` extracts contiguous rows `[start .. start + len - 1]`. *)
  val sliceRows : t * int * int -> t

  (* `filterRows pred tbl` keeps only rows where `pred rowIdx` returns `true`. *)
  val filterRows : (int -> bool) -> t -> t

  (* `selectColumns (tbl, names)` projects `tbl` onto the named subset of columns in order. *)
  val selectColumns : t * string list -> t

  (* `appendColumn (tbl, col)` appends a new equal-length column to `tbl`. *)
  val appendColumn : t * column -> t

  (* `formatTform (colType, repeat)` formats a canonical FITS `TFORMn` string (e.g. `"1D"`, `"16A"`, `"1PJ(120)"`). *)
  val formatTform : col_type * repeat -> string

  (* `parseTform text` parses a FITS `BINTABLE` `TFORMn` string into `(colType, repeat)`. *)
  val parseTform : string -> col_type * repeat

  (* `toPretty {maxRows, maxColWidth} tbl` formats `tbl` as an aligned `Pretty.doc`. *)
  val toPretty : {maxRows : int, maxColWidth : int} -> t -> unit Pretty.doc
end
```

### 9. `Fits` (`lib/astro/fits_sig.sml`)

```sml
(* Pure-SML FITS 4.0 container reader, validator, writer, tile-compression
   engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz`
   wrapper, `CHECKSUM`/`DATASUM` verifier, and lossless surgical HDU editor.

   Area: Science and engineering *)
signature FITS =
sig
  (* ---- Header Cards & Values ---- *)

  (* Typed FITS 4.0 header keyword value. *)
  datatype card_value =
      ValLogical of bool
    | ValInt of IntInf.int     (* Exact 64-bit or big integer keyword value. *)
    | ValReal of real
    | ValComplex of Complex.t
    | ValString of string      (* Supports multi-card `CONTINUE` long strings. *)
    | ValEmpty                 (* Keyword present with no value indicator or blank value. *)

  (* Single logical FITS header record (preserving raw 80-byte cards for lossless surgical re-emission). *)
  datatype card =
      KeyCard of {
        keyword : string,      (* Standard 1..8-char uppercase keyword or ESO `HIERARCH ...` key. *)
        value : card_value,
        comment : string option
      }
    | CommentCard of string    (* `COMMENT` commentary card. *)
    | HistoryCard of string    (* `HISTORY` provenance card. *)
    | BlankCard of string      (* Blank-keyword commentary card. *)

  (* Ordered immutable FITS header preserving card order, comments, and `CONTINUE` continuations. *)
  type header

  (* ---- Tile Compression Configuration ---- *)

  (* All standard FITS 4.0 Tile-Compressed Image / Table compression algorithms (`ZCMPTYPE`). *)
  datatype tile_compression =
      TileNoCompress   (* `NOCOMPRESS` *)
    | TileGzip1        (* `GZIP_1` (standard RFC 1952 gzip per tile via `lib/compress`). *)
    | TileGzip2        (* `GZIP_2` (byte-plane shuffled gzip per tile for float/int arrays). *)
    | TileRice1 of {blockSize : int, bytePix : int} (* `RICE_1` Golomb-Rice coding (`blockSize = 16|32`). *)
    | TilePlio1        (* `PLIO_1` IRAF pixel-list run-length coding. *)
    | TileHcompress1 of {scale : real, smooth : bool} (* `HCOMPRESS_1` 2D Haar wavelet + quadtree bitplane coding. *)

  (* Quantization dither method (`ZQUANTIZ`) for floating-point tile compression. *)
  datatype tile_quantize =
      QuantNone
    | QuantSubtractiveDither1 of {qLevel : real, seed : int}
    | QuantSubtractiveDither2 of {qLevel : real, seed : int}

  (* Full tile compression specification for writing `CompressedImageHdu`. *)
  type tile_config = {
    compression : tile_compression,
    tileShape : int list option, (* `ZTILEn`; defaults to row-by-row `[NAXIS1, 1, ...]`. *)
    quantize : tile_quantize
  }

  (* ---- HDUs & FITS Document ---- *)

  (* Kind of FITS Header-Data Unit. *)
  datatype hdu_kind =
      Primary
    | ImageExt
    | AsciiTableExt
    | BinTableExt
    | CompressedImageExt
    | CompressedTableExt
    | UnknownExt of string

  (* Light-weight HDU directory entry produced by O(1) `inspectSource` without decoding payloads. *)
  type hdu_summary = {
    index : int,
    kind : hdu_kind,
    extname : string option,
    extver : int option,
    header : header,
    headerOffset : IntInf.int,
    headerBytes : IntInf.int,
    dataOffset : IntInf.int,
    dataBytes : IntInf.int,
    paddedDataBytes : IntInf.int
  }

  (* Materialized FITS HDU payload. *)
  datatype hdu_data =
      NoData
    | ImageData of FitsArray.t
    | TableData of FitsTable.t
    | RawData of Word8Vector.vector

  (* Complete FITS HDU combining header metadata and payload. *)
  type hdu = {
    kind : hdu_kind,
    header : header,
    data : hdu_data
  }

  (* Complete multi-HDU FITS document (`Primary` at index 0 followed by 0 or more extensions). *)
  type document = hdu vector

  (* Decoding/validation options. *)
  type read_options = {
    limits : AstroError.limits,
    strict : bool,           (* Reject non-standard cards, unpadded blocks, or invalid `TFORM`. *)
    verifyChecksums : bool,  (* Verify `DATASUM` and `CHECKSUM` whenever present. *)
    autoGunzip : bool,       (* Transparently gunzip `.fits.gz` streams via `lib/compress`. *)
    decompressTiles : bool   (* Automatically decode `ZIMAGE` tile-compressed HDUs into `ImageData`. *)
  }

  (* Writing options. *)
  type write_options = {
    writeChecksums : bool,   (* Compute and emit `DATASUM` and `CHECKSUM` on every HDU. *)
    gzipOutput : bool        (* Wrap emitted FITS stream in RFC 1952 gzip via `lib/compress`. *)
  }

  (* ---- Header Operations ---- *)

  (* Empty FITS header. *)
  val emptyHeader : header

  (* `headerFromCards cards` constructs an immutable FITS header from `cards`. *)
  val headerFromCards : card list -> header

  (* `headerCards hdr` returns all logical cards of `hdr` in order. *)
  val headerCards : header -> card list

  (* `getCard (hdr, key)` finds the first `KeyCard` matching uppercase/HIERARCH `key`. *)
  val getCard : header * string -> (card_value * string option) option

  (* `getString (hdr, key)` extracts a trimmed string value for `key`. *)
  val getString : header * string -> string option

  (* `getInt (hdr, key)` extracts an `int` value for `key`. *)
  val getInt : header * string -> int option

  (* `getInt64 (hdr, key)` extracts an `Int64.int` value for `key`. *)
  val getInt64 : header * string -> Int64.int option

  (* `getReal (hdr, key)` extracts a `real` (coercing integer values) for `key`. *)
  val getReal : header * string -> real option

  (* `getBool (hdr, key)` extracts a logical `bool` value for `key`. *)
  val getBool : header * string -> bool option

  (* `setCard (hdr, key, value, comment)` updates `key` in place if present, or appends it. *)
  val setCard : header * string * card_value * string option -> header

  (* `addComment (hdr, text)` appends a `COMMENT` card. *)
  val addComment : header * string -> header

  (* `addHistory (hdr, text)` appends a `HISTORY` card. *)
  val addHistory : header * string -> header

  (* `removeCard (hdr, key)` deletes all cards matching `key`. *)
  val removeCard : header * string -> header

  (* ---- HDU Builders & Queries ---- *)

  (* `primaryHdu (hdr, arrOpt)` constructs a Primary HDU with optional image array `arrOpt`. *)
  val primaryHdu : header * FitsArray.t option -> hdu

  (* `imageHdu (extname, hdr, arr)` constructs an `IMAGE` extension HDU. *)
  val imageHdu : string option * header * FitsArray.t -> hdu

  (* `compressedImageHdu (extname, hdr, cfg, arr)` constructs a tile-compressed `ZIMAGE` extension HDU. *)
  val compressedImageHdu : string option * header * tile_config * FitsArray.t -> hdu

  (* `asciiTableHdu (extname, hdr, tbl)` constructs an ASCII `TABLE` extension HDU. *)
  val asciiTableHdu : string option * header * FitsTable.t -> hdu

  (* `binTableHdu (extname, hdr, tbl)` constructs a binary `BINTABLE` extension HDU. *)
  val binTableHdu : string option * header * FitsTable.t -> hdu

  (* `findHdu (doc, extname)` returns the first HDU whose `EXTNAME` matches `extname` (case-insensitive). *)
  val findHdu : document * string -> (int * hdu) option

  (* `findHduVersion (doc, extname, extver)` finds an HDU by `(EXTNAME, EXTVER)`. *)
  val findHduVersion : document * string * int -> (int * hdu) option

  (* ---- Inspection, Reading, Writing & Surgical Editing ---- *)

  (* Default lenient/observatory read options (`defaultLimits`, `autoGunzip = true`, `decompressTiles = true`). *)
  val defaultReadOptions : read_options

  (* Default write options (`writeChecksums = false`, `gzipOutput = false`). *)
  val defaultWriteOptions : write_options

  (* `inspectSource opts src` scans all HDU headers and byte offsets of `src` in O(1) payload memory. *)
  val inspectSource : read_options -> ByteSource.source -> hdu_summary vector

  (* `readHduFromSource opts (src, summary)` materializes a single HDU identified by `summary`. *)
  val readHduFromSource : read_options -> ByteSource.source * hdu_summary -> hdu

  (* `readSource opts src` parses a full FITS (or `.fits.gz`) document from `src`. *)
  val readSource : read_options -> ByteSource.source -> document

  (* `readBytes opts bytes` parses a full FITS document from an in-memory byte vector. *)
  val readBytes : read_options -> Word8Vector.vector -> document

  (* `readFile opts path` reads a FITS file from disk using `ByteSource.fromFile`. *)
  val readFile : read_options -> string -> document

  (* `writeSink opts (doc, sink)` encodes `doc` to 2,880-byte-aligned FITS blocks on `sink`. *)
  val writeSink : write_options -> document * ByteSink.sink -> unit

  (* `writeBytes opts doc` encodes `doc` into a `Word8Vector.vector`. *)
  val writeBytes : write_options -> document -> Word8Vector.vector

  (* `writeFile opts (path, doc)` writes `doc` atomically to `path`. *)
  val writeFile : write_options -> string * document -> unit

  (* `updateHeaders {opts, src, dst, transforms}` performs lossless surgical header updates:
     copies untouched HDU payload bytes verbatim via `ByteSink.copyRange` without decoding or re-encoding pixel/table payloads. *)
  val updateHeaders : {
    opts : read_options,
    src : ByteSource.source,
    dst : ByteSink.sink,
    transforms : (int * (header -> header)) list
  } -> unit

  (* ---- FITS Checksum Utilities & Pretty Printing ---- *)

  (* `datasum bytes` computes the FITS 32-bit 1's-complement data checksum (`DATASUM`). *)
  val datasum : Word8Vector.vector -> Word32.word

  (* `encodeChecksum word` encodes a 32-bit complement checksum as the standard 16-char ASCII `CHECKSUM` string. *)
  val encodeChecksum : Word32.word -> string

  (* `headerToPretty hdr` formats `hdr` as a readable `Pretty.doc`. *)
  val headerToPretty : header -> unit Pretty.doc
end
```

### 10. `FitsStream` (`lib/astro/fits_stream_sig.sml`)

```sml
(* Constant-memory $O(1)$ streaming FITS 4.0 reader and writer over
   `ByteSource.source` and `ByteSink.sink`, supporting huge multi-GB images,
   tile-compressed `ZIMAGE` streams, and multi-million-row `BINTABLE` catalogs
   within a fixed heap budget.

   Area: Science and engineering *)
signature FITS_STREAM =
sig
  (* ---- Streaming Reader ---- *)

  (* Open random-access streaming FITS reader holding only HDU header directory metadata. *)
  type reader

  (* `openReader opts src` scans HDU directory metadata from `src` in $O(1)$ data memory. *)
  val openReader : Fits.read_options -> ByteSource.source -> reader

  (* `hduCount r` returns the number of HDUs indexed in `r`. *)
  val hduCount : reader -> int

  (* `hduSummary (r, idx)` returns the `Fits.hdu_summary` for HDU `idx`. *)
  val hduSummary : reader * int -> Fits.hdu_summary

  (* `streamImageRows {reader, hduIndex, chunkRows}` invokes callback `f (startRow, chunk)` row-strip by row-strip across a 2D `IMAGE` or `ZIMAGE` HDU in $O(\text{width} \times \text{chunkRows})$ memory. *)
  val streamImageRows : {
    reader : reader,
    hduIndex : int,
    chunkRows : int
  } -> (int * FitsArray.t -> unit) -> unit

  (* `streamTableRows {reader, hduIndex, chunkRows}` invokes callback `f (startRow, chunk)` row-chunk by row-chunk across a `TABLE` or `BINTABLE` HDU in $O(\text{chunkRows})$ memory. *)
  val streamTableRows : {
    reader : reader,
    hduIndex : int,
    chunkRows : int
  } -> (int * FitsTable.t -> unit) -> unit

  (* `closeReader r` closes the underlying `ByteSource` of `r` (idempotent). *)
  val closeReader : reader -> unit

  (* ---- Streaming Writer ---- *)

  (* Sequential/seekable streaming FITS multi-HDU writer with automatic 2,880-byte block padding and incremental `DATASUM`/`CHECKSUM` accumulation. *)
  type writer

  (* Active handle for streaming pixel rows into an open `IMAGE` HDU. *)
  type image_stream

  (* Active handle for streaming table chunks into an open `BINTABLE` HDU. *)
  type table_stream

  (* `openWriter opts sink` creates a streaming FITS writer over `sink`. *)
  val openWriter : Fits.write_options -> ByteSink.sink -> writer

  (* `writePrimaryEmpty (w, hdr)` writes a header-only `NAXIS = 0` Primary HDU. *)
  val writePrimaryEmpty : writer * Fits.header -> unit

  (* `beginImage {writer, isPrimary, extname, header, bitpix, shape, scaling}` opens an `IMAGE` HDU for streaming row/slab writes. *)
  val beginImage : {
    writer : writer,
    isPrimary : bool,
    extname : string option,
    header : Fits.header,
    bitpix : FitsArray.bitpix,
    shape : int list,
    scaling : FitsArray.scaling
  } -> image_stream

  (* `writeImageChunk (s, arr)` writes the next sequential slab `arr` (matching inner axes) into `s`. *)
  val writeImageChunk : image_stream * FitsArray.t -> unit

  (* `finishImage s` pads the final 2,880-byte FITS block and backpatches `DATASUM`/`CHECKSUM` if seekable. *)
  val finishImage : image_stream -> unit

  (* `beginBinTable {writer, extname, header, schema, expectedRows}` opens a `BINTABLE` HDU for streaming row chunks (backpatching `NAXIS2` on `finishBinTable` if `expectedRows = NONE` and sink is seekable). *)
  val beginBinTable : {
    writer : writer,
    extname : string option,
    header : Fits.header,
    schema : FitsTable.column_spec list,
    expectedRows : int option
  } -> table_stream

  (* `writeTableChunk (s, tbl)` appends rows of `tbl` to `s`. *)
  val writeTableChunk : table_stream * FitsTable.t -> unit

  (* `finishBinTable s` flushes VLA heap bytes, pads to 2,880 bytes, and backpatches `NAXIS2`/`PCOUNT`/`CHECKSUM`. *)
  val finishBinTable : table_stream -> unit

  (* `closeWriter w` flushes and closes `w` (idempotent). *)
  val closeWriter : writer -> unit
end
```

### 11. `Wcs` (`lib/astro/wcs_sig.sml`)

```sml
(* Complete FITS World Coordinate System (WCS Papers I-IV): all 27 Calabretta &
   Greisen spherical projections, Paper III spectral axes, Paper IV time axes,
   Spitzer SIP / TPV / -TAB spatial distortions, alternating WCSa headers, and
   tie-point tangent-plane WCS fitting.

   Area: Science and engineering *)
signature WCS =
sig
  (* ---- Types ---- *)

  (* All 27 FITS WCS Paper II Calabretta & Greisen (2002) spherical projections:
     zenithal (`AZP`, `SZP`, `TAN`, `STG`, `SIN`, `ARC`, `ZPN`, `ZEA`, `AIR`),
     cylindrical (`CYP`, `CEA`, `CAR`, `MER`), pseudo-cylindrical (`SFL`, `PAR`,
     `MOL`, `AIT`), conic (`COP`, `COE`, `COD`, `COO`), polyconic (`BON`, `PCO`),
     quad-cube (`TSC`, `CSC`, `QSC`), and HEALPix (`HPX`, `XPH`). *)
  datatype projection =
      AZP | SZP | TAN | STG | SIN | ARC | ZPN | ZEA | AIR
    | CYP | CEA | CAR | MER
    | SFL | PAR | MOL | AIT
    | COP | COE | COD | COO
    | BON | PCO
    | TSC | CSC | QSC
    | HPX | XPH

  (* FITS WCS Paper III spectral coordinate types and non-linear algorithm codes. *)
  datatype spectral_type =
      SpecFreq | SpecWave | SpecAwav | SpecVrad | SpecVopt | SpecZopt | SpecVelo | SpecBeta

  (* Spitzer SIP polynomial distortion coefficients (`A_p_q`, `B_p_q` and optional analytical inverse `AP_p_q`, `BP_p_q`). *)
  type sip_distortion = {
    aOrder : int,
    bOrder : int,
    aCoeffs : (int * int * real) list,
    bCoeffs : (int * int * real) list,
    apOrder : int option,
    bpOrder : int option,
    apCoeffs : (int * int * real) list,
    bpCoeffs : (int * int * real) list
  }

  (* TPV / PV polynomial distortion coefficients (`PVi_m`). *)
  type tpv_distortion = {
    pv1 : (int * real) list,
    pv2 : (int * real) list
  }

  (* Spatial non-linear distortion model attached to a celestial WCS pair. *)
  datatype distortion =
      NoDistortion
    | Sip of sip_distortion
    | Tpv of tpv_distortion
    | TabLookup of {
        extName : string,
        xGrid : real vector,
        yGrid : real vector,
        dxTable : real vector,
        dyTable : real vector
      }

  (* Pixel index origin convention (`FitsOneBased` matches FITS `CRPIX` starting at `1.0`; `ZeroBased` matches 0-indexed array coordinates). *)
  datatype origin = ZeroBased | FitsOneBased

  (* Compiled immutable FITS WCS transformation object (supporting 1D..N-D mixed celestial, spectral, time, and linear axes). *)
  type t

  (* ---- Parsing, Building & Serialization ---- *)

  (* `fromFitsHeader {header, alt, docOpt}` parses WCS (primary `alt = NONE` or alternating `SOME #"A"..#"Z"`) from `header` (using `docOpt` to resolve `-TAB` / `CPDIS` lookup BINTABLE extensions). *)
  val fromFitsHeader : {
    header : Fits.header,
    alt : char option,
    docOpt : Fits.document option
  } -> t

  (* `toFitsHeader {wcs, alt}` emits canonical FITS WCS keywords (`CTYPEi`, `CRPIXi`, `CRVALi`, `CDi_j`/`PCi_j`, `PVi_m`, `SIP`, `RADESYS`, `EQUINOX`). *)
  val toFitsHeader : {wcs : t, alt : char option} -> Fits.header

  (* `makeCelestialTan spec` constructs a standard 2D tangent-plane (`TAN`) celestial WCS directly in SML. *)
  val makeCelestialTan : {
    frame : AstroFrame.frame,
    crpix : real * real,
    crvalDeg : real * real,
    cdMatrix : (real * real) * (real * real), (* `((cd1_1, cd1_2), (cd2_1, cd2_2))` in deg/pixel. *)
    distortion : distortion
  } -> t

  (* ---- Introspection ---- *)

  (* `naxis w` returns the number of pixel/world axes in `w`. *)
  val naxis : t -> int

  (* `celestialProjection w` returns the spherical projection of the celestial axis pair, if present. *)
  val celestialProjection : t -> projection option

  (* `celestialFrame w` returns the `AstroFrame.frame` of the celestial axis pair (`ICRS`, `FK5`, `Galactic`, `Ecliptic`, etc.). *)
  val celestialFrame : t -> AstroFrame.frame option

  (* `spectralType w` returns the spectral axis type of `w`, if present. *)
  val spectralType : t -> spectral_type option

  (* `timeScale w` returns the Paper IV time axis scale of `w`, if present. *)
  val timeScale : t -> AstroTime.scale option

  (* `pixelScaleArcsec w` computes local pixel scales `(scaleX, scaleY)` in arcseconds/pixel at `CRPIX`. *)
  val pixelScaleArcsec : t -> real * real

  (* `cdMatrix2d w` returns the effective 2x2 CD matrix `((cd1_1, cd1_2), (cd2_1, cd2_2))` in deg/pixel. *)
  val cdMatrix2d : t -> (real * real) * (real * real)

  (* ---- Coordinate Transformations ---- *)

  (* `pixToWorld origin w pix` transforms N-D pixel coordinates `pix` to N-D world coordinates (degrees for celestial axes, SI for spectral, JD/s for time). *)
  val pixToWorld : origin -> t -> real vector -> real vector

  (* `worldToPix origin w world` inverts N-D world coordinates back to N-D pixel coordinates. *)
  val worldToPix : origin -> t -> real vector -> real vector

  (* `pixToSky origin w (x, y)` maps 2D pixel `(x, y)` directly to a tagged `AstroFrame.sky_coord`. *)
  val pixToSky : origin -> t -> real * real -> AstroFrame.sky_coord

  (* `skyToPix origin obsCtx w coord` transforms `coord` into `w`'s celestial frame (if needed) and projects to 2D pixel `(x, y)`. *)
  val skyToPix : origin -> AstroFrame.obs_context -> t -> AstroFrame.sky_coord -> real * real

  (* `pixToTime origin w p` maps a 1D time-axis pixel coordinate directly to an `AstroTime.t`. *)
  val pixToTime : origin -> t -> real -> AstroTime.t

  (* `calcFootprint w {width, height}` returns the 4 sky corner coordinates `[BL, TL, TR, BR]` of an image of size `(width, height)`. *)
  val calcFootprint : t -> {width : int, height : int} -> AstroFrame.sky_coord list

  (* ---- Low-Level Paper II Projection Kernels & WCS Fitting ---- *)

  (* `projectNative (proj, pvParams) (phiRad, thetaRad)` evaluates Paper II native spherical `(phi, theta)` -> projection plane `(xDeg, yDeg)`. *)
  val projectNative : projection * (int * real) list -> real * real -> real * real

  (* `deprojectNative (proj, pvParams) (xDeg, yDeg)` evaluates Paper II inverse `(xDeg, yDeg)` -> native spherical `(phiRad, thetaRad)`. *)
  val deprojectNative : projection * (int * real) list -> real * real -> real * real

  (* `fitTanSip {frame, pairs, sipOrder, crpixOpt}` fits a `TAN` (and optional `SIP` polynomial of degree `sipOrder >= 2`) WCS to matched `(pixel, sky)` tie points. *)
  val fitTanSip : {
    frame : AstroFrame.frame,
    pairs : ((real * real) * AstroFrame.sky_coord) vector,
    sipOrder : int option,
    crpixOpt : (real * real) option
  } -> {
    wcs : t,
    rmsArcsec : real,
    maxResidArcsec : real
  }
end
```

### 12. `Healpix` (`lib/astro/healpix_sig.sml`)

```sml
(* Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and
   `NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region
   queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML
   Spherical Harmonic Transforms (`map2alm`, `alm2map`, `anafast`, `smoothMap`,
   `synfast`).

   Area: Science and engineering *)
signature HEALPIX =
sig
  (* ---- Types ---- *)

  (* HEALPix pixel numbering scheme. *)
  datatype ordering = Ring | Nested

  (* Exact 64-bit HEALPix pixel index (`0 <= ipix < 12 * nside^2`, valid up to `order = 29`, `nside = 536870912`). *)
  type pix = Word64.word

  (* HEALPix UNIQ index encoding `(order, nestPix)` as `4 * 4^order + nestPix` (IVOA MOC standard). *)
  type uniq = Word64.word

  (* Resolution-combining rule for `udGrade`. *)
  datatype grade_mode =
      GradeMean (* Intensive quantity (temperature, surface brightness): preserve mean. *)
    | GradeSum  (* Extensive quantity (counts, flux per pixel): preserve integral sum. *)

  (* Sentinel value for unseen pixels in HEALPix maps (`-1.6375e30`). *)
  val unseen : real

  (* Maximum supported HEALPix order (`29`, `nside = 2^29`). *)
  val maxOrder : int

  (* ---- Resolution & Pixel Geometry ---- *)

  (* `orderToNside order` returns `2^order` for `0 <= order <= 29`. *)
  val orderToNside : int -> Int64.int

  (* `nsideToOrder nside` returns `SOME order` iff `nside` is a power of two in `[1 .. 2^29]`. *)
  val nsideToOrder : Int64.int -> int option

  (* `nsideToNpix nside` returns `12 * nside^2` as a `Word64.word`. *)
  val nsideToNpix : Int64.int -> Word64.word

  (* `nsideToPixAreaSr nside` returns the exact equal-area pixel solid angle `4*pi / (12 * nside^2)` in steradians. *)
  val nsideToPixAreaSr : Int64.int -> real

  (* `nsideToResolutionRad nside` returns the characteristic angular pixel width `sqrt(pixelArea)` in radians. *)
  val nsideToResolutionRad : Int64.int -> real

  (* ---- Coordinate <-> Pixel & Scheme Conversions ---- *)

  (* `ang2pix (ord, nside) {theta, phi}` maps colatitude `theta in [0, pi]` and longitude `phi` (radians) to pixel index. *)
  val ang2pix : ordering * Int64.int -> {theta : real, phi : real} -> pix

  (* `pix2ang (ord, nside) p` returns pixel center `{theta, phi}` in radians. *)
  val pix2ang : ordering * Int64.int -> pix -> {theta : real, phi : real}

  (* `lonLat2pix (ord, nside) {lon, lat}` maps astronomical `(lon, lat)` angles directly to pixel index. *)
  val lonLat2pix : ordering * Int64.int -> {lon : AstroConst.angle, lat : AstroConst.angle} -> pix

  (* `pix2lonLat (ord, nside) p` returns astronomical pixel center `{lon, lat}`. *)
  val pix2lonLat : ordering * Int64.int -> pix -> {lon : AstroConst.angle, lat : AstroConst.angle}

  (* `vec2pix (ord, nside) v` maps 3D Cartesian direction `v` directly to pixel index. *)
  val vec2pix : ordering * Int64.int -> AstroConst.vec3 -> pix

  (* `pix2vec (ord, nside) p` returns the unit 3D Cartesian vector at the center of pixel `p`. *)
  val pix2vec : ordering * Int64.int -> pix -> AstroConst.vec3

  (* `nest2ring nside p` converts a `Nested` pixel index to `Ring` (requires power-of-two `nside`). *)
  val nest2ring : Int64.int -> pix -> pix

  (* `ring2nest nside p` converts a `Ring` pixel index to `Nested` (requires power-of-two `nside`). *)
  val ring2nest : Int64.int -> pix -> pix

  (* `toUniq (order, nestPix)` encodes `(order, nestPix)` as an IVOA UNIQ integer. *)
  val toUniq : int * pix -> uniq

  (* `fromUniq u` decodes an IVOA UNIQ integer into `(order, nestPix)`. *)
  val fromUniq : uniq -> int * pix

  (* ---- Neighbors, Boundaries, Interpolation & Region Queries ---- *)

  (* `neighbors (ord, nside) p` returns the 8 compass neighbors `[SW, W, NW, N, NE, E, SE, S]` (`NONE` where only 7 exist at polar/equatorial corners). *)
  val neighbors : ordering * Int64.int -> pix -> pix option vector

  (* `boundaries (ord, nside) {pix, step}` returns `4 * step` unit vectors tracing the boundary of pixel `pix`. *)
  val boundaries : ordering * Int64.int -> {pix : pix, step : int} -> AstroConst.vec3 vector

  (* `getInterpWeights (ord, nside) {theta, phi}` returns the 4 surrounding pixel indices and bilinear interpolation weights summing to `1.0`. *)
  val getInterpWeights : ordering * Int64.int -> {theta : real, phi : real} -> (pix * real) vector

  (* `interpolate (ord, nside, map) {theta, phi}` evaluates bilinear interpolation of `map` at `(theta, phi)`. *)
  val interpolate : ordering * Int64.int * real vector -> {theta : real, phi : real} -> real

  (* `queryDisc (ord, nside) {center, radiusRad, inclusive}` returns all pixels whose centers (or overlap if `inclusive`) lie within `radiusRad` of unit vector `center`. *)
  val queryDisc : ordering * Int64.int -> {center : AstroConst.vec3, radiusRad : real, inclusive : bool} -> pix vector

  (* `queryPolygon (ord, nside) {vertices, inclusive}` returns all pixels inside the convex spherical polygon `vertices`. *)
  val queryPolygon : ordering * Int64.int -> {vertices : AstroConst.vec3 vector, inclusive : bool} -> pix vector

  (* `queryStrip (ord, nside) {theta1, theta2, inclusive}` returns all pixels in colatitude band `[theta1, theta2]`. *)
  val queryStrip : ordering * Int64.int -> {theta1 : real, theta2 : real, inclusive : bool} -> pix vector

  (* `udGrade {fromOrd, fromNside, toOrd, toNside, mode} map` upgrades or downgrades resolution and ordering of `map`. *)
  val udGrade : {
    fromOrd : ordering,
    fromNside : Int64.int,
    toOrd : ordering,
    toNside : Int64.int,
    mode : grade_mode
  } -> real vector -> real vector

  (* ---- FITS HEALPix Map I/O ---- *)

  (* Parsed FITS HEALPix map HDU containing one or more columns (e.g. intensity `I` or Stokes `I, Q, U`). *)
  type fits_map = {
    ordering : ordering,
    nside : Int64.int,
    coordsys : string option, (* `"G"` Galactic, `"C"` Celestial/ICRS, `"E"` Ecliptic. *)
    columns : (string * real vector) list
  }

  (* `readFitsMap hdu` decodes a standard FITS HEALPix `BINTABLE` HDU (`IMPLICIT` or `EXPLICIT` indexing). *)
  val readFitsMap : Fits.hdu -> fits_map

  (* `writeFitsMap m` encodes `m` as a standard FITS HEALPix `BINTABLE` HDU with `PIXTYPE=HEALPIX`, `ORDERING`, `NSIDE`, `COORDSYS`. *)
  val writeFitsMap : fits_map -> Fits.hdu

  (* ---- Pure-SML Spherical Harmonic Transforms (SHT) ---- *)

  (* Spherical harmonic coefficients `a_{l,m}` (`0 <= m <= l <= lmax`, triangular packed for real-valued scalar maps). *)
  type alm

  (* `almLmax a` returns the band-limit `lmax` of `a`. *)
  val almLmax : alm -> int

  (* `almGet (a, l, m)` reads complex harmonic coefficient `a_{l,m}` (`0 <= m <= l <= lmax`). *)
  val almGet : alm * int * int -> Complex.t

  (* `almFromFn {lmax} f` builds `alm` by evaluating `f (l, m)` for `0 <= m <= l <= lmax`. *)
  val almFromFn : {lmax : int} -> (int * int -> Complex.t) -> alm

  (* `map2alm {nside, lmax, iter} ringMap` computes spherical harmonic transform `a_{l,m}` of a `Ring`-ordered scalar map using isolatitude 1D real FFT and associated Legendre recurrences (`iter` Jacobi refinement passes). *)
  val map2alm : {nside : Int64.int, lmax : int, iter : int} -> real vector -> alm

  (* `alm2map {nside} a` synthesizes a `Ring`-ordered HEALPix scalar map from `a`. *)
  val alm2map : {nside : Int64.int} -> alm -> real vector

  (* `alm2cl a` computes the auto angular power spectrum `C_l = (1 / (2l+1)) * sum_{m=-l}^l |a_{l,m}|^2` for `l = 0..lmax`. *)
  val alm2cl : alm -> real vector

  (* `alm2clCross (a, b)` computes the cross angular power spectrum `C_l^{AB}` between `a` and `b`. *)
  val alm2clCross : alm * alm -> real vector

  (* `anafast {nside, lmax, iter} ringMap` computes `C_l` directly from a `Ring`-ordered map. *)
  val anafast : {nside : Int64.int, lmax : int, iter : int} -> real vector -> real vector

  (* `smoothAlm {fwhmRad} a` multiplies each `a_{l,m}` by the Gaussian beam window `exp(-0.5 * l*(l+1) * sigma^2)`. *)
  val smoothAlm : {fwhmRad : real} -> alm -> alm

  (* `smoothMap {nside, lmax, fwhmRad, iter} ringMap` applies Gaussian beam smoothing on the sphere. *)
  val smoothMap : {nside : Int64.int, lmax : int, fwhmRad : real, iter : int} -> real vector -> real vector

  (* `synfast {nside, cl, fwhmRadOpt} rng` synthesizes an isotropic Gaussian random sky realization from power spectrum `cl` using `lib/random`. *)
  val synfast : {nside : Int64.int, cl : real vector, fwhmRadOpt : real option} -> Random.gen -> real vector * Random.gen
end
```

### 13. `AstroMoc` (`lib/astro/astro_moc_sig.sml`)

```sml
(* IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and
   space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and
   lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` (`Fits`) codecs.

   Area: Science and engineering *)
signature ASTRO_MOC =
sig
  (* ---- Types ---- *)

  (* Canonical Spatial MOC (`SMOC`) stored as sorted disjoint half-open order-29 HEALPix `NESTED` intervals `[lo, hi)`. *)
  type smoc

  (* Canonical Temporal MOC (`TMOC`) stored as sorted disjoint half-open order-61 microsecond-JD intervals `[lo, hi)`. *)
  type tmoc

  (* Canonical 2D Space-Time MOC (`STMOC`) pairing temporal coverage ranges with spatial `SMOC` footprints. *)
  type stmoc

  (* ---- Spatial MOC (SMOC) Construction & Set Algebra ---- *)

  (* Empty SMOC at order `0`. *)
  val emptySmoc : smoc

  (* Full-sky SMOC covering `4*pi` steradians. *)
  val fullSkySmoc : smoc

  (* `smocFromCells {maxOrder, cells}` builds a normalized SMOC from `(order, nestPix)` cell pairs. *)
  val smocFromCells : {maxOrder : int, cells : (int * Healpix.pix) vector} -> smoc

  (* `smocFromUniqs lim uniqs` builds a normalized SMOC from IVOA UNIQ cell identifiers. *)
  val smocFromUniqs : AstroError.limits -> Healpix.uniq vector -> smoc

  (* `smocFromCone {order, lon, lat, radius}` covers the spherical disc around `(lon, lat)` at resolution `order`. *)
  val smocFromCone : {order : int, lon : AstroConst.angle, lat : AstroConst.angle, radius : AstroConst.angle} -> smoc

  (* `smocFromPolygon {order, vertices}` covers the convex spherical polygon `vertices` at resolution `order`. *)
  val smocFromPolygon : {order : int, vertices : AstroConst.vec3 vector} -> smoc

  (* `smocMaxOrder m` returns the deepest HEALPix order represented in `m`. *)
  val smocMaxOrder : smoc -> int

  (* `smocSkyFraction m` returns the covered fraction of the full sphere in `[0.0, 1.0]`. *)
  val smocSkyFraction : smoc -> real

  (* `smocContains (m, {lon, lat})` tests point membership in `O(log n)` binary search. *)
  val smocContains : smoc * {lon : AstroConst.angle, lat : AstroConst.angle} -> bool

  (* `smocUnion (a, b)` returns the exact set union `a U b` in `O(n + m)`. *)
  val smocUnion : smoc * smoc -> smoc

  (* `smocIntersection (a, b)` returns the exact set intersection of `a` and `b` in `O(n + m)`. *)
  val smocIntersection : smoc * smoc -> smoc

  (* `smocDifference (a, b)` returns the exact set difference `a \ b` in `O(n + m)`. *)
  val smocDifference : smoc * smoc -> smoc

  (* `smocSymmetricDiff (a, b)` returns `(a \ b) U (b \ a)`. *)
  val smocSymmetricDiff : smoc * smoc -> smoc

  (* `smocComplement m` returns the full-sky complement of `m`. *)
  val smocComplement : smoc -> smoc

  (* `smocDegrade (newOrder, m)` degrades `m` to coarser maximum order `newOrder` (superset coverage). *)
  val smocDegrade : int * smoc -> smoc

  (* `smocToUniqs m` decomposes `m` into its minimal canonical sorted vector of IVOA UNIQ cells. *)
  val smocToUniqs : smoc -> Healpix.uniq vector

  (* ---- Temporal MOC (TMOC) & Space-Time MOC (STMOC) ---- *)

  (* Empty TMOC. *)
  val emptyTmoc : tmoc

  (* `tmocFromIntervals {order, intervals}` constructs a TMOC from `(start, stop)` TCB/JD intervals at order `0..61`. *)
  val tmocFromIntervals : {order : int, intervals : (AstroTime.t * AstroTime.t) list} -> tmoc

  (* `tmocContains (m, tm)` tests whether instant `tm` lies in `m`. *)
  val tmocContains : tmoc * AstroTime.t -> bool

  (* `tmocUnion (a, b)` returns `a U b`. *)
  val tmocUnion : tmoc * tmoc -> tmoc

  (* `tmocIntersection (a, b)` returns the set intersection of `a` and `b`. *)
  val tmocIntersection : tmoc * tmoc -> tmoc

  (* `tmocDifference (a, b)` returns `a \ b`. *)
  val tmocDifference : tmoc * tmoc -> tmoc

  (* `stmocFromPairs pairs` constructs an STMOC from `(tmoc, smoc)` space-time coverage pairs. *)
  val stmocFromPairs : (tmoc * smoc) list -> stmoc

  (* `stmocQuerySpace (st, tm)` returns the union of all spatial `smoc` footprints active at time `tm`. *)
  val stmocQuerySpace : stmoc * AstroTime.t -> smoc

  (* `stmocQueryTime (st, pt)` returns the union of all temporal `tmoc` intervals covering sky point `pt`. *)
  val stmocQueryTime : stmoc * {lon : AstroConst.angle, lat : AstroConst.angle} -> tmoc

  (* `stmocUnion (a, b)` returns the space-time union of `a` and `b`. *)
  val stmocUnion : stmoc * stmoc -> stmoc

  (* `stmocIntersection (a, b)` returns the space-time intersection of `a` and `b`. *)
  val stmocIntersection : stmoc * stmoc -> stmoc

  (* ---- IVOA MOC 2.0 Codecs (ASCII, JSON, FITS) ---- *)

  (* `smocFromAscii lim text` parses an IVOA MOC 2.0 ASCII SMOC string (e.g. `"1/1-2 4 2/12-14"`). *)
  val smocFromAscii : AstroError.limits -> string -> smoc

  (* `smocToAscii m` serializes `m` as canonical IVOA MOC 2.0 ASCII. *)
  val smocToAscii : smoc -> string

  (* `smocFromJson lim v` parses an IVOA MOC 2.0 JSON object via `lib/json`. *)
  val smocFromJson : AstroError.limits -> Json.value -> smoc

  (* `smocToJson m` serializes `m` as an IVOA MOC 2.0 `Json.value`. *)
  val smocToJson : smoc -> Json.value

  (* `smocFromFits hdu` decodes an IVOA MOC 2.0 FITS `BINTABLE` (`NUNIQ` column). *)
  val smocFromFits : Fits.hdu -> smoc

  (* `smocToFits m` encodes `m` as an IVOA MOC 2.0 FITS `BINTABLE` HDU. *)
  val smocToFits : smoc -> Fits.hdu

  (* `tmocFromAscii lim text` parses an IVOA MOC 2.0 ASCII TMOC (`"t..."`). *)
  val tmocFromAscii : AstroError.limits -> string -> tmoc

  (* `tmocToAscii m` serializes `m` as IVOA MOC 2.0 ASCII TMOC. *)
  val tmocToAscii : tmoc -> string
end
```

### 14. `AstroCosmo` (`lib/astro/astro_cosmo_sig.sml`)

```sml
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
```

### 15. `AstroSpec` (`lib/astro/astro_spec_sig.sml`)

```sml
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

  (* `barycentricVelCorr prov obsCtx target` computes the observer's barycentric velocity correction (m/s) toward `target` (matching `astropy` cm/s precision). *)
  val barycentricVelCorr : AstroEphem.provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* `heliocentricVelCorr prov obsCtx target` computes the observer's heliocentric velocity correction (m/s) toward `target`. *)
  val heliocentricVelCorr : AstroEphem.provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* `barycentricTimeCorr prov obsCtx target` computes light-travel time offset `(BJD_TDB - JD_TDB)` in seconds toward `target`. *)
  val barycentricTimeCorr : AstroEphem.provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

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
```

### 16. `AstroVo` (`lib/astro/astro_vo_sig.sml`)

```sml
(* IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer
   (`TABLEDATA`, `BINARY`, `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel
   region codecs & point-in-region tests, and spherical KD-tree / HEALPix
   catalog cone-search and cross-matching.

   Area: Science and engineering *)
signature ASTRO_VO =
sig
  (* ---- IVOA VOTable 1.4 / 1.5 ---- *)

  (* VOTable data serialization encoding. *)
  datatype votable_encoding =
      VoTableData (* Inline XML `<TR><TD>...</TD></TR>` cells. *)
    | VoBinary    (* Base64-encoded big-endian `<BINARY>` stream. *)
    | VoBinary2   (* Base64-encoded `<BINARY2>` stream with per-row null bitmask. *)

  (* VOTable `<FIELD>` column metadata (`name`, `datatype`, `arraysize`, `ucd`, `utype`, `unit`, `xtype`). *)
  type votable_field = {
    id : string option,
    name : string,
    datatypeName : string, (* `"boolean"`, `"bit"`, `"unsignedByte"`, `"short"`, `"int"`, `"long"`, `"char"`, `"unicodeChar"`, `"float"`, `"double"`, `"floatComplex"`, `"doubleComplex"`. *)
    arraysize : string option,
    unit : string option,
    ucd : string option,
    utype : string option,
    xtype : string option,
    description : string option
  }

  (* VOTable `<COOSYS>` coordinate-system metadata element. *)
  type votable_coosys = {
    id : string,
    system : string,       (* e.g. `"ICRS"`, `"eq_FK5"`, `"galactic"`. *)
    equinox : string option,
    epoch : string option
  }

  (* Single parsed VOTable `<TABLE>` combining VO metadata with a columnar `FitsTable.t` payload. *)
  type votable_table = {
    id : string option,
    name : string option,
    description : string option,
    fields : votable_field list,
    coosys : votable_coosys list,
    data : FitsTable.t
  }

  (* Complete VOTable XML document containing one or more `<RESOURCE>` tables. *)
  type votable_doc = {
    version : string,
    description : string option,
    tables : votable_table list
  }

  (* `parseVotable lim doc` parses an IVOA VOTable 1.4/1.5 `Xml.document` (`TABLEDATA`, `BINARY`, or `BINARY2`). *)
  val parseVotable : AstroError.limits -> Xml.document -> votable_doc

  (* `parseVotableString lim xmlText` parses UTF-8 VOTable XML text via `lib/xml`. *)
  val parseVotableString : AstroError.limits -> string -> votable_doc

  (* `toVotableXml enc doc` serializes `doc` as a valid IVOA VOTable 1.4 `Xml.document` using encoding `enc`. *)
  val toVotableXml : votable_encoding -> votable_doc -> Xml.document

  (* `fromFitsTable {name, coosys, table}` wraps a `FitsTable.t` into a single-table `votable_table`. *)
  val fromFitsTable : {name : string option, coosys : votable_coosys list, table : FitsTable.t} -> votable_table

  (* ---- DS9 & CRTF Astronomical Regions ---- *)

  (* Region coordinate system tag. *)
  datatype region_coord_sys =
      RegionPixel
    | RegionSky of AstroFrame.frame

  (* 2D geometric shape in pixel or sky coordinates (angles in degrees for sky, pixels for pixel coords). *)
  datatype region_shape =
      RegCircle of {cx : real, cy : real, radius : real}
    | RegEllipse of {cx : real, cy : real, semiMajor : real, semiMinor : real, angleDeg : real}
    | RegBox of {cx : real, cy : real, width : real, height : real, angleDeg : real}
    | RegPolygon of (real * real) list
    | RegAnnulus of {cx : real, cy : real, innerRadius : real, outerRadius : real}
    | RegPoint of {x : real, y : real}
    | RegLine of {x1 : real, y1 : real, x2 : real, y2 : real}
    | RegText of {x : real, y : real, label : string}

  (* Single DS9 / CRTF region item with inclusion/exclusion flag and visual metadata. *)
  type region = {
    coordSys : region_coord_sys,
    shape : region_shape,
    includeRegion : bool,
    color : string option,
    label : string option,
    tag : string option
  }

  (* `parseDs9Regions text` parses a SAOImageDS9 `.reg` file into typed regions. *)
  val parseDs9Regions : string -> region list

  (* `formatDs9Regions regs` formats `regs` as a canonical DS9 `.reg` file string. *)
  val formatDs9Regions : region list -> string

  (* `parseCrtfRegions text` parses a CASA Region Text Format (`.crtf`) file into typed regions. *)
  val parseCrtfRegions : string -> region list

  (* `formatCrtfRegions regs` formats `regs` as a canonical CRTF `.crtf` string. *)
  val formatCrtfRegions : region list -> string

  (* `regionContainsPixel (wcsOpt, reg) (x, y)` tests whether pixel `(x, y)` lies inside `reg` (projecting sky regions through `wcsOpt`). *)
  val regionContainsPixel : Wcs.t option * region -> real * real -> bool

  (* `regionContainsSky (obsCtx, reg) coord` tests whether celestial `coord` lies inside sky region `reg`. *)
  val regionContainsSky : AstroFrame.obs_context * region -> AstroFrame.sky_coord -> bool

  (* ---- Spherical Spatial Index, Cone Search & Catalog Cross-Matching ---- *)

  (* Immutable 3D unit-sphere KD-tree indexing an arbitrary payload catalog `'a`. *)
  type 'a sky_index

  (* Single cross-match pair result between catalog A index `idxA` and catalog B index `idxB`. *)
  type cross_match = {
    idxA : int,
    idxB : int,
    sepRad : real
  }

  (* `buildSkyIndex entries` builds a balanced 3D spherical KD-tree from `(icrsCoord, payload)` vector entries. *)
  val buildSkyIndex : (AstroFrame.sky_coord * 'a) vector -> 'a sky_index

  (* `coneSearch index {center, radius}` returns all `(idx, sepRad, payload)` within angular `radius` of `center`, sorted by ascending separation. *)
  val coneSearch : 'a sky_index -> {center : AstroFrame.sky_coord, radius : AstroConst.angle} -> (int * real * 'a) list

  (* `nearestK index {center, k}` returns the `k` nearest catalog entries to `center`. *)
  val nearestK : 'a sky_index -> {center : AstroFrame.sky_coord, k : int} -> (int * real * 'a) list

  (* `crossMatch {catA, catB, maxSep}` matches each source in `catA` to its nearest neighbor in `catB` within `maxSep`. *)
  val crossMatch : {
    catA : AstroFrame.sky_coord vector,
    catB : AstroFrame.sky_coord vector,
    maxSep : AstroConst.angle
  } -> cross_match vector
end
```

### 17. `AstroPhot` (`lib/astro/astro_phot_sig.sml`)

```sml
(* 2D astronomical image analysis: SEP/SExtractor bicubic mesh background & RMS
   estimation, DAOStarFinder matched-filter & deblended segmentation source
   detection, exact analytical circular/elliptical aperture photometry, and
   Gaussian/Moffat/empirical ePSF photometry via `lib/math` `Optimize`.

   Area: Science and engineering *)
signature ASTRO_PHOT =
sig
  (* ---- Background & Noise Estimation ---- *)

  (* Configuration for SEP/SExtractor-style 2D sigma-clipped mesh background modeling. *)
  type bg_config = {
    boxWidth : int,       (* Mesh cell width in pixels (e.g. `64`). *)
    boxHeight : int,      (* Mesh cell height in pixels (e.g. `64`). *)
    filterWidth : int,    (* Median filter kernel width over mesh cells (odd, e.g. `3`). *)
    filterHeight : int,   (* Median filter kernel height over mesh cells (odd, e.g. `3`). *)
    sigmaClip : real,     (* Iterative sigma-clipping threshold (e.g. `3.0`). *)
    maxIters : int        (* Maximum sigma-clipping iterations (e.g. `5`). *)
  }

  (* Estimated 2D smooth background and background-RMS maps alongside global scalars. *)
  type background = {
    backMap : FitsArray.t, (* 2D `F64` smooth bicubic background image matching input shape. *)
    rmsMap : FitsArray.t,  (* 2D `F64` smooth background RMS noise map. *)
    globalBack : real,
    globalRms : real
  }

  (* Default SEP-like background config (`64x64` box, `3x3` median filter, `3.0 sigma`). *)
  val defaultBgConfig : bg_config

  (* `estimateBackground cfg {image, maskOpt}` estimates smooth 2D sky background and RMS maps (`maskOpt`: non-zero pixels masked out). *)
  val estimateBackground : bg_config -> {
    image : FitsArray.t,
    maskOpt : FitsArray.t option
  } -> background

  (* `subtractBackground (image, bg)` returns `image - #backMap bg` as a 2D `F64` `FitsArray.t`. *)
  val subtractBackground : FitsArray.t * background -> FitsArray.t

  (* ---- Source Detection & Deblending ---- *)

  (* Detected 2D astronomical source with centroid, shape moments, flux, and quality diagnostics. *)
  type source = {
    id : int,
    x : real,             (* 0-based centroid X coordinate. *)
    y : real,             (* 0-based centroid Y coordinate. *)
    flux : real,          (* Integrated/isophotal source flux. *)
    peak : real,          (* Peak background-subtracted pixel value. *)
    fwhm : real,          (* Estimated circular FWHM in pixels. *)
    semiMajor : real,     (* Second-moment semi-major axis `a` in pixels. *)
    semiMinor : real,     (* Second-moment semi-minor axis `b` in pixels. *)
    thetaRad : real,      (* Position angle in radians (CCW from `+X`). *)
    kronRadius : real,    (* Kron first-moment radius in units of `(a, b)`. *)
    sharpness : real,     (* DAO sharpness statistic (or `0.0` for segmentation). *)
    roundness : real,     (* Ellipticity / DAO roundness statistic. *)
    npix : int,           (* Number of pixels in segment/footprint. *)
    flags : Word32.word   (* Bitmask: edge truncation, blended, saturated, masked pixel. *)
  }

  (* Configuration for DAOStarFinder 2D Gaussian matched-filter point-source detection. *)
  type dao_config = {
    fwhm : real,
    threshold : real,
    sharpLo : real,
    sharpHi : real,
    roundLo : real,
    roundHi : real,
    excludeBorder : bool,
    limits : AstroError.limits
  }

  (* Configuration for SExtractor-style segmentation and multi-threshold saddle deblending. *)
  type seg_config = {
    threshold : real,     (* Per-pixel detection threshold above background (or sigma if `rmsMap` supplied). *)
    minArea : int,        (* Minimum connected pixel count (e.g. `5`). *)
    connectivity : int,   (* `4` or `8` pixel connectivity. *)
    deblendLevels : int,  (* Multi-threshold saddle levels (`0` disables deblending; default `32`). *)
    deblendContrast : real, (* Minimum flux fraction for split child source (e.g. `0.005`). *)
    limits : AstroError.limits
  }

  (* `daoStarFind cfg {image, maskOpt}` detects point sources in background-subtracted 2D `image` via matched Gaussian convolution. *)
  val daoStarFind : dao_config -> {
    image : FitsArray.t,
    maskOpt : FitsArray.t option
  } -> source vector

  (* `detectSources cfg {image, rmsOpt, maskOpt}` extracts and deblends extended and point sources, returning `(sources, segMapI32)`. *)
  val detectSources : seg_config -> {
    image : FitsArray.t,
    rmsOpt : FitsArray.t option,
    maskOpt : FitsArray.t option
  } -> {sources : source vector, segMap : FitsArray.t}

  (* ---- Exact Analytical & Subpixel Aperture Photometry ---- *)

  (* Pixel-aperture geometric overlap evaluation mode. *)
  datatype overlap_mode =
      Exact          (* Exact analytical circle/ellipse-square polygon intersection (photutils/SEP exact). *)
    | Subpixel of int (* `n x n` deterministic subpixel oversampling grid. *)
    | Center         (* Fast binary pixel-center inclusion test. *)

  (* Aperture shape centered at 0-based `(x, y)`. *)
  datatype aperture =
      CircleAp of {x : real, y : real, r : real}
    | EllipseAp of {x : real, y : real, a : real, b : real, thetaRad : real}
    | CircularAnnulus of {x : real, y : real, rIn : real, rOut : real}
    | EllipticalAnnulus of {x : real, y : real, aIn : real, aOut : real, bOut : real, thetaRad : real}

  (* Single aperture photometry measurement with propagated uncertainty. *)
  type aperture_result = {
    flux : real,
    fluxErr : real option,
    area : real,
    localSkyPerPix : real option,
    hasMasked : bool
  }

  (* `aperturePhotometry cfg {image, errorOpt, maskOpt, apertures}` measures flux across `apertures` (with optional Poisson/read-noise `errorOpt`). *)
  val aperturePhotometry : {
    mode : overlap_mode,
    annulusOpt : aperture option vector option (* Optional paired local sky annulus per aperture. *)
  } -> {
    image : FitsArray.t,
    errorOpt : FitsArray.t option,
    maskOpt : FitsArray.t option,
    apertures : aperture vector
  } -> aperture_result vector

  (* ---- Analytical PSF & Empirical ePSF Photometry ---- *)

  (* Analytical 2D point-spread function profile family. *)
  datatype psf_model =
      Gaussian2d of {sigmaX : real, sigmaY : real, thetaRad : real}
    | Moffat2d of {alpha : real, beta : real, ellip : real, thetaRad : real}

  (* Empirical oversampled 2D PSF model constructed from isolated bright stars. *)
  type epsf

  (* Fitted PSF photometry output for one star (including crowded-field group fits). *)
  type psf_fit = {
    x : real,
    y : real,
    flux : real,
    fluxErr : real,
    background : real,
    chi2Reduced : real,
    converged : bool
  }

  (* `fitPsfStar {model, fitBoxSize, gainOpt} {image, errorOpt, initX, initY}` fits an analytical 2D Gaussian or Moffat PSF via Levenberg-Marquardt. *)
  val fitPsfStar : {
    model : psf_model,
    fitBoxSize : int,
    gainOpt : real option
  } -> {
    image : FitsArray.t,
    errorOpt : FitsArray.t option,
    initX : real,
    initY : real
  } -> psf_fit

  (* `buildEpsf {cutoutSize, oversample, maxIters} {image, stars}` constructs a normalized empirical ePSF from isolated stars. *)
  val buildEpsf : {
    cutoutSize : int,
    oversample : int,
    maxIters : int
  } -> {
    image : FitsArray.t,
    stars : (real * real) vector
  } -> epsf

  (* `evalEpsf (e, dx, dy)` evaluates empirical PSF `e` at offset `(dx, dy)` pixels from star center. *)
  val evalEpsf : epsf * real * real -> real

  (* `fitEpsfGroup {epsf, fitRadius, groupRadius} {image, errorOpt, stars}` simultaneously fits overlapping stars in crowded fields. *)
  val fitEpsfGroup : {
    epsf : epsf,
    fitRadius : real,
    groupRadius : real
  } -> {
    image : FitsArray.t,
    errorOpt : FitsArray.t option,
    stars : (real * real) vector
  } -> psf_fit vector

  (* `sourcesToFitsTable srcs` converts detected `source vector` into a standard `FitsTable.t`. *)
  val sourcesToFitsTable : source vector -> FitsTable.t
end
```

### 18. `AstroSolve` (`lib/astro/astro_solve_sig.sml`)

```sml
(* Blind geometric-asterism astronomical plate solving: Lang et al. (2010)
   4-star quad hash index builder & FITS-BINTABLE codec, Groth (1986) 3-star
   triangle similarity fallback, read-only upstream `astrometry.net` FITS index
   loader (`index-41xx`/`index-52xx`), Bayesian log-odds verification, and
   iterative `TAN` + `SIP` WCS fitting.

   Area: Science and engineering *)
signature ASTRO_SOLVE =
sig
  (* ---- Types ---- *)

  (* Reference star catalog entry used to build a quad/triangle asterism index. *)
  type catalog_star = {
    id : Int64.int,
    raDeg : real,
    decDeg : real,
    mag : real
  }

  (* Detected image star centroid and brightness used as plate-solve input. *)
  type image_star = {
    x : real,
    y : real,
    flux : real
  }

  (* Loaded multi-scale geometric-asterism star index (either Rune native FITS-BINTABLE quad index or upstream `astrometry.net` `index-*.fits`). *)
  type quad_index

  (* Metadata summary of an indexed star-quad database. *)
  type index_info = {
    name : string,
    format : string,        (* `"rune-quad-v1"` or `"astrometry.net"`. *)
    healpixNside : int,
    scaleLoArcmin : real,
    scaleHiArcmin : real,
    starCount : int,
    quadCount : int
  }

  (* Configuration for building a Rune multi-scale HEALPix 4-star quad index from a star catalog. *)
  type build_config = {
    name : string,
    healpixNside : int,
    scaleLoArcmin : real,
    scaleHiArcmin : real,
    maxStarsPerCell : int,
    maxQuadsPerCell : int,
    limits : AstroError.limits
  }

  (* Configuration for blind plate solving (`solve`). *)
  type solve_config = {
    imageWidth : int,
    imageHeight : int,
    scaleLoArcsecPix : real option, (* Optional lower bound on pixel scale (arcsec/pixel). *)
    scaleHiArcsecPix : real option, (* Optional upper bound on pixel scale (arcsec/pixel). *)
    centerHintOpt : {center : AstroFrame.sky_coord, radius : AstroConst.angle} option,
    sipOrder : int option,          (* Fit `SIP` distortion of order `2..4` after initial `TAN` lock. *)
    matchTolPix : real,             (* Pixel match tolerance for verification (default `2.5`). *)
    logOddsThreshold : real,        (* Minimum Bayesian log-odds to accept solution (default `20.0`). *)
    maxImageStars : int,            (* Brightest detected stars considered (default `120`). *)
    enableTriangleFallback : bool,  (* Fall back to Groth (1986) 3-star triangles on sparse fields. *)
    limits : AstroError.limits
  }

  (* Matched pair of image star and reference catalog star from a verified plate solve. *)
  type star_match = {
    imageIdx : int,
    catalogStar : catalog_star,
    predictedX : real,
    predictedY : real,
    residPix : real
  }

  (* Verified blind plate-solve solution. *)
  type solve_result = {
    wcs : Wcs.t,
    logOdds : real,
    pixelScaleArcsec : real,
    parityFlipped : bool,
    rmsArcsec : real,
    matchedStars : star_match vector
  }

  (* ---- Index Building, Native Codec & Upstream `astrometry.net` Loader ---- *)

  (* `buildIndex cfg stars` builds a HEALPix-tiled 4-star geometric-hash quad index from catalog `stars`. *)
  val buildIndex : build_config -> catalog_star vector -> quad_index

  (* `writeIndex (idx, sink)` serializes a Rune quad index as a portable FITS `BINTABLE` file to `sink`. *)
  val writeIndex : quad_index * ByteSink.sink -> unit

  (* `readIndex lim src` reads a Rune quad index from `src`. *)
  val readIndex : AstroError.limits -> ByteSource.source -> quad_index

  (* `readAstrometryNetIndex lim src` loads an upstream `astrometry.net` FITS index (`index-41xx.fits`/`index-52xx.fits`, reading `STARS`/`QUADS`/`CODES` and `libkd` `KDTREE_*` extensions). *)
  val readAstrometryNetIndex : AstroError.limits -> ByteSource.source -> quad_index

  (* `indexInfo idx` returns scale range, HEALPix resolution, star count, and quad count of `idx`. *)
  val indexInfo : quad_index -> index_info

  (* `catalogFromFitsTable {table, raCol, decCol, magCol, idColOpt}` extracts a `catalog_star vector` from a `FitsTable.t`. *)
  val catalogFromFitsTable : {
    table : FitsTable.t,
    raCol : string,
    decCol : string,
    magCol : string,
    idColOpt : string option
  } -> catalog_star vector

  (* ---- Solving ---- *)

  (* `defaultSolveConfig {imageWidth, imageHeight}` returns the default blind plate-solve configuration for an image of size `(imageWidth, imageHeight)`. *)
  val defaultSolveConfig : {imageWidth : int, imageHeight : int} -> solve_config

  (* `solve cfg {indexes, stars, rng}` solves image star centroids against one or more multi-scale `indexes`, returning `SOME result` on verified lock. *)
  val solve : solve_config -> {
    indexes : quad_index list,
    stars : image_star vector,
    rng : Random.gen
  } -> solve_result option * Random.gen

  (* `solveFromPhotSources cfg {indexes, sources, rng}` solves directly from `AstroPhot.source vector` detections. *)
  val solveFromPhotSources : solve_config -> {
    indexes : quad_index list,
    sources : AstroPhot.source vector,
    rng : Random.gen
  } -> solve_result option * Random.gen

  (* `solveTriangleInMemory cfg {catalog, stars}` performs direct Groth (1986) 3-star triangle similarity matching against an in-memory reference catalog without building a persistent quad index. *)
  val solveTriangleInMemory : solve_config -> {
    catalog : catalog_star vector,
    stars : image_star vector
  } -> solve_result option
end
```

### 19. `AstroImage` (`lib/astro/plot/astro_image_sig.sml`)

```sml
(* Scientific FITS-to-`Image.t` intensity intervals (`ZScale`, percentile,
   min-max), non-linear astronomical stretches (`Asinh`, `Log`, `Sqrt`,
   `HistEq`), perceptual colormap rendering, and Lupton et al. (2004) 3-band
   RGB color composites.

   Area: Science and engineering *)
signature ASTRO_IMAGE =
sig
  (* ---- Types ---- *)

  (* Intensity display interval `[vmin, vmax]` estimator. *)
  datatype interval =
      MinMax
    | Percentile of real          (* Symmetric percentage of central pixels (e.g. `99.5`). *)
    | AsymmetricPercentile of {lowPct : real, highPct : real}
    | ZScale of {contrast : real, nSamples : int} (* Classic IRAF ZScale robust linear-fit interval (`contrast = 0.25`). *)
    | Manual of {vmin : real, vmax : real}

  (* Non-linear intensity transfer function mapping normalized `[0, 1]` -> `[0, 1]`. *)
  datatype stretch =
      Linear
    | Sqrt
    | Squared
    | Log of {a : real}           (* `log(a * x + 1) / log(a + 1)`, default `a = 1000.0`. *)
    | Asinh of {a : real}         (* `asinh(x / a) / asinh(1 / a)`, default `a = 0.1`. *)
    | Sinh of {a : real}
    | Power of {exponent : real}
    | HistEq of {bins : int}      (* Histogram equalization over `bins` quantile buckets. *)

  (* Configuration for single-band FITS 2D array -> `Image.t` rendering. *)
  type render_config = {
    interval : interval,
    stretch : stretch,
    palette : (real * Color.t) list, (* Stop list (e.g. `ColorPalette.viridis`, `ColorPalette.magma`, or grayscale). *)
    invertPalette : bool,
    nanColor : Color.t,
    flipY : bool                  (* Flip FITS bottom-up row 0 to standard top-down raster image (`default: true`). *)
  }

  (* Configuration for Lupton et al. (2004) RGB 3-band color compositing. *)
  type lupton_config = {
    minimum : real * real * real, (* Per-channel sky pedestal `(minR, minG, minB)`. *)
    stretch : real,               (* Linear scale `stretch` (default `5.0`). *)
    q : real,                     (* Asinh softening parameter `Q` (default `8.0`). *)
    flipY : bool
  }

  (* ---- Functions ---- *)

  (* Default grayscale/asinh/ZScale rendering config using `ColorPalette.magma`. *)
  val defaultRenderConfig : render_config

  (* Simple linear `[black -> white]` grayscale colormap stops. *)
  val grayscalePalette : (real * Color.t) list

  (* `computeInterval (iv, arr)` computes intensity bounds `{vmin, vmax}` for 2D `FitsArray.t` `arr`. *)
  val computeInterval : interval * FitsArray.t -> {vmin : real, vmax : real}

  (* `toImage cfg arr` renders a 2D `FitsArray.t` into an `Rgb8` `Image.t` applying `#interval cfg`, `#stretch cfg`, and `#palette cfg`. *)
  val toImage : render_config -> FitsArray.t -> Image.t

  (* `luptonRgb cfg {red, green, blue}` combines three co-aligned 2D FITS arrays into a hue-preserving Lupton (2004) `Rgb8` `Image.t`. *)
  val luptonRgb : lupton_config -> {
    red : FitsArray.t,
    green : FitsArray.t,
    blue : FitsArray.t
  } -> Image.t
end
```

### 20. `AstroPlot` (`lib/astro/plot/astro_plot_sig.sml`)

```sml
(* Publication-grade astronomical vector graphics and plotting bridge over
   `lib/astro`, `lib/draw`, `lib/viz`, and `lib/plot`: WCS-annotated sky
   images and finder charts with graticules/apertures/regions, all-sky HEALPix
   and MOC projections (Mollweide/Aitoff/Hammer/Orthographic/Gnomonic), and
   astrophysical HR/SED/lightcurve/C_l/visibility charts.

   Area: Science and engineering *)
signature ASTRO_PLOT =
sig
  (* ---- WCS Sky Image & Finder Charts ---- *)

  (* Configuration for rendering a 2D FITS image with curved celestial WCS graticules and overlays. *)
  type wcs_panel_config = {
    sizePt : real * real,
    title : string option,
    imageConfig : AstroImage.render_config,
    gridFrameOpt : AstroFrame.frame option, (* Coordinate frame for graticules; `NONE` uses WCS native frame. *)
    showGraticule : bool,
    graticuleColor : Color.t,
    showCompass : bool,           (* Draw North/East orientation compass arrow. *)
    scaleBarArcsec : real option, (* Optional angular scale bar length in arcseconds. *)
    apertures : AstroPhot.aperture list,
    regions : AstroVo.region list,
    matchedStars : AstroSolve.star_match list
  }

  (* Default WCS finder-chart panel config (`420 x 360 pt`, graticule + N/E compass enabled). *)
  val defaultWcsPanelConfig : wcs_panel_config

  (* `wcsImagePanel cfg {image, wcs, obsCtx}` builds a `VizFigure.panel` combining stretched raster image, curved RA/Dec graticules, HMS/DMS border ticks, compass, apertures, and regions. *)
  val wcsImagePanel : wcs_panel_config -> {
    image : FitsArray.t,
    wcs : Wcs.t,
    obsCtx : AstroFrame.obs_context
  } -> VizFigure.panel

  (* ---- All-Sky HEALPix & MOC Projections ---- *)

  (* All-sky or zenithal celestial map projection. *)
  datatype sky_projection =
      SkyMollweide
    | SkyAitoff
    | SkyHammer
    | SkyOrthographic of {centerLonDeg : real, centerLatDeg : real}
    | SkyGnomonic of {centerLonDeg : real, centerLatDeg : real, fovDeg : real}

  (* Configuration for rendering an all-sky HEALPix map, IVOA MOC, or catalog scatter projection. *)
  type allsky_config = {
    sizePt : real * real,
    title : string option,
    projection : sky_projection,
    palette : (real * Color.t) list,
    stretch : AstroImage.stretch,
    vminOpt : real option,
    vmaxOpt : real option,
    showGraticule : bool,
    showColorbar : bool,
    unitLabel : string option
  }

  (* Default Mollweide all-sky map config (`480 x 260 pt`, `ColorPalette.viridis`, graticule + colorbar). *)
  val defaultAllSkyConfig : allsky_config

  (* `healpixPanel cfg {ordering, nside, values, mocOverlays, scatterPoints}` builds a `VizFigure.panel` rendering a HEALPix map with optional IVOA SMOC outlines and catalog scatter markers. *)
  val healpixPanel : allsky_config -> {
    ordering : Healpix.ordering,
    nside : Int64.int,
    values : real vector,
    mocOverlays : (AstroMoc.smoc * Color.t) list,
    scatterPoints : (AstroFrame.sky_coord * Color.t) list
  } -> VizFigure.panel

  (* `mocPanel cfg mocs` builds an all-sky `VizFigure.panel` plotting one or more labeled `(name, smoc, color)` footprints. *)
  val mocPanel : allsky_config -> (string * AstroMoc.smoc * Color.t) list -> VizFigure.panel

  (* ---- Astrophysical Scientific Charts (`Plot.plot2d`) ---- *)

  (* `hrDiagram {colorIndex, absMag, title, xLabel, yLabel}` builds a Hertzsprung-Russell color-magnitude diagram with inverted magnitude Y-axis. *)
  val hrDiagram : {
    colorIndex : real vector,
    absMag : real vector,
    title : string,
    xLabel : string,
    yLabel : string
  } -> Plot.plot2d

  (* `sedPlot {wavelengthAngstrom, flux, fluxErrOpt, title}` builds a log-log Spectral Energy Distribution plot. *)
  val sedPlot : {
    wavelengthAngstrom : real vector,
    flux : real vector,
    fluxErrOpt : real vector option,
    title : string
  } -> Plot.plot2d

  (* `lightCurvePlot {mjd, mag, magErrOpt, invertMag, title}` builds an astronomical time-series lightcurve plot (with optional inverted magnitude axis). *)
  val lightCurvePlot : {
    mjd : real vector,
    mag : real vector,
    magErrOpt : real vector option,
    invertMag : bool,
    title : string
  } -> Plot.plot2d

  (* `powerSpectrumPlot {cl, scaleDl, title}` plots a HEALPix angular power spectrum `C_l` (or `D_l = l*(l+1)*C_l / (2*pi)` when `scaleDl = true`). *)
  val powerSpectrumPlot : {
    cl : real vector,
    scaleDl : bool,
    title : string
  } -> Plot.plot2d

  (* `skyVisibilityPlot {obsCtx, targets, start, stop, samples}` plots target altitude (degrees) vs. UTC hours over an observing night with twilight shading. *)
  val skyVisibilityPlot : {
    obsCtx : AstroFrame.obs_context,
    targets : (string * AstroFrame.sky_coord) list,
    start : AstroTime.t,
    stop : AstroTime.t,
    samples : int
  } -> Plot.plot2d
end
```

### 21. `AstroRel` (`lib/astro/relation/astro_rel_sig.sml`)

```sml
(* Bidirectional relational DataFrame bridge between `lib/astro` catalogs
   (`FitsTable.t`, `AstroVo.votable_table`, `AstroPhot.source`) and
   `lib/relation` (`Rel.t`), plus spherical spatial catalog cross-match joins.

   Area: Science and engineering *)
signature ASTRO_REL =
sig
  (* ---- FITS & VOTable <-> `Rel.t` Conversions ---- *)

  (* `fitsTableToRel tbl` converts scalar and 1D-string columns of `tbl` into an unboxed columnar `Rel.t` preserving `TNULLn`/`NaN` nulls. *)
  val fitsTableToRel : FitsTable.t -> Rel.t

  (* `relToFitsTable r` encodes a materialized `Rel.t` into a FITS `BINTABLE`-ready `FitsTable.t`. *)
  val relToFitsTable : Rel.t -> FitsTable.t

  (* `votableToRel vt` converts an IVOA `AstroVo.votable_table` into a `Rel.t`. *)
  val votableToRel : AstroVo.votable_table -> Rel.t

  (* `relToVotable {name, coosys, rel}` converts a `Rel.t` into an IVOA `AstroVo.votable_table`. *)
  val relToVotable : {
    name : string option,
    coosys : AstroVo.votable_coosys list,
    rel : Rel.t
  } -> AstroVo.votable_table

  (* ---- Photometry Catalogs & Spherical Cross-Match Joins ---- *)

  (* `sourcesToRel srcs` exports `AstroPhot.source vector` detections into a typed `Rel.t` (`id`, `x`, `y`, `flux`, `peak`, `fwhm`, `a`, `b`, `theta`, `kron_r`, `sharpness`, `roundness`, `npix`, `flags`). *)
  val sourcesToRel : AstroPhot.source vector -> Rel.t

  (* `skyJoin {left, right, leftRa, leftDec, rightRa, rightDec, maxSep, sepCol}` performs an angular cross-match inner join between two `Rel.t` sky catalogs (RA/Dec columns in degrees) using `AstroVo` spherical KD-tree indexing, appending match separation in arcseconds as `sepCol`. *)
  val skyJoin : {
    left : Rel.t,
    right : Rel.t,
    leftRa : real RelCol.col,
    leftDec : real RelCol.col,
    rightRa : real RelCol.col,
    rightDec : real RelCol.col,
    maxSep : AstroConst.angle,
    sepCol : real RelCol.col
  } -> Rel.t
end
```

---

## Numerical Accuracy Contracts & Property Invariants

Every milestone enforces both deterministic unit / QuickCheck property tests
(`lib/test/property`) and quantitative differential tolerances against reference
standards:

| Subsystem | Quantitative Tolerance / Invariant | Verification Method |
|---|---|---|
| `AstroTime` | `UTC <-> TAI <-> TT <-> TCG <-> TCB <-> TDB <-> GPS` round-trip `< 1e-14 day` (~1 ns); `dtdb`, `ERA`, `GMST`, `GAST` match ERFA to `< 1e-12 rad` / `< 1e-11 s`; exact `DateTime.instant` leap-second alignment | SOFA/ERFA test vectors + QuickCheck scale-loop commutativity |
| `AstroFrame` | `Iau2006_2000A` nutation (`dPsi`, `dEps`), `cipXY`, `c2iMatrix`, `c2tMatrix`, `catalogToObserved`, `observedToIcrs` match ERFA `iauNut00a`/`iauC2t06a`/`iauAtco13` to `< 1e-11 rad` (< 2 microarcsec); `Iau2006_2000B` within `< 1.5 mas` (1995–2050); `ICRS <-> Galactic <-> Supergalactic` round-trip `< 1e-14 rad` | Official ERFA/SOFA `t_erfa_c` vectors + live `pyerfa`/`astropy` differential |
| `AstroEphem` | `epv00` matches ERFA `iauEpv00` to `< 1e-14 AU`; full untruncated `VSOP87` & `ELP2000-82B` match official IMCCE check epochs (`VI/81`, `VI/79`) to `< 1e-10 AU` / `< 1e-6 arcsec`; SPK Types 1/2/3/5/8/9/12/13/20/21 & JPL DE match `jplephem`/`CALCEPH` to `< 1e-9 km` (< 1 micrometer) | IMCCE reference tables + synthetic & real SPK/DE kernels + live `jplephem`/`calceph` |
| `AstroOrbit` | Universal-variable Kepler/Equinoctial round-trip `< 1e-12` across `e in [0, 5]`; Lambert boundary recovery `< 1e-10 km`; **Vallado (2006) SGP4/SDP4** matches all official AIAA 2006-6753 verification TLEs (`verif.tle`) to `< 1e-6 km` & `< 1e-9 km/s` | Vallado AIAA-2006-6753 golden suite + live `python-sgp4` differential |
| `Fits` / `FitsArray` / `FitsTable` / `FitsStream` | Lossless round-trip across all 6 `BITPIX` types, unsigned `BZERO`, all 11 `BINTABLE` types + `P`/`Q` VLAs, `CONTINUE`/`HIERARCH`, `CHECKSUM`/`DATASUM`, and all 5 tile codecs (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, lossless `HCOMPRESS_1`); byte-identical untouched payloads under `Fits.updateHeaders`; identical outputs from `Fits.readSource` vs. `FitsStream` | QuickCheck round-trip + `libcfitsio` / `astropy.io.fits` bidirectional interop |
| `Wcs` | All 27 Paper II projections satisfy `deprojectNative (projectNative p) = p` to `< 1e-11 rad` across valid domains; Paper III spectral & Paper IV time axes + `SIP`/`TPV`/`-TAB` match `WCSLIB` / `astropy.wcs` to `< 1e-9 deg` (< 3.6 microarcsec) | Calabretta & Greisen Paper II/III test grids + live `astropy.wcs` / `wcslib` |
| `Healpix` / `AstroMoc` | Exact integer bijection `nest2ring (ring2nest p) = p` & `fromUniq (toUniq (o, p)) = (o, p)` across orders `0..29`; `pix2ang -> ang2pix` exact recovery; `map2alm -> alm2map` recovers band-limited spherical harmonics to `< 1e-12` & satisfies Parseval's identity; `AstroMoc` Boolean algebra satisfies Boolean ring axioms & lossless ASCII/JSON/FITS round-trip | QuickCheck axioms + live `healpy` & `mocpy` differential |
| `AstroCosmo` / `AstroSpec` | FLRW `comovingDistanceMpc`, `luminosityDistanceMpc`, `angularDiameterDistanceMpc`, `lookbackTimeGyr`, `ageGyr`, `zAtValue` match `astropy.cosmology` (`Planck18`, `WMAP9`, curved & `w0waCDM`) to `< 1e-8` relative error; `barycentricVelCorr` matches `astropy` to `< 1e-3 m/s` (1 mm/s); `CCM89`/`F99` match `dust_extinction` to `< 1e-9` | Curated benchmark grids + live `astropy` differential |
| `AstroVo` | Lossless VOTable 1.4/1.5 round-trip across `TABLEDATA`, `BINARY`, and `BINARY2` (including null bitmaps); DS9 & CRTF region parse/format round-trip; spherical KD-tree `coneSearch`/`crossMatch` exact equivalence to $O(N^2)$ brute-force Vincenty search | QuickCheck against brute-force reference + `astropy.io.votable` / `regions` |
| `AstroPhot` | Exact analytical circle & ellipse aperture pixel-overlap matches `photutils` `method='exact'` to `< 1e-12`; `estimateBackground`, `daoStarFind`, `detectSources`, `fitPsfStar`, and `fitEpsfGroup` recover injected synthetic star positions to `< 0.02 pix` and fluxes within Poisson/CRLB variance | Injected synthetic Moffat/Gaussian/crowded fields + live `photutils`/`sep` |
| `AstroSolve` | Blind 4-star quad & 3-star triangle plate solves on rotated, flipped, distorted (`SIP` order 2–3), noisy synthetic & real star fields recover true WCS with RMS `< 0.1 arcsec` and zero false positives above `logOddsThreshold = 20.0`; `readAstrometryNetIndex` decodes real `index-41xx`/`index-52xx` FITS indexes | Synthetic multi-scale torture suite + `--astrometry-index` real-sky corpus |

---

## 16 MiB Fixed-Heap Bomb-Bound & Streaming Proof (`lib/astro/@bomb-bound`)

Implemented in `tests/runner/astro-bomb-bound.sml` and wired as
`lib/astro/@bomb-bound` (run under `bin/runevm --heap 16M`):

1. **Adversarial Input Bomb Rejection (All Rejected Pre-Allocation with `AstroError` `LimitExceeded` / `FormatError` / `ChecksumMismatch`):**
   - **FITS `NAXIS` Overflow Bomb:** `NAXIS = 3`, `NAXIS1 = 1000000`, `NAXIS2 = 1000000`, `NAXIS3 = 1000` inside a 2,880-byte file.
   - **FITS `PCOUNT` / VLA Heap Bomb:** `BINTABLE` declaring `1QJ` variable-length pointer with length `0x7FFFFFFF` or offset past `PCOUNT`.
   - **FITS Header `CONTINUE` & Unterminated Header Bomb:** Millions of header blocks with no `END` card or cyclic `CONTINUE` chain exceeding `maxHeaderCards`.
   - **FITS Tile-Compression Decompression Bomb (`ZIMAGE`):** Tiny `GZIP_1` / `RICE_1` compressed tile claiming `ZTILE1 * ZTILE2 > maxTileBytes` or malformed gzip stream expanding past tile cap.
   - **FITS `.fits.gz` Zip-Bomb:** Highly compressed zero-stream gzip file exceeding `maxFileBytes`.
   - **NAIF SPK/DAF Directory Cycle & Segment Flood Bomb:** Malformed DAF next-record pointer self-loop (`FWD = current`) and `maxSpkSegments + 1` directory chain.
   - **VOTable XML Billion-Laughs / Nesting / Row-Count Bomb:** Deeply nested `<RESOURCE>` elements exceeding `maxXmlDepth` and malformed `BINARY2` length mismatch.
   - **IVOA MOC Unordered / Huge-Range Bomb:** ASCII MOC string `"29/0-3458764513820540927"` or range flood exceeding `maxMocRanges`.
   - **FITS `HDU` Flood Bomb:** Repeated minimal 2,880-byte HDUs exceeding `maxHdus`.
   - **Upstream `astrometry.net` Corrupt `libkd` Tree Bomb:** Malformed `KDTREE_DATA` dimensions exceeding `maxSources`.
2. **Constant-Memory Streaming Proofs Inside the Same 16 MiB Heap:**
   - Stream-write and stream-read a **2,048 x 512 (`1,048,576` pixels, `F32`)** FITS `IMAGE` HDU via `FitsStream`, verifying exact pixel checksum and `DATASUM`.
   - Stream-write and stream-read a **250,000-row** multi-column FITS `BINTABLE` catalog via `FitsStream`, verifying column sums and row counts inside `< 16 MiB` total VM heap.
   - Open and evaluate a multi-segment synthetic SPK/DAF kernel via `ByteSource` in $O(1)$ resident memory.

---

## 3-Tier External Differential Conformance Runner (`bin/rune-external astroconf`)

Implemented in `tests/runner/astroconf.sml` and wired into
`tests/runner/external-main.sml` (`bin/rune-external astroconf`), mirroring
`wavconf` and `binfmtconf`:

- **Tier 1 (`--no-oracle`, always runnable offline in `make check` / CI):**
  - Official IAU SOFA/ERFA reference vectors (`iauUtctai`, `iauTttdb`, `iauDtdb`,
    `iauEra00`, `iauGst06a`, `iauNut00a`, `iauPnm06a`, `iauC2t06a`, `iauEpv00`,
    `iauPmsafe`, `iauAtco13`, `iauAtoc13`, `iauRefco`, `iauIcrs2g`).
  - Official IMCCE `VSOP87` (`VI/81`) & `ELP2000-82B` (`VI/79`) published check
    epochs.
  - Official Vallado (2006) AIAA-2006-6753 SGP4/SDP4 verification TLEs.
  - Calabretta & Greisen Paper II (all 27 projections) & Paper III spectral test
    vectors + Spitzer SIP / TPV round-trips.
  - Known-answer FITS 4.0 (all 5 tile codecs, `CHECKSUM`/`DATASUM`, `P`/`Q`
    VLAs), HEALPix RING/NESTED/SHT, IVOA MOC 2.0, FLRW Cosmology, Barycentric
    RV, VOTable 1.4, exact aperture photometry, and synthetic blind plate-solve
    KATs.
- **Tier 2 (`--require-oracles`, live differential testing against installed ecosystems):**
  - Auto-probes host Python/C oracles (`python3-astropy`, `pyerfa`/`liberfa`,
    `libcfitsio` / `astropy.io.fits`, `wcslib` / `astropy.wcs`, `healpy`,
    `mocpy`, `sgp4`, `jplephem` / `libcalceph`, `photutils` / `sep`), skipping
    cleanly with installation instructions when absent unless
    `--require-oracles` is passed.
  - Documented Ubuntu / Python venv setup for full Tier-2 runs:
    `sudo apt install libcfitsio-dev liberfa-dev libwcstools-dev libhealpix-cxx-dev libcalceph-dev python3-astropy`
    (plus optional venv `pip install healpy mocpy sgp4 jplephem photutils sep`).
  - Bidirectional FITS/WCS/HEALPix/VOTable/MOC file interchange: files written
    by Rune are parsed and verified by `astropy`/`cfitsio`/`healpy`/`mocpy`,
    and files generated by those engines are parsed and verified by Rune.
- **Tier 3 (Real-World External Corpus Hooks):**
  - `--fits-corpus DIR` — parses, validates `CHECKSUM`/`DATASUM`, inspects WCS,
    and exercises `FitsStream` across arbitrary observatory FITS archives (HST,
    JWST, SDSS, ZTF, ESO, Planck).
  - `--spk-file FILE` — differential evaluation of a real JPL BSP kernel (e.g.
    `de440s.bsp`) across random epochs against `jplephem` / `calceph`.
  - `--astrometry-index DIR` — tests `AstroSolve.readAstrometryNetIndex` and
    end-to-end blind plate solving against real `index-41xx.fits`/`index-52xx.fits`
    files.

---

## Performance Benchmarks (`tests/lib/astro/bench.sml`, `-O2 --count`)

Deterministic instruction-count and throughput benchmarks run at `-O2 --count`:
1. `AstroFrame` batch `catalogToObserved` (1,000 stars, `Iau2006_2000A` vs. `Iau2006_2000B`).
2. `AstroEphem` evaluation of full untruncated `VSOP87` + `ELP2000-82B` vs. `BuiltInEpv00` vs. SPK Chebyshev Type 2.
3. `Fits` encode/decode of 2048 x 2048 `F32` image (`Uncompressed`, `RICE_1`, `GZIP_2`, `HCOMPRESS_1`).
4. `Wcs` batch `pixToSky` / `skyToPix` across 10,000 pixels (`TAN+SIP`, `AIT`, `HPX`).
5. `Healpix` `ang2pix`/`nest2ring` (100,000 queries) and `map2alm`/`alm2map` (`Nside = 64`, `lmax = 128`).
6. `AstroPhot` background mesh + `daoStarFind` + exact analytical aperture photometry on a 1024 x 1024 simulated star field.
7. `AstroSolve` 4-star quad blind plate solve on a 100-star field.

---

## Standalone Examples (`examples/astro/`, `RuneOnly`)

All 6 examples build via `.build` files under `examples/astro/`, accept
`--out DIR` for generated FITS/VOTable/SVG/PNG/PDF artifacts, and register in
`tests/runner/exampleprojects.sml` with `gate = RuneOnly`:

1. **`examples/astro/fits_wcs_and_surgical_edit.build`** (`libraries = ["astro", "astro/plot", "png"]`) —
   Synthesizes a multi-HDU FITS 4.0 file (`Primary` `F32` sky image with `TAN+SIP`
   WCS, `RICE_1` tile-compressed `ZIMAGE` copy, and `BINTABLE` source catalog
   with `P`-heap VLAs + `CHECKSUM`/`DATASUM`), performs lossless surgical
   `Fits.updateHeaders`, verifies byte-identical payloads, and renders a
   ZScale/Asinh stretched PNG via `AstroImage`.
2. **`examples/astro/ephemeris_and_eclipse_almanac.build`** (`libraries = ["calendar", "astro", "astro/plot", "color", "font", "draw", "svg", "svg/draw", "pdf", "pdf/draw", "viz", "plot"]`) —
   Computes a multi-body ephemeris table using full untruncated `VSOP87` +
   `ELP2000-82B`, predicts rise/set/twilight, lunar phases, and solar/lunar
   eclipses for an observatory `EarthLocation`, propagates ISS via Vallado
   `SGP4` from a TLE to predict visible passes, and plots night target
   visibility curves to SVG/PDF.
3. **`examples/astro/healpix_cmb_and_moc_survey.build`** (`libraries = ["random", "astro", "astro/plot", "color", "font", "draw", "svg", "svg/draw", "image", "png", "viz", "plot"]`) —
   Synthesizes a mock CMB sky map via `Healpix.synfast`, recovers its angular
   power spectrum $C_\ell$ via `map2alm`/`anafast`, applies Gaussian beam
   smoothing, writes/reads a standard FITS HEALPix `BINTABLE`, builds and
   combines multi-survey IVOA `AstroMoc` footprints (`SMOC` union/intersection/
   ASCII/JSON/FITS), and renders a Mollweide all-sky map + $D_\ell$ power
   spectrum figure.
4. **`examples/astro/photometry_and_blind_plate_solve.build`** (`libraries = ["random", "astro", "astro/plot", "astro/relation", "relation", "color", "font", "draw", "svg", "svg/draw", "image", "png", "viz", "plot"]`) —
   End-to-end observatory reduction pipeline: injects a realistic rotated +
   SIP-distorted star field with uneven sky gradient into a 2D `FitsArray.t`,
   estimates and subtracts SEP bicubic background (`AstroPhot.estimateBackground`),
   extracts stars (`daoStarFind` + `detectSources`), performs exact analytical
   aperture photometry + empirical `ePSF` fitting, builds a multi-scale quad
   index from the bright-star test catalog and blind-solves the image (`AstroSolve.solve`),
   exports the calibrated catalog to VOTable 1.4 (`AstroVo`) and `Rel.t`
   (`AstroRel.skyJoin`), and renders an annotated WCS finder chart with N/E
   compass, apertures, and matched-star markers.
5. **`examples/astro/cosmology_and_spectroscopy.build`** (`libraries = ["astro", "astro/plot", "color", "font", "draw", "svg", "svg/draw", "pdf", "pdf/draw", "viz", "plot"]`) —
   Compares `Planck18`, `WMAP9`, and `w0waCDM` luminosity/angular-diameter
   distances and lookback times across `z in [0, 10]`, inverts `zAtValue`,
   computes cm/s barycentric radial velocity and `BJD_TDB` light-time
   corrections, dereddens a blackbody spectrum under `CCM89`/`F99`, and exports
   multi-panel `VizFigure` SED and Hubble diagrams.
6. **`examples/astro/streaming_catalog_crossmatch.build`** (`libraries = ["io", "astro", "astro/relation", "relation"]`) —
   Streams a large synthetic multi-column FITS `BINTABLE` catalog via
   `FitsStream` in constant memory, converts chunks via `AstroRel`, performs
   spherical KD-tree cone search and `skyJoin` cross-matching against a second
   VOTable catalog, and streams the matched result back out as a checksummed
   FITS `BINTABLE`.

---

## Repository Wiring & Final Verification Checklist (`M19`)

When implementation milestones `M0`–`M18` complete, `M19` wires and verifies:

- **`tests/runner/buildchecks.sml` & `Makefile`:** Add 17th canonical Area
  `"Science and engineering"`; register `astro`, `astro/plot`, and
  `astro/relation` in `DOC_LIBS` / `REPL_LIBS` / `TEST_LIB` lists in `Makefile`.
- **`AGENTS.md`:** Append `lib/astro`, `lib/astro/plot`, `lib/astro/relation`,
  and `examples/astro/*` to the `RuneOnly` library policy list (referencing
  `docs/plans/lib/astro.md`, D10).
- **`tests/runner/components.tsv`, `tools.sml`, `exampleprojects.sml`, `external-main.sml`:**
  Register components `astro`, `astro/plot`, `astro/relation`, bomb-bound test
  `lib/astro/@bomb-bound`, 6 `RuneOnly` examples under `examples/astro/`, and
  `bin/rune-external astroconf`.
- **`runedoc` & Documentation Sync:**
  - Author `lib/astro/README.md`, `lib/astro/plot/README.md`, and
    `lib/astro/relation/README.md` with `<!-- Area: Science and engineering -->`.
  - Run `make docs && make check-docs` and commit generated
    `docs/lib/{astro,astro-plot,astro-relation,README.md,depends.md,index/*}`.
- **Verification Gates (under WSL2 memory guard `systemd-run --user` scope, capped `-j 6`):**
  - `RUNE_LINT=2 bin/rune --library astro --library astro/plot --library astro/relation --basis-check`
  - `bin/rune-test run --level milestone --changed -j 6`
  - `bin/rune-test run 'lib/astro/@bomb-bound' -j 1`
  - `bin/rune-external astroconf --no-oracle` (and `--require-oracles` on an
    oracle-equipped environment)
  - `make check` (`0` failures, `0` warnings; zero diff in `rune.plan`,
    `libhosts.sml`, or any pre-existing `lib/*` directory).
