-- a type of IsString's, its instance in another module than its use
module Greeting (Greeting, greeting) where
import Data.String (IsString (..))
newtype Greeting = Greeting String
instance IsString Greeting where
  fromString s = Greeting ("hello, " ++ s)
greeting :: Greeting -> String
greeting (Greeting s) = s
