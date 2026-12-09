-- Report 2010 3: free variables and constructors of the translations always refer to the Prelude's entities, whatever
-- is in scope: a literal pattern uses the Prelude's ==, not the module's, which aborts. Haskell 2010's copy of
-- tests/hs/lang/exp.free.eq, without its n+k pattern and the >= and - it uses (98's exp.free.ge and exp.free.minus,
-- which 2010 removes with n+k).
module Main (main) where

import Prelude hiding ((==))

(==) :: Int -> Int -> Bool
_ == _ = error "own =="

f :: Int -> String
f 0 = "zero"
f _ = "other"

main :: IO ()
main = print (f 0, f 1)
