# Vehicle Routing File I/O and Protobuf Codecs

<!-- Area: Numerical computing and statistics -->

Strict I/O, Gzip compression, and Protobuf wire boundary (`lib/math/routing/io`) for routing benchmark files and OR-Tools `RoutingSearchParameters` binaries.

## Modules

- **Protobuf Codec (`RoutingProto` / `ROUTING_PROTO`):** Bounded `ProtoWire` encoder and decoder matching Google OR-Tools v10.0 `RoutingSearchParameters` (`parameters.proto`, `enums.proto`) and `IteratedLocalSearchParameters` (`ils.proto`) field numbers.
- **Bounded File & Gzip I/O (`RoutingIo` / `ROUTING_IO`):** Plain and `.gz`-compressed readers and atomic writers for TSPLIB, CVRPLIB, Solomon VRPTW, Li-Lim PDPTW, TSPTW, PDTSP, CARP, canonical solutions, and `.pb` search parameters enforcing `#maxBytes` caps on both compressed and decompressed bytes.
