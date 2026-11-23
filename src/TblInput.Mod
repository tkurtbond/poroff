MODULE TblInput;
(* TblInput: tbl's input: the files named on the command line, read one
   after another as one stream, a line or a byte at a time, with the
   bytes put back; the options among the files; and tbl's messages.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: t1.c (setinp,
   swapin), te.c (error, gets1, un1getc, get1char), t0.c (the variables
   these use), under its licence, the Regents of the University of
   California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "t1.c	1.9	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - Options and files may be mixed: each time a file runs out, the
     options before the next file are read. -T takes its value glued
     on or as the next argument (an error, status 1, if there is none
     or it begins with "-"): "X" is the line printer, "lp" and "locale"
     terminals; any other value is ignored. -g asks for graphics. -ms,
     -mm and -me name tmac's s, m and e as the next file. Anything else
     beginning with "-", "-" alone too, is an error, status 1.
   - With no file, standard input is read, called "Input" in messages.
     Each file opened writes ".ds f. <name>" and ".lf 1 <name>".
   - The line number starts at 1 and gets1 adds 1 before each line, so
     messages give the line after the one meant (or the line number of
     a file's first line as 2); tbl's own .lf lines subtract 1 again.
   - Inside a table (linstart not 0), a line ending in an odd number
     of backslashes, the first byte not counted, is joined to the next.
   - A line not ended when its file ends goes on into the next file;
     at the end of the last it is dropped. A read error is reported
     with the system's message, and ends the file.
   - Bytes put back are read again before the file.

   Where the C's behaviour is undefined, poroff does something plain
   (decision 9, docs/user/differences.md):
   - A file that can't be opened: heirloom's tbl reports it, then reads
     from no file and dies. poroff's reports it ("<file>: line 1: Can't
     open file", "tbl quits") and exits with status 1.
   - More than 500 bytes put back: heirloom's reports "too much backup"
     and writes past its buffer. poroff's reports it too, and keeps
     them all.
   - -Tlocale: heirloom's asks the locale whether it is UTF-8; poroff
     is UTF-8 only (decision 3), so it always is.

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - At the end of the input, gets1 leaves an unended line without its
     NUL, so what an earlier, longer line left in the buffer is read
     after it. Here the line always ends with 0X.
   - Bytes put back are kept as signed chars, so a byte 0FFX put back
     reads as the end of the input. Here a byte is a byte.
   - A file that can't be opened: after "Can't open file" the C reads
     from the null stream and crashes, losing what it had written.
     Here tbl exits with status 1 after the message. *)

IMPORT UnixErrors, RoffInput, RoffOut, RoffDiag, RoffArgs, RoffData,
  S := RoffStrings;

