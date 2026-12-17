(* rhc's door to C for its Core interpreter (the haskell2010 roadmap's D29
   and M16; docs/ffi/addresses.md, The interpreter's door): the VM's
   primitives `foreign` and `foreign_callback` and the raw-address family,
   which CorePrimFfi runs a program's foreign calls, peeks and pokes over
   in the interpreter, as the compiled program's Mid names them. The
   elaborator refuses the family to every SML unit but one a program's
   build file annotates `allowAddress`, and this is the one unit of the
   tree so annotated (rhc.build): nothing else of rhc's names a raw
   address, and the driver opens the door before a program runs
   (RhcMain.interpret).

   Area: Languages *)
structure RhcAddress =
struct
  val foreign = _prim "foreign" : int * Word64.word * Word64.word * string * string ->
    bool * Word64.word * string * string * int * Word32.word
  val callback = _prim "foreign_callback" : string * string * (string -> string) ->
    bool * Word64.word * string * int * Word32.word
  val peekInt = _prim "address_peek_int" : int * Word64.word -> int
  val peekWord64 = _prim "address_peek_word64" : int * Word64.word -> Word64.word
  val peekReal = _prim "address_peek_real" : int * Word64.word -> real
  val pokeInt = _prim "address_poke_int" : int * Word64.word * int -> unit
  val pokeWord64 = _prim "address_poke_word64" : int * Word64.word * Word64.word -> unit
  val pokeReal = _prim "address_poke_real" : int * Word64.word * real -> unit
  val peekBytes = _prim "address_peek_bytes" : Word64.word * int -> string
  val pokeBytes = _prim "address_poke_bytes" : Word64.word * string -> unit
  val addressOf = _prim "address_of" : Word64.word -> Word64.word
  val adopt = _prim "address_adopt" : Word64.word -> Word64.word
  val call = _prim "address_call" : Word64.word * string -> bool * Word64.word * string * string * int * Word32.word

  val door : CorePrimFfi.door =
    {foreign = foreign, callback = callback, peekInt = peekInt, peekWord64 = peekWord64, peekReal = peekReal,
     pokeInt = pokeInt, pokeWord64 = pokeWord64, pokeReal = pokeReal, peekBytes = peekBytes, pokeBytes = pokeBytes,
     addressOf = addressOf, adopt = adopt, call = call}
end
