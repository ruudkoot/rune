-- RecordWildCards over records of other modules: `..` stands for the
-- fields in scope by any name, qualified or not. Of R it binds `a` and `c`
-- and not `b`, which the import leaves out, so that `b` is Main's; of S,
-- in scope qualified alone, `p` and `q`. A construction's `..` gives the
-- fields in scope whose names a local binds. GHC 9.4.7 prints the same.
module Main (main) where

import Rec (R (R, a, c))
import qualified Pair as Q

b :: Int
b = 100

sumABC :: R -> Int
sumABC R {..} = a + b + c

make :: Int -> Int -> R
make a c = R {..}

sumS :: Q.S -> Int
sumS Q.S {..} = p * q

makeS :: Int -> Q.S
makeS p = let q = p + 1 in Q.S {..}

main :: IO ()
main = do
  let r = R 1 2 3
  print (sumABC r, case make 4 5 of R {a = x, c = z} -> x + z, sumS (makeS 3), makeS 7)
