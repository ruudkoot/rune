(* Implements: NET_BUFFER *)
structure NetBuffer :> NET_BUFFER =
struct
  datatype pool = Pool of {size : int, count : int, free : Word8Array.array list ref, n : int ref}

  fun stableSize () = getOpt (NetSys.stableBytes (), 0)

  fun pool {size, count} =
    if size < 0 then raise Size
    else Pool {size = Int.max (size, stableSize ()), count = Int.max (count, 0), free = ref [], n = ref 0}

  fun take (Pool {size, free, n, ...}) =
    case !free of
      a :: rest => (free := rest; n := !n - 1; a)
    | [] => Word8Array.array (size, 0w0)

  fun give (Pool {size, count, free, n}, a) =
    if Word8Array.length a = size andalso !n < count then (free := a :: !free; n := !n + 1) else ()

  fun size (Pool {size, ...}) = size
  fun available (Pool {n, ...}) = !n
end
