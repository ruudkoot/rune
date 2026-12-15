-- rows: lib.systemio.export.hsetfilesize lib.systemio.histerminaldevice lib.systemio.export.histerminaldevice lib.systemio.hgetecho lib.systemio.export.hgetecho lib.systemio.hsetecho lib.systemio.export.hsetecho lib.systemio.hshow lib.systemio.export.hshow
-- Report 2010 41: hSetFileSize cuts a file to a size or extends it, what a handle holds written first;
-- hIsTerminalDevice is False of a file and of the standard handles, which the runner gives files; hGetEcho of a
-- handle not a terminal's is False and hSetEcho does nothing, as in base 4.3; and hShow, base 4.3's text, of the
-- standard handles, of a file in each mode, a semi-closed one and a closed one.
module Main (main) where

import System.IO

main :: IO ()
main = do
  let f = "hsetfilesize.tmp"
  h <- openFile f WriteMode
  hPutStr h "0123456789"
  hSetFileSize h 4
  hClose h
  s <- readFile f
  print (s, length s)
  h2 <- openFile f ReadWriteMode
  hSetFileSize h2 6
  n <- hFileSize h2
  t <- hIsTerminalDevice h2
  hClose h2
  s2 <- readFile f
  print (n, map fromEnum s2, t)
  ts <- mapM hIsTerminalDevice [stdin, stdout, stderr]
  es <- mapM hGetEcho [stdin, stdout]
  hSetEcho stdin False
  print (ts, es)
  mapM hShow [stdin, stdout, stderr] >>= mapM_ putStrLn
  hw <- openFile f WriteMode
  hSetBuffering hw (BlockBuffering (Just 64))
  ha <- openFile "hsetfilesize2.tmp" AppendMode
  hSetBuffering ha (BlockBuffering Nothing)
  hc <- openFile "hsetfilesize3.tmp" ReadWriteMode
  hSetBuffering hc NoBuffering
  mapM hShow [hw, ha, hc] >>= mapM_ putStrLn
  mapM_ hClose [hw, ha, hc]
  hr <- openFile f ReadMode
  _ <- hGetContents hr
  hShow hr >>= putStrLn
  hShow hw >>= putStrLn
