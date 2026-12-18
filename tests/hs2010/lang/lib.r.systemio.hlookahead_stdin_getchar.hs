-- rows: lib.r.systemio.iseof lib.r.systemio.hready lib.systemio.getchar lib.systemio.getcontents
-- Report 2010 41: getChar is hGetChar stdin and getContents hGetContents stdin, and hLookAhead, isEOF (hIsEOF on
-- stdin) and hReady look at the next character without removing it, so that getChar, getLine and getContents
-- after them give it (the haskell2010 roadmap's D45: they skipped it before M14).
module Main (main) where

import System.IO

main :: IO ()
main = do
  e <- isEOF
  c <- getChar
  e2 <- hReady stdin
  l <- getLine
  print (e, c, e2, l)
  a <- hLookAhead stdin
  b <- getChar
  a2 <- hLookAhead stdin
  l2 <- getLine
  print (a, b, a2, l2)
  e3 <- isEOF
  a3 <- hLookAhead stdin
  r <- getContents
  print (e3, a3, r)
