# Geospatial Format Codecs

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 readers, writers, and bounded-memory streaming codecs for
vector, tabular, XML, binary, vector-tile, and cloud-native geospatial formats
built on `lib/gis`.

## Modules

- `GeoJson` -- RFC 7946 GeoJSON and RFC 8142 GeoJSON Text Sequences / NDJSON streaming codec.
- `TopoJson` -- TopoJSON v1 parser, serializer, quantization, and shared-arc topology builder (`fromGeoJson`, `neighbors`, `merge`, `mesh`).
- `ProjJson` -- OGC PROJJSON 0.7 bidirectional `Json.value` and `Crs.t` codec.
- `Dbf` -- dBase III/IV/V tabular reader and writer with codepage transcoding.
- `Shapefile` -- ESRI Shapefile (`.shp`, `.shx`, `.dbf`, `.prj`, `.cpg`, and `.shp.zip`) reader, streamer, and writer.
- `Gpx` -- GPX 1.0 and 1.1 waypoint, route, and track reader and writer.
- `Kml` -- OGC KML 2.2 and compressed `.kmz` reader and writer.
- `GeoGml` -- OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry and feature collection codec.
- `Osm` -- OpenStreetMap `.osm.pbf` (raw/zlib/lz4/zstd) and `.osm` XML streaming reader, writer, and multipolygon geometry assembler.
- `Mvt` -- Mapbox Vector Tiles (MVT) v2.1 encoder, decoder, and tile feature clipper.
- `FlatGeobuf` -- FlatGeobuf (`.fgb`) v3 streaming codec with packed Hilbert R-tree spatial range queries.
- `PmTiles` -- PMTiles v3 single-file Hilbert-indexed tile archive reader and writer.
