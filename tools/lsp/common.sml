(* Shared utilities for the tools/lsp benchmark, replay, oracle, and context drivers. *)
structure LspCommon =
struct
  fun readFile path =
    let
      val ins = BinIO.openIn path
    in
      (Byte.bytesToString (BinIO.inputAll ins) before BinIO.closeIn ins)
      handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
    end

  fun writeFile (path, text) =
    let
      val outs = TextIO.openOut path
    in
      (TextIO.output (outs, text); TextIO.closeOut outs)
      handle e => ((TextIO.closeOut outs handle _ => ()); raise e)
    end

  fun writeBytes (path, bytes) =
    let
      val outs = BinIO.openOut path
    in
      (BinIO.output (outs, Byte.stringToBytes bytes); BinIO.closeOut outs)
      handle e => ((BinIO.closeOut outs handle _ => ()); raise e)
    end

  fun lines text =
    List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") text)

  fun say text =
    (print text; TextIO.flushOut TextIO.stdOut)

  fun mkdirs path =
    if path = "" orelse path = "." orelse OS.FileSys.access (path, []) then ()
    else (mkdirs (OS.Path.dir path); OS.FileSys.mkDir path)

  fun emitJsonLine (out, value) =
    (TextIO.output (out, Json.encode value ^ "\n"); TextIO.flushOut out)

  fun emitFields (out, fields) =
    emitJsonLine (out, Json.Object fields)

  fun jsonField (v, key) =
    case Json.member (key, v) of
      SOME x => x
    | NONE => raise Fail ("missing " ^ key)

  fun jsonText v =
    case Json.toStringVal v of
      SOME s => s
    | NONE => raise Fail "expected a string"

  fun jsonInt v =
    case Json.toInt v of
      SOME n => n
    | NONE => raise Fail "expected an integer"

  fun jsonArray v =
    case Json.toArray v of
      SOME xs => xs
    | NONE => raise Fail "expected an array"

  fun jsonBool v =
    case Json.toBool v of
      SOME b => b
    | NONE => raise Fail "expected a boolean"

  fun fixed (digits, x) =
    Real.fmt (StringCvt.FIX (SOME digits)) x

  fun envInt (name, default) =
    case OS.Process.getEnv name of
      NONE => default
    | SOME value => getOpt (Int.fromString value, default)

  fun elapsedSeconds timer =
    Time.toReal (Timer.checkRealTimer timer)

  fun sortBy le xs =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xr, y :: yr) =
            if le (x, y) then x :: merge (xr, y :: yr)
            else y :: merge (x :: xr, yr)
      fun split (x :: y :: rest) =
            let val (a, b) = split rest
            in (x :: a, y :: b) end
        | split zs = (zs, [])
      fun go [] = []
        | go [x] = [x]
        | go zs =
            let val (a, b) = split zs
            in merge (go a, go b) end
    in
      go xs
    end

  fun sortReals xs = sortBy Real.<= xs
  fun sortStrings xs = sortBy String.<= xs
  fun sortTimes xs = sortBy Time.<= xs

  fun medianReal xs =
    let val s = sortReals xs
    in List.nth (s, (length s - 1) div 2) end

  fun substitute (text, old, new) =
    let
      val (front, found) = Substring.position old (Substring.full text)
    in
      if Substring.isEmpty found then raise Fail ("no such text: " ^ old)
      else Substring.string front ^ new ^ String.extract (text, Substring.size front + size old, NONE)
    end

  fun expandN (text, n) =
    let
      val numStr = Int.toString n
      val total = size text
      fun go (at, start, acc) =
        if at >= total then
          String.concat (List.rev (String.extract (text, start, NONE) :: acc))
        else if at + 1 < total andalso String.sub (text, at) = #"$"
                andalso String.sub (text, at + 1) = #"N" then
          go (at + 2, at + 2, numStr :: String.substring (text, start, at - start) :: acc)
        else
          go (at + 1, start, acc)
    in
      go (0, 0, [])
    end

  fun sampleCpu action =
    let
      val stats = Runtime.stats ()
      val cpu = Timer.startCPUTimer ()
      val start = Runtime.clock ()
      val result = action ()
      val wall = Time.toMicroseconds (Time.- (Runtime.clock (), start))
      val used = Timer.checkCPUTimer cpu
      val afterStats = Runtime.stats ()
    in
      (result, {
        wallUs = wall,
        cpuUs = Time.toMicroseconds (Time.+ (#usr used, #sys used)),
        bytes = #bytes afterStats - #bytes stats,
        objects = #objects afterStats - #objects stats,
        instructions = #instructions afterStats - #instructions stats
      })
    end
end
