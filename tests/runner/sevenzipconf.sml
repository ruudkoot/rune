(* Pure-SML 7z Conformance & Live Multi-Engine Differential Runner
   (docs/plans/lib/7zip.md, M11).
   Run via `bin/rune-external sevenzipconf [OPTIONS]`:
     --no-oracle          Offline deterministic conformance checks only
     --require-oracles    Fail if live 7z / bsdtar / unar / py7zr are missing
     --7z-bin PATH        Explicit path to 7zz / 7z binary
     --bsdtar-bin PATH    Explicit path to bsdtar (libarchive) binary
     --unar-bin PATH      Explicit path to unar binary
     --unar-ld PATH       Optional LD_LIBRARY_PATH for unar / lsar
     --python-bin PATH    Explicit path to python3 (with py7zr) binary
     --libarchive-dir DIR External libarchive 7zip fixtures dir
     --commons-dir DIR    External Apache Commons Compress 7z fixtures dir
     --corpus-dir DIR     Extra directory of .7z fixtures
     --only GROUP         Run a single named check group
     --list               List available check groups *)
structure SevenZipConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isExec p = OS.FileSys.access (p, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  fun readBytes p =
    let val ins = BinIO.openIn p
        val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
        val () = BinIO.closeIn ins
    in v end

  fun writeBytes (p, v) =
    let val outs = BinIO.openOut p
        val () = (BinIO.output (outs, v); BinIO.closeOut outs) handle e => (BinIO.closeOut outs; raise e)
    in () end

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in "/tmp/opencode/7zconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun runShell cmd =
    let
      val outFile = mkTmp ".out"
      val status = OS.Process.system ("{ " ^ cmd ^ " ; } > " ^ shQuote outFile ^ " 2>&1")
      val output = if exists outFile then Byte.bytesToString (readBytes outFile) else ""
      val () = rmFile outFile
    in (OS.Process.isSuccess status, output) end

  fun whichCmd name =
    let val (ok, out) = runShell ("command -v " ^ shQuote name)
        val p = trim out
    in if ok andalso p <> "" then SOME p else NONE end

  fun decodeB64 s = Option.valOf (Base64.decodeWith Base64.standardLenient s)

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  (* ===================================================================== *)
  (* 19 Embedded Authentic Official libarchive + Commons + 7-Zip Fixtures  *)
  (* ===================================================================== *)
(* z7_ppmd (175 B) *)
  val z7_ppmdB64 =
    "N3q8ryccAAQCB6aJNQAAAAAAAABaAAAAAAAAAAsHxncASB9MFwgkEIdbiyrTRrNPiY7HNtLHXsRh" ^
    "uUijeS73ueYfmX/mf2gY0q7eUfojAAAAAAAAAAEEBgABCTUABwsBAAEjAwQBBQYAAAEADIEaAAgK" ^
    "AWmZ2F4AAAUBGQUAAAAAABEVAGgAZQBsAGwAbwAuAHQAeAB0AAAAFAoBAD14BOtwit0BFQYBACCA" ^
    "pIEAAA=="
(* z7_delta (190 B) *)
  val z7_deltaB64 =
    "N3q8ryccAARTvDH5RAAAAAAAAABaAAAAAAAAADF6jfngARkAPF0AJBlJmCddssG9NiPoMXqTtOEd" ^
    "aCqmju3+FveB8aU85NdCkxTJWRhBNkJqldAvoT6OS/0vVP2L/C/P+QAAAAEEBgABCUQABwsBAAIh" ^
    "IQEAIQMBAwEADIEagRoACAoBaZnYXgAABQEZAwAAABEVAGgAZQBsAGwAbwAuAHQAeAB0AAAAFAoB" ^
    "AD14BOtwit0BFQYBACCApIEAAA=="
(* z7_bcj (180 B) *)
  val z7_bcjB64 =
    "N3q8ryccAAQvo7iaOgAAAAAAAABaAAAAAAAAAPfFRUPgAI8AMl0AdAU8GTi3FgJVVrxLTj8PjTFw" ^
    "5IlbngYi8Z8MNlPHW4F+CnEPrQu2+RhPqoUSC6LAWQAAAQQGAAEJOgAHCwEAAiEhAQAEAwMBAwEA" ^
    "DICQgJAACAoB2Mp+LQAABQEZAgAAERMAYwBvAGQAZQAuAGIAaQBuAAAAGQAUCgEAE34E63CK3QEV" ^
    "BgEAIICkgQAA"
(* z7_bcj2 (259 B) *)
  val z7_bcj2B64 =
    "N3q8ryccAASBUJD8aQAAAAAAAAB6AAAAAAAAAIokpz/gAEcAG10AdCQZIOyCDWgfS9Qc1XvAQCU9" ^
    "4XTqtorXrUEAAAD//uF7GObgABsAFF0AAGgDwPbSGUHGvv8DekLMFwHaAAAA4AArABtdAABoCUDh" ^
    "B41NWZ58QzN/FCaP44IGAUUWz+r0AAABBAYABAkjBxwjAAcLAQAEISEBACEhAQAhIQEAFAMDARsE" ^
    "AQUABAEDAgIGAQAMLBxIgJAACAoB2Mp+LQAABQEZDAAAAAAAAAAAAAAAABETAGMAbwBkAGUALgBi" ^
    "AGkAbgAAABkAFAoBABN+BOtwit0BFQYBACCApIEAAA=="
(* la_empty (32 B) *)
  val la_emptyB64 =
    "N3q8ryccAAONm9UPAAAAAAAAAAAAAAAAAAAAAAAAAAA="
(* la_copy (158 B) *)
  val la_copyB64 =
    "N3q8ryccAANBxn2IPAAAAAAAAABCAAAAAAAAAIPbi2MgICAgICAgICAgICAgICAgICAgICAgICAg" ^
    "IGZpbGUgMSBjb250ZW50cwpoZWxsbwpoZWxsbwpoZWxsbwoBBAYAAQk8AAcLAQABAQAMPAAICgGq" ^
    "Hd4PAAAFARENAGYAaQBsAGUAMQAAABQKAQCA1kAAqLKdARUGAQAgAAAAAAA="
(* la_lzma1 (1491 B) *)
  val la_lzma1B64 =
    "N3q8ryccAAMPo6nqZwUAAAAAAABMAAAAAAAAAFL5FCIAKhoIogL7+eAgbxnVGiVNMVN/xytQsec5" ^
    "PiovZrbdRpqINRGyNl/45LMPi+i3d/w2uA7agmzSz/WE7FKiHaX+GeDttQ3ENzHiqo/Yp5CKDUsb" ^
    "QHmBctmQrguD2oYY+U90wunLidTmyUvvl+l7RbbwqiGeEtsnrYEWyXI/QqpmUmRYYs3Ouxtp0wYo" ^
    "t13m84yX4CNWG8kXHY8wN5QpkcPmNJEcrqT2c4VQUR1pKSfeFEVa/lKWm0hkM16KjYfG7xihxIA+" ^
    "UkkKedfTTiPCU+EQx1ULjyi2cDxFpHlz9jk2UOOIAfES6iTJ5ZdKY53wrkVVpXHIyiWauOrccDrb" ^
    "UArfYzVzXUEdF4ahgmBfAFCnLU2KXe0OaLDkFu4NvCGrgyGQ3dVdDu3lU9af9NRCcg4kMAwk+gKf" ^
    "x3sOwjtokHaoi+XFVYQeLaiavNw3DIeJNfCg+M1ekR5dBZmQ8WOQzo7nsycm546PkUT9894Qtbbu" ^
    "fccfk3NA29mRaFNKZ9nblxMGOU6zKayHxM10gZ1jruUq466RAvONDprJ2QC8ixdBZva0RudQbzPg" ^
    "GkZiiGEVByzMDntPAa3gySmM+WAaM8VCHBDc/GLdR5Va88Dqq08zsHqmC75DL74ySHhoeOcD0CLm" ^
    "HTL0AAfE6JUbPW48hzAagrjexHEp1XQdl5PCpQXQmkfvV6Q+rUuA0dmFni3AWqoLyyYoLgyPq5if" ^
    "PpjQRoq2LkxpKK3k8C9JmlJp7w9ZIvpQYvmTAsDLaIoJmGWx75LQnrhjasBpWKuwILhsxjg0x7hs" ^
    "z5q9RiACW4qoT1FflTLkhGmE9iQwoK9i56F/IYOwR9jRwvk6j0RvyOa1teXe3JbzVpnYQQiZmcxT" ^
    "QgoRU3f+/brxIlwLFLJ499XYjGmErYqAZok1i+Gvp29LdYn0nx4sZt4Cf//e7/dr5ZsNetQq6HjE" ^
    "fCGY49xLm1JKJp9md6oaSa78OevhwRpzzPFlTyWZrAgPN8uDACGxrlpj6bSctIEcJseU/Qi1hQjh" ^
    "ljGho23utVP+juGQpbLt8C3R3gWNcM/G/vmnonBGnLZIyhLZevzWZX4sh1NII4esx+620gmUQaYY" ^
    "r02UlIKK3nKJ1Ecmg7OGaP6gu4LORaq1eNmFk0aD40CpFekTocGPeJZ6YjFXx+DsZIO77WDuigiT" ^
    "qSIHilVb0Kkt7P71tL7vatvWo/Pepd09xOJ5AADFe3BuhQMCy4sriCt8XhEjBPbqLemO1JkGTKe7" ^
    "di0miDUCCyaJndZQsPbT7v68cffJNnY0Vwa9l7QsDYojo2ZiPjMwrYY3jE61pbOYbHe8VjF9Cyht" ^
    "xt/1MTYIOT2N57Fo6vcjt0TKzncnYeMq53tqdChrfX/CEYwp/1zfuBFNLPSG2wRTchc5TlDhEbmk" ^
    "wPlTYA8X41bEAWCI1X16+YDy1gmUDYNkv3KWnvSMMLpUom6PtpP8R1YFFJ5Dj1vimkA5SiVjr5W2" ^
    "q/QXlIl1hy6PEyXkJqJ6EvLlSLtyQ1xJIaTMksverpSMGrMe7qS/4cy+wYa5pyhw9Tc0o/ZTzpMe" ^
    "FsuaJRCGKCyI17UEvO/pV+A3Q5Z+6kW8cyJ4xEaph56OqL5F/jT87nzVtodN5lsTv4vq4HHMbuu0" ^
    "L9QKSV8BxS1Jj4INl6L/wjn/7na6hz8mt6QM2wt+8pLhq/jEsa0u1dVUMGcngB9V7lykwMYwTRpu" ^
    "sMro0gRlYfzy9rJH1O2c6zVoOfJsiv90W53tsX48ArZzYxBDDtf07qofN7/WLrFBAw3fg9mUdYy8" ^
    "Bs07VqAsjx7SsWIB44QuOkke6XEBgiU0XXHmE876nX8mtgCfAN7zCtmUw5+ajEoBBAYAAQmFZwAH" ^
    "CwEAASMDAQEFXQAAAQAMixwACAoB5Rz83QAABQERDQBmAGkAbABlADEAAAAUCgEAgPemwuypzAEV" ^
    "BgEAIICkgQAA"
(* la_lzma2 (1492 B) *)
  val la_lzma2B64 =
    "N3q8ryccAAMwU48vbgUAAAAAAABGAAAAAAAAADRrvYXgCxsFZl0AKhoIogL7+eAgbxnVGiVNMVN/" ^
    "xytQsec5PiovZrbdRpqINRGyNl/45LMPi+i3d/w2uA7agmzSz/WE7FKiHaX+GeDttQ3ENzHiqo/Y" ^
    "p5CKDUsbQHmBctmQrguD2oYY+U90wunLidTmyUvvl+l7RbbwqiGeEtsnrYEWyXI/QqpmUmRYYs3O" ^
    "uxtp0wYot13m84yX4CNWG8kXHY8wN5QpkcPmNJEcrqT2c4VQUR1pKSfeFEVa/lKWm0hkM16KjYfG" ^
    "7xihxIA+UkkKedfTTiPCU+EQx1ULjyi2cDxFpHlz9jk2UOOIAfES6iTJ5ZdKY53wrkVVpXHIyiWa" ^
    "uOrccDrbUArfYzVzXUEdF4ahgmBfAFCnLU2KXe0OaLDkFu4NvCGrgyGQ3dVdDu3lU9af9NRCcg4k" ^
    "MAwk+gKfx3sOwjtokHaoi+XFVYQeLaiavNw3DIeJNfCg+M1ekR5dBZmQ8WOQzo7nsycm546PkUT9" ^
    "894Qtbbufccfk3NA29mRaFNKZ9nblxMGOU6zKayHxM10gZ1jruUq466RAvONDprJ2QC8ixdBZva0" ^
    "RudQbzPgGkZiiGEVByzMDntPAa3gySmM+WAaM8VCHBDc/GLdR5Va88Dqq08zsHqmC75DL74ySHho" ^
    "eOcD0CLmHTL0AAfE6JUbPW48hzAagrjexHEp1XQdl5PCpQXQmkfvV6Q+rUuA0dmFni3AWqoLyyYo" ^
    "LgyPq5ifPpjQRoq2LkxpKK3k8C9JmlJp7w9ZIvpQYvmTAsDLaIoJmGWx75LQnrhjasBpWKuwILhs" ^
    "xjg0x7hsz5q9RiACW4qoT1FflTLkhGmE9iQwoK9i56F/IYOwR9jRwvk6j0RvyOa1teXe3JbzVpnY" ^
    "QQiZmcxTQgoRU3f+/brxIlwLFLJ499XYjGmErYqAZok1i+Gvp29LdYn0nx4sZt4Cf//e7/dr5ZsN" ^
    "etQq6HjEfCGY49xLm1JKJp9md6oaSa78OevhwRpzzPFlTyWZrAgPN8uDACGxrlpj6bSctIEcJseU" ^
    "/Qi1hQjhljGho23utVP+juGQpbLt8C3R3gWNcM/G/vmnonBGnLZIyhLZevzWZX4sh1NII4esx+62" ^
    "0gmUQaYYr02UlIKK3nKJ1Ecmg7OGaP6gu4LORaq1eNmFk0aD40CpFekTocGPeJZ6YjFXx+DsZIO7" ^
    "7WDuigiTqSIHilVb0Kkt7P71tL7vatvWo/Pepd09xOJ5AADFe3BuhQMCy4sriCt8XhEjBPbqLemO" ^
    "1JkGTKe7di0miDUCCyaJndZQsPbT7v68cffJNnY0Vwa9l7QsDYojo2ZiPjMwrYY3jE61pbOYbHe8" ^
    "VjF9Cyhtxt/1MTYIOT2N57Fo6vcjt0TKzncnYeMq53tqdChrfX/CEYwp/1zfuBFNLPSG2wRTchc5" ^
    "TlDhEbmkwPlTYA8X41bEAWCI1X16+YDy1gmUDYNkv3KWnvSMMLpUom6PtpP8R1YFFJ5Dj1vimkA5" ^
    "SiVjr5W2q/QXlIl1hy6PEyXkJqJ6EvLlSLtyQ1xJIaTMksverpSMGrMe7qS/4cy+wYa5pyhw9Tc0" ^
    "o/ZTzpMeFsuaJRCGKCyI17UEvO/pV+A3Q5Z+6kW8cyJ4xEaph56OqL5F/jT87nzVtodN5lsTv4vq" ^
    "4HHMbuu0L9QKSV8BxS1Jj4INl6L/wjn/7na6hz8mt6QM2wt+8pLhq/jEsa0u1dVUMGcngB9V7lyk" ^
    "wMYwTRpusMro0gRlYfzy9rJH1O2c6zVoOfJsiv90W53tsX48ArZzYxBDDtf07qofN7/WLrFBAw3f" ^
    "g9mUdYy8Bs07VqAsjx7SsWIB44QuOkke6XEBgiU0XXHmE876nX8mtgCfAN7zCtmUw5+ajEoAAQQG" ^
    "AAEJhW4ABwsBAAEhIQEIDIscAAgKAeUc/N0AAAUBEQ0AZgBpAGwAZQAxAAAAFAoBAID3psLsqcwB" ^
    "FQYBACCApIEAAA=="
(* la_bzip2 (1518 B) *)
  val la_bzip2B64 =
    "N3q8ryccAAOvCGafiAUAAAAAAABGAAAAAAAAAF8qYGxCWmg5MUFZJlNZ3ZjC+QACMl+AABBA9/o9" ^
    "P+//4P//3/BQBeG2W1tqXu1bruxUl3W60JTSEyZATKT0mptNMKeoPJqaPJPUB6nqACUTCCmjST9S" ^
    "GgNAGgAAB6m0AJTJJlMhqmantKPUHomxIDQABoABwAAMAAAAAAAAAJEgjU00ZUzZU00bUNAAAAAA" ^
    "UPkk7h+HptJvUfb0yx+d7d+AUw5oUR3Rhd3y+9dd1fXhq60f3+crxigJjkSYFhfT8tt/Pp319u3b" ^
    "4Sd/rvQo8pL94F2Xd4Vrf8lDqtvcY8MIfHKpOK4+nRvJznhy1tK7R1m9nV+FygsZ98oxksvceELS" ^
    "LjM5LQgYk97IX+9WU5l9/spPaopzs6f5WU6n5jgwzKd/fSsuN15Kq2FVwQbsDDCW1wanddGxs8kk" ^
    "hrad1WgSk2KDbX1MtKFs774nlk9bO1ARWRVnrE61bGJQk5Ojp4TmUeOT6dMYYu5hvhAinjLKN18l" ^
    "twzOhSrOln1LoYWLptYoQ0aIkZYHsr5lKTeeCzjZ1c1FYjszr0nKt9Mejj5McYiuG3dbgqZgVOji" ^
    "PfWnPxXTdRzzbMNuQ46j1iHuofvbRdusp1t4+Mi3wmcxFua9PheeJ7SesH73rrZ/aPd9q5Tqjmn4" ^
    "HeoXefaVh2GFV1iR8p+9uqpXW+jQo65BI40bLxPoqSS5WnmvESqqqoUGgukOTW20xnwM37jNxyPb" ^
    "s5DgqGZvnd6elZPfwwtF5WjC1FjgYS4HIjdb0UQ0hFg10WV2GhaQMEFMFlE3V5MaOlxJV5BZyF6E" ^
    "foOVN2ejj6ifHDHY+ZTAKGLoz5OOtzObGaws7QyddGND2MlNsKQqZ3A8lWpVXJkoNljkpYzKCch3" ^
    "4GeeQRGRhpx5ViVNFno1RSeKbZFdQSSOCDGZGLak8bou0HJTecCEOF7RMCbNMA1KG2VsIY8thac5" ^
    "K4q3wksa8KEWbksYGuUqhsxahJF1M8r3R2Y4RQcLKOq8KbtmFxJlm2WkDRqR4SJtBRkaSRB50jGJ" ^
    "2HZziOxc9ggjyypBLi/PvexCTeoHEqH2UvY3obkdJUxznIY6CEq1nZT0wHR5I0/mcy1mIAaN+acc" ^
    "RBmXgM/auIUZBVjGL+y+NLWxoBn5z00qMP4MRq6KobcM5OYQkjUkhtMo2KE7tFYdEZpxHFlCLko2" ^
    "NVCqz3cmmO6KKnNWVBg4UToQmyTbFtpSri9p2Rn7dOJqPFhXKdTFrSsFUv2NQirgcK9SNOqmXtTz" ^
    "6WumvXSKCdr8FijAbIOXF9sglDNVKNweVdooYXyuhSieM8NDl8rA3EtEjNmYwIZOYglxkIh9G/IG" ^
    "zr3wl0tIaY2nOE2JgfInIze8RlyCaT+8wgUs9SzD/bOF9wi3EfVaF016YGtIFWEmF7jq3iGJeH6m" ^
    "/NAcrv7/Zf1yZm3aBQTwLk0onZFprjcBAU3rmztshNM4TXPq+l896cJfGbQGKpMXIOhWTWJd1Wb4" ^
    "NcNKSRYrKGUyC1tYulmIcgTjyUki6ROZEJJJM1k4moIki5pOakFCIQE9YtQO5VK4RQiAu15WtGEP" ^
    "GDJb5LBB2dSXQK8vvWIDBpOrPMNFS2ylBt3W0RBxPdLRmUCWRdxYIG64buPYffjEhKELVDtATVOF" ^
    "ChjKxDAlQNU3rJQXiLSBtQG0Tv2xVVsFlHHeiOpsyZ6O6Mg7pRmYpOhzjc7sZsczc9lpotNjGMLz" ^
    "BozuKdy1eWjit8s0gvKEGcCDhPcrc+dX1o5ibIegQkY4SmpQtpeWTtN3SykUNxF1QaN7BGAyGtzn" ^
    "MMaSirkkk7RchcwXmlgLGaM3K4Fq3Q5Qre1INiZFbyukUxG6/PcGJdOaIVBEmkDU4YSzUIkCGTG3" ^
    "2bX8KnKtRNTZgxz/8XckU4UJDdmML5ABBAYAAQmFiAAHCwEAAQMEAgIMixwACAoB5Rz83QAABQER" ^
    "DQBmAGkAbABlADEAAAAUCgEAgPemwuypzAEVBgEAIICkgQAA"
(* la_deflate (1444 B) *)
  val la_deflateB64 =
    "N3q8ryccAAPOtvrhPgUAAAAAAABGAAAAAAAAADV0ba21VUtz0zAQvvtX7A3KhPAaDjyGGddRGw1J" ^
    "HGwH6KkottoIbMtjyynh1/Ot7TRNGQY4cGjjyLv7PXZXSTaacrNWdboxW02ZaVxt1q0ztiTVkKKb" ^
    "jc01mYYCW+1qc71xtN5RYgp6b3TpfuTaU2XGAU27/qpTR86SQ9X0Nr60zqSaal3VNmtTnZFyXcja" ^
    "OmcLslee26DAlcn12POESjdkysxsTdaqvDvGd+KYY4LNxrZ5Rhu11WCa5lrV3i3skxygZWPKa2qc" ^
    "croA21tgfW3KEq+AzQc9NJG8IlXuKLMeOI+oQsUG/mhHhaZvpb0h1irpxuQ51RBrrnZkHDITLmLz" ^
    "3N5wVdN4pnS6zKDVWThTFKo2P/SxMR2vthk43JfcvPH4VKUOJwcJDeJuKaNBNRcsXQ1sIMO+RyS+" ^
    "p7py3L4cbukMcsFrRAqkA2psW6fIfGjKNG8zpjtOO13jTV/0xKPue2bTliEVm33A+4dGo9D9VtPd" ^
    "Vj869m3gdoAC5cbu8SB8mEZb83OlaubAGPTicZqrFr1aBRTpa/bpwOtN30gmprJ7Vg+QKNKDXqF2" ^
    "pp0yefMah3d248nweYni9W6c/uYtY1w2bVXZ2l2iptP1ZWqLqtZN89ukm9o4fdnoP2cUrtZ6/JJP" ^
    "naqfFMrhHH1P/8LMYXCqdo3VQHcLZcrX+0rX2mUYsUOhdWvyrM9+/PjxYVjm6pvuTkc8eFfmuuWR" ^
    "SGtTuWY0TI5qv5vcqHq3f0HoDY6brmn7gWeRvNuYFgwko/Amo8SNyXS+oy0KMOJhkWFN0WDbln0/" ^
    "041Ov/2yNxh3dBF1DpcFchmx6JZRwwkmYLuJ4IiUBxweVRVQEbKzLYZTUr/DPBPd7pT6pjeVqWca" ^
    "kSyLCw8Udb9pnQUbW2FQt7r2nCk4ltciV0MuJLoNWaTW+9ymO+tATIGBvd28BgjKedlv0PrL51ez" ^
    "Opf3fdz3wYP6AgUtckGT2lJtrcnUGm0o0API9g4X/cP0hJ4/ffriMf69oreqhWn1w+bknefDji6m" ^
    "YQt1vdUZUiN9/PtRZh1lUw62dSdrU4Iqm1o0o8GHuvu0rfMKm5krk3bCR93UVui5cbjGeE7QZzyw" ^
    "H/h3d9hTiyno3PKQBC3utfdsTMeM+Ko96mDRNg4CnBpWQ63t9s6FhhEa7rQRX1v9fco1Dmgs6R4V" ^
    "IOIyQtNr5N/+cFW2MQdXynSjyms27fkvJJFy16SO5OFO/R88e5K8Mcd3Pic9sfUwp4XC+hncyLeN" ^
    "6LrWVb0rAIOQTGVMcXiWfPIjQXheRuFHORETOr2gZCrIXyXTMHoYn9CXL36MiAcPyF9M8HdB4vMy" ^
    "EnFMYeTJ+XImkYUykb9IpIhHJBfBbDWRi/MRna4SWoQJzeRcJghLwlFX/dc0LzyjuYiCKb76p3Im" ^
    "k4sO70wmC8Y6CyPyaelHiQxWMz+i5SpahrEg5j+RcTDz5VxMxp5cAJHER7FIKJ76s9k9OacCbPzT" ^
    "meCSLAfZkQgS5j08oUYAL0BkNqJ4KQKJB6gW8yWQL0aExCBcxOLDCkF4SRN/7p+LmB4ea/fuaWeX" ^
    "g1Uk5kwOguPVaZzIZJUIOg/DScyFYxF9lIGI39AsjGOOWsVi5E38xGdgLgFP8BrPp6tYsjugnogo" ^
    "Wi0TGS5OaBp+gn5w9JE66WwMFyzVgxVhdIGiYNW7DDWfpgLnEYqwqiTy2Yw4iWSQHMIYGxKixDto" ^
    "pIU4n8lzsQgEvw25yicZixM0RcYcIDtYtBmYq04yYlgQHo9ncNS1jOQZ+ZOPqDHZBy/hguw59JYF" ^
    "08HusfcTAQQGAAEJhT4ABwsBAAEDBAEIDIscAAgKAeUc/N0AAAUBEQ0AZgBpAGwAZQAxAAAAFAoB" ^
    "AID3psLsqcwBFQYBACCApIEAAA=="
(* la_zstd (371 B) *)
  val la_zstdB64 =
    "N3q8ryccAASxww/jMAEAAAAAAAAjAAAAAAAAAALoBlcotS/9AEgBAABQKk0YBAAAABEAAAAotS/9" ^
    "IA1FAAAQYQoBAAYQAii1L/0ASAEAAFAqTRgEAAAAFAAAACi1L/0gGl0AACBhCmIKAgDAoAHYKLUv" ^
    "/QBIAQAAUCpNGAQAAAAWAAAAKLUv/SAnbQAAMGEKYgpjCgMUAAgY2Si1L/0ASAEAAFAqTRgEAAAA" ^
    "GQAAACi1L/0gNIUAAEBhCmIKYwpkCgQUAAgYIxsAAIEzB65twNMJF7r5Qu1zBlxZc0chuayCX6+A" ^
    "r6SUm2UsqfChJ8t4GBCEdTRBmW183PkBgKnHNd6gDCGDeYyDKs91bqdKgrAxW9+RmUt6mTT0lSsq" ^
    "rY4gFVt5FwODRKltZYd/MZCfrHEK/hQ52jJ9RtsdrNVNM4YSibP/sApGmxBVowDoAAAAFwaAqAEJ" ^
    "gIgABwsBAAEjAwEBBV0AEAAADID6CgF8EAMUAAA="
(* la_arm64 (2285 B) *)
  val la_arm64B64 =
    "N3q8ryccAAQ3H03ecwgAAAAAAABaAAAAAAAAAGH/qb7hEt8Ia10AP5FFhGg9iabaiuGGIqLC1yk5" ^
    "4D6lqdRay7swbKy/YsSa/Vm/Rc+k2cYNSMdT7G4f1Od3KFxBfkuei+JMEjAFCCotOYDedAcyafBc" ^
    "OEiErW4By5UKd4PSKORbmYWbrx7U3fUlDYxQW6jUjL8Y7q40TI+RurkCxjr0+dridbJxdzpmWc+U" ^
    "xiLA6JdEpeDBonnAJbji39M8ISoPwLM7WQ2Diz1kgzw4fL9X1lANnF4YNT1pITYqodoHeIjUOio5" ^
    "3BL3v/2wPgoV2fluYlzxljcV2P327IET3ukv3FQv2fMVkI24E3MZm94WEgLMBkqZtjsnfLZYR9Le" ^
    "UyoG8LvWua67q811hwR8b54dmxnQU9FCK3lPaJGuX9PbKAjiCERPRsubWPg+NNDk/w/g+dpXGs1A" ^
    "EjKG9vJ45RWvP5ih08sSxBtW6M+M/Ck2/FnCU7b9AYlA5e/UHiNnHzinQ8wD0VQUID2JXTMPlSDi" ^
    "TpXdzCOH0fUz919QVzj/nq1hlKBurFY8Gd8HMBFqpsVqebWHv7k7/Vq2lXeUcxoUHjs1WY3e8Ik9" ^
    "qisYE7+B0fcYY9GnmGkBqXWfj8B02ayYKixMSFKCu4W+NqBXbJo7M2sS/2zolp1G/2yDJdvYRPXi" ^
    "fGRaPPSjZ/v7NTK4INMoIxpEuYEPjztyQ/w1mLG7N8a5wxN2/P8kHrcLwRfaumTkjgI3Q4LE4Mon" ^
    "YKNQ/LTgAQXp0AZAy6vedUtpblidwou8N1KDruVi+q4H+Ylm5nNTHofjp0rk2yuLHOIhio4n3OVR" ^
    "gcEq0496NaQ59EYtJJNe0nlotCe3s54hPwOdmNJCoJ/tXiVmrMpdXyGaVmdh+oa8cjGJdkqy7WON" ^
    "aWkL1vKyKlVIpRgcA4i4D/JIa8h3lQRYsFVVCUULBc1mY4oCSwlDNeC1TonS5e+j8TwGfQMmPeLz" ^
    "RccME3VBk3DLVak0BGoey9Ko5hsbTdAZnNWd6vKvPN0cQn57bONnrAmUgl6IosOqyFaO2IX725aO" ^
    "AfCUX1PwbuCMyJnCFt4U1nEYYvgOAb/bIR3GCddgcVMztikOyXep0pgnVvyRUvVuifKlB7CSr1Wa" ^
    "oLwDPrhOJyU9ksrZ3+cXGSysDlmUQk1RK2zAChFXkV+CtAviOQ3VK/cDVrXKyHkQVAyafnTxEAsb" ^
    "iVerk8iChFBmh2Zm7ihSdp+h3kFqXA3msX0M0FfF2p+b9QAxhitvUCTuTGNCMp+JRlA6WRnuKIlX" ^
    "pGLwHSP6E3MxU+wTgR86QRkC256B69KBg9gPcC6zoouSH6WW/PxRHb1P3gaVPq5JOEDKEq5l5v43" ^
    "akkG8XMC8u16KyXqvfkEKEu4JDhmrVmGE6zcvuYu8cY6peAMortUG4ywML3sL3a4S4csyRpw8s1t" ^
    "OthbfgWrIeZYcvrdtd3HDDvfZfLH7ou0csQYZ7awlAIghGqzDNuIy5Ywr6wNnaW5AU1xMqfXu7oF" ^
    "LFrXWjH/5uAff5bz0PNbllGY1EC9wxomYO0ViSEyVOVcZ6UuCOHZOgkbtkNA7DdiQNt/6h+WvYWK" ^
    "QAldWn5suT98YuDIaycjdcPLTGaHFxmmavWrLkUz3Os1ty2/oytzUUwa+iQbZoDwlnLn6K/zuGtM" ^
    "0lRvpZJ141Ijl5bU+zNzsMot02UjVPQr9QloVezhAsOC1c6fTT/GoU33SzJxS6dI5+Hh7VELv/d3" ^
    "iud7BT+QXxkQSbpsTmC8bTR05hjfRZd2QcncNJObMQsPLUHbSOhjdzKMpUQkNZxidSyUkQk95tKA" ^
    "rT/sEM6kb6ovm5VxXIP9PFI86/6Ks5+yJC5bmm4hY/1uh3y0NfD0DXqM2AIAjvR7R0zImmbMtINP" ^
    "lvHtEqp/HdItZb2T4oUce4wzv65cCOv+swNerMUf6NCKsD67wDCUM13VUne3Qr4PBSRnNk3QRQ9u" ^
    "6VUC0fC7L/ikunuXiSHNJrENMxbsTcKPAPLh/ltNjnMj60e0vwORIeDZZjvGPZXdi7DDQu7f18JG" ^
    "1HRI9Qjc4OAdshtG/hKYzi/hkmM3wfK71ym2Ab066c6La8B6JfgzDXvnrxFMmv87jOemnqSeh4w/" ^
    "TyspKMa2JiEpNcYYCjWWfeBPpQN5ry7MMIA3JVR1he0SW4PWOMUbgBunjKbQ2s0ITrzS6eIy4Htj" ^
    "HEjLpRiiyBJBJjRKBh6X/aVx/ypBsBTCWtQbYGuvQ2So52hMCRY4Rp3LPpZfEiMQWizd6DicEqM1" ^
    "Nnp8Mu0zJIFtl3DmpFxMR61TQ2kmvTYtd/gKcSNo0AoeY2m+b2WBQMYK0HVPzIf2ZokFkvbr+lv5" ^
    "YtiH/XqWwdLXtn0ahhoelZXXpjZ88cEfQ4QjroNM+5VEwnIsfIY255dYCxtjJDt3JqsZfIAlExNW" ^
    "Vk/B8mn8h9uv4CTrljyyGpPpMN/s5GBs+mKlIOoG+jT7jsfrrS8zWQ1kT37lMMu6R5+KGzgV1WqD" ^
    "ipsMNPxf2wZcMVKyfIfcWqWZ0dr8ldJ5W0QEIytB/zBTYhWHzCjjpdmcAHfWPKVrzSsXvuHiaBJx" ^
    "r313FNuWAJrXgcdCFvgl7Ed3ZLc3xMV2Y/w88TysVyQ6HCUjjtZeRbhMLHKr0gvDJEFqPb3E0MqB" ^
    "HuhfSnXmcxfwThN1VcnAzyvMi6v8Ry7h4QWjDUCj+osO0sC0ytsA5Cr8g/gW7D7/NG354VsAPb3u" ^
    "LFd+dGksdCUc1omKBPUOhfV39XXyKWhQ4eXnrYYr0RIr8xVSccIBzWbzrwUoDrFIz5rQAiM5NPGX" ^
    "8T9j6PHIQgWRFppQrOxMGyASErHDpYHiIqQH8SQIEvulqSh43bNH2ThwbZtl+sXqi3UWBLZFbtXO" ^
    "nIejsmbhYKHg4CLYTSFZF34v+rKefPI9KOOT8gABBAYAAQmIcwAHCwEAAiEhAQkBCgEADMHgEsHg" ^
    "EgAICgGU1ZfeAAAFARkCAAAREwBoAHcALQBhAHIAbQA2ADQAAAAZABQKAQAyVbTZX7fZARUGAQAg" ^
    "gP2BAAA="
(* la_riscv (2045 B) *)
  val la_riscvB64 =
    "N3q8ryccAASDEM1ZewcAAAAAAABiAAAAAAAAAPutLMTgIScHc10AP5FFhGg9iabaiuGHeV2u62tt" ^
    "jOtRaWhH/gUiXkaEN+hXvj9+XVJYzV7LlizHvC4F1ObqpwTBfpf98NGkcp738mzXoFjxdzWUsOR2" ^
    "JKorJQUs3QNqupcdOTw2rbmeQKQ/c28MVskhcCeY8wf4+dnuJf+CGc6IXiR4cHGaPzqLQqJEiGJu" ^
    "OGazPhINhkecYmfTLa0fdQ7mEYkQMeOgP3gfOo/KTyDLvtOqt8aaYq0VSC/aAC0+pm0DoqGlnfdi" ^
    "VBUl4fkCPuC7Zc67VLuLcJQsl8vukVFFM0MUUinuUltsshCp+EpXEp2LyjdlE2gsJ32dAgiHchFq" ^
    "csEOrZzSfJD5it+xXIuppoePL+3ZVWyzJ0Utuc1iwJUnwJIn+JRcb+c6gMp8Mvji5kJ7OIuPAv71" ^
    "J+L72CxYuF1R1Lo8u3YfFaAc5S5R7KXkVSsnNqTscE9xYtasmw82comKylMjcH8DlNGzCBO2htQt" ^
    "9Vxav1InQoDcCdia0a6gWpojeMtwz1HioEHWeOvBFett7xRt8KfNaM6hOsjUzKF48eShAhBtt8As" ^
    "ODzV9v6zkO+Rl+3pG+fWmMK9KnOCQjpWoY3OZCD6/W6ucgbnNSOd097t7G4T7CfX72E/lTVUrOyh" ^
    "tF3F9rdgNsnLcCKw8zdSAdGqzV5Ik5Xj0BQTo3FzqZQQHNjoIfBVvlQoEUrD6ISvpc9VG49C3JQ0" ^
    "tG3EEmTnxbM9BdvhjVQFQ+GLcLlbvtxEutav0LwiwjO1pzAZ2DDn5SxBG82t1wrOI9paS+vd8GK/" ^
    "LwSAzxbykjJ1fYOH2OoTjkcFolqmi5gbZiOfeyzvA6KsmTp5oitD3CsHJxYwKHVEpa7oetUjhQwM" ^
    "HyftF/qqpr2jlrQsd1cGgemY9sH/ockTEFB4IK7qEdOUp8EJ6ULYgGr7j/HPBMuy6kpx01i5bARO" ^
    "2iIwS2gvoNYK3z7erW3KPiX83l+lYusVLpf8DnPUreSKZdd/8t77sQ9VLjCMQoNx9gCzeMF25LzG" ^
    "Zy2/BujjuymYrvWISY0FuNegx2GYl+3TEORJpdufXflqqzjZPSMxWCyxRkBl53/S97HglN92WWLd" ^
    "4L5aDPsZb7ShPTkiSit7FtXTk9sdK0YyvGX8g6Xfyw9SzoVS8MP5q7VyV1FL8jgp7q00BX7qJVQS" ^
    "NbMT/UjkRs6P7KtIJtdikFwY7E9Qodm7dlaT3j66w2nzkeIv/C2upmjvctZLLlBiFKMUS7gCsmeb" ^
    "S8ezb8UnlYMDHmrsLvHlZZZMmvL1XcEUuJ7msFfSWT3g02k9PdMJc76Z1z4/wauLI1gz7IJ5x8fV" ^
    "M7wKpmQAl4cg+On4B68fBtXWx9ZrqOVqS2ojVXZjM4RyplcWQvDVFac2Cym+4uAPcyXeZHM/KiSU" ^
    "eS8YTb0ptGrO4yHkiKfG7l7cxLLyBoTGcvZdVvsUj7hvCMhn1CC4FDBWpsb41K2uaGLiUzC2HobE" ^
    "RB6c00IpbCPZvp0Y/AiDTuo3LtwT68IrRGDqDahgvB84f343mUPhmXfK0TpW4cC5nqOtkbP+xN6i" ^
    "6dduyv4DcBiz19lvHtOWB+gc/zREQCjKOFwuq2do/xq2wPWR81bIcieyKF8ax77n7XArmAmVmCny" ^
    "ybFTPZW1aMDevKVtQMS+cOOrF0KHjDOXezYxwrb9enqSQ6i9GwDrL84sJ6BFJO9ZaR9Jy8Ro7P9p" ^
    "a1B64J+kLoN/iFUY+9EG+e3QZ/SskfIX4/MfApFmI65wx2npIec8JzbJoI6TfLqOe1RN+ORd5/B/" ^
    "78h1bldVj0pyAZllkS09w55gGZXuQLl3EAjVVQrJiJ1nI6V7cCE59aPe3mJHmUaHA8n+WgeOj/xG" ^
    "zEX4IDhDa8ookwuhTGx7nuO/n8mONrqkPyZp3xDqxTkiq4OyjLN3DMFGVEN3+ead+WT1bOf1onCL" ^
    "plqct+mSrty3sJQXqHlaq1aigWrkNS4gqGTSneyclbXHjljWESoGr3zJsB23e/w2zq8CRRo4U+yT" ^
    "NNWmuA9TlZ7z8LE1B4Q2vyJuRbouD5/5GtS35uA4JcIeAG3QSzuDgtYeLdQULLXGNBmkXWKc67qg" ^
    "Biy/Qtkbrc4LpSw1Twed3vasZZ7Mm6sevDVyXltmd63jhDfe9VjJpd/lRo+zkx4XSaKJfsJh2r3C" ^
    "6dz8YEXbbCRyQoVRVpgNts6IJL9iYYGJw+j+zbYkWS3EC2O6Nn1Ckp80ivnrGYi3KoUsvtn9JJM2" ^
    "k8UTWIbE08qOsx7N98GgSgB/1h68H8WMKhCy7W/x12XFVdQtUQ4cQBDw546H6CaONRe1Hkkdqovs" ^
    "94kViVr7P+kbE2xW5k8lIsJvSz4KifP8BrnFhe+UJCHwZv80pqHvmFyFnXJoZZ4Q/W/5knEAy2UL" ^
    "6u1KKy1hv31j3HWzIFJrjiGm0KqKAGQ1bAAi1uUrxcQRIAC4JlkHVHVXr40MFHNB8OkXRf7agGWb" ^
    "7E4Ezih05ibCXyoWsE2vq3jwhk1ygePkl95Lm5HjwYKk2Y4qvcbMOYMEl4aTSyi/809RT2mxcLDa" ^
    "L6SPC0/iNAAAAQQGAAEJh3sABwsBAAIhIQEDAQsBAAyhKKEoAAgKAeck7fcAAAUBGQQAAAAAERcA" ^
    "aAB3AC0AcgBpAHMAYwB2ADYANAAAABkEAAAAABQKAQBw+rwwwijbARUGAQAggP2BAAA="
(* la_symlink (188 B) *)
  val la_symlinkB64 =
    "N3q8ryccAAPLzxX1fAAAAAAAAAAgAAAAAAAAAF2vxPQANBlJ7o6G8ydc2QZdT8nvOjgAAACBMweu" ^
    "D88n8IwHyEOAg4Fb/6yAHVAaA5GArXqzK1bBOJqT9TgqfDHKa6CCsX5KF6ZfsD+wxsTJ7Ii2tsOz" ^
    "c1KGoDhZpeBN7DtLN9AcvxQWKd5Zr4D6HcRgpcjmDJ09VGAo7vKNDAAAFwYTAQlpAAcLAQABIwMB" ^
    "AQVdABAAAAx2CgHhwO8aAAA="
(* la_enc (145 B) *)
  val la_encB64 =
    "N3q8ryccAAOCr+qIEAAAAAAAAABhAAAAAAAAAFj/bGq5DYjQrC1ro1q75TXf0UHZAQQGAAEJEAAH" ^
    "CwEAAiQG8QcBClMH2WRtZJq/DtUjAwEBBV0AAAEAAQAMCAQACAoBqGUyfgAABQEREQBiAGEAcgAu" ^
    "AHQAeAB0AAAAFAoBAACGNqh5sM4BFQYBACCAtIEAAA=="
(* la_enc_hdr (198 B) *)
  val la_enc_hdrB64 =
    "N3q8ryccAANRIXJ9gAAAAAAAAAAmAAAAAAAAABpax2mOWrqfd7a1ZaNBMYhQiWvQGsnBfkkay/HQ" ^
    "XBOBu2bPs5JKmpm341p7Jd0wnGCbVjFcomL/ZlXY03qBVxd6mIOYY9Q5Tc1UwpeKFzLslyn3LOkF" ^
    "4rKHeVOmxeXUqu9CFAVF00x7gs+D622Asq0Cc25+Dpc1cvDJXakl4KDJRM9kxhcGEAEJcAAHCwEA" ^
    "ASQG8QcBClMHTxry5UUdLtIMYQoB+2PQJgAA"
(* cc_bla (512 B) *)
  val cc_blaB64 =
    "N3q8ryccAAPv2CacvwEAAAAAAAAhAAAAAAAAAGvj3OoAHg/LhxHYzmaRD4Meyv1wheo6ZgyG60av" ^
    "sfANqRHg+Ctyhi5M9d3btPI7+JEqqxLLAwGqpOeY9pkpjEGS1NGGsaImtFyMIlur35XE+7RIb+X6" ^
    "nABbF3g8YS6bcah6n8ol8rnjZMiklvM1DIlhaGV843lhiDgNxTxOl5b8T0oCk9Y+TQYjANaAmYvA" ^
    "QnSuR0sq+igS93QLWs2iZ4mYxQ2PSHMIGoMQYFbu5hrGudFASFBUnuFsNEmvB1+XkBSeJKpxpJyq" ^
    "xGGL+xCxM6PywWMHvV+6VlNvK5KwcZJyWGWLMm763sphkCsUwcUEjAF3vhH6WcD6gKgGn4rY++lL" ^
    "V2U/OrSeYBLxKy50xfhfgAD+138VRTVHx706utR3RgdpfkkdbzMND1+naEW8P5tTs2S6u3hcw5WW" ^
    "xmMmb5Fr1nL12f6W0Kf5Kq11ROrPeBcH7C8nN+S4IQe0PsImAAAAgTMHrg/VOdYL1yTT/rN+L4mS" ^
    "vr4+J5LM0LyuiRda+MnSz5Tc2c/cozfPnK/OQKM6uDXMxo+uCp7Uxo/uo2r9AnhhG0zaBaoFjSuj" ^
    "w/3eeteiaeomerbiqIZ0cnMBjYXNYAAXBoFbAQlkAAcLAQABIwMBAQVdABAAAAx9CgHnNqB1AAA="
(* cc_bla_enc (566 B) *)
  val cc_bla_encB64 =
    "N3q8ryccAAPOr6vM4AEAAAAAAAA2AAAAAAAAAMPV/c15gWF4/yjZnVseP50CUVynWCTYmSp6Ke09" ^
    "8yYgF/M6rarfE3VIk5F/VKhRnpC3g8FD942gEXEDLnd12CRgkhC4qrpznDYACE9oBNV+7PMngR+v" ^
    "T6qzXjm/S08zuAzS7kP6aINNqGgZl3g9JTwGgqDCfkC35h3sjatUkdayb13cMgUiSA0sB7tR2E2l" ^
    "xhH/Hm30QeqD4dRDXT6l81+9PEOeQSNNZkrZfSy8lRJT5MKMAQtwUajG+BlU19/tUokPbvptGnP5" ^
    "PjZAHGEQrlK/avb4U0GKB12F4KU4v0zskuJwfX84UYn8fymldsL2Bn9pKrRQWx9b2AxZ97CUxdyd" ^
    "qSv8Cc2U8gw1gJBMqOy7Af8JFTjOleTEou4N+ZdZw29Sf2QM1jKMJPSjGoVkwe2T8BmB4jM1PV+H" ^
    "n8PAsrwN1K7vIMhOZEQyvSmXQFDSfDudsK6kFCdyZmqJjREA5baUovT+CsnOtEOy65EqnQmHtOh0" ^
    "ZYHPNn2UMuvzje+LVpw5OQaHXLyqSgA9PYSEuy9fqr+exsGfYZ6FE+K7UKPc5XLI60V7z6+4Z7em" ^
    "7vD6qG8IQYWNdQVJDXZbTmpDw/7nk+tXITiSCnowCfCNmLHbVSAubMECBTPUE2kDx01w49txxyIX" ^
    "BoFgAQmAgAAHCwEAAiQG8QcBClMHznmlTwXNceUjAwEBBV0AEAAAAQAMd4CRCgFx7ooQAAA="
(* cc_deflate64 (503 B) *)
  val cc_deflate64B64 =
    "N3q8ryccAATYWNy7tgEAAAAAAAAhAAAAAAAAAGlwkEqVks9vgjAUx88j8X9gJ0+jVEDYUmvUkuiy" ^
    "iVEuO5kCZWNBIJSx+d+vhWin22Xv1Pfp931ffzw0/TrkestqnpWFPtGH0DCHUzzQ0C0JFuHLxtfj" ^
    "sihY3Ih9LvlV2oe+9GfkoWG8SWhDgVwYwlib9KHpIigfaLgP3XXiaGylqWuajmXbjncfOW4CXcvy" ^
    "orHtelbqpbZlxr8tpdWPM+CBBJI9kvlivwm2IYbOCCJwzpVkGezC9ezZx9A0RrZn2KYBoZCeuFIu" ^
    "zg3CY8Ww9ELgEioxYVVeHjeU88+yTnBKc84QuKRK/cFZjWlV8bpFQCZ/dV3TA8OEtXdk3vdVWMl3" ^
    "K4IDaL6u1uIOMlFvkUQxqbNWmJc1jXNmvAtiJB0ygg71+wgoraoPtrPFk7/vnlDOAG7esgKBa9wX" ^
    "IHDxHX2qJuT/E3ZgWSFqxPIG5YzVOuhsT1j7BgAAgTMHrg/VOaL9lyTT/rKXftJbxMsnNPRSDqEQ" ^
    "YWaApkOjw/WaXR2EzAEblHSNBDsfcwujfqNxvJhSwNxxge2jWSKq7Q6hCLaAWGWmvJ1D0BAvV35L" ^
    "/wNcnGxfELwnvR8AAAAXBoFSAQlkAAcLAQABIwMBAQVdABAAAAx+CgFFZkNfAAA="

  datatype status = StPass of string | StFail of string | StSkip of string

  fun checkCond (cond, msg) = if cond then () else raise Fail msg

  fun groupOfflineGolden () : status =
    (let
       val fixtures = [
         ("7z-23.01-PPMd", z7_ppmdB64, NONE),
         ("7z-23.01-Delta4+LZMA2", z7_deltaB64, NONE),
         ("7z-23.01-BCJ+LZMA2", z7_bcjB64, NONE),
         ("7z-23.01-BCJ2+LZMA2", z7_bcj2B64, NONE),
         ("libarchive-empty", la_emptyB64, NONE),
         ("libarchive-copy", la_copyB64, NONE),
         ("libarchive-lzma1", la_lzma1B64, NONE),
         ("libarchive-lzma2", la_lzma2B64, NONE),
         ("libarchive-bzip2", la_bzip2B64, NONE),
         ("libarchive-deflate", la_deflateB64, NONE),
         ("libarchive-zstd", la_zstdB64, NONE),
         ("libarchive-arm64+lzma2", la_arm64B64, NONE),
         ("libarchive-riscv+lzma2", la_riscvB64, NONE),
         ("libarchive-symlink", la_symlinkB64, NONE),
         ("libarchive-enc", la_encB64, SOME "12345678"),
         ("libarchive-enc-header", la_enc_hdrB64, SOME "12345678"),
         ("commons-bla", cc_blaB64, NONE),
         ("commons-bla-encrypted", cc_bla_encB64, SOME "foo"),
         ("commons-deflate64", cc_deflate64B64, NONE)
       ]
       fun verifyOne (lbl, b64, pwdOpt) =
         let
           val bytes = decodeB64 b64
           val opts : SevenZip.read_options = {limits = SevenZip.defaultLimits, password = pwdOpt}
           val a = SevenZip.openBytesWith opts bytes
           val errs = SevenZip.verifyAll a
           val () = checkCond (null errs, lbl ^ ": verifyAll failed: " ^ (case errs of e :: _ => #message e | [] => ""))
           val r = SevenZipStream.newReader a
           fun lp k = case SevenZipStream.nextEntry r of NONE => k | SOME se => (ignore (SevenZipStream.readAll se); lp (k + 1))
           val cnt = lp 0
           val _ = SevenZipStream.finishReader r
           val () = checkCond (cnt = SevenZip.entryCount a, lbl ^ ": stream count mismatch")
         in () end
       val () = List.app verifyOne fixtures
     in StPass "19 embedded libarchive + Commons Compress + 7-Zip golden fixtures verified (Copy/LZMA1/LZMA2/PPMd7/BZip2/Deflate/Deflate64/Zstd/BCJ/BCJ2/ARM64/RISCV/Delta/Symlink/7zAES)" end)
    handle Fail m => StFail m
         | ex => StFail (exnMessage ex)

  fun isKnownNegativeFixture p =
    String.isSubstring "_oom" p orelse
    String.isSubstring "malformed" p orelse
    String.isSubstring "issue2765" p orelse
    String.isSubstring "null_client_next" p orelse
    String.isSubstring "sfx_elf64trunc" p orelse
    String.isSubstring "COMPRESS-542" p orelse
    String.isSubstring "COMPRESS-681" p orelse
    String.isSubstring "noendheaderoffset" p

  fun collectFiles dir =
    let
      val ds = OS.FileSys.openDir dir
      fun lp acc =
        case OS.FileSys.readDir ds of
          NONE => (OS.FileSys.closeDir ds; ListSort.sort String.compare acc)
        | SOME nm =>
            if nm = "." orelse nm = ".." then lp acc
            else
              let val p = OS.Path.concat (dir, nm)
              in if isDir p then lp (collectFiles p @ acc) else lp (p :: acc) end
    in lp [] end

  fun groupExternalCorpora (dirs : string list) : status =
    let val present = List.filter isDir dirs
    in
      if null present then
        StSkip "no external corpus dirs provided (pass --libarchive-dir / --commons-dir / --corpus-dir)"
      else
        let
          val files = List.concat (List.map collectFiles present)
          val okCnt = ref 0
          val negCnt = ref 0
          val errs = ref ([] : string list)
          fun tryOpen (p, pwds) =
            case pwds of
              [] => errs := (p ^ ": failed all passwords") :: !errs
            | pw :: rest =>
                (let
                   val a = SevenZip.openFileWith {limits = SevenZip.lenientLimits, password = pw} p
                   val iss = SevenZip.verifyAll a
                   val () = SevenZip.close a
                 in
                   if null iss then okCnt := !okCnt + 1
                   else if (#kind (hd iss) = SevenZip.PasswordRequired orelse #kind (hd iss) = SevenZip.WrongPassword) andalso not (null rest) then
                     tryOpen (p, rest)
                   else errs := (p ^ ": " ^ #message (hd iss)) :: !errs
                 end
                 handle SevenZip.SevenZipError {kind = SevenZip.PasswordRequired, ...} => tryOpen (p, rest)
                      | SevenZip.SevenZipError {kind = SevenZip.WrongPassword, ...} => tryOpen (p, rest)
                      | ex => errs := (p ^ ": " ^ exnMessage ex) :: !errs)
          val () = List.app (fn p =>
            if isKnownNegativeFixture p then
              let
                val rej =
                  (let val a = SevenZip.openFile p
                       val iss = SevenZip.verifyAll a
                       val () = SevenZip.close a
                   in not (null iss) end)
                  handle SevenZip.SevenZipError _ => true
              in if rej then negCnt := !negCnt + 1 else errs := (p ^ ": negative fixture unexpectedly passed") :: !errs end
            else tryOpen (p, [NONE, SOME "12345678", SOME "foo"])) files
        in
          case !errs of
            [] => StPass (Int.toString (!okCnt) ^ " valid archives verified + " ^ Int.toString (!negCnt) ^ " negative/OOM fixtures safely rejected")
          | es => StFail (Int.toString (List.length es) ^ " failures, first: " ^ hd (List.rev es))
        end
    end

  fun mkRichArchive (m : SevenZip.write_method, f : SevenZip.write_filter, solid : SevenZip.solid_mode,
                     pwdOpt : string option, encHdr : bool, kdfPow : int) : Word8Vector.vector =
    let
      val p1 = mkRepeat ("Rune 7z differential test payload 0123456789!\n", 40)
      val p2 = Word8Vector.concat (List.tabulate (10, fn _ =>
        Word8Vector.fromList (List.map Word8.fromInt [
          0xE8, 0x10, 0x00, 0x00, 0x00, 0x90, 0xE9, 0x20, 0x00, 0x00, 0x00, 0x0F, 0x84, 0x08, 0x00, 0x00, 0x00, 0xC3
        ])))
      val opts : SevenZip.write_options = {
        method = m, filter = f, solid = solid, compressHeaders = true,
        password = pwdOpt, encryptHeaders = encHdr, kdfCyclesPower = kdfPow,
        prefix = Word8Vector.fromList [], reproducible = false,
        fixedTime = ArchiveTime.unixU32ToInstant 0w1700000000,
        sortEntries = false, deterministicCryptoSeed = SOME 0w2026
      }
      val (w, done) = SevenZipStream.writeToBytes opts
      val () = SevenZipStream.addDirectory w "sub"
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "big.txt", p1)
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "sub/code.bin", p2)
      val () = SevenZipStream.finishWriter w
    in done () end

  fun groupOracle7zip (binOpt : string option) : status =
    case binOpt of
      NONE => StSkip "7z/7zz not found (install: sudo apt-get install 7zip)"
    | SOME z7 =>
        (let
           val combos = [
             ("Copy", SevenZip.WriteCopy, SevenZip.NoFilter, SevenZip.NonSolid, NONE, false),
             ("LZMA2-Solid", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, SevenZip.Solid, NONE, false),
             ("LZMA1", SevenZip.WriteLzma ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, SevenZip.Solid, NONE, false),
             ("PPMd7", SevenZip.WritePpmd {order = 6, memSize = 262144}, SevenZip.NoFilter, SevenZip.Solid, NONE, false),
             ("BZip2", SevenZip.WriteBzip2 1, SevenZip.NoFilter, SevenZip.Solid, NONE, false),
             ("Deflate", SevenZip.WriteDeflate Deflate.Default, SevenZip.NoFilter, SevenZip.Solid, NONE, false),
             ("BCJ+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.X86, SevenZip.Solid, NONE, false),
             ("ARM64+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.Arm64, SevenZip.Solid, NONE, false),
             ("Delta4+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle (Bcj.Delta 4), SevenZip.Solid, NONE, false),
             ("BCJ2+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterBcj2, SevenZip.Solid, NONE, false),
             ("7zAES-Payload", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, SevenZip.Solid, SOME "rune7z!", false),
             ("7zAES-Header", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, SevenZip.Solid, SOME "rune7z!", true)
           ]
           fun testRuneTo7z (lbl, m, f, sol, pwdOpt, encH) =
             let
               val p = mkTmp ".7z"
               val () = writeBytes (p, mkRichArchive (m, f, sol, pwdOpt, encH, 12))
               val pwArg = case pwdOpt of SOME pw => " -p" ^ shQuote pw | NONE => ""
               val (ok, out) = runShell (shQuote z7 ^ " t" ^ pwArg ^ " " ^ shQuote p)
               val () = rmFile p
             in checkCond (ok andalso String.isSubstring "Everything is Ok" out, "7z t failed for " ^ lbl ^ ": " ^ out) end
           val () = List.app testRuneTo7z combos

           val work = mkTmp "_7zbidir"
           val () = OS.FileSys.mkDir work
           val sampleP = work ^ "/data.txt"
           val sampleB = mkRepeat ("Bidirectional 7-Zip <-> Rune verification line!\n", 80)
           val () = writeBytes (sampleP, sampleB)
           fun checkFrom7z (lbl, flags, pwdOpt, archivePath) =
             let
               val (ok, out) = runShell ("cd " ^ shQuote work ^ " && " ^ shQuote z7 ^ " a " ^ flags ^ " " ^ shQuote archivePath ^ " data.txt")
               val () = checkCond (ok, "7z a failed (" ^ lbl ^ "): " ^ out)
               val openPath = if exists (archivePath ^ ".001") then archivePath ^ ".001" else archivePath
               val a = SevenZip.openFileWith {limits = SevenZip.defaultLimits, password = pwdOpt} openPath
               val got = SevenZip.readEntry (a, Option.valOf (SevenZip.find (a, "data.txt")))
               val errs = SevenZip.verifyAll a
               val () = SevenZip.close a
             in checkCond (got = sampleB andalso null errs, "Rune failed reading 7z archive (" ^ lbl ^ ")") end
           val () = checkFrom7z ("7z-LZMA2", "-m0=LZMA2", NONE, work ^ "/r_lz2.7z")
           val () = checkFrom7z ("7z-PPMd", "-m0=PPMd", NONE, work ^ "/r_ppmd.7z")
           val () = checkFrom7z ("7z-BZip2", "-m0=BZip2", NONE, work ^ "/r_bz2.7z")
           val () = checkFrom7z ("7z-EncHdr", "-m0=LZMA2 -mhe=on -psecret99", SOME "secret99", work ^ "/r_enc.7z")
           val () = checkFrom7z ("7z-MultiVol", "-m0=Copy -v500b", NONE, work ^ "/r_mv.7z")
           val () = rmTree work
         in StPass "17 bidirectional 7-Zip 23.01 <-> Rune checks (12 Rune->7z incl. BCJ2/PPMd/7zAES-Header + 5 7z->Rune incl. MultiVol)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOracleLibarchive (binOpt : string option) : status =
    case binOpt of
      NONE => StSkip "bsdtar not found (install: sudo apt-get install libarchive-tools)"
    | SOME bsdtar =>
        (let
           val combos = [
             ("LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter),
             ("LZMA1", SevenZip.WriteLzma ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter),
             ("PPMd7", SevenZip.WritePpmd {order = 6, memSize = 262144}, SevenZip.NoFilter),
             ("BZip2", SevenZip.WriteBzip2 1, SevenZip.NoFilter),
             ("Deflate", SevenZip.WriteDeflate Deflate.Default, SevenZip.NoFilter),
             ("BCJ+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.X86),
             ("BCJ2+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterBcj2),
             ("Delta4+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle (Bcj.Delta 4))
           ]
           fun checkOne (lbl, m, f) =
             let
               val work = mkTmp "_bsdtar"
               val () = OS.FileSys.mkDir work
               val p = work ^ "/a.7z"
               val outD = work ^ "/out"
               val () = OS.FileSys.mkDir outD
               val () = writeBytes (p, mkRichArchive (m, f, SevenZip.Solid, NONE, false, 12))
               val (ok, out) = runShell (shQuote bsdtar ^ " -xf " ^ shQuote p ^ " -C " ^ shQuote outD)
               val okF = ok andalso exists (outD ^ "/big.txt") andalso exists (outD ^ "/sub/code.bin")
               val () = rmTree work
             in checkCond (okF, "bsdtar -xf failed for " ^ lbl ^ ": " ^ out) end
           val () = List.app checkOne combos
           val work2 = mkTmp "_bsdtar_c"
           val () = OS.FileSys.mkDir work2
           val sP = work2 ^ "/in.txt"
           val sB = Byte.stringToBytes "Created by libarchive bsdtar --format 7zip!\n"
           val () = writeBytes (sP, sB)
           val ref7z = work2 ^ "/ref.7z"
           val (okC, outC) = runShell ("cd " ^ shQuote work2 ^ " && " ^ shQuote bsdtar ^ " --format 7zip -cf " ^ shQuote ref7z ^ " in.txt")
           val () = checkCond (okC, "bsdtar -cf failed: " ^ outC)
           val a = SevenZip.openFile ref7z
           val got = SevenZip.readEntry (a, Option.valOf (SevenZip.find (a, "in.txt")))
           val () = SevenZip.close a
           val () = rmTree work2
           val () = checkCond (got = sB, "Rune mismatch on bsdtar-created 7z")
         in StPass "9 bidirectional bsdtar/libarchive <-> Rune checks (8 Rune->bsdtar incl. BCJ2/PPMd + bsdtar->Rune)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOracleUnar (unarOpt : string option, ldOpt : string option) : status =
    case unarOpt of
      NONE => StSkip "unar not found (install: sudo apt-get install unar)"
    | SOME unar =>
        (let
           val ldPref = case ldOpt of SOME d => "LD_LIBRARY_PATH=" ^ shQuote d ^ " " | NONE => ""
           val combos = [
             ("LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, NONE),
             ("PPMd7", SevenZip.WritePpmd {order = 6, memSize = 262144}, SevenZip.NoFilter, NONE),
             ("BZip2", SevenZip.WriteBzip2 1, SevenZip.NoFilter, NONE),
             ("BCJ+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.X86, NONE),
             ("7zAES", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, SOME "unarpass")
           ]
           fun checkOne (lbl, m, f, pwdOpt) =
             let
               val work = mkTmp "_unar"
               val () = OS.FileSys.mkDir work
               val p = work ^ "/a.7z"
               val outD = work ^ "/out"
               val () = writeBytes (p, mkRichArchive (m, f, SevenZip.Solid, pwdOpt, Option.isSome pwdOpt, 12))
               val pwArg = case pwdOpt of SOME pw => " -p " ^ shQuote pw | NONE => ""
               val (ok, out) = runShell (ldPref ^ shQuote unar ^ " -q" ^ pwArg ^ " -o " ^ shQuote outD ^ " " ^ shQuote p)
               val () = rmTree work
             in checkCond (ok, "unar failed for " ^ lbl ^ ": " ^ out) end
           val () = List.app checkOne combos
         in StPass "5 Rune -> unar checks (LZMA2, PPMd7, BZip2, BCJ+LZMA2, 7zAES encrypted headers)" end)
        handle Fail m => StFail m
             | ex => StFail (exnMessage ex)

  fun groupOraclePy7zr (pyOpt : string option) : status =
    case pyOpt of
      NONE => StSkip "python3+py7zr not found (install: sudo apt-get install python3-py7zr)"
    | SOME py =>
        let
          val (hasMod, _) = runShell (shQuote py ^ " -c 'import py7zr'")
        in
          if not hasMod then StSkip "python3 lacks py7zr module (install: sudo apt-get install python3-py7zr)"
          else
            (let
               val work = mkTmp "_py7zr"
               val () = OS.FileSys.mkDir work
               val rune7z = work ^ "/from_rune.7z"
               val () = writeBytes (rune7z, mkRichArchive (
                 SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
                 SevenZip.NoFilter, SevenZip.Solid, SOME "pypass", true, 12))
               val py7z = work ^ "/from_py7zr.7z"
               val script =
                 "import py7zr, os\n" ^
                 "with py7zr.SevenZipFile(" ^ shQuote rune7z ^ ", mode='r', password='pypass') as z:\n" ^
                 "  d = z.readall()\n" ^
                 "  assert 'big.txt' in d\n" ^
                 "p = os.path.join(" ^ shQuote work ^ ", 'py.txt')\n" ^
                 "open(p, 'wb').write(b'Hello from py7zr!\\n' * 20)\n" ^
                 "with py7zr.SevenZipFile(" ^ shQuote py7z ^ ", mode='w', password='pypass2') as z:\n" ^
                 "  z.write(p, 'py.txt')\n"
               val pyScript = work ^ "/check.py"
               val () = writeBytes (pyScript, Byte.stringToBytes script)
               val (ok, out) = runShell (shQuote py ^ " " ^ shQuote pyScript)
               val () = checkCond (ok, "py7zr failed: " ^ out)
               val a = SevenZip.openFileWith {limits = SevenZip.defaultLimits, password = SOME "pypass2"} py7z
               val got = SevenZip.readEntry (a, Option.valOf (SevenZip.find (a, "py.txt")))
               val () = SevenZip.close a
               val () = rmTree work
               val () = checkCond (got = mkRepeat ("Hello from py7zr!\n", 20), "Rune mismatch on py7zr encrypted archive")
             in StPass "bidirectional py7zr <-> Rune verified (encrypted headers + LZMA2)" end)
            handle Fail m => StFail m
                 | ex => StFail (exnMessage ex)
        end

  val allGroupNames = [
    "offline-libarchive-and-commons-golden",
    "external-corpora",
    "oracle-7zip",
    "oracle-libarchive",
    "oracle-unar",
    "oracle-py7zr"
  ]

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val z7Bin = ref (NONE : string option)
      val bsdtarBin = ref (NONE : string option)
      val unarBin = ref (NONE : string option)
      val unarLd = ref (NONE : string option)
      val pyBin = ref (NONE : string option)
      val corpusDirs = ref ([] : string list)
      val onlyGroup = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (requireOracles := true; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse ("--7z-bin" :: p :: r) = (z7Bin := SOME p; parse r)
        | parse ("--bsdtar-bin" :: p :: r) = (bsdtarBin := SOME p; parse r)
        | parse ("--unar-bin" :: p :: r) = (unarBin := SOME p; parse r)
        | parse ("--unar-ld" :: p :: r) = (unarLd := SOME p; parse r)
        | parse ("--python-bin" :: p :: r) = (pyBin := SOME p; parse r)
        | parse ("--libarchive-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--commons-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--corpus-dir" :: d :: r) = (corpusDirs := d :: !corpusDirs; parse r)
        | parse ("--only" :: g :: r) = (onlyGroup := SOME g; parse r)
        | parse (u :: _) = raise Fail ("unknown sevenzipconf option: " ^ u)
      val () = parse args
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) allGroupNames
      else
        let
          fun resolve (explicit, cmds) =
            if !noOracle then NONE
            else
              case explicit of
                SOME p => if isExec p then SOME p else NONE
              | NONE =>
                  let fun lp [] = NONE | lp (c :: cs) = case whichCmd c of SOME p => SOME p | NONE => lp cs
                  in lp cmds end
          val r7z = resolve (!z7Bin, ["7zz", "7z", "7za"])
          val rBsdtar = resolve (!bsdtarBin, ["bsdtar"])
          val rUnar = resolve (!unarBin, ["unar"])
          val rPy = resolve (!pyBin, ["python3"])
          val groups : (string * (unit -> status)) list = [
            ("offline-libarchive-and-commons-golden", groupOfflineGolden),
            ("external-corpora", fn () => groupExternalCorpora (List.rev (!corpusDirs))),
            ("oracle-7zip", fn () => groupOracle7zip r7z),
            ("oracle-libarchive", fn () => groupOracleLibarchive rBsdtar),
            ("oracle-unar", fn () => groupOracleUnar (rUnar, !unarLd)),
            ("oracle-py7zr", fn () => groupOraclePy7zr rPy)
          ]
          val selected = case !onlyGroup of NONE => groups | SOME w => List.filter (fn (nm, _) => nm = w) groups
          val passed = ref 0
          val failed = ref 0
          val skipped = ref 0
          fun runOne (nm, f) =
            let
              val st = f ()
              val st' =
                case st of
                  StSkip msg =>
                    if !requireOracles andalso
                       (nm = "oracle-7zip" orelse nm = "oracle-libarchive" orelse nm = "oracle-unar" orelse nm = "oracle-py7zr")
                    then StFail ("required oracle missing: " ^ msg)
                    else StSkip msg
                | other => other
            in
              case st' of
                StPass m => (passed := !passed + 1; print ("PASS " ^ nm ^ ": " ^ m ^ "\n"))
              | StSkip m => (skipped := !skipped + 1; print ("SKIP " ^ nm ^ ": " ^ m ^ "\n"))
              | StFail m => (failed := !failed + 1; print ("FAIL " ^ nm ^ ": " ^ m ^ "\n"))
            end
          val () = List.app runOne selected
          val () = print ("SUMMARY sevenzipconf: " ^ Int.toString (!passed) ^ " pass, " ^
                          Int.toString (!failed) ^ " fail, " ^ Int.toString (!skipped) ^ " skip\n")
        in
          if !failed > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
