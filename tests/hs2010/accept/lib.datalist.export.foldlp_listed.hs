-- rows: lib.datalist.export.foldl1p
-- Report 2010 20: module Data.List exports foldl' and foldl1': an import that lists them compiles, at their types.
module Main (main) where

import Data.List (foldl', foldl1')

strict :: ((Int -> Char -> Int) -> Int -> String -> Int, (Char -> Char -> Char) -> String -> Char)
strict = (foldl', foldl1')

main :: IO ()
main = return ()
