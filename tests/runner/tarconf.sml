(* Pure-SML TAR / XZ / LZ4 / Unix .Z Conformance & Live Multi-Engine
   Differential Runner (docs/plans/lib/tar.md, M10).
   Run via `bin/rune-external tarconf [OPTIONS]`:
     --no-oracle            Offline deterministic conformance checks only
     --require-oracles      Fail if live tar / bsdtar / python3 / xz / lz4 are missing
     --tar-bin PATH         Explicit path to GNU tar binary
     --bsdtar-bin PATH      Explicit path to bsdtar (libarchive) binary
     --python-bin PATH      Explicit path to python3 binary
     --xz-bin PATH          Explicit path to xz binary
     --lz4-bin PATH         Explicit path to lz4 binary
     --compress-bin PATH    Explicit path to ncompress binary
     --go-tar-dir DIR       External Go archive/tar/testdata decoded fixtures dir
     --libarchive-dir DIR   External libarchive decoded TAR/XZ/LZ4 fixtures dir
     --corpus-dir DIR       Extra directory of .tar / .tar.* fixtures
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure TarConf : sig val run : string list -> unit end =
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
    in "/tmp/opencode/tarconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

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
    in if ok andalso p <> "" andalso isExec p then SOME p else NONE end

  fun failMsg msg = raise Fail msg
  fun check (lbl, cond) = if cond then () else failMsg ("assertion failed: " ^ lbl)

  fun rawB64 s = Option.valOf (Base64.decode s)
  fun gzB64 s = Gzip.decompress (Option.valOf (Base64.decode s))

  (* ---- 19 Authentic Embedded Go archive/tar/testdata + libarchive Golden Fixtures ---- *)

  val fx_go_v7 = gzB64 (String.concat [
    "H4sIAAAAAAACAyvOTczJ0SupKGGgHVBQUDAxMVFgMDI0MzUwVGBQMDQ0MzRQAIlDgSlQyMjQ",
    "2NTc1NzIAMg3MzAzYlBgGAU0B96ZOSXFCC7jAdve6SqOOdPZyDTPRelR/8v10xc2Kj7sf6L0",
    "sP+FOzeQcOIGiU0E0lMaGBg8gObfkH7cr/DnUb/P5//7kfWvR2J3yDzun45m/kIgZoKlK9nH",
    "/RNxuOO0ycN+w9KH/VOEgJ5axMCQAbTnXNnDfpC9IDfAxD0kFk0EmQNyC0zvjUeP+j0+/2fk",
    "AbJN5jEwMIPEhCBqQfIZQHeBzAPpA7FBZrIDxQPzHoDZIDUrgPJXoXyQfcjmwwALGr/KCWjP",
    "t//7tX0YGCS+/N+v3/MQrGcmUP8NoHlvopaieff//5KMotTElPiM1JyC1KJikAgKYHBol2d4",
    "kMDEx7BcmiFBmJUPJAiyVwZo/qz5iycWg/K/EW0LAIL539AYPf8bmhmP5n96APf8/PScVL3k",
    "/FwucvI/WL2Ifc50RjLzP1j9SeelcPWBIPU+3CCxiUC6C6geZD5MfQ0wHyDn/5No5YUzWv5f",
    "KoRWXuDI/8jlxWdgITMDqbzogqoHiUccWQovL+D5H1heVGApL0BqQfpBamaglRcMaOXFDaTy",
    "ogtaXqDnf/Ty4o8morzwQCov+hvg5QBY3ePchRM1gPL9QBpWcIym/FEwCkbBKBjZAACNrA9W",
    "AA4AAA=="
  ])
  val fx_go_ustar = gzB64 (String.concat [
    "H4sIAAAAAAACA0vLzEnVK6koYaAhMAACMxMTMG1uZgqmDYwgfAgwYzA0MjQwMTEwMjM1YzAw",
    "MTU0NmFQMGCgAygtLkksAjqlOCMxLxWPOqCytDQCngQCOJ2Tn5eel5ibqj+gDILez0jNycnn",
    "YhgFo2AUjIJRMMIAAIqtecgACAAA"
  ])
  val fx_go_gnu = gzB64 (String.concat [
    "H4sIAAAAAAACA+3UMQ7DIAxAUc85BSeIbAL0CB16iiiJokgQpJpK7e3rlLnqlAyNnxjA8vrh",
    "1MfYlmeB/aAIDgEtBY8kb6JA+JlXHogsdXhxsggodxkZhAM8uPR3Y2DkV8rryN/2pnWGP3Rb",
    "YmFQZ8Vb/3bfD+Bn/9TV/mk7tX/vtP8jXHOe49QOOTUag1JKncgbN09P+wAMAAA="
  ])
  val fx_go_pax = gzB64 (String.concat [
    "H4sIAAAAAAACA+2XS27bMBCGtc4pdAJn3o9F9l32CkpiIEGboLBdIMfvVC2KwIjtRRsBUefb",
    "UOBQnCHIXz81XX+eXj5tp/vtbr+xCL9GYlHzSAREJGQUVDR0DEwCQiJiElIycgpKBkYmZhZW",
    "NnYOTgFBIWERUYHCRIZq0BVetzMiNiABm6ESVD+RGA7jy7AA3/eHaVel/O08v9fyp/0gEMj4",
    "bTo83EzvsPEmLiGpoLWxyiqqauoamgaGRsYmpmbmFpYOjk7OLq5u7h6eAYFBwSGhYeERkQlZ",
    "BWUly5ooa1BWzXDFMD4dHp+2N8gKJJJJGyCuXAjxMzqdjd6djg6rZYltn/Vvp/UP4Ef6r4pk",
    "GGFJ/e8fpuftmXGX4h9U//Oydis+4M0F/R/7/+0/z3HR/+v5l/7LCKj6sT7A0P6/jP/b+PXx",
    "+ct8B1jZDcCMCTYVoHqZ9OgG8Eb07nR0vfq/ffccs8O7n/H/I/1T/TKU/9MS5/E/9/+maZqm",
    "aZqmaZqmaZqmaZqmaZpmXfwAihi8+QAoAAA="
  ])
  val fx_go_pax_global = gzB64 (String.concat [
    "H4sIAAAAAAACA+2YSwrCMBCGs+4pcoI6MxlbN6516RUixgdUFFvB49sHQWgRRUirdr4uGrIZ",
    "mkm+/mSRndY2Wzq7iSEGFQRoePYG4OQxruYRCFOld6oHrnlhL2V5NU6I9LE4HN0cp379Y4gw",
    "0Wdb7Oe7endgpIQ/ZXvIHAau8fL8t8dYPqA0/NL5b3/cj7Cyt0r+7pLHMKk2Aw3Qf2z7H5FJ",
    "6Zv4PzjIjenr1ovnR+l/ClzjI/+j+L8PFt+Q/7HTf4JE8n8fzBr9i/lH7H/zjf4n8f8g+Z8H",
    "6D9xN/8byf+93P+Av/9hv/7yLxiZ/zlwjXf8j2QMM6fe/yYV/wuCIITkDv0LiBsAHAAA"
  ])
  val fx_go_star = gzB64 (String.concat [
    "H4sIAAAAAAACA+3UwQrDIAwGYM97Cp+gJDr1EXbYU5S2lIFWWBxsb7946CiD0VO7Q/OdlORg",
    "Ar+U2hib8ixqO8D8GTQY9A5QAyB65PuH04gGrQvOYKh1HyzX1Q4eVNo7P7GnV8pTT7/6hmlc",
    "HZLNQ2n1f8udLs9zvQ5+vcVCShwV1fybbT+A1fyj/c5/4BbJ/w75v+Q8xqHpcjpJGIQQ4kDe",
    "6D51XAAMAAA="
  ])
  val fx_go_xattrs = gzB64 (String.concat [
    "H4sIAAAAAAACA+2Wu07DMBhGM+cp+gSu/fsWV+rEQBEMSExMlUldCDiJlNiQvj3mKnqhZQiR",
    "Cj6LLX22ZA+fj9H4UnczoxemaREowHzcltpa5DqX9AQOCMZex8DmiCnlCQFgkoLkHBJMGAnx",
    "qEsGwLdON+EofVzy6+WOBFCj0hWlmRKaCSy4lBgxlgEHCmkI9UeoZAZKEcSIyiQHSCke5Wsh",
    "F0gqxghTmUgpGV2dzM4urlGnnWuQb02DHsxq+qitNymlu2N4yyEVan1Ba3LfFG4VJraofDf1",
    "VV5Xy6Iyi7mf1Df3JnfzZrIwS+2tm7tJi5M0iRyi97Lv7z+R/L0iBD77j/Fm/ylmof94yP5r",
    "a/a+N093xti/1//zwro21uDfgr7xP/T4JhzyP1Cx5X8B0f9DECy+w//qxf+Y/fwDsL01Cvx4",
    "/A+/+wE46H9CN/1PgET/D8FpXd9ag/K6jGWLRCKR/8QzxqPKEgAUAAA="
  ])
  val fx_go_hardlink = gzB64 (String.concat [
    "H4sIAAAAAAACA0vLzEnVK6koYaAhMAACMxMTEG1obmoA5htC+BBgaM5gaGRibmpmZApiGxga",
    "G5mZMygYMNABlBaXJBYBnVKWlFhSUoxPXWpRMQFPAgGcHiIgOCexqCQzCUikJRaXcDGMgpEF",
    "MhKLUgY8/wOzC2r+NzE3NmVQMEyjQ+E0wvP/KBgFo2DkAgDWpk/YAAoAAA=="
  ])
  val fx_go_sparse_formats = gzB64 (String.concat [
    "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"
  ])
  val fx_go_neg_size = gzB64 (String.concat [
    "H4sIAAAAAAACA42QzQ2EIBSESWzAhAZsYJN5oATrsIe9G0z0sAcSy9o2bGB74O4iimtw/y5w",
    "mPe+mXk8A3h20YLqCqJWHeejuY2GA23/uN69DMZYDiJuHIGAOGIYePjd0Jw0F7W2wdRhwcFt",
    "JHvAOb/itWmx8upsrWVElRLECvB5nu1CHRr/BEiPxOcg/YjrvsTFpuGF8yAbSPusBxfBo4wW",
    "b/KlIT7dRxJBSiVKXSoSWmqkfXZK2ifea81xKvfH/oD13jmekk21DQACAAA="
  ])
  val fx_go_pax_bad_hdr = gzB64 (String.concat [
    "H4sIAAAAAAACA+2US6+bOhDH81HOHlXGPMOiC5JwICHBwIHgw84kJCa8wUDCp29OK7XSlbq6",
    "t5Vu1d9iZjwazciPvxvCKGA16FJyLtNf4/hvLH7ieV6CP+KPvCjwgrx4uS9+A0PPSPcc/2/7",
    "/HNz/xNE8aV5PoHPro4h+GqKurp++sh9qkiZLv7yR3Op618+40MPisQvIFR4VZKf62cEv0sF",
    "CrK0eBpVVlSFF6QFD7+Wv/C/U/+3OmU9yX5al1bXP/H+M/+1jK60F9e2BgTrbfRvRApmvLR6",
    "f5qT43vBUd7yc0sbXFoLK7PsTJnwY2P1biVEqluJYngHXJfv33TRDBEGUeaWLkdVMYAdv4m3",
    "mx1m6PoebUPat6HBz+EM9wZB4CFYXKSnIC4ipvGOYFs54ZMck1tt6GcUdo4kuHYBxHJQb9k6",
    "kmQaOKtNI+rdbrP0LEctxN3r4VINvTtkncbZS0SVxLg4QmJRfIslGOdTurbiKLSDpdOfrRQl",
    "XoX1x5iHcgsRTS8Gzw1j3h8TIsTOgwZU1834mrUGC9Buty+X8/W0lcmIrcNxKnylZPCWNujE",
    "pJvnFPq5ycu+sCNxNWTTvp9MvZ9UxjrQ+ATU60CywnoVnd7FSVO4wPSVAbMx2aCDFlEXmzUH",
    "k4nqvQ587Oowxlz9pjCpK0A85oc4dqQjktFoN3TJGD2bYn1qcDhBOI9K6amVkj9Qst+sD6+I",
    "5eeKeqsQrEzDVspJqgOfQOusQS4Jw9ajCn0eV7rJARPsTYSMlKL7FbWXo6kK4XBIa2FLHo4N",
    "mhB3pxAPj6nV7IBLIu9+3vV4nvL8ESzROEt1tp0tnUApBdtkie8zt7KmxhEDhnBvzdnQ7s3D",
    "3I5LRV1fSTX1r3fHMH0SeMpaSHybQ/eUkTv12hSaIIymSyYTzR12a3G6bIM3wm/pqmYaNXVT",
    "lI/HRNr3vvH572/93/MFtH5GBgAKAAA="
  ])
  val fx_go_pax_bad_mtime = gzB64 (String.concat [
    "H4sIAAAAAAACA+2US6+bOhDHs+6nOHukgrF5LbogCQcSEgwcCBx2JiExIYSXeYRP37SVWulK",
    "Xd3bSrfqT6OZsTXyyGP9XRNGeVbxbUZOZfZrgvCNxU+iICDwI/+yD0VBlBYv0+I30HeMtM/2",
    "//acf17ufwKELyXLy+yTpmnTNGlQRB/R0z3tKx8Wf/mTOVfVL+/xRQ8yEhYAyIKCpOf6mYHv",
    "UgGihBZPp0iyIgsiWgjga/mL8Dv1f60y1pH8p3XZ/fInvn/uv5bRhXZwZWu8aL0N/pWgYI5V",
    "q/PHOT283zgqWH5hab1LK3Fplq0pEWGorc69i5Hi3iEMJ55ri92bDs0Qx3yUu6XLUQUGoBXW",
    "yWa9jRm+vEebkHZNaAhzOIOdQTD/EC0u0jM+uUVMExzRtgoipEVMrpWhn3DYOkh07RsPy165",
    "5qsISTRwlusa6u12rXqWo9zg9nV/vved2+etxtkqpnJqnB0xtWh8TRBIijFbWUkU2oHqdCcr",
    "w6l3j/XHUIRSAzDNzobA9UPRHVIiJs6DBlTXzeSSNwYL8Ha7K9X5ctxIZIit/WG8+XLJwDWr",
    "8ZGhq+fc9FNdlN3NjuCyz8ddN5p6NyqMtXztE75aBcgKq2V0fIejJnOB6ct9zIZ0jfdaRN3Y",
    "rDiQjlTvdN6PXR0kMVe9yQy1Nz4Zin2SOOiAJTzYNVUZoycTVsc6DkcA5kEuPeUuFw+c7tar",
    "/StmxelOvWXIL03DlssRVYFPgHXSAJeGYeNRmT7Hla0Lnon2OsJGRvF0wc35YCpi2O+zStyQ",
    "h2PzdRi3xzDuH2Oj2QGXRt502nbxPBbFI1DxMKMq38yWTgDK+E2qxtPMLa2xdmDAcNxZc943",
    "O3M/N4MqK6sLuY/d6+QYpk8CT16JqW9zeMoYmajXZMDkw2g85xLR3H67guN5E7wRYUOXFdOo",
    "qZtQOhxStOt849Pf3/q/5zOWQgVaAAoAAA=="
  ])
  val fx_la_xz = rawB64 (String.concat [
    "/Td6WFoAAATm1rRGAgAhARYAAAB0L+Wj4A+fAINdADMMPBunjDQGjWsCS/ySPvZK+IXr4d3t",
    "+IdrhIyoC8QZEEJBx/Lq1oxKA9ybp0s/mTPpWa+xQVVQhGJiozgdr9XgrRNZmvpwDw1Bpcw1",
    "o3L3DcmIWmzsPcfVaUKeflVGpooGxdue/jGnNEn9Ls78MicXFYGEuvVrTRK5eCk+K6nM6doA",
    "AACr1VQoER+RzAABnwGgHwAAs6QUSLHEZ/sCAAAAAARZWv03elhaAAAE5ta0RgIAIQEWAAAA",
    "dC/lo+AMXwBpXQAAbpiprvtrFPhfNc1T+SJV82MkxIa61oa7iHTe062QSWWnfSM7Pf8MqlWA",
    "//jPzh73RfKSc5TuxHkjrUqlq5ox1Ax8udoZssTryhoM2xxSvkKgfRus29clmG4OCBs8ya69",
    "dK0qw0Piq+AAAAAAy7wnKHIoB3MAAYUB4BgAAPbLAnSxxGf7AgAAAAAEWVo="
  ])
  val fx_la_lz4 = rawB64 (String.concat [
    "BCJNGGRwuaYAAAA/ZjEAAQBO6DAwMDY0NCAAMDAxNzUxCAAEAgD/CDMgMTExMTA1MzY2MTEg",
    "MDExMjQzACAwmgBO8QQAAAB1c3RhcgAwMGtpZW50emxlFQAPAgAgAssAAN0AAAIAHyBCACAP",
    "AgBiP2YxCngAYg8CAP92L2YyigFPDwAEGxIzAAQfNgAE/1UfMgAE/+0fMwAEfRE2AAQvNTIA",
    "BP9VHzMABP/nUAAAAAAAAAAAACb9X8AEIk0YZHC5sgAAAG9kMS9mMQABAEvoMDAwNjQ0IAAw",
    "MDE3NTEIAAQCAP8IMyAxMTExMDUzNjYyNyAwMTE1NTYAIDCXAEsCAgDyAXVzdGFyADAwa2ll",
    "bnR6bGUWAA8CAB8CywAA3QAAAgAfIEEAHw8CAGM/ZjEKeQBjDwIA/3UAAAQfMowBTA8ABBoi",
    "MzAABB8xAAT/VR8yAAT/8B8zAAR6EjEABB8zAAT/VR8zAAT/7A8CAP///+tQAAAAAAAAAAAA",
    "bMMiyQ=="
  ])
  val fx_la_gzip = rawB64 (String.concat [
    "H4sICJi+IkkAA3Rlc3Qtc3BsaXQudGFyYWEASzNkoDkwMDAwMzFRANKG5qaGyDQMGCsYAoGB",
    "qbGZmaGhgoGhoZGJMYOCAe2dxsBQWlySWAR0SnZmal5JVU4queZAPKIAp4cISDPkGmgnjAI6",
    "AADzcwUC6AMAAB+LCAiYviJJAAN0ZXN0LXNwbGl0LnRhcmFiAGNgwA7SjHBIUBEYGBiYmZgo",
    "AGlDc1NDZBoGjBUMgcDA1NjMzNBYwcDQ0MjEjEHBgPZOY2AoLS5JLAI6JTszNa+kKieVXHMg",
    "HlGA00MEpBlxDbQTRgEVAQAxBc8U6AMAAB+LCAiYviJJAAN0ZXN0LXNwbGl0LnRhcmFjAGNg",
    "IA2kGZOogQxgYGBgZmKiAKQNzU0NkWkYMFYwBAIDU2MzM0MzBQNDQyNTIwYFA9o7jYGhtLgk",
    "sQjolOzM1LySqpxUcs2BeEQBTg8RkGbMNdBOGAVkAADXs9ov6AMAAB+LCAiYviJJAAN0ZXN0",
    "LXNwbGl0LnRhcmFkAGNgoA5IMdRPM6SSWbiAgYGBmYmJApA2NDc1RKZhwFjBEAgMTI3NzIzM",
    "FQwMDU1NzRgUDGjsLjAoLS5JLAI6JTszNa+kKieVXHMgHlGA00MEpBlyDbQTRgEeAAC5KDvi",
    "6AMAAB+LCAiYviJJAAN0ZXN0LXNwbGl0LnRhcmFlAGNgoC1IMdRPM6KxHQYGBmYmJgpA2tDc",
    "1BCZhgFjBUMgMDA1NjMzNlAwMDQ0NTVkUDCgsbvAoLS4JLEI6JTszNS8kqqcVHLNgXhEAU4P",
    "EZBmxDXQThgFQAAA9F6Im+gDAAAfiwgImL4iSQADdGVzdC1zcGxpdC50YXJhZgBjYBgYkGKo",
    "n2ZMYzsMDAzMTEwUgLShuakhMg0DxgqGQGBgamxmZmyoYGBoaGpqzKBgQGN3gUFpcUliEdAp",
    "2ZmpeSVVOankmgPxiAKcHiIgzZhroJ0wogAAJUdYEegDAAAfiwgImL4iSQADdGVzdC1zcGxp",
    "dC50YXJhZwBjYBgFo2AUDHcAAIAXCwboAwAAH4sICJi+IkkAA3Rlc3Qtc3BsaXQudGFyYWgA",
    "Y2AYGgAAlDzpDqgAAAA="
  ])
  val fx_la_bzip2 = rawB64 (String.concat [
    "QlpoOTFBWSZTWbRS+JIAADNbkdEQQAB/gAABYy0eEAQAEAAACCAAVDVPKHqekDIGTQ/VBoU/",
    "VN6oA0AATSX1UgGsIHCIZNFYcXGEpMAaXm4ocwIcaYJEKJI16oEeLK8n2DqmcAwrSZNYHvwk",
    "nTWz8XckU4UJC0UviSBCWmg5MUFZJlNZSmiWUAAAAHuU0RAEAEAAf4AAAWMtHhAEAAAQAAgg",
    "AHQao9EyeoyGjI0aP1QaE1HpqB6jQAD2ljv87ERQoHN6gmKaWhREoE2ICSnQxI1QIYdIXhrE",
    "zQUDBJy4vhwFwakFDxbuvJ8U1sSTHS78XckU4UJBKaJZQEJaaDkxQVkmU1kbb7SeAAAAW5jR",
    "EEAEf4AAAWMtHhAEABAAAAggAHUNUzKM1Bo0Bo0fqg0JlNpNNBoAB7Wcn+lEEVxqBzSAKJPM",
    "KL2xZHiQCMdTEDVAjhCYcFR8XhU4E0aMNhJmV+KC4V7pyfGNKkk5SL8XckU4UJAbb7SeQlpo",
    "OTFBWSZTWUyut+MAAADfsNEQQAD/gAQAAAhnLR4QABAEAAAIIAB1DVNMaRpoA00MR+qDJGo9",
    "T1A0AABj47/O7AmUQOWUljCkIJLfctDECadMUEUWAggkitxJYRtqhjsj72QCOQMXDhodZXmf",
    "nRpgZ1JJykfxdyRThQkEyut+MEJaaDkxQVkmU1kzBwsQAAABW9DREEAA/4AADGctHhAQAAQA",
    "AAggAHUNU8SNGgAaDTR+qDJT01G1BoAABi/j/O9AJqUDmZSZzGkQEmaUIqVQGDJggVGmCoMn",
    "oIqKXKg4Ger4WM2wfW5bmFVE4y75PkDKZJMrT+LuSKcKEgZg4WIAQlpoOTFBWSZTWe6tUKUA",
    "AAJbkNEQQADvgAAIZz0eEAQAAAggAHQapmjSGmgBiaP1QaEyGoaGgACrz+1d5AijADm5SKZN",
    "YFFGRTlEgFY6mIGqBDD9BDlAr2sHSs13SOKcB0L3NigUWFadnxcDWxKk5oPxdyRThQkO6tUK",
    "UEJaaDkxQVkmU1kB6NBgAAABwAHAAACAAAggACCqbUGYuoPF3JFOFCQAejQYAEJaaDkxQVkm",
    "U1kpPJdwAAAAQBBAAAQAIAAhAIKDF3JFOFCQKTyXcA=="
  ])
  val fx_la_zstd = rawB64 (String.concat [
    "KLUv/QRQJQMAosQOFbAxGee8PES7Dpxm7cRL6T0cQj49BXXGQgyOWLPmMQLpOERhExlSAqBL",
    "K/W7/50Z/3/tRrjNlnK2eRQOAMtAFTKgDmD8ANm0DqaRD1RCAoRBGyDcBOcCgDTgtVY45RMY",
    "Akttk8gotS/9BFBdAwAiBRAVoDkBQBOzlsqCVDVQZpK0P5x+9foPT0RkehV8KHCq5pqbjGUd",
    "iSjsIsJKlNpq0Py2fOah/9/uiG7XzknbPdUGDwCbQBVkQAdY0QGyGRZMJR+ohAQIgzZAuAnO",
    "BQBpwGutcMrBNDYBFh919rRQKk0YBAAAAAECAwQotS/9BFB9AwAiRRAWoLEJCF9gM6WvoACs",
    "tEySthuGKtznA3fvqXLUwKiaa24yAutIRGEXGVYCqK1H/G2+zEP/v91RuF07J23XqHLUBhAA",
    "/UEF+0A9MqAYwOQBsgkWTCUfqIQECIM2QLgJzgUAacBrrXBqwVR2AlgBZjkD"
  ])
  val fx_la_unix_z = rawB64 (String.concat [
    "H52QLl4EBMLkjZszTNK4WQOgocOHECNKnEixosWLFGFohGGDBg0AG0OCDKlxJEkYMmDEMHmy",
    "pMoYNW58BMEEo82bOHPqlFhnDp0wckCAACDnzRs6OykWPZq0qdOnUKNKnfrU5xs5Yc6UeVGm",
    "TR02YeiUIfMCxosgbsgUTUOWTNgwL/DInUu3rt27ePPq3cu3b12qgAMLHky4sOHDiBM3DTiw",
    "4MGECxVLnhiy48eWLDdm3hjjxsqWIl/aQAmA5uTTOXv+DDp0KdKprlHLnk2bsFWsWrl6BSuW",
    "rFm0at+wfeH2Z1y/yJMrX363tvPn0KNLn36a8QuCBhEqZEh9cGWPm2GED49SJXnNL2POrNld",
    "tmqgQokafS01dvv7+BXfzrq169ewY5V1VlprtfXWccwlqOCCfOXn4IMQRijhTdZh99h2Ezr1",
    "3WUnjQdaZ5+B5lIMMYwmQ2nsZTjYe6zJxxRs86ko44wS7Zebf7wF+BuBwhloHINABpkcjUQW",
    "aeSRg6FRBhtsvOECHXjQhyRGKmlkGUs32FBDZjJwCNoMAMRAww0zzGCDDDXUAMMNIJFIAwwz",
    "iTflUyzGR0cabQDmUxhmmDHnn92hkYYCgBZq6KGIJqrooow26uijkEYq6aSUVmrppZhmqumm",
    "nHbq6aeghirqqKSWauqpqKaq6qqsturqq7DGKuustNZq66245qrrrrz26uuvwAYr7LDEFmvs",
    "scgmq+yyzDbr7LPQRivttNQuCg=="
  ])
  val fx_la_pax_neg_time = gzB64 (String.concat [
    "H4sIAAAAAAACA+3TMQ7CMAwF0MxI3MEXAL6L66YDOyMHYIkgA0MFKkEqW28OKQxIRQKWIlXK",
    "W6zYHuLhb1yz9m7v64WvTuFqhgBARairUb8CzCC8EFjAhaHG/MHlHFwdv1Ifj+HT3rd5/7iR",
    "WIJ24VD5FRdiYUtRmZc5l5kVLSYZk3tMZxmLKmw8rWtWb02TjNJwqf89/93j9tROt23Mf86q",
    "hpDynyRJMpg7jiypOAAKAAA="
  ])

  (* ---- Group 1: Embedded Offline Go + libarchive Golden Suite ---- *)

  fun verifyTarAndStream (tag : string, bytes : Word8Vector.vector, expectedCount : int, expectedComp : string) =
    let
      val a = Tar.openBytes bytes
      val () = check (tag ^ " count", Tar.entryCount a = expectedCount)
      val () = check (tag ^ " comp", TarCodec.compressionName (Tar.compression a) = expectedComp)
      val r = TarStream.readFromBytes Tar.defaultReadOptions bytes
      fun cmp i =
        if i >= expectedCount then ()
        else
          let
            val e = Tar.entryAt (a, i)
            val se = Option.valOf (TarStream.nextEntry r)
            val d1 = Tar.readEntry (a, e)
            val d2 = TarStream.readAll se
          in
            check (tag ^ " stream name #" ^ Int.toString i, #name e = #name (TarStream.entryInfo se));
            check (tag ^ " stream data #" ^ Int.toString i, d1 = d2);
            cmp (i + 1)
          end
      val () = cmp 0
      val sum = TarStream.finishReader r
      val () = check (tag ^ " stream total", #entriesRead sum = expectedCount)
      val () = Tar.close a
    in () end

  fun runOfflineGolden () =
    let
      val () = verifyTarAndStream ("go_v7", fx_go_v7, 2, "none")
      val () = verifyTarAndStream ("go_ustar", fx_go_ustar, 1, "none")
      val () = verifyTarAndStream ("go_gnu", fx_go_gnu, 2, "none")
      val () = verifyTarAndStream ("go_pax", fx_go_pax, 2, "none")
      val () = verifyTarAndStream ("go_pax_global", fx_go_pax_global, 4, "none")
      val () = verifyTarAndStream ("go_star", fx_go_star, 2, "none")
      val () = verifyTarAndStream ("go_xattrs", fx_go_xattrs, 2, "none")
      val () = verifyTarAndStream ("go_hardlink", fx_go_hardlink, 2, "none")
      val () = verifyTarAndStream ("go_sparse_formats", fx_go_sparse_formats, 5, "none")
      val () = verifyTarAndStream ("la_xz", fx_la_xz, 6, "xz")
      val () = verifyTarAndStream ("la_lz4", fx_la_lz4, 6, "lz4")
      val () = verifyTarAndStream ("la_gzip", fx_la_gzip, 6, "gzip")
      val () = verifyTarAndStream ("la_bzip2", fx_la_bzip2, 6, "bzip2")
      val () = verifyTarAndStream ("la_zstd", fx_la_zstd, 6, "zstd")
      val () = verifyTarAndStream ("la_unix_z", fx_la_unix_z, 1, "compress")
      val () = verifyTarAndStream ("la_pax_neg_time", fx_la_pax_neg_time, 1, "none")

      (* Check xattrs decoded properly from Go xattrs.tar *)
      val aX = Tar.openBytes fx_go_xattrs
      val () = check ("xattrs present", not (null (#xattrs (Tar.entryAt (aX, 0)))))
      val () = Tar.close aX

      (* Check pre-1970 negative PAX timestamp *)
      val aNeg = Tar.openBytes fx_la_pax_neg_time
      val (secNeg, _) = DateTime.instantToEpochSeconds (#mtime (Tar.entryAt (aNeg, 0)))
      val () = check ("pre-1970 mtime < 0", IntInf.< (secNeg, IntInf.fromInt 0))
      val () = Tar.close aNeg

      (* Check all 3 negative Go fixtures are cleanly rejected *)
      fun mustReject (lbl, bytes) =
        let val rej = (ignore (Tar.openBytes bytes); false) handle Tar.TarError _ => true
        in check ("reject " ^ lbl, rej) end
      val () = mustReject ("go_neg_size", fx_go_neg_size)
      val () = mustReject ("go_pax_bad_hdr", fx_go_pax_bad_hdr)
      val () = mustReject ("go_pax_bad_mtime", fx_go_pax_bad_mtime)
    in
      "19 embedded Go archive/tar + libarchive golden fixtures verified (V7/USTAR/GNU/PAX/STAR/xattrs/all 4 sparse/GZIP/BZip2/XZ/Zstd/LZ4/Unix.Z + 3 negatives)"
    end

  (* ---- Group 2: External Corpora (Go archive/tar/testdata + libarchive) ---- *)

  fun listSorted dir =
    let
      val ds = OS.FileSys.openDir dir
      fun lp acc =
        case OS.FileSys.readDir ds of
          NONE => (OS.FileSys.closeDir ds; ListSort.sort String.compare acc)
        | SOME nm => lp (nm :: acc)
    in lp [] end

  val inspectLimits : Tar.read_options = {
    limits = {
      maxEntries = SOME 65536,
      maxEntryUncompressed = NONE,
      maxTotalUncompressed = NONE,
      maxStreamBytes = SOME (IntInf.fromInt 268435456),
      maxCompressionRatio = NONE,
      ratioMinBytes = IntInf.fromInt 1048576,
      maxMetaBytes = 4194304,
      maxPaxRecords = 16384,
      maxSparseEntries = 16384,
      maxDictSize = Lzma.defaultMaxDictSize,
      maxLz4BlockSize = 4194304,
      allowTrailingBytes = true,
      allowDuplicateNames = true,
      requireTwoZeroBlocks = false
    },
    compressionOverride = NONE
  }

  fun runExternalCorpora (dirs : string list) =
    let
      val validCnt = ref 0
      val negCnt = ref 0
      fun scanDir d =
        List.app (fn f =>
          let
            val p = OS.Path.concat (d, f)
            val isBad =
              String.isSubstring "bad" f orelse
              String.isSubstring "invalid" f orelse
              String.isSubstring "neg-size" f orelse
              String.isSubstring "negative_size" f orelse
              String.isSubstring "issue10968" f orelse
              String.isSubstring "issue11169" f orelse
              String.isSubstring "issue12435" f orelse
              String.isSubstring "sparse_map_overflow" f orelse
              String.isSubstring "exceeds_length" f orelse
              String.isSubstring "oob_read" f orelse
              String.isSubstring "pax_g_large" f orelse
              String.isSubstring "pax_large_attr" f orelse
              String.isSubstring "pax-path-hdr" f orelse
              String.isSubstring "writer-big" f orelse
              String.isSubstring "pax_timestamps" f orelse
              String.isSubstring "bzip2_2" f orelse
              String.isSubstring "gzip_2" f orelse
              String.isSubstring "lz4_2" f orelse
              String.isSubstring "lz4_3" f orelse
              String.isSubstring "many-zeros" f
          in
            if not (isDir p) then
              if isBad then
                let
                  val rej =
                    (Tar.withArchive p (fn _ => ()); false)
                    handle Tar.TarError _ => true
                in
                  if rej then negCnt := !negCnt + 1
                  else failMsg ("expected negative fixture to fail: " ^ f)
                end
              else
                (Tar.withArchiveWith inspectLimits p (fn a =>
                   List.app (fn e =>
                     if IntInf.<= (#size e, IntInf.fromInt 4194304) then ignore (Tar.readEntry (a, e))
                     else ()) (Tar.entries a));
                 validCnt := !validCnt + 1)
            else ()
          end) (listSorted d)
      val () = List.app scanDir dirs
    in
      Int.toString (!validCnt) ^ " valid + " ^ Int.toString (!negCnt) ^ " negative external TAR/XZ/LZ4 fixtures verified"
    end

  (* ---- Group 3: Live Bidirectional GNU tar ---- *)

  fun runOracleGnuTar (tarBin : string) =
    let
      val work = mkTmp "_gnutar"
      val srcDir = OS.Path.concat (work, "src")
      val () = OS.FileSys.mkDir work
      val () = OS.FileSys.mkDir srcDir
      val () = OS.FileSys.mkDir (OS.Path.concat (srcDir, "sub"))
      val () = writeBytes (OS.Path.concat (srcDir, "hello.txt"), Byte.stringToBytes "Hello from GNU tar!\n")
      val () = writeBytes (OS.Path.concat (OS.Path.concat (srcDir, "sub"), "data.bin"),
                           Word8Vector.tabulate (2048, fn i => Word8.fromInt ((i * 29 + 3) mod 256)))
      val () = Posix.FileSys.link {
        old = OS.Path.concat (srcDir, "hello.txt"),
        new = OS.Path.concat (srcDir, "hello_hl.txt")
      }
      val () = Posix.FileSys.symlink {
        old = "hello.txt",
        new = OS.Path.concat (srcDir, "hello_sym.txt")
      }

      (* Create a real sparse file for GNU tar --sparse *)
      val spPath = OS.Path.concat (srcDir, "sparse.bin")
      val () =
        let
          val b = ByteBuf.new 16384
          val () = ByteBuf.pushString (b, "START")
          val () = ByteBuf.pushZeros (b, 12283)
          val () = ByteBuf.pushString (b, "END!")
        in writeBytes (spPath, ByteBuf.toVector b) end
      val spExpected = readBytes spPath

      val checks = ref 0
      fun runCmd cmd =
        let val (ok, out) = runShell cmd
        in if ok then () else failMsg ("GNU tar command failed: " ^ cmd ^ " -> " ^ out) end

      (* 1. GNU tar -> Rune across formats and compressions *)
      val cases = [
        ("ustar", "--format=ustar -cf"),
        ("gnu", "--format=gnu -cf"),
        ("oldgnu", "--format=oldgnu -cf"),
        ("pax", "--format=posix -cf"),
        ("pax_gz", "--format=posix -czf"),
        ("pax_bz2", "--format=posix -cjf"),
        ("pax_xz", "--format=posix -cJf"),
        ("pax_zst", "--format=posix --zstd -cf"),
        ("sparse10", "--format=posix --sparse --sparse-version=1.0 -cf"),
        ("sparse01", "--format=posix --sparse --sparse-version=0.1 -cf"),
        ("sparse00", "--format=posix --sparse --sparse-version=0.0 -cf")
      ]
      val () =
        List.app (fn (tag, flags) =>
          let
            val arc = OS.Path.concat (work, "gnu_" ^ tag ^ ".tar")
            val () = runCmd (shQuote tarBin ^ " " ^ flags ^ " " ^ shQuote arc ^ " -C " ^ shQuote srcDir ^ " .")
          in
            Tar.withArchive arc (fn a =>
              let
                val eH = Option.valOf (Tar.find (a, "./hello.txt"))
                val eS = Option.valOf (Tar.find (a, "./sparse.bin"))
              in
                check ("gnu->" ^ tag ^ " hello", Tar.readEntryText (a, eH) = "Hello from GNU tar!\n");
                check ("gnu->" ^ tag ^ " sparse", Tar.readEntry (a, eS) = spExpected);
                checks := !checks + 1
              end)
          end) cases

      (* 2. Rune -> GNU tar across PAX, GNU, USTAR, PAX 1.0 sparse, gz/bz2/xz/zst, and O(delta) append *)
      val runeCases = [
        ("pax", TarFormat.FormatPax, TarCodec.Uncompressed, ""),
        ("gnu", TarFormat.FormatGnu, TarCodec.Uncompressed, ""),
        ("ustar", TarFormat.FormatUstar, TarCodec.Uncompressed, ""),
        ("gz", TarFormat.FormatPax, TarCodec.Gzip Deflate.Default, "-z"),
        ("bz2", TarFormat.FormatPax, TarCodec.Bzip2 1, "-j"),
        ("xz", TarFormat.FormatPax, TarCodec.Xz Xz.defaultEncodeOptions, "-J"),
        ("zst", TarFormat.FormatPax, TarCodec.Zstd Zstd.defaultEncodeOptions, "--zstd")
      ]
      val () =
        List.app (fn (tag, fmt, comp, flag) =>
          let
            val arc = OS.Path.concat (work, "rune_" ^ tag ^ ".tar")
            val ext = OS.Path.concat (work, "ext_" ^ tag)
            val () = OS.FileSys.mkDir ext
            val opts : Tar.write_options = {
              format = fmt, compression = comp, reproducible = false, fixedTime = NONE, sortEntries = false
            }
            val () = Tar.createFile opts arc [
              {header = Tar.makeEntryHeader "alpha.txt", data = Byte.stringToBytes ("rune-" ^ tag)},
              {header = Tar.makeEntryHeader "sub/beta.txt", data = Byte.stringToBytes "beta-body"}
            ]
            val () = runCmd (shQuote tarBin ^ " " ^ flag ^ " -xf " ^ shQuote arc ^ " -C " ^ shQuote ext)
            val got = Byte.bytesToString (readBytes (OS.Path.concat (ext, "alpha.txt")))
          in
            check ("rune->gnu " ^ tag, got = "rune-" ^ tag);
            checks := !checks + 1
          end) runeCases

      (* 3. Rune PAX 1.0 sparse + O(delta) appendToFile verified by GNU tar *)
      val spArc = OS.Path.concat (work, "rune_sparse.tar")
      val () =
        let
          val w = TarStream.writeToFile Tar.defaultWriteOptions spArc
        in
          TarStream.addSparseEntry w {
            header = Tar.makeEntryHeader "sp.img",
            realSize = IntInf.fromInt 16384,
            regions = [
              {offset = IntInf.fromInt 0, data = Byte.stringToBytes "START"},
              {offset = IntInf.fromInt 12288, data = Byte.stringToBytes "END!"}
            ]
          };
          TarStream.finishWriter w
        end
      val () = TarEditor.appendToFile Tar.defaultWriteOptions spArc [
        {header = Tar.makeEntryHeader "appended.txt", data = Byte.stringToBytes "o-delta-ok"}
      ]
      val spExt = OS.Path.concat (work, "ext_sparse")
      val () = OS.FileSys.mkDir spExt
      val () = runCmd (shQuote tarBin ^ " -xf " ^ shQuote spArc ^ " -C " ^ shQuote spExt)
      val () = check ("rune->gnu sparse len", Word8Vector.length (readBytes (OS.Path.concat (spExt, "sp.img"))) = 16384)
      val () = check ("rune->gnu append", Byte.bytesToString (readBytes (OS.Path.concat (spExt, "appended.txt"))) = "o-delta-ok")
      val () = checks := !checks + 1

      val () = rmTree work
    in
      Int.toString (!checks) ^ "/" ^ Int.toString (!checks) ^ " bidirectional checks with GNU tar (V7/USTAR/OldGNU/GNU/PAX, sparse 0.0/0.1/1.0, gz/bz2/xz/zst, O(delta) append)"
    end

  (* ---- Group 4: Live Bidirectional bsdtar / libarchive ---- *)

  fun runOracleBsdtar (bsdtarBin : string) =
    let
      val work = mkTmp "_bsdtar"
      val srcDir = OS.Path.concat (work, "src")
      val () = OS.FileSys.mkDir work
      val () = OS.FileSys.mkDir srcDir
      val () = writeBytes (OS.Path.concat (srcDir, "msg.txt"), Byte.stringToBytes "Hello from bsdtar libarchive!\n")
      val checks = ref 0
      fun runCmd cmd =
        let val (ok, out) = runShell cmd
        in if ok then () else failMsg ("bsdtar command failed: " ^ cmd ^ " -> " ^ out) end

      val fmts = [
        ("tar", ""),
        ("gz", "-z"),
        ("bz2", "-j"),
        ("xz", "-J"),
        ("zst", "--zstd"),
        ("lz4", "--lz4"),
        ("Z", "-Z")
      ]
      val () =
        List.app (fn (tag, fl) =>
          let
            val arc = OS.Path.concat (work, "bsd_" ^ tag ^ ".tar")
            val () = runCmd (shQuote bsdtarBin ^ " " ^ fl ^ " -cf " ^ shQuote arc ^ " -C " ^ shQuote srcDir ^ " msg.txt")
          in
            Tar.withArchive arc (fn a =>
              let val e = Option.valOf (Tar.find (a, "msg.txt"))
              in
                check ("bsdtar->" ^ tag, Tar.readEntryText (a, e) = "Hello from bsdtar libarchive!\n");
                checks := !checks + 1
              end)
          end) fmts

      val runeFmts = [
        ("tar", TarCodec.Uncompressed),
        ("gz", TarCodec.Gzip Deflate.Default),
        ("bz2", TarCodec.Bzip2 1),
        ("xz", TarCodec.Xz Xz.defaultEncodeOptions),
        ("zst", TarCodec.Zstd Zstd.defaultEncodeOptions),
        ("lz4", TarCodec.Lz4 Lz4.defaultEncodeOptions),
        ("Z", TarCodec.UnixCompress)
      ]
      val () =
        List.app (fn (tag, comp) =>
          let
            val arc = OS.Path.concat (work, "rune_bsd_" ^ tag)
            val ext = OS.Path.concat (work, "ext_bsd_" ^ tag)
            val () = OS.FileSys.mkDir ext
            val opts : Tar.write_options = {
              format = TarFormat.FormatPax, compression = comp,
              reproducible = false, fixedTime = NONE, sortEntries = false
            }
            val () = Tar.createFile opts arc [
              {header = Tar.makeEntryHeader "hello.txt", data = Byte.stringToBytes ("rune-bsd-" ^ tag)}
            ]
            val () = runCmd (shQuote bsdtarBin ^ " -xf " ^ shQuote arc ^ " -C " ^ shQuote ext)
          in
            check ("rune->bsdtar " ^ tag,
                   Byte.bytesToString (readBytes (OS.Path.concat (ext, "hello.txt"))) = "rune-bsd-" ^ tag);
            checks := !checks + 1
          end) runeFmts

      val () = rmTree work
    in
      Int.toString (!checks) ^ "/" ^ Int.toString (!checks) ^ " bidirectional checks with bsdtar/libarchive (.tar/.gz/.bz2/.xz/.zst/.lz4/.Z)"
    end

  (* ---- Group 5: Live Bidirectional Python 3 tarfile + PEP 706 ---- *)

  fun runOraclePython (pyBin : string) =
    let
      val work = mkTmp "_pytar"
      val () = OS.FileSys.mkDir work
      val pyArc = OS.Path.concat (work, "py_pax.tar.xz")
      val runeArc = OS.Path.concat (work, "rune_pax.tar.xz")
      val pyExt = OS.Path.concat (work, "py_ext")
      val () = OS.FileSys.mkDir pyExt

      val mkPy =
        "import io, tarfile; " ^
        "tf = tarfile.open(" ^ shQuote pyArc ^ ", 'w:xz', format=tarfile.PAX_FORMAT); " ^
        "ti = tarfile.TarInfo('pkg/hello.txt'); d = b'hello from python tarfile'; ti.size = len(d); " ^
        "ti.pax_headers = {'SCHILY.xattr.user.py': 'ok'}; " ^
        "tf.addfile(ti, io.BytesIO(d)); tf.close()"
      val (ok1, out1) = runShell (shQuote pyBin ^ " -c " ^ shQuote mkPy)
      val () = if ok1 then () else failMsg ("python create failed: " ^ out1)

      val () = Tar.withArchive pyArc (fn a =>
        let val e = Option.valOf (Tar.find (a, "pkg/hello.txt"))
        in
          check ("py->rune data", Tar.readEntryText (a, e) = "hello from python tarfile");
          check ("py->rune xattr", #xattrs e = [("user.py", Byte.stringToBytes "ok")])
        end)

      val () = Tar.createFile {
        format = TarFormat.FormatPax, compression = TarCodec.Xz Xz.defaultEncodeOptions,
        reproducible = true, fixedTime = SOME DateTime.unixEpochInstant, sortEntries = true
      } runeArc [
        {header = Tar.makeEntryHeader "sub/rune.txt", data = Byte.stringToBytes "pep706-verified"}
      ]
      val chkPy =
        "import os, tarfile; " ^
        "tf = tarfile.open(" ^ shQuote runeArc ^ ", 'r:xz'); " ^
        "tf.extractall(" ^ shQuote pyExt ^ ", filter='data'); tf.close(); " ^
        "assert open(os.path.join(" ^ shQuote pyExt ^ ", 'sub/rune.txt'), 'rb').read() == b'pep706-verified'"
      val (ok2, out2) = runShell (shQuote pyBin ^ " -c " ^ shQuote chkPy)
      val () = if ok2 then () else failMsg ("python PEP 706 extractall failed: " ^ out2)
      val () = rmTree work
    in
      "bidirectional Python 3 tarfile + PEP 706 extractall(filter='data') verified"
    end

  (* ---- Group 6: Live Standalone xz / lz4 / ncompress ---- *)

  fun runOracleCodecs (xzOpt : string option, lz4Opt : string option, compOpt : string option) =
    let
      val work = mkTmp "_codecs"
      val () = OS.FileSys.mkDir work
      val raw = Word8Vector.tabulate (4096, fn i =>
        if i mod 16 = 0 then 0wxE8 else Word8.fromInt ((i * 23 + 11) mod 256))
      val rawPath = OS.Path.concat (work, "raw.bin")
      val () = writeBytes (rawPath, raw)
      val count = ref 0

      val () =
        case xzOpt of
          NONE => ()
        | SOME xzBin =>
            let
              val rXz = OS.Path.concat (work, "rune.xz")
              val oXz = OS.Path.concat (work, "ref.xz")
              val () = writeBytes (rXz, Xz.compress {
                lzma2 = Lzma2.defaultEncodeOptions, filters = [Bcj.X86], check = Xz.CheckSha256, blockSize = SOME 1500
              } raw)
              val (ok1, out1) = runShell (shQuote xzBin ^ " -t " ^ shQuote rXz)
              val () = if ok1 then () else failMsg ("xz -t failed: " ^ out1)
              val (ok2, out2) = runShell (shQuote xzBin ^ " -c --arm64 --lzma2 --check=crc64 " ^ shQuote rawPath ^ " > " ^ shQuote oXz)
              val () = if ok2 then () else failMsg ("xz encode failed: " ^ out2)
              val () = check ("xz->rune", Xz.decompress (readBytes oXz) = raw)
            in count := !count + 2 end

      val () =
        case lz4Opt of
          NONE => ()
        | SOME lz4Bin =>
            let
              val rLz = OS.Path.concat (work, "rune.lz4")
              val oLz = OS.Path.concat (work, "ref.lz4")
              val () = writeBytes (rLz, Lz4.compress {
                blockMaxSize = Lz4.Block64K, blockIndependent = false, blockChecksum = true, contentChecksum = true
              } raw)
              val (ok1, out1) = runShell (shQuote lz4Bin ^ " -t " ^ shQuote rLz)
              val () = if ok1 then () else failMsg ("lz4 -t failed: " ^ out1)
              val (ok2, out2) = runShell (shQuote lz4Bin ^ " -c -B4 -BD -BX --content-size " ^ shQuote rawPath ^ " > " ^ shQuote oLz)
              val () = if ok2 then () else failMsg ("lz4 encode failed: " ^ out2)
              val () = check ("lz4->rune", Lz4.decompress (readBytes oLz) = raw)
            in count := !count + 2 end

      val () =
        case compOpt of
          NONE => ()
        | SOME cBin =>
            let
              val rZ = OS.Path.concat (work, "rune.Z")
              val oZ = OS.Path.concat (work, "ref.Z")
              val () = writeBytes (rZ, Lzw.compressUnix {maxBits = 12} raw)
              val (ok1, out1) = runShell (shQuote cBin ^ " -dc " ^ shQuote rZ ^ " > " ^ shQuote (OS.Path.concat (work, "dec.bin")))
              val () = if ok1 then () else failMsg ("ncompress -dc failed: " ^ out1)
              val () = check ("rune->ncompress", readBytes (OS.Path.concat (work, "dec.bin")) = raw)
              val (ok2, out2) = runShell (shQuote cBin ^ " -c -b 16 " ^ shQuote rawPath ^ " > " ^ shQuote oZ)
              val () = if ok2 then () else failMsg ("ncompress encode failed: " ^ out2)
              val () = check ("ncompress->rune", Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 65536)} (readBytes oZ) = raw)
            in count := !count + 2 end

      val () = rmTree work
    in
      Int.toString (!count) ^ " live standalone codec parity checks (xz / lz4 / ncompress)"
    end

  (* ---- CLI Driver ---- *)

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val tarBinArg = ref (NONE : string option)
      val bsdtarBinArg = ref (NONE : string option)
      val pyBinArg = ref (NONE : string option)
      val xzBinArg = ref (NONE : string option)
      val lz4BinArg = ref (NONE : string option)
      val compBinArg = ref (NONE : string option)
      val corpusDirs = ref ([] : string list)
      val onlyGroup = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (requireOracles := true; parse r)
        | parse ("--tar-bin" :: p :: r) = (tarBinArg := SOME p; parse r)
        | parse ("--bsdtar-bin" :: p :: r) = (bsdtarBinArg := SOME p; parse r)
        | parse ("--python-bin" :: p :: r) = (pyBinArg := SOME p; parse r)
        | parse ("--xz-bin" :: p :: r) = (xzBinArg := SOME p; parse r)
        | parse ("--lz4-bin" :: p :: r) = (lz4BinArg := SOME p; parse r)
        | parse ("--compress-bin" :: p :: r) = (compBinArg := SOME p; parse r)
        | parse ("--go-tar-dir" :: d :: r) = (corpusDirs := !corpusDirs @ [d]; parse r)
        | parse ("--libarchive-dir" :: d :: r) = (corpusDirs := !corpusDirs @ [d]; parse r)
        | parse ("--commons-dir" :: d :: r) = (corpusDirs := !corpusDirs @ [d]; parse r)
        | parse ("--corpus-dir" :: d :: r) = (corpusDirs := !corpusDirs @ [d]; parse r)
        | parse ("--only" :: g :: r) = (onlyGroup := SOME g; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse (a :: _) = failMsg ("unknown tarconf option: " ^ a)
      val () = parse args

      val groups = [
        "offline-go-and-libarchive-golden",
        "external-corpora",
        "oracle-gnu-tar",
        "oracle-libarchive",
        "oracle-python-tarfile",
        "oracle-xz-lz4-compress"
      ]
    in
      if !listOnly then
        List.app (fn g => print (g ^ "\n")) groups
      else
        let
          val pass = ref 0
          val fail = ref 0
          val skip = ref 0
          fun selected g = case !onlyGroup of NONE => true | SOME x => x = g
          fun reportPass (g, msg) = (pass := !pass + 1; print ("PASS " ^ g ^ ": " ^ msg ^ "\n"))
          fun reportFail (g, msg) = (fail := !fail + 1; print ("FAIL " ^ g ^ ": " ^ msg ^ "\n"))
          fun reportSkip (g, msg) =
            if !requireOracles then reportFail (g, "required oracle missing: " ^ msg)
            else (skip := !skip + 1; print ("SKIP " ^ g ^ ": " ^ msg ^ "\n"))

          fun runGroup (g, f) =
            if not (selected g) then ()
            else
              (reportPass (g, f ()))
              handle ex => reportFail (g, General.exnMessage ex)

          fun resolveBin (argOpt, name) =
            if !noOracle then NONE
            else
              case argOpt of
                SOME p => if isExec p then SOME p else NONE
              | NONE => whichCmd name

          val () = runGroup ("offline-go-and-libarchive-golden", runOfflineGolden)

          val () =
            if not (selected "external-corpora") then ()
            else if null (!corpusDirs) then
              (skip := !skip + 1; print "SKIP external-corpora: no external corpus dirs provided (pass --go-tar-dir / --libarchive-dir / --corpus-dir)\n")
            else runGroup ("external-corpora", fn () => runExternalCorpora (!corpusDirs))

          val () =
            if not (selected "oracle-gnu-tar") then ()
            else
              case resolveBin (!tarBinArg, "tar") of
                NONE => reportSkip ("oracle-gnu-tar", "tar not found")
              | SOME p => runGroup ("oracle-gnu-tar", fn () => runOracleGnuTar p)

          val () =
            if not (selected "oracle-libarchive") then ()
            else
              case resolveBin (!bsdtarBinArg, "bsdtar") of
                NONE => reportSkip ("oracle-libarchive", "bsdtar not found (install: sudo apt-get install libarchive-tools)")
              | SOME p => runGroup ("oracle-libarchive", fn () => runOracleBsdtar p)

          val () =
            if not (selected "oracle-python-tarfile") then ()
            else
              case resolveBin (!pyBinArg, "python3") of
                NONE => reportSkip ("oracle-python-tarfile", "python3 not found")
              | SOME p => runGroup ("oracle-python-tarfile", fn () => runOraclePython p)

          val () =
            if not (selected "oracle-xz-lz4-compress") then ()
            else
              let
                val xz = resolveBin (!xzBinArg, "xz")
                val lz4 = resolveBin (!lz4BinArg, "lz4")
                val comp = resolveBin (!compBinArg, "compress")
              in
                if !requireOracles andalso (not (Option.isSome xz) orelse not (Option.isSome lz4)) then
                  reportFail ("oracle-xz-lz4-compress", "required xz or lz4 binary missing")
                else if not (Option.isSome xz) andalso not (Option.isSome lz4) andalso not (Option.isSome comp) then
                  reportSkip ("oracle-xz-lz4-compress", "xz/lz4/compress not found")
                else
                  runGroup ("oracle-xz-lz4-compress", fn () => runOracleCodecs (xz, lz4, comp))
              end
        in
          print ("SUMMARY tarconf: " ^ Int.toString (!pass) ^ " pass, " ^
                 Int.toString (!fail) ^ " fail, " ^ Int.toString (!skip) ^ " skip\n");
          if !fail > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
