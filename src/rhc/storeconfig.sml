(* What a configuration of rhc's in the store is made of (the haskell98
   roadmap's M21, D43), and the level of the lint its entries are checked
   at: RhcStore's, from the compiler's settings, apart so that RhcStore is
   tested with no compiler. *)
structure RhcStoreConfig =
struct
  (* The level of the lint a compile's entries are checked at, as Rune's
     (UnitCache.level): at most 2, and 0 where RegVerify does not run *)
  fun level () : int =
    let val l = Int.min (Pass.lintLevel (), 2)
    in if l >= 1 andalso not (isSome (RegVerify.level ())) then 0 else l end

  (* What a unit's entry is made of, which its configuration holds: rhc's
     identity (its own Config, M8, over its plan and closure), the formats
     it writes, the probe of the hash (hosts whose hash differs take none
     of each other's entries), and what of rhc's front end changes a unit's
     interface or Core, which its driver gives (extra: the strings' form,
     the match's order, the driver). A unit's entry holds no code: its
     desugaring's, its fingerprints, HsLint's part and its Core are the
     same for every instruction set, level and width of the back end, so
     one snapshot serves a compile for the stack machine and the register
     machine alike (ruling 67). A front end that came to make a unit's Core
     by the level (a Core simplifier per unit) would add the level here *)
  fun unitSettings (extra : (string * string) list) : (string * string) list =
    [("tool", "rhc"), ("identity", Config.identity), ("store", Int.toString RhcStore.version), ("hash", Pickle.probe ())]
    @ extra

  (* What the link's entry is made of, the program's bytecode: a unit's,
     and the code's instruction set, the level and passes of Mid's
     pipeline, the width of int and the checks of casts, and whether Core
     to Mid, which the link runs on the whole program, marks selectors by
     their shape (--selector-shapes=off: held where it is off, so that the
     default's configuration is what it was), and the settings of Mid's
     optional optimisations that are not their defaults (MidOptions). A
     unit's entry, its Core and interface, is the same either way, and its
     configuration leaves it out *)
  fun settings (extra : (string * string) list) : (string * string) list =
    unitSettings extra
    @ [("unitfile", Int.toString UnitFile.version), ("isa", Int.toString (MidPipeline.fingerprint ())),
       ("level", Int.toString (!Pass.level)), ("passes", case !Pass.only of NONE => "-" | SOME ps => String.concatWith "," ps),
       ("intbits", Int.toString (!Target.intBits))]
    @ (if !Lower.checkCasts then [("check-casts", "1")] else [])
    @ (if !CoreToMid.selectorShapes then [] else [("selector-shapes", "off")])
    @ MidOptions.settings ()

  (* The store a compile of a program of Haskell keeps its units in (the
     haskell98 roadmap's D58): the one --store names, else RHC_STORE's (an
     empty one, none), else .rhc beside the program's root, its Main's
     file, as Rune's .rune is beside its first input (StorePolicy); NONE
     with --no-store, which keeps nothing *)
  fun storeFor {given : string option, none : bool, root : string} : string option =
    if none then NONE
    else
      case given of
        SOME d => SOME d
      | NONE =>
          case OS.Process.getEnv "RHC_STORE" of
            SOME d => if d = "" then NONE else SOME d
          | NONE => SOME (OS.Path.joinDirFile {dir = OS.Path.dir root, file = ".rhc"})

  fun unitConfiguration (extra : (string * string) list) : string = UnitStore.configuration (RhcStore.hash, unitSettings extra)
  fun configuration (extra : (string * string) list) : string = UnitStore.configuration (RhcStore.hash, settings extra)
end
