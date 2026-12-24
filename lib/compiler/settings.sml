(* Settings shared by compiler clients. Command-line parsing belongs to
   src/driver/options.sml; library passes never depend on that driver. *)
structure CompilerSettings =
struct
  val inputs : string list ref = ref []
  val () = CompilerState.cellRoot ("CompilerSettings.inputs", inputs)
  val libDir : string option ref = ref NONE
  val () = CompilerState.cellRoot ("CompilerSettings.libDir", libDir)
  val cacheDir : string option ref = ref NONE
  val () = CompilerState.cellRoot ("CompilerSettings.cacheDir", cacheDir)
  (* the directory whose .rune is a compile's store where neither
     --cache-dir nor RUNE_CACHE names one: its workspace's, else its build
     file's or its first input's (StorePolicy.directory) *)
  val storeHome : string option ref = ref NONE
  val () = CompilerState.cellRoot ("CompilerSettings.storeHome", storeHome)
  val noCache = ref false
  val () = CompilerState.cellRoot ("CompilerSettings.noCache", noCache)
  val verifyCache = ref false
  val () = CompilerState.cellRoot ("CompilerSettings.verifyCache", verifyCache)
  val midRoundTrip = ref false
  val () = CompilerState.cellRoot ("CompilerSettings.midRoundTrip", midRoundTrip)
  val target = ref "registers"
  val () = CompilerState.cellRoot ("CompilerSettings.target", target)
  (* --native: native code made of a whole program's register code, in a
     file beside it (MidPipeline.nativeHook) *)
  val native = ref false
  val () = CompilerState.cellRoot ("CompilerSettings.native", native)
  (* --native=TARGET: the machine and the system native code is made for,
     one of nativeTargets; NONE where --native names none, for those the
     compiler runs on (NativeBackend.target) *)
  val nativeTargets = ["x86_64-linux", "x86_64-windows", "aarch64-linux"]
  val nativeTarget : string option ref = ref NONE
  val () = CompilerState.cellRoot ("CompilerSettings.nativeTarget", nativeTarget)
  (* --runtime: where the runtime a native executable is linked with is
     (librunevm.a and native-link.txt), in its directory of the target's
     name where that is not Linux on x86-64; NONE for LIB/../build *)
  val runtimeDir : string option ref = ref NONE
  val () = CompilerState.cellRoot ("CompilerSettings.runtimeDir", runtimeDir)
  (* whether a native executable has DWARF's sections, its lines and its
     functions' names for a debugger (NativeBackend.writeExecutable); its
     symbols and .eh_frame it has always *)
  val nativeDebug = ref true
  val () = CompilerState.cellRoot ("CompilerSettings.nativeDebug", nativeDebug)
end

(* The settings of the optional optimisations from Mid down (docs/ir.md,
   The optional optimisations' settings): one record for every front end
   that compiles to Mid. A front end's parser hands each argument to
   option, so that a field added here is a flag of every front end at
   once, with its lines in each one's help (help); settings gives the
   store's keys what is not the default. The passes read none of it:
   MidPipeline reads the record and gives each pass what it needs through
   that pass's own options (Simplify.options; Lower's would be
   lowerOptions). A new optional optimisation's setting goes here: a field,
   its default, its parser and printer, its flag in option, its lines in
   flags and its key in settings; tests/runner/cacheflags.sml reads the
   flags out of this file and wants a row for each. *)
