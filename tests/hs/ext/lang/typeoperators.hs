-- TypeOperators: a symbol in a type is a constructor's, `:+:` and `+`
-- alike, declared infix, `data a :+: b`, and in parentheses with more
-- parameters, `data (f :.: g) a`; a name in backquotes, a constructor's or
-- a type variable's, written infix; an operator alone in parentheses
-- applied prefix. Each binds as the fixity declarations say, `infixl 9`
-- where none is declared, more tightly than `->`. GHC 9.4.7 prints the
-- same.
module Main (main) where

infixr 5 :+:
data a :+: b = L a | R b
  deriving Show

infixr 6 +
type a + b = Either a b

data a :*: b = P a b
  deriving Show

newtype (f :.: g) a = Comp (f (g a))

unComp :: (f :.: g) a -> f (g a)
unComp (Comp x) = x

type Flip f a b = b `f` a

three :: Int :+: Bool :+: Char
three = R (R 'c')

mixed :: Int :+: Bool + Char
mixed = R (Right 'm')

sums :: Int + Bool + Char
sums = Right (Left True)

pairs :: Int :*: Bool :*: Char
pairs = P (P 1 True) 'p'

either' :: Int `Either` Bool
either' = Left 3

prefix :: (:+:) Int Bool
prefix = L 1

plus :: (+) Char Int
plus = Left 'x'

flipped :: Flip Either Int Bool
flipped = Left False

fn :: Int :+: Bool -> Int + Bool
fn (L n) = Left n
fn (R b) = Right b

main :: IO ()
main = do
  print three
  print mixed
  print sums
  print pairs
  print (either', prefix, plus, flipped)
  print (fn (L 4), fn (R False))
  print (unComp (Comp (Just [1 :: Int])))
