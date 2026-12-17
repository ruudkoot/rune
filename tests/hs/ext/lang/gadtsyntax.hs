-- GADTSyntax: `data` and `newtype` whose constructors are given by their
-- signatures, each one of the Report's: its result the declared type of
-- distinct type variables, named as the signature likes; its fields strict
-- with `!`, or a record's in braces; several constructors of one signature;
-- and a constructor operator of two fields infix where its fixity is
-- declared, as derived Show shows it, prefix where it is not.
-- GHC 9.4.7 prints the same.
module Main (main) where

data Shape a where
  Circle :: a -> Shape a
  Rect, Skew :: a -> a -> Shape a
  deriving (Eq, Show)

data Pair a b where
  Pair :: { first :: a, second :: !b } -> Pair a b
  deriving Show

data Tree b where
  { Leaf :: Tree b
  ; Node :: Tree c -> c -> Tree c -> Tree c }

infixr 5 :&
data L a where
  Nil :: L a
  (:&) :: a -> L a -> L a
  deriving Show

data P a where
  (:%) :: a -> a -> P a
  deriving Show

newtype Wrap a where
  Wrap :: { unwrap :: a } -> Wrap a

size :: Tree a -> Int
size Leaf = 0
size (Node l _ r) = size l + 1 + size r

main :: IO ()
main = do
  print [Circle 1, Rect 2 3, Skew 4 5 :: Shape Int]
  print (Circle 'x' == Circle 'x', Rect 1 2 == Skew 1 (2 :: Int))
  print (Pair {first = "one", second = 2 :: Int}, second (Pair 'a' True))
  print (size (Node (Node Leaf 'a' Leaf) 'b' Leaf))
  print (1 :& 2 :& Nil :: L Int)
  print ((:%) 1 (2 :: Int))
  print (unwrap (Wrap [1, 2, 3 :: Int]))
