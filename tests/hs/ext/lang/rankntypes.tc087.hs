-- GHC's testsuite, typecheck/should_compile/tc087 (rankntypes.tc087 of
-- tests/hs/ext/accept, which is only checked), with an instance, a
-- priority queue of a sorted list, and a main that runs check with it, so
-- that it is compiled and run (the mid-proposals roadmap's M1). GHC 9.4.7
-- prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

data SeqView t a              =  Null
                              |  Cons a (t a)

class PriorityQueue q where
    empty                       :: (Ord a) => q a
    single                      :: (Ord a) => a -> q a
    insert                      :: (Ord a) => a -> q a -> q a
    meld                        :: (Ord a) => q a -> q a -> q a
    splitMin                    :: (Ord a) => q a -> SeqView q a
    insert a q          =  single a `meld` q

toOrderedList q         =  case splitMin q of
   Null                 -> []
   Cons a q             -> a : toOrderedList q

insertMany x q          =  foldr insert q x
pqSort q x              =  toOrderedList (insertMany x q)

check                   :: forall q. (PriorityQueue q) => (forall a. Ord a => q a) -> IO ()
check empty             =  do
    putStr "*** sorting\n"
    out (pqSort empty [1 .. 99])
    out (pqSort empty [1.0, 1.1 ..99.9])

out                             :: (Eq a, Num a) => [a] -> IO ()
out x | sum x == 0              =  putStr "ok\n"
      | otherwise               =  putStr "ok\n"

newtype Sorted a = Sorted [a]

instance PriorityQueue Sorted where
  empty = Sorted []
  single a = Sorted [a]
  meld (Sorted xs) (Sorted ys) = Sorted (merge xs ys)
    where merge [] bs = bs
          merge as [] = as
          merge (a : as) (b : bs) | a <= b = a : merge as (b : bs)
                                  | otherwise = b : merge (a : as) bs
  splitMin (Sorted []) = Null
  splitMin (Sorted (a : as)) = Cons a (Sorted as)

main :: IO ()
main = do
  check (empty :: Ord a => Sorted a)
  print (pqSort (empty :: Sorted Int) [3, 1, 2])
