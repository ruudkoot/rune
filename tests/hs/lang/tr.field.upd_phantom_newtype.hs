-- Report 3.15.3 and 4.2.3 (the haskell2010 roadmap's D46): the same of a newtype's field, which the update casts:
-- NT's ref, which its field does not have, kept under setN's signature and changed under relabelN's; an update
-- with no signature, of type NT a -> NT b; and one whose field is selected at once, its ref free.
module Main (main) where

newtype NT ref = NT { ncount :: Int }

setN :: Int -> NT s -> NT s
setN n x = x { ncount = n }

relabelN :: NT s -> NT t
relabelN x = x { ncount = ncount x * 2 }

bumpN x = x { ncount = ncount x + 1 }

peekN :: NT s -> Int
peekN x = ncount (x { ncount = 5 })

main :: IO ()
main = do
  print (ncount (setN 7 (NT 0 :: NT Int)))
  print (ncount (relabelN (NT 21 :: NT Bool) :: NT [Int]))
  print (ncount (bumpN (NT 41 :: NT Char)))
  print (peekN (NT 0 :: NT Bool))
  print (ncount ((NT 0 :: NT Int) { ncount = 9 }))
