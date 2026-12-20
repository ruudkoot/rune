(* The primitives of Core under Haskell 2010's foreign function interface
   (the Report's chapter 8; the haskell2010 roadmap's D27, D29, D31, D32,
   D33, M15 and M16): a family of CorePrim's (CorePrimFamily), each lowered
   to a Mid function over the VM's `foreign`, `foreign_callback` and raw
   address primitives (runtime/prims.def; docs/ffi/addresses.md), and run
   by the interpreter over the same primitives through rhc's door
   (`openDoor`, src/rhc/address.sml). HsDsForeign makes each `foreign
   import` of Core over them (`ffiImport`), and the 2010 library's
   Foreign.* names the rest.

   A resource of Rune's foreign layer -- a library, a symbol, a prepared
   call, a callback, an allocation, a pointer adopted -- is an `Int`, its
   identity, 0 none. A pointer of Haskell's, a `Ptr` or a `FunPtr`, is a
   native address, a `Word64`, 0 C's NULL (D29). An argument of a call is
   nine bytes, its type code and its value's eight, little-endian; the codes
   are Rune's: 0 void, 1 to 8 the signed and unsigned integers of 8 to 64
   bits, 9 float, 10 double, 11 a pointer, whose eight bytes are its
   address. A metadata string is the ABI (0 the target's, 1 x86 Windows'
   stdcall), the result's code and the arguments'. A number C gives is an
   `Int` modulo 2^63, as `fromIntegral` makes one (D21), or a `Word64` of
   its 64 bits.

   The primitives, each an action unless said:
   - `ffi_lookup` of a library and a symbol: the symbol's identity, 0 where
     the library has none; the library "" is the program's own namespace
     (G02), opened once; another is opened by its name, an IOError where it
     cannot be;
   - `ffi_prepare` of a function's identity (a symbol, or a pointer
     adopted: G07) and a metadata string: a prepared call;
   - `ffi_call`, `ffi_call_word` and `ffi_call_real`: a prepared call made
     with the encoded arguments by `address_call`, its result an `Int` (an
     integer of 63 bits or fewer, 0 for void), a `Word64` (an integer of 64
     bits, or a pointer's address) or a `Double`; the errno C left is kept
     for `ffi_errno` (G28), and an exception a callback raised during the
     call (D31's trampoline) is raised when the call has returned;
   - `ffi_wrap` of a metadata string, the nine bytes a callback gives where
     it gives no result of its own, and a function from the encoded
     arguments to the encoded result: the address of a callback's thunk, a
     `FunPtr`'s, kept with the callback's identity for `ffi_free_fun_ptr`.
     A callback runs only during a call of the program (Rune's contract;
     the deviation of D31's B); one that raises gives the nine bytes, its
     exception kept for the call around it, and so do the call's later
     callbacks. A pointer argument reaches the function as an identity
     that lives while it runs, whose address `ffi_address` gives; a
     pointer result is given C as an identity `ffi_adopt_result` adopts,
     held until the next one is;
   - `ffi_free_fun_ptr` of a wrapper's address: its callback released, an
     IOError for an address no wrapper gave, nothing for 0;
   - `ffi_address` of an identity, its address, 0 of 0; `ffi_adopt` of an
     address, an identity a call can be prepared on (G07), 0 of 0;
     `ffi_release` of an identity; `ffi_errno`; `ffi_alloc` of a size,
     zeroed storage of Rune's, its identity; `ffi_live`, the number of live
     identities;
   - the addresses' (D29): `ffi_peek_int`, `ffi_peek_word` and
     `ffi_peek_real` of a type code and an address, `ffi_poke_int`,
     `ffi_poke_word` and `ffi_poke_real` of a type code, an address and a
     value, `ffi_peek_bytes` of an address and a length, `ffi_poke_bytes`
     of an address and bytes: the primitives `address_peek_int` and the
     rest, whose checks are theirs (an address in the null page a fatal
     error);
   - pure: `ffi_enc_int`, `ffi_enc_word` and `ffi_enc_real` of a type code
     and a value, nine bytes; `ffi_dec_int`, `ffi_dec_word` and
     `ffi_dec_real` of encoded bytes and an offset, a callback's argument.

   A failure of the bridge is an IOError of the kind other (8), "foreign: "
   and Rune's text.

   The pending exception, the errno, the program's namespace, the wrappers'
   table and the identity held for a callback's pointer result are each a
   global of the family's Mid text, one per program, since a program's
   units are joined at Core and lowered once (docs/rhc.md). Mid-level
   units (`--units` over files of Core) would give each unit its own.

   Area: Compiler and languages *)
signature CORE_PRIM_FFI =
sig
  (* `family` is the primitives, their Mid text and how the interpreter
     runs each, which CorePrim lists among its families. *)
  val family : CorePrimFamily.family

  (* `reset ()` forgets the interpreter's errno, its pending exception,
     the program's namespace, its wrappers and the identity it holds for a
     callback's result, before a program runs. *)
  val reset : unit -> unit

  (* The interpreter's door to C (docs/ffi/addresses.md, The
     interpreter's door): the VM's primitives `foreign`,
     `foreign_callback` and the raw-address family, which only a program's
     unit annotated `allowAddress` may name, and rhc's src/rhc/address.sml
     does. Each is the primitive of the same name: `foreign` and
     `callback` RuneForeign's (lib/basis/rune_foreign.sml), `peekInt` to
     `call` `address_peek_int` to `address_call`. *)
  type reply = bool * Word64.word * string * string * int * Word32.word
  type door =
    {foreign : int * Word64.word * Word64.word * string * string -> reply,
     callback : string * string * (string -> string) -> bool * Word64.word * string * int * Word32.word,
     peekInt : int * Word64.word -> int,
     peekWord64 : int * Word64.word -> Word64.word,
     peekReal : int * Word64.word -> real,
     pokeInt : int * Word64.word * int -> unit,
     pokeWord64 : int * Word64.word * Word64.word -> unit,
     pokeReal : int * Word64.word * real -> unit,
     peekBytes : Word64.word * int -> string,
     pokeBytes : Word64.word * string -> unit,
     addressOf : Word64.word -> Word64.word,
     adopt : Word64.word -> Word64.word,
     call : Word64.word * string -> reply}

  (* `openDoor d` makes `d` the interpreter's door. Until it is opened,
     every primitive of the family that reaches C raises an IOError. *)
  val openDoor : door -> unit
end
