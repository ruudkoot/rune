{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances #-}
-- E12's Collection, `c -> e`: `empty`'s type names `c` alone, which the
-- dependency makes unambiguous (Jones 2000, 6.3), and improvement finds
-- each use's element type (6.2): from an instance, from the signature's
-- context, and between two uses (`pair`, unsigned)
module Main (main) where

class Collection c e | c -> e where
  empty :: c
  insert :: e -> c -> c
  toL :: c -> [e]

instance Collection [a] a where
  empty = []
  insert = (:)
  toL = id

newtype IntBag = IntBag [Int]

instance Collection IntBag Int where
  empty = IntBag []
  insert x (IntBag xs) = IntBag (x : xs)
  toL (IntBag xs) = xs

fromList :: Collection c e => [e] -> c
fromList = foldr insert empty

pair x y = insert x (insert y empty)

main :: IO ()
main = do
  print (toL (fromList [1, 2, 3] :: IntBag))
  print (toL (pair 'a' 'b' :: [Char]))
  print (sum (toL (insert 5 (empty :: IntBag))))
