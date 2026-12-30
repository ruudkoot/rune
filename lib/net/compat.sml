(* Implements: NET_COMPAT *)
structure NetCompat :> NET_COMPAT =
struct
  val d = NetDriver.sync

  fun nonBlocking (h, on) =
    let val r = NetSys.nonBlocking (h, SOME on) in if r < 0 then NetDriver.fail ("nonBlocking", r, NONE) else () end

  fun fromSocket s =
    let val h = NetSys.fromSocket s
    in nonBlocking (h, true); NetConnImpl.make (d, h, NONE) end

  fun toSocket c =
    let val h = NetConnImpl.handleOf (c, "toSocket")
    in nonBlocking (h, false); ignore (NetConnImpl.release c); NetSys.toSocket h end

  fun listenerFromSocket s =
    let val h = NetSys.fromSocket s
    in nonBlocking (h, true); NetConnImpl.makeListener (d, [h], [#localAddr d h]) end

  fun udpFromSocket s =
    let val h = NetSys.fromSocket s
    in nonBlocking (h, true); UdpImpl.make (d, h) end

  fun udpToSocket s =
    let val h = UdpImpl.handleOf (s, "udpToSocket")
    in nonBlocking (h, false); ignore (UdpImpl.release s); NetSys.toSocket h end

  fun activated () =
    let
      val me = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun number v =
        case OS.Process.getEnv v of
          SOME s =>
            if size s > 0 andalso CharVector.all Char.isDigit s then
              (Int.fromString s handle Overflow => NONE)
            else NONE
        | NONE => NONE
    in
      case (number "LISTEN_PID", number "LISTEN_FDS") of
        (SOME pid, SOME n) =>
          if pid <> me orelse n <= 0 orelse n > 1048576 then []
          else
            List.tabulate (n, fn i =>
                             let val h = 3 + i
                             in nonBlocking (h, true); NetConnImpl.makeListener (d, [h], [#localAddr d h]) end)
      | _ => []
    end
end
