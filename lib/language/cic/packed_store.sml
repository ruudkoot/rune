(* The packed store with the hash that programs use.

   Implements: PACKED_STORE *)
structure PackedStore = PackedStoreFn (val hash = PlaceIndex.spread)
