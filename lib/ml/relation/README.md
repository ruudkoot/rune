# ML Relation

<!-- Area: Machine learning, NLP, and vision -->

Zero-copy columnar DataFrame bridges between `lib/relation` (`Rel.t`) and
`lib/ml`, providing feature matrix extraction, named mixed-type
`RelColumnTransformer` preprocessing, supervised dataset extraction, and helpers
for attaching predictions, probabilities, cluster IDs, anomaly scores,
conformal intervals, manifold embeddings, and named TreeSHAP attributions back
onto `Rel.t`.

`lib/ml/relation` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/ml.md` (`D1`, `D2`).
