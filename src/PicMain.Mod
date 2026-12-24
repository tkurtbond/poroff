MODULE PicMain;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicMain: pic's reading of its input files, line by line, copying
   what is outside the pictures and parsing each picture, main.c's
   getdata and reset.

   Ported from heirloom-doctools' pic/main.c at 2e9b0c6, under its
   licence, the Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE).
   Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)main.c	1.6 (gritter) 12/5/05

   What the C does, which this keeps:
   - A line is read whole, and the picture's own lines are then read
     from the same file by the lexer, so a picture begins on the line
     after ".PS", and the lines after its ".PE" are read here again.
   - ".lf N name" sets the line and the file's name, and is written
     out; ".lf" with no number written so keeps the number the last
     ".lf" of this file gave.
   - A line beginning "." is copied unless its first word (after blanks
     and tabs) begins "PS": ".PSfoo" begins a picture. ".PS <file"
     reads the file in its place, the "<" looked for from the line's
     fourth byte on, wherever "PS" was.
   - A line is copied up to its first NUL, as fputs copies it.

   What it fixes (decision 11): ".lf" with no number as the file's
   first gave what the stack held (0 here); ".PS <" with no name tried
   the last name read by ".lf" or ".PS <", or what the heap held (here
   it is the name "", which can't be opened); and a file ".PS <" could
   not open crashed pic when the message read the rest of its line
   (here the message has no rest of the line); and the names made in
   a block a picture left open (its end given up) were found in the
   first block of the next picture, read from memory reset had freed:
   here reset forgets them. *)

IMPORT Platform, RoffArgs, RoffDiag, RoffInput, RoffOut, RoffReals,
  RoffStrings, UnixErrors, PicInput, PicSym, PicObj, PicLex, PicPrint,
  PicFor;

TYPE
  Str = RoffStrings.String;

