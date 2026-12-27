(* PromptHistory: entries kept in a file shared by the sessions.

   Implements: PROMPT_HISTORY *)
structure PromptHistory :> PROMPT_HISTORY =
struct
  type history = {file : string option, limit : int, entries : string vector ref, read : Position.int ref}

  fun env name = case OS.Process.getEnv name of SOME "" => NONE | v => v

  fun validAppName appName =
    appName <> "" andalso appName <> "." andalso appName <> ".."
    andalso not (CharVector.exists (fn c => c = #"/" orelse c = #"\\" orelse c = #"\000") appName)

  fun defaultFileFor appName =
    if not (validAppName appName) then NONE
    else
      case env "XDG_STATE_HOME" of
        SOME d => SOME (OS.Path.concat (d, OS.Path.concat (appName, "history")))
      | NONE =>
          case env "LOCALAPPDATA" of
            SOME d => SOME (OS.Path.concat (d, OS.Path.concat (appName, "history")))
          | NONE =>
              case env "HOME" of
                SOME d =>
                  SOME (OS.Path.concat (d, OS.Path.concat (".local", OS.Path.concat ("state", OS.Path.concat (appName, "history")))))
              | NONE => NONE

  fun defaultFile () = defaultFileFor "rune"

  fun escape e =
    String.translate (fn #"\n" => "\\n" | #"\r" => "\\r" | #"\\" => "\\\\" | c => String.str c) e

  fun unescape l =
    let
      fun go ([], acc) = String.implode (rev acc)
        | go (#"\\" :: #"n" :: rest, acc) = go (rest, #"\n" :: acc)
        | go (#"\\" :: #"r" :: rest, acc) = go (rest, #"\r" :: acc)
        | go (#"\\" :: #"\\" :: rest, acc) = go (rest, #"\\" :: acc)
        | go (c :: rest, acc) = go (rest, c :: acc)
    in
      go (String.explode l, [])
    end

  fun entries (h : history) = !(#entries h)

  (* the last limit of a list of entries *)
  fun lastOf (limit, es) =
    if limit <= 0 then []
    else
      let val len = List.length es
      in if len > limit then List.drop (es, len - limit) else es end

  fun linesOf text = List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") text)

  fun readFile path = Byte.bytesToString (FileIo.readBytes path)

  fun size path = OS.FileSys.fileSize path handle OS.SysErr _ => Position.fromInt 0

  (* the file rewritten atomically with its last limit entries, when it has
     more than twice that *)
  fun trim (path, limit, es) =
    if limit <= 0 orelse List.length es - limit <= limit then ()
    else
      let
        val data = Byte.stringToBytes (String.concat (map (fn e => escape e ^ "\n") (lastOf (limit, es))))
      in
        FileIo.writeBytesAtomic (path, data)
      end
      handle IO.Io _ => () | OS.SysErr _ => ()

  fun load {file, limit} =
    let val lim = Int.max (0, limit)
    in
      case file of
        NONE => {file = NONE, limit = lim, entries = ref (Vector.fromList []), read = ref (Position.fromInt 0)}
      | SOME path =>
          let
            val text = readFile path handle IO.Io _ => ""
            val es = map unescape (linesOf text)
            val () = trim (path, lim, es)
          in
            {file = file, limit = lim, entries = ref (Vector.fromList (lastOf (lim, es))), read = ref (size path)}
          end
    end

  fun refresh (h : history) =
    case #file h of
      NONE => ()
    | SOME path =>
        let val now = size path
        in
          if now = !(#read h) then ()
          else
            (case (SOME (readFile path) handle IO.Io _ => NONE) of
               NONE => ()
             | SOME text =>
                 let
                   val textLen = Position.fromInt (String.size text)
                   val reset = now < !(#read h) orelse textLen < !(#read h)
                   val fresh = if reset then text else String.extract (text, Position.toInt (!(#read h)), NONE)
                   val old = if reset then [] else Vector.foldr (op ::) [] (!(#entries h))
                 in
                   #entries h := Vector.fromList (lastOf (#limit h, old @ map unescape (linesOf fresh)));
                   #read h := textLen
                 end)
        end

  fun add (h : history, e) =
    let
      val () = refresh h
      val es = !(#entries h)
      val n = Vector.length es
    in
      if e = "" orelse (n > 0 andalso Vector.sub (es, n - 1) = e) then ()
      else
        (#entries h := Vector.fromList (lastOf (#limit h, Vector.foldr (op ::) [] es @ [e]));
         case #file h of
           NONE => ()
         | SOME path =>
             (let
                val () = FileIo.mkdirs (OS.Path.dir path)
                val out = BinIO.openAppend path
              in
                (BinIO.output (out, Byte.stringToBytes (escape e ^ "\n"));
                 BinIO.flushOut out;
                 BinIO.closeOut out)
                handle ex => ((BinIO.closeOut out handle _ => ()); raise ex);
                #read h := size path
              end
              handle IO.Io _ => () | OS.SysErr _ => ()))
    end
end
