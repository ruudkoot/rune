-- MultilineStrings: GHC's testsuite, parser/should_run/MultilineStrings
-- (GHC 9.12's; 9.4.7 has no MultilineStrings, so this is judged from GHC
-- 9.14.1's source and its own .stdout), less its example 11, which uses
-- printf, which neither library has: a string over lines between `"""`,
-- its leading tabs spaces to the next multiple of 8, the indentation its
-- lines after the first share taken away, blank lines emptied, its first
-- and last newline dropped, a gap `\&`, its escapes read last, and a
-- quote or two bare inside.
module Main (main) where

main :: IO ()
main = do
  putStrLn "-- 1"
  prints example_1
  putStrLn "\n-- 2"
  prints example_2a
  prints example_2b
  prints example_2c
  prints example_2d
  putStrLn "\n-- 3"
  prints example_3
  putStrLn "\n-- 4"
  prints example_4
  putStrLn "\n-- 5"
  prints example_5
  putStrLn "\n-- 6"
  prints example_6a
  prints example_6b
  putStrLn "\n-- 7"
  prints example_7a
  prints example_7b_1
  prints example_7b_2
  putStrLn "\n-- 8"
  prints example_8
  putStrLn "\n-- 9"
  prints example_9
  putStrLn "\n-- 10"
  prints example_10a
  prints example_10b

  putStrLn "\n-- extra"
  prints """"""
  prints
    """
    """
  prints
    """
    a"""
  prints
    """a
    """
  prints
    """
    \n
    """
  prints
    """
    \\n
    """
  prints
    """
    a
        
      b
        """
  where
    prints :: String -> IO ()
    prints = print

example_1 =
      """
      abc

      def
  
    ghi
        \njkl
   """

example_2a =
  """Line 1
     Line 2
  Line 3
  """

example_2b =
  """\
 \Line 1
     Line 2
  Line 3
  """

example_2c = """hello world"""

example_2d =
  """    hello
  world
  """

example_3 =
    """
      a b\
  \ c d e
      f g
    """

example_4 =
	"""
	        a
	 	b
	    	c
	"""

example_5 =
  """

  a
  b
  c
  """

example_6a =
  """
  a
  b
  c"""

example_6b =
  """
  a
  b
  c\
  \"""

example_7a =
  """
    a
    b
    c
  """

example_7b_1 =
  """
  \&  a
    b
    c
  """

example_7b_2 =
  """
  \&  a
  \&  b
  \&  c
  """

example_8 =
  """
  This is a literal multiline string:
  \"\"\"
  Hello
    world!
  \"""
  """

example_9 =
  """
   name\tage
   Alice\t20
   Bob\t30
  \t40
  """

example_10a =
  """
  \\v -> case v of
    Aeson.Null -> pure PrintStyleInherit
    Aeson.String "" -> pure PrintStyleInherit
    _ -> PrintStyleOverride <$> Aeson.parseJSON v
  """

example_10b =
  """
  \\s -> case s of
    "" -> pure PrintStyleInherit
    _ -> PrintStyleOverride <$> parsePrinterOptType s
  """
