-- Report 2010 41.5.3: interact f passes all of standard input to f, as a lazy String, and writes its result to standard
-- output: each line is answered as it comes, and what f gives before reading is written first.
module Main (main) where

import Data.Char (toUpper)
import System.IO

main :: IO ()
main = interact (\s -> "start\n" ++ unlines (map (map toUpper) (takeWhile (/= "stop") (lines s))) ++ "end\n")
