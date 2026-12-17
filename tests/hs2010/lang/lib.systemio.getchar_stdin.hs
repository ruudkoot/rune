-- rows: lib.systemio.getline lib.systemio.readln lib.systemio.readio lib.systemio.getcontents lib.systemio.print lib.systemio.putchar lib.systemio.putstr lib.systemio.putstrln
-- Report 2010 41.5: the standard handles' operations System.IO exports with the Prelude, each with the meaning its
-- prose gives: getChar reads one character, getLine the rest of a line without its newline, readLn a line read as a
-- value (blanks around it allowed), getContents all the rest; readIO fails in IO with a user error where read would
-- stop the program; print, putChar, putStr and putStrLn write to standard output.
module Main (main) where

import System.IO
import System.IO.Error

main :: IO ()
main = do
  c <- getChar
  l <- getLine
  n <- readLn :: IO Int
  m <- readLn :: IO Int
  print (c, l, n + m)
  rest <- getContents
  print (lines rest)
  x <- readIO "  [1,2]  " :: IO [Int]
  bad <- try (readIO "1 2" :: IO Int)
  print (x, either isUserError (const False) bad)
  putChar 'a' >> putChar '\n'
  putStr "b" >> putStr "c\n" >> putStr ""
  putStrLn "d" >> putStrLn ""
  print (Just "e") >> print 'f'
