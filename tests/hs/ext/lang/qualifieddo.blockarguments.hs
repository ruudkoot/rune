-- QualifiedDo with BlockArguments: `M.do` is an argument without
-- parentheses as `do` is. GHC 9.4.7 prints the same.
module Main (main) where

import qualified Prelude as P
import Prelude

main :: IO ()
main = do
  mapM_ print P.do
    x <- [1, 2 :: Int]
    [x, 10 * x]
  when' True P.do
    putStrLn "a block of IO's, by the Prelude's qualifier"

when' :: Bool -> IO () -> IO ()
when' b act = if b then act else return ()
