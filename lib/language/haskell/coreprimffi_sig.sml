(* The primitives of Core under Haskell 2010's foreign function interface
   (the Report's chapter 8; the haskell2010 roadmap's D27, D31, D32, D33
   and M15): a family of CorePrim's (CorePrimFamily), each lowered to a
   Mid function over the VM's `foreign` and `foreign_callback`
   (runtime/prims.def), speaking the wire RuneForeign speaks
   (lib/basis/rune_foreign.sml), and run by the interpreter over
   RuneForeign's public API. HsDesugar makes each `foreign import` of Core
   over them (`ffiImport`).

   A resource -- a library, a symbol, a prepared call, a callback, an
   allocation, a pointer C gave -- is an `Int`, its identity, 0 none (C's
   NULL). An argument of a call is nine bytes, its type code and its value's
   eight, little-endian; the codes are RuneForeign's: 0 void, 1 to 8 the
   signed and unsigned integers of 8 to 64 bits, 9 float, 10 double, 11 a
   pointer. A metadata string is the ABI (0 the target's, 1 x86 Windows'
   stdcall), the result's code and the arguments'. A number C gives is an
   `Int` modulo 2^63, as `fromIntegral` makes one (D21).

   The primitives, each an action unless said:
   - `ffi_lookup` of a library and a symbol: the symbol's identity, 0 where
     the library has none; the library "" is the program's own namespace
     (G02), opened once; another is opened by its name, an IOError where it
     cannot be;
   - `ffi_prepare` of a function's identity (a symbol, a pointer C gave, a
     callback: G07) and a metadata string: a prepared call;
   - `ffi_call` and `ffi_call_real`: a prepared call made with the encoded
     arguments, its result an `Int` (an integer, a pointer's identity, 0 for
     void) or a `Double`; the errno C left is kept for `ffi_errno` (G28),
     and an exception a callback raised during the call (D31's trampoline)
     is raised when the call has returned;
   - `ffi_wrap` of a metadata string, the nine bytes a callback gives where
     it gives no result of its own, and a function from the encoded
     arguments to the encoded result: a callback's identity. A callback
     runs only during a call of the program (Rune's contract; the
     deviation of D31's B); one that raises gives the nine bytes, its
     exception kept for the call around it, and so do the call's later
     callbacks;
   - `ffi_release` of an identity; `ffi_errno`;
   - pure: `ffi_enc_int` and `ffi_enc_real` of a type code and a value,
     nine bytes; `ffi_dec_int` and `ffi_dec_real` of encoded bytes and an
     offset, a callback's argument;
   - a resource's storage, the identities' (Foreign.* over D29's addresses
     replaces them, M16): `ffi_alloc`, `ffi_read`, `ffi_write`, `ffi_view`,
     `ffi_same` and `ffi_live`, RuneForeign's allocate, read, write, view,
     sameAddress and live.

   A failure of the bridge is an IOError of the kind other (8), "foreign: "
   and Rune's text.

   The pending exception, the errno and the program's namespace are each a
   global of the family's Mid text, one per program, since a program's
   units are joined at Core and lowered once (docs/rhc.md). Mid-level
   units (`--units` over files of Core) would give each unit its own.

   Area: Languages *)
signature CORE_PRIM_FFI =
sig
  (* `family` is the primitives, their Mid text and how the interpreter
     runs each, which CorePrim lists among its families. *)
  val family : CorePrimFamily.family

  (* `reset ()` forgets the interpreter's resources, its errno and the
     program's namespace, before a program runs. *)
  val reset : unit -> unit
end
