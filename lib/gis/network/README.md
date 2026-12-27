# Geospatial Network Routing and Map-Matching

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 topological road and waterway network construction from
geometric linework, geodesic A*, Dijkstra, and turn-restricted routing,
reachability isochrone polygons, and Hidden Markov Model GPS map-matching over
`lib/graph` and `lib/gis`.

For OpenStreetMap (`.osm.pbf` / `.osm`), GeoJSON, and GPX importers/adapters,
use `lib/gis/network/io` (`GeoNetworkIo` and `GeoMapMatchIo`).

## Modules

- `GeoNetwork` -- Topological road and waterway network builder from `GeoGeom.LineString` layers and pre-noded segments backed by `GraphCsr` and `GeoIndex`.
- `GeoRoute` -- Geodesic A* and Dijkstra (via `GraphPath`), edge-expanded turn-restricted routing, turn-by-turn maneuvers, and OD travel-time matrices.
- `GeoIsochrone` -- Bounded-Dijkstra travel-time and distance reachability polygons with nested valid `GeoGeom.Polygon` bands.
- `GeoMapMatch` -- Newson-Krumm (2009) HMM Viterbi GPS map-matching over coordinate sequences.
