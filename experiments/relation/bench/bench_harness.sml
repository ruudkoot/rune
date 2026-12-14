(* Shared benchmark timing, CLI parsing, and checksum harness for M11 (B1-B12).
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchHarness =
struct
  type config = {
    bench : string,
    scale : int,
    policy : string,
    warmup : int,
    iters : int,
    setupOnly : bool,
    k : int
  }

  fun parseIntArg (flag : string, s : string) : int =
    case Int.fromString s of
      SOME n => n
    | NONE => raise Fail ("BenchHarness: invalid int for " ^ flag ^ ": " ^ s)

  fun parseArgs () : config =
    let
      val args = CommandLine.arguments ()
      fun go ([], b, sc, pol, wu, it, su, kv) =
            {bench = b, scale = sc, policy = pol, warmup = wu, iters = it, setupOnly = su, k = kv}
        | go ("--bench" :: v :: rest, _, sc, pol, wu, it, su, kv) =
            go (rest, v, sc, pol, wu, it, su, kv)
        | go ("--scale" :: v :: rest, b, _, pol, wu, it, su, kv) =
            go (rest, b, parseIntArg ("--scale", v), pol, wu, it, su, kv)
        | go ("--policy" :: v :: rest, b, sc, _, wu, it, su, kv) =
            go (rest, b, sc, v, wu, it, su, kv)
        | go ("--warmup" :: v :: rest, b, sc, pol, _, it, su, kv) =
            go (rest, b, sc, pol, parseIntArg ("--warmup", v), it, su, kv)
        | go ("--iters" :: v :: rest, b, sc, pol, wu, _, su, kv) =
            go (rest, b, sc, pol, wu, parseIntArg ("--iters", v), su, kv)
        | go ("--k" :: v :: rest, b, sc, pol, wu, it, su, _) =
            go (rest, b, sc, pol, wu, it, su, parseIntArg ("--k", v))
        | go ("--setup-only" :: rest, b, sc, pol, wu, it, _, kv) =
            go (rest, b, sc, pol, wu, it, true, kv)
        | go (unknown :: _, _, _, _, _, _, _, _) =
            raise Fail ("BenchHarness: unknown argument: " ^ unknown)
    in
      go (args, "", 1000, "default", 1, 5, false, 10000)
    end

  fun fmtMs (ms : real) : string =
    Real.fmt (StringCvt.FIX (SOME 4)) ms

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Time.now ()
      val res = f ()
      val t1 = Time.now ()
      val dt = Time.toReal (Time.- (t1, t0)) * 1000.0
    in
      (res, dt)
    end

  fun emitLine (s : string) : unit =
    (print (s ^ "\n"); TextIO.flushOut TextIO.stdOut)

  fun run {cfg : config, prepare : unit -> 'a, kernel : 'a -> int} : unit =
    if #setupOnly cfg then
      let
        val _ = prepare ()
      in
        emitLine "SETUP_OK"
      end
    else
      let
        val wu = #warmup cfg
        val total = wu + #iters cfg
        fun loop i =
          if i >= total then ()
          else
            let
              val inp = prepare ()
              val (chk, ms) = timeMs (fn () => kernel inp)
            in
              if i < wu then
                emitLine ("WARMUP " ^ fmtMs ms ^ " chk=" ^ Int.toString chk)
              else
                emitLine ("TIMED " ^ Int.toString (i - wu) ^ " " ^ fmtMs ms ^ " chk=" ^ Int.toString chk);
              loop (i + 1)
            end
      in
        loop 0
      end

  fun runPreparedOnce {cfg : config, prepare : unit -> 'a, kernel : 'a -> int} : unit =
    let
      val inp = prepare ()
    in
      if #setupOnly cfg then
        emitLine "SETUP_OK"
      else
        let
          val wu = #warmup cfg
          val total = wu + #iters cfg
          fun loop i =
            if i >= total then ()
            else
              let
                val (chk, ms) = timeMs (fn () => kernel inp)
              in
                if i < wu then
                  emitLine ("WARMUP " ^ fmtMs ms ^ " chk=" ^ Int.toString chk)
                else
                  emitLine ("TIMED " ^ Int.toString (i - wu) ^ " " ^ fmtMs ms ^ " chk=" ^ Int.toString chk);
                loop (i + 1)
              end
        in
          loop 0
        end
    end

  fun runSplit {
        cfg : config,
        prepare : unit -> 'a,
        step1 : 'a -> 'b * int,
        step2 : 'a * 'b -> int
      } : unit =
    if #setupOnly cfg then
      let
        val _ = prepare ()
      in
        emitLine "SETUP_OK"
      end
    else
      let
        val wu = #warmup cfg
        val total = wu + #iters cfg
        fun loop i =
          if i >= total then ()
          else
            let
              val inp = prepare ()
              val ((st, chk1), ms1) = timeMs (fn () => step1 inp)
              val (chk2, ms2) = timeMs (fn () => step2 (inp, st))
              val chk = chk1 + chk2
              val totMs = ms1 + ms2
            in
              if i < wu then
                emitLine ("WARMUP build=" ^ fmtMs ms1 ^ " lookup=" ^ fmtMs ms2
                          ^ " total=" ^ fmtMs totMs ^ " chk=" ^ Int.toString chk)
              else
                emitLine ("TIMED " ^ Int.toString (i - wu)
                          ^ " build=" ^ fmtMs ms1 ^ " lookup=" ^ fmtMs ms2
                          ^ " total=" ^ fmtMs totMs ^ " chk=" ^ Int.toString chk);
              loop (i + 1)
            end
      in
        loop 0
      end

  fun assertEq (label : string, actual : int, expected : int) : int =
    if actual = expected then actual
    else raise Fail ("BenchHarness: checksum mismatch in " ^ label
                     ^ ": expected " ^ Int.toString expected
                     ^ ", got " ^ Int.toString actual)
end
