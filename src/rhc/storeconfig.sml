(* What a configuration of rhc's in the store is made of (the haskell98
   roadmap's M21, D43), and the level of the lint its entries are checked
   at: RhcStore's, from the compiler's settings. *)
structure RhcStoreConfig =
struct
  (* Front-end lint level (`B21`: decoupled from `RegVerify.level ()`). *)
  fun level () : int = RhcStore.lintLevel ()

  (* Bytecode/link lint level (`B21`: delegates to `MidPipeline.codeLintLevel ()`). *)
  fun codeLevel () : int = RhcStore.codeLintLevel ()

  (* What a unit's entry is made of, which its configuration holds. *)
  fun unitSettings (extra : (string * string) list) : (string * string) list =
    RhcStore.baseSettings () @ extra

  (* What the link's entry is made of, the program's bytecode (`B19`: delegates
     to `MidPipeline.codeSettings ()` via `RhcStore.codeSettings`, which includes `Pass.fuel`). *)
  fun settings (extra : (string * string) list) : (string * string) list =
    RhcStore.codeSettings (unitSettings extra)
    @ (if !CoreToMid.selectorShapes then [] else [("selector-shapes", "off")])

  (* The store a compile of a program of Haskell keeps its units in (`B22`: normalizes
     empty strings to `NONE`). *)
  val storeFor = RhcStore.storeFor

  fun unitConfiguration (extra : (string * string) list) : string = RhcStore.configuration (unitSettings extra)
  fun configuration (extra : (string * string) list) : string = RhcStore.configuration (settings extra)
end