VAR
  parse*: PROCEDURE;  (* yyparse, the picture's tokens read *)
  codegen*: BOOLEAN;  (* the picture is to be written *)
  anyerr*: INTEGER;  (* pictures with errors *)
  version*: ARRAY 48 OF CHAR;  (* version.c's, which -d and -V print:
    the C this is ported from *)

(* reset: the state of the last picture gone *)
PROCEDURE Reset;
VAR i: INTEGER;
BEGIN
  PicObj.Reset;
  codegen := FALSE; PicInput.synerr := FALSE;
  PicSym.nstack := 0;
  FOR i := 1 TO PicSym.NBrack DO PicSym.stack[i].symtab := NIL END;
  PicLex.peString := NIL; PicInput.NewPicture
END Reset;

(* s a ".PE" line, as the lexer's rule reads one: ".", blanks, "PE" *)
PROCEDURE IsPE(s-: ARRAY OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN
  IF s[0] # "." THEN RETURN FALSE END;
  i := 1;
  WHILE (s[i] = " ") OR (s[i] = 09X) DO INC(i) END;
  RETURN (s[i] = "P") & (s[i + 1] = "E")
END IsPE;

(* A picture given up after a syntax error that ended the parse before
   its ".PE": the pending input dropped, and the file's lines skipped
   up to the ".PE", none of them written, as gpic gives a picture up
   (the user's #1b of 2026-12-13). The C wrote the rest of the
   picture's lines after it as text, ".PE" too, and its ".lf" lines
   were wrong. *)
PROCEDURE GiveUp;
VAR line: Str; len: LONGINT; f: INTEGER;  (* f: the input file, files[0] *)
BEGIN
  PicInput.Abandon; PicLex.Abandon; PicFor.Abandon;
  f := 0; line := NIL;
  IF ~PicInput.atBol THEN  (* the rest of the line the error was on *)
    IF RoffInput.ReadLine(PicInput.files[f].reader, line, len) THEN
      INC(PicInput.files[f].lineno)
    END
  END;
  LOOP
    IF ~RoffInput.ReadLine(PicInput.files[f].reader, line, len) THEN EXIT END;
    INC(PicInput.files[f].lineno);
    IF IsPE(line^) THEN EXIT END
  END
END GiveUp;

(* x as "%g", to the output *)
PROCEDURE OutG(x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); RoffOut.String(s)
END OutG;

(* the picture's width and height: its own, in inches, or the ".PS"
   line's, after a blank: "wid ht", or "wid" alone, the height then
   kept in proportion, as sscanf's "%lf %lf" reads them *)
PROCEDURE Size(line-: ARRAY OF CHAR);
VAR scale, x: LONGREAL; i, j: LONGINT; n: INTEGER;
BEGIN
  scale := PicInput.GetFval("scale");
  PicPrint.deltx := (PicObj.xmax - PicObj.xmin) / scale;
  PicPrint.delty := (PicObj.ymax - PicObj.ymin) / scale;
  IF line[3] = " " THEN
    n := 0; i := 4; j := i; x := RoffReals.Strtod(line, j);
    IF j > i THEN
      PicPrint.deltx := x; INC(n);
      i := j; x := RoffReals.Strtod(line, j);
      IF j > i THEN PicPrint.delty := x; INC(n) END
    END;
    IF n < 2 THEN
      PicPrint.delty := PicPrint.deltx * (PicObj.ymax - PicObj.ymin) /
        (PicObj.xmax - PicObj.xmin)
    END
  END;
  IF PicInput.dbg # 0 THEN
    RoffOut.String("deltx = "); OutG(PicPrint.deltx);
    RoffOut.String(", delty = "); OutG(PicPrint.delty); RoffOut.Ln
  END
END Size;

(* the word at line[i], after white space, as sscanf's "%s" reads it,
   or NIL if there is none *)
PROCEDURE Word(line-: ARRAY OF CHAR; i: LONGINT): Str;
VAR j: LONGINT;
BEGIN
  WHILE RoffStrings.IsSpace(line[i]) DO INC(i) END;
  j := i;
  WHILE (line[j] # 0X) & ~RoffStrings.IsSpace(line[j]) DO INC(j) END;
  IF j = i THEN RETURN NIL END;
  RETURN RoffStrings.Sub(line, i, j - i)
END Word;

(* getdata: the current file read, its pictures parsed *)
PROCEDURE GetData*;
VAR line, name, msg: Str; len, i, j: LONGINT; ln, n: INTEGER; f: PicInput.Infile;
  err: UnixErrors.Error; r: RoffInput.Reader;
BEGIN
  ln := 0;
  PicInput.files[0].lineno := 0;
  PicInput.PrintLf(1, PicInput.files[0].name);
  line := NIL;
  WHILE RoffInput.ReadLine(PicInput.files[0].reader, line, len) DO
    INC(PicInput.files[0].lineno);
    IF (line[0] = ".") & (line[1] = "l") & (line[2] = "f") THEN
      (* sscanf "%d %s": with no number, ln is the last one's *)
      j := 3; n := RoffStrings.Strtol(line^, j);
      name := NIL;
      IF j > 3 THEN ln := n; name := Word(line^, j) END;
      PicInput.files[0].lineno := ln;
      IF name # NIL THEN
        PicInput.files[0].name := name;
        PicInput.PrintLf(ln, name)
      ELSE
        PicInput.PrintLf(ln, NIL)
      END
    ELSIF line[0] = "." THEN
      i := 1;
      WHILE (line[i] = " ") OR (line[i] = 09X) DO INC(i) END;
      IF (line[i] # "P") OR (line[i + 1] # "S") THEN
        RoffOut.String(line^)
      ELSE
        i := 3;
        WHILE line[i] = " " DO INC(i) END;
        IF line[i] = "<" THEN
          (* the file named read in the picture's place *)
          name := Word(line^, i + 1);
          IF name = NIL THEN name := RoffStrings.New("") END;
          f := PicInput.files[0];
          IF ~RoffInput.Open(name^, r, err) THEN
            PicInput.files[0].reader := NIL;
            PicInput.errno := err.code;
            msg := RoffStrings.Concat("can't open ", name^);
            PicInput.Fatal(msg^)
          END;
          PicInput.files[0].reader := r; PicInput.files[0].name := name;
          GetData;
          RoffInput.Close(r);
          PicInput.files[0] := f;
          (* the next line's number, as gpic gives it: the C gave the
             ".PS <" line's own (the user's #5b of 2026-12-13) *)
          PicInput.PrintLf(f.lineno + 1, f.name)
        ELSE
          Reset;
          parse;
          IF PicInput.synerr THEN
            INC(anyerr);
            IF ~PicInput.filePE THEN GiveUp END
          END;
          Size(line^);
          IF codegen & ~PicInput.synerr THEN
            msg := RoffStrings.Sub(line^, 3, len - 3);
            PicPrint.Open(msg^);
            PicInput.PrintLf(PicInput.files[0].lineno + 1, NIL);
            PicPrint.Print;
            PicPrint.Close(PicLex.peString)
          END;
          PicInput.PrintLf(PicInput.files[0].lineno + 1, NIL);
          RoffOut.Flush
        END
      END
    ELSE
      RoffOut.String(line^)
    END
  END
END GetData;

(* main: the options, then each file named read, or the standard
   input if none is; the exit status 1 if any picture had an error *)
PROCEDURE Main*;
VAR k: INTEGER; a, msg, cmdname: Str; r: RoffInput.Reader;
  err: UnixErrors.Error;
BEGIN
  cmdname := RoffArgs.Get(0); RoffDiag.SetName(cmdname^);
  k := 1;
  (* the options, up to the first word not "-" something; "-" alone
     and any other letter are skipped *)
  WHILE k < RoffArgs.count DO
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN k := RoffArgs.count + k  (* stopped at k *)
    ELSE
      IF a[1] = "d" THEN
        PicInput.dbg := RoffStrings.Atoi(a^, 2);
        IF PicInput.dbg = 0 THEN PicInput.dbg := 1 END;
        RoffDiag.Start; RoffDiag.String(version); RoffDiag.Ln; RoffDiag.End
      ELSIF a[1] = "V" THEN
        RoffDiag.Start; RoffDiag.String(version); RoffDiag.Ln; RoffDiag.End;
        RoffDiag.Exit(0)
      ELSIF a[1] = "S" THEN PicInput.sflag := TRUE
      ELSIF a[1] = "U" THEN PicInput.sflag := FALSE
      END;
      INC(k)
    END
  END;
  IF k > RoffArgs.count THEN k := k - RoffArgs.count END;
  PicObj.SetDefaults;
  PicInput.Start(Platform.PID);
  IF k = RoffArgs.count THEN
    PicInput.SetInput(RoffInput.OpenStdin("-"), RoffStrings.New("-"));
    GetData
  ELSE
    WHILE k < RoffArgs.count DO
      a := RoffArgs.Get(k);
      IF ~RoffInput.Open(a^, r, err) THEN
        RoffOut.Flush;
        msg := RoffStrings.Concat3(cmdname^, ": can't open ", a^);
        RoffDiag.Start; RoffDiag.String(msg^); RoffDiag.Ln; RoffDiag.End;
        RoffDiag.Exit(1)
      END;
      PicInput.SetInput(r, a);
      GetData;
      RoffInput.Close(r);
      INC(k)
    END
  END;
  (* 1 if any picture had an error, as gpic exits: the C returned the
     count, which 256 of them made 0 (the user's #8b of 2026-12-13) *)
  IF anyerr > 0 THEN RoffDiag.Exit(1) ELSE RoffDiag.Exit(0) END
END Main;

BEGIN
  parse := NIL; codegen := FALSE; anyerr := 0;
  version := "version July 5, 1993 5.10 (gritter) 12/25/06";
  version[20] := 09X
END PicMain.
