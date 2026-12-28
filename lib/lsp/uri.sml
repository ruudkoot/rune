(* Client URI identity and native file-path conversion, delegating RFC 3987
   URI validation and percent-encoding/decoding to `Uri` (`lib/uri`).

   Implements: LSP_URI *)
structure LspUri :> LSP_URI =
struct
  datatype platform = Posix | Windows
  datatype t = Uri of {original : string, scheme : string, authority : string option, path : string, suffix : bool}
  exception Invalid

  fun lower text =
    String.map (fn c => if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) text

  fun alpha c = (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z")

  fun parse original =
    let
      val parsed = Uri.parse (Uri.Rfc3987, original) handle Uri.InvalidUri _ => raise Invalid
      val comps = Uri.components parsed
      val scheme =
        case #scheme comps of
          SOME s => lower s
        | NONE => raise Invalid
      val suffix = Option.isSome (#query comps) orelse Option.isSome (#fragment comps)
    in
      Uri {
        original = Uri.toString parsed,
        scheme = scheme,
        authority = #authority comps,
        path = #path comps,
        suffix = suffix
      }
    end

  fun original (Uri {original, ...}) = original

  fun decode text =
    case Uri.percentDecode text of
      SOME s => s
    | NONE => raise Invalid

  fun wtf8 text =
    let
      fun byte i = Char.ord (String.sub (text, i))
      fun scan i =
        if i = size text then true
        else
          case Utf8.decode (text, i) of
            SOME (_, bytes) => scan (i + bytes)
          | NONE =>
              i + 2 < size text
              andalso byte i = 0xED
              andalso byte (i + 1) >= 0xA0 andalso byte (i + 1) <= 0xBF
              andalso byte (i + 2) >= 0x80 andalso byte (i + 2) <= 0xBF
              andalso scan (i + 3)
    in
      scan 0
    end

  fun dots path =
    let
      val parts = String.fields (fn c => c = #"/") path
      val kept = List.filter (fn p => p <> ".") parts
    in
      case kept of
        [""] => "/"
      | _ => String.concatWith "/" kept
    end

  fun drive path =
    size path >= 3 andalso alpha (String.sub (path, 0))
    andalso String.sub (path, 1) = #":" andalso String.sub (path, 2) = #"/"

  fun native (platform, Uri {scheme, authority, path, suffix, ...}) =
    if scheme <> "file" orelse suffix orelse not (String.isPrefix "/" path) then NONE
    else
      let
        val path = decode path
        val host = case authority of NONE => "" | SOME name => decode name
        val () =
          if CharVector.exists (fn c => c = #"\000") (host ^ path)
             orelse CharVector.exists (fn c => Char.contains "@\\/:" c) host
          then raise Invalid
          else ()
        val isLocal = host = "" orelse lower host = "localhost"
      in
        case platform of
          Posix => if not isLocal then NONE else SOME {path = path, key = dots path}
        | Windows =>
            if not (wtf8 (host ^ path)) then raise Invalid
            else if not isLocal then
              SOME {path = "//" ^ host ^ path, key = "//" ^ lower host ^ dots path}
            else
              let val unrooted = String.extract (path, 1, NONE) in
                if drive unrooted then
                  SOME {
                    path = unrooted,
                    key = String.str (Char.toUpper (String.sub (unrooted, 0))) ^ ":" ^ dots (String.extract (unrooted, 2, NONE))
                  }
                else NONE
              end
      end

  fun keepHostChar c = Uri.isUnreserved c

  fun keepPathChar c =
    Uri.isUnreserved c orelse c = #"/" orelse c = #":"

  fun encode path = Uri.percentEncode keepPathChar path

  fun fromPath (platform, path) =
    if CharVector.exists (fn c => c = #"\000") path then raise Invalid
    else
      case platform of
        Posix => if String.isPrefix "/" path then parse ("file://" ^ encode path) else raise Invalid
      | Windows =>
          let
            val path = String.map (fn #"\\" => #"/" | c => c) path
            val () = if wtf8 path then () else raise Invalid
          in
            if drive path then parse ("file:///" ^ encode path)
            else if String.isPrefix "//" path then
              let
                val afterSlashes = String.extract (path, 2, NONE)
              in
                case CharVector.findi (fn (_, c) => c = #"/") afterSlashes of
                  NONE => raise Invalid
                | SOME (i, _) =>
                    let
                      val host = String.substring (afterSlashes, 0, i)
                      val rest = String.extract (afterSlashes, i, NONE)
                    in
                      if host = "" orelse CharVector.exists (fn c => Char.contains "@\\/:" c) host
                         orelse rest = "/"
                      then raise Invalid
                      else parse ("file://" ^ Uri.percentEncode keepHostChar host ^ encode rest)
                    end
              end
            else raise Invalid
          end
end
