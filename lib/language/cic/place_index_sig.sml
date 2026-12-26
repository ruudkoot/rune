(* Finds the place of something equal in a column, by a hash of it: what makes
   the terms, the pairs and the names of a check each be there once.

   The index holds places and parts of hashes, and never looks at what stands at
   a place: it asks. What is there and what a hash is made of are its owner's.

   A slot is a word: the place in its lowest 29 bits and 33 bits of the hash
   above them, so it takes 12 to 24 bytes for each place. Hashes that differ in
   those bits are told apart without asking.

   Area: Compiler and languages *)
signature PLACE_INDEX =
sig
  (* An index, which grows as places are entered. *)
  type index

  (* `new ()` is an empty index. *)
  val new : unit -> index

  (* What `find` says: a place, or, if `isPlace` says no, where in the index one
     would be entered. *)
  type found = word

  (* `isPlace f` says that `f` is a place: that it is below 2^29. *)
  val isPlace : found -> bool

  (* `find (x, h, same)` is a place that was entered with the hash `h` and of
     which `same` says yes. It asks only of places whose hash has the same bits
     29 to 61 as `h`. *)
  val find : index * word * (word -> bool) -> found

  (* `enter (x, f, h, i)` enters the place `i`, below 2^29 - 1, with the hash
     `h`, where `f` is what `find` said of it, and nothing was entered or
     removed since.

     Raises: `Size` where there is no memory to grow. *)
  val enter : index * found * word * word -> unit

  (* `remove (x, h, i)` takes out the place `i`, which was entered with the hash
     `h`. *)
  val remove : index * word * word -> unit

  (* `spread w` is a hash of the word `w`, of which each bit tells in the bits
     that are kept. *)
  val spread : word -> word
end
