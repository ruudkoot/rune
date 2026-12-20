(* A foreign import's Core (the Report's 8.4 and 8.5; the haskell2010
   roadmap's M15, M16, D29, D31 and D32's A): a value over CorePrimFfi's
   primitives, which the VMs run over Rune's `foreign`,
   `foreign_callback` and raw addresses, and Core's interpreter over the
   same primitives through rhc's door (D33's (ii)).

   An argument is forced, left to right, when the call is made ("External
   functions are strict in all arguments", 8.4.2), taken through the
   newtypes at its head to its basic foreign type and Core's
   representation of it (an Int, or a Word64 for Int64, Word64 and a
   pointer's address), and encoded in nine bytes, its type code and its
   value's eight. A call is made by addresses (`address_call`): a `Ptr`
   or a `FunPtr` is given C as its address, and C's pointer comes back as
   one. An IO import is an action that threads the state token; a pure
   one makes its call with `real_world`'s, as `unsafe_perform_io` does,
   when its value is demanded. A static import's prepared call, and an `&`
   import's address, is a value of the top level of its own, made once:
   the symbol looked up in the program's own namespace (G02), then in each
   library rhc's options name (`libraries`), in order, an IOError where
   none has it. A `dynamic` import adopts its function pointer's address
   and prepares a call on it at each call (G07), and releases both after.
   A `wrapper` makes a callback whose trampoline (D31's, CorePrimFfi's)
   decodes the arguments, a pointer's address taken while it runs, runs
   the function, and encodes its result, a pointer as an identity adopted;
   the wrapper's `FunPtr` is the callback's thunk's address.

   Area: Compiler and languages *)
signature HS_DS_FOREIGN =
sig
  (* A foreign import the desugarer cannot make: a type that is no
     marshallable foreign type, which the checker refuses before. *)
  exception Refused of string

  (* `libraries` is the libraries rhc's options name, in order, by the
     names Rune's foreign layer opens them by.

     A static import's symbol is looked for in them after the program's
     own namespace. *)
  val libraries : string list ref

  (* `import {name, var, convention, entity, ty}` is the Core of the
     import of the value of the top level `name`, of the Core type `ty`.

     `ty` has its foralls first, and `var` is its name in Haskell, for a
     message. The result is its expression, and the values of the top
     level it uses that it makes, each with its type and expression. *)
  val import : {name : string, var : string, convention : HsForeign.convention, entity : HsForeign.entity, ty : Core.ty}
               -> {exp : Core.exp, values : (string * Core.ty * Core.exp) list}
end
