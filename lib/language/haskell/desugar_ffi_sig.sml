(* A foreign import's Core (the Report's 8.4 and 8.5; the haskell2010
   roadmap's M15, D31 and D32's A): a value over CorePrimFfi's primitives,
   which the VMs run over Rune's `foreign` and `foreign_callback`, and
   Core's interpreter over RuneForeign (D33's (ii)).

   An argument is forced, left to right, when the call is made ("External
   functions are strict in all arguments", 8.4.2), taken through the
   newtypes at its head to its basic foreign type and Core's
   representation of it, and encoded in nine bytes, its type code and its
   value's eight. An IO import is an action that threads the state token;
   a pure one makes its call with `real_world`'s, as `unsafe_perform_io`
   does, when its value is demanded. A static import's prepared call, and
   an `&` import's address, is a value of the top level of its own, made
   once: the symbol looked up in the program's own namespace (G02), then
   in each library rhc's options name (`libraries`), in order, an IOError
   where none has it. A `dynamic` import prepares the call of its
   function pointer at each call, and releases it after. A `wrapper` makes
   a callback whose trampoline (D31's, CorePrimFfi's) decodes the
   arguments, runs the function, and encodes its result.

   Area: Languages *)
signature HS_DS_FOREIGN =
sig
  (* A foreign import the desugarer cannot make: a type that is no
     marshallable foreign type, which the checker refuses before. *)
  exception Refused of string

  (* `libraries` is the libraries rhc's options name, in order, by the
     names RuneForeign opens them by.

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
