MODULE PicDump;
(* What PicLexDumpTest and PicLexFixTest share: each picture's tokens
   printed as tools/piclexdump, the C oracle for PicLex, prints them,
   one line "tok N" for each, with the value the lexer set for the
   tokens that carry one (a number as %g and its 64 bits in hex), and
   the rest as pic writes it (the lines outside the pictures, .lf
   lines, the messages).

   A test adds its documents (Add), then calls Main, which runs each
   as a child, reading it as "pic [-S] document" does, from build/test,
   so the names in .lf lines and "copy" are the same as the oracle's.
   The child names itself "pic", as the oracle is run, and its "pid" is
   4242, the oracle's getpid. The parent prints "== document [-S]"
   (or "-dN") before each child's output and "status N" after it.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, RoffOut, RoffDiag, RoffArgs, RoffStrings, RoffInput,
  RoffReals, UnixErrors, UnixProcesses, PicInput, PicLex, PicObj, PicMain,
  T := PicTables;

CONST
  Max = 40;  (* documents in a test *)

TYPE
  Name = ARRAY 24 OF CHAR;

VAR
  file: ARRAY Max + 1 OF Name;
  sflag: ARRAY Max + 1 OF BOOLEAN;
  dbg: ARRAY Max + 1 OF INTEGER;
  n: INTEGER;
  docs: Name;

(* Adds document f, read with -S if s *)
PROCEDURE Add*(f: ARRAY OF CHAR; s: BOOLEAN);
BEGIN
  INC(n); ASSERT(n <= Max); COPY(f, file[n]); sflag[n] := s; dbg[n] := 0
END Add;

(* Adds document f, read with -dd (d from 1 to 9) *)
PROCEDURE AddDebug*(f: ARRAY OF CHAR; d: INTEGER);
BEGIN
  Add(f, FALSE); ASSERT((d > 0) & (d < 10)); dbg[n] := d
END AddDebug;

(* s quoted, as piclexdump's pstring writes it *)
PROCEDURE Quoted(s: RoffStrings.String);
VAR i: LONGINT;
BEGIN
  RoffOut.Char('"');
  i := 0;
  WHILE s[i] # 0X DO
    IF s[i] = 0AX THEN RoffOut.String("\n")
    ELSIF s[i] = 09X THEN RoffOut.String("\t")
    ELSIF (s[i] = "\") OR (s[i] = '"') THEN
      RoffOut.Char("\"); RoffOut.Char(s[i])
    ELSE RoffOut.Char(s[i])
    END;
    INC(i)
  END;
  RoffOut.Char('"')
END Quoted;

(* x's 64 bits, as 16 hex digits *)
PROCEDURE Bits(x: LONGREAL);
VAR b: HUGEINT; k, d: INTEGER;
BEGIN
  b := SYSTEM.VAL(HUGEINT, x);
  FOR k := 15 TO 0 BY -1 DO
    d := SHORT(ASH(b, -4 * k) MOD 16);
    IF d < 10 THEN RoffOut.Char(CHR(ORD("0") + d))
    ELSE RoffOut.Char(CHR(ORD("a") + d - 10))
    END
  END
END Bits;

(* yyparse's stand-in: the picture's tokens, to its end or an error's *)
PROCEDURE Dump;
VAR t: INTEGER; g: ARRAY 64 OF CHAR;
BEGIN
  REPEAT
    t := PicLex.Lex();
    RoffOut.String("tok "); RoffOut.Int(t);
    CASE t OF
    | T.TROFF, T.TEXT, T.VARNAME, T.PLACENAME, T.DOSTR, T.THENSTR,
      T.ELSESTR:
      RoffOut.Char(" "); Quoted(PicLex.lval.p)
    | T.NUMBER:
      RoffReals.G(PicLex.lval.f, g);
      RoffOut.Char(" "); RoffOut.String(g); RoffOut.Char(" ");
      Bits(PicLex.lval.f)
    | T.DEFNAME:
      RoffOut.Char(" "); Quoted(PicLex.lval.st.name)
    | T.CORNER, T.ATTR, T.DIR, T.TEXTATTR, T.HEAD, T.NTH:
      RoffOut.Char(" "); RoffOut.Int(PicLex.lval.i)
    ELSE
      (* a byte above 127 is a negative token too, maybe before any
         .PE was read *)
      IF (t < 0) & (PicLex.peString # NIL) THEN
        RoffOut.Char(" "); Quoted(PicLex.peString)
      END
    END;
    RoffOut.Ln
  UNTIL t <= 0
END Dump;

(* A child: "pic [-S] document" over scenario k's document *)
PROCEDURE Child(k: INTEGER);
VAR path: RoffStrings.String; r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  path := RoffStrings.Concat(docs, file[k]);
  PicInput.sflag := sflag[k];
  PicInput.dbg := dbg[k];
  IF dbg[k] > 0 THEN
    (* main's -d *)
    RoffDiag.Start; RoffDiag.String(PicMain.version); RoffDiag.Ln;
    RoffDiag.End
  END;
  PicObj.SetDefaults; (* main's, which -d's size trace reads *)
  PicInput.Start(4242);
  IF ~RoffInput.Open(path^, r, err) THEN
    RoffDiag.Begin; RoffDiag.String("can't open "); RoffDiag.String(path^);
    RoffDiag.End; RoffDiag.Exit(1)
  END;
  PicInput.SetInput(r, path);
  PicMain.parse := Dump;
  PicMain.GetData;
  RoffInput.Close(r);
  RoffDiag.Exit(PicMain.anyerr)
END Child;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  self := RoffArgs.Get(0);
  FOR k := 1 TO n DO
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    UnixProcesses.SetInput(cmd, UnixProcesses.null);
    RoffOut.String("== "); RoffOut.String(file[k]);
    IF sflag[k] THEN RoffOut.String(" -S") END;
    IF dbg[k] > 0 THEN RoffOut.String(" -d"); RoffOut.Int(dbg[k]) END;
    RoffOut.Ln; RoffOut.Flush;
    IF UnixProcesses.Start(cmd, p, err) THEN
      IF UnixProcesses.Wait(p, err) THEN
        IF p.exited THEN RoffOut.String("status ")
        ELSE RoffOut.String("signal ")
        END;
        RoffOut.Int(p.status)
      ELSE RoffOut.String(err.text)
      END
    ELSE RoffOut.String(err.text)
    END;
    RoffOut.Ln
  END;
  RoffOut.Flush
END Parent;

(* Runs the documents added, in d (from build/test), as children in
   turn, or, in a child, the one its argument names *)
PROCEDURE Main*(d: ARRAY OF CHAR);
VAR arg: RoffStrings.String;
BEGIN
  COPY(d, docs);
  RoffDiag.SetName("pic");
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END Main;

BEGIN
  n := 0
END PicDump.
