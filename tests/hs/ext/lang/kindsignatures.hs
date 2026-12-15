-- KindSignatures: a type variable that the head of a `data`, `newtype`,
-- `type` or `class` declaration binds may be given its kind, `(a :: k)`, a
-- kind of `*` (StarIsType's, on in both editions) and `->`, to the right,
-- in parentheses as liked. The kind written is the kind inferred (4.6), so
-- a parameter that nothing uses may have a kind other than `*`: HT's, whose
-- record update GHC once refused (GHC's testsuite, typecheck/tc190).
-- GHC 9.4.7 prints the same.
module Main (main) where

data Pair (a :: *) b = Pair a b
  deriving (Eq, Show)

data Box (f :: * -> *) (a :: *) = Box (f a)

newtype Wrap (a :: *) = Wrap a
  deriving Show

type App (f :: (* -> *)) a = f a

data HT (ref :: * -> *) = HT { kcount :: Int }

setCount :: Int -> HT s -> HT s
setCount n ht = ht { kcount = n }

newtype IntIn (f :: * -> *) = IntIn (f Int)

data Ap (g :: (* -> *) -> *) = Ap (g Maybe)

class Container (f :: * -> *) where
  empty :: f a
  insert :: a -> f a -> f a
  toList :: f a -> [a]

newtype Stack a = Stack [a]

instance Container Stack where
  empty = Stack []
  insert x (Stack xs) = Stack (x : xs)
  toList (Stack xs) = xs

unBox :: Box f a -> f a
unBox (Box x) = x

main :: IO ()
main = do
  print (Pair 'x' True, Pair 1 2 == Pair 1 (2 :: Int))
  print (unBox (Box (Just (3 :: Int))), unBox (Box "ab"))
  print (Wrap [Wrap 'w'])
  print (Just 5 :: App Maybe Int)
  print (kcount (setCount 7 (HT 0 :: HT Maybe)))
  print (toList (insert 1 (insert (2 :: Int) empty) :: Stack Int))
  case Ap (IntIn (Just 4)) of Ap (IntIn m) -> print m
