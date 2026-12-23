# Geospatial Network Routing and Map-Matching

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 topological road and waterway network extraction,
geodesic A* and turn-restricted routing, reachability isochrone polygons, and
Hidden Markov Model GPS map-matching over `lib/graph` and `lib/gis`.

## Modules

- `GeoNetwork` -- Topological road and waterway network builder from OSM PBF/XML or `GeoGeom.LineString` layers backed by `GraphCsr` and `GeoIndex`.
- `GeoRoute` -- Geodesic A*, Dijkstra, edge-expanded turn-restricted routing, turn-by-turn maneuvers, and OD travel-time matrices.
- `GeoIsochrone` -- Bounded-Dijkstra travel-time and distance reachability polygons with nested valid `GeoGeom.Polygon` bands.
- `GeoMapMatch` -- Newson-Krumm (2009) HMM Viterbi GPS map-matching for GPX traces and coordinate sequences.
