# Geospatial and GIS

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 geospatial geometry, planar and spherical topology,
ellipsoidal geodesy, coordinate reference systems, projections, spatial
indexing, discrete global grid systems, and wire codecs.

## Modules

- `GisError`, `GisLimits` -- structured diagnostics and adversarial resource bounds.
- `GeoGeom` -- immutable OGC Simple Features 1.2.1 geometries (`XY`, `XYZ`, `XYM`, `XYZM`), bounding boxes, curve linearization, and basic transforms.
- `Wkt` -- OGC WKT 1.2, ISO 13249-3, and PostGIS EWKT parser and `Pretty` emitter with ISO curve linearization.
- `Wkb` -- ISO WKB, PostGIS EWKB, and OGC GeoPackage binary geometry codec with pre-allocation bounds checking.
- `Polyline` -- Google Encoded Polyline (precision 5) and Valhalla/OSRM Polyline6 (precision 6) codec.
