(* bin/rune-random: random programs of Standard ML, natively and as bytecode
   (RandomRun; docs/testing.md, Random programs).

     check [--seed N] [--count N] [--seconds S] [--day K] [OPTIONS]
       the seeds from N (1) on, N of them (1), or as many as S seconds have
       room for. --day K takes the seeds from a place of their own for each
       day and each K. One that fails is made smaller and kept in
       DIR/seedN. Exits 0 when none did.
     show [--seed N] [--size N] [--suspensions] [--callbacks]
       prints a seed's program.
     run [--level N] [--fibers] [--allow-prim] [--gc=OPTION,...] [OPTIONS] FILE
       judges a program of a file, in the way that its first line says where
       it is one that check kept, or at each level.

     planted [--seed N] [OPTIONS]
       whether the harness finds a fault that it is given, and makes the
       seed's program a small one that has it.

   OPTIONS: --out DIR, --rune BIN, --vm BIN, --cuts N (how many compiles a
   failure may take to be made smaller, 400), --size N (functions). *)
structure RandomMain =
struct
  exception Usage of string
  fun natural text = case Int.fromString text of SOME n => if n >= 0 then n else raise Usage ("not a count: " ^ text) | NONE => raise Usage ("not a count: " ^ text)

  val seed = ref 1 and count = ref 1 and seconds = ref 0 and cuts = ref 400
  val day = ref (NONE : int option) and size' = ref (NONE : int option)
  val rune = ref "bin/rune" and vm = ref "bin/runevm" and out = ref (Sh.run ^ "/random")
  val level = ref (NONE : int option) and fibers = ref false and prims = ref false and gc = ref ([] : string list)
  val suspensions = ref false and callbacks = ref false
  val files = ref ([] : string list)
  fun parse args =
    case args of
      [] => ()
    | "--seed" :: v :: rest => (seed := natural v; parse rest)
    | "--count" :: v :: rest => (count := natural v; parse rest)
    | "--seconds" :: v :: rest => (seconds := natural v; parse rest)
    | "--day" :: v :: rest => (day := SOME (natural v); parse rest)
    | "--size" :: v :: rest => (size' := SOME (natural v); parse rest)
    | "--cuts" :: v :: rest => (cuts := natural v; parse rest)
    | "--rune" :: v :: rest => (rune := v; parse rest)
    | "--vm" :: v :: rest => (vm := v; parse rest)
    | "--out" :: v :: rest => (out := v; parse rest)
    | "--level" :: v :: rest => (level := SOME (natural v); parse rest)
    | "--fibers" :: rest => (fibers := true; parse rest)
    | "--allow-prim" :: rest => (prims := true; parse rest)
    | "--suspensions" :: rest => (suspensions := true; prims := true; parse rest)
    | "--callbacks" :: rest => (callbacks := true; parse rest)
    | a :: rest =>
        if String.isPrefix "--gc=" a then (gc := String.tokens (fn c => c = #",") (String.extract (a, 5, NONE)); parse rest)
        else if String.isPrefix "-" a then raise Usage ("unknown or incomplete option " ^ a)
        else (files := !files @ [a]; parse rest)
  fun config () : RandomRun.config = {rune = Sh.fromRoot (!rune), vm = Sh.fromRoot (!vm), out = Sh.fromRoot (!out), cuts = !cuts, size = !size'}
  (* a seed with what the switches add *)
  fun seeded n : RandomRun.seed =
    let val {way = {level, gc, fibers, ...}, program = {seed, size, interrupted, bindings, inside, ...}} = RandomRun.seeded (n, !size')
    in {way = {level = level, gc = gc, fibers = fibers, prims = !prims},
        program = {seed = seed, size = size, interrupted = interrupted, bindings = bindings, inside = inside, suspensions = !suspensions, callbacks = !callbacks}} end

  fun check () =
    let
      val c = config ()
      val started = Time.now ()
      val first = case !day of
                    NONE => !seed
                  | SOME k => Int.fromLarge (LargeInt.mod (Time.toSeconds started div 86400, 20000)) * 50000 + k * 10000
      fun more n = if !seconds > 0 then Time.toSeconds (Time.- (Time.now (), started)) < LargeInt.fromInt (!seconds) else n < first + !count
      fun go (n, failed) = if more n then go (n + 1, if RandomRun.check c (n, seeded n) then failed else failed + 1) else (n, failed)
      val (next, failed) = go (first, 0)
    in
      Sh.say ("random programs: seeds " ^ Int.toString first ^ " to " ^ Int.toString (next - 1) ^ ", " ^ Int.toString failed ^ " failed\n");
      if failed = 0 then () else Posix.Process.exit 0w1
    end

  fun run () =
    let
      val file = case !files of [f] => f | _ => raise Usage "run takes one program"
      val text = Sh.read file
      val () = case String.tokens Char.isSpace (hd (Sh.lines text)) of
                 "(*" :: "random:" :: words => let val given = !files in parse (List.filter (fn w => w <> "*)") words); files := given end
               | _ => ()
      fun one level =
        let val way = {level = level, gc = !gc, fibers = !fibers, prims = !prims}
        in
          case RandomRun.judge (config (), Sh.fromRoot (!out) ^ "/run", text, way, RandomRun.Everything) of
            RandomRun.Right => (Sh.say ("PASS " ^ file ^ " (" ^ RandomRun.describe way ^ ")\n"); true)
          | RandomRun.NoProgram why => (Sh.say ("FAIL " ^ file ^ ": " ^ why ^ "\n"); false)
          | RandomRun.Wrong {class, why, ...} => (Sh.say ("FAIL " ^ file ^ " (" ^ RandomRun.describe way ^ "): " ^ class ^ ": " ^ why ^ "\n"); false)
        end
    in if List.all (fn b => b) (List.map one (case !level of SOME l => [l] | NONE => [0, 1, 2, 3])) then () else Posix.Process.exit 0w1 end

  fun main ("check" :: args) = (parse args; check ())
    | main ("show" :: args) = (parse args; print (RandomSml.show (RandomSml.program (#program (seeded (!seed))))))
    | main ("run" :: args) = (parse args; run ())
    | main ("planted" :: args) =
        (parse args;
         case RandomRun.planted (config ()) (!seed, seeded (!seed)) of
           NONE => Sh.say "PASS planted\n"
         | SOME why => (Sh.say ("FAIL planted: " ^ why ^ "\n"); Posix.Process.exit 0w1))
    | main _ = raise Usage "check | show | run | planted [OPTIONS]"
end
val () = RandomMain.main (CommandLine.arguments ())
         handle RandomMain.Usage text => (Sh.say ("rune-random: " ^ text ^ "\n"); Posix.Process.exit 0w2)
