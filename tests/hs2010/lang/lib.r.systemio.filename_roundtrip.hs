-- Report 2010 41.2: a file's name is a String whose meaning is the system's. rhc's: the name's characters are its
-- UTF-8 bytes; a file made by writeFile under a name of characters beyond ASCII is found again by that name, and by no
-- other. Written by hand from 98's lib.r.io.filename_utf8, which sees the bytes by `system "ls"` and makes a
-- directory by Directory, both of which 2010 drops.
module Main (main) where

import System.IO
import System.IO.Error

found :: FilePath -> IO Bool
found f = catch (openFile f ReadMode >>= hClose >> return True) (\e -> if isDoesNotExistError e then return False else ioError e)

main :: IO ()
main = do
  writeFile "\233.txt" "x"
  writeFile "\8364\955.txt" "y"
  s <- readFile "\233.txt"
  t <- readFile "\8364\955.txt"
  fs <- mapM found ["\233.txt", "\8364\955.txt", "e.txt", "\201.txt", "\195\169.txt"]
  print (s, t, fs)
