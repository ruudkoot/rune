-- rows: lib.systemio.hready lib.systemio.getline
-- Report 2010 41.4.2, 41.5.1: hReady sees input waiting; isEOF is False while standard input has more and True at its
-- end, where hReady, getChar and getLine fail with an end-of-file error; getLine takes a last line that has no newline.
module Main (main) where

import System.IO
import System.IO.Error

eofError :: IO a -> IO Bool
eofError act = try act >>= return . either isEOFError (const False)

main :: IO ()
main = do
  r <- hReady stdin
  let loop acc = do
        e <- isEOF
        if e then return (reverse acc) else getLine >>= \l -> loop (l : acc)
  ls <- loop []
  e <- isEOF
  print (r, ls, e)
  errs <- sequence [eofError (hReady stdin), eofError getChar, eofError getLine]
  print errs
