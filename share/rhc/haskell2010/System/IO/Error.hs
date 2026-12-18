-- Module System.IO.Error, chapter 42 of the Haskell 2010 Report, which
-- prints no code for it: rhc's library of Haskell 98's IO, the names 2010
-- gives this module, as provenance.tsv says. A modified version of the
-- Report and of 98's code, which does not define Haskell 2010: LICENSE says
-- what was changed. mkIOError, annotateIOError, IOErrorType and its eight
-- values are rhc's, over IOError's details; IOErrorType's Show is base
-- 4.3's texts, where the chapter gives none.

module System.IO.Error (
    IOError, userError, mkIOError, annotateIOError,
    isAlreadyExistsError, isDoesNotExistError, isAlreadyInUseError,
    isFullError, isEOFError, isIllegalOperation, isPermissionError,
    isUserError,
    ioeGetErrorString, ioeGetHandle, ioeGetFileName,
    IOErrorType, alreadyExistsErrorType, doesNotExistErrorType,
    alreadyInUseErrorType, fullErrorType, eofErrorType,
    illegalOperationErrorType, permissionErrorType, userErrorType,
    ioError, catch, try
    ) where

import PreludeRuntime                      -- Handle, IOError's details (rhc's)

isAlreadyExistsError  :: IOError -> Bool
isAlreadyExistsError e =  ioErrorKind e == AlreadyExists
isDoesNotExistError   :: IOError -> Bool
isDoesNotExistError e =  ioErrorKind e == DoesNotExist
isAlreadyInUseError   :: IOError -> Bool
isAlreadyInUseError e =  ioErrorKind e == AlreadyInUse
isFullError           :: IOError -> Bool
isFullError e         =  ioErrorKind e == Full
isEOFError            :: IOError -> Bool
isEOFError e          =  ioErrorKind e == EOF
isIllegalOperation    :: IOError -> Bool
isIllegalOperation e  =  ioErrorKind e == IllegalOperation
isPermissionError     :: IOError -> Bool
isPermissionError e   =  ioErrorKind e == Permission
isUserError           :: IOError -> Bool
isUserError e         =  ioErrorKind e == User

ioeGetErrorString     :: IOError -> String
ioeGetErrorString e   =  ioErrorText e
ioeGetHandle          :: IOError -> Maybe Handle
ioeGetHandle          =  ioErrorHandle
ioeGetFileName        :: IOError -> Maybe FilePath
ioeGetFileName        =  ioErrorFile

try            :: IO a -> IO (Either IOError a)
try f          =  catch (do r <- f
                            return (Right r))
                        (return . Left)

-- IOErrorType: the kinds of IOError the predicates above tell apart
-- (PreludeRuntime's IOErrorKind), abstract; its Show base 4.3's texts
-- (GHC/IO/Exception.hs:251-273), "failed" its OtherError's, of an error
-- of the system's of no other kind
newtype IOErrorType = IOErrorType IOErrorKind

instance Eq IOErrorType where
    IOErrorType k == IOErrorType k' = k == k'

instance Show IOErrorType where
    showsPrec _ (IOErrorType k) = showString (case k of
                    AlreadyExists    -> "already exists"
                    DoesNotExist     -> "does not exist"
                    AlreadyInUse     -> "resource busy"
                    Full             -> "resource exhausted"
                    EOF              -> "end of file"
                    IllegalOperation -> "illegal operation"
                    Permission       -> "permission denied"
                    User             -> "user error"
                    Other            -> "failed")

alreadyExistsErrorType, doesNotExistErrorType, alreadyInUseErrorType,
  fullErrorType, eofErrorType, illegalOperationErrorType,
  permissionErrorType, userErrorType :: IOErrorType
alreadyExistsErrorType    =  IOErrorType AlreadyExists
doesNotExistErrorType     =  IOErrorType DoesNotExist
alreadyInUseErrorType     =  IOErrorType AlreadyInUse
fullErrorType             =  IOErrorType Full
eofErrorType              =  IOErrorType EOF
illegalOperationErrorType =  IOErrorType IllegalOperation
permissionErrorType       =  IOErrorType Permission
userErrorType             =  IOErrorType User

-- An IOError's text is its location and its kind's text, as rhc's own are
-- ("hGetLine: end of file"); a user's is the location alone, which Show
-- gives as userError's ("user error (TEXT)"), and which
-- ioeGetErrorString gives, as of userError's
mkIOError                 :: IOErrorType -> String -> Maybe Handle -> Maybe FilePath -> IOError
mkIOError t@(IOErrorType k) location h f =
    primMakeIOError k (case k of
                         User -> location
                         _    -> location ++ ": " ++ show t) h f

-- annotateIOError: the location before the text, an IOError's one text
-- holding its location (a reading: base 4.3 replaces the location under
-- GHC and Hugs, and appends it under nhc98); the handle and the file the
-- error's own where none is given
annotateIOError           :: IOError -> String -> Maybe Handle -> Maybe FilePath -> IOError
annotateIOError e location h f =
    primMakeIOError (ioErrorKind e) (location ++ ": " ++ ioErrorText e)
                    (h `orElse` ioErrorHandle e) (f `orElse` ioErrorFile e)
  where Nothing `orElse` y = y
        x       `orElse` _ = x
