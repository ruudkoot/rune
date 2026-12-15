-- rows: lib.r.io.iseof lib.r.io.hready io.getchar io.getcontents
-- Report 21.9.3, 21.5, 21.9.1, 7.1: hLookAhead, isEOF (hIsEOF on stdin) and hReady look at the next character of
-- stdin without removing it, so that getChar, getLine and getContents after them give it (the haskell2010
-- roadmap's D45: getChar and getContents skipped it before).
module Main (main) where

import IO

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
