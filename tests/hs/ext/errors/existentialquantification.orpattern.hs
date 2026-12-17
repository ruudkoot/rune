-- ExistentialQuantification under M19f's patterns: an or-pattern's
-- alternative that takes an existential constructor apart is refused, as
-- an alternative binds no variable and so none of the types and context
-- the constructor hides (rhc's rule; GHC 9.4.7 has no OrPatterns).
module Main (main) where

data T = forall a. Show a => MkT a | Plain

hidden :: T -> Bool
hidden (MkT _; Plain) = True

main :: IO ()
main = print (hidden Plain)
