-- Report 17.9: a bottom probe of elemIndex, the Report's own definition its reference: elemIndex 1 (1 : ul) is not;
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
  print (elemIndex 1 (1 : ul))
