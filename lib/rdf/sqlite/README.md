# RDF SQLite Quadstore

<!-- Area: Databases -->

Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by `lib/sqlite` with
`SPO`/`POS`/`OSP`/`GSPO` indexes, transactions, dataset import/export, and
direct SPARQL 1.1/1.2 query and update execution.

## Modules

- `RdfSqlite` (`RDF_SQLITE`) — persistent and in-memory SQLite-backed quadstore over `Sqlite` and `lib/rdf`.
