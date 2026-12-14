(* libraries: test/unit *)
(* IpAddr.registry against the IANA IPv4 and IPv6 Special-Purpose Address
   Registries themselves, as IANA publishes them in CSV (the files beside
   this one, fetched on 2026-12-13): every row, every column, in order; and
   special, isGlobal and isReserved at the first and the last address of
   every block, worked out here from the CSV alone. *)
structure RegistryTest =
struct
  val check = Expect.that

  (* the fields of a line of CSV (RFC 4180), with "" in a quoted field *)
  fun fields line =
    let
      (* a field and what follows its comma, NONE at the end of the line *)
      fun plain ([], acc) = (String.implode (List.rev acc), NONE)
        | plain (#"," :: rest, acc) = (String.implode (List.rev acc), SOME rest)
        | plain (c :: rest, acc) = plain (rest, c :: acc)
      fun quoted (#"\"" :: #"\"" :: rest, acc) = quoted (rest, #"\"" :: acc)
        | quoted (#"\"" :: rest, acc) = plain (rest, acc)
        | quoted (c :: rest, acc) = quoted (rest, c :: acc)
        | quoted ([], acc) = (String.implode (List.rev acc), NONE)
      fun field (#"\"" :: rest) = quoted (rest, [])
        | field cs = plain (cs, [])
      fun all (cs, acc) =
        case field cs of
          (f, NONE) => List.rev (f :: acc)
        | (f, SOME rest) => all (rest, f :: acc)
    in all (String.explode line, []) end

  fun trim s = Substring.string (Substring.dropl Char.isSpace (Substring.dropr Char.isSpace (Substring.full s)))

  (* a value without its footnote, as "False [1]" *)
  fun bare s = trim (Substring.string (#1 (Substring.splitl (fn c => c <> #"[") (Substring.full s))))

  fun column s =
    case bare s of
      "True" => SOME true
    | "False" => SOME false
    | _ => NONE

  type row = {block : string, name : string, rfc : string, allocated : string, terminated : string option,
              columns : bool option list}

  fun read path : row list =
    let
      val stream = TextIO.openIn path
      fun go acc =
        case TextIO.inputLine stream of
          NONE => List.rev acc
        | SOME line =>
            let val line = trim line
            in
              if line = "" orelse String.isPrefix "Address Block" line then go acc
              else
                case fields line of
                  [blocks, name, rfc, allocated, terminated, source, destination, forwardable, global, reserved] =>
                    go (List.rev (List.map (fn block =>
                                              {block = trim block, name = name, rfc = rfc, allocated = allocated,
                                               terminated = if terminated = "N/A" then NONE else SOME terminated,
                                               columns = List.map column [source, destination, forwardable, global, reserved]})
                                           (String.fields (fn c => c = #",") (bare blocks))) @ acc)
                | _ => Expect.fail ("a line of " ^ path ^ " with another number of fields: " ^ line)
            end
    in go [] before TextIO.closeIn stream end

  val cache : row list option ref = ref NONE

  fun rows () =
    case !cache of
      SOME rs => rs
    | NONE =>
        let
          val rs = read "tests/lib/net/addr/iana-ipv4-special-registry-1.csv"
                   @ read "tests/lib/net/addr/iana-ipv6-special-registry-1.csv"
        in cache := SOME rs; rs end

  fun prefixOf (r : row) =
    case IpPrefix.fromString (#block r) of
      SOME p => p
    | NONE => Expect.fail ("a block that is no prefix: " ^ #block r)

  fun columnsOf (s : IpAddr.special) =
    [#source s, #destination s, #forwardable s, #globallyReachable s, #reservedByProtocol s]

  fun showColumn NONE = "-"
    | showColumn (SOME b) = Bool.toString b

  fun transcription () =
    (check ("as many rows (" ^ Int.toString (List.length (rows ())) ^ ")", List.length (rows ()) = List.length IpAddr.registry);
     List.app (fn (r, s : IpAddr.special) =>
                 let val p = prefixOf r
                 in
                   check ("row " ^ #block r ^ " " ^ #name r ^ ": "
                          ^ IpPrefix.toString (valOf (IpPrefix.make (#network s, #length s))) ^ " " ^ #name s ^ " "
                          ^ String.concatWith "," (List.map showColumn (columnsOf s)),
                          IpPrefix.network p = #network s andalso IpPrefix.length p = #length s
                          andalso #name r = #name s andalso #rfc r = #rfc s andalso #allocated r = #allocated s
                          andalso #terminated r = #terminated s andalso #columns r = columnsOf s)
                 end)
              (ListPair.zip (rows (), IpAddr.registry)))

  (* the rows that hold `a`, the smallest block first *)
  fun holding a =
    let
      val hs = List.filter (fn r => IpPrefix.contains (prefixOf r, a)) (rows ())
      fun insert (r, []) = [r]
        | insert (r, s :: rest) =
            if IpPrefix.length (prefixOf r) >= IpPrefix.length (prefixOf s) then r :: s :: rest else s :: insert (r, rest)
    in List.foldl insert [] hs end

  fun value (i, default) a =
    case List.find (fn r => isSome (List.nth (#columns r, i))) (holding a) of
      SOME r => valOf (List.nth (#columns r, i))
    | NONE => default

  fun behaviour () =
    List.app (fn r =>
                let
                  val p = prefixOf r
                  fun at a =
                    check ("at " ^ IpAddr.toString a ^ " of " ^ #block r,
                           IpAddr.isGlobal a = value (3, true) a andalso IpAddr.isReserved a = value (4, false) a
                           andalso (case (IpAddr.special a, holding a) of
                                      (SOME s, h :: _) => #network s = IpPrefix.network (prefixOf h)
                                                          andalso #length s = IpPrefix.length (prefixOf h)
                                    | (NONE, []) => true
                                    | _ => false))
                in at (IpPrefix.first p); at (IpPrefix.last p) end)
             (rows ())

  val tests =
    Test.describe "registry"
      [Test.it "the transcription" transcription, Test.it "the columns at every block's ends" behaviour]
end

structure RegistryMain = Main (struct val name = "net/addr/registry" val tests = RegistryTest.tests end)
val () = RegistryMain.main ()