CONST
  Eof* = -1;
  BackMax = 500;  (* the C's backup[], after which it complains *)
  StdinName = "Input";

TYPE
  Buffer* = POINTER TO ARRAY OF CHAR;

VAR
  iline*: INTEGER;  (* the line number, as described above *)
  ifile-: S.String;  (* the file being read, as named *)
  linstart*: INTEGER;  (* the line a table began on, or 0 outside one *)
  pr1403-, utf8-, tlp-, graphicsOpt-: BOOLEAN;  (* -TX, -Tlocale, -Tlp, -g *)
  nflm-: BOOLEAN;  (* no fractional line motions: pr1403, utf8 or tlp *)

  tabin: RoffInput.Reader;
  argi: INTEGER;  (* the next argument *)
  backup: Buffer;  (* bytes put back, the last on top *)
  nback: LONGINT;

(* error: "\n<file>: line <n>: <s>\n" and "tbl quits\n". The callers
   return, and tbl goes on with the next line after the table. *)
PROCEDURE Error*(s-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start;
  RoffDiag.Ln; RoffDiag.String(ifile^); RoffDiag.String(": line ");
  RoffDiag.Int(iline); RoffDiag.String(": "); RoffDiag.String(s);
  RoffDiag.Ln;
  RoffDiag.String(RoffDiag.name^); RoffDiag.String(" quits"); RoffDiag.Ln;
  RoffDiag.End
END Error;

PROCEDURE Usage(arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String("Invalid option ("); RoffDiag.String(arg);
  RoffDiag.String(")."); RoffDiag.Ln;
  RoffDiag.String("Usage: "); RoffDiag.String(RoffDiag.name^);
  RoffDiag.String(" [ -me ] [ -mm ] [ -ms ] [ filename ... ]"); RoffDiag.Ln;
  RoffDiag.End;
  RoffDiag.Exit(1)
END Usage;

(* swapin: reads the options up to the next file, and opens it; FALSE
   if there is none *)
PROCEDURE Swapin*(): BOOLEAN;
  VAR a, v, name: S.String; err: UnixErrors.Error;
BEGIN
  name := NIL;
  WHILE (name = NIL) & (argi < RoffArgs.count) DO
    a := RoffArgs.Get(argi);
    IF a[0] # "-" THEN
      name := a
    ELSIF S.Equal(a^, "-me") THEN
      name := S.Concat(RoffData.macDir^, "/e")
    ELSIF S.Equal(a^, "-ms") THEN
      name := S.Concat(RoffData.macDir^, "/s")
    ELSIF S.Equal(a^, "-mm") THEN
      name := S.Concat(RoffData.macDir^, "/m")
    ELSE
      IF a[1] = "T" THEN
        v := S.Sub(a^, 2, S.Length(a^) - 2);
        IF v[0] = 0X THEN
          INC(argi);
          IF argi < RoffArgs.count THEN v := RoffArgs.Get(argi) END;
          IF (argi >= RoffArgs.count) OR (v[0] = "-") THEN
            RoffDiag.Begin;
            RoffDiag.String("Argument expected after option -T");
            RoffDiag.Ln; RoffDiag.End;
            RoffDiag.Exit(1)
          END
        END;
        IF S.Equal(v^, "X") THEN
          pr1403 := TRUE
        ELSIF S.Equal(v^, "lp") THEN
          tlp := TRUE; utf8 := FALSE; graphicsOpt := FALSE
        ELSIF S.Equal(v^, "locale") THEN
          graphicsOpt := FALSE; utf8 := TRUE; tlp := FALSE
        END
      ELSIF S.Equal(a^, "-g") THEN
        graphicsOpt := TRUE; utf8 := FALSE; tlp := FALSE
      ELSE
        Usage(a^)
      END;
      INC(argi)
    END
  END;
  IF name = NIL THEN RETURN FALSE END;
  INC(argi);
  IF tabin # NIL THEN RoffInput.Close(tabin); tabin := NIL END;
  ifile := name; iline := 1;
  RoffOut.String(".ds f. "); RoffOut.String(ifile^); RoffOut.Char(0AX);
  RoffOut.String(".lf 1 "); RoffOut.String(ifile^); RoffOut.Char(0AX);
  IF ~RoffInput.Open(ifile^, tabin, err) THEN
    Error("Can't open file");
    RoffDiag.Exit(1)
  END;
  RETURN TRUE
END Swapin;

(* setinp: the first file, or standard input *)
PROCEDURE Setinp*;
BEGIN
  argi := 1;
  IF (RoffArgs.count <= 1) OR ~Swapin() THEN
    (* With no arguments, or only options, the C reads its stdin. *)
    IF tabin = NIL THEN tabin := RoffInput.OpenStdin(StdinName) END
  END;
  nflm := pr1403 OR utf8 OR tlp
END Setinp;

PROCEDURE Getc(): INTEGER;
  VAR ch: CHAR;
BEGIN
  IF RoffInput.Read(tabin, ch) THEN RETURN ORD(ch) END;
  RETURN Eof
END Getc;

(* gets1: the next line into b[0 .. n-1], with 0X after it, made larger
   as it needs to be. FALSE at the end of the input: then b[0 .. n-1]
   hold what there was of an unended line, and 0X after it. *)
PROCEDURE Gets1*(VAR b: Buffer; VAR n: LONGINT): BOOLEAN;
  VAR c: INTEGER; s, nbl: LONGINT; nb: Buffer; i: LONGINT;
BEGIN
  IF b = NIL THEN NEW(b, 256); b[0] := 0X END;
  n := 0;
  LOOP
    INC(iline);
    LOOP
      IF n + 1 >= LEN(b^) THEN
        NEW(nb, 2 * LEN(b^));
        FOR i := 0 TO LEN(b^) - 1 DO nb[i] := b[i] END;
        FOR i := LEN(b^) TO LEN(nb^) - 1 DO nb[i] := 0X END;
        b := nb
      END;
      c := Getc();
      IF c = Eof THEN
        IF tabin.failed THEN Error(tabin.error) END;
        IF ~Swapin() THEN b[n] := 0X; RETURN FALSE END;
        INC(iline)
      ELSIF c = 0AH THEN
        b[n] := 0X;
        EXIT
      ELSE
        b[n] := CHR(c); INC(n)
      END
    END;
    (* the backslashes at the end, the first byte not counted *)
    nbl := 0; s := n - 1;
    WHILE (s > 0) & (b[s] = "\") DO INC(nbl); DEC(s) END;
    IF (linstart = 0) OR ~ODD(nbl) THEN EXIT END;
    DEC(n)
  END;
  RETURN TRUE
END Gets1;

(* un1getc: puts c back, to be read again by Get1char. The C puts back
   its EOF too, which comes back as EOF; here Eof isn't put back, and
   the next Get1char finds the end again. *)
PROCEDURE Un1getc*(c: INTEGER);
  VAR nb: Buffer; i: LONGINT;
BEGIN
  IF c = Eof THEN RETURN END;
  IF c = 0AH THEN DEC(iline) END;
  IF nback = LEN(backup^) THEN
    NEW(nb, 2 * LEN(backup^));
    FOR i := 0 TO nback - 1 DO nb[i] := backup[i] END;
    backup := nb
  END;
  backup[nback] := CHR(c MOD 100H); INC(nback);
  IF nback >= BackMax THEN Error("too much backup") END
END Un1getc;

(* get1char: the next byte, one put back first; Eof at the end, after
   "unexpected EOF" *)
PROCEDURE Get1char*(): INTEGER;
  VAR c: INTEGER;
BEGIN
  IF nback > 0 THEN
    DEC(nback); c := ORD(backup[nback])
  ELSE
    c := Getc()
  END;
  IF c = Eof THEN
    IF ~Swapin() THEN Error("unexpected EOF") END;
    c := Getc()
  END;
  IF c = 0AH THEN INC(iline) END;
  RETURN c
END Get1char;

BEGIN
  iline := 1; ifile := S.New(StdinName); linstart := 0;
  pr1403 := FALSE; utf8 := FALSE; tlp := FALSE; graphicsOpt := FALSE;
  nflm := FALSE;
  tabin := NIL; argi := 1;
  NEW(backup, BackMax); nback := 0
END TblInput.
