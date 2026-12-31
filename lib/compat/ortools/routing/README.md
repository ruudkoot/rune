# Google OR-Tools Routing Compatibility

<!-- Area: Mathematics -->

Shallow vendor-isolated Google OR-Tools v10.0 vehicle routing facade delegating modelling, scheduling, search, and Protobuf codecs to `lib/math/routing`.

## Isolation Boundary

`lib/compat/ortools/routing` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, `lib/compat/magma*`, or `lib/compat/nag*`,
and zero libraries outside `lib/compat/ortools*` may depend on it. All
algorithmic engines live in Rune Layer 1 (`lib/math/routing` and
`lib/math/routing/io`); this library provides pure immutable handle-passing
adapters mirroring OR-Tools `RoutingIndexManager`, `RoutingModel`,
`RoutingSearchParameters`, `DefaultRoutingSearchParameters`, and
`SolveWithParameters`.

## Signatures

- **OR-Tools Routing Facade:** `ORTOOLS_ROUTING` (`OrToolsRouting`) providing
  callback-indexed immutable `RoutingModel` builders, `DefaultRoutingSearchParameters`,
  `SolveWithParameters`, `Assignment` (`nextVarValue`, `objectiveValue`,
  `routeNodes`), and Protobuf search parameter codecs.
