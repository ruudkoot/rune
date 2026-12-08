-- Report 2010 4.5.1: a binding depends on another only through a free identifier that has no type signature and is
-- bound by it. f and g are two groups, though g's `where` uses f, so their contexts need not agree (ruling 55's
-- shape, GHC's tcfail071); and k uses p, a signed variable of a pattern binding that is not simple, so k is a group
-- of its own, typed before the pattern binding that uses it, with p at its signature twice (D16, (i)).
module Main (main) where

f :: Ord d => d -> d
f c = g c

g :: e -> e
g c = c
  where z = f (1 :: Int)

p :: a -> a
(p, q) = (\x -> x, fst k)

k = (p 'c', p True)

main :: IO ()
main = do
  print (f 'x')
  print (k, q)
