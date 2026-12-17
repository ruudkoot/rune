-- Report 17.9: a bottom probe of insert, the Report's own definition its reference: take 2 (insert 1 (2 : ul)) is not;
-- a marker, then the term, element by element.
module Main (main) where

import Data.List as List

u :: Int
u = undefined

ul :: [Int]
ul = undefined

main :: IO ()
main = do
  putStrLn "probe"
  mapM_ print (take 5 (take 2 (insert 1 (2 : ul))))
