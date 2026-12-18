-- rows: syn10.lpat.2 syn10.lpat.3 syn10.pat.1 syn10.decl.2 syn10.funlhs.2 syn.r.decl.pat0.h2010 syn10.topdecl.2 syn10.pat.2 pat.grammar.flat
-- Report 2010 10.5: pat -> lpat qconop pat | lpat; lpat -> apat | - (integer | float) | gcon apat1 ... apatk, with no
-- n+k pattern and no family indexed by precedence, a chain of constructor operators resolved by fixity (10.6);
-- decl -> (funlhs | pat) rhs, so `x + 1 = ...` defines (+), and funlhs -> pat varop pat; and topdecl's data with and
-- without a context, constructors and deriving.
module Main (main) where

infixr 5 :>
infixl 5 :<
data R = E | Int :> R
data L = N | L :< Int
data T = C Int Int | D

data Void
data Eq a => Set a = Set [a]
data Eq a => Bag a
data Box a deriving ()
data Colour = Red | Green deriving (Eq, Show)

-- lpat -> apat, gcon apat1 ... apatk, - integer and - float; pat -> lpat qconop pat
sumR :: R -> Int
sumR (a :> b :> rest) = a + b + sumR rest
sumR (a :> E) = a
sumR E = 0

firstL :: L -> Int
firstL (N :< a :< _) = a
firstL _ = 0

classify :: T -> String
classify (C (-1) _) = "minus one"
classify (C 0 n) = "zero then " ++ show n
classify D = "d"
classify _ = "other"

sign :: Double -> String
sign x = case x of
  -1.5 -> "minus one and a half"
  -2 -> "minus two"
  _ -> "else"

-- decl -> pat rhs, the pattern unparenthesised; funlhs -> pat varop pat
h :> t = 1 :> 2 :> E
(p, q) = (h + 1, sumR t)

(Set xs) `union` (Set ys) = Set (xs ++ ys)

size :: Eq a => Set a -> Int
size (Set xs) = length xs

main :: IO ()
main = do
  -- `a + b = ...` in a let defines (+) there: no n+k pattern binds a
  print (let { a + b = a * b } in 3 + 4 :: Int)
  print (sumR (1 :> 2 :> 3 :> E), firstL (N :< 7 :< 8), map classify [C (-1) 0, C 0 5, D, C 2 2])
  print (sign (-1.5), sign (-2), sign 0, p, q)
  print (size (Set "ab" `union` Set "c" :: Set Char), Red == Green, Green)
