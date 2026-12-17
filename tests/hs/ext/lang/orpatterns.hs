-- OrPatterns (GHC 9.12's or_patterns.rst; GHC 9.4.7 has it not, so this
-- program is judged from that guide): `(p1; ...; pn)` matches where the
-- first of its alternatives that matches does, none binding a variable, in
-- a function's arguments, a lambda's, a case's alternatives, nested in a
-- constructor's and with its alternatives on lines of their own; an
-- alternative that matches anything forces nothing, and a guard that fails
-- after an alternative matched tries no other (no backtracking).
module Main (main) where

data Sweet = Cupcake | Liquorice | Cookie | Raisins

-- the guide's
tasty :: Sweet -> Bool
tasty (Cupcake; Cookie) = True
tasty (Liquorice; Raisins) = False

-- nested, and of literals
small :: Maybe Int -> String
small (Just (0; 1; 2)) = "small"
small (Nothing; Just 3) = "three or none"
small _ = "big"

-- an alternative that matches anything, the value not forced
anything :: Maybe Int -> Int
anything (_; Just 0) = 1

-- no backtracking: the guard fails after the first alternative matched,
-- and the match goes on with the next clause, not the next alternative
guarded :: Bool -> String
guarded (_; True) | False = "inaccessible"
guarded _ = "no backtracking"

-- in a list's and a tuple's patterns, with the alternatives on lines of
-- their own, and in a lambda's and a case's
both :: ([Int], Either Char Char) -> Bool
both ([(1; 2), _], (Left 'a'
                   ; Right 'b')) = True
both _ = False

main :: IO ()
main = do
  print (map tasty [Cupcake, Liquorice, Cookie, Raisins])
  print (map small [Just 1, Nothing, Just 3, Just 9])
  print (anything undefined)
  putStrLn (guarded True)
  print [both ([2, 0], Right 'b'), both ([1, 0], Left 'a'), both ([3, 0], Left 'a'), both ([1], Left 'a')]
  print (map (\(Left _; Right True) -> 'y') [Left (), Right True])
  print (case [3 :: Int] of { ([]; [_, _]) -> 0; (_ : _) -> 1 })
