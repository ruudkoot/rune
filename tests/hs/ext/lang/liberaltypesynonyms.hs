-- LiberalTypeSynonyms: a synonym's application is checked after the
-- synonyms of its type are expanded, so a synonym given fewer arguments
-- than its parameters may be the argument of another that applies it to
-- all: `Apply Id Int` is `Int`, and `Generic Id []` is `Int -> [Int]`.
-- GHC 9.4.7 prints the same.
module Main (main) where

type Id a = a
type Const a b = a
type Apply f a = f a
type Generic i o = i Int -> o Int
type Twice f a = f (f a)

one :: Apply Id Int
one = 1

single :: Generic Id []
single x = [x, x]

constant :: Apply (Const Bool) Char
constant = True

nested :: Twice Maybe (Apply Id Char)
nested = Just (Just 'n')

listed :: [Apply Id Int]
listed = [one, 2]

main :: IO ()
main = do
  print (one, single 3, constant)
  print (nested, listed)
