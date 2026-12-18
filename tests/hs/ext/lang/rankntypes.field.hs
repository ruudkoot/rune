-- RankNTypes: constructors' fields of polytypes (PolymorphicComponents'
-- form): construction, by position and by field, a lambda checked against
-- the field's polytype; selection; a pattern binding of a record's
-- polymorphic fields, each variable polymorphic, and an update of one
-- (GHC's tc124); a constructor's pattern on a parameter of a polytype, the
-- parameter instantiated where the pattern is (GHC's tc162). GHC 9.4.7
-- prints the same.
module Main (main) where

data T = T { t1 :: forall a. a -> a, t2 :: forall b c. b -> c -> c }

viaLet :: T -> (Int, Char, Char)
viaLet t = let T { t1 = my_t1, t2 = my_t2 } = t
           in (my_t1 3, my_t1 'c', my_t2 (2 :: Int) 'c')

update :: T -> T
update t = t { t2 = \_ y -> y }

newtype Nat = Nat (forall r. (r -> r) -> r -> r)

toInt :: Nat -> Int
toInt (Nat n) = n (+ 1) 0

toList :: Nat -> String
toList (Nat n) = n ('s' :) "z"

two :: Nat
two = Nat (\s z -> s (s z))

suc :: Nat -> Nat
suc (Nat n) = Nat (\s z -> s (n s z))

data Pair a = Pair a a

-- a constructor's pattern on a polytype
firstOf :: (forall s. Pair s -> Pair s) -> Pair Int -> Int
firstOf f p = case f p of Pair x _ -> x

-- each use of the parameter its own instance
swapped :: (forall s. Maybe [s]) -> (Int, Bool)
swapped m = (case m of { Just xs -> length (xs :: [Int]); Nothing -> 0 },
             case m of { Just ys -> null (ys :: [Bool]); Nothing -> True })

-- a record's pattern on a polytype parameter (tc162's baz)
data Foo a b = Foo { foo :: a -> b }

baz :: String -> (forall a b. Foo a b) -> String
baz s (Foo { foo = _ }) = s ++ "!"

matchBy :: (forall s. Pair s) -> Int
matchBy (Pair _ _) = 2

main :: IO ()
main = do
  let t = T { t1 = id, t2 = \_ y -> y }
  print (viaLet t)
  print (viaLet (update t))
  print (t1 t 'a', t1 t True, t2 t () "x")
  print (toInt two, toList (suc two))
  print (firstOf (\(Pair a b) -> Pair b a) (Pair 1 2))
  print (swapped (Just []))
  print (matchBy (Pair undefined undefined))
  putStrLn (baz "baz" (Foo undefined))
