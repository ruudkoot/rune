# Astronomy and astrophysics (core)

<!-- Area: Science and engineering -->

Pure Standard ML '97 astronomy and astrophysics core: error model, IAU/CODATA
constants, IAU time scales, ICRS/CIRS/ITRS/galactic frames, Keplerian/SGP4
orbits, FITS WCS transformations, IVOA MOC 2.0 interval algebra, FLRW
cosmology, spectroscopic & dust models, 2D aperture/PSF photometry, and
blind plate solving.

Sub-libraries:
- `lib/astro/io`: FITS 4.0 images/tables/streaming, VOTable/SAO/DS9 regions, and I/O adapters (`AstroIo`)
- `lib/astro/ephem`: VSOP87, ELP2000-82B, NAIF SPK, and JPL DE ephemerides
- `lib/astro/healpix`: HEALPix tessellation and spherical harmonic transforms (SHT)

`lib/astro` is 100% pure Standard ML '97 with zero C FFI (`no _prim`).
