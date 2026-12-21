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
  type t = {loopify : loopify}

  val default : t = {loopify = Auto}
  val current : t ref = ref default
  val () = CompilerState.cellRoot ("MidOptions.current", current)

  fun loopifyOf (s : string) : loopify option =
    case s of "off" => SOME Off | "auto" => SOME Auto | "on" => SOME On | _ => NONE
  fun loopifyName (m : loopify) : string =
    case m of Off => "off" | Auto => "auto" | On => "on"

  (* What option made of an argument: one of this record's, set; one of
     this record's with a value it refuses, and the message; or another *)
  datatype taken = Set | Refused of string | Other

  fun option (arg : string) : taken =
    if String.isPrefix "--loopify=" arg then
      let val v = String.extract (arg, size "--loopify=", NONE)
      in
        case loopifyOf v of
          SOME m => (current := {loopify = m}; Set)
        | NONE => Refused ("--loopify requires off, auto or on, not " ^ v)
      end
    else Other

  (* each flag and what it does *)
  val flags : (string * string) list =
    [("--loopify=M",
      "a function that calls itself only in tail position, called once, put at \
      \its call as a loop, from -O1 on a whole program: auto, where it pays at \
      \tier 2 (the default); on, wherever it may be; off, nowhere")]

  (* the lines of help, each flag at two spaces and what it does from
     column `column` on, in lines of at most 80 columns, as the front end's
     help sets out its own *)
  fun help (column : int) : string =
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
    let val {loopify} = !current
    in if loopify = #loopify default then [] else [("loopify", loopifyName loopify)] end
end