structure MidOptions =
struct
  (* Simplify's rule A, a function of the top level that calls itself in
     tail position put at its one call as a loop (mid-proposals M5): Off,
     none; Auto, where its guards say it pays at tier 2, the default; On,
     wherever its shape allows, every guard dropped but the one of a static
     parameter of function type, without which MLton's peek allocates
     1.28 GB, not 1,128 bytes (a measure's setting) *)
  datatype loopify = Off | Auto | On

  (* Simplify's limits (docs/ir.md, The levels; ir-and-optimization D12
     and D23): the most nodes of a function put where it is called
     (inlineSize, twice that for one that makes functions and returns
     them, four times for a member of a group called once), of a function
     copied for its function arguments (specialiseSize), what a definition
     may grow by inlining, in percent of its size (growth), the rounds over
     a definition, and whether a join's tuple parameters are flattened
     (flattenJoin); and mono's (ir-and-optimization M3): the copies of a
     polymorphic definition at most, in percent of its uses (copyBudget).
     The level sets them (atLevel); a flag sets one in its place, whatever
     the level. *)
  type limits = {inlineSize : int, specialiseSize : int, growth : int, rounds : int, flattenJoin : bool,
                 copyBudget : int}

  (* each level's (the owner's rules of 2026-12-20, R38; docs/ir.md, The
     optimisation levels): -O1, the baseline, two rounds and functions of
     12 nodes, where the third round and a larger size cost a compile of
     the compiler more than they save its run (E4, M2), and where the
     compiler compiling itself runs fewest instructions at tier 2 of the
     sizes from 8 to 20 (measured again with equality's budget, the
     owner's word of 2026-12-21, and with M3's passes, resimplify at -O1
     or not, R47); -O2 the third round and functions of 16 nodes, which
     lose to -O1 on knuth-bendix alone, where 18 gains 0.3% of the run on
     MLton's programs and the compiler and loses vliw and hash_mod by
     nearly 3% each, and 20 to 48 lose more of MLton's programs than they
     gain (ir-and-optimization M2); -O3 and above, for now, -O2's: no size
     from 18 to 48 gained at tier 2 over -O2 on MLton's programs,
     tests/perf and the compiler at once (the owner's word of 2026-12-21:
     the size at which -O3 gains, or -O2's), a size to be tuned again as
     M3-M9 give -O3 passes of its own. A program whose run at tier 2 is
     mostly the JIT's compile decides none of these sizes (the owner's
     word of 2026-12-21). -O0 runs no Simplify. mono copies a definition
     at most 150% of the times it is used, at every level: of the budgets
     measured (none, 200% and 150%) the one whose copies' code was the
     smallest; it binds on zebra (6.1% less code than at 200%, and 2.0%
     more instructions at tier 2) and model-elimination, and leaves the
     compiler's code the same size (ir-and-optimization M3). *)
  fun atLevel (level : int) : limits =
    if level <= 1 then {inlineSize = 12, specialiseSize = 64, growth = 100, rounds = 2, flattenJoin = true, copyBudget = 150}
    else {inlineSize = 16, specialiseSize = 64, growth = 100, rounds = 3, flattenJoin = true, copyBudget = 150}

  (* the settings: loopify, and each of Simplify's limits a flag set, NONE
     where the level's holds *)
  type t = {loopify : loopify, inlineSize : int option, specialiseSize : int option, growth : int option,
            rounds : int option, flattenJoin : bool option, copyBudget : int option}

  val default : t = {loopify = Auto, inlineSize = NONE, specialiseSize = NONE, growth = NONE, rounds = NONE,
                     flattenJoin = NONE, copyBudget = NONE}
  val current : t ref = ref default
  val () = CompilerState.cellRoot ("MidOptions.current", current)

  (* Simplify's limits at the level, as the flags change them *)
  fun limits (level : int) : limits =
    let
      val l = atLevel level
      val {inlineSize, specialiseSize, growth, rounds, flattenJoin, copyBudget, ...} = !current
    in
      {inlineSize = getOpt (inlineSize, #inlineSize l), specialiseSize = getOpt (specialiseSize, #specialiseSize l),
       growth = getOpt (growth, #growth l), rounds = getOpt (rounds, #rounds l),
       flattenJoin = getOpt (flattenJoin, #flattenJoin l), copyBudget = getOpt (copyBudget, #copyBudget l)}
    end

  fun loopifyOf (s : string) : loopify option =
    case s of "off" => SOME Off | "auto" => SOME Auto | "on" => SOME On | _ => NONE
  fun loopifyName (m : loopify) : string =
    case m of Off => "off" | Auto => "auto" | On => "on"
  fun onOff (s : string) : bool option = case s of "on" => SOME true | "off" => SOME false | _ => NONE
  fun onOffName (b : bool) : string = if b then "on" else "off"
  (* a count a flag gives: digits, from lo, at most a million, so that no
     limit Simplify multiplies overflows a 31-bit int (R41) *)
  fun countOf (lo : int) (s : string) : int option =
    if size s = 0 orelse size s > 7 orelse not (CharVector.all Char.isDigit s) then NONE
    else
      case Int.fromString s of
        SOME n => if n >= lo andalso n <= 1000000 then SOME n else NONE
      | NONE => NONE

  (* What option made of an argument: one of this record's, set; one of
     this record's with a value it refuses, and the message; or another *)
  datatype taken = Set | Refused of string | Other

  (* the record with one field set *)
  fun setLoopify (m : loopify) : unit =
    let val {inlineSize, specialiseSize, growth, rounds, flattenJoin, copyBudget, ...} = !current
    in current := {loopify = m, inlineSize = inlineSize, specialiseSize = specialiseSize, growth = growth,
                   rounds = rounds, flattenJoin = flattenJoin, copyBudget = copyBudget} end
  fun setInlineSize (n : int) : unit =
    let val {loopify, specialiseSize, growth, rounds, flattenJoin, copyBudget, ...} = !current
    in current := {loopify = loopify, inlineSize = SOME n, specialiseSize = specialiseSize, growth = growth,
                   rounds = rounds, flattenJoin = flattenJoin, copyBudget = copyBudget} end
  fun setSpecialiseSize (n : int) : unit =
    let val {loopify, inlineSize, growth, rounds, flattenJoin, copyBudget, ...} = !current
    in current := {loopify = loopify, inlineSize = inlineSize, specialiseSize = SOME n, growth = growth,
                   rounds = rounds, flattenJoin = flattenJoin, copyBudget = copyBudget} end
  fun setGrowth (n : int) : unit =
    let val {loopify, inlineSize, specialiseSize, rounds, flattenJoin, copyBudget, ...} = !current
    in current := {loopify = loopify, inlineSize = inlineSize, specialiseSize = specialiseSize, growth = SOME n,
                   rounds = rounds, flattenJoin = flattenJoin, copyBudget = copyBudget} end
  fun setRounds (n : int) : unit =
    let val {loopify, inlineSize, specialiseSize, growth, flattenJoin, copyBudget, ...} = !current
    in current := {loopify = loopify, inlineSize = inlineSize, specialiseSize = specialiseSize, growth = growth,
                   rounds = SOME n, flattenJoin = flattenJoin, copyBudget = copyBudget} end
  fun setFlattenJoin (b : bool) : unit =
    let val {loopify, inlineSize, specialiseSize, growth, rounds, copyBudget, ...} = !current
    in current := {loopify = loopify, inlineSize = inlineSize, specialiseSize = specialiseSize, growth = growth,
                   rounds = rounds, flattenJoin = SOME b, copyBudget = copyBudget} end
  fun setCopyBudget (n : int) : unit =
    let val {loopify, inlineSize, specialiseSize, growth, rounds, flattenJoin, ...} = !current
    in current := {loopify = loopify, inlineSize = inlineSize, specialiseSize = specialiseSize, growth = growth,
                   rounds = rounds, flattenJoin = flattenJoin, copyBudget = SOME n} end

  fun option (arg : string) : taken =
    let
      fun valueOf flag = if String.isPrefix (flag ^ "=") arg then SOME (String.extract (arg, size flag + 1, NONE)) else NONE
      fun count (flag, lo, set) v =
        case countOf lo v of
          SOME n => (set n; Set)
        | NONE => Refused (flag ^ " requires a number from " ^ Int.toString lo ^ " to 1000000, not " ^ v)
    in
      case valueOf "--loopify" of
        SOME v => (case loopifyOf v of
                     SOME m => (setLoopify m; Set)
                   | NONE => Refused ("--loopify requires off, auto or on, not " ^ v))
      | NONE =>
      case valueOf "--inline-size" of
        SOME v => count ("--inline-size", 0, setInlineSize) v
      | NONE =>
      case valueOf "--specialise-size" of
        SOME v => count ("--specialise-size", 0, setSpecialiseSize) v
      | NONE =>
      case valueOf "--growth" of
        SOME v => count ("--growth", 0, setGrowth) v
      | NONE =>
      case valueOf "--rounds" of
        SOME v => count ("--rounds", 1, setRounds) v
      | NONE =>
      case valueOf "--flatten-join" of
        SOME v => (case onOff v of
                     SOME b => (setFlattenJoin b; Set)
                   | NONE => Refused ("--flatten-join requires on or off, not " ^ v))
      | NONE =>
      case valueOf "--copy-budget" of
        SOME v => count ("--copy-budget", 0, setCopyBudget) v
      | NONE => Other
    end

  (* each flag and what it does *)
  val flags : (string * string) list =
    [("--loopify=M",
      "a function that calls itself only in tail position, called once, put at \
      \its call as a loop, from -O1 on a whole program: auto, where it pays at \
      \tier 2 (the default); on, wherever it may be; off, nowhere"),
     ("--inline-size=N",
      "put a function of at most N nodes where it is called (twice that for \
      \one that returns functions); the level's by default: 12 at -O1, 16 \
      \from -O2"),
     ("--specialise-size=N",
      "copy a function of at most N nodes for the functions given it; the \
      \level's by default: 64"),
     ("--growth=P",
      "let inlining grow a definition by P percent of its size; the level's \
      \by default: 100"),
     ("--rounds=N",
      "simplify each definition at most N times; the level's by default: 2 \
      \at -O1, 3 from -O2"),
     ("--flatten-join=on|off",
      "pass the fields of a tuple given a join point instead of the tuple: on \
      \at every level by default"),
     ("--copy-budget=P",
      "copy a polymorphic function for the closed types it is used at at most \
      \P percent of the times it is used: 150 at every level by default")]

  (* the lines of help, each flag at two spaces and what it does from
     column `column` on, in lines of at most 80 columns, as the front end's
     help sets out its own *)
  fun help (column : int) : string = helpOf (column, flags)
  (* the usage text of flags, each with what it does, laid out so *)
  and helpOf (column : int, flags : (string * string) list) : string =
    let
      val indent = CharVector.tabulate (column, fn _ => #" ")
      fun fill (done, line, []) = List.rev (if line = "" then done else line :: done)
        | fill (done, line, w :: ws) =
            if line = "" then fill (done, w, ws)
            else if column + size line + 1 + size w <= 80 then fill (done, line ^ " " ^ w, ws)
            else fill (line :: done, w, ws)
      fun one (flag, what) =
        let
          val lead = "  " ^ flag
          val first = if size lead < column then StringCvt.padRight #" " column lead else lead ^ "\n" ^ indent
        in
          case fill ([], "", String.tokens (fn c => c = #" ") what) of
            [] => lead ^ "\n"
          | l :: ls => String.concat (first :: l :: "\n" :: List.map (fn l => indent ^ l ^ "\n") ls)
        end
    in String.concat (List.map one flags) end

  (* what the store's keys hold of the record: each field that is not its
     default, so that a store made before this record keeps its entries *)
  fun settings () : (string * string) list =
    let
      val {loopify, inlineSize, specialiseSize, growth, rounds, flattenJoin, copyBudget} = !current
      fun count (key, v) = case v of SOME n => [(key, Int.toString n)] | NONE => []
    in
      (if loopify = #loopify default then [] else [("loopify", loopifyName loopify)])
      @ count ("inline-size", inlineSize) @ count ("specialise-size", specialiseSize) @ count ("growth", growth)
      @ count ("rounds", rounds)
      @ (case flattenJoin of SOME b => [("flatten-join", onOffName b)] | NONE => [])
      @ count ("copy-budget", copyBudget)
    end
end
