-- Report 2010 41: how a Char above 255 is written to a file is not said. rhc's: a file's characters are UTF-8 on every
-- host, so "\256\8364" is five bytes (C4 80 E2 82 AC), which hFileSize counts, and it reads back as the two
-- characters it was; a character of each width of UTF-8 does too. Written by hand from 98's lib.r.io.encoding_utf8,
-- whose byte that begins no UTF-8 sequence is written by `system`, which 2010 drops.
module Main (main) where

import System.IO

size :: FilePath -> IO Integer
size f = do
  h <- openFile f ReadMode
  n <- hFileSize h
  hClose h
  return n

main :: IO ()
main = do
  writeFile "u.txt" "\256\8364"
  n <- size "u.txt"
  s <- readFile "u.txt"
  print (n, s, length s)
  let w = "a\233\8364\128512\1114111"
  writeFile "w.txt" w
  m <- size "w.txt"
  t <- readFile "w.txt"
  print (m, t == w, map fromEnum t)
