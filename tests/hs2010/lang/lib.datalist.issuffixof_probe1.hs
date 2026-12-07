-- Report 17.9: a bottom probe of isSuffixOf, the Report's own definition its reference: isSuffixOf [] ul is not;
-- a marker, then the term.
module Main (main) where

import Data.List as List

u :: Int
u = undefined

ul :: [Int]
ul = undefined

main :: IO ()
main = do
  putStrLn "probe"
  print (isSuffixOf [] ul)
