(* Example: Jail-checked static file handler with ETag (304) and Range (206). *)
structure HttpStaticServerExample =
struct
  fun main () =
    let
      val dir = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove dir handle _ => ())
      val () = OS.FileSys.mkDir dir
      val f = OS.Path.concat (dir, "index.html")
      val out = BinIO.openOut f
      val () = BinIO.output (out, Byte.stringToBytes "<h1>Rune Static Server</h1>")
      val () = BinIO.closeOut out
      val h = HttpRouter.toHandler (HttpRouter.get ("/*path", HttpRouter.staticDir {root = dir, indexFile = SOME "index.html"}) HttpRouter.empty)
      val r200 = h (HttpTypes.makeRequest {method = HttpTypes.Get, url = "http://local/", headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
      val r206 = h (HttpTypes.makeRequest {method = HttpTypes.Get, url = "http://local/index.html", headers = HttpTypes.headersFromList [("Range", "bytes=0-3")], body = HttpTypes.Empty})
      val () = (OS.FileSys.remove f handle _ => (); OS.FileSys.rmDir dir handle _ => ())
    in
      print ("static 200=" ^ Int.toString (#status r200) ^ " 206=" ^ HttpTypes.readBodyText {maxBytes = 64} (#body r206) ^ "\n")
    end
end
val () = HttpStaticServerExample.main ()
