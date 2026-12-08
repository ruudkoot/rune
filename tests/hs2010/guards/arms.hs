-- A pattern guard's tests in Sestoft's trees at -O2 (D14's C): of a clause's variable, of a field, of a test's
-- variable, several guards each led by one, case alternatives, an as-pattern's variable, a tuple and a list; and the
-- guards that stay in their clause, under a where, in a run of no test, and in a clause the tree does not take apart
module Main where

data T = A Int | B (Maybe Int) | C [Int] deriving Show

-- a test on a field of a clause's pattern, the later clause refuted by it
f1 :: Maybe (Maybe [Int]) -> Int
f1 (Just m) | Just (x:_) <- m = x
f1 (Just (Just [])) = -1
f1 (Just Nothing) = -2
f1 Nothing = -3

-- a test on a test's variable, chained, then a boolean
f2 :: Maybe [Int] -> Int
f2 m | Just xs <- m, (y:_) <- xs, y > 10 = y
     | Just [] <- m = 0
     | otherwise = 1

-- several guards, each led by a test, then a later clause
f3 :: Maybe Int -> Maybe Int -> Int
f3 m n | Just a <- m = a
       | Just b <- n = b * 10
f3 Nothing Nothing = -100
f3 _ _ = -200

-- a boolean guard first, then a test
f4 :: Maybe Int -> Int
f4 x | x == Just 0 = 0
     | Just y <- x = y
f4 Nothing = -1

-- case alternatives with pattern guards
f5 :: T -> Int
f5 t = case t of
  B m | Just k <- m -> k
  A k | k > 0 -> k
  B Nothing -> -5
  C xs | (z:_) <- xs, z < 0 -> z
       | [_, w] <- xs -> w
  C _ -> 99
  A _ -> 98
  B (Just _) -> 97

-- an as-pattern's variable tested
f6 :: Maybe (Either Int Bool) -> Int
f6 m@(Just _) | Just (Left e) <- m = e
f6 (Just (Right b)) = if b then 1 else 0
f6 _ = -6

-- a where: the guards stay in the clause
f7 :: Maybe Int -> Int
f7 m | Just k <- m, k > lim = k
     | Just k <- m = k + lim
  where lim = 5
f7' :: Maybe Int -> Int
f7' (Just _) = 0
f7' Nothing = 1

-- a tuple and a list pattern in a guard
f8 :: (Maybe Int, [Int]) -> Int
f8 p | (Just a, b:_) <- p = a + b
     | (Nothing, [c]) <- p = c
f8 (_, []) = -8
f8 _ = -9

-- local function with an arm of several leaves (its right-hand side lifted)
f9 :: [Maybe [Int]] -> [Int]
f9 = map g
  where
    g m | Just (x:y:_) <- m = x + y
        | Just [z] <- m = z
    g (Just []) = 0
    g Nothing = -1
    g _ = -2

-- a run of guards with no test before a guard with one, in their order
f10 :: Maybe Int -> Int -> String
f10 m x | x > 10 = "big"
        | x > 0 = "positive"
        | Just k <- m = show k
f10 _ _ = "none"

-- a clause the tree does not take apart (a literal): its guards stay in it
f11 :: Int -> Maybe Int -> Int
f11 0 m | Just k <- m = k
f11 n (Just k) = n + k
f11 _ Nothing = -11

main :: IO ()
main = do
  print (map f1 [Just (Just [4,5]), Just (Just []), Just Nothing, Nothing])
  print (map f2 [Just [11], Just [3], Just [], Nothing])
  print [f3 (Just 1) Nothing, f3 Nothing (Just 2), f3 Nothing Nothing, f3 (Just 3) (Just 4)]
  print (map f4 [Just 0, Just 7, Nothing])
  print (map f5 [B (Just 1), B Nothing, A 3, A (-3), C [-1], C [1, 2], C [], C [1,2,3]])
  print (map f6 [Just (Left 6), Just (Right True), Just (Right False), Nothing])
  print (map f7 [Just 9, Just 2], map f7' [Just 1, Nothing])
  print (map f8 [(Just 1, [2]), (Nothing, [3]), (Nothing, []), (Nothing, [1, 2])])
  print (f9 [Just [1,2,3], Just [4], Just [], Nothing])
  print [f10 Nothing 11, f10 Nothing 1, f10 (Just 7) 0, f10 Nothing 0]
  print [f11 0 (Just 5), f11 0 Nothing, f11 2 (Just 3), f11 2 Nothing]
