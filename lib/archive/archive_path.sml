(* Archive member path normalization, Zip-Slip prevention, and relative
   symlink/hardlink jail verification.

   Implements: ARCHIVE_PATH *)
structure ArchivePath :> ARCHIVE_PATH =
struct
  datatype path_issue =
      EmptyPath
    | NulByte
    | AbsolutePath
    | DrivePrefix
    | ParentTraversal
    | ControlCharacter

  datatype path_check =
      SafePath of string
    | UnsafePath of path_issue

  fun normalizeSeparators (s : string) : string =
    String.map (fn #"\\" => #"/" | c => c) s

  fun validateSafePath (raw : string) : path_check =
    let
      val n = String.size raw
    in
      if n = 0 then UnsafePath EmptyPath
      else
        let
          fun scanBad i =
            if i >= n then NONE
            else
              let val c = Char.ord (String.sub (raw, i))
              in
                if c = 0 then SOME NulByte
                else if c < 32 orelse c = 127 then SOME ControlCharacter
                else scanBad (i + 1)
              end
        in
          case scanBad 0 of
            SOME iss => UnsafePath iss
          | NONE =>
              let
                val norm = normalizeSeparators raw
                val c0 = String.sub (norm, 0)
              in
                if c0 = #"/" then UnsafePath AbsolutePath
                else if n >= 2 andalso String.sub (norm, 1) = #":" andalso Ascii.isAlpha c0 then
                  UnsafePath DrivePrefix
                else
                  let
                    val isDir = String.isSuffix "/" norm
                    val parts = String.fields (fn c => c = #"/") norm
                    fun checkParts ([], acc) =
                          let val clean = List.rev acc
                          in
                            if null clean then UnsafePath EmptyPath
                            else
                              let val joined = String.concatWith "/" clean
                              in SafePath (if isDir then joined ^ "/" else joined) end
                          end
                      | checkParts (seg :: rest, acc) =
                          if seg = "" orelse seg = "." then checkParts (rest, acc)
                          else if seg = ".." then UnsafePath ParentTraversal
                          else checkParts (rest, seg :: acc)
                  in
                    checkParts (parts, [])
                  end
              end
        end
    end

  fun isSafeRelativeSymlinkTarget {entryPath, linkTarget} : bool =
    let
      val tn = String.size linkTarget
    in
      if tn = 0 then false
      else
        let
          fun hasBad i =
            if i >= tn then false
            else
              let val c = Char.ord (String.sub (linkTarget, i))
              in if c < 32 orelse c = 127 then true else hasBad (i + 1) end
        in
          if hasBad 0 then false
          else
            let
              val normT = normalizeSeparators linkTarget
              val c0 = String.sub (normT, 0)
            in
              if c0 = #"/" then false
              else if tn >= 2 andalso String.sub (normT, 1) = #":" andalso Ascii.isAlpha c0 then false
              else
                case validateSafePath entryPath of
                  UnsafePath _ => false
                | SafePath cleanEntry =>
                    let
                      val eParts = List.filter (fn s => s <> "") (String.fields (fn c => c = #"/") cleanEntry)
                      val baseStack =
                        case List.rev eParts of
                          [] => []
                        | _ :: parentRev => parentRev
                      val tParts = String.fields (fn c => c = #"/") normT
                      fun walk ([], _) = true
                        | walk (seg :: rest, stack) =
                            if seg = "" orelse seg = "." then walk (rest, stack)
                            else if seg = ".." then
                              (case stack of
                                 [] => false
                               | _ :: up => walk (rest, up))
                            else walk (rest, seg :: stack)
                    in
                      walk (tParts, baseStack)
                    end
            end
        end
    end

  fun splitSegments (clean : string) : string list =
    List.filter (fn s => s <> "") (String.fields (fn c => c = #"/") clean)

  fun filespecPosition (path : string) : int =
    let
      val n = String.size path
      fun scan i =
        if i < 0 then 0
        else
          let val c = String.sub (path, i)
          in
            if c = #"/" orelse c = #"\\" orelse c = #":" then i + 1
            else scan (i - 1)
          end
    in
      scan (n - 1)
    end
end
