(* Typed Standard ML record ingestion and export bridges (`RelRecord`)
   connecting static SML records to unboxed columnar `Rel.t` storage.

   Area: Databases *)
signature REL_RECORD =
sig
  (* Typed field descriptor mapping record type `'r` into a columnar `RelCol.col`. *)
  type 'r field

  (* `field c get` binds non-null record accessor `get : 'r -> 'a` to column witness `c`. *)
  val field : 'a RelCol.col -> ('r -> 'a) -> 'r field

  (* `fieldOpt c get` binds nullable record accessor `get : 'r -> 'a option` to column witness `c`. *)
  val fieldOpt : 'a RelCol.col -> ('r -> 'a option) -> 'r field

  (* `fromRecords fields rows` ingests an SML record list `rows` into an unboxed columnar `Rel.t`. *)
  val fromRecords : 'r field list -> 'r list -> Rel.t

  (* `fromRecordsWithKey keys fields rows` ingests `rows` into `Rel.t` while declaring and enforcing candidate key `keys`. *)
  val fromRecordsWithKey : RelCol.any_col list -> 'r field list -> 'r list -> Rel.t

  (* `toRecords decode r` materializes every row of `r` via zero-copy `Rel.row -> 'r` decoder `decode`. *)
  val toRecords : (Rel.row -> 'r) -> Rel.t -> 'r list

  (* `toRecordsOrdered decode ord` materializes every row of ordered sequence `ord` in order. *)
  val toRecordsOrdered : (Rel.row -> 'r) -> Rel.ordered -> 'r list
end
