(* Example: Inspect an ARJ archive with Pretty.doc, validate it, and safely
   extract its contents with ArjFs. *)
structure ArjInspectAndExtract =
struct
  fun run () =
    let
      val raw = Arj.createBytes Arj.reproducibleWriteOptions [
        {header = Arj.makeEntryHeader "README.txt", data = Byte.stringToBytes "Welcome to Rune lib/arj!\n"},
        {header = Arj.makeEntryHeader "src/hello.sml", data = Byte.stringToBytes "val () = print \"hello\\n\"\n"}
      ]
      val arch = Arj.openBytes raw
      val rep = Arj.validate arch
      val () = if not (#valid rep) then raise Fail "archive failed validation" else ()
      val () = print (Arj.formatListing arch ^ "\n")
      val outDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove outDir handle _ => ()
      val exRep = ArjFs.extractToDir ArjFs.defaultExtractOptions {archive = arch, destDir = outDir}
      val () = Arj.close arch
      val () = print ("Extracted " ^ Int.toString (#filesExtracted exRep) ^ " files (" ^
                      IntInf.toString (#bytesWritten exRep) ^ " bytes)\n")
      val () = OS.FileSys.remove (OS.Path.concat (outDir, "README.txt")) handle _ => ()
      val () = OS.FileSys.remove (OS.Path.concat (OS.Path.concat (outDir, "src"), "hello.sml")) handle _ => ()
      val () = OS.FileSys.rmDir (OS.Path.concat (outDir, "src")) handle _ => ()
      val () = OS.FileSys.rmDir outDir handle _ => ()
    in () end
end

val () = ArjInspectAndExtract.run ()
