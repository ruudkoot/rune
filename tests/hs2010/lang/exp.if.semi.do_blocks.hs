-- rows: exp.if.semi.then exp.if.semi.else
-- Report 2010 3.6 and E1's N13: the optional semicolons are layout's in any block a conditional is in, a `let`'s, a
-- `where`'s and a `case`'s alternatives as a `do`'s, and written ones in explicit braces.
module Main (main) where

f :: Bool -> Int
f b = case b of
  True -> if b
  then 1
  else 2
  False -> 3

g :: Bool -> Int
g b = y
  where
  y = if b
  then 10
  else 20

h :: Bool -> Int
h b = let { z = if b ; then 100 ; else 200 } in z

main :: IO ()
main = print (f True, f False, g False, h True, let w = if False
                                                    then 1000
                                                    else 2000 in w :: Int)
