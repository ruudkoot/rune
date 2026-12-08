-- rows: fix.resolve.patterns
-- Report 2010 10.6: an infix expression or pattern is parsed flat and resolved by its operators' fixities, as
-- 10.6's resolve does: the higher precedence binds tighter, one associativity groups a chain, prefix negation is
-- left associative at 6, legal after an operator below 6, and a constructor operator's fixity groups a pattern.
module Main (main) where

infixl 6 <+>
infixr 7 <.>
infix 4 =~
infixr 5 :>
infixl 5 :<

data R = E | Int :> R deriving Show
data L = N | L :< Int deriving Show

(<+>), (<.>) :: Int -> Int -> Int
a <+> b = a * 10 + b
a <.> b = a * 100 + b

(=~) :: Int -> Int -> Bool
a =~ b = a `mod` 7 == b `mod` 7

-- patterns: :> nests to the right, :< to the left, each by its fixity
right :: R -> [Int]
right (a :> b :> rest) = [a, b] ++ right rest
right (a :> E) = [a]
right E = []

left :: L -> [Int]
left (rest :< a :< b) = left rest ++ [a, b]
left (N :< a) = [a]
left N = []

main :: IO ()
main = do
  -- 1 <+> 2 <+> 3 is (1 <+> 2) <+> 3; 1 <+> 2 <.> 3 is 1 <+> (2 <.> 3); 1 <.> 2 <.> 3 is 1 <.> (2 <.> 3)
  print (1 <+> 2 <+> 3, 1 <+> 2 <.> 3, 1 <.> 2 <.> 3)
  -- =~ at 4 below <+> at 6: (1 <+> 1) =~ 4
  print (1 <+> 1 =~ 4)
  -- negation: - 2 ^ 2 is -(2 ^ 2); - 2 <+> 3 is (-2) <+> 3; after == (4) and after =~ (4) it is legal
  print (- 2 ^ 2 :: Int, - 2 <+> 3, 1 == - 1, 6 =~ - 1)
  print (right (1 :> 2 :> 3 :> E), left (N :< 1 :< 2 :< 3))
  print (1 :> 2 :> E, N :< 1 :< 2)
