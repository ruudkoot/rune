-- Report 21.10.2: the same example copying a file to itself fails: the file open for input cannot be opened for output
-- (21.2.3), so the program ends with an uncaught error.
module Main (main) where

import System.IO as IO; import System.IO.Error as IO
import System.Environment as System; import System.Exit as System
import Data.Char as Char (toUpper)

main = do
         writeFile "same.txt" "Hello, World\nsecond line\n"
         reportMain
         readFile "upper-out.txt" >>= putStr

reportMain = do
         [f1,f2] <- getArgs
         h1 <- openFile f1 ReadMode
         h2 <- openFile f2 WriteMode
         copyFile h1 h2
         hClose h1
         hClose h2

copyFile h1 h2 = do
                   eof <- hIsEOF h1
                   if eof then return () else
                      do
                        c <- hGetChar h1
                        hPutChar h2 (toUpper c)
                        copyFile h1 h2
