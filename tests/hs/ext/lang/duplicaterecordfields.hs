-- DuplicateRecordFields: fields of one name in several types of a module,
-- each a field of its own type: a construction and a pattern take the
-- constructor's (DisambiguateRecordFields, which it implies), an update
-- the one type that has a field of each name it gives, a field of one
-- type alone stays its selector, and derived Show and Read write a field
-- by its name. GHC 9.4.7 prints the same.
module Main (main) where

data Person = Person { name :: String, age :: Int } deriving (Show, Read)

data Pet = Pet { name :: String, owner :: Person } deriving Show

newtype Tag = Tag { name :: String } deriving Show

greet :: Person -> String
greet Person {name = n} = "hello " ++ n

describe :: Pet -> String
describe Pet {name = n, owner = Person {name = o}} = n ++ " of " ++ o

older :: Person -> Person
older p = p {age = age p + 1}

rename :: String -> Pet -> Pet
rename n p = p {name = n, owner = owner p}

main :: IO ()
main = do
  let alice = Person {name = "Alice", age = 30}
      rex = Pet {name = "Rex", owner = alice}
  putStrLn (greet alice)
  putStrLn (describe rex)
  print (older alice, Tag {name = "t"})
  print (rename "Max" rex)
  print (age (read "Person {name = \"Bob\", age = 4}" :: Person))
  print (case Tag "u" of Tag {name = s} -> s)
