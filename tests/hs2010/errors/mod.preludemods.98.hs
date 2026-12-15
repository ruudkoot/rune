-- rows: N23
-- Report 2010 5.6.1: PreludeList, PreludeText and PreludeIO are no part of Haskell and cannot be imported separately,
-- as the sources' fix of 2012 reads 5.6.1's "not part of Haskell 98" (reading N23): an import of one is refused,
-- citing 2010's Standard Prelude chapter, 9 (98's is 8).
module Main (main) where

import PreludeIO (getLine)

main :: IO ()
main = getLine >>= putStrLn
