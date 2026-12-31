(* Composable back-end and store CLI option parsing plus shared link-memo /
   delta-eval / bytecode helpers reused across `rune`, `rhc`, `rprolog`,
   `rscheme`, and `rlisp`.

   Area: Compiler and languages *)
signature BACKEND_CLI =
sig
  (* Result of attempting to parse one CLI flag (and any consumed argument). *)
  datatype step_result =
      Handled of string list
    | Refused of string
    | Other

  (* Feature toggles customizing which optional back-end flags a front end accepts. *)
  type config = {
    allowPasses : string list option,
    allowIntBits : bool,
    onIntBits : (int -> unit) option,
    allowCheckCasts : bool,
    allowMidRoundTrip : bool,
    allowDumpBefore : bool,
    allowTwoArg : bool
  }

  (* Default configuration accepting common `-O`, `--target=`, `--lint`,
     `--fuel`, `--dump-after`, `--pass-stats`, and `MidOptions` flags. *)
  val defaultConfig : config

  (* Canonical Mid pass and part names accepted by `--passes` in language drivers. *)
  val validPasses : string list

  (* `after (prefix, s)` returns the suffix after `prefix` if `s` starts with it. *)
  val after : string * string -> string option

  (* `count (least, s)` parses non-negative ASCII digits `s` >= `least`, returning `NONE` on overflow or junk. *)
  val count : int * string -> int option

  (* `splitCsv s` splits comma-separated non-empty tokens from `s`. *)
  val splitCsv : string -> string list

  (* `splitOnDoubleDash args` splits `args` at the first `"--"` into `(compilerArgs, programArgs)`. *)
  val splitOnDoubleDash : string list -> string list * string list

  (* `validateDumpAfter {valid, requested}` checks each stage in `requested` against `"all" :: valid`. *)
  val validateDumpAfter : {valid : string list, requested : string list} -> string option

  (* `step cfg args` tries to consume a shared back-end option from the head of `args`. *)
  val step : config -> string list -> step_result

  (* `nativeUsage output` is what is wrong with `--native`, where it was
     given, on a command line whose `-o` names `output`: it makes code of a
     program's register bytecode, so it wants one to write. `NONE` where
     nothing is wrong. *)
  val nativeUsage : string option -> string option

  (* `nativeHelp column` is the usage text of `--native` and `--runtime`,
     each option's text from `column` on (`MidOptions.help`). *)
  val nativeHelp : int -> string
end

(* Implements: BACKEND_CLI *)
structure BackendCli : BACKEND_CLI =
struct
  datatype step_result =
      Handled of string list
    | Refused of string
    | Other

  type config = {
    allowPasses : string list option,
    allowIntBits : bool,
    onIntBits : (int -> unit) option,
    allowCheckCasts : bool,
    allowMidRoundTrip : bool,
    allowDumpBefore : bool,
    allowTwoArg : bool
  }

  val defaultConfig : config = {
    allowPasses = NONE,
    allowIntBits = false,
    onIntBits = NONE,
    allowCheckCasts = false,
    allowMidRoundTrip = false,
    allowDumpBefore = false,
    allowTwoArg = true
  }

  val validPasses : string list =
    MidPipeline.distinct
      (MidPipeline.passNames MidPipeline.standardPasses
       @ List.map #2 MidPipeline.parts)

  fun after (prefix : string, s : string) : string option =
    if String.isPrefix prefix s then SOME (String.extract (s, String.size prefix, NONE))
    else NONE

  fun count (least : int, s : string) : int option =
    if String.size s = 0 orelse not (CharVector.all Char.isDigit s) then NONE
    else
      (case Int.fromString s of
         SOME n => if n >= least then SOME n else NONE
       | NONE => NONE)
      handle Overflow => NONE

  fun splitCsv (s : string) : string list =
    List.filter (fn x => x <> "") (String.fields (fn c => c = #",") s)

  fun splitOnDoubleDash (args : string list) : string list * string list =
    let
      fun go (pre, []) = (List.rev pre, [])
        | go (pre, "--" :: rest) = (List.rev pre, rest)
        | go (pre, a :: rest) = go (a :: pre, rest)
    in
      go ([], args)
    end

  fun validateDumpAfter {valid : string list, requested : string list} : string option =
    case List.find (fn s => s <> "all" andalso not (List.exists (fn t => t = s) valid)) requested of
      SOME bad =>
        SOME ("--dump-after: unknown stage " ^ bad ^ " (valid: " ^ String.concatWith ", " valid ^ ")")
    | NONE => NONE

  fun parseLint (l : string) : int option =
    case Pass.levelOf l of
      SOME n =>
        if l = "off" orelse (String.size l > 0 andalso CharVector.all Char.isDigit l andalso n >= 0 andalso n <= 3) then
          SOME n
        else NONE
    | NONE => NONE

  (* the names of --passes or of --with-passes (option), which set does
     with; `all` is a name of the second's *)
  fun parsePassesList (option : string, set : string list -> unit) (valid : string list, s : string) : step_result =
    let
      val names = splitCsv s
      fun checkAll ([], acc) = SOME (List.rev acc)
        | checkAll (nm :: rest, acc) =
            if List.exists (fn p => p = nm) valid then checkAll (rest, nm :: acc)
            else NONE
    in
      case checkAll (names, []) of
        SOME ps => (set ps; Handled [])
      | NONE =>
          let
            val bad = Option.valOf (List.find (fn nm => not (List.exists (fn p => p = nm) valid)) names)
          in
            Refused (option ^ ": unknown pass " ^ bad ^ " (valid: " ^ String.concatWith ", " valid ^ ")")
          end
    end
  val passesList = parsePassesList ("--passes", fn ps => Pass.only := SOME ps)
  fun withPassesList (valid : string list, s : string) : step_result =
    parsePassesList ("--with-passes", fn ps => Pass.also := !Pass.also @ ps) (valid @ ["all"], s)

  fun setIntBits (cfg : config, s : string) : int option =
    case s of
      "63" => (Target.intBits := 63; Option.app (fn f => f 63) (#onIntBits cfg); SOME 63)
    | "64" => (Target.intBits := 64; Option.app (fn f => f 64) (#onIntBits cfg); SOME 64)
    | _ => NONE

  (* a list of passes taken by take, where the front end takes one, and
     the rest of the words after it *)
  fun passesOf (cfg : config, take, s : string, rest : string list) : step_result =
    case #allowPasses cfg of
      NONE => Other
    | SOME valid => (case take (valid, s) of Handled _ => Handled rest | r => r)
  fun passesStep (cfg : config, option : string, take, rest : string list) : step_result =
    if not (#allowTwoArg cfg) orelse not (isSome (#allowPasses cfg)) then Other
    else case rest of s :: rest' => passesOf (cfg, take, s, rest') | [] => Refused (option ^ " takes a pass list")

  fun step (_ : config) [] = Other
    | step (cfg : config) (arg :: rest) =
        case arg of
          "-O0" => (Pass.level := 0; Handled rest)
        | "-O1" => (Pass.level := 1; Handled rest)
        | "-O2" => (Pass.level := 2; Handled rest)
        | "-O3" => (Pass.level := 3; Handled rest)
        | "-O4" => (Pass.level := 4; Handled rest)
        | "--lint" => (Pass.lintGiven := SOME 2; Handled rest)
        | "--pass-stats" => (Pass.stats := true; Handled rest)
        | "--pass-stats=count" => (Pass.stats := true; Pass.counting := true; Handled rest)
        | "--native" => (CompilerSettings.native := true; Handled rest)
        | "--runtime" =>
            (case rest of
               d :: rest' => (CompilerSettings.runtimeDir := SOME d; Handled rest')
             | [] => Refused "--runtime takes a directory")
        | "--check-casts" =>
            if #allowCheckCasts cfg then (Lower.checkCasts := true; Handled rest)
            else Other
        | "--mid-roundtrip" =>
            if #allowMidRoundTrip cfg then (CompilerSettings.midRoundTrip := true; Handled rest)
            else Other
        | "--fuel" =>
            if not (#allowTwoArg cfg) then Other
            else
              (case rest of
                 n :: rest' =>
                   (case count (0, n) of
                      SOME v => (Pass.fuel := SOME v; Handled rest')
                    | NONE => Refused ("--fuel takes an integer >= 0: " ^ n))
               | [] => Refused "--fuel takes an integer")
        | "--dump-after" =>
            if not (#allowTwoArg cfg) then Other
            else
              (case rest of
                 s :: rest' =>
                   let val ss = splitCsv s in
                     if null ss then Refused "--dump-after takes a stage name"
                     else (Pass.dumpAfter := !Pass.dumpAfter @ ss; Handled rest')
                   end
               | [] => Refused "--dump-after takes a stage name")
        | "--passes" => passesStep (cfg, "--passes", passesList, rest)
        | "--with-passes" => passesStep (cfg, "--with-passes", withPassesList, rest)
        | "--int-bits" =>
            if not (#allowTwoArg cfg andalso #allowIntBits cfg) then Other
            else
              (case rest of
                 s :: rest' =>
                   (case setIntBits (cfg, s) of
                      SOME _ => Handled rest'
                    | NONE => Refused ("--int-bits takes 63 or 64: " ^ s))
               | [] => Refused "--int-bits takes 63 or 64")
        | _ =>
            (case after ("--target=", arg) of
               SOME t =>
                 if t = "registers" orelse t = "stack" then (CompilerSettings.target := t; Handled rest)
                 else Refused ("--target takes registers or stack: " ^ t)
             | NONE =>
             case after ("--lint=", arg) of
               SOME l =>
                 (case parseLint l of
                    SOME n => (Pass.lintGiven := SOME n; Handled rest)
                  | NONE => Refused ("--lint takes off or 0 to 3: " ^ l))
             | NONE =>
             case after ("--fuel=", arg) of
               SOME n =>
                 (case count (0, n) of
                    SOME v => (Pass.fuel := SOME v; Handled rest)
                  | NONE => Refused ("--fuel takes an integer >= 0: " ^ n))
             | NONE =>
             case after ("--dump-after=", arg) of
               SOME s =>
                 let val ss = splitCsv s in
                   if null ss then Refused "--dump-after= takes a stage name"
                   else (Pass.dumpAfter := !Pass.dumpAfter @ ss; Handled rest)
                 end
             | NONE =>
             case after ("--dump-before=", arg) of
               SOME s =>
                 if #allowDumpBefore cfg then
                   let val ss = splitCsv s in
                     if null ss then Refused "--dump-before= takes a stage name"
                     else (Pass.dumpBefore := !Pass.dumpBefore @ ss; Handled rest)
                   end
                 else Other
             | NONE =>
             case after ("--passes=", arg) of
               SOME s => passesOf (cfg, passesList, s, rest)
             | NONE =>
             case after ("--with-passes=", arg) of
               SOME s => passesOf (cfg, withPassesList, s, rest)
             | NONE =>
             case after ("--native=", arg) of
               SOME t =>
                 if List.exists (fn t' => t' = t) CompilerSettings.nativeTargets
                 then (CompilerSettings.native := true; CompilerSettings.nativeTarget := SOME t; Handled rest)
                 else Refused ("--native=TARGET requires " ^ String.concatWith " or " CompilerSettings.nativeTargets ^ ", not " ^ t)
             | NONE =>
             case after ("--int-bits=", arg) of
               SOME s =>
                 if not (#allowIntBits cfg) then Other
                 else
                   (case setIntBits (cfg, s) of
                      SOME _ => Handled rest
                    | NONE => Refused ("--int-bits takes 63 or 64: " ^ s))
             | NONE =>
             case MidOptions.option arg of
               MidOptions.Set => Handled rest
             | MidOptions.Refused why => Refused why
             | MidOptions.Other => Other)

  fun nativeUsage (output : string option) : string option =
    if not (!CompilerSettings.native) then NONE
    else if !CompilerSettings.target <> "registers" then
      SOME "--native makes native code of register bytecode: not with --target=stack"
    else if not (Option.isSome output) then SOME "--native compiles: give -o FILE"
    else NONE

  fun nativeHelp (column : int) : string =
    MidOptions.helpOf (column,
      [("--native", "with -o, make this machine's code of the program too (docs/native.md): in P.nat beside P.rbc, for \
                    \runevm --native, or, where FILE is not P.rbc, an executable"),
       ("--native=TARGET", "the same for the machine TARGET names: " ^ String.concatWith ", " CompilerSettings.nativeTargets),
       ("--runtime DIR", "link an executable with the runtime in DIR (librunevm.a, native-link.txt), or, for another \
                         \target than x86_64-linux, in its directory of the target's name")])
end

signature STORE_CLI =
sig
  (* Mutable accumulator for standard separate-compilation store flags. *)
  type store_opts = {
    store : string option ref,
    noStore : bool ref,
    layers : string list ref,
    snapshot : string option ref,
    whole : bool ref,
    verifyStore : bool ref,
    showUnits : bool ref,
    pruneStore : string option ref
  }

  (* Immutable snapshot of parsed store flags. *)
  type store_snapshot = {
    store : string option,
    noStore : bool,
    layers : string list,
    snapshot : string option,
    whole : bool,
    verifyStore : bool,
    showUnits : bool,
    pruneStore : string option
  }

  (* Feature toggles controlling which store flags are accepted. *)
  type config = {
    allowWhole : bool,
    allowSnapshot : bool,
    allowNoSnapshot : bool,
    allowPruneStore : bool
  }

  (* Default configuration enabling all store/layer/snapshot/prune flags. *)
  val defaultConfig : config

  (* `newStoreOpts ()` allocates a fresh mutable `store_opts`. *)
  val newStoreOpts : unit -> store_opts

  (* `snapshotOpts opts` freezes `opts` into an immutable `store_snapshot`. *)
  val snapshotOpts : store_opts -> store_snapshot

  (* `step cfg opts args` tries to consume a store/layer/snapshot flag from `args`. *)
  val step : config -> store_opts -> string list -> BackendCli.step_result

  (* `resolvePaths spec` computes `{storeDir, readLayers}` honoring `--whole`, `--no-store`, `--layer`, and `--snapshot`. *)
  val resolvePaths : {
    storeFor : {given : string option, none : bool, root : string} -> string option,
    store : string option,
    noStore : bool,
    layers : string list,
    snapshot : string option,
    whole : bool,
    root : string
  } -> {
    storeDir : string option,
    readLayers : string list
  }

  (* `runPruneStore {tool, dir, identity}` drops configurations of other identities and reports the count. *)
  val runPruneStore : {tool : string, dir : string, identity : string} -> int

  (* `filterDeltaEvalUnits (supportUnits, rawEvalUnits)` filters out eval units already present in `supportUnits`. *)
  val filterDeltaEvalUnits : Link.unitCode list * Link.unitCode list -> Link.unitCode list

  (* `memoFits {whole}` reports whether whole-program link memoization is valid under current compiler flags:
     not with `--native`, whose code is made of the compile a memo leaves out. *)
  val memoFits : {whole : bool} -> bool

  (* `isUnexpectedMiss why` reports whether store miss reason `why` indicates corruption rather than absence. *)
  val isUnexpectedMiss : string -> bool

  (* `decodeUnitBytes (expectedFp, bytes)` decodes `.rbu` bytes if their fingerprint matches `expectedFp`. *)
  val decodeUnitBytes : int * string -> Link.unitCode option

  (* `encodeUnitBytes (fp, u)` encodes `Link.unitCode` `u` into `.rbu` bytes for fingerprint `fp`. *)
  val encodeUnitBytes : int * Link.unitCode -> string

  (* `setTargetOpcodes target` configures `Code.opcodeNames` for `"registers"` or `"stack"`. *)
  val setTargetOpcodes : string -> unit

  (* `isDefaultCodeSettings ()` reports whether `-O1`, unlimited fuel, the level's passes, 63-bit ints, no `--check-casts` and the
     optional optimisations' default settings (`MidOptions`: no `--inline-size` or the like) are active. *)
  val isDefaultCodeSettings : unit -> bool

  (* `readBytes path` reads all binary bytes from `path`, closing the stream on exception. *)
  val readBytes : string -> string

  (* `writeBytes (path, bytes)` writes `bytes` to `path`, closing the stream on exception. *)
  val writeBytes : string * string -> unit

  (* `withLinkMemo spec` runs cached-link lookup, compilation fallback, `--verify-store` comparison, and store writeback. *)
  val withLinkMemo : {
    memoFits : bool,
    verify : bool,
    out : string,
    find : unit -> string option,
    verifyFind : unit -> string option,
    store : string -> unit,
    produce : unit -> unit,
    onMismatch : unit -> exn,
    say : string -> unit
  } -> unit
end

(* Implements: STORE_CLI *)
structure StoreCli : STORE_CLI =
struct
  type store_opts = {
    store : string option ref,
    noStore : bool ref,
    layers : string list ref,
    snapshot : string option ref,
    whole : bool ref,
    verifyStore : bool ref,
    showUnits : bool ref,
    pruneStore : string option ref
  }

  type store_snapshot = {
    store : string option,
    noStore : bool,
    layers : string list,
    snapshot : string option,
    whole : bool,
    verifyStore : bool,
    showUnits : bool,
    pruneStore : string option
  }

  type config = {
    allowWhole : bool,
    allowSnapshot : bool,
    allowNoSnapshot : bool,
    allowPruneStore : bool
  }

  val defaultConfig : config = {
    allowWhole = true,
    allowSnapshot = true,
    allowNoSnapshot = true,
    allowPruneStore = true
  }

  fun newStoreOpts () : store_opts = {
    store = ref NONE,
    noStore = ref false,
    layers = ref [],
    snapshot = ref NONE,
    whole = ref false,
    verifyStore = ref false,
    showUnits = ref false,
    pruneStore = ref NONE
  }

  fun snapshotOpts (opts : store_opts) : store_snapshot = {
    store = !(#store opts),
    noStore = !(#noStore opts),
    layers = !(#layers opts),
    snapshot = !(#snapshot opts),
    whole = !(#whole opts),
    verifyStore = !(#verifyStore opts),
    showUnits = !(#showUnits opts),
    pruneStore = !(#pruneStore opts)
  }

  fun step (_ : config) (_ : store_opts) [] = BackendCli.Other
    | step (cfg : config) (opts : store_opts) (arg :: rest) =
        case arg of
          "--store" =>
            (case rest of
               d :: rest' => (#store opts := SOME d; BackendCli.Handled rest')
             | [] => BackendCli.Refused "--store takes a directory")
        | "--no-store" => (#noStore opts := true; BackendCli.Handled rest)
        | "--layer" =>
            (case rest of
               d :: rest' => (#layers opts := !(#layers opts) @ [d]; BackendCli.Handled rest')
             | [] => BackendCli.Refused "--layer takes a directory")
        | "--snapshot" =>
            if not (#allowSnapshot cfg) then BackendCli.Other
            else
              (case rest of
                 d :: rest' => (#snapshot opts := SOME d; BackendCli.Handled rest')
               | [] => BackendCli.Refused "--snapshot takes a directory")
        | "--no-snapshot" =>
            if #allowNoSnapshot cfg then (#snapshot opts := NONE; BackendCli.Handled rest)
            else BackendCli.Other
        | "--whole" =>
            if #allowWhole cfg then (#whole opts := true; BackendCli.Handled rest)
            else BackendCli.Other
        | "--verify-store" => (#verifyStore opts := true; BackendCli.Handled rest)
        | "--show-units" => (#showUnits opts := true; BackendCli.Handled rest)
        | "--prune-store" =>
            if not (#allowPruneStore cfg) then BackendCli.Other
            else
              (case rest of
                 d :: rest' => (#pruneStore opts := SOME d; BackendCli.Handled rest')
               | [] => BackendCli.Refused "--prune-store takes a directory")
        | _ =>
            (case BackendCli.after ("--store=", arg) of
               SOME d => (#store opts := SOME d; BackendCli.Handled rest)
             | NONE =>
             case BackendCli.after ("--layer=", arg) of
               SOME d => (#layers opts := !(#layers opts) @ [d]; BackendCli.Handled rest)
             | NONE =>
             case BackendCli.after ("--snapshot=", arg) of
               SOME d =>
                 if #allowSnapshot cfg then (#snapshot opts := SOME d; BackendCli.Handled rest)
                 else BackendCli.Other
             | NONE =>
             case BackendCli.after ("--prune-store=", arg) of
               SOME d =>
                 if #allowPruneStore cfg then (#pruneStore opts := SOME d; BackendCli.Handled rest)
                 else BackendCli.Other
             | NONE => BackendCli.Other)

  fun resolvePaths {storeFor, store, noStore, layers, snapshot, whole, root} =
    if whole then {storeDir = NONE, readLayers = []}
    else
      {storeDir = storeFor {given = store, none = noStore, root = root},
       readLayers = layers @ (case snapshot of SOME d => [d] | NONE => [])}

  fun runPruneStore {tool : string, dir : string, identity : string} : int =
    let val n = UnitStore.dropOthers (dir, identity) in
      print (tool ^ ": " ^ Int.toString n ^ " other configurations dropped from " ^ dir ^ "\n");
      0
    end

  fun filterDeltaEvalUnits (supportUnits : Link.unitCode list, rawEvalUnits : Link.unitCode list)
      : Link.unitCode list =
    let
      val supIds =
        List.foldl (fn (u : Link.unitCode, m) => StringMap.insert (m, #identity u, ()))
                   StringMap.empty supportUnits
    in
      List.filter (fn (u : Link.unitCode) => not (StringMap.member (supIds, #identity u))) rawEvalUnits
    end

  fun memoFits {whole : bool} : bool =
    not whole
    andalso not (!CompilerSettings.native)
    andalso null (!Pass.dumpAfter)
    andalso not (!Pass.stats)
    andalso not (Option.isSome (!Pass.fuel))

  fun isUnexpectedMiss (why : string) : bool =
    why <> "" andalso why <> "no entry"

  fun decodeUnitBytes (expectedFp : int, bytes : string) : Link.unitCode option =
    let val (fp, u) = UnitFile.read bytes in
      if fp = expectedFp then SOME u else NONE
    end
    handle UnitFile.Bad _ => NONE

  fun encodeUnitBytes (fp : int, u : Link.unitCode) : string =
    String.concat (UnitFile.chunks (fp, u))

  fun setTargetOpcodes (target : string) : unit =
    Code.opcodeNames := (if target = "registers" then RegCodes.names else Opcodes.names)

  fun isDefaultCodeSettings () : bool =
    !Pass.level = 1
    andalso not (Option.isSome (!Pass.fuel))
    andalso not (Option.isSome (!Pass.only))
    andalso null (!Pass.also)
    andalso !Target.intBits = 63
    andalso not (!Lower.checkCasts)
    andalso null (MidOptions.settings ())

  fun readBytes (path : string) : string =
    let val inp = BinIO.openIn path in
      (Byte.bytesToString (BinIO.inputAll inp) before BinIO.closeIn inp)
      handle e => (BinIO.closeIn inp handle _ => (); raise e)
    end

  fun writeBytes (path : string, bytes : string) : unit =
    let val out = BinIO.openOut path in
      (BinIO.output (out, Byte.stringToBytes bytes); BinIO.closeOut out)
      handle e => (BinIO.closeOut out handle _ => (); raise e)
    end

  fun withLinkMemo {memoFits = canMemo, verify, out, find, verifyFind, store, produce, onMismatch, say} : unit =
    let
      val cachedOpt = if verify orelse not canMemo then NONE else find ()
    in
      case cachedOpt of
        SOME b => (writeBytes (out, b); say "cached")
      | NONE =>
          let
            val () = produce ()
            val outBytes = if verify orelse canMemo then readBytes out else ""
            val () =
              if verify then
                case verifyFind () of
                  SOME oldB =>
                    if outBytes = oldB then () else raise (onMismatch ())
                | NONE => if canMemo then store outBytes else ()
              else if canMemo then store outBytes
              else ()
          in
            say (if verify then "compiled (verified)" else "compiled")
          end
    end
end
